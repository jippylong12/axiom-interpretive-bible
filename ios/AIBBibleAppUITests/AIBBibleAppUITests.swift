import XCTest

final class AIBBibleAppUITests: XCTestCase {
    @MainActor
    func testAppLaunchesIntoFourTabShell() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-UITestResetUserDB"]
        app.launch()

        XCTAssertTrue(app.tabBars.buttons["Read"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.tabBars.buttons["Search"].exists)
        XCTAssertTrue(app.tabBars.buttons["Saved"].exists)
        XCTAssertTrue(app.tabBars.buttons["Plans"].exists)
        XCTAssertTrue(app.buttons["reader.bookChapterButton"].waitForExistence(timeout: 5))
    }
}
