import WidgetKit
import SwiftUI

struct ScheduleEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
    let sharedContainerAvailable: Bool
}

struct ScheduleProvider: TimelineProvider {
    private func entry(_ snapshot: WidgetSnapshot?, at date: Date) -> ScheduleEntry {
        ScheduleEntry(date: date, snapshot: snapshot?.remaining(at: date) ?? .empty,
                      sharedContainerAvailable: snapshot != nil)
    }

    func placeholder(in context: Context) -> ScheduleEntry {
        ScheduleEntry(date: .now, snapshot: .empty, sharedContainerAvailable: true)
    }

    func getSnapshot(in context: Context, completion: @escaping (ScheduleEntry) -> Void) {
        completion(entry(WidgetSnapshotStore.loadShared(), at: Date()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ScheduleEntry>) -> Void) {
        let snapshot = WidgetSnapshotStore.loadShared()
        let now = Date()
        let dates = [now] + (snapshot?.changes(after: now) ?? [])
        let entries = dates.map { entry(snapshot, at: $0) }
        let reload = Calendar.current.dateInterval(of: .day, for: now)?.end ?? now.addingTimeInterval(3600)
        completion(Timeline(entries: entries, policy: .after(reload)))
    }
}

struct ScheduleWidgetView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var colorScheme
    var entry: ScheduleEntry

    private let accent = Color(red: 0.65, green: 0.43, blue: 0.95)
    private var compact: Bool { family == .systemSmall }
    private var current: Bool { entry.sharedContainerAvailable && entry.snapshot.isCurrent(on: entry.date) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            header
            if !current || entry.snapshot.courses.isEmpty {
                emptyState
            } else if compact, let course = entry.snapshot.courses.first {
                smallCourse(course)
            } else {
                courseList
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(for: .widget) {
            LinearGradient(
                colors: colorScheme == .dark
                    ? [Color(red: 0.16, green: 0.12, blue: 0.23), Color(red: 0.09, green: 0.09, blue: 0.13)]
                    : [Color(red: 0.96, green: 0.93, blue: 1), Color(red: 0.99, green: 0.98, blue: 1)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
        }
    }

    private var dayLabel: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M月d日 EEE"
        return formatter.string(from: entry.date)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                if !compact { heading }
                if !compact { Spacer(minLength: 0) }
                Text(dayLabel)
                    .font(.system(size: compact ? 10 : 12, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1).minimumScaleFactor(0.75)
                if compact { Spacer(minLength: 0) }
                if current && entry.snapshot.week > 0 {
                    Text("第\(entry.snapshot.week)周")
                        .font(.system(size: compact ? 10 : 11, weight: .semibold))
                        .foregroundStyle(accent)
                        .padding(.horizontal, 6).padding(.vertical, 3)
                        .background(accent.opacity(0.13), in: Capsule())
                        .fixedSize()
                }
            }
            if compact { heading }
        }
    }

    private var heading: some View {
        Text("今日日程")
            .font(.system(size: compact ? 16 : 17, weight: .bold))
            .lineLimit(1).minimumScaleFactor(0.75).layoutPriority(1)
    }

    private var emptyState: some View {
        HStack(spacing: compact ? 0 : 18) {
            VStack(alignment: .leading, spacing: 6) {
                Spacer(minLength: 0)
                Image(systemName: current ? "sun.max" : "arrow.triangle.2.circlepath")
                    .font(.system(size: compact ? 22 : 25, weight: .medium))
                    .foregroundStyle(accent)
                    .padding(.bottom, 2)
                Text(current ? "目前没有安排了" : "日程待同步")
                    .font(.system(size: compact ? 16 : 20, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                if !current { Text("打开 TGYou 更新日程")
                    .font(.system(size: compact ? 10 : 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(1) }
                Spacer(minLength: 0)
            }
            if !compact {
                Spacer(minLength: 0)
                Image(systemName: current ? "books.vertical" : "calendar")
                    .font(.system(size: 58, weight: .ultraLight))
                    .foregroundStyle(accent.opacity(colorScheme == .dark ? 0.35 : 0.25))
                    .rotationEffect(.degrees(-10))
                    .accessibilityHidden(true)
                    .padding(.trailing, 8)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func smallCourse(_ course: WidgetSnapshot.Course) -> some View {
        let color = CoursePalette.color(for: course.name)
        return VStack(alignment: .leading, spacing: 3) {
            Text(course.name)
                .font(.system(size: 14, weight: .bold))
                .lineLimit(2).minimumScaleFactor(0.8)
            if !course.subtitle.isEmpty {
                Text(course.subtitle)
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
            Text("\(course.timeText)–\(course.endTimeText)")
                .font(.system(size: 13, weight: .bold, design: .rounded).monospacedDigit())
                .lineLimit(1).minimumScaleFactor(0.75)
        }
        .foregroundStyle(CoursePalette.textColor(for: course.name, scheme: colorScheme))
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(7)
        .background(color.opacity(0.16), in: RoundedRectangle(cornerRadius: 11))
    }

    private var courseList: some View {
        VStack(alignment: .leading, spacing: 5) {
            ForEach(entry.snapshot.mediumCourses) { course in
                let color = CoursePalette.color(for: course.name)
                HStack(spacing: 8) {
                    Capsule().fill(color).frame(width: 4, height: 30)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(course.name)
                            .font(.system(size: 14, weight: .bold))
                            .lineLimit(1).minimumScaleFactor(0.8)
                        if !course.subtitle.isEmpty {
                            Text(course.subtitle)
                                .font(.system(size: 11, weight: .medium))
                                .lineLimit(1).minimumScaleFactor(0.85)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(course.timeText)
                        Text(course.endTimeText)
                    }
                    .font(.system(size: 13, weight: .bold, design: .rounded).monospacedDigit())
                    .fixedSize()
                }
                .foregroundStyle(CoursePalette.textColor(for: course.name, scheme: colorScheme))
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(color.opacity(0.16), in: RoundedRectangle(cornerRadius: 11))
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxHeight: .infinity, alignment: .topLeading)
    }
}

@main
struct TGYouWidgets: WidgetBundle {
    var body: some Widget {
        TGYouWidget()
        CourseLiveWidget()
    }
}

struct TGYouWidget: Widget {
    let kind: String = "TGYouWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ScheduleProvider()) { entry in
            ScheduleWidgetView(entry: entry)
        }
        .configurationDisplayName("今日日程")
        .description("查看今日课程安排与教学周次")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
