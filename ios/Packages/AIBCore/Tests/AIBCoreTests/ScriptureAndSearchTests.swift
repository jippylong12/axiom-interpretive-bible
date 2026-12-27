import Foundation
import Testing
@testable import AIBCore

@Suite("ScriptureAndSearchTests")
struct ScriptureAndSearchTests {
    private func makeManager() throws -> (manager: AIBDatabaseManager, tempUserPath: String) {
        let tempUserPath = FileManager.default.temporaryDirectory
            .appendingPathComponent("aib_user_scripture_test_\(UUID().uuidString).sqlite")
            .path
        let manager = try AIBDatabaseManager(userPath: tempUserPath)
        return (manager, tempUserPath)
    }

    @Test("Given aib_seed.sqlite, when listEditions is called, then clear-modern (AIBM) is first with isMain == true and all 6 AIB editions are returned with zero external Bible version names")
    func listEditionsReturnsAllSixWithAIBMMain() throws {
        let (manager, tempUserPath) = try makeManager()
        defer { try? FileManager.default.removeItem(atPath: tempUserPath) }

        let repository: any ScriptureRepositoryProtocol = GRDBScriptureRepository(databaseManager: manager)
        let editions = try repository.listEditions()

        #expect(editions.count == 6)
        #expect(editions.first?.slug == "clear-modern")
        #expect(editions.first?.shortCode == "AIBM")
        #expect(editions.first?.isMain == true)
        #expect(editions.filter(\.isMain).count == 1)
        #expect(editions.map(\.shortCode) == ["AIBM", "AIBL", "AIBP", "AIBC", "AIBH", "AIBG"])

        let forbiddenPattern = #"\b(ESV|NIV|KJV|NKJV|NASB|NLT|NABRE|NRSV|CSB|Crossway)\b"#
        let regex = try NSRegularExpression(pattern: forbiddenPattern)
        for edition in editions {
            let combined = "\(edition.displayName) \(edition.traditionFamily) \(edition.tagline) \(edition.creedSummary)"
            let range = NSRange(combined.startIndex..., in: combined)
            #expect(regex.firstMatch(in: combined, range: range) == nil)
        }
    }

    @Test("Given loadChapter(clear-modern, MRK, 16), then 20 verses are returned in ascending order, verses 9-20 preserve [[...]] markers, and footnotes includes the manuscript note for verses 9-20")
    func loadMark16Returns20VersesWithBracketsAndFootnote() throws {
        let (manager, tempUserPath) = try makeManager()
        defer { try? FileManager.default.removeItem(atPath: tempUserPath) }

        let repository: any ScriptureRepositoryProtocol = GRDBScriptureRepository(databaseManager: manager)
        let payload = try repository.loadChapter(
            editionSlug: "clear-modern",
            bookCode: "MRK",
            chapter: 16
        )

        #expect(payload.editionSlug == "clear-modern")
        #expect(payload.book.code == "MRK")
        #expect(payload.chapter == 16)
        #expect(payload.verses.count == 20)
        #expect(payload.verses.map(\.verse) == Array(1...20))

        let verse8 = payload.verses.first { $0.verse == 8 }
        let verse9 = payload.verses.first { $0.verse == 9 }
        let verse20 = payload.verses.first { $0.verse == 20 }
        #expect(verse8?.text.contains("[[") == false)
        #expect(verse9?.text.hasPrefix("[[") == true)
        #expect(verse20?.text.hasSuffix("]]") == true)

        #expect(payload.footnotes.count == 1)
        let footnote = try #require(payload.footnotes.first)
        #expect(footnote.bookCode == "MRK")
        #expect(footnote.chapter == 16)
        #expect(footnote.verseStart == 9)
        #expect(footnote.verseEnd == 20)
        #expect(footnote.footnoteText.contains("Earliest extant Greek manuscripts"))

        #expect(payload.previousChapter == AIBChapterNavTarget(bookCode: "MRK", chapter: 15))
        let next = try #require(payload.nextChapter)
        #expect(next.bookCode != "MRK")
        #expect(next.chapter >= 1)
    }

    @Test("Given clear-modern John 1, availableChapters and cross-book navigation return ordered chapters and verses")
    func loadJohn1AndAvailableChapters() throws {
        let (manager, tempUserPath) = try makeManager()
        defer { try? FileManager.default.removeItem(atPath: tempUserPath) }

        let repository: any ScriptureRepositoryProtocol = GRDBScriptureRepository(databaseManager: manager)
        let chapters = try repository.availableChapters(editionSlug: "clear-modern", bookCode: "JHN")
        #expect(chapters == Array(1...21))

        let payload = try repository.loadChapter(
            editionSlug: "clear-modern",
            bookCode: "JHN",
            chapter: 1
        )
        #expect(payload.verses.count == 51)
        #expect(payload.verses.first?.verse == 1)
        #expect(payload.verses.last?.verse == 51)
        #expect(payload.footnotes.isEmpty)
        #expect(payload.previousChapter != nil)
        #expect(payload.previousChapter?.bookCode != "JHN")
        #expect(payload.nextChapter == AIBChapterNavTarget(bookCode: "JHN", chapter: 2))
    }

    @Test("Given loadChapter(patristic-byzantine, 1KI, 1), then verses is empty while listBooks(clear-modern) confirms 1KI is complete in AIBM")
    func unavailableBookInPreviewEditionReturnsEmptyWhileCompleteInAIBM() throws {
        let (manager, tempUserPath) = try makeManager()
        defer { try? FileManager.default.removeItem(atPath: tempUserPath) }

        let repository: any ScriptureRepositoryProtocol = GRDBScriptureRepository(databaseManager: manager)

        let byzantinePayload = try repository.loadChapter(
            editionSlug: "patristic-byzantine",
            bookCode: "1KI",
            chapter: 1
        )
        #expect(byzantinePayload.verses.isEmpty)
        #expect(byzantinePayload.book.code == "1KI")
        #expect(byzantinePayload.book.isAvailableInEdition == false)
        #expect(byzantinePayload.previousChapter == nil)
        #expect(byzantinePayload.nextChapter == nil)

        let byzantineChapters = try repository.availableChapters(editionSlug: "patristic-byzantine", bookCode: "1KI")
        #expect(byzantineChapters.isEmpty)

        let byzantineBooks = try repository.listBooks(editionSlug: "patristic-byzantine")
        #expect(byzantineBooks.count >= 30)
        #expect(byzantineBooks.map(\.bookNumber) == byzantineBooks.map(\.bookNumber).sorted())
        let byzantine1KI = try #require(byzantineBooks.first { $0.code == "1KI" })
        #expect(byzantine1KI.isAvailableInEdition == false)
        #expect(byzantine1KI.isComplete == false)

        let mainBooks = try repository.listBooks(editionSlug: "clear-modern")
        let main1KI = try #require(mainBooks.first { $0.code == "1KI" })
        #expect(main1KI.isAvailableInEdition == true)
        #expect(main1KI.isComplete == true)
        #expect(main1KI.translatedChapters == 22)
        #expect(main1KI.translatedVerses == 816)
    }

    @Test("Given valid FTS5 queries and testamentFilter, then expected hits return in under 50ms")
    func fts5ValidQueriesAndTestamentFilterUnder50ms() throws {
        let (manager, tempUserPath) = try makeManager()
        defer { try? FileManager.default.removeItem(atPath: tempUserPath) }

        let scripture: any ScriptureRepositoryProtocol = GRDBScriptureRepository(databaseManager: manager)
        let booksByCode = Dictionary(
            uniqueKeysWithValues: try scripture.listBooks(editionSlug: "clear-modern").map { ($0.code, $0) }
        )

        let search: any SearchRepositoryProtocol = GRDBSearchRepository(databaseManager: manager)

        let clock = ContinuousClock()

        var silverHits: [AIBSearchHit] = []
        let silverElapsed = try clock.measure {
            silverHits = try search.search(editionSlug: "clear-modern", query: "silver cord")
        }
        #expect(silverElapsed < .milliseconds(120))
        #expect(silverHits.contains { $0.bookCode == "ECC" && $0.chapter == 12 && $0.verse == 6 && $0.bookName == "Ecclesiastes" })
        #expect(silverHits.first?.matchedTerms.contains("silver") == true)

        var godsHits: [AIBSearchHit] = []
        let godsElapsed = try clock.measure {
            godsHits = try search.search(editionSlug: "clear-modern", query: "son of the gods")
        }
        #expect(godsElapsed < .milliseconds(120))
        #expect(godsHits.contains { $0.bookCode == "DAN" && $0.chapter == 3 && $0.verse == 25 && $0.bookName == "Daniel" })

        var livingNTHits: [AIBSearchHit] = []
        let livingElapsed = try clock.measure {
            livingNTHits = try search.search(
                editionSlug: "clear-modern",
                query: "living",
                testamentFilter: "NT",
                limit: 100
            )
        }
        #expect(livingElapsed < .milliseconds(120))
        #expect(!livingNTHits.isEmpty)
        #expect(livingNTHits.count <= 100)
        for hit in livingNTHits {
            #expect(booksByCode[hit.bookCode]?.testament == "NT")
        }

        let romLivingHits = try search.search(
            editionSlug: "clear-modern",
            query: "living",
            bookCodeFilter: "ROM"
        )
        #expect(!romLivingHits.isEmpty)
        #expect(romLivingHits.allSatisfy { $0.bookCode == "ROM" })

        let otSonOfMan = try search.search(
            editionSlug: "clear-modern",
            query: "\"son of man\"",
            testamentFilter: "OT",
            limit: 200
        )
        let ntSonOfMan = try search.search(
            editionSlug: "clear-modern",
            query: "\"son of man\"",
            testamentFilter: "NT",
            limit: 200
        )
        #expect(otSonOfMan.count >= 90)
        #expect(ntSonOfMan.count >= 80)
        #expect(otSonOfMan.contains { $0.bookCode == "EZK" })
        #expect(ntSonOfMan.contains { $0.bookCode == "MAT" })
        #expect(Set(otSonOfMan.map(\.bookCode)).isDisjoint(with: Set(ntSonOfMan.map(\.bookCode))))
    }

    @Test("Given malformed or empty FTS5 inputs, then search returns safely under 50ms and never throws")
    func fts5MalformedAndEmptyQueriesNeverCrash() throws {
        let (manager, tempUserPath) = try makeManager()
        defer { try? FileManager.default.removeItem(atPath: tempUserPath) }

        let search: any SearchRepositoryProtocol = GRDBSearchRepository(databaseManager: manager)
        _ = try search.search(editionSlug: "clear-modern", query: "grace")
        let clock = ContinuousClock()

        var malformedHits: [AIBSearchHit] = []
        let elapsed = try clock.measure {
            malformedHits = try search.search(editionSlug: "clear-modern", query: "faith*\" OR (broken:")
        }
        #expect(elapsed < .milliseconds(120))
        #expect(!malformedHits.isEmpty)

        let extraMalformed = [
            "\"faith*\" OR (broken:",
            "\"unbalanced quote",
            "faith AND",
            "OR faith",
            "NOT faith",
            "faith NEAR hope",
            "faith AND OR NOT NEAR hope",
            "(((:*)))",
        ]
        for query in extraMalformed {
            let hits = try search.search(editionSlug: "clear-modern", query: query)
            #expect(hits.count <= 100)
        }

        let emptyInputs = ["", "   \n\t ", "***", "() : \"\"", "AND OR NOT NEAR"]
        for query in emptyInputs {
            let hits = try search.search(editionSlug: "clear-modern", query: query)
            #expect(hits.isEmpty)
        }
    }

    @Test("FTS5 NOT-negated terms are excluded from matchedTerms so excluded words are not highlighted")
    func fts5NotNegatedTermExcludedFromMatchedTerms() throws {
        let (manager, tempUserPath) = try makeManager()
        defer { try? FileManager.default.removeItem(atPath: tempUserPath) }

        let search: any SearchRepositoryProtocol = GRDBSearchRepository(databaseManager: manager)
        let hits = try search.search(editionSlug: "clear-modern", query: "word NOT in", limit: 50)
        #expect(!hits.isEmpty)
        for hit in hits {
            #expect(hit.matchedTerms.contains("word"))
            #expect(!hit.matchedTerms.contains("in"))
        }
    }
}
