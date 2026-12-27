import XCTest
@testable import TGYou

/// 以下为合成响应，只验证状态转换，不代表真机抓包。
final class UJingProgressTests: XCTestCase {
    private func response(_ data: Any) -> UJingAPI.UJingResult {
        .init(code: 0, message: "", data: data)
    }

    func testWaterNameRequiresMatchingOrderOrDevice() {
        let orders = UJingModels.waterOrders(response([
            ["id": 2, "storeName": "合成乙", "deviceId": "other"],
            ["id": 1, "storeName": "合成甲"]
        ]))
        var machine = SavedDispenser(id: "synthetic", name: "本机")
        machine.resolve(orders)
        XCTAssertEqual(machine.name, "本机")
        machine.pendingOrder = "1"
        machine.resolve(orders)
        XCTAssertEqual(machine.name, "合成甲")
        XCTAssertNil(machine.pendingOrder)
        var other = SavedDispenser(id: "other", name: "本机")
        other.resolve(orders)
        XCTAssertEqual(other.name, "合成乙")
    }

    func testTimeoutEvenIfPaid() throws {
        for status in [51, 53] {
            let closed = try XCTUnwrap(WasherProgress.list(response([
                ["orderId": 1, "status": status, "payFlag": 1]
            ]))?.first)
            XCTAssertEqual(closed.statusText, "已取消")
            XCTAssertEqual(WasherProgress.resolve(id: "1", history: [closed], running: nil), .closed(closed))
        }
        let stale = try XCTUnwrap(WasherProgress.list(response([
            ["orderId": "2", "statusRemark": "超时未启动"]
        ]))?.first)
        XCTAssertTrue(stale.closed)
    }

    func testMissingAndMalformedAreDifferent() {
        XCTAssertEqual(WasherProgress.resolve(id: "1", history: [], running: []), .missing)
        XCTAssertNil(WasherProgress.list(response([["status": 50]])))
        XCTAssertNil(WasherProgress.list(.init(code: 1, message: "合成失败", data: [])))
        XCTAssertEqual(WasherProgress.resolve(id: "1", history: [], running: nil), .uncertain)
    }

    func testLiveTimeWinsAndRepeatedValueDoesNotExtendDeadline() throws {
        let history = WasherProgress.list(response([["orderId": 1, "remainTime": 900]]))
        let live = WasherProgress.list(response(["orderId": "1", "remainTime": "610"]), single: true)
        guard case .active(let order) = WasherProgress.resolve(id: "1", history: history, running: live)
        else { return XCTFail("未得到进行中订单") }
        let now = Date()
        let end = try XCTUnwrap(WasherProgress.deadline(order, now: now, previous: nil, lastSeconds: nil))
        XCTAssertEqual(WasherProgress.reminderDelay(until: end, now: now), 310)
        XCTAssertEqual(WasherProgress.deadline(order, now: now.addingTimeInterval(30),
                                               previous: end, lastSeconds: 610), end)
        XCTAssertNil(WasherProgress.reminderDelay(until: end, now: now.addingTimeInterval(311)))
    }

    func testEstimateNeedsActualStartAndDuration() throws {
        var order = try XCTUnwrap(WasherProgress.list(response([
            "orderId": "1", "status": 21, "workTime": 30, "remainTime": 0
        ]), single: true)?.first)
        let start = Date(timeIntervalSince1970: 10000)
        let now = start.addingTimeInterval(60)
        XCTAssertNil(WasherProgress.deadline(order, now: now, previous: nil, lastSeconds: nil))
        order.washStartTime = ISO8601DateFormatter().string(from: start)
        XCTAssertEqual(WasherProgress.deadline(order, now: now, previous: nil, lastSeconds: nil),
                       start.addingTimeInterval(1800))
        order.status = "52"
        XCTAssertTrue(order.closed)
        XCTAssertNil(WasherProgress.deadline(order, now: now, previous: nil, lastSeconds: nil))
    }

    func testMachineAvailability() {
        XCTAssertEqual(WasherOrder.Device(reason: "使用中").availability, "该洗衣机现已被占用")
        XCTAssertEqual(WasherOrder.Device(reason: "检修").availability, "检修")
        XCTAssertEqual(WasherOrder.Device(orderEnabled: true).availability, "可下单")
    }
}

extension UJingProgressTests {
    func testOrderDispenserIdentifiers() {
        XCTAssertEqual(UJingModels.dispenserCode(["cd": " DEV-3 ", "deviceId": 27]), "DEV-3")
        XCTAssertEqual(UJingModels.dispenserCode(["deviceCode": "A_7"]), "A_7")
        XCTAssertEqual(UJingModels.dispenserCode(["deviceId": 42]), "42")
        XCTAssertNil(UJingModels.dispenserCode(["id": 42, "storeName": "示例"]))
        XCTAssertNil(UJingModels.dispenserCode(["deviceId": true, "cd": "0000"]))
        XCTAssertNil(UJingModels.dispenserCode(["deviceId": "A&B"]))
        let rows = UJingModels.waterOrders(response([["id": "12", "cd": "demo-1"], ["id": "13"]]))
        XCTAssertEqual(rows.map { $0.deviceCode }, ["demo-1", ""])
    }
}
