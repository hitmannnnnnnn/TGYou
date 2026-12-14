import ActivityKit
import Foundation
import UIKit

/// 只在用户启用后使用本地课表。每次只保留一条活动，退出账号时清除。
@MainActor
enum CourseActivityController {
    private static var worker: Task<Void, Never>?
    private typealias Session = Activity<CourseActivity>

    static func sync(_ snapshot: WidgetSnapshot, enabled: Bool) {
        worker?.cancel()
        worker = Task {
            while !Task.isCancelled {
                let now = Date()
                let state = enabled ? CourseActivity.ContentState.select(snapshot, now: now) : nil
                var kept = false
                for session in Session.activities {
                    if session.content.state == state && !kept {
                        kept = true
                    } else {
                        await session.end(nil, dismissalPolicy: .immediate)
                    }
                }
                guard !Task.isCancelled, let state, ActivityAuthorizationInfo().areActivitiesEnabled,
                      UIApplication.shared.applicationState == .active else { return }
                if !kept {
                    let content = ActivityContent(state: state, staleDate: state.end)
                    do {
                        if now >= state.reminder {
                            _ = try Session.request(attributes: CourseActivity(), content: content, pushType: nil)
                        } else {
                            #if compiler(>=6.2)
                            if #available(iOS 26.0, *) {
                                _ = try Session.request(attributes: CourseActivity(), content: content, pushType: nil,
                                    style: .standard, alertConfiguration: AlertConfiguration(
                                        title: "即将上课", body: "还有 15 分钟上课", sound: .default
                                    ), start: state.reminder)
                            }
                            #endif
                        }
                    } catch {
                        // 系统可能限制排期，前台在下一个边界再次核对。
                        if now >= state.reminder { return }
                    }
                }
                let boundary = [state.reminder, state.start, state.end].first { $0 > now } ?? state.end
                do { try await Task.sleep(for: .seconds(max(0.1, boundary.timeIntervalSinceNow))) }
                catch { return }
                if Task.isCancelled { return }
                if boundary == state.start, let session = Session.activities.first(where: { $0.content.state == state }) {
                    await session.update(ActivityContent(state: state, staleDate: state.end))
                }
            }
        }
    }
}
