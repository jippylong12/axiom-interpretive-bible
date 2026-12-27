import Foundation
import GRDB

/// Offline SQLite FTS5 repository backed by `aib_seed.sqlite` (`verses_fts`).
public final class GRDBSearchRepository: SearchRepositoryProtocol, Sendable {
    private let seedReader: any DatabaseReader

    public init(seedReader: any DatabaseReader) {
        self.seedReader = seedReader
    }

    public convenience init(databaseManager: AIBDatabaseManager) {
        self.init(seedReader: databaseManager.seedReader)
    }

    public func search(
        editionSlug: String,
        query: String,
        testamentFilter: String?,
        bookCodeFilter: String?,
        limit: Int
    ) throws -> [AIBSearchHit] {
        guard limit > 0, let sanitized = Self.sanitizeQuery(query) else {
            return []
        }

        return try seedReader.read { db in
            var sql = """
            SELECT
                f.edition_slug,
                f.book_code,
                b.name AS book_name,
                f.chapter,
                f.verse,
                f.text
            FROM verses_fts f
            JOIN books b ON b.code = f.book_code
            WHERE verses_fts MATCH ?
              AND f.edition_slug = ?
            """
            var arguments: [any DatabaseValueConvertible] = [sanitized.ftsQuery, editionSlug]

            if let testamentFilter, !testamentFilter.isEmpty {
                sql += " AND b.testament = ?"
                arguments.append(testamentFilter)
            }
            if let bookCodeFilter, !bookCodeFilter.isEmpty {
                sql += " AND f.book_code = ?"
                arguments.append(bookCodeFilter)
            }

            sql += " ORDER BY bm25(verses_fts), b.book_number ASC, f.chapter ASC, f.verse ASC LIMIT ?"
            arguments.append(limit)

            let rows = try Row.fetchAll(db, sql: sql, arguments: StatementArguments(arguments))
            return rows.map { row in
                let text: String = row["text"]
                let lowered = text.lowercased()
                let presentTerms = sanitized.terms.filter { lowered.contains($0) }
                return AIBSearchHit(
                    editionSlug: row["edition_slug"],
                    bookCode: row["book_code"],
                    bookName: row["book_name"],
                    chapter: row["chapter"],
                    verse: row["verse"],
                    text: text,
                    matchedTerms: presentTerms.isEmpty ? sanitized.terms : presentTerms
                )
            }
        }
    }

    // MARK: - FTS5 Query Sanitization

    private enum QueryPart {
        case phrase([String])
        case token(String)
        case op(String)
    }

    private struct SanitizedQuery {
        let ftsQuery: String
        let terms: [String]
    }

    private static let infixOperators: Set<String> = ["AND", "OR", "NOT"]
    private static let strippedOperators: Set<String> = ["NEAR"]
    private static let unquotedStopWords: Set<String> = ["the", "of", "a", "an"]

    private static func sanitizeQuery(_ rawQuery: String) -> SanitizedQuery? {
        let trimmed = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let quoteCount = trimmed.reduce(into: 0) { count, ch in
            if ch == "\"" { count += 1 }
        }
        let normalized = quoteCount.isMultiple(of: 2)
            ? trimmed
            : trimmed.replacingOccurrences(of: "\"", with: " ")

        let segments = normalized.split(separator: "\"", omittingEmptySubsequences: false)
        var rawParts: [QueryPart] = []

        for (index, segment) in segments.enumerated() {
            let isQuoted = index % 2 == 1
            let words = segment
                .components(separatedBy: CharacterSet.alphanumerics.inverted)
                .filter { !$0.isEmpty }
            guard !words.isEmpty else { continue }

            if isQuoted {
                if words.count >= 2 {
                    rawParts.append(.phrase(words))
                } else {
                    rawParts.append(.token(words[0]))
                }
            } else {
                for word in words {
                    if strippedOperators.contains(word) {
                        continue
                    } else if infixOperators.contains(word) {
                        rawParts.append(.op(word))
                    } else {
                        rawParts.append(.token(word))
                    }
                }
            }
        }

        // Strip leading, trailing, and consecutive boolean operators so FTS5 never sees dangling syntax.
        var cleaned: [QueryPart] = []
        for part in rawParts {
            switch part {
            case .op:
                if let last = cleaned.last, case .op = last {
                    continue
                }
                if !cleaned.isEmpty {
                    cleaned.append(part)
                }
            case .phrase, .token:
                cleaned.append(part)
            }
        }
        while let last = cleaned.last, case .op = last {
            cleaned.removeLast()
        }

        let hasContentWord = cleaned.contains { part in
            switch part {
            case .phrase:
                return true
            case let .token(word):
                return !unquotedStopWords.contains(word.lowercased())
            case .op:
                return false
            }
        }
        if hasContentWord && !cleaned.contains(where: { if case .op = $0 { return true }; return false }) {
            cleaned = cleaned.filter { part in
                if case let .token(word) = part {
                    return !unquotedStopWords.contains(word.lowercased())
                }
                return true
            }
        }

        guard !cleaned.isEmpty else { return nil }

        var ftsFragments: [String] = []
        var uniqueTerms: [String] = []
        var seenTerms: Set<String> = []

        func appendTerm(_ term: String) {
            let lower = term.lowercased()
            if seenTerms.insert(lower).inserted {
                uniqueTerms.append(lower)
            }
        }

        var previousWasNot = false
        for part in cleaned {
            switch part {
            case let .phrase(words):
                ftsFragments.append("\"\(words.joined(separator: " "))\"")
                if !previousWasNot {
                    words.forEach(appendTerm)
                }
                previousWasNot = false
            case let .token(word):
                if word.count >= 4 {
                    ftsFragments.append("\"\(word)\"*")
                } else {
                    ftsFragments.append("\"\(word)\"")
                }
                if !previousWasNot {
                    appendTerm(word)
                }
                previousWasNot = false
            case let .op(op):
                ftsFragments.append(op)
                previousWasNot = (op == "NOT")
            }
        }

        return SanitizedQuery(
            ftsQuery: ftsFragments.joined(separator: " "),
            terms: uniqueTerms
        )
    }
}
