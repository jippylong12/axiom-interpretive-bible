import Foundation

// MARK: - Scripture Repository

public protocol ScriptureRepositoryProtocol: Sendable {
    func listEditions() throws -> [AIBEdition]
    func listBooks(editionSlug: String) throws -> [AIBBook]
    func availableChapters(editionSlug: String, bookCode: String) throws -> [Int]
    func loadChapter(editionSlug: String, bookCode: String, chapter: Int) throws -> AIBChapterPayload
}

// MARK: - Offline FTS5 Search Repository

public protocol SearchRepositoryProtocol: Sendable {
    func search(
        editionSlug: String,
        query: String,
        testamentFilter: String?,
        bookCodeFilter: String?,
        limit: Int
    ) throws -> [AIBSearchHit]
}

public extension SearchRepositoryProtocol {
    func search(
        editionSlug: String,
        query: String,
        testamentFilter: String? = nil,
        bookCodeFilter: String? = nil,
        limit: Int = 100
    ) throws -> [AIBSearchHit] {
        try search(
            editionSlug: editionSlug,
            query: query,
            testamentFilter: testamentFilter,
            bookCodeFilter: bookCodeFilter,
            limit: limit
        )
    }
}

// MARK: - User Annotations Repository

public protocol AnnotationRepositoryProtocol: Sendable {
    func annotationsForChapter(
        editionSlug: String,
        bookCode: String,
        chapter: Int
    ) throws -> (bookmarks: [Int: AIBBookmark], highlights: [Int: AIBHighlight])

    func chapterHighlightSpans(
        editionSlug: String,
        bookCode: String,
        chapter: Int
    ) throws -> [Int: [AIBHighlight]]

    @discardableResult
    func upsertBookmark(
        editionSlug: String,
        bookCode: String,
        chapter: Int,
        verse: Int,
        note: String
    ) throws -> AIBBookmark

    func removeBookmark(id: String) throws

    @discardableResult
    func toggleBookmark(
        editionSlug: String,
        bookCode: String,
        chapter: Int,
        verse: Int
    ) throws -> Bool

    func setHighlight(
        editionSlug: String,
        bookCode: String,
        chapter: Int,
        verse: Int,
        color: HighlightColor?
    ) throws

    func setHighlights(
        editionSlug: String,
        bookCode: String,
        chapter: Int,
        verses: [Int],
        color: HighlightColor?
    ) async throws

    func setHighlightSpans(
        editionSlug: String,
        bookCode: String,
        chapter: Int,
        verseSpans: [AIBVerseHighlightSpanRequest],
        color: HighlightColor?
    ) async throws

    func removeHighlight(id: String) throws

    func restoreHighlight(_ highlight: AIBHighlight) throws

    func listBookmarks(searchQuery: String?) throws -> [AIBBookmark]

    func listHighlights(
        colorFilter: HighlightColor?,
        searchQuery: String?
    ) throws -> [AIBHighlight]
}

public extension AnnotationRepositoryProtocol {
    func listBookmarks(searchQuery: String? = nil) throws -> [AIBBookmark] {
        try listBookmarks(searchQuery: searchQuery)
    }

    func listHighlights(
        colorFilter: HighlightColor? = nil,
        searchQuery: String? = nil
    ) throws -> [AIBHighlight] {
        try listHighlights(colorFilter: colorFilter, searchQuery: searchQuery)
    }
}

// MARK: - Reader Preferences Store

public protocol ReaderPrefsStoreProtocol: Sendable {
    func load() -> ReaderPreferences
    func save(_ preferences: ReaderPreferences)
}

// MARK: - Offline Reading Plans Repository

public protocol ReadingPlanRepositoryProtocol: Sendable {
    func listPlans(now: Date) throws -> [AIBPlanProgressSummary]
    func loadPlanDays(planId: String) throws -> [AIBReadingPlanDay]
    func setActivePlan(planId: String, now: Date) throws
    func setReadingCompleted(
        planId: String,
        dayNumber: Int,
        bookCode: String,
        chapter: Int,
        completed: Bool,
        now: Date
    ) throws
    func setDayCompleted(
        planId: String,
        dayNumber: Int,
        completed: Bool,
        now: Date
    ) throws
    func resetPlanProgress(planId: String) throws
}

public extension ReadingPlanRepositoryProtocol {
    func listPlans(now: Date = Date()) throws -> [AIBPlanProgressSummary] {
        try listPlans(now: now)
    }

    func setActivePlan(planId: String, now: Date = Date()) throws {
        try setActivePlan(planId: planId, now: now)
    }

    func setReadingCompleted(
        planId: String,
        dayNumber: Int,
        bookCode: String,
        chapter: Int,
        completed: Bool,
        now: Date = Date()
    ) throws {
        try setReadingCompleted(
            planId: planId,
            dayNumber: dayNumber,
            bookCode: bookCode,
            chapter: chapter,
            completed: completed,
            now: now
        )
    }

    func setDayCompleted(
        planId: String,
        dayNumber: Int,
        completed: Bool,
        now: Date = Date()
    ) throws {
        try setDayCompleted(planId: planId, dayNumber: dayNumber, completed: completed, now: now)
    }
}
