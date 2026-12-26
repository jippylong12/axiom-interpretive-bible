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
}
