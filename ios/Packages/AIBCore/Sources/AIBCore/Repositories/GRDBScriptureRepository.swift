import Foundation
import GRDB

/// Read-only GRDB repository backed by `aib_seed.sqlite` for querying editions, books, chapters, verses, and manuscript footnotes.
public final class GRDBScriptureRepository: ScriptureRepositoryProtocol, Sendable {
    private let seedReader: any DatabaseReader

    public init(seedReader: any DatabaseReader) {
        self.seedReader = seedReader
    }

    public convenience init(databaseManager: AIBDatabaseManager) {
        self.init(seedReader: databaseManager.seedReader)
    }

    public func listEditions() throws -> [AIBEdition] {
        try seedReader.read { db in
            let rows = try Row.fetchAll(
                db,
                sql: """
                SELECT
                    slug,
                    short_code,
                    display_name,
                    tradition_family,
                    tagline,
                    creed_summary,
                    is_main,
                    sort_order
                FROM editions
                ORDER BY sort_order ASC
                """
            )
            return rows.map { row in
                AIBEdition(
                    slug: row["slug"],
                    shortCode: row["short_code"],
                    displayName: row["display_name"],
                    traditionFamily: row["tradition_family"],
                    tagline: row["tagline"],
                    creedSummary: row["creed_summary"],
                    isMain: (row["is_main"] as Int) != 0,
                    sortOrder: row["sort_order"]
                )
            }
        }
    }

    public func listBooks(editionSlug: String) throws -> [AIBBook] {
        try seedReader.read { db in
            let rows = try Row.fetchAll(
                db,
                sql: """
                SELECT
                    b.book_number,
                    b.code,
                    b.name,
                    b.testament,
                    b.chapter_count,
                    COALESCE(eb.translated_chapters, 0) AS translated_chapters,
                    COALESCE(eb.translated_verses, 0) AS translated_verses,
                    COALESCE(eb.is_complete, 0) AS is_complete
                FROM books b
                LEFT JOIN edition_books eb
                    ON eb.book_code = b.code
                    AND eb.edition_slug = ?
                ORDER BY b.book_number ASC
                """,
                arguments: [editionSlug]
            )
            return rows.map(Self.mapBook(row:))
        }
    }

    public func availableChapters(editionSlug: String, bookCode: String) throws -> [Int] {
        try seedReader.read { db in
            try Int.fetchAll(
                db,
                sql: """
                SELECT DISTINCT chapter
                FROM verses
                WHERE edition_slug = ? AND book_code = ?
                ORDER BY chapter ASC
                """,
                arguments: [editionSlug, bookCode]
            )
        }
    }

    public func loadChapter(editionSlug: String, bookCode: String, chapter: Int) throws -> AIBChapterPayload {
        try seedReader.read { db in
            let bookRow = try Row.fetchOne(
                db,
                sql: """
                SELECT
                    b.book_number,
                    b.code,
                    b.name,
                    b.testament,
                    b.chapter_count,
                    COALESCE(eb.translated_chapters, 0) AS translated_chapters,
                    COALESCE(eb.translated_verses, 0) AS translated_verses,
                    COALESCE(eb.is_complete, 0) AS is_complete
                FROM books b
                LEFT JOIN edition_books eb
                    ON eb.book_code = b.code
                    AND eb.edition_slug = ?
                WHERE b.code = ?
                """,
                arguments: [editionSlug, bookCode]
            )

            let book = bookRow.map(Self.mapBook(row:)) ?? AIBBook(
                bookNumber: 0,
                code: bookCode,
                name: bookCode,
                testament: "NT",
                chapterCount: max(1, chapter),
                translatedChapters: 0,
                translatedVerses: 0,
                isComplete: false
            )

            let verseRows = try Row.fetchAll(
                db,
                sql: """
                SELECT edition_slug, book_number, book_code, chapter, verse, text
                FROM verses
                WHERE edition_slug = ? AND book_code = ? AND chapter = ?
                ORDER BY verse ASC
                """,
                arguments: [editionSlug, bookCode, chapter]
            )
            let verses = verseRows.map { row in
                AIBVerse(
                    editionSlug: row["edition_slug"],
                    bookNumber: row["book_number"],
                    bookCode: row["book_code"],
                    chapter: row["chapter"],
                    verse: row["verse"],
                    text: row["text"]
                )
            }

            let footnoteRows = try Row.fetchAll(
                db,
                sql: """
                SELECT book_code, chapter, verse_start, verse_end, footnote_text
                FROM bracketed_pericopes
                WHERE book_code = ? AND chapter = ?
                ORDER BY verse_start ASC
                """,
                arguments: [bookCode, chapter]
            )
            let footnotes = footnoteRows.map { row in
                AIBBracketFootnote(
                    bookCode: row["book_code"],
                    chapter: row["chapter"],
                    verseStart: row["verse_start"],
                    verseEnd: row["verse_end"],
                    footnoteText: row["footnote_text"]
                )
            }

            let (previousChapter, nextChapter) = try Self.navigationTargets(
                db: db,
                editionSlug: editionSlug,
                bookNumber: book.bookNumber,
                chapter: chapter,
                hasVersesInCurrentChapter: !verses.isEmpty
            )

            return AIBChapterPayload(
                editionSlug: editionSlug,
                book: book,
                chapter: chapter,
                verses: verses,
                footnotes: footnotes,
                previousChapter: previousChapter,
                nextChapter: nextChapter
            )
        }
    }

    private static func mapBook(row: Row) -> AIBBook {
        AIBBook(
            bookNumber: row["book_number"],
            code: row["code"],
            name: row["name"],
            testament: row["testament"],
            chapterCount: row["chapter_count"],
            translatedChapters: row["translated_chapters"],
            translatedVerses: row["translated_verses"],
            isComplete: (row["is_complete"] as Int) != 0
        )
    }

    private static func navigationTargets(
        db: Database,
        editionSlug: String,
        bookNumber: Int,
        chapter: Int,
        hasVersesInCurrentChapter: Bool
    ) throws -> (previous: AIBChapterNavTarget?, next: AIBChapterNavTarget?) {
        guard hasVersesInCurrentChapter, bookNumber > 0 else {
            return (nil, nil)
        }

        let prevRow = try Row.fetchOne(
            db,
            sql: """
            SELECT v.book_code, v.chapter
            FROM verses v
            JOIN books b ON b.code = v.book_code
            WHERE v.edition_slug = ?
              AND (b.book_number < ? OR (b.book_number = ? AND v.chapter < ?))
            ORDER BY b.book_number DESC, v.chapter DESC
            LIMIT 1
            """,
            arguments: [editionSlug, bookNumber, bookNumber, chapter]
        )

        let nextRow = try Row.fetchOne(
            db,
            sql: """
            SELECT v.book_code, v.chapter
            FROM verses v
            JOIN books b ON b.code = v.book_code
            WHERE v.edition_slug = ?
              AND (b.book_number > ? OR (b.book_number = ? AND v.chapter > ?))
            ORDER BY b.book_number ASC, v.chapter ASC
            LIMIT 1
            """,
            arguments: [editionSlug, bookNumber, bookNumber, chapter]
        )

        let previous = prevRow.map {
            AIBChapterNavTarget(bookCode: $0["book_code"], chapter: $0["chapter"])
        }
        let next = nextRow.map {
            AIBChapterNavTarget(bookCode: $0["book_code"], chapter: $0["chapter"])
        }
        return (previous, next)
    }
}
