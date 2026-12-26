import Foundation
import Observation
import SwiftUI

public enum SearchTestamentFilter: String, CaseIterable, Identifiable, Sendable, Equatable {
    case all
    case oldTestament
    case newTestament

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .all: "All"
        case .oldTestament: "Old Testament"
        case .newTestament: "New Testament"
        }
    }

    public var repositoryValue: String? {
        switch self {
        case .all: nil
        case .oldTestament: "OT"
        case .newTestament: "NT"
        }
    }
}

@MainActor
@Observable
public final class SearchViewModel {
    private let searchRepository: any SearchRepositoryProtocol
    private let resultLimit: Int

    public var editionSlug: String {
        didSet {
            if editionSlug != oldValue {
                executeSearch()
            }
        }
    }

    public var editionShortCode: String

    public var query: String = "" {
        didSet {
            if query != oldValue {
                executeSearch()
            }
        }
    }

    public var testamentFilter: SearchTestamentFilter = .all {
        didSet {
            if testamentFilter != oldValue {
                executeSearch()
            }
        }
    }

    public private(set) var hits: [AIBSearchHit] = []
    public private(set) var errorMessage: String?

    public var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public var isQueryEmpty: Bool {
        trimmedQuery.isEmpty
    }

    public var resultCountText: String {
        if isQueryEmpty {
            return "Offline FTS5"
        }
        return hits.count == 1 ? "1 result" : "\(hits.count) results"
    }

    public init(
        searchRepository: any SearchRepositoryProtocol,
        editionSlug: String = ReaderPreferences.defaultEditionSlug,
        editionShortCode: String = "AIBM",
        resultLimit: Int = 100
    ) {
        self.searchRepository = searchRepository
        self.editionSlug = editionSlug
        self.editionShortCode = editionShortCode
        self.resultLimit = resultLimit
    }

    public func search(_ newQuery: String) {
        query = newQuery
    }

    public func clearFilters() {
        testamentFilter = .all
    }

    public func clearSearch() {
        query = ""
    }

    public func syncEdition(slug: String, shortCode: String) {
        editionShortCode = shortCode
        if editionSlug != slug {
            editionSlug = slug
        }
    }

    public static func highlightedText(
        _ text: String,
        matchedTerms: [String]
    ) -> AttributedString {
        var attributed = AttributedString(text)
        let terms = matchedTerms
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !terms.isEmpty else { return attributed }

        for term in terms {
            var searchStart = text.startIndex
            while searchStart < text.endIndex,
                  let range = text.range(
                      of: term,
                      options: [.caseInsensitive, .diacriticInsensitive],
                      range: searchStart..<text.endIndex
                  ) {
                if let attrStart = AttributedString.Index(range.lowerBound, within: attributed),
                   let attrEnd = AttributedString.Index(range.upperBound, within: attributed) {
                    attributed[attrStart..<attrEnd].inlinePresentationIntent = .stronglyEmphasized
                    attributed[attrStart..<attrEnd].foregroundColor = AIBTheme.primary
                }
                searchStart = range.upperBound
            }
        }
        return attributed
    }

    private func executeSearch() {
        let currentQuery = trimmedQuery
        guard !currentQuery.isEmpty else {
            hits = []
            errorMessage = nil
            return
        }

        do {
            hits = try searchRepository.search(
                editionSlug: editionSlug,
                query: currentQuery,
                testamentFilter: testamentFilter.repositoryValue,
                bookCodeFilter: nil,
                limit: resultLimit
            )
            errorMessage = nil
        } catch {
            hits = []
            errorMessage = error.localizedDescription
        }
    }
}
