import BackgroundTasks
import UserNotifications
import MetricKit
import SwiftUI

@main
struct TGYouApp: App {
    init() {
        MXMetricManager.shared.add(LocalEvents.shared)
        UNUserNotificationCenter.current().delegate = WasherReminder.shared
    }

    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            Group {
                #if DEBUG && targetEnvironment(simulator)
                if ProcessInfo.processInfo.arguments.contains("-testCampusGrid") {
                    HomeView().environment(AppModel())
                } else {
                    RootView()
                }
                #else
                RootView()
                #endif
            }
                .onOpenURL { url in
                    if url.scheme == "tgyoualipay", url.host == "safepay" {
                        TGRechargeReturn(url)
                    }
                }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { PowerBackground.schedule() }
        }
        .backgroundTask(.appRefresh(PowerBackground.identifier)) {
            await PowerBackground.refresh()
        }
    }
}

enum PowerBackground {
    static let identifier = "com.hitman.tgyou.refresh"

    static func schedule() {
        let config = PowerStore().load()
        guard config.bound else {
            BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: identifier)
            return
        }
        let request = BGAppRefreshTaskRequest(identifier: identifier)
        request.earliestBeginDate = max(Date().addingTimeInterval(60),
            Date(timeIntervalSince1970: Double(config.meterAt) / 1000 + 3600))
        try? BGTaskScheduler.shared.submit(request)
    }

    @MainActor static func refresh() async {
        guard !Task.isCancelled, PowerStore().load().bound else { return }
        let request = BGAppRefreshTaskRequest(identifier: identifier)
        request.earliestBeginDate = Date().addingTimeInterval(3600)
        try? BGTaskScheduler.shared.submit(request)
        await PowerModel().refreshIfDue()
    }
}
