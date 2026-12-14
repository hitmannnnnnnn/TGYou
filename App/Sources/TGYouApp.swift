import UserNotifications
import MetricKit
import SwiftUI

@main
struct TGYouApp: App {
    init() {
        MXMetricManager.shared.add(LocalEvents.shared)
        UNUserNotificationCenter.current().delegate = WasherReminder.shared
    }

    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}
