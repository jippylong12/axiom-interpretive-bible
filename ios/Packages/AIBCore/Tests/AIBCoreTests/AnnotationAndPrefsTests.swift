import Foundation
import Testing
@testable import AIBCore

@Suite("AnnotationAndPrefsTests")
struct AnnotationAndPrefsTests {
    private func makeIsolatedDefaults() -> (suiteName: String, defaults: UserDefaults) {
        let suiteName = "test.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        return (suiteName, defaults)
    }

    @Test("ReaderPreferences defaults load on fresh suite and round-trip identically across store instances")
    func readerPreferencesPersistenceRoundTrip() {
        let (suiteName, defaults) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let initialStore = UserDefaultsReaderPrefsStore(userDefaults: defaults)
        let loadedDefaults = initialStore.load()
        #expect(loadedDefaults == ReaderPreferences.default)
        #expect(loadedDefaults.lineSpacingMultiplier == 1.45)
        #expect(loadedDefaults.showVerseNumbers == true)
        #expect(loadedDefaults.showChapterHeadings == true)
        #expect(loadedDefaults.hasCompletedOnboarding == false)

        let customLow = ReaderPreferences(
            editionSlug: "anchor-literal",
            bookCode: "DAN",
            chapter: 3,
            verse: 25,
            fontScale: 0.75,
            isFlowingParagraphMode: true,
            appearanceMode: .dark,
            lineSpacingMultiplier: 1.85,
            showVerseNumbers: false,
            showChapterHeadings: false,
            hasCompletedOnboarding: true
        )
        initialStore.save(customLow)

        let reloadedStore = UserDefaultsReaderPrefsStore(userDefaults: defaults)
        let reloadedLow = reloadedStore.load()
        #expect(reloadedLow == customLow)
        #expect(reloadedLow.fontScale == 0.75)
        #expect(reloadedLow.lineSpacingMultiplier == 1.85)
        #expect(reloadedLow.showVerseNumbers == false)
        #expect(reloadedLow.showChapterHeadings == false)
        #expect(reloadedLow.hasCompletedOnboarding == true)

        let customHigh = ReaderPreferences(
            editionSlug: "clear-modern",
            bookCode: "JHN",
            chapter: 1,
            verse: 1,
            fontScale: 1.80,
            isFlowingParagraphMode: false,
            appearanceMode: .system,
            lineSpacingMultiplier: 1.85,
            showVerseNumbers: false,
            showChapterHeadings: false,
            hasCompletedOnboarding: true
        )
        initialStore.save(customHigh)
        #expect(reloadedStore.load() == customHigh)

        // Clamping & normalization guard on fontScale (0.75...1.80), lineSpacingMultiplier (1.10...2.00), and chapter/verse (>= 1)
        let outOfBounds = ReaderPreferences(
            editionSlug: "clear-modern",
            bookCode: "JHN",
            chapter: 0,
            verse: -3,
            fontScale: 2.5,
            isFlowingParagraphMode: false,
            appearanceMode: .light,
            lineSpacingMultiplier: 3.0
        )
        initialStore.save(outOfBounds)
        let clamped = reloadedStore.load()
        #expect(clamped.chapter == 1)
        #expect(clamped.verse == 1)
        #expect(clamped.fontScale == 1.80)
        #expect(clamped.lineSpacingMultiplier == 2.00)

        let belowBounds = ReaderPreferences(
            fontScale: 0.2,
            lineSpacingMultiplier: 0.5
        )
        initialStore.save(belowBounds)
        let clampedBelow = reloadedStore.load()
        #expect(clampedBelow.fontScale == 0.75)
        #expect(clampedBelow.lineSpacingMultiplier == 1.10)

        // Non-finite fontScale & lineSpacingMultiplier values clamp safely to defaults instead of leaking NaN/Infinity
        let nonFinite = ReaderPreferences(
            fontScale: .nan,
            lineSpacingMultiplier: .nan
        )
        initialStore.save(nonFinite)
        let reloadedNonFinite = reloadedStore.load()
        #expect(reloadedNonFinite.fontScale == ReaderPreferences.defaultFontScale)
        #expect(reloadedNonFinite.lineSpacingMultiplier == ReaderPreferences.defaultLineSpacingMultiplier)

        #expect(ReaderPreferences.clampFontScale(.nan) == ReaderPreferences.defaultFontScale)
        #expect(ReaderPreferences.clampFontScale(.infinity) == ReaderPreferences.defaultFontScale)
        #expect(ReaderPreferences.clampFontScale(-.infinity) == ReaderPreferences.defaultFontScale)
        #expect(ReaderPreferences.clampLineSpacing(.nan) == ReaderPreferences.defaultLineSpacingMultiplier)
        #expect(ReaderPreferences.clampLineSpacing(.infinity) == ReaderPreferences.defaultLineSpacingMultiplier)
        #expect(ReaderPreferences.clampLineSpacing(-.infinity) == ReaderPreferences.defaultLineSpacingMultiplier)
    }

    private func makeTempUserDBPath() -> String {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("aib_user_test_\(UUID().uuidString).sqlite")
            .path
    }

    @Test("Bookmark creation preserves 1,500-char study note, clamps 4,500-char note to 4,000 chars, updates in place without duplicates, deletes, and toggles")
    func bookmarkLifecycleAndClamping() throws {
        let userPath = makeTempUserDBPath()
        defer { try? FileManager.default.removeItem(atPath: userPath) }

        let dbManager = try AIBDatabaseManager(userPath: userPath)
        let repo = GRDBAnnotationRepository(databaseManager: dbManager)

        // 4,500-char note with leading/trailing whitespace clamps to 4,000 chars
        let rawNote = "  " + String(repeating: "a", count: 4_500) + "  "
        let created = try repo.upsertBookmark(
            editionSlug: "clear-modern",
            bookCode: "ROM",
            chapter: 8,
            verse: 28,
            note: rawNote
        )

        #expect(AIBBookmark.maxNoteLength == 4_000)
        #expect(created.note.count == 4_000)
        #expect(created.note == String(repeating: "a", count: 4_000))
        #expect(created.bookName == "Romans")
        #expect(!created.previewText.isEmpty)

        // Appears in annotationsForChapter at key 28
        let chapterAnnotations = try repo.annotationsForChapter(
            editionSlug: "clear-modern",
            bookCode: "ROM",
            chapter: 8
        )
        #expect(chapterAnnotations.bookmarks.count == 1)
        #expect(chapterAnnotations.bookmarks[28]?.id == created.id)
        #expect(chapterAnnotations.bookmarks[28]?.note.count == 4_000)

        // 1,500-char study note is preserved in full without truncation
        let studyNote = String(repeating: "b", count: 1_500)
        let preserved = try repo.upsertBookmark(
            editionSlug: "clear-modern",
            bookCode: "ROM",
            chapter: 8,
            verse: 28,
            note: studyNote
        )
        #expect(preserved.id == created.id)
        #expect(preserved.note.count == 1_500)
        #expect(preserved.note == studyNote)

        // Updating in place preserves original id and creates no duplicate rows
        let updated = try repo.upsertBookmark(
            editionSlug: "clear-modern",
            bookCode: "ROM",
            chapter: 8,
            verse: 28,
            note: "All things for good"
        )
        #expect(updated.id == created.id)
        #expect(updated.note == "All things for good")

        let allBookmarks = try repo.listBookmarks(searchQuery: nil)
        #expect(allBookmarks.count == 1)
        #expect(allBookmarks.first?.id == created.id)
        #expect(allBookmarks.first?.note == "All things for good")

        // Search matches note, book name, or preview text
        #expect(try repo.listBookmarks(searchQuery: "Romans").count == 1)
        #expect(try repo.listBookmarks(searchQuery: "good").count == 1)
        #expect(try repo.listBookmarks(searchQuery: "nonexistent-xyz").isEmpty)

        // Delete + re-insert (Undo support)
        try repo.removeBookmark(id: created.id)
        #expect(try repo.listBookmarks(searchQuery: nil).isEmpty)

        let toggledOn = try repo.toggleBookmark(
            editionSlug: "clear-modern",
            bookCode: "ROM",
            chapter: 8,
            verse: 28
        )
        #expect(toggledOn == true)
        #expect(try repo.listBookmarks(searchQuery: nil).count == 1)

        let toggledOff = try repo.toggleBookmark(
            editionSlug: "clear-modern",
            bookCode: "ROM",
            chapter: 8,
            verse: 28
        )
        #expect(toggledOff == false)
        #expect(try repo.listBookmarks(searchQuery: nil).isEmpty)

        // Delete + re-insert via upsertBookmark (Undo support)
        let recreated = try repo.upsertBookmark(
            editionSlug: "clear-modern",
            bookCode: "ROM",
            chapter: 8,
            verse: 28,
            note: "Restored note"
        )
        try repo.removeBookmark(id: recreated.id)
        #expect(try repo.listBookmarks(searchQuery: nil).isEmpty)

        let undone = try repo.upsertBookmark(
            editionSlug: "clear-modern",
            bookCode: "ROM",
            chapter: 8,
            verse: 28,
            note: "Restored note"
        )
        #expect(undone.note == "Restored note")
        #expect(try repo.listBookmarks(searchQuery: nil).count == 1)
    }

    @Test("Highlights support 4-color switching, color filtering with preview enrichment, and nil removal")
    func highlightLifecycleAndFiltering() throws {
        let userPath = makeTempUserDBPath()
        defer { try? FileManager.default.removeItem(atPath: userPath) }

        let dbManager = try AIBDatabaseManager(userPath: userPath)
        let repo = GRDBAnnotationRepository(databaseManager: dbManager)

        try repo.setHighlight(
            editionSlug: "clear-modern",
            bookCode: "GAL",
            chapter: 5,
            verse: 22,
            color: .gold
        )
        try repo.setHighlight(
            editionSlug: "clear-modern",
            bookCode: "ECC",
            chapter: 3,
            verse: 1,
            color: .sage
        )

        // Switch GAL 5:22 through terracotta -> indigo -> back to gold (no duplicate rows)
        try repo.setHighlight(editionSlug: "clear-modern", bookCode: "GAL", chapter: 5, verse: 22, color: .terracotta)
        try repo.setHighlight(editionSlug: "clear-modern", bookCode: "GAL", chapter: 5, verse: 22, color: .indigo)
        try repo.setHighlight(editionSlug: "clear-modern", bookCode: "GAL", chapter: 5, verse: 22, color: .gold)

        let allHighlights = try repo.listHighlights(colorFilter: nil, searchQuery: nil)
        #expect(allHighlights.count == 2)

        // Filter by .sage -> only ECC 3:1 returned with verse preview text and bookName
        let sageOnly = try repo.listHighlights(colorFilter: .sage, searchQuery: nil)
        #expect(sageOnly.count == 1)
        #expect(sageOnly.first?.bookCode == "ECC")
        #expect(sageOnly.first?.bookName == "Ecclesiastes")
        #expect(sageOnly.first?.chapter == 3)
        #expect(sageOnly.first?.verse == 1)
        #expect(sageOnly.first?.color == .sage)
        #expect(sageOnly.first?.previewText.contains("season") == true)

        // Chapter lookup returns keyed by verse
        let galChapter = try repo.annotationsForChapter(
            editionSlug: "clear-modern",
            bookCode: "GAL",
            chapter: 5
        )
        #expect(galChapter.highlights[22]?.color == .gold)

        // Search query on highlights matches book name or preview text
        #expect(try repo.listHighlights(colorFilter: nil, searchQuery: "fruit").count == 1)
        #expect(try repo.listHighlights(colorFilter: .sage, searchQuery: "fruit").isEmpty)

        // Passing nil deletes the highlight cleanly
        try repo.setHighlight(
            editionSlug: "clear-modern",
            bookCode: "GAL",
            chapter: 5,
            verse: 22,
            color: nil
        )
        let afterClear = try repo.annotationsForChapter(
            editionSlug: "clear-modern",
            bookCode: "GAL",
            chapter: 5
        )
        #expect(afterClear.highlights[22] == nil)
        #expect(try repo.listHighlights(colorFilter: nil, searchQuery: nil).count == 1)
    }

    @Test("Batch setHighlights applies color across multiple verses atomically and clears with nil")
    func batchHighlightsApplyAndClear() async throws {
        let userPath = makeTempUserDBPath()
        defer { try? FileManager.default.removeItem(atPath: userPath) }

        let dbManager = try AIBDatabaseManager(userPath: userPath)
        let grdbRepo = GRDBAnnotationRepository(databaseManager: dbManager)
        let inMemoryRepo = InMemoryAnnotationRepository()

        for repo in [grdbRepo as any AnnotationRepositoryProtocol, inMemoryRepo as any AnnotationRepositoryProtocol] {
            try await repo.setHighlights(
                editionSlug: "clear-modern",
                bookCode: "JHN",
                chapter: 1,
                verses: [1, 2, 3],
                color: .gold
            )

            let applied = try repo.annotationsForChapter(
                editionSlug: "clear-modern",
                bookCode: "JHN",
                chapter: 1
            )
            #expect(applied.highlights.count == 3)
            #expect(applied.highlights[1]?.color == .gold)
            #expect(applied.highlights[2]?.color == .gold)
            #expect(applied.highlights[3]?.color == .gold)

            try await repo.setHighlights(
                editionSlug: "clear-modern",
                bookCode: "JHN",
                chapter: 1,
                verses: [1, 2, 3],
                color: nil
            )

            let cleared = try repo.annotationsForChapter(
                editionSlug: "clear-modern",
                bookCode: "JHN",
                chapter: 1
            )
            #expect(cleared.highlights.isEmpty)
            #expect(try repo.listHighlights(colorFilter: nil, searchQuery: nil).isEmpty)
        }
    }

    @Test("Re-initializing AIBDatabaseManager with a fresh seed database leaves user bookmarks and highlights intact")
    func userAnnotationsSurviveSeedDatabaseReplacement() throws {
        let userPath = makeTempUserDBPath()
        let freshSeedPath = FileManager.default.temporaryDirectory
            .appendingPathComponent("aib_seed_fresh_\(UUID().uuidString).sqlite")
            .path
        defer {
            try? FileManager.default.removeItem(atPath: userPath)
            try? FileManager.default.removeItem(atPath: freshSeedPath)
        }

        let initialManager = try AIBDatabaseManager(userPath: userPath)
        let initialRepo = GRDBAnnotationRepository(databaseManager: initialManager)

        let savedBookmark = try initialRepo.upsertBookmark(
            editionSlug: "clear-modern",
            bookCode: "ROM",
            chapter: 8,
            verse: 28,
            note: "Survives seed update"
        )
        try initialRepo.setHighlight(
            editionSlug: "clear-modern",
            bookCode: "ECC",
            chapter: 3,
            verse: 1,
            color: .terracotta
        )

        // Simulate app update supplying a brand-new aib_seed.sqlite file on disk
        try FileManager.default.copyItem(atPath: initialManager.seedPath, toPath: freshSeedPath)

        let updatedManager = try AIBDatabaseManager(seedPath: freshSeedPath, userPath: userPath)
        let updatedRepo = GRDBAnnotationRepository(databaseManager: updatedManager)

        let bookmarks = try updatedRepo.listBookmarks(searchQuery: nil)
        #expect(bookmarks.count == 1)
        #expect(bookmarks.first?.id == savedBookmark.id)
        #expect(bookmarks.first?.note == "Survives seed update")
        #expect(bookmarks.first?.bookName == "Romans")
        #expect(!(bookmarks.first?.previewText.isEmpty ?? true))

        let highlights = try updatedRepo.listHighlights(colorFilter: nil, searchQuery: nil)
        #expect(highlights.count == 1)
        #expect(highlights.first?.bookCode == "ECC")
        #expect(highlights.first?.chapter == 3)
        #expect(highlights.first?.verse == 1)
        #expect(highlights.first?.color == .terracotta)
        #expect(highlights.first?.bookName == "Ecclesiastes")
        #expect(!(highlights.first?.previewText.isEmpty ?? true))
    }
}
