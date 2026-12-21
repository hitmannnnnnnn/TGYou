import XCTest
@testable import TGYou

/// 充值：档位解析、支付判定、支付参数提取。
///
/// 三个端点与字段名来自上游已用真实响应验证过的实现：
///   · 档位 `data.list[].{id, price(分), giftAmount(分)}`
///   · 建单返回 `data.payInfo.orderInfo`
///   · 状态 `data.status == 2` 表示已支付（注意不是订单的 "3"）
final class UJingRechargeTests: XCTestCase {

    private func result(_ data: Any?) -> UJingAPI.UJingResult {
        UJingAPI.UJingResult(code: 0, message: "", data: data)
    }

    // 合成小票，无网络请求。
    func testTicketRequiresExactSchoolAndSubject() throws {
        let id = UJingAPI.defaultSubjectID
        var data: [String: Any] = ["serviceSubjectId": id, "serviceSubjectName": "天津工业大学",
                                   "rechargeBalance": 999, "giftBalance": 0, "channelBalance": 999]
        let ticket = try XCTUnwrap(UJingRecharge.Ticket(result(data)))
        XCTAssertEqual(ticket.itemsPath, "app/bill/recharge/itemV2?serviceSubjectId=\(id)")
        let item = UJingRecharge.Item(id: 1, priceFen: 200, giftFen: 0)
        XCTAssertEqual(ticket.requestBody(for: item)["serviceSubjectId"] as? Int, id)
        XCTAssertEqual(ticket.requestBody(for: item)["totalFee"] as? Int, 200)
        let other = id + 1
        let options = result(["list": [["id": 1, "price": 200, "serviceSubjectId": other]]])
        XCTAssertTrue(UJingRecharge.items(options, ticket: ticket).isEmpty)
        XCTAssertFalse(ticket.acceptsOrder(result(["serviceSubjectId": other])))
        XCTAssertFalse(ticket.acceptsOrder(result(["payInfo": ["serviceSubjectId": other]])))
        data["serviceSubjectName"] = "天津工业大学.天津工业大学"
        XCTAssertNil(UJingRecharge.Ticket(result(data)))
        data["serviceSubjectName"] = nil
        XCTAssertNil(UJingRecharge.Ticket(result(data)))
        data["serviceSubjectName"] = "天津工业大学"
        data["serviceSubjectId"] = other
        XCTAssertNil(UJingRecharge.Ticket(result(data)))
        data["serviceSubjectId"] = nil
        XCTAssertNil(UJingRecharge.Ticket(result(data)))
        data["serviceSubjectId"] = String(id)
        XCTAssertNotNil(UJingRecharge.Ticket(result(data)))
        data["isDisable"] = 1
        XCTAssertNil(UJingRecharge.Ticket(result(data)))
    }

    // MARK: - 档位

    func testParsesItemsAndSortsByPrice() {
        let json: [String: Any] = [
            "list": [
                ["id": 2, "price": 5000, "giftAmount": 200],
                ["id": 1, "price": 2000, "giftAmount": 0],
                ["id": 3, "price": 10000, "giftAmount": 800],
            ],
        ]
        let items = UJingRecharge.items(result(json))
        XCTAssertEqual(items.map(\.id), [1, 2, 3], "按金额从小到大")
        XCTAssertEqual(items[0].priceText, "20.00 元")
        XCTAssertEqual(items[0].titleText, "充 20.00 元")
        XCTAssertEqual(items[1].titleText, "充 50.00 元 · 送 2.00 元")
        XCTAssertEqual(items[1].totalFen, 5200)
    }

    func testSkipsItemsWithoutIDOrPrice() {
        let json: [String: Any] = [
            "list": [
                ["id": 0, "price": 100],
                ["id": 5, "price": 0],
                ["id": 6, "price": 300],
            ],
        ]
        XCTAssertEqual(UJingRecharge.items(result(json)).map(\.id), [6])
    }

    func testEmptyOnFailure() {
        let failed = UJingAPI.UJingResult(code: 1002, message: "请求参数验证失败", data: nil)
        XCTAssertTrue(UJingRecharge.items(failed).isEmpty)
    }

    // MARK: - 支付状态（2 = 已支付）

    func testPaidWhenStatusIsTwo() {
        XCTAssertTrue(UJingRecharge.paid(result(["status": "2"])))
        XCTAssertTrue(UJingRecharge.paid(result(["status": 2])))
    }

    func testNotPaidForOtherStatuses() {
        for status in ["0", "1", "3", "4"] {
            XCTAssertFalse(UJingRecharge.paid(result(["status": status])), status)
        }
    }

    /// 订单接口成功是 "3"，充值接口是 "2"——写测试钉住这个差异
    func testOrderStatusThreeIsNotRechargePaid() {
        XCTAssertFalse(UJingRecharge.paid(result(["status": "3"])))
        XCTAssertTrue(AlipayLauncher.isPaid(result(["status": "3"])))
    }

    // MARK: - 支付参数

    func testPayInfoNested() {
        let pay = UJingRecharge.payInfo(result([
            "payInfo": ["orderInfo": "app_id=1&sign=x"],
        ]))
        XCTAssertEqual(pay.orderInfo, "app_id=1&sign=x")
    }

    func testPayInfoAsString() {
        let pay = UJingRecharge.payInfo(result([
            "payInfo": #"{"orderInfo":"app_id=2"}"#,
        ]))
        XCTAssertEqual(pay.orderInfo, "app_id=2")
    }

    func testPayInfoAbsent() {
        let pay = UJingRecharge.payInfo(result(["ok": true]))
        XCTAssertTrue(pay.orderInfo.isEmpty)
        XCTAssertTrue(pay.url.isEmpty)
    }

    // 合成链接，验证网页支付、包装地址与 App 支付参数的分流。
    func testRechargeCheckout() {
        let web = "https://openapi.alipay.com/gateway.do?method=alipay.trade.wap.pay&app_id=1&biz_content=%7B%7D&sign=x%2By"
        let wrapped = "alipays://platformapi/startapp?appId=20000067&url=" + (web.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")
        XCTAssertEqual(UJingRecharge.checkoutURL(result(["payInfo": ["url": web]]))?.absoluteString, web)
        XCTAssertEqual(UJingRecharge.checkoutURL(result(["url": wrapped]))?.absoluteString, web)
        XCTAssertNil(UJingRecharge.checkoutURL(result(["orderInfo": "app_id=1&sign=demo"])))
        for invalid in [
            web.replacingOccurrences(of: ".wap.", with: ".app."),
            web.replacingOccurrences(of: ".com/", with: ".com.example.org/"),
            web.replacingOccurrences(of: "https:", with: "http:"),
            web + "&method=other",
            "alipays://platformapi/startapp?appId=20000067&url=app_id%3D1%26sign%3Dx",
            "https://mclient.alipay.com/cashier/mobilepay.htm"
        ] {
            XCTAssertNil(UJingRecharge.checkoutURL(result(["url": invalid])))
        }
    }
    // 合成订单，仅核对 SDK 入参，不发起支付。
    func testRechargePreservesSignedSDKOrder() {
        let order = "app_id=1&method=alipay.trade.app.pay&biz_content=%7B%7D&sign=x%2By"
        for data in [["payInfo": ["orderInfo": order]] as [String: Any],
                     ["payInfo": ["orderStr": order]], ["payInfo": order]] {
            XCTAssertEqual(UJingRecharge.sdkOrder(result(data)), order)
        }
        XCTAssertNil(UJingRecharge.sdkOrder(result(["orderInfo": "method=alipay.trade.app.pay"])))
        XCTAssertNil(UJingRecharge.sdkOrder(result(["orderInfo": order + "&sign=y"])))
    }
}
