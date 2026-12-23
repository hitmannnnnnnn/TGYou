import XCTest
@testable import TGYou

final class DemoSessionTests: XCTestCase {
    func testSyntheticLoginRouting() {
        XCTAssertEqual(DemoRoute.resolve(" TGYou-Demo ", "CampusDemo"), .preview)
        XCTAssertEqual(DemoRoute.resolve("tgyou-demo", "wrong"), .invalid)
        XCTAssertEqual(DemoRoute.resolve("other", "CampusDemo"), .school)
    }

    func testOnlyAcademicShortcutsUseSchool() {
        let mixed = DemoSession(liveSchool: true)
        let offline = DemoSession()
        XCTAssertEqual((0...8).filter { mixed.usesSchool($0) }, [0, 6, 7])
        XCTAssertFalse((0...8).contains { offline.usesSchool($0) })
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
