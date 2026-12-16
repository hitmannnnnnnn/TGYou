import Foundation

/// 生成 Widget 用的「今天上什么课」快照。
///
/// 纯逻辑，可单测：给定课表、设置和某一天，算出那天按时间排好的课。
enum WidgetSnapshotBuilder {

    static func weekAhead(schedule: CachedSchedule?, settings: AppSettings, adjustments: [CourseAdjustment],
                          now: Date = Date(), calendar: Calendar = .current) -> WidgetSnapshot {
        guard let schedule else { return .empty }
        var snapshot = make(schedule: schedule, settings: settings, now: now, calendar: calendar, adjustments: adjustments)
        snapshot.upcomingDays = (1...6).compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: now)) else { return nil }
            var day = make(schedule: schedule, settings: settings, now: date, calendar: calendar, adjustments: adjustments)
            day.studentName = ""
            return day
        }
        return snapshot
    }

    static func make(
        schedule: CachedSchedule?,
        settings: AppSettings,
        now: Date = Date(),
        calendar: Calendar = .current,
        adjustments: [CourseAdjustment]? = nil
    ) -> WidgetSnapshot {
        guard let schedule else { return .empty }

        let week = EffectiveCourses.currentWeek(settings, now: now, calendar: calendar)
        // ★ 必须把内存里的课表传进去。之前这里用了读磁盘的版本，
        //   测试环境没有缓存文件，导致永远算出「今天没课」。
        let merged = mergedCourses(schedule, settings)
        let courses = EffectiveCourses.visibleCourses(
            settings, courses: merged, week: week, adjustments: adjustments ?? CourseAdjustmentStore().load()
        )

        let today = isoWeekday(now, calendar: calendar)
        let periodTimes = settings.periodTimes()

        let todays = courses
            .filter { $0.dayOfWeek == today }
            .sorted { a, b in
                if a.startPeriod != b.startPeriod { return a.startPeriod < b.startPeriod }
                return a.name < b.name
            }
            .map { course -> WidgetSnapshot.Course in
                let start = periodTimes.first { $0.period == course.startPeriod }
                let end = periodTimes.first { $0.period == course.endPeriod }
                return WidgetSnapshot.Course(
                    name: course.name,
                    place: course.place,
                    teacher: course.teacher,
                    timeText: start?.startText ?? "",
                    periodText: course.startPeriod == course.endPeriod
                        ? "第\(course.startPeriod)节"
                        : "\(course.startPeriod)-\(course.endPeriod)节",
                    dayIndex: course.dayOfWeek,
                    start: start.flatMap { calendar.date(bySettingHour: $0.startHour, minute: $0.startMinute, second: 0, of: now) },
                    end: end.flatMap { calendar.date(bySettingHour: $0.endHour, minute: $0.endMinute, second: 0, of: now) }
                )
            }

        return WidgetSnapshot(
            studentName: schedule.student.name,
            week: week,
            updatedAt: Int64(now.timeIntervalSince1970 * 1000),
            courses: todays
        )
    }

    /// 1=周一 … 7=周日
    static func isoWeekday(_ date: Date, calendar: Calendar) -> Int {
        return WeekdayIndex.mondayBased(from: date, calendar: calendar)
    }
}
