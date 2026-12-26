import XCTest

final class AIBOfflineJourneysUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: - Journey 1: Read John 1 (AIBM), Mark 16 brackets + footnote, Galatians 5 AIBM vs AIBL

    @MainActor
    func testJourney1_ReaderMark16BracketsAndEditionSwitch() throws {
        let app = launchCleanApp()

        // Given the app launches cleanly on John 1 (AIBM)
        let bookChapterButton = app.buttons["reader.bookChapterButton"]
        let editionButton = app.buttons["reader.editionButton"]
        XCTAssertTrue(bookChapterButton.waitForExistence(timeout: 8))
        XCTAssertTrue(bookChapterButton.label.contains("John 1"))
        XCTAssertTrue(editionButton.label.contains("AIBM"))

        let johnVerse1 = app.buttons["reader.verse.1"]
        XCTAssertTrue(johnVerse1.waitForExistence(timeout: 5))
        XCTAssertTrue(johnVerse1.label.contains("Word"))

        // When jumping to Mark 16 via the Book & Chapter picker
        openBookAndChapter(app: app, bookQuery: "Mark", bookCode: "MRK", chapter: 16)
        XCTAssertTrue(bookChapterButton.waitForExistence(timeout: 5))
        XCTAssertTrue(bookChapterButton.label.contains("Mark 16"))

        // Then verse 9 contains [[ and the bottom * manuscript footnote appears
        let markVerse9 = scrollUntilExists(app.buttons["reader.verse.9"], in: app, maxSwipes: 6)
        XCTAssertTrue(markVerse9.exists, "Expected Mark 16:9 to exist")
        XCTAssertTrue(markVerse9.label.contains("[["), "Expected Mark 16:9 to preserve [[ bracket marker, got: \(markVerse9.label)")

        let footnotePredicate = NSPredicate(format: "label CONTAINS %@", "Earliest extant Greek manuscripts")
        let footnoteText = scrollUntilExists(
            app.staticTexts.containing(footnotePredicate).firstMatch,
            in: app,
            maxSwipes: 8
        )
        XCTAssertTrue(footnoteText.exists, "Expected Mark 16 manuscript footnote at bottom")

        // When jumping to Galatians 5 in AIBM and then switching to AIBL
        openBookAndChapter(app: app, bookQuery: "Galatians", bookCode: "GAL", chapter: 5)
        XCTAssertTrue(bookChapterButton.waitForExistence(timeout: 5))
        XCTAssertTrue(bookChapterButton.label.contains("Galatians 5"))

        let galVerse1AIBM = app.buttons["reader.verse.1"]
        XCTAssertTrue(galVerse1AIBM.waitForExistence(timeout: 5))
        let aibmVerse1Text = galVerse1AIBM.label

        editionButton.tap()
        let aiblCard = app.buttons["editionPicker.edition.AIBL"]
        XCTAssertTrue(aiblCard.waitForExistence(timeout: 5))
        aiblCard.tap()

        XCTAssertTrue(editionButton.waitForExistence(timeout: 5))
        XCTAssertTrue(editionButton.label.contains("AIBL"))

        let galVerse1AIBL = app.buttons["reader.verse.1"]
        XCTAssertTrue(galVerse1AIBL.waitForExistence(timeout: 5))
        let aiblVerse1Text = galVerse1AIBL.label
        XCTAssertNotEqual(aibmVerse1Text, aiblVerse1Text, "AIBL Galatians 5:1 should differ from AIBM")
    }

    // MARK: - Journey 2: Highlight + Bookmark Note -> Saved Tab (Bookmarks & Highlights) -> Jump Back

    @MainActor
    func testJourney2_VerseActionsSyncToSavedAndJumpBack() throws {
        let app = launchCleanApp()

        // Given John 1:1 in Reader
        let johnVerse1 = app.buttons["reader.verse.1"]
        XCTAssertTrue(johnVerse1.waitForExistence(timeout: 8))
        johnVerse1.tap()

        // When applying Amber Gold highlight and saving a bookmark note
        let sheetHeader = app.staticTexts["verseAction.header"]
        XCTAssertTrue(sheetHeader.waitForExistence(timeout: 5))
        XCTAssertTrue(sheetHeader.label.contains("John 1:1"))

        let goldButton = app.buttons["verseAction.highlight.gold"]
        XCTAssertTrue(goldButton.waitForExistence(timeout: 5))
        goldButton.tap()

        let noteField = app.descendants(matching: .any)["verseAction.noteField"].firstMatch
        XCTAssertTrue(noteField.waitForExistence(timeout: 5))
        noteField.tap()
        noteField.typeText("Logos reflection")

        let saveBookmarkButton = app.buttons["verseAction.saveBookmarkButton"]
        XCTAssertTrue(saveBookmarkButton.waitForExistence(timeout: 5))
        saveBookmarkButton.tap()

        let closeButton = app.buttons["verseAction.closeButton"]
        XCTAssertTrue(closeButton.waitForExistence(timeout: 5))
        closeButton.tap()

        // Navigate Reader to John 2 so jumping back from Saved visibly changes the chapter
        let nextChapterButton = app.buttons["reader.nextChapterButton"]
        XCTAssertTrue(nextChapterButton.waitForExistence(timeout: 5))
        nextChapterButton.tap()
        let bookChapterButton = app.buttons["reader.bookChapterButton"]
        XCTAssertTrue(bookChapterButton.label.contains("John 2"))

        // When opening Saved tab, both Bookmarks and Highlights segments reflect John 1:1
        tabButton(app, title: "Saved").tap()
        XCTAssertTrue(app.descendants(matching: .any)["saved.screen"].waitForExistence(timeout: 5))

        let bookmarkRow = app.buttons["saved.bookmark.row.JHN.1.1"]
        XCTAssertTrue(bookmarkRow.waitForExistence(timeout: 5))
        let notePredicate = NSPredicate(format: "label CONTAINS %@", "Logos reflection")
        XCTAssertTrue(app.staticTexts.containing(notePredicate).firstMatch.exists)

        let segmentPicker = app.segmentedControls.firstMatch
        XCTAssertTrue(segmentPicker.waitForExistence(timeout: 5))
        segmentPicker.buttons["Highlights"].tap()

        let highlightRow = app.buttons["saved.highlight.row.JHN.1.1"]
        XCTAssertTrue(highlightRow.waitForExistence(timeout: 5))

        // And tapping the Saved row jumps back to John 1:1 in Reader
        highlightRow.tap()
        XCTAssertTrue(bookChapterButton.waitForExistence(timeout: 5))
        XCTAssertTrue(bookChapterButton.label.contains("John 1"))
        XCTAssertTrue(app.buttons["reader.verse.1"].waitForExistence(timeout: 5))
    }

    // MARK: - Journey 3: Offline Search -> Ecclesiastes 12:6 -> Reader Jump

    @MainActor
    func testJourney3_OfflineSearchSilverCordJumpsToEcclesiastes12() throws {
        let app = launchCleanApp()

        // Given Search tab
        tabButton(app, title: "Search").tap()
        let queryField = app.textFields["search.queryField"]
        XCTAssertTrue(queryField.waitForExistence(timeout: 5))

        // When searching "silver cord"
        queryField.tap()
        queryField.typeText("silver cord")

        let hitButton = app.buttons["search.hit.ECC.12.6"]
        XCTAssertTrue(hitButton.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["search.resultCount"].exists)

        // Then tapping the hit opens Ecclesiastes 12 in Reader
        hitButton.tap()

        let bookChapterButton = app.buttons["reader.bookChapterButton"]
        XCTAssertTrue(bookChapterButton.waitForExistence(timeout: 5))
        XCTAssertTrue(bookChapterButton.label.contains("Ecclesiastes 12"))

        let targetVerse = scrollUntilExists(app.buttons["reader.verse.6"], in: app, maxSwipes: 5)
        XCTAssertTrue(targetVerse.exists)
        XCTAssertTrue(targetVerse.label.contains("silver cord"))
    }

    // MARK: - Journey 4: Plans Tab -> Start Letters of Grace in 7 Days -> Read Day 1 -> Mark Complete

    @MainActor
    func testJourney4_StartLettersOfGraceAndMarkDay1CompleteFromReaderBanner() throws {
        let app = launchCleanApp()

        // Given Plans tab
        tabButton(app, title: "Plans").tap()
        XCTAssertTrue(app.descendants(matching: .any)["plans.screen"].waitForExistence(timeout: 5))

        // When starting Letters of Grace in 7 Days
        let startPredicate = NSPredicate(format: "label == %@", "Start Letters of Grace in 7 Days")
        let startButton = scrollUntilHittable(
            app.buttons.matching(startPredicate).firstMatch,
            in: app,
            maxSwipes: 4
        )
        XCTAssertTrue(startButton.exists)
        startButton.tap()

        let readNextPredicate = NSPredicate(format: "label CONTAINS %@", "Read Day 1")
        let readNextButton = app.buttons.matching(readNextPredicate).firstMatch
        XCTAssertTrue(readNextButton.waitForExistence(timeout: 5))
        readNextButton.tap()

        // Then Reader opens Galatians 1 with the active plan completion banner
        let bookChapterButton = app.buttons["reader.bookChapterButton"]
        XCTAssertTrue(bookChapterButton.waitForExistence(timeout: 5))
        XCTAssertTrue(bookChapterButton.label.contains("Galatians 1"))

        let markCompleteButton = app.buttons["reader.markPlanCompleteButton"]
        XCTAssertTrue(markCompleteButton.waitForExistence(timeout: 5))
        markCompleteButton.tap()

        let completedBadge = app.descendants(matching: .any)["reader.planCompletedBadge"].firstMatch
        XCTAssertTrue(completedBadge.waitForExistence(timeout: 5))
    }

    // MARK: - Tab Chrome, Light/Dark Appearance, and Zero Horizontal Overflow

    @MainActor
    func testAllFourTabsBoundedHeadersAndAppearanceToggleWithoutHorizontalOverflow() throws {
        let app = launchCleanApp()
        let windowWidth = app.windows.firstMatch.frame.width

        // Read tab + toggle Dark mode and back to Light
        let typographyButton = app.buttons["reader.typographyButton"]
        XCTAssertTrue(typographyButton.waitForExistence(timeout: 8))
        XCTAssertLessThanOrEqual(typographyButton.frame.maxX, windowWidth + 1.0)
        typographyButton.tap()

        let appearancePicker = app.segmentedControls["typography.appearancePicker"]
        XCTAssertTrue(appearancePicker.waitForExistence(timeout: 5))
        appearancePicker.buttons["Dark"].tap()
        appearancePicker.buttons["Light"].tap()

        let closeTypography = app.buttons["typography.closeButton"]
        XCTAssertTrue(closeTypography.waitForExistence(timeout: 5))
        closeTypography.tap()

        // Check Search, Saved, Plans tabs render bounded within viewport width
        tabButton(app, title: "Search").tap()
        let queryField = app.textFields["search.queryField"]
        XCTAssertTrue(queryField.waitForExistence(timeout: 5))
        XCTAssertLessThanOrEqual(queryField.frame.maxX, windowWidth + 1.0)

        tabButton(app, title: "Saved").tap()
        let savedPicker = app.segmentedControls.firstMatch
        XCTAssertTrue(savedPicker.waitForExistence(timeout: 5))
        XCTAssertLessThanOrEqual(savedPicker.frame.maxX, windowWidth + 1.0)

        tabButton(app, title: "Plans").tap()
        let plansRow = app.buttons["Start Gospels in 30 Days"]
        XCTAssertTrue(plansRow.waitForExistence(timeout: 5))
        XCTAssertLessThanOrEqual(plansRow.frame.maxX, windowWidth + 1.0)
    }

    // MARK: - Journey 5: First-Run Onboarding -> Clean Reading -> Multi-Verse Highlight Sync

    @MainActor
    func testJourney5_FirstRunOnboardingAndCleanReadingMultiVerseSelect() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-UITestResetUserDB", "-UITestShowOnboarding"]
        app.launch()

        // Stage 1: Verify OnboardingView appears
        let closeButton = app.buttons["onboarding.closeButton"]
        let primaryButton = app.buttons["onboarding.primaryButton"]
        let stepIndicator = app.staticTexts["onboarding.stepIndicator"]
        XCTAssertTrue(closeButton.waitForExistence(timeout: 8))
        XCTAssertTrue(primaryButton.waitForExistence(timeout: 5))
        XCTAssertEqual(stepIndicator.label, "1 of 3")

        // Advance stages 1 -> 2 -> 3
        primaryButton.tap()
        XCTAssertTrue(app.staticTexts["2 of 3"].waitForExistence(timeout: 5))

        primaryButton.tap()
        XCTAssertTrue(app.staticTexts["3 of 3"].waitForExistence(timeout: 5))

        let websiteLink = app.descendants(matching: .any)["onboarding.websiteLink"].firstMatch
        XCTAssertTrue(websiteLink.waitForExistence(timeout: 5))
        XCTAssertTrue(websiteLink.label.contains("Visit aibproject.org"))
        XCTAssertTrue(primaryButton.label.contains("Start Reading"))

        // Tap "Start Reading" to enter Read tab on John 1
        primaryButton.tap()

        let bookChapterButton = app.buttons["reader.bookChapterButton"]
        XCTAssertTrue(bookChapterButton.waitForExistence(timeout: 5))
        XCTAssertTrue(bookChapterButton.label.contains("John 1"))

        let verse1 = app.buttons["reader.verse.1"]
        let verse2 = app.buttons["reader.verse.2"]
        XCTAssertTrue(verse1.waitForExistence(timeout: 5))
        XCTAssertTrue(verse2.waitForExistence(timeout: 5))

        // Arm multi-verse selection, select verses 1 and 2, apply Amber Gold highlight
        let multiSelectButton = app.buttons["reader.multiSelectButton"]
        XCTAssertTrue(multiSelectButton.waitForExistence(timeout: 5))
        multiSelectButton.tap()

        verse1.tap()
        verse2.tap()

        let multiSelectBar = app.descendants(matching: .any)["reader.multiSelectBar"].firstMatch
        XCTAssertTrue(multiSelectBar.waitForExistence(timeout: 5))

        let goldButton = app.buttons["reader.multiSelect.highlight.gold"]
        XCTAssertTrue(goldButton.waitForExistence(timeout: 5))
        goldButton.tap()

        // Verify selection clears cleanly
        let clearedPredicate = NSPredicate(format: "exists == false")
        let clearedExpectation = expectation(for: clearedPredicate, evaluatedWith: multiSelectBar)
        wait(for: [clearedExpectation], timeout: 5)
        XCTAssertEqual(multiSelectButton.value as? String, "Inactive")

        // Verify multi-verse highlights synced to Saved -> Highlights
        tabButton(app, title: "Saved").tap()
        let segmentPicker = app.segmentedControls.firstMatch
        XCTAssertTrue(segmentPicker.waitForExistence(timeout: 5))
        segmentPicker.buttons["Highlights"].tap()
        XCTAssertTrue(app.buttons["saved.highlight.row.JHN.1.1"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["saved.highlight.row.JHN.1.2"].waitForExistence(timeout: 5))
    }

    // MARK: - Helpers

    @MainActor
    private func launchCleanApp() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-UITestResetUserDB"]
        app.launch()
        return app
    }

    @MainActor
    private func tabButton(_ app: XCUIApplication, title: String) -> XCUIElement {
        let tabBarButton = app.tabBars.buttons[title]
        if tabBarButton.exists {
            return tabBarButton
        }
        return app.buttons[title]
    }

    @MainActor
    private func openBookAndChapter(
        app: XCUIApplication,
        bookQuery: String,
        bookCode: String,
        chapter: Int
    ) {
        let bookChapterButton = app.buttons["reader.bookChapterButton"]
        XCTAssertTrue(bookChapterButton.waitForExistence(timeout: 5))
        bookChapterButton.tap()

        let searchField = app.textFields["bookPicker.searchField"]
        XCTAssertTrue(searchField.waitForExistence(timeout: 5))
        searchField.tap()
        searchField.typeText(bookQuery)

        let bookRow = app.buttons["bookPicker.book.\(bookCode)"]
        XCTAssertTrue(bookRow.waitForExistence(timeout: 5))
        bookRow.tap()

        let chapterButton = app.buttons["bookPicker.chapter.\(chapter)"]
        XCTAssertTrue(chapterButton.waitForExistence(timeout: 5))
        chapterButton.tap()
    }

    @MainActor
    private func scrollUntilExists(
        _ element: XCUIElement,
        in app: XCUIApplication,
        maxSwipes: Int
    ) -> XCUIElement {
        if element.exists {
            return element
        }
        let scrollContainer = app.scrollViews.firstMatch
        for _ in 0..<maxSwipes {
            scrollContainer.swipeUp()
            if element.exists {
                return element
            }
        }
        return element
    }

    @MainActor
    private func scrollUntilHittable(
        _ element: XCUIElement,
        in app: XCUIApplication,
        maxSwipes: Int
    ) -> XCUIElement {
        if element.waitForExistence(timeout: 5) && element.isHittable {
            return element
        }
        for _ in 0..<maxSwipes {
            app.swipeUp()
            if element.exists && element.isHittable {
                return element
            }
        }
        return element
    }
}
