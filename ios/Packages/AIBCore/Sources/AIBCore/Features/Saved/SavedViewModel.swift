import Foundation
import Observation

public enum SavedSegment: String, Sendable, CaseIterable, Identifiable, Hashable {
    case bookmarks = "Bookmarks"
    case highlights = "Highlights"

    public var id: String { rawValue }
    public var title: String { rawValue }
}

public enum DeletedAnnotation: Sendable, Equatable {
    case bookmark(AIBBookmark)
    case highlight(AIBHighlight)

    public var bannerMessage: String {
        switch self {
        case .bookmark: "Bookmark deleted"
        case .highlight: "Highlight deleted"
        }
    }
}

/// Manages Saved Library state across segmented Bookmarks and Highlights,
/// swatch filtering, search, explicit inline note editing, and Undo deletion.
@MainActor
@Observable
public final class SavedViewModel {
    private let annotationRepository: any AnnotationRepositoryProtocol
    private let scriptureRepository: (any ScriptureRepositoryProtocol)?

    public var segment: SavedSegment = .bookmarks {
        didSet {
            if segment != .bookmarks {
                editingBookmarkID = nil
                editingNoteText = ""
            }
        }
    }

    public var searchQuery: String = "" {
        didSet {
            if searchQuery != oldValue {
                refreshResults()
            }
        }
    }

    public private(set) var selectedColor: HighlightColor?
    public private(set) var bookmarks: [AIBBookmark] = []
    public private(set) var highlights: [AIBHighlight] = []
    public private(set) var lastDeleted: DeletedAnnotation?
    public private(set) var editingBookmarkID: String?
    public var editingNoteText: String = "" {
        didSet {
            if editingNoteText.count > AIBBookmark.maxNoteLength {
                editingNoteText = String(editingNoteText.prefix(AIBBookmark.maxNoteLength))
            }
        }
    }
    public private(set) var errorMessage: String?

    private var editionShortCodes: [String: String] = [:]

    public init(
        annotationRepository: any AnnotationRepositoryProtocol,
        scriptureRepository: (any ScriptureRepositoryProtocol)? = nil
    ) {
        self.annotationRepository = annotationRepository
        self.scriptureRepository = scriptureRepository
    }

    public func load() {
        if let scriptureRepository {
            do {
                let editions = try scriptureRepository.listEditions()
                for edition in editions {
                    editionShortCodes[edition.slug] = edition.shortCode
                }
            } catch {
                errorMessage = error.localizedDescription
            }
        }
        refreshResults()
    }

    public func refreshResults() {
        let query = normalizedSearchQuery
        do {
            bookmarks = try annotationRepository.listBookmarks(searchQuery: query)
            highlights = try annotationRepository.listHighlights(
                colorFilter: selectedColor,
                searchQuery: query
            )
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func selectSegment(_ newSegment: SavedSegment) {
        segment = newSegment
    }

    public func selectColor(_ color: HighlightColor?) {
        if let color, selectedColor == color {
            selectedColor = nil
        } else {
            selectedColor = color
        }
        refreshResults()
    }

    public func updateSearchQuery(_ query: String) {
        searchQuery = query
    }

    public func clearFilters() {
        selectedColor = nil
        if searchQuery.isEmpty {
            refreshResults()
        } else {
            searchQuery = ""
        }
    }

    public func beginEditingNote(for bookmark: AIBBookmark) {
        editingBookmarkID = bookmark.id
        editingNoteText = bookmark.note
    }

    public func cancelEditingNote() {
        editingBookmarkID = nil
        editingNoteText = ""
    }

    public func saveEditedNote() {
        guard let editingBookmarkID,
              let bookmark = bookmarks.first(where: { $0.id == editingBookmarkID }) else {
            cancelEditingNote()
            return
        }

        let clamped = String(editingNoteText.prefix(AIBBookmark.maxNoteLength))
        do {
            try annotationRepository.upsertBookmark(
                editionSlug: bookmark.editionSlug,
                bookCode: bookmark.bookCode,
                chapter: bookmark.chapter,
                verse: bookmark.verse,
                note: clamped
            )
            self.editingBookmarkID = nil
            self.editingNoteText = ""
            refreshResults()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func deleteBookmark(_ bookmark: AIBBookmark) {
        do {
            try annotationRepository.removeBookmark(id: bookmark.id)
            if editingBookmarkID == bookmark.id {
                cancelEditingNote()
            }
            lastDeleted = .bookmark(bookmark)
            refreshResults()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func deleteHighlight(_ highlight: AIBHighlight) {
        do {
            try annotationRepository.setHighlight(
                editionSlug: highlight.editionSlug,
                bookCode: highlight.bookCode,
                chapter: highlight.chapter,
                verse: highlight.verse,
                color: nil
            )
            lastDeleted = .highlight(highlight)
            refreshResults()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func undoLastDelete() {
        guard let lastDeleted else { return }

        do {
            switch lastDeleted {
            case .bookmark(let bookmark):
                try annotationRepository.upsertBookmark(
                    editionSlug: bookmark.editionSlug,
                    bookCode: bookmark.bookCode,
                    chapter: bookmark.chapter,
                    verse: bookmark.verse,
                    note: bookmark.note
                )
                segment = .bookmarks
            case .highlight(let highlight):
                try annotationRepository.setHighlight(
                    editionSlug: highlight.editionSlug,
                    bookCode: highlight.bookCode,
                    chapter: highlight.chapter,
                    verse: highlight.verse,
                    color: highlight.color
                )
                if let selectedColor, selectedColor != highlight.color {
                    self.selectedColor = nil
                }
                segment = .highlights
            }
            self.lastDeleted = nil
            refreshResults()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func dismissUndoToast() {
        lastDeleted = nil
    }

    public func editionShortCode(for editionSlug: String) -> String {
        editionShortCodes[editionSlug] ?? AIBEdition.fallbackShortCode(for: editionSlug)
    }

    public func referenceTitle(bookCode: String, bookName: String, chapter: Int, verse: Int) -> String {
        let displayBook = bookName.isEmpty ? bookCode : bookName
        return "\(displayBook) \(chapter):\(verse)"
    }

    private var normalizedSearchQuery: String? {
        let trimmed = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
