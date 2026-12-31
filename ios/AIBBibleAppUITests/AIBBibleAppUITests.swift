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

    @MainActor
    func testTapAndScrollDoNotOpenDrawer_HoldOpensSelectionAndBookmarkDrawer() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-UITestResetUserDB"]
        app.launch()

        let bookButton = app.buttons["reader.bookChapterButton"]
        XCTAssertTrue(bookButton.waitForExistence(timeout: 8))

        let chapterTextView = app.textViews.firstMatch
        XCTAssertTrue(chapterTextView.waitForExistence(timeout: 5))

        // 1. Single tap on scripture text must NOT open the bookmark/notes drawer
        let tapPoint = app.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.25))
        tapPoint.tap()
        let sheetHeader = app.staticTexts["verseAction.header"]
        XCTAssertFalse(
            sheetHeader.waitForExistence(timeout: 1.5),
            "Single tap on scripture must not open VerseActionSheet"
        )

        // 2. Scrolling must NOT open the bookmark/notes drawer
        chapterTextView.swipeUp()
        XCTAssertFalse(
            sheetHeader.waitForExistence(timeout: 1.0),
            "Scrolling scripture must not open VerseActionSheet"
        )
        chapterTextView.swipeDown()

        // 3. Press-and-hold then drag straight down extends selection across lines/verses
        //    without scrolling the page away.
        let holdPoint = app.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.25))
        let straightDownPoint = app.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.45))
        holdPoint.press(forDuration: 0.75, thenDragTo: straightDownPoint)

        let textSelectBar = app.descendants(matching: .any)["reader.textSelectBar"].firstMatch
        XCTAssertTrue(
            textSelectBar.waitForExistence(timeout: 5),
            "Press-and-hold then drag straight down should reveal reader.textSelectBar"
        )
        XCTAssertTrue(
            app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "John 1:1")).firstMatch.exists,
            "Selection label should start at John 1:1"
        )
        XCTAssertTrue(
            app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "\u{2013}")).firstMatch.exists,
            "Dragging straight down should extend selection across multiple verses (range dash)"
        )

        let bookmarkButton = app.buttons["reader.textSelect.bookmarkButton"]
        XCTAssertTrue(bookmarkButton.waitForExistence(timeout: 3))

        // Capture screenshot of the floating selection bar with Bookmark pill + highlight swatches
        let selectionShot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        selectionShot.name = "01_text_selection_bar"
        selectionShot.lifetime = .keepAlways
        add(selectionShot)

        // 4. Highlighting from the selection bar applies and clears selection cleanly
        let goldSwatch = app.buttons["reader.textSelect.highlight.gold"]
        XCTAssertTrue(goldSwatch.waitForExistence(timeout: 3))
        goldSwatch.tap()

        let barGone = NSPredicate(format: "exists == false")
        let barGoneExp = expectation(for: barGone, evaluatedWith: textSelectBar)
        wait(for: [barGoneExp], timeout: 5)

        // 5. Press-and-hold again and tap Bookmark pill -> opens Bookmark & Note drawer
        holdPoint.press(forDuration: 1.0)
        XCTAssertTrue(textSelectBar.waitForExistence(timeout: 5))
        XCTAssertTrue(bookmarkButton.waitForExistence(timeout: 3))
        bookmarkButton.tap()

        XCTAssertTrue(
            sheetHeader.waitForExistence(timeout: 5),
            "Tapping Bookmark in the selection bar should open VerseActionSheet"
        )

        let drawerShot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        drawerShot.name = "02_bookmark_note_drawer"
        drawerShot.lifetime = .keepAlways
        add(drawerShot)
    }
}
