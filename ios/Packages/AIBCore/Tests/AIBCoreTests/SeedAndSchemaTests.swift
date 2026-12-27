import Foundation
import GRDB
import Testing
@testable import AIBCore

@Suite("SeedAndSchemaTests")
struct SeedAndSchemaTests {
    private func makeTempUserDBPath() -> String {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("aib_user_test_\(UUID().uuidString).sqlite")
            .path
    }

    @Test("Bundled aib_seed.sqlite contains all 6 AIB editions with AIBM main, >=30 books, >=9300 AIBM verses, FTS5, 4 plans, and zero external Bible names")
    func bundledSeedDatabaseContract() throws {
        let tempUserPath = makeTempUserDBPath()
        defer { try? FileManager.default.removeItem(atPath: tempUserPath) }

        let manager = try AIBDatabaseManager(userPath: tempUserPath)

        try manager.seedReader.read { db in
            // 1. Editions
            let editionRows = try Row.fetchAll(
                db,
                sql: "SELECT slug, short_code, is_main, sort_order FROM editions ORDER BY sort_order ASC"
            )
            #expect(editionRows.count == 6)
            #expect((editionRows.first?["slug"] as String?) == "clear-modern")
            #expect((editionRows.first?["short_code"] as String?) == "AIBM")
            #expect((editionRows.first?["is_main"] as Int?) == 1)
            let mainCount = editionRows.filter { ($0["is_main"] as Int?) == 1 }.count
            #expect(mainCount == 1)

            // 2. Books
            let bookCount = try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM books") ?? 0
            #expect(bookCount >= 30)

            // 3. AIBM Verses
            let aibmVerseCount = try Int.fetchOne(
                db,
                sql: "SELECT COUNT(*) FROM verses WHERE edition_slug = 'clear-modern'"
            ) ?? 0
            #expect(aibmVerseCount >= 9_300)

            // 4. FTS5 populated and queryable
            let totalVerses = try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM verses") ?? 0
            let ftsCount = try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM verses_fts") ?? 0
            #expect(ftsCount == totalVerses)

            let silverCordHit = try Int.fetchOne(
                db,
                sql: """
                SELECT COUNT(*) FROM verses_fts
                WHERE edition_slug = 'clear-modern' AND verses_fts MATCH '"silver cord"'
                """
            ) ?? 0
            #expect(silverCordHit >= 1)

            // 5. 60 Reading plans with 3,191 daily schedules and legacy slugs preserved
            let planIds = try String.fetchAll(
                db,
                sql: "SELECT id FROM reading_plans ORDER BY sort_order ASC"
            )
            #expect(planIds.count == 60)
            let legacySlugs: Set<String> = ["gospels-30", "nt-90", "wisdom-prophecy-14", "letters-grace-7"]
            #expect(legacySlugs.isSubset(of: Set(planIds)))
            let planDaysCount = try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM reading_plan_days") ?? 0
            #expect(planDaysCount == 3_191)

            // 6. Bracketed pericopes use manuscript-only footnote wording
            let mark16Footnote = try String.fetchOne(
                db,
                sql: """
                SELECT footnote_text FROM bracketed_pericopes
                WHERE book_code = 'MRK' AND chapter = 16 AND verse_start = 9
                """
            )
            #expect(mark16Footnote != nil)
            #expect(mark16Footnote?.contains("Earliest extant Greek manuscripts") == true)

            // 7. Zero external Bible version names in editions, footnotes, plans, or verses
            let forbiddenPattern = #"\b(ESV|NIV|KJV|NKJV|NASB|NLT|NABRE|NRSV|CSB|Crossway)\b"#
            let regex = try NSRegularExpression(pattern: forbiddenPattern)
            let textsToScan = try String.fetchAll(
                db,
                sql: """
                SELECT display_name || ' ' || tradition_family || ' ' || tagline || ' ' || creed_summary FROM editions
                UNION ALL SELECT footnote_text FROM bracketed_pericopes
                UNION ALL SELECT title || ' ' || subtitle || ' ' || category_label || ' ' || tags FROM reading_plans
                UNION ALL SELECT text FROM verses
                """
            )
            for text in textsToScan {
                let range = NSRange(text.startIndex..., in: text)
                let match = regex.firstMatch(in: text, range: range)
                #expect(match == nil, "Found forbidden external Bible version name in seed text")
            }
        }
    }

    @Test("Fresh temporary aib_user.sqlite migrates all 4 tables with unique constraints and re-running migrations is a no-op")
    func userDatabaseSchemaAndIdempotentMigrations() throws {
        let tempUserPath = makeTempUserDBPath()
        defer { try? FileManager.default.removeItem(atPath: tempUserPath) }

        let manager = try AIBDatabaseManager(userPath: tempUserPath)

        // Verify all 4 tables exist
        try manager.userWriter.read { db in
            let tables = Set(
                try String.fetchAll(
                    db,
                    sql: "SELECT name FROM sqlite_master WHERE type = 'table'"
                )
            )
            #expect(tables.contains("bookmarks"))
            #expect(tables.contains("highlights"))
            #expect(tables.contains("plan_enrollments"))
            #expect(tables.contains("plan_completed_readings"))
        }

        // Verify unique constraints on bookmarks, highlights, and plan_completed_readings
        try manager.userWriter.write { db in
            try db.execute(
                sql: """
                INSERT INTO bookmarks (id, edition_slug, book_code, chapter, verse, note, created_at)
                VALUES ('b1', 'clear-modern', 'ROM', 8, 28, 'note', 1700000000)
                """
            )
            #expect(throws: DatabaseError.self) {
                try db.execute(
                    sql: """
                    INSERT INTO bookmarks (id, edition_slug, book_code, chapter, verse, note, created_at)
                    VALUES ('b2', 'clear-modern', 'ROM', 8, 28, 'dup', 1700000001)
                    """
                )
            }

            // Highlights v2 supports multiple word/phrase spans per verse
            try db.execute(
                sql: """
                INSERT INTO highlights (id, edition_slug, book_code, chapter, verse, color_key, start_char, end_char, snippet, updated_at)
                VALUES ('h1', 'clear-modern', 'GAL', 5, 22, 'gold', 0, 10, 'But the fr', 1700000000)
                """
            )
            try db.execute(
                sql: """
                INSERT INTO highlights (id, edition_slug, book_code, chapter, verse, color_key, start_char, end_char, snippet, updated_at)
                VALUES ('h2', 'clear-modern', 'GAL', 5, 22, 'sage', 15, 25, 'Spirit is', 1700000001)
                """
            )
            let spanCount = try Int.fetchOne(
                db,
                sql: "SELECT COUNT(*) FROM highlights WHERE book_code = 'GAL' AND chapter = 5 AND verse = 22"
            ) ?? 0
            #expect(spanCount == 2)

            try db.execute(
                sql: """
                INSERT INTO plan_completed_readings (plan_id, day_number, book_code, chapter, completed_at)
                VALUES ('letters-grace-7', 1, 'GAL', 1, 1700000000)
                """
            )
            #expect(throws: DatabaseError.self) {
                try db.execute(
                    sql: """
                    INSERT INTO plan_completed_readings (plan_id, day_number, book_code, chapter, completed_at)
                    VALUES ('letters-grace-7', 1, 'GAL', 1, 1700000001)
                    """
                )
            }
        }

        // Re-running migrations (both directly and via re-opening AIBDatabaseManager) must be a no-op
        try AIBDatabaseManager.makeMigrator().migrate(manager.userWriter)
        let reopened = try AIBDatabaseManager(userPath: tempUserPath)
        let bookmarkCount = try reopened.userWriter.read { db in
            try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM bookmarks") ?? 0
        }
        #expect(bookmarkCount == 1)
    }

    @Test("In-memory fakes and ReaderPreferences defaults operate deterministically")
    func inMemoryFakesAndThemeSmoke() throws {
        let scripture = InMemoryScriptureRepository()
        let editions = try scripture.listEditions()
        #expect(editions.first?.shortCode == "AIBM")
        #expect(editions.first?.isMain == true)

        let prefsStore = InMemoryReaderPrefsStore()
        let defaults = prefsStore.load()
        #expect(defaults.editionSlug == "clear-modern")
        #expect(defaults.bookCode == "JHN")
        #expect(defaults.chapter == 1)
        #expect(ReaderPreferences.clampFontScale(2.5) == 1.80)
        #expect(ReaderPreferences.clampFontScale(0.2) == 0.75)

        // Verify AIBTheme tokens instantiate cleanly
        _ = AIBTheme.paper
        _ = AIBTheme.primary
        _ = AIBTheme.highlightFill(for: .gold)
        _ = AIBTheme.scriptureFont(scale: 1.1)
    }
}
