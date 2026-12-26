import Foundation
import GRDB

/// GRDB-backed repository for writable user bookmarks and 4-color highlights.
/// Reads/writes user annotations in `aib_user.sqlite` and enriches book names
/// and verse preview text from `aib_seed.sqlite` without nesting database locks.
public final class GRDBAnnotationRepository: AnnotationRepositoryProtocol, Sendable {
    private let seedReader: any DatabaseReader
    private let userWriter: any DatabaseWriter

    private struct VerseCoordinate: Hashable {
        let editionSlug: String
        let bookCode: String
        let chapter: Int
        let verse: Int
    }

    private struct ChapterCoordinate: Hashable {
        let editionSlug: String
        let bookCode: String
        let chapter: Int
    }

    private struct RawBookmark {
        let id: String
        let editionSlug: String
        let bookCode: String
        let chapter: Int
        let verse: Int
        let note: String
        let createdAt: Date

        var coordinate: VerseCoordinate {
            VerseCoordinate(editionSlug: editionSlug, bookCode: bookCode, chapter: chapter, verse: verse)
        }
    }

    private struct RawHighlight {
        let id: String
        let editionSlug: String
        let bookCode: String
        let chapter: Int
        let verse: Int
        let color: HighlightColor
        let startChar: Int?
        let endChar: Int?
        let snippet: String
        let updatedAt: Date

        var coordinate: VerseCoordinate {
            VerseCoordinate(editionSlug: editionSlug, bookCode: bookCode, chapter: chapter, verse: verse)
        }
    }

    private struct SeedEnrichment {
        let bookNames: [String: String]
        let verseTexts: [VerseCoordinate: String]

        static let empty = SeedEnrichment(bookNames: [:], verseTexts: [:])
    }

    public init(databaseManager: AIBDatabaseManager) {
        self.seedReader = databaseManager.seedReader
        self.userWriter = databaseManager.userWriter
    }

    public init(seedReader: any DatabaseReader, userWriter: any DatabaseWriter) {
        self.seedReader = seedReader
        self.userWriter = userWriter
    }

    public func annotationsForChapter(
        editionSlug: String,
        bookCode: String,
        chapter: Int
    ) throws -> (bookmarks: [Int: AIBBookmark], highlights: [Int: AIBHighlight]) {
        let (rawBookmarks, rawHighlights) = try userWriter.read { db -> ([RawBookmark], [RawHighlight]) in
            let bookmarkRows = try Row.fetchAll(
                db,
                sql: """
                SELECT id, edition_slug, book_code, chapter, verse, note, created_at
                FROM bookmarks
                WHERE edition_slug = ? AND book_code = ? AND chapter = ?
                """,
                arguments: [editionSlug, bookCode, chapter]
            )
            let highlightRows = try Row.fetchAll(
                db,
                sql: """
                SELECT id, edition_slug, book_code, chapter, verse, color_key, start_char, end_char, snippet, updated_at
                FROM highlights
                WHERE edition_slug = ? AND book_code = ? AND chapter = ?
                ORDER BY verse ASC, start_char ASC, rowid ASC
                """,
                arguments: [editionSlug, bookCode, chapter]
            )
            return (bookmarkRows.map(Self.decodeBookmark), highlightRows.compactMap(Self.decodeHighlight))
        }

        guard !rawBookmarks.isEmpty || !rawHighlights.isEmpty else {
            return ([:], [:])
        }

        let coords = rawBookmarks.map(\.coordinate) + rawHighlights.map(\.coordinate)
        let enrichment = try fetchEnrichment(for: coords)

        var bookmarksByVerse: [Int: AIBBookmark] = [:]
        for raw in rawBookmarks {
            bookmarksByVerse[raw.verse] = enrich(raw, with: enrichment)
        }

        var highlightsByVerse: [Int: AIBHighlight] = [:]
        for raw in rawHighlights {
            let enriched = enrich(raw, with: enrichment)
            if highlightsByVerse[raw.verse] == nil || enriched.isWholeVerse {
                highlightsByVerse[raw.verse] = enriched
            }
        }

        return (bookmarksByVerse, highlightsByVerse)
    }

    public func chapterHighlightSpans(
        editionSlug: String,
        bookCode: String,
        chapter: Int
    ) throws -> [Int: [AIBHighlight]] {
        let rawHighlights = try userWriter.read { db -> [RawHighlight] in
            let rows = try Row.fetchAll(
                db,
                sql: """
                SELECT id, edition_slug, book_code, chapter, verse, color_key, start_char, end_char, snippet, updated_at
                FROM highlights
                WHERE edition_slug = ? AND book_code = ? AND chapter = ?
                ORDER BY verse ASC, start_char ASC, rowid ASC
                """,
                arguments: [editionSlug, bookCode, chapter]
            )
            return rows.compactMap(Self.decodeHighlight)
        }

        guard !rawHighlights.isEmpty else { return [:] }
        let enrichment = try fetchEnrichment(for: rawHighlights.map(\.coordinate))
        var grouped: [Int: [AIBHighlight]] = [:]
        for raw in rawHighlights {
            grouped[raw.verse, default: []].append(enrich(raw, with: enrichment))
        }
        return grouped
    }

    @discardableResult
    public func upsertBookmark(
        editionSlug: String,
        bookCode: String,
        chapter: Int,
        verse: Int,
        note: String
    ) throws -> AIBBookmark {
        let clampedNote = String(
            note.trimmingCharacters(in: .whitespacesAndNewlines)
                .prefix(AIBBookmark.maxNoteLength)
        )
        let nowSeconds = Int64(Date().timeIntervalSince1970)
        let newID = UUID().uuidString

        let raw = try userWriter.write { db -> RawBookmark in
            try db.execute(
                sql: """
                INSERT INTO bookmarks (id, edition_slug, book_code, chapter, verse, note, created_at)
                VALUES (?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(edition_slug, book_code, chapter, verse)
                DO UPDATE SET note = excluded.note
                """,
                arguments: [newID, editionSlug, bookCode, chapter, verse, clampedNote, nowSeconds]
            )

            guard let row = try Row.fetchOne(
                db,
                sql: """
                SELECT id, edition_slug, book_code, chapter, verse, note, created_at
                FROM bookmarks
                WHERE edition_slug = ? AND book_code = ? AND chapter = ? AND verse = ?
                """,
                arguments: [editionSlug, bookCode, chapter, verse]
            ) else {
                throw DatabaseError(message: "Failed to load upserted bookmark.")
            }
            return Self.decodeBookmark(row)
        }

        let enrichment = try fetchEnrichment(for: [raw.coordinate])
        return enrich(raw, with: enrichment)
    }

    public func removeBookmark(id: String) throws {
        try userWriter.write { db in
            try db.execute(
                sql: "DELETE FROM bookmarks WHERE id = ?",
                arguments: [id]
            )
        }
    }

    @discardableResult
    public func toggleBookmark(
        editionSlug: String,
        bookCode: String,
        chapter: Int,
        verse: Int
    ) throws -> Bool {
        let nowSeconds = Int64(Date().timeIntervalSince1970)
        let newID = UUID().uuidString

        return try userWriter.write { db in
            if let existingID = try String.fetchOne(
                db,
                sql: """
                SELECT id FROM bookmarks
                WHERE edition_slug = ? AND book_code = ? AND chapter = ? AND verse = ?
                """,
                arguments: [editionSlug, bookCode, chapter, verse]
            ) {
                try db.execute(
                    sql: "DELETE FROM bookmarks WHERE id = ?",
                    arguments: [existingID]
                )
                return false
            }

            try db.execute(
                sql: """
                INSERT INTO bookmarks (id, edition_slug, book_code, chapter, verse, note, created_at)
                VALUES (?, ?, ?, ?, ?, '', ?)
                """,
                arguments: [newID, editionSlug, bookCode, chapter, verse, nowSeconds]
            )
            return true
        }
    }

    public func setHighlight(
        editionSlug: String,
        bookCode: String,
        chapter: Int,
        verse: Int,
        color: HighlightColor?
    ) throws {
        let nowSeconds = Int64(Date().timeIntervalSince1970)

        try userWriter.write { db in
            try Self.applyHighlight(
                db,
                editionSlug: editionSlug,
                bookCode: bookCode,
                chapter: chapter,
                verse: verse,
                color: color,
                timestampSeconds: nowSeconds
            )
        }
    }

    public func setHighlights(
        editionSlug: String,
        bookCode: String,
        chapter: Int,
        verses: [Int],
        color: HighlightColor?
    ) async throws {
        let uniqueVerses = Set(verses)
        guard !uniqueVerses.isEmpty else { return }

        let nowSeconds = Int64(Date().timeIntervalSince1970)

        try await userWriter.write { db in
            for verse in uniqueVerses {
                try Self.applyHighlight(
                    db,
                    editionSlug: editionSlug,
                    bookCode: bookCode,
                    chapter: chapter,
                    verse: verse,
                    color: color,
                    timestampSeconds: nowSeconds
                )
            }
        }
    }

    public func setHighlightSpans(
        editionSlug: String,
        bookCode: String,
        chapter: Int,
        verseSpans: [AIBVerseHighlightSpanRequest],
        color: HighlightColor?
    ) async throws {
        guard !verseSpans.isEmpty else { return }
        let nowSeconds = Int64(Date().timeIntervalSince1970)

        try await userWriter.write { db in
            for req in verseSpans {
                let textLen = (req.fullVerseText as NSString).length
                guard textLen > 0 else { continue }
                let rows = try Row.fetchAll(
                    db,
                    sql: """
                    SELECT id, edition_slug, book_code, chapter, verse, color_key, start_char, end_char, snippet, updated_at
                    FROM highlights
                    WHERE edition_slug = ? AND book_code = ? AND chapter = ? AND verse = ?
                    ORDER BY start_char ASC, rowid ASC
                    """,
                    arguments: [editionSlug, bookCode, chapter, req.verse]
                )
                let existingSpans: [AIBHighlightSpan] = rows.compactMap(Self.decodeHighlight).map { raw in
                    let s = min(max(raw.startChar ?? 0, 0), textLen)
                    let e = min(max(raw.endChar ?? textLen, s), textLen)
                    return AIBHighlightSpan(start: s, end: e, color: raw.color)
                }
                let merged = mergeVerseHighlightSpans(
                    existing: existingSpans,
                    rangeStart: req.startChar,
                    rangeEnd: req.endChar,
                    color: color,
                    textLength: textLen
                )
                try db.execute(
                    sql: """
                    DELETE FROM highlights
                    WHERE edition_slug = ? AND book_code = ? AND chapter = ? AND verse = ?
                    """,
                    arguments: [editionSlug, bookCode, chapter, req.verse]
                )
                let nsText = req.fullVerseText as NSString
                for span in merged {
                    let isWhole = span.start <= 0 && span.end >= textLen
                    let snippet: String
                    if isWhole {
                        snippet = ""
                    } else {
                        let sub = nsText.substring(with: NSRange(location: span.start, length: span.end - span.start))
                            .trimmingCharacters(in: .whitespacesAndNewlines)
                        snippet = sub
                    }
                    try db.execute(
                        sql: """
                        INSERT INTO highlights (id, edition_slug, book_code, chapter, verse, color_key, start_char, end_char, snippet, updated_at)
                        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                        """,
                        arguments: [
                            UUID().uuidString,
                            editionSlug,
                            bookCode,
                            chapter,
                            req.verse,
                            span.color.rawValue,
                            isWhole ? nil : span.start,
                            isWhole ? nil : span.end,
                            snippet,
                            nowSeconds
                        ]
                    )
                }
            }
        }
    }

    public func removeHighlight(id: String) throws {
        try userWriter.write { db in
            try db.execute(sql: "DELETE FROM highlights WHERE id = ?", arguments: [id])
        }
    }

    public func restoreHighlight(_ highlight: AIBHighlight) throws {
        let nowSeconds = Int64(highlight.updatedAt.timeIntervalSince1970)
        try userWriter.write { db in
            try db.execute(
                sql: """
                INSERT OR REPLACE INTO highlights (id, edition_slug, book_code, chapter, verse, color_key, start_char, end_char, snippet, updated_at)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
                arguments: [
                    highlight.id,
                    highlight.editionSlug,
                    highlight.bookCode,
                    highlight.chapter,
                    highlight.verse,
                    highlight.color.rawValue,
                    highlight.startChar,
                    highlight.endChar,
                    highlight.isWholeVerse ? "" : highlight.previewText,
                    nowSeconds
                ]
            )
        }
    }

    private static func applyHighlight(
        _ db: Database,
        editionSlug: String,
        bookCode: String,
        chapter: Int,
        verse: Int,
        color: HighlightColor?,
        timestampSeconds: Int64
    ) throws {
        try db.execute(
            sql: """
            DELETE FROM highlights
            WHERE edition_slug = ? AND book_code = ? AND chapter = ? AND verse = ?
            """,
            arguments: [editionSlug, bookCode, chapter, verse]
        )
        guard let color else { return }

        let newID = UUID().uuidString
        try db.execute(
            sql: """
            INSERT INTO highlights (id, edition_slug, book_code, chapter, verse, color_key, start_char, end_char, snippet, updated_at)
            VALUES (?, ?, ?, ?, ?, ?, NULL, NULL, '', ?)
            """,
            arguments: [newID, editionSlug, bookCode, chapter, verse, color.rawValue, timestampSeconds]
        )
    }

    public func listBookmarks(searchQuery: String?) throws -> [AIBBookmark] {
        let rawBookmarks = try userWriter.read { db -> [RawBookmark] in
            let rows = try Row.fetchAll(
                db,
                sql: """
                SELECT id, edition_slug, book_code, chapter, verse, note, created_at
                FROM bookmarks
                ORDER BY created_at DESC, rowid DESC
                """
            )
            return rows.map(Self.decodeBookmark)
        }

        guard !rawBookmarks.isEmpty else { return [] }

        let enrichment = try fetchEnrichment(for: rawBookmarks.map(\.coordinate))
        let enriched = rawBookmarks.map { enrich($0, with: enrichment) }

        let needle = Self.normalizedSearchNeedle(searchQuery)
        guard !needle.isEmpty else { return enriched }

        return enriched.filter { bookmark in
            bookmark.note.lowercased().contains(needle)
                || bookmark.bookName.lowercased().contains(needle)
                || bookmark.previewText.lowercased().contains(needle)
        }
    }

    public func listHighlights(
        colorFilter: HighlightColor?,
        searchQuery: String?
    ) throws -> [AIBHighlight] {
        let rawHighlights = try userWriter.read { db -> [RawHighlight] in
            let rows: [Row]
            if let colorFilter {
                rows = try Row.fetchAll(
                    db,
                    sql: """
                    SELECT id, edition_slug, book_code, chapter, verse, color_key, start_char, end_char, snippet, updated_at
                    FROM highlights
                    WHERE color_key = ?
                    ORDER BY updated_at DESC, rowid DESC
                    """,
                    arguments: [colorFilter.rawValue]
                )
            } else {
                rows = try Row.fetchAll(
                    db,
                    sql: """
                    SELECT id, edition_slug, book_code, chapter, verse, color_key, start_char, end_char, snippet, updated_at
                    FROM highlights
                    ORDER BY updated_at DESC, rowid DESC
                    """
                )
            }
            return rows.compactMap(Self.decodeHighlight)
        }

        guard !rawHighlights.isEmpty else { return [] }

        let enrichment = try fetchEnrichment(for: rawHighlights.map(\.coordinate))
        let enriched = rawHighlights.map { enrich($0, with: enrichment) }

        let needle = Self.normalizedSearchNeedle(searchQuery)
        guard !needle.isEmpty else { return enriched }

        return enriched.filter { highlight in
            highlight.bookName.lowercased().contains(needle)
                || highlight.previewText.lowercased().contains(needle)
        }
    }

    // MARK: - Helpers

    private func fetchEnrichment(for coordinates: [VerseCoordinate]) throws -> SeedEnrichment {
        guard !coordinates.isEmpty else { return .empty }

        let chapters = Set(
            coordinates.map {
                ChapterCoordinate(editionSlug: $0.editionSlug, bookCode: $0.bookCode, chapter: $0.chapter)
            }
        )
        let neededVersesByChapter = Dictionary(grouping: coordinates) {
            ChapterCoordinate(editionSlug: $0.editionSlug, bookCode: $0.bookCode, chapter: $0.chapter)
        }

        return try seedReader.read { db in
            var bookNames: [String: String] = [:]
            let bookRows = try Row.fetchAll(db, sql: "SELECT code, name FROM books")
            for row in bookRows {
                if let code: String = row["code"], let name: String = row["name"] {
                    bookNames[code] = name
                }
            }

            var verseTexts: [VerseCoordinate: String] = [:]
            for chapterCoord in chapters {
                let neededVerses = Set(neededVersesByChapter[chapterCoord, default: []].map(\.verse))
                let verseRows = try Row.fetchAll(
                    db,
                    sql: """
                    SELECT verse, text
                    FROM verses
                    WHERE edition_slug = ? AND book_code = ? AND chapter = ?
                    """,
                    arguments: [chapterCoord.editionSlug, chapterCoord.bookCode, chapterCoord.chapter]
                )
                for row in verseRows {
                    let verseNum: Int = row["verse"]
                    if neededVerses.contains(verseNum), let text: String = row["text"] {
                        let coord = VerseCoordinate(
                            editionSlug: chapterCoord.editionSlug,
                            bookCode: chapterCoord.bookCode,
                            chapter: chapterCoord.chapter,
                            verse: verseNum
                        )
                        verseTexts[coord] = text
                    }
                }
            }

            return SeedEnrichment(bookNames: bookNames, verseTexts: verseTexts)
        }
    }

    private func enrich(_ raw: RawBookmark, with enrichment: SeedEnrichment) -> AIBBookmark {
        AIBBookmark(
            id: raw.id,
            editionSlug: raw.editionSlug,
            bookCode: raw.bookCode,
            chapter: raw.chapter,
            verse: raw.verse,
            note: raw.note,
            createdAt: raw.createdAt,
            bookName: enrichment.bookNames[raw.bookCode] ?? raw.bookCode,
            previewText: enrichment.verseTexts[raw.coordinate] ?? ""
        )
    }

    private func enrich(_ raw: RawHighlight, with enrichment: SeedEnrichment) -> AIBHighlight {
        let fullText = enrichment.verseTexts[raw.coordinate] ?? ""
        let resolvedPreview: String
        if !raw.snippet.isEmpty {
            resolvedPreview = raw.snippet
        } else if let s = raw.startChar, let e = raw.endChar, s < e {
            let ns = fullText as NSString
            let clampedS = min(max(s, 0), ns.length)
            let clampedE = min(max(e, clampedS), ns.length)
            resolvedPreview = clampedS < clampedE
                ? ns.substring(with: NSRange(location: clampedS, length: clampedE - clampedS))
                : fullText
        } else {
            resolvedPreview = fullText
        }
        return AIBHighlight(
            id: raw.id,
            editionSlug: raw.editionSlug,
            bookCode: raw.bookCode,
            chapter: raw.chapter,
            verse: raw.verse,
            color: raw.color,
            updatedAt: raw.updatedAt,
            bookName: enrichment.bookNames[raw.bookCode] ?? raw.bookCode,
            previewText: resolvedPreview,
            startChar: raw.startChar,
            endChar: raw.endChar
        )
    }

    private static func normalizedSearchNeedle(_ searchQuery: String?) -> String {
        searchQuery?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
    }

    private static func decodeBookmark(_ row: Row) -> RawBookmark {
        let timestamp: TimeInterval = row["created_at"]
        return RawBookmark(
            id: row["id"],
            editionSlug: row["edition_slug"],
            bookCode: row["book_code"],
            chapter: row["chapter"],
            verse: row["verse"],
            note: row["note"],
            createdAt: Date(timeIntervalSince1970: timestamp)
        )
    }

    private static func decodeHighlight(_ row: Row) -> RawHighlight? {
        let colorKey: String = row["color_key"]
        guard let color = HighlightColor(rawValue: colorKey) else { return nil }
        let timestamp: TimeInterval = row["updated_at"]
        let startChar: Int? = row["start_char"]
        let endChar: Int? = row["end_char"]
        let snippet: String = row["snippet"] ?? ""
        return RawHighlight(
            id: row["id"],
            editionSlug: row["edition_slug"],
            bookCode: row["book_code"],
            chapter: row["chapter"],
            verse: row["verse"],
            color: color,
            startChar: startChar,
            endChar: endChar,
            snippet: snippet,
            updatedAt: Date(timeIntervalSince1970: timestamp)
        )
    }
}
