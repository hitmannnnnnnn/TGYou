import Foundation
import UserNotifications

extension WasherOrder.Device {
    var availability: String {
        if orderEnabled { return "可下单" }
        if ["占用", "使用中", "运行中"].contains(where: { reason.contains($0) }) {
            return "该洗衣机现已被占用"
        }
        return reason.isEmpty ? "暂不可用" : reason
    }
}

enum WasherProgress {
    typealias Order = UJingModels.WasherOrder

    /// 只有成功且结构完整的列表才可以证明订单不存在。
    static func list(_ result: UJingAPI.UJingResult, single: Bool = false) -> [Order]? {
        guard result.ok else { return nil }
        var response = result
        if single, let object = result.object, object["orderId"] != nil {
            response.data = [object]
        }
        guard let array = response.array else { return nil }
        let parsed = UJingModels.washerOrders(response)
        guard parsed.count == array.count else { return nil }
        return parsed
    }

    enum State: Equatable {
        case active(Order), closed(Order), missing, uncertain
    }

    static func resolve(id: String, history: [Order]?, running: [Order]?) -> State {
        let record = history?.first { String($0.id) == id }
        if let record, record.closed { return .closed(record) }
        if var live = running?.first(where: { String($0.id) == id }) {
            if live.closed { return .closed(live) }
            if let record {
                if live.storeName.isEmpty { live.storeName = record.storeName }
                if live.deviceNo.isEmpty { live.deviceNo = record.deviceNo }
                if live.status.isEmpty { live.status = record.status }
                if live.statusRemark.isEmpty && live.status == record.status { live.statusRemark = record.statusRemark }
            }
            return .active(live)
        }
        if let record { return .active(record) }
        return history != nil && running != nil ? .missing : .uncertain
    }

    static func deadline(_ order: Order, now: Date, previous: Date?, lastSeconds: Int?) -> Date? {
        guard !order.closed, order.status != "29" else { return nil }
        if order.remainTime <= 0 {
            guard order.inProgress, order.workMinutes > 0, !order.washStartTime.isEmpty else { return nil }
            let formatter = ISO8601DateFormatter()
            let plain = formatter.date(from: order.washStartTime)
            formatter.formatOptions.insert(.withFractionalSeconds)
            guard let start = plain ?? formatter.date(from: order.washStartTime), start <= now else { return nil }
            let end = start.addingTimeInterval(Double(order.workMinutes) * 60)
            return end > now ? end : nil
        }
        if lastSeconds == order.remainTime, let previous { return previous }
        return now.addingTimeInterval(Double(order.remainTime))
    }

    static func reminderDelay(until end: Date, now: Date) -> TimeInterval? {
        let delay = end.timeIntervalSince(now) - 300
        return delay > 0 ? delay : nil
    }
}

final class WasherReminder: NSObject, UNUserNotificationCenterDelegate {
    static let shared = WasherReminder()
    private static let key = "ujing.washer.end"
    private static let center = UNUserNotificationCenter.current()

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completion: @escaping (UNNotificationPresentationOptions) -> Void) {
        completion(notification.request.identifier == Self.key ? [.banner, .sound] : [])
    }

    static func cancel() {
        center.removePendingNotificationRequests(withIdentifiers: [key])
    }

    @MainActor
    static func schedule(end: Date, token: String) async -> String {
        guard reminderPossible(end) else { cancel(); return "" }
        do {
            let settings = await center.notificationSettings()
            if settings.authorizationStatus == .notDetermined {
                _ = try await center.requestAuthorization(options: [.alert, .sound])
            }
            let permission = await center.notificationSettings()
            guard permission.authorizationStatus != .denied else { return "请在系统设置中允许通知" }
            guard UJingStore().account().token == token,
                  let delay = WasherProgress.reminderDelay(until: end, now: Date()) else { return "" }
            let content = UNMutableNotificationContent()
            content.title = "洗衣快结束了"
            content.body = "预计还剩 5 分钟，记得取衣。"
            content.sound = .default
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: delay, repeats: false)
            try await center.add(UNNotificationRequest(identifier: key, content: content, trigger: trigger))
            return "提前 5 分钟提醒"
        } catch { return "提醒设置失败" }
    }

    private static func reminderPossible(_ end: Date) -> Bool {
        WasherProgress.reminderDelay(until: end, now: Date()) != nil
    }
}
