import XCTest

final class AIBBibleAppUITests: XCTestCase {
    @MainActor
    func testAppLaunchPlaceholder() throws {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.staticTexts["Axiom Interpretive Bible"].waitForExistence(timeout: 5))
    }
}
