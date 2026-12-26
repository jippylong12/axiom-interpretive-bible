import Foundation
import Observation
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

@MainActor
@Observable
public final class VerseActionController {
    public let verse: AIBVerse
    public let bookName: String
    public let editionShortCode: String

    private let annotationRepository: any AnnotationRepositoryProtocol
    private let onAnnotationChanged: (() -> Void)?
    private let copyHandler: ((String) -> Void)?

    public private(set) var currentHighlight: HighlightColor?
    public private(set) var existingBookmark: AIBBookmark?
    public private(set) var isBookmarked: Bool = false
    public var noteText: String = "" {
        didSet {
            if noteText.count > AIBBookmark.maxNoteLength {
                noteText = String(noteText.prefix(AIBBookmark.maxNoteLength))
            }
        }
    }
    public private(set) var didSaveBookmarkRecently: Bool = false
    public private(set) var didCopyRecently: Bool = false
    public private(set) var errorMessage: String?

    public var noteCharacterCountText: String {
        "\(noteText.count)/\(AIBBookmark.maxNoteLength)"
    }

    public var headerTitle: String {
        "\(bookName) \(verse.chapter):\(verse.verse) · \(editionShortCode)"
    }

    public var formattedCC0Text: String {
        "\"\(verse.text)\" \u{2014} \(bookName) \(verse.chapter):\(verse.verse) (\(editionShortCode), CC0)"
    }

    public init(
        verse: AIBVerse,
        bookName: String? = nil,
        editionShortCode: String? = nil,
        annotationRepository: any AnnotationRepositoryProtocol,
        scriptureRepository: (any ScriptureRepositoryProtocol)? = nil,
        onAnnotationChanged: (() -> Void)? = nil,
        copyHandler: ((String) -> Void)? = nil
    ) {
        self.verse = verse
        self.annotationRepository = annotationRepository
        self.onAnnotationChanged = onAnnotationChanged
        self.copyHandler = copyHandler

        if let bookName, !bookName.isEmpty {
            self.bookName = bookName
        } else if let resolvedBook = try? scriptureRepository?
            .listBooks(editionSlug: verse.editionSlug)
            .first(where: { $0.code == verse.bookCode })?.name {
            self.bookName = resolvedBook
        } else {
            self.bookName = verse.bookCode
        }

        if let editionShortCode, !editionShortCode.isEmpty {
            self.editionShortCode = editionShortCode
        } else if let resolvedCode = try? scriptureRepository?
            .listEditions()
            .first(where: { $0.slug == verse.editionSlug })?.shortCode {
            self.editionShortCode = resolvedCode
        } else {
            self.editionShortCode = Self.fallbackShortCode(for: verse.editionSlug)
        }

        loadState()
    }

    public func loadState() {
        do {
            let annotations = try annotationRepository.annotationsForChapter(
                editionSlug: verse.editionSlug,
                bookCode: verse.bookCode,
                chapter: verse.chapter
            )
            currentHighlight = annotations.highlights[verse.verse]?.color
            let bookmark = annotations.bookmarks[verse.verse]
            existingBookmark = bookmark
            isBookmarked = bookmark != nil
            noteText = bookmark?.note ?? ""
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func saveBookmark() {
        let clamped = String(noteText.prefix(AIBBookmark.maxNoteLength))
        do {
            let saved = try annotationRepository.upsertBookmark(
                editionSlug: verse.editionSlug,
                bookCode: verse.bookCode,
                chapter: verse.chapter,
                verse: verse.verse,
                note: clamped
            )
            existingBookmark = saved
            isBookmarked = true
            noteText = saved.note
            didSaveBookmarkRecently = true
            errorMessage = nil
            onAnnotationChanged?()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func removeBookmark() {
        guard let bookmarkId = existingBookmark?.id else { return }
        do {
            try annotationRepository.removeBookmark(id: bookmarkId)
            existingBookmark = nil
            isBookmarked = false
            noteText = ""
            didSaveBookmarkRecently = false
            errorMessage = nil
            onAnnotationChanged?()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func toggleBookmark() {
        if isBookmarked {
            removeBookmark()
        } else {
            saveBookmark()
        }
    }

    public func applyHighlight(_ color: HighlightColor?) {
        do {
            try annotationRepository.setHighlight(
                editionSlug: verse.editionSlug,
                bookCode: verse.bookCode,
                chapter: verse.chapter,
                verse: verse.verse,
                color: color
            )
            currentHighlight = color
            errorMessage = nil
            onAnnotationChanged?()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func toggleHighlight(_ color: HighlightColor) {
        if currentHighlight == color {
            applyHighlight(nil)
        } else {
            applyHighlight(color)
        }
    }

    public func clearHighlight() {
        applyHighlight(nil)
    }

    @discardableResult
    public func copyVerse() -> String {
        let formatted = formattedCC0Text
        if let copyHandler {
            copyHandler(formatted)
        } else {
            #if canImport(UIKit)
            UIPasteboard.general.string = formatted
            #elseif canImport(AppKit)
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(formatted, forType: .string)
            #endif
        }
        didCopyRecently = true
        return formatted
    }

    private static func fallbackShortCode(for editionSlug: String) -> String {
        switch editionSlug {
        case "clear-modern": "AIBM"
        case "anchor-literal": "AIBL"
        case "patristic-byzantine": "AIBP"
        case "catholic-heritage": "AIBC"
        case "hebraic-roots": "AIBH"
        case "grace-devotional": "AIBG"
        default: editionSlug.uppercased()
        }
    }
}
