import Foundation

/// 店铺小票充值（余额充值）的模型与解析。
///
/// 三个端点（上游 `UJingApi` 里已用真实响应验证过）：
///   · `GET app/bill/recharge/itemV2`       → 档位列表，单位【分】
///   · `POST bill/recharge/create`          → 建单，返回 payInfo
///   · `GET bill/rechargeOrder/lastStatus`  → 支付状态，`status == 2` 表示已支付
enum UJingRecharge {

    /// 只能由首页所查的小票实时余额生成，登录主体不能用于购票。
    struct Ticket {
        let id: Int
        let name: String
        let balanceText: String

        init?(_ result: UJingAPI.UJingResult) {
            guard let balance = UJingModels.balance(result), let data = result.object,
                  let id = Int(UJingRecharge.string(data["serviceSubjectId"])),
                  id == UJingAPI.defaultSubjectID,
                  let name = data["serviceSubjectName"] as? String,
                  name == "天津工业大学",
                  data["isDisable"] == nil || UJingRecharge.string(data["isDisable"]) == "0"
            else { return nil }
            self.id = id
            self.name = name
            balanceText = balance.totalText
        }

        func matches(_ data: [String: Any]) -> Bool {
            if let value = data["serviceSubjectId"], UJingRecharge.string(value) != String(id) { return false }
            if let value = data["serviceSubjectName"], (value as? String) != name { return false }
            return true
        }

        var itemsPath: String { "app/bill/recharge/itemV2?serviceSubjectId=\(id)" }

        func requestBody(for item: Item) -> [String: Any] {
            ["serviceSubjectId": id, "totalFee": item.priceFen, "channel": "alipay",
             "redPacketId": 0, "branchType": 0, "payVersion": 1]
        }

        func acceptsOrder(_ result: UJingAPI.UJingResult) -> Bool {
            guard result.ok, let data = result.object, matches(data) else { return false }
            let pay = data["payInfo"] as? [String: Any] ?? WasherOrder.jsonObject(UJingRecharge.string(data["payInfo"]))
            return pay.map { matches($0) } ?? true
        }
    }

    /// 一个充值档位
    struct Item: Identifiable, Equatable {
        var id: Int
        /// 需支付金额（分）
        var priceFen: Int
        /// 赠送金额（分）
        var giftFen: Int

        var priceText: String { String(format: "%.2f 元", Double(priceFen) / 100) }
        var giftText: String { String(format: "%.2f 元", Double(giftFen) / 100) }
        /// 「充 50.00 元 · 送 2.00 元」
        var titleText: String {
            giftFen > 0 ? "充 \(priceText) · 送 \(giftText)" : "充 \(priceText)"
        }
        /// 到账总额（分）
        var totalFen: Int { priceFen + giftFen }
    }

    /// 解析档位列表
    static func items(_ result: UJingAPI.UJingResult, ticket: Ticket? = nil) -> [Item] {
        guard result.ok, let data = result.object else { return [] }
        guard ticket?.matches(data) != false else { return [] }
        let list = (data["list"] as? [Any]) ?? (data["data"] as? [Any]) ?? []
        return list.compactMap { element in
            guard let item = element as? [String: Any], ticket?.matches(item) != false else { return nil }
            let id = int(item["id"])
            let price = int(item["price"])
            guard id > 0, price > 0 else { return nil }
            return Item(id: id, priceFen: price, giftFen: int(item["giftAmount"]))
        }
        .sorted { $0.priceFen < $1.priceFen }
    }

    /// 充值单的支付是否成功（`status == 2`，注意与订单的 "3" 不同）
    static func paid(_ result: UJingAPI.UJingResult) -> Bool {
        guard result.ok, let data = result.object else { return false }
        let status = (data["status"] as? String)
            ?? (data["status"] as? NSNumber)?.stringValue
            ?? ""
        return status == "2"
    }

    /// 从建单响应里取支付宝支付信息（结构与洗衣机一致：data.payInfo.orderInfo）
    static func payInfo(_ result: UJingAPI.UJingResult) -> (orderInfo: String, url: String) {
        guard result.ok else { return ("", "") }
        let data = result.object
        var payInfo = data?["payInfo"] as? [String: Any]
        if payInfo == nil, let text = data?["payInfo"] as? String {
            payInfo = WasherOrder.jsonObject(text)
        }
        let orderInfo = firstNonEmpty(
            string(payInfo?["orderInfo"]),
            string(data?["orderInfo"]),
            string(data?["orderStr"]),
            string(payInfo?["orderStr"])
        )
        let url = firstNonEmpty(string(payInfo?["url"]), string(data?["url"]))
        return (orderInfo, url)
    }

    // 已签名的订单原文交给官方 SDK，不再拼接浏览器跳转地址。
    static func sdkOrder(_ result: UJingAPI.UJingResult) -> String? {
        guard result.ok else { return nil }
        let info = payInfo(result)
        let raw = info.orderInfo.isEmpty ? string(result.object?["payInfo"]) : info.orderInfo
        let order = raw.contains("=") ? raw : (raw.removingPercentEncoding ?? raw)
        var fields: [String: String] = [:]
        for part in order.split(separator: "&") {
            let pair = part.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            guard pair.count == 2, fields[String(pair[0])] == nil else { return nil }
            fields[String(pair[0])] = String(pair[1])
        }
        guard fields["method"] == "alipay.trade.app.pay",
              ["app_id", "biz_content", "sign"].allSatisfy({ !(fields[$0] ?? "").isEmpty }) else { return nil }
        return order
    }

    /// 只接受响应里的收银台地址，不将 App 支付的签名串拼成网页。
    static func checkoutURL(_ result: UJingAPI.UJingResult) -> URL? {
        guard result.ok, let data = result.object else { return nil }
        let raw = string(data["payInfo"])
        let nested = (data["payInfo"] as? [String: Any]) ?? WasherOrder.jsonObject(raw)
        for text in [string(nested?["url"]), string(data["url"]), string(data["payUrl"]), raw] {
            if let url = cashier(text) { return url }
        }
        return nil
    }

    private static func cashier(_ text: String, allowWrapper: Bool = true) -> URL? {
        guard let url = URL(string: text, encodingInvalidCharacters: false),
              let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              parts.user == nil, parts.password == nil, parts.fragment == nil,
              let host = parts.host?.lowercased() else { return nil }
        let fields = parts.queryItems ?? []
        func field(_ key: String) -> String? {
            let matches = fields.filter { $0.name == key }
            guard matches.count == 1, let value = matches.first?.value, !value.isEmpty else { return nil }
            return value
        }
        if allowWrapper, parts.scheme == "alipays", host == "platformapi", parts.port == nil,
           parts.path == "/startapp", fields.count == 2, field("appId") == "20000067",
           let inner = field("url") {
            return cashier(inner, allowWrapper: false)
        }
        guard parts.scheme == "https", parts.port == nil || parts.port == 443 else { return nil }
        switch (host, parts.percentEncodedPath) {
        case ("openapi.alipay.com", "/gateway.do"):
            guard field("method") == "alipay.trade.wap.pay", field("app_id") != nil,
                  field("biz_content") != nil, field("sign") != nil else { return nil }
        case ("mclient.alipay.com", "/cashier/mobilepay.htm"):
            guard field("awid") != nil || field("trade_no") != nil else { return nil }
        case ("excashier.alipay.com", "/standard/auth.htm"):
            guard field("tradeNo") != nil else { return nil }
        default: return nil
        }
        return url
    }

    private static func string(_ any: Any?) -> String {
        if let text = any as? String {
            return text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let number = any as? NSNumber { return number.stringValue }
        return ""
    }

    private static func int(_ any: Any?) -> Int {
        if let number = any as? NSNumber { return number.intValue }
        if let text = any as? String, let value = Int(text) { return value }
        return 0
    }

    private static func firstNonEmpty(_ values: String...) -> String {
        values.first { !$0.isEmpty } ?? ""
    }
}
