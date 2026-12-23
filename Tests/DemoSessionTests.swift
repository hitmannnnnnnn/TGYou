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

    @MainActor
    func testSyntheticSessionIsolation() async {
        let session = DemoSession()
        let washer = WasherOrderState()
        washer.demo = session
        washer.loadSample()
        await washer.createOrder()
        await washer.createOrder()
        XCTAssertEqual(session.balance, 18)
        XCTAssertEqual(session.washerOrders.count, 1)
        let water = WaterTakeState()
        water.demo = session
        water.loadSample()
        await water.takeWater(model: AppModel())
        XCTAssertEqual(session.balance, 17)
        XCTAssertEqual(session.waterOrders.count, 1)
        let other = DemoSession()
        XCTAssertEqual(other.balance, 20)
        XCTAssertTrue(other.washerOrders.isEmpty)
        XCTAssertTrue(other.waterOrders.isEmpty)
        let parcels = ExpressModel(simulated: true)
        await parcels.refresh()
        XCTAssertEqual(parcels.identity, "DEMO")
        XCTAssertEqual(parcels.parcels?.first?.number, "DEMO")
    }
}
