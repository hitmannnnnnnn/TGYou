import XCTest

final class CampusGridUITests: XCTestCase {
    @MainActor
    func testLoginHidesPayment() {
        let app = XCUIApplication()
        app.launchArguments = ["-testCampusGrid"]
        app.launch()
        let card = app.buttons["home.power"]
        XCTAssertTrue(card.waitForExistence(timeout: 20))
        card.tap()
        XCTAssertTrue(app.textFields["学号"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["power.payment"].exists)
    }

    @MainActor
    func testPowerPaymentInstructionsAndCancel() {
        let app = XCUIApplication()
        app.launchArguments = ["-testCampusGrid", "-testPowerBinding"]
        app.launch()
        let card = app.buttons["home.power"]
        XCTAssertTrue(card.waitForExistence(timeout: 20))
        card.tap()
        let pay = app.buttons["power.payment"]
        XCTAssertTrue(pay.waitForExistence(timeout: 8))
        pay.tap()
        let alert = app.alerts["电费缴纳"]
        XCTAssertTrue(alert.waitForExistence(timeout: 6))
        XCTAssertTrue(alert.buttons["打开企业微信"].exists)
        alert.buttons["取消"].tap()
        XCTAssertTrue(app.navigationBars["宿舍电费"].exists)
    }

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
        let done = app.buttons["campus.done"]
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        done.tap()
        XCTAssertFalse(done.exists)
        XCTAssertFalse(app.buttons["campus.remove.3"].exists)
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
