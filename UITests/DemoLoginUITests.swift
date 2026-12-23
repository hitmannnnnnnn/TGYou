import XCTest

final class DemoLoginUITests: XCTestCase {
    @MainActor
    func testSyntheticAccountAndExit() {
        let app = XCUIApplication()
        app.launch()
        let skip = app.buttons["跳过"]
        if skip.waitForExistence(timeout: 4), skip.isHittable { skip.tap() }
        let account = app.textFields["学号"]
        XCTAssertTrue(account.waitForExistence(timeout: 10))
        account.tap()
        account.typeText("tgyou-demo")
        let password = app.secureTextFields.firstMatch
        password.tap()
        password.typeText("CampusDemo\n")
        let exit = app.buttons["demo.exit"]
        XCTAssertTrue(exit.waitForExistence(timeout: 10))
        let seats = app.buttons["campus.shortcut.1"]
        XCTAssertTrue(seats.waitForExistence(timeout: 5))
        seats.tap()
        XCTAssertTrue(app.navigationBars["座位预约"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["seat.room.demo-0"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["打开学习通登录"].exists)
        exit.tap()
        XCTAssertTrue(account.waitForExistence(timeout: 5))
        XCTAssertFalse(exit.exists)
    }
}
