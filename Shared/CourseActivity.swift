import ActivityKit
import Foundation

struct CourseActivity: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        let name: String
        let place: String
        let start: Date
        let end: Date
        let next: String?
        let nextStart: Date?

        static func select(_ snapshot: WidgetSnapshot, now: Date) -> Self? {
            let items = snapshot.remaining(at: now).courses
            guard let course = items.first, let start = course.start, let end = course.end,
                  start < end, !course.name.isEmpty else { return nil }
            let following = items.dropFirst().first { ($0.start ?? .distantPast) >= end }
            return Self(name: String(course.name.prefix(60)), place: String(course.place.prefix(60)),
                        start: start, end: end, next: following.map { String($0.name.prefix(40)) },
                        nextStart: following?.start)
        }

        var reminder: Date { start.addingTimeInterval(-15 * 60) }
    }
}
