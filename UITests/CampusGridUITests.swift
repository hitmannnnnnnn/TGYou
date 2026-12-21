import XCTest

final class CampusGridUITests: XCTestCase {
    @MainActor
    func testTapAfterReordering() {
        let app = XCUIApplication()
        app.launchArguments = ["-testCampusGrid"]
        app.launch()
        let friends = app.buttons["campus.shortcut.3"]
        let laundry = app.buttons["campus.shortcut.2"]
        XCTAssertTrue(friends.waitForExistence(timeout: 20))
        XCTAssertTrue(laundry.isHittable)
        let target = laundry.frame
        friends.press(forDuration: 0.7, thenDragTo: laundry)
        XCTAssertEqual(friends.frame.midX, target.midX, accuracy: 3)
        XCTAssertEqual(friends.frame.midY, target.midY, accuracy: 3)
        friends.tap()
        let bar = app.navigationBars["好友课表"]
        XCTAssertTrue(bar.waitForExistence(timeout: 6))
        bar.buttons.firstMatch.tap()
        XCTAssertTrue(laundry.waitForExistence(timeout: 6))
        laundry.tap()
        XCTAssertTrue(app.navigationBars["U净"].waitForExistence(timeout: 6))
    }
}
