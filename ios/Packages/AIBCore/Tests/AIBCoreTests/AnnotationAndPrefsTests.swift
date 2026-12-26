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
        #expect(initialStore.load() == ReaderPreferences.default)

        let custom = ReaderPreferences(
            editionSlug: "anchor-literal",
            bookCode: "DAN",
            chapter: 3,
            verse: 25,
            fontScale: 1.25,
            isFlowingParagraphMode: true,
            appearanceMode: .dark
        )
        initialStore.save(custom)

        let reloadedStore = UserDefaultsReaderPrefsStore(userDefaults: defaults)
        #expect(reloadedStore.load() == custom)

        // Clamping & normalization guard on fontScale (0.85...1.45) and chapter/verse (>= 1)
        let outOfBounds = ReaderPreferences(
            editionSlug: "clear-modern",
            bookCode: "JHN",
            chapter: 0,
            verse: -3,
            fontScale: 2.5,
            isFlowingParagraphMode: false,
            appearanceMode: .light
        )
        initialStore.save(outOfBounds)
        let clamped = reloadedStore.load()
        #expect(clamped.chapter == 1)
        #expect(clamped.verse == 1)
        #expect(clamped.fontScale == 1.45)

        // Non-finite fontScale values clamp safely instead of leaking NaN
        #expect(ReaderPreferences.clampFontScale(.nan) == ReaderPreferences.defaultFontScale)
        #expect(ReaderPreferences.clampFontScale(.infinity) == ReaderPreferences.fontScaleRange.upperBound)
        #expect(ReaderPreferences.clampFontScale(-.infinity) == ReaderPreferences.fontScaleRange.lowerBound)
    }

    private func makeTempUserDBPath() -> String {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("aib_user_test_\(UUID().uuidString).sqlite")
            .path
    }

    @Test("Bookmark creation clamps note to 280 chars, updates in place without duplicates, deletes, and toggles")
    func bookmarkLifecycleAndClamping() throws {
        let userPath = makeTempUserDBPath()
        defer { try? FileManager.default.removeItem(atPath: userPath) }

        let dbManager = try AIBDatabaseManager(userPath: userPath)
        let repo = GRDBAnnotationRepository(databaseManager: dbManager)

        // 350-char note with leading/trailing whitespace
        let rawNote = "  " + String(repeating: "a", count: 350) + "  "
        let created = try repo.upsertBookmark(
            editionSlug: "clear-modern",
            bookCode: "ROM",
            chapter: 8,
            verse: 28,
            note: rawNote
        )

        #expect(created.note.count == 280)
        #expect(created.note == String(repeating: "a", count: 280))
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
        #expect(chapterAnnotations.bookmarks[28]?.note.count == 280)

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
