import Foundation

/// 主 App 与 Widget 共享的一份「今天要上的课」快照。
///
/// 为什么不直接让 Widget 读课表缓存：
///  · Widget 扩展是独立进程，只该读一份小而稳定的数据；
///  · 课表缓存结构会随移植演进，Widget 不该跟着变；
///  · 这里只保留渲染需要的字段，避免把整个模型搬进扩展。
struct WidgetSnapshot: Codable, Equatable {
    struct Course: Codable, Equatable, Identifiable {
        var name: String
        var place: String
        // 旧版共享快照没有教师字段。
        var teacher: String? = nil
        var subtitle: String {
            [teacher ?? "", place].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }.joined(separator: " · ")
        }
        /// 开始时刻，如 "08:00"
        var timeText: String
        /// 节次文本，如 "1-2节"
        var periodText: String
        /// 1=周一 … 7=周日
        var dayIndex: Int

        var start: Date?
        var end: Date?
        var id: String { "\(name)|\(place)|\(timeText)|\(periodText)" }

        var endTimeText: String {
            guard let end else { return "" }
            let clock = Calendar.current.dateComponents([.hour, .minute], from: end)
            guard let hour = clock.hour, let minute = clock.minute else { return "" }
            return String(format: "%02d:%02d", hour, minute)
        }

        func ongoing(at date: Date) -> Bool {
            guard let start, let end else { return false }
            return start <= date && date < end
        }
    }

    var studentName: String
    var week: Int
    var updatedAt: Int64
    /// 今天（或最近一个上课日）的课程，已按开始时间排序
    var courses: [Course]

    // 只保存有限的日程，跨午夜时无需启动主程序。
    var upcomingDays: [WidgetSnapshot]?

    func remaining(at date: Date, calendar: Calendar = .current) -> WidgetSnapshot {
        guard var day = ([self] + (upcomingDays ?? [])).first(where: {
            $0.isCurrent(on: date, calendar: calendar)
        }) else { return .empty }
        day.upcomingDays = nil
        // 旧快照没有结束时间，不能继续把早课显示到深夜。
        guard day.courses.allSatisfy({ $0.end != nil && $0.start != nil }) else { return .empty }
        day.courses.removeAll { ($0.end ?? .distantPast) <= date }
        day.courses.sort { ($0.start ?? .distantFuture) < ($1.start ?? .distantFuture) }
        return day
    }

    func changes(after now: Date, calendar: Calendar = .current) -> [Date] {
        var dates = Set<Date>()
        for day in [self] + (upcomingDays ?? []) where day.updatedAt > 0 {
            let date = Date(timeIntervalSince1970: Double(day.updatedAt) / 1000)
            if let midnight = calendar.dateInterval(of: .day, for: date)?.end { dates.insert(midnight) }
            for course in day.courses {
                if let start = course.start { dates.insert(start) }
                if let end = course.end { dates.insert(end) }
            }
        }
        return dates.filter { $0 > now }.sorted()
    }

    var mediumCourses: [Course] { Array(courses.prefix(2)) }

    static let fileName = "widget_snapshot.json"

    static let empty = WidgetSnapshot(
        studentName: "", week: 0, updatedAt: 0, courses: []
    )

    var isEmpty: Bool { courses.isEmpty }

    /// 旧快照或未同步不能伪装成今天无课，跨日后提示主 App 更新。
    func isCurrent(on date: Date, calendar: Calendar = .current) -> Bool {
        guard updatedAt > 0 else { return false }
        let updated = Date(timeIntervalSince1970: Double(updatedAt) / 1000)
        return updated <= date && calendar.isDate(updated, inSameDayAs: date)
    }
}

/// 快照的读写。主 App 写，Widget 读；都在 App Group 容器里。
enum WidgetSnapshotStore {
    static func fileURL(directory: URL = AppPaths.container) -> URL {
        directory.appendingPathComponent(WidgetSnapshot.fileName)
    }

    static func load(directory: URL = AppPaths.container) -> WidgetSnapshot {
        JsonFileStore.read(WidgetSnapshot.self, from: fileURL(directory: directory)) ?? .empty
    }

    /// Widget 必须读共享容器；主 App 的私有目录回退不能跨进程共享。
    /// nil 表示签名未提供共享权限，empty 表示容器可用但还没有有效快照。
    static func loadShared(directory: URL? = FileManager.default.containerURL(
        forSecurityApplicationGroupIdentifier: AppPaths.appGroupID
    )) -> WidgetSnapshot? {
        guard let directory else { return nil }
        return load(directory: directory)
    }

    @discardableResult
    static func save(_ snapshot: WidgetSnapshot, directory: URL = AppPaths.container) -> Bool {
        JsonFileStore.write(snapshot, to: fileURL(directory: directory))
    }

    static func clear(directory: URL = AppPaths.container) {
        JsonFileStore.remove(fileURL(directory: directory))
    }
}
