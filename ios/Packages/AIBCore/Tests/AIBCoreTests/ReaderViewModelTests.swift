import Foundation
import Testing
@testable import AIBCore

@Suite("ReaderViewModelTests")
@MainActor
struct ReaderViewModelTests {
    private func makeIsolatedDefaults() -> (suiteName: String, defaults: UserDefaults) {
        let suiteName = "reader.vm.test.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        return (suiteName, defaults)
    }

    private func makeTempUserDBPath() -> String {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("aib_user_reader_vm_\(UUID().uuidString).sqlite")
            .path
    }

    @Test("Given default launch state, ReaderViewModel loads AIBM (clear-modern) JHN 1 and persists location, fontScale, flowing mode, and appearance across reloads")
    func defaultLaunchAndPersistenceAcrossReloads() throws {
        let (suiteName, defaults) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let tempUserPath = makeTempUserDBPath()
        defer { try? FileManager.default.removeItem(atPath: tempUserPath) }

        let dbManager = try AIBDatabaseManager(userPath: tempUserPath)
        let scriptureRepo = GRDBScriptureRepository(databaseManager: dbManager)
        let annotationRepo = GRDBAnnotationRepository(databaseManager: dbManager)
        let prefsStore = UserDefaultsReaderPrefsStore(userDefaults: defaults)
        let planRepo = GRDBReadingPlanRepository(databaseManager: dbManager)

        let viewModel = ReaderViewModel(
            scriptureRepository: scriptureRepo,
            annotationRepository: annotationRepo,
            prefsStore: prefsStore,
            readingPlanRepository: planRepo
        )

        #expect(viewModel.currentEdition?.slug == "clear-modern")
        #expect(viewModel.currentEdition?.shortCode == "AIBM")
        #expect(viewModel.editions.count == 6)
        #expect(viewModel.books.count >= 30)
        #expect(viewModel.currentPayload?.book.code == "JHN")
        #expect(viewModel.currentPayload?.chapter == 1)
        #expect(viewModel.currentPayload?.verses.count == 51)
        #expect(viewModel.isUnavailableInPreviewEdition == false)
        #expect(viewModel.fontScale == 1.0)
        #expect(viewModel.isFlowingParagraphMode == false)
        #expect(viewModel.appearanceMode == .system)

        // Update location & typography settings
        viewModel.openLocation(bookCode: "ROM", chapter: 8)
        viewModel.setFontScale(1.30)
        viewModel.toggleFlowingMode()
        viewModel.setAppearanceMode(.dark)

        // Reload a fresh ReaderViewModel sharing the same prefs store
        let reloaded = ReaderViewModel(
            scriptureRepository: scriptureRepo,
            annotationRepository: annotationRepo,
            prefsStore: prefsStore,
            readingPlanRepository: planRepo
        )

        #expect(reloaded.currentEdition?.slug == "clear-modern")
        #expect(reloaded.currentPayload?.book.code == "ROM")
        #expect(reloaded.currentPayload?.chapter == 8)
        #expect(reloaded.fontScale == 1.30)
        #expect(reloaded.isFlowingParagraphMode == true)
        #expect(reloaded.appearanceMode == .dark)
    }

    @Test("Given MRK 16 in AIBM, verses 9-20 contain [[...]] and manuscript footnote renders with zero external Bible names")
    func mark16BracketsAndManuscriptFootnoteWithoutExternalNames() throws {
        let (suiteName, defaults) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let tempUserPath = makeTempUserDBPath()
        defer { try? FileManager.default.removeItem(atPath: tempUserPath) }

        let dbManager = try AIBDatabaseManager(userPath: tempUserPath)
        let viewModel = ReaderViewModel(
            scriptureRepository: GRDBScriptureRepository(databaseManager: dbManager),
            annotationRepository: GRDBAnnotationRepository(databaseManager: dbManager),
            prefsStore: UserDefaultsReaderPrefsStore(userDefaults: defaults),
            readingPlanRepository: GRDBReadingPlanRepository(databaseManager: dbManager)
        )

        viewModel.openLocation(bookCode: "MRK", chapter: 16)

        let payload = try #require(viewModel.currentPayload)
        #expect(payload.book.code == "MRK")
        #expect(payload.chapter == 16)
        #expect(payload.verses.count == 20)
        #expect(payload.verses.first(where: { $0.verse == 9 })?.text.hasPrefix("[[") == true)
        #expect(payload.verses.first(where: { $0.verse == 20 })?.text.hasSuffix("]]") == true)

        #expect(payload.footnotes.count == 1)
        let footnote = try #require(payload.footnotes.first)
        #expect(footnote.verseStart == 9)
        #expect(footnote.verseEnd == 20)
        #expect(footnote.footnoteText.contains("Earliest extant Greek manuscripts"))

        let forbiddenPattern = #"\b(ESV|NIV|KJV|NKJV|NASB|NLT|NABRE|NRSV|CSB|Crossway)\b"#
        let regex = try NSRegularExpression(pattern: forbiddenPattern)
        for edition in viewModel.editions {
            let text = "\(edition.displayName) \(edition.traditionFamily) \(edition.tagline) \(edition.creedSummary)"
            #expect(regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) == nil)
        }
        let footnoteRange = NSRange(footnote.footnoteText.startIndex..., in: footnote.footnoteText)
        #expect(regex.firstMatch(in: footnote.footnoteText, range: footnoteRange) == nil)
    }

    @Test("Previous and next chapter navigation crosses book boundaries and refreshes chapter annotations")
    func crossBookPrevNextNavigationAndAnnotationRefresh() throws {
        let (suiteName, defaults) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let tempUserPath = makeTempUserDBPath()
        defer { try? FileManager.default.removeItem(atPath: tempUserPath) }

        let dbManager = try AIBDatabaseManager(userPath: tempUserPath)
        let annotationRepo = GRDBAnnotationRepository(databaseManager: dbManager)
        let viewModel = ReaderViewModel(
            scriptureRepository: GRDBScriptureRepository(databaseManager: dbManager),
            annotationRepository: annotationRepo,
            prefsStore: UserDefaultsReaderPrefsStore(userDefaults: defaults),
            readingPlanRepository: GRDBReadingPlanRepository(databaseManager: dbManager)
        )

        // Default is JHN 1; goPreviousChapter crosses to the previous book (LUK)
        #expect(viewModel.currentPayload?.book.code == "JHN")
        #expect(viewModel.currentPayload?.chapter == 1)
        viewModel.goPreviousChapter()

        let previousPayload = try #require(viewModel.currentPayload)
        #expect(previousPayload.book.code != "JHN")
        #expect(previousPayload.chapter >= 1)

        // goNextChapter crosses back to JHN 1
        viewModel.goNextChapter()
        #expect(viewModel.currentPayload?.book.code == "JHN")
        #expect(viewModel.currentPayload?.chapter == 1)

        // Add bookmark and highlight externally (simulating VerseActionSheet), then refreshAnnotations()
        try annotationRepo.upsertBookmark(
            editionSlug: "clear-modern",
            bookCode: "JHN",
            chapter: 1,
            verse: 1,
            note: "In the beginning"
        )
        try annotationRepo.setHighlight(
            editionSlug: "clear-modern",
            bookCode: "JHN",
            chapter: 1,
            verse: 1,
            color: .gold
        )

        viewModel.refreshAnnotations()
        #expect(viewModel.chapterBookmarks[1]?.note == "In the beginning")
        #expect(viewModel.chapterHighlights[1]?.color == .gold)
    }

    @Test("Switching AIBM to AIBL on GAL 5 loads distinct text, while switching AIBM to AIBP on 1KI 1 triggers unavailable state and Switch to AIBM recovers immediately")
    func editionSwitchingAndPreviewRecovery() throws {
        let (suiteName, defaults) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let tempUserPath = makeTempUserDBPath()
        defer { try? FileManager.default.removeItem(atPath: tempUserPath) }

        let dbManager = try AIBDatabaseManager(userPath: tempUserPath)
        let viewModel = ReaderViewModel(
            scriptureRepository: GRDBScriptureRepository(databaseManager: dbManager),
            annotationRepository: GRDBAnnotationRepository(databaseManager: dbManager),
            prefsStore: UserDefaultsReaderPrefsStore(userDefaults: defaults),
            readingPlanRepository: GRDBReadingPlanRepository(databaseManager: dbManager)
        )

        // GAL 5 in AIBM -> AIBL
        viewModel.openLocation(bookCode: "GAL", chapter: 5)
        let modernVerse22 = try #require(viewModel.currentPayload?.verses.first { $0.verse == 22 }?.text)

        viewModel.selectEdition(slug: "anchor-literal")
        #expect(viewModel.currentEdition?.shortCode == "AIBL")
        #expect(viewModel.isUnavailableInPreviewEdition == false)
        let literalVerse22 = try #require(viewModel.currentPayload?.verses.first { $0.verse == 22 }?.text)
        #expect(literalVerse22 != modernVerse22)

        // Switch back to AIBM, open 1KI 1, then switch to AIBP (unavailable in preview)
        viewModel.selectEdition(slug: "clear-modern")
        viewModel.openLocation(bookCode: "1KI", chapter: 1)
        #expect(viewModel.currentPayload?.verses.isEmpty == false)
        #expect(viewModel.isUnavailableInPreviewEdition == false)

        viewModel.selectEdition(slug: "patristic-byzantine")
        #expect(viewModel.currentEdition?.shortCode == "AIBP")
        #expect(viewModel.currentPayload?.book.code == "1KI")
        #expect(viewModel.currentPayload?.chapter == 1)
        #expect(viewModel.currentPayload?.verses.isEmpty == true)
        #expect(viewModel.isUnavailableInPreviewEdition == true)

        // 1-tap recovery back to AIBM restores 1KI 1 immediately
        viewModel.switchToMainEdition()
        #expect(viewModel.currentEdition?.shortCode == "AIBM")
        #expect(viewModel.currentPayload?.book.code == "1KI")
        #expect(viewModel.currentPayload?.chapter == 1)
        #expect(viewModel.currentPayload?.verses.isEmpty == false)
        #expect(viewModel.isUnavailableInPreviewEdition == false)
    }

    @Test("Opening a chapter with active plan context and marking it complete persists completion to ReadingPlanRepository")
    func activePlanContextAndMarkChapterComplete() throws {
        let (suiteName, defaults) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let tempUserPath = makeTempUserDBPath()
        defer { try? FileManager.default.removeItem(atPath: tempUserPath) }

        let dbManager = try AIBDatabaseManager(userPath: tempUserPath)
        let planRepo = GRDBReadingPlanRepository(databaseManager: dbManager)
        let viewModel = ReaderViewModel(
            scriptureRepository: GRDBScriptureRepository(databaseManager: dbManager),
            annotationRepository: GRDBAnnotationRepository(databaseManager: dbManager),
            prefsStore: UserDefaultsReaderPrefsStore(userDefaults: defaults),
            readingPlanRepository: planRepo
        )

        viewModel.openLocation(
            bookCode: "GAL",
            chapter: 1,
            highlightVerse: nil,
            planContext: (planId: "letters-grace-7", dayNumber: 1)
        )

        #expect(viewModel.activePlanContext?.planId == "letters-grace-7")
        #expect(viewModel.activePlanContext?.dayNumber == 1)
        #expect(viewModel.activePlanTitle == "Letters of Grace in 7 Days")
        #expect(viewModel.isActivePlanChapterCompleted == false)

        viewModel.markPlanChapterComplete()

        #expect(viewModel.isActivePlanChapterCompleted == true)
        let summaries = try planRepo.listPlans()
        let lettersPlan = try #require(summaries.first { $0.plan.id == "letters-grace-7" })
        #expect(lettersPlan.completedReadingsCount == 1)
    }

    @Test("ReaderScreen verseRowIdentity includes edition, book, chapter, and verse to avoid stale row reuse across chapter switches")
    func readerScreenVerseRowIdentityIncludesChapterContext() {
        let jhn1v1 = ReaderScreen.verseRowIdentity(
            editionSlug: "clear-modern",
            bookCode: "JHN",
            chapter: 1,
            verse: 1
        )
        let jhn2v1 = ReaderScreen.verseRowIdentity(
            editionSlug: "clear-modern",
            bookCode: "JHN",
            chapter: 2,
            verse: 1
        )
        let mrk1v1 = ReaderScreen.verseRowIdentity(
            editionSlug: "clear-modern",
            bookCode: "MRK",
            chapter: 1,
            verse: 1
        )
        let aiblJhn1v1 = ReaderScreen.verseRowIdentity(
            editionSlug: "anchor-literal",
            bookCode: "JHN",
            chapter: 1,
            verse: 1
        )

        #expect(jhn1v1 == "clear-modern-JHN-1-1")
        #expect(jhn1v1 != jhn2v1)
        #expect(jhn1v1 != mrk1v1)
        #expect(jhn1v1 != aiblJhn1v1)
    }

    @Test("Typography settings support wider fontScale (0.75...1.80), lineSpacingMultiplier, clean reading toggles, persistence, and resetTypographyDefaults")
    func richerTypographyCleanReadingAndReset() throws {
        let (suiteName, defaults) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let tempUserPath = makeTempUserDBPath()
        defer { try? FileManager.default.removeItem(atPath: tempUserPath) }

        let dbManager = try AIBDatabaseManager(userPath: tempUserPath)
        let scriptureRepo = GRDBScriptureRepository(databaseManager: dbManager)
        let annotationRepo = GRDBAnnotationRepository(databaseManager: dbManager)
        let prefsStore = UserDefaultsReaderPrefsStore(userDefaults: defaults)
        let planRepo = GRDBReadingPlanRepository(databaseManager: dbManager)

        let viewModel = ReaderViewModel(
            scriptureRepository: scriptureRepo,
            annotationRepository: annotationRepo,
            prefsStore: prefsStore,
            readingPlanRepository: planRepo
        )

        // Defaults
        #expect(viewModel.fontScale == 1.0)
        #expect(viewModel.lineSpacingMultiplier == 1.45)
        #expect(viewModel.showVerseNumbers == true)
        #expect(viewModel.showChapterHeadings == true)

        // Lower & upper fontScale bounds (0.75...1.80) and clamping
        viewModel.setFontScale(0.75)
        #expect(viewModel.fontScale == 0.75)
        viewModel.setFontScale(0.50)
        #expect(viewModel.fontScale == 0.75)
        viewModel.setFontScale(1.80)
        #expect(viewModel.fontScale == 1.80)
        viewModel.setFontScale(2.40)
        #expect(viewModel.fontScale == 1.80)

        // Line spacing bounds (1.10...2.00) and presets
        viewModel.setLineSpacing(1.15)
        #expect(viewModel.lineSpacingMultiplier == 1.15)
        viewModel.setLineSpacing(0.80)
        #expect(viewModel.lineSpacingMultiplier == 1.10)
        viewModel.setLineSpacing(2.50)
        #expect(viewModel.lineSpacingMultiplier == 2.00)
        viewModel.setLineSpacing(1.90)
        #expect(viewModel.lineSpacingMultiplier == 1.90)

        // Clean reading toggles & other typography settings
        viewModel.setShowVerseNumbers(false)
        viewModel.setShowChapterHeadings(false)
        viewModel.toggleFlowingMode()
        viewModel.setAppearanceMode(.dark)

        // Persistence across reload
        let reloaded = ReaderViewModel(
            scriptureRepository: scriptureRepo,
            annotationRepository: annotationRepo,
            prefsStore: prefsStore,
            readingPlanRepository: planRepo
        )
        #expect(reloaded.fontScale == 1.80)
        #expect(reloaded.lineSpacingMultiplier == 1.90)
        #expect(reloaded.showVerseNumbers == false)
        #expect(reloaded.showChapterHeadings == false)
        #expect(reloaded.isFlowingParagraphMode == true)
        #expect(reloaded.appearanceMode == .dark)

        // Reset defaults
        reloaded.resetTypographyDefaults()
        #expect(reloaded.fontScale == 1.0)
        #expect(reloaded.lineSpacingMultiplier == 1.45)
        #expect(reloaded.isFlowingParagraphMode == false)
        #expect(reloaded.showVerseNumbers == true)
        #expect(reloaded.showChapterHeadings == true)
        #expect(reloaded.appearanceMode == .system)

        let afterReset = ReaderViewModel(
            scriptureRepository: scriptureRepo,
            annotationRepository: annotationRepo,
            prefsStore: prefsStore,
            readingPlanRepository: planRepo
        )
        #expect(afterReset.fontScale == 1.0)
        #expect(afterReset.lineSpacingMultiplier == 1.45)
        #expect(afterReset.isFlowingParagraphMode == false)
        #expect(afterReset.showVerseNumbers == true)
        #expect(afterReset.showChapterHeadings == true)
        #expect(afterReset.appearanceMode == .system)
    }

    @Test("Multi-verse selection toggles, applies and clears highlights, and formats copy text without CC0")
    func multiVerseSelectionHighlightAndCopy() async throws {
        let (suiteName, defaults) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let tempUserPath = makeTempUserDBPath()
        defer { try? FileManager.default.removeItem(atPath: tempUserPath) }

        let dbManager = try AIBDatabaseManager(userPath: tempUserPath)
        let viewModel = ReaderViewModel(
            scriptureRepository: GRDBScriptureRepository(databaseManager: dbManager),
            annotationRepository: GRDBAnnotationRepository(databaseManager: dbManager),
            prefsStore: UserDefaultsReaderPrefsStore(userDefaults: defaults),
            readingPlanRepository: GRDBReadingPlanRepository(databaseManager: dbManager)
        )

        #expect(viewModel.isMultiSelectMode == false)
        #expect(viewModel.formattedMultiVerseCopyText().isEmpty)

        // Single verse copy formatting
        viewModel.toggleVerseSelection(1)
        #expect(viewModel.isMultiSelectMode == true)
        #expect(viewModel.selectedVerseNumbers == [1])
        let v1Text = try #require(viewModel.currentPayload?.verses.first(where: { $0.verse == 1 })?.text)
        let singleCopy = viewModel.formattedMultiVerseCopyText()
        #expect(singleCopy == "\(v1Text)\n\u{2014} John 1:1 (AIBM)")
        #expect(!singleCopy.contains("CC0"))

        // Contiguous range copy formatting (out-of-order selection still formats ascending)
        viewModel.toggleVerseSelection(3)
        viewModel.toggleVerseSelection(2)
        let v2Text = try #require(viewModel.currentPayload?.verses.first(where: { $0.verse == 2 })?.text)
        let v3Text = try #require(viewModel.currentPayload?.verses.first(where: { $0.verse == 3 })?.text)
        let contiguousCopy = viewModel.formattedMultiVerseCopyText()
        #expect(contiguousCopy == "\(v1Text) \(v2Text) \(v3Text)\n\u{2014} John 1:1\u{2013}3 (AIBM)")
        #expect(!contiguousCopy.contains("CC0"))

        // Apply gold highlight to selected verses (1, 2, 3) -> refreshes & clears selection
        await viewModel.applyHighlightToSelectedVerses(.gold)
        #expect(viewModel.isMultiSelectMode == false)
        #expect(viewModel.selectedVerseNumbers.isEmpty)
        #expect(viewModel.chapterHighlights[1]?.color == .gold)
        #expect(viewModel.chapterHighlights[2]?.color == .gold)
        #expect(viewModel.chapterHighlights[3]?.color == .gold)

        // Non-contiguous copy formatting (e.g. 1 and 3) & clearing highlight
        viewModel.toggleVerseSelection(3)
        viewModel.toggleVerseSelection(1)
        let nonContiguousCopy = viewModel.formattedMultiVerseCopyText()
        #expect(nonContiguousCopy == "\(v1Text) \(v3Text)\n\u{2014} John 1:1, 3 (AIBM)")
        #expect(!nonContiguousCopy.contains("CC0"))

        // Clear highlight on selected verses (1, 3), leaving 2 intact
        await viewModel.applyHighlightToSelectedVerses(nil)
        #expect(viewModel.isMultiSelectMode == false)
        #expect(viewModel.chapterHighlights[1] == nil)
        #expect(viewModel.chapterHighlights[2]?.color == .gold)
        #expect(viewModel.chapterHighlights[3] == nil)

        // Clear selection directly
        viewModel.toggleVerseSelection(5)
        #expect(viewModel.isMultiSelectMode == true)
        viewModel.clearVerseSelection()
        #expect(viewModel.isMultiSelectMode == false)
        #expect(viewModel.selectedVerseNumbers.isEmpty)
    }

    @Test("Completing onboarding persists across subsequent ReaderViewModel preference saves and relaunch")
    func onboardingCompletionSurvivesReaderMutations() throws {
        let (suiteName, defaults) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let tempUserPath = makeTempUserDBPath()
        defer { try? FileManager.default.removeItem(atPath: tempUserPath) }

        let container = try AppContainer(
            userPath: tempUserPath,
            userDefaults: defaults,
            isUITestIsolated: true
        )
        #expect(container.showOnboarding == true)

        container.completeOnboarding()
        #expect(container.showOnboarding == false)
        #expect(container.prefsStore.load().hasCompletedOnboarding == true)

        // Mutate reader preferences after onboarding dismissal (navigation + typography)
        container.readerViewModel.openLocation(bookCode: "JHN", chapter: 2)
        container.readerViewModel.setFontScale(1.25)
        container.readerViewModel.setShowVerseNumbers(false)

        // Cached preferences inside ReaderViewModel must not overwrite hasCompletedOnboarding back to false
        #expect(container.prefsStore.load().hasCompletedOnboarding == true)

        let relaunched = try AppContainer(
            userPath: tempUserPath,
            userDefaults: defaults,
            isUITestIsolated: true
        )
        #expect(relaunched.showOnboarding == false)
        #expect(relaunched.readerViewModel.currentPayload?.chapter == 2)
        #expect(relaunched.readerViewModel.fontScale == 1.25)
        #expect(relaunched.readerViewModel.showVerseNumbers == false)
    }

    @Test("Word-level and multi-verse drag text selection persists highlight spans and formats clean citations")
    func wordAndMultiVerseTextSelectionAndSpanHighlights() async throws {
        let (suiteName, defaults) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let tempUserPath = makeTempUserDBPath()
        defer { try? FileManager.default.removeItem(atPath: tempUserPath) }

        let dbManager = try AIBDatabaseManager(userPath: tempUserPath)
        let scriptureRepo = GRDBScriptureRepository(databaseManager: dbManager)
        let annotationRepo = GRDBAnnotationRepository(databaseManager: dbManager)
        let prefsStore = UserDefaultsReaderPrefsStore(userDefaults: defaults)
        let planRepo = GRDBReadingPlanRepository(databaseManager: dbManager)

        let viewModel = ReaderViewModel(
            scriptureRepository: scriptureRepo,
            annotationRepository: annotationRepo,
            prefsStore: prefsStore,
            readingPlanRepository: planRepo
        )
        let verses = try #require(viewModel.currentPayload?.verses)
        let v1 = try #require(verses.first { $0.verse == 1 })
        let v2 = try #require(verses.first { $0.verse == 2 })

        // Single-phrase selection inside verse 1
        let nsV1 = v1.text as NSString
        let wordRange = nsV1.range(of: "Word")
        #expect(wordRange.location != NSNotFound)

        viewModel.setTextSelection(
            AIBTextRangeSelection(
                anchor: AIBVerseCharPoint(verse: 1, charOffset: wordRange.location),
                focus: AIBVerseCharPoint(verse: 1, charOffset: NSMaxRange(wordRange))
            )
        )
        #expect(viewModel.selectedTextRangeLabel() == "John 1:1")
        let singleCitation = viewModel.formattedSelectedTextCopyText()
        #expect(singleCitation.hasPrefix("Word"))
        #expect(singleCitation.contains("John 1:1 (AIBM)"))

        await viewModel.applyHighlightToTextSelection(.gold)
        #expect(viewModel.textSelection == nil)
        let v1Spans = viewModel.chapterHighlightSpans[1] ?? []
        #expect(v1Spans.count == 1)
        #expect(v1Spans[0].color == .gold)
        #expect(v1Spans[0].startChar == wordRange.location)
        #expect(v1Spans[0].endChar == NSMaxRange(wordRange))

        // Multi-verse drag selection spanning end of verse 1 into start of verse 2
        let v1TailStart = max(0, nsV1.length - 8)
        let v2HeadEnd = min(10, (v2.text as NSString).length)
        viewModel.setTextSelection(
            AIBTextRangeSelection(
                anchor: AIBVerseCharPoint(verse: 1, charOffset: v1TailStart),
                focus: AIBVerseCharPoint(verse: 2, charOffset: v2HeadEnd)
            )
        )
        #expect(viewModel.selectedTextRangeLabel() == "John 1:1\u{2013}2")
        await viewModel.applyHighlightToTextSelection(.indigo)
        let v2Spans = viewModel.chapterHighlightSpans[2] ?? []
        #expect(v2Spans.count == 1)
        #expect(v2Spans[0].color == .indigo)
        #expect(v2Spans[0].startChar == 0)
        #expect(v2Spans[0].endChar == v2HeadEnd)
    }

    @Test("Search arrival populates guidance context, matched terms, prev/next search hit stepping, recentering, and clean dismissal on manual navigation")
    func searchArrivalGuidanceAndPrevNextStepping() throws {
        let (suiteName, defaults) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let tempUserPath = makeTempUserDBPath()
        defer { try? FileManager.default.removeItem(atPath: tempUserPath) }

        let container = try AppContainer(
            userPath: tempUserPath,
            userDefaults: defaults,
            isUITestIsolated: true
        )
        container.completeOnboarding()

        container.searchViewModel.search("light")
        let hits = container.searchViewModel.hits
        #expect(hits.count >= 3)

        let secondHit = hits[1]
        container.openFromSearch(secondHit)

        let reader = container.readerViewModel
        #expect(container.selectedTab == .read)
        #expect(reader.currentPayload?.book.code == secondHit.bookCode)
        #expect(reader.currentPayload?.chapter == secondHit.chapter)
        #expect(reader.focusedVerseNumber == secondHit.verse)
        #expect(reader.searchArrivalContext?.query == "light")
        #expect(reader.searchArrivalContext?.currentIndex == 1)
        #expect(reader.searchArrivalContext?.hits.count == hits.count)
        #expect(reader.activeFocusedSearchTerms.contains("light"))

        // Tapping a neighboring verse for VerseActionSheet updates selectedVerseNumber
        // WITHOUT stealing focusedVerseNumber or activeFocusedSearchTerms from the search hit!
        reader.selectedVerseNumber = secondHit.verse + 1
        #expect(reader.focusedVerseNumber == secondHit.verse)
        #expect(reader.activeFocusedSearchTerms.contains("light"))

        // Step to next search hit directly inside Reader
        let thirdHit = hits[2]
        reader.goNextSearchHit()
        #expect(reader.searchArrivalContext?.currentIndex == 2)
        #expect(reader.currentPayload?.book.code == thirdHit.bookCode)
        #expect(reader.currentPayload?.chapter == thirdHit.chapter)
        #expect(reader.focusedVerseNumber == thirdHit.verse)

        // Step back to previous search hit
        reader.goPreviousSearchHit()
        #expect(reader.searchArrivalContext?.currentIndex == 1)
        #expect(reader.focusedVerseNumber == secondHit.verse)

        // Recenter bumps scrollToVerseTrigger and restores focusedVerseNumber
        let triggerBefore = reader.scrollToVerseTrigger
        reader.recenterSearchArrival()
        #expect(reader.scrollToVerseTrigger == triggerBefore + 1)
        #expect(reader.focusedVerseNumber == secondHit.verse)

        // Manual chapter swipe/next navigation clears search arrival guidance and focusedVerseNumber cleanly
        reader.goNextChapter()
        #expect(reader.searchArrivalContext == nil)
        #expect(reader.focusedVerseNumber == nil)
        #expect(reader.activeFocusedSearchTerms.isEmpty)

        // In normal non-search reading, tapping a verse leaves focusedVerseNumber == nil
        reader.selectedVerseNumber = 3
        #expect(reader.focusedVerseNumber == nil)
    }

    @Test("AIBTextSelectionRangeMapper preserves exact selected word across focusedVerse prefix changes without UTF-16 drift")
    func selectionRangeMapperRebasesAcrossFocusedPrefixShift() throws {
        let (suiteName, defaults) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let tempUserPath = makeTempUserDBPath()
        defer { try? FileManager.default.removeItem(atPath: tempUserPath) }

        let dbManager = try AIBDatabaseManager(userPath: tempUserPath)
        let scriptureRepo = GRDBScriptureRepository(databaseManager: dbManager)
        let psa36 = try scriptureRepo.loadChapter(editionSlug: "clear-modern", bookCode: "PSA", chapter: 36)

        let v9Text = try #require(psa36.verses.first(where: { $0.verse == 9 })?.text)
        let v10Text = try #require(psa36.verses.first(where: { $0.verse == 10 })?.text)
        let loveRange = (v10Text as NSString).range(of: "love")
        #expect(loveRange.location != NSNotFound)

        let selection = AIBTextRangeSelection(
            anchor: AIBVerseCharPoint(verse: 10, charOffset: loveRange.location),
            focus: AIBVerseCharPoint(verse: 10, charOffset: NSMaxRange(loveRange))
        )

        // With focusedVerse = 9 in unnumbered flowing mode, verse 9 gets a 2-UTF16 "▸ " prefix
        let renderedWithPrefix = "\u{25B8}\u{00A0}\(v9Text) \(v10Text)" as NSString
        let v9Len = (v9Text as NSString).length
        let v10Len = (v10Text as NSString).length
        let spansWithPrefix = [
            AIBVerseUTF16Span(verseNumber: 9, textRange: NSRange(location: 2, length: v9Len)),
            AIBVerseUTF16Span(verseNumber: 10, textRange: NSRange(location: 2 + v9Len + 1, length: v10Len))
        ]

        // After dismissSearchArrival(), the 2-UTF16 prefix disappears
        let renderedWithoutPrefix = "\(v9Text) \(v10Text)" as NSString
        let spansWithoutPrefix = [
            AIBVerseUTF16Span(verseNumber: 9, textRange: NSRange(location: 0, length: v9Len)),
            AIBVerseUTF16Span(verseNumber: 10, textRange: NSRange(location: v9Len + 1, length: v10Len))
        ]

        let mappedBefore = try #require(AIBTextSelectionRangeMapper.mapToNSRange(selection, spans: spansWithPrefix))
        let mappedAfter = try #require(AIBTextSelectionRangeMapper.mapToNSRange(selection, spans: spansWithoutPrefix))
        #expect(mappedBefore.location - mappedAfter.location == 2)
        #expect(renderedWithPrefix.substring(with: mappedBefore) == "love")
        #expect(renderedWithoutPrefix.substring(with: mappedAfter) == "love")

        // Also verify AIBScrollTaskGuard aborts pending delayed scroll ticks when chapter changes or focus is dismissed
        #expect(
            AIBScrollTaskGuard.shouldApplyScroll(
                expectedChapterIdentity: "clear-modern:PSA:36",
                expectedTargetVerse: 9,
                currentChapterIdentity: "clear-modern:PSA:36",
                currentFocusedVerse: 9
            ) == true
        )
        #expect(
            AIBScrollTaskGuard.shouldApplyScroll(
                expectedChapterIdentity: "clear-modern:PSA:36",
                expectedTargetVerse: 9,
                currentChapterIdentity: "clear-modern:PSA:37",
                currentFocusedVerse: nil
            ) == false
        )
        #expect(
            AIBScrollTaskGuard.shouldApplyScroll(
                expectedChapterIdentity: "clear-modern:PSA:36",
                expectedTargetVerse: 9,
                currentChapterIdentity: "clear-modern:PSA:36",
                currentFocusedVerse: nil
            ) == false
        )
    }

    @Test("AIBLongPressSelectionHelper and AIBScrollLockToken guard punctuation drag, bounds, and scroll unlock on deinit")
    func longPressSelectionHelperAndScrollLockGuards() throws {
        // 1. High-severity regression: AIBScrollLockToken unlocks scroll exactly once on deinit
        //    even if dismantle/gesture-end never fired explicitly.
        var isScrollEnabled = false
        var unlockCount = 0
        do {
            let token = AIBScrollLockToken {
                isScrollEnabled = true
                unlockCount += 1
            }
            _ = token
            #expect(isScrollEnabled == false)
        }
        #expect(isScrollEnabled == true)
        #expect(unlockCount == 1)

        // Calling unlock() explicitly before deinit is idempotent
        var explicitUnlockCount = 0
        do {
            let token = AIBScrollLockToken {
                explicitUnlockCount += 1
            }
            token.unlock()
            token.unlock()
        }
        #expect(explicitUnlockCount == 1)

        // 2. Medium-severity regression: crossing punctuation+space inside a verse (wordRange == nil)
        //    returns a 1-char range at charIndex instead of abruptly expanding to the whole verse.
        let verseText = "In the beginning, the Word already existed."
        let verseTextRange = NSRange(location: 2, length: (verseText as NSString).length)
        let commaSpaceOffset = 2 + (verseText as NSString).range(of: ", ").location + 1
        let resolvedAtPunctuationSpace = try #require(
            AIBLongPressSelectionHelper.resolveSelectionRange(
                charIndex: commaSpaceOffset,
                wordRange: nil,
                verseTextRange: verseTextRange
            )
        )
        #expect(resolvedAtPunctuationSpace == NSRange(location: commaSpaceOffset, length: 1))
        #expect(resolvedAtPunctuationSpace.length < verseTextRange.length)

        // Positions outside verseTextRange (e.g. verse number prefix at index 0) still fall back to full verse
        let resolvedAtVerseNumber = try #require(
            AIBLongPressSelectionHelper.resolveSelectionRange(
                charIndex: 0,
                wordRange: nil,
                verseTextRange: verseTextRange
            )
        )
        #expect(resolvedAtVerseNumber == verseTextRange)

        // 3. Low-severity regression: clampedCombinedRange rejects out-of-bounds ranges after text shrinks
        let staleAnchor = NSRange(location: 120, length: 10)
        let current = NSRange(location: 20, length: 5)
        #expect(
            AIBLongPressSelectionHelper.clampedCombinedRange(
                anchor: staleAnchor,
                current: current,
                textLength: 50
            ) == nil
        )
        #expect(
            AIBLongPressSelectionHelper.clampedCombinedRange(
                anchor: nil,
                current: current,
                textLength: 50
            ) == nil
        )
        let validCombined = try #require(
            AIBLongPressSelectionHelper.clampedCombinedRange(
                anchor: NSRange(location: 10, length: 5),
                current: NSRange(location: 25, length: 6),
                textLength: 50
            )
        )
        #expect(validCombined == NSRange(location: 10, length: 21))
    }
}
