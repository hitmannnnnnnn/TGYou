import MetricKit
import SwiftUI

@main
struct TGYouApp: App {
    init() { MXMetricManager.shared.add(LocalEvents.shared) }

    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}
