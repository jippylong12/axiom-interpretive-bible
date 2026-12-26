import Foundation
import Testing
@testable import AIBCore

@Suite("SearchViewModelTests")
@MainActor
struct SearchViewModelTests {
    private func makeSeedDatabase() throws -> (manager: AIBDatabaseManager, tempUserPath: String) {
        let tempUserPath = FileManager.default.temporaryDirectory
            .appendingPathComponent("aib_user_search_vm_test_\(UUID().uuidString).sqlite")
            .path
        let manager = try AIBDatabaseManager(userPath: tempUserPath)
        return (manager, tempUserPath)
    }

    @Test("Given SearchViewModel on AIBM, searching 'silver cord' returns Ecclesiastes 12:6")
    func searchSilverCordOnAIBMReturnsEcclesiastes12_6() throws {
        let (manager, tempUserPath) = try makeSeedDatabase()
        defer { try? FileManager.default.removeItem(atPath: tempUserPath) }

        let searchRepo = GRDBSearchRepository(databaseManager: manager)
        let viewModel = SearchViewModel(
            searchRepository: searchRepo,
            editionSlug: "clear-modern",
            editionShortCode: "AIBM"
        )

        viewModel.search("silver cord")

        #expect(viewModel.hits.contains { hit in
            hit.bookCode == "ECC"
                && hit.bookName == "Ecclesiastes"
                && hit.chapter == 12
                && hit.verse == 6
                && hit.editionSlug == "clear-modern"
        })
    }

    @Test("Switching filter to New Testament narrows to 0 hits cleanly, and clearFilters restores the hit")
    func testamentFilterAndClearFiltersRestoresHit() throws {
        let (manager, tempUserPath) = try makeSeedDatabase()
        defer { try? FileManager.default.removeItem(atPath: tempUserPath) }

        let searchRepo = GRDBSearchRepository(databaseManager: manager)
        let viewModel = SearchViewModel(
            searchRepository: searchRepo,
            editionSlug: "clear-modern",
            editionShortCode: "AIBM"
        )

        viewModel.search("silver cord")
        #expect(viewModel.hits.count >= 1)

        viewModel.testamentFilter = .newTestament
        #expect(viewModel.hits.isEmpty)
        #expect(viewModel.resultCountText == "0 results")

        viewModel.clearFilters()
        #expect(viewModel.testamentFilter == .all)
        #expect(viewModel.hits.contains { $0.bookCode == "ECC" && $0.chapter == 12 && $0.verse == 6 })

        viewModel.testamentFilter = .oldTestament
        #expect(viewModel.hits.contains { $0.bookCode == "ECC" && $0.chapter == 12 && $0.verse == 6 })

        viewModel.clearSearch()
        #expect(viewModel.query.isEmpty)
        #expect(viewModel.isQueryEmpty)
        #expect(viewModel.hits.isEmpty)
    }

    @Test("Malformed or blank queries never throw and return clean results")
    func malformedAndBlankQueriesAreResilient() throws {
        let (manager, tempUserPath) = try makeSeedDatabase()
        defer { try? FileManager.default.removeItem(atPath: tempUserPath) }

        let searchRepo = GRDBSearchRepository(databaseManager: manager)
        let viewModel = SearchViewModel(
            searchRepository: searchRepo,
            editionSlug: "clear-modern",
            editionShortCode: "AIBM"
        )

        for query in ["faith*\" OR (broken:", "\"unbalanced", "faith AND OR NOT", "(((:*)))"] {
            viewModel.search(query)
            #expect(viewModel.errorMessage == nil)
        }

        viewModel.search("   \n\t ")
        #expect(viewModel.isQueryEmpty)
        #expect(viewModel.hits.isEmpty)
        #expect(viewModel.errorMessage == nil)
    }

    @Test("Given VerseActionController on ROM 8:28, applying, toggling, and clearing highlight updates AnnotationRepositoryProtocol immediately")
    func verseActionControllerHighlightLifecycle() throws {
        let (manager, tempUserPath) = try makeSeedDatabase()
        defer { try? FileManager.default.removeItem(atPath: tempUserPath) }

        let scriptureRepo = GRDBScriptureRepository(databaseManager: manager)
        let annotationRepo = GRDBAnnotationRepository(databaseManager: manager)
        let chapterPayload = try scriptureRepo.loadChapter(
            editionSlug: "clear-modern",
            bookCode: "ROM",
            chapter: 8
        )
        let rom828 = try #require(chapterPayload.verses.first { $0.verse == 28 })

        let controller = VerseActionController(
            verse: rom828,
            annotationRepository: annotationRepo,
            scriptureRepository: scriptureRepo
        )

        #expect(controller.headerTitle == "Romans 8:28 · AIBM")
        #expect(controller.currentHighlight == nil)

        controller.toggleHighlight(.gold)
        #expect(controller.currentHighlight == .gold)
        let afterGold = try annotationRepo.annotationsForChapter(
            editionSlug: "clear-modern",
            bookCode: "ROM",
            chapter: 8
        )
        #expect(afterGold.highlights[28]?.color == .gold)

        // Tapping same color toggles highlight off
        controller.toggleHighlight(.gold)
        #expect(controller.currentHighlight == nil)
        let afterToggleOff = try annotationRepo.annotationsForChapter(
            editionSlug: "clear-modern",
            bookCode: "ROM",
            chapter: 8
        )
        #expect(afterToggleOff.highlights[28] == nil)

        // Applying terracotta then clearing via clearHighlight()
        controller.applyHighlight(.terracotta)
        #expect(controller.currentHighlight == .terracotta)
        controller.clearHighlight()
        #expect(controller.currentHighlight == nil)
        let afterClear = try annotationRepo.annotationsForChapter(
            editionSlug: "clear-modern",
            bookCode: "ROM",
            chapter: 8
        )
        #expect(afterClear.highlights[28] == nil)
    }

    @Test("Given VerseActionController on ROM 8:28, bookmark note saves 1,200-char study note intact, clamps 4,500 chars to 4,000, and removes via AnnotationRepositoryProtocol")
    func verseActionControllerBookmarkClampSaveAndRemove() throws {
        let (manager, tempUserPath) = try makeSeedDatabase()
        defer { try? FileManager.default.removeItem(atPath: tempUserPath) }

        let scriptureRepo = GRDBScriptureRepository(databaseManager: manager)
        let annotationRepo = GRDBAnnotationRepository(databaseManager: manager)
        let chapterPayload = try scriptureRepo.loadChapter(
            editionSlug: "clear-modern",
            bookCode: "ROM",
            chapter: 8
        )
        let rom828 = try #require(chapterPayload.verses.first { $0.verse == 28 })

        let controller = VerseActionController(
            verse: rom828,
            annotationRepository: annotationRepo,
            scriptureRepository: scriptureRepo
        )

        #expect(controller.isBookmarked == false)
        #expect(controller.noteCharacterCountText == "0 / 4000")

        let studyNote = String(repeating: "Study note. ", count: 99) + "Study notes."
        #expect(studyNote.count == 1_200)
        controller.noteText = studyNote
        #expect(controller.noteText == studyNote)
        #expect(controller.noteText.count == 1_200)
        #expect(controller.noteCharacterCountText == "1200 / 4000")

        controller.saveBookmark()
        #expect(controller.isBookmarked == true)

        let savedStudyAnnotations = try annotationRepo.annotationsForChapter(
            editionSlug: "clear-modern",
            bookCode: "ROM",
            chapter: 8
        )
        let savedStudyBookmark = try #require(savedStudyAnnotations.bookmarks[28])
        #expect(savedStudyBookmark.note == studyNote)
        #expect(savedStudyBookmark.note.count == 1_200)

        let overlong = String(repeating: "x", count: 4_500)
        controller.noteText = overlong
        #expect(controller.noteText.count == 4_000)
        #expect(controller.noteCharacterCountText == "4000 / 4000")

        controller.saveBookmark()
        #expect(controller.isBookmarked == true)

        let savedAnnotations = try annotationRepo.annotationsForChapter(
            editionSlug: "clear-modern",
            bookCode: "ROM",
            chapter: 8
        )
        let savedBookmark = try #require(savedAnnotations.bookmarks[28])
        #expect(savedBookmark.note.count == 4_000)

        // Reloading controller reflects persisted bookmark and highlight state
        let reloaded = VerseActionController(
            verse: rom828,
            annotationRepository: annotationRepo,
            scriptureRepository: scriptureRepo
        )
        #expect(reloaded.isBookmarked == true)
        #expect(reloaded.noteText.count == 4_000)

        reloaded.removeBookmark()
        #expect(reloaded.isBookmarked == false)
        #expect(reloaded.noteText.isEmpty)
        let afterRemove = try annotationRepo.annotationsForChapter(
            editionSlug: "clear-modern",
            bookCode: "ROM",
            chapter: 8
        )
        #expect(afterRemove.bookmarks[28] == nil)
    }

    @Test("Given VerseActionController on ROM 8:28, copyVerse formats citation without CC0 and sets copied state")
    func verseActionControllerCopyFormatting() throws {
        let (manager, tempUserPath) = try makeSeedDatabase()
        defer { try? FileManager.default.removeItem(atPath: tempUserPath) }

        let scriptureRepo = GRDBScriptureRepository(databaseManager: manager)
        let annotationRepo = GRDBAnnotationRepository(databaseManager: manager)
        let chapterPayload = try scriptureRepo.loadChapter(
            editionSlug: "clear-modern",
            bookCode: "ROM",
            chapter: 8
        )
        let rom828 = try #require(chapterPayload.verses.first { $0.verse == 28 })

        var copiedPayload: String?
        let controller = VerseActionController(
            verse: rom828,
            annotationRepository: annotationRepo,
            scriptureRepository: scriptureRepo,
            copyHandler: { copiedPayload = $0 }
        )

        #expect(controller.didCopyRecently == false)
        let expected = "\"\(rom828.text)\" \u{2014} Romans 8:28 (AIBM)"
        #expect(controller.formattedCopyText == expected)
        #expect(controller.formattedCopyText.contains("\u{2014} Romans 8:28 (AIBM)"))
        #expect(!controller.formattedCopyText.contains("CC0"))

        let copied = controller.copyVerse()
        #expect(copied == expected)
        #expect(copiedPayload == expected)
        #expect(!copied.contains("CC0"))
        #expect(controller.didCopyRecently == true)
    }

    @Test("SearchViewModel.highlightedText emphasizes matched query tokens while preserving full verse text")
    func searchHighlightedTextPreservesTextAndMarksMatchedTerms() {
        let verseText = "Remember him before the silver cord snaps and the golden bowl is crushed."
        let attributed = SearchViewModel.highlightedText(
            verseText,
            matchedTerms: ["silver", "cord"]
        )

        #expect(String(attributed.characters) == verseText)

        let runsWithEmphasis = attributed.runs.filter { $0.inlinePresentationIntent == .stronglyEmphasized }
        let emphasizedStrings = runsWithEmphasis.map { String(attributed[$0.range].characters).lowercased() }
        #expect(emphasizedStrings.contains("silver"))
        #expect(emphasizedStrings.contains("cord"))
    }

    @Test("VerseActionControllerBox preserves controller and unsaved note edits across re-renders for the same verse")
    func verseActionControllerBoxPreservesStateAcrossRerenders() throws {
        let (manager, tempUserPath) = try makeSeedDatabase()
        defer { try? FileManager.default.removeItem(atPath: tempUserPath) }

        let scriptureRepo = GRDBScriptureRepository(databaseManager: manager)
        let annotationRepo = GRDBAnnotationRepository(databaseManager: manager)
        let chapterPayload = try scriptureRepo.loadChapter(
            editionSlug: "clear-modern",
            bookCode: "ROM",
            chapter: 8
        )
        let rom828 = try #require(chapterPayload.verses.first { $0.verse == 28 })
        let rom829 = try #require(chapterPayload.verses.first { $0.verse == 29 })

        let box = VerseActionControllerBox()
        var creationCount = 0

        let first = box.resolve(verseID: rom828.id) {
            creationCount += 1
            return VerseActionController(
                verse: rom828,
                annotationRepository: annotationRepo,
                scriptureRepository: scriptureRepo
            )
        }
        first.noteText = "In-progress draft note"

        // Re-render for the same verse must return the same controller and keep unsaved noteText
        let second = box.resolve(verseID: rom828.id) {
            creationCount += 1
            return VerseActionController(
                verse: rom828,
                annotationRepository: annotationRepo,
                scriptureRepository: scriptureRepo
            )
        }
        #expect(creationCount == 1)
        #expect(first === second)
        #expect(second.noteText == "In-progress draft note")

        // Switching to a different verse creates a fresh controller
        let switched = box.resolve(verseID: rom829.id) {
            creationCount += 1
            return VerseActionController(
                verse: rom829,
                annotationRepository: annotationRepo,
                scriptureRepository: scriptureRepo
            )
        }
        #expect(creationCount == 2)
        #expect(switched !== first)
        #expect(switched.verse.verse == 29)
        #expect(switched.noteText.isEmpty)
    }

    @Test("VerseActionController resolves fallback short codes for all 6 real AIB edition slugs without scriptureRepository")
    func verseActionControllerFallbackShortCodesMatchAllSixSeedEditions() {
        let annotationRepo = InMemoryAnnotationRepository()
        let expected: [(slug: String, shortCode: String)] = [
            ("clear-modern", "AIBM"),
            ("anchor-literal", "AIBL"),
            ("patristic-byzantine", "AIBP"),
            ("catholic-literary", "AIBC"),
            ("messianic-hebraic", "AIBH"),
            ("plain-global", "AIBG"),
        ]

        for entry in expected {
            let verse = AIBVerse(
                editionSlug: entry.slug,
                bookNumber: 43,
                bookCode: "JHN",
                chapter: 1,
                verse: 1,
                text: "In the beginning the Word already existed."
            )
            let controller = VerseActionController(
                verse: verse,
                bookName: "John",
                editionShortCode: nil,
                annotationRepository: annotationRepo,
                scriptureRepository: nil
            )
            #expect(controller.editionShortCode == entry.shortCode)
            #expect(controller.headerTitle == "John 1:1 · \(entry.shortCode)")
            #expect(controller.formattedCopyText.contains("(\(entry.shortCode))"))
            #expect(!controller.formattedCopyText.contains("CC0"))
        }
    }
}
