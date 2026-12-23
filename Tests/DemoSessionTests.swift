import XCTest
@testable import TGYou

final class DemoSessionTests: XCTestCase {
    func testSyntheticLoginRouting() {
        XCTAssertEqual(DemoRoute.resolve(" TGYou-Demo ", "CampusDemo"), .preview)
        XCTAssertEqual(DemoRoute.resolve("tgyou-demo", "wrong"), .invalid)
        XCTAssertEqual(DemoRoute.resolve("other", "CampusDemo"), .school)
    }

    func testSyntheticSessionIsolation() {
        let a = DemoSession()
        a.booking = "示例座位"
        a.checkedIn = true
        a.hidden = 3
        a.wash("标准洗", cost: 3)
        a.wash("重复订单", cost: 3)
        XCTAssertEqual(a.balance, 17)
        a.cancelBooking()
        XCTAssertFalse(a.checkedIn)
        XCTAssertNil(a.booking)
        let b = DemoSession()
        XCTAssertEqual(b.balance, 20)
        XCTAssertTrue(b.laundry.isEmpty)
        XCTAssertEqual(b.hidden, 0)
    }
}
