import Foundation

// MARK: - Appearance & Highlight Enums

public enum AIBAppearanceMode: String, Sendable, Equatable, Codable, CaseIterable, Identifiable, Hashable {
    case system
    case light
    case dark

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }
}

public enum HighlightColor: String, Sendable, Equatable, Codable, CaseIterable, Identifiable, Hashable {
    case gold
    case terracotta
    case sage
    case indigo

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .gold: "Amber Gold"
        case .terracotta: "Terracotta"
        case .sage: "Sage"
        case .indigo: "Indigo"
        }
    }
}

// MARK: - Scripture Domain Models

public struct AIBEdition: Sendable, Equatable, Codable, Identifiable, Hashable {
    public var id: String { slug }

    public let slug: String
    public let shortCode: String
    public let displayName: String
    public let traditionFamily: String
    public let tagline: String
    public let creedSummary: String
    public let isMain: Bool
    public let sortOrder: Int

    public init(
        slug: String,
        shortCode: String,
        displayName: String,
        traditionFamily: String,
        tagline: String,
        creedSummary: String,
        isMain: Bool,
        sortOrder: Int
    ) {
        self.slug = slug
        self.shortCode = shortCode
        self.displayName = displayName
        self.traditionFamily = traditionFamily
        self.tagline = tagline
        self.creedSummary = creedSummary
        self.isMain = isMain
        self.sortOrder = sortOrder
    }

    public static func fallbackShortCode(for editionSlug: String) -> String {
        switch editionSlug {
        case "clear-modern": "AIBM"
        case "anchor-literal": "AIBL"
        case "patristic-byzantine": "AIBP"
        case "catholic-literary": "AIBC"
        case "messianic-hebraic": "AIBH"
        case "plain-global": "AIBG"
        default: editionSlug.uppercased()
        }
    }
}

public struct AIBBook: Sendable, Equatable, Codable, Identifiable, Hashable {
    public var id: String { code }

    public let bookNumber: Int
    public let code: String
    public let name: String
    public let testament: String
    public let chapterCount: Int
    public let translatedChapters: Int
    public let translatedVerses: Int
    public let isComplete: Bool

    public var isAvailableInEdition: Bool { translatedVerses > 0 }

    public init(
        bookNumber: Int,
        code: String,
        name: String,
        testament: String,
        chapterCount: Int,
        translatedChapters: Int,
        translatedVerses: Int,
        isComplete: Bool
    ) {
        self.bookNumber = bookNumber
        self.code = code
        self.name = name
        self.testament = testament
        self.chapterCount = chapterCount
        self.translatedChapters = translatedChapters
        self.translatedVerses = translatedVerses
        self.isComplete = isComplete
    }
}

public struct AIBVerse: Sendable, Equatable, Codable, Identifiable, Hashable {
    public var id: String { "\(editionSlug):\(bookCode):\(chapter):\(verse)" }

    public let editionSlug: String
    public let bookNumber: Int
    public let bookCode: String
    public let chapter: Int
    public let verse: Int
    public let text: String

    public init(
        editionSlug: String,
        bookNumber: Int,
        bookCode: String,
        chapter: Int,
        verse: Int,
        text: String
    ) {
        self.editionSlug = editionSlug
        self.bookNumber = bookNumber
        self.bookCode = bookCode
        self.chapter = chapter
        self.verse = verse
        self.text = text
    }
}

public struct AIBBracketFootnote: Sendable, Equatable, Codable, Identifiable, Hashable {
    public var id: String { "\(bookCode):\(chapter):\(verseStart)" }

    public let bookCode: String
    public let chapter: Int
    public let verseStart: Int
    public let verseEnd: Int
    public let footnoteText: String

    public init(
        bookCode: String,
        chapter: Int,
        verseStart: Int,
        verseEnd: Int,
        footnoteText: String
    ) {
        self.bookCode = bookCode
        self.chapter = chapter
        self.verseStart = verseStart
        self.verseEnd = verseEnd
        self.footnoteText = footnoteText
    }
}

public struct AIBChapterNavTarget: Sendable, Equatable, Codable, Hashable {
    public let bookCode: String
    public let chapter: Int

    public init(bookCode: String, chapter: Int) {
        self.bookCode = bookCode
        self.chapter = chapter
    }
}

public struct AIBChapterPayload: Sendable, Equatable, Codable {
    public let editionSlug: String
    public let book: AIBBook
    public let chapter: Int
    public let verses: [AIBVerse]
    public let footnotes: [AIBBracketFootnote]
    public let previousChapter: AIBChapterNavTarget?
    public let nextChapter: AIBChapterNavTarget?

    public init(
        editionSlug: String,
        book: AIBBook,
        chapter: Int,
        verses: [AIBVerse],
        footnotes: [AIBBracketFootnote],
        previousChapter: AIBChapterNavTarget?,
        nextChapter: AIBChapterNavTarget?
    ) {
        self.editionSlug = editionSlug
        self.book = book
        self.chapter = chapter
        self.verses = verses
        self.footnotes = footnotes
        self.previousChapter = previousChapter
        self.nextChapter = nextChapter
    }
}

// MARK: - Search Domain Model

public struct AIBSearchHit: Sendable, Equatable, Codable, Identifiable, Hashable {
    public var id: String { "\(editionSlug):\(bookCode):\(chapter):\(verse)" }

    public let editionSlug: String
    public let bookCode: String
    public let bookName: String
    public let chapter: Int
    public let verse: Int
    public let text: String
    public let matchedTerms: [String]

    public init(
        editionSlug: String,
        bookCode: String,
        bookName: String,
        chapter: Int,
        verse: Int,
        text: String,
        matchedTerms: [String]
    ) {
        self.editionSlug = editionSlug
        self.bookCode = bookCode
        self.bookName = bookName
        self.chapter = chapter
        self.verse = verse
        self.text = text
        self.matchedTerms = matchedTerms
    }
}

// MARK: - User Annotations

public struct AIBBookmark: Sendable, Equatable, Codable, Identifiable, Hashable {
    public static let maxNoteLength: Int = 4_000

    public let id: String
    public let editionSlug: String
    public let bookCode: String
    public let chapter: Int
    public let verse: Int
    public let note: String
    public let createdAt: Date
    public let bookName: String
    public let previewText: String

    public init(
        id: String,
        editionSlug: String,
        bookCode: String,
        chapter: Int,
        verse: Int,
        note: String,
        createdAt: Date,
        bookName: String = "",
        previewText: String = ""
    ) {
        self.id = id
        self.editionSlug = editionSlug
        self.bookCode = bookCode
        self.chapter = chapter
        self.verse = verse
        self.note = note
        self.createdAt = createdAt
        self.bookName = bookName
        self.previewText = previewText
    }
}

public struct AIBHighlight: Sendable, Equatable, Codable, Identifiable, Hashable {
    public let id: String
    public let editionSlug: String
    public let bookCode: String
    public let chapter: Int
    public let verse: Int
    public let color: HighlightColor
    public let updatedAt: Date
    public let bookName: String
    public let previewText: String
    public let startChar: Int?
    public let endChar: Int?

    public var isWholeVerse: Bool {
        startChar == nil || endChar == nil
    }

    public init(
        id: String,
        editionSlug: String,
        bookCode: String,
        chapter: Int,
        verse: Int,
        color: HighlightColor,
        updatedAt: Date,
        bookName: String = "",
        previewText: String = "",
        startChar: Int? = nil,
        endChar: Int? = nil
    ) {
        self.id = id
        self.editionSlug = editionSlug
        self.bookCode = bookCode
        self.chapter = chapter
        self.verse = verse
        self.color = color
        self.updatedAt = updatedAt
        self.bookName = bookName
        self.previewText = previewText
        self.startChar = startChar
        self.endChar = endChar
    }
}

public struct AIBHighlightSpan: Sendable, Equatable, Hashable {
    public let start: Int
    public let end: Int
    public let color: HighlightColor

    public init(start: Int, end: Int, color: HighlightColor) {
        self.start = start
        self.end = end
        self.color = color
    }
}

public struct AIBVerseHighlightSpanRequest: Sendable, Equatable, Hashable {
    public let verse: Int
    public let fullVerseText: String
    public let startChar: Int
    public let endChar: Int

    public init(verse: Int, fullVerseText: String, startChar: Int, endChar: Int) {
        self.verse = verse
        self.fullVerseText = fullVerseText
        self.startChar = startChar
        self.endChar = endChar
    }
}

/// Applies `color` (or clears when `nil`) to `[rangeStart, rangeEnd)` in UTF-16 code units,
/// trimming/splitting overlapping spans and coalescing adjacent spans of equal color.
public func mergeVerseHighlightSpans(
    existing: [AIBHighlightSpan],
    rangeStart: Int,
    rangeEnd: Int,
    color: HighlightColor?,
    textLength: Int
) -> [AIBHighlightSpan] {
    guard textLength > 0 else { return [] }
    let clampedStart = min(max(rangeStart, 0), textLength)
    let clampedEnd = min(max(rangeEnd, 0), textLength)
    guard clampedStart < clampedEnd else { return existing }

    var remaining: [AIBHighlightSpan] = []
    for span in existing {
        let s = min(max(span.start, 0), textLength)
        let e = min(max(span.end, 0), textLength)
        guard s < e else { continue }
        if e <= clampedStart || s >= clampedEnd {
            remaining.append(AIBHighlightSpan(start: s, end: e, color: span.color))
        } else {
            if s < clampedStart {
                remaining.append(AIBHighlightSpan(start: s, end: clampedStart, color: span.color))
            }
            if e > clampedEnd {
                remaining.append(AIBHighlightSpan(start: clampedEnd, end: e, color: span.color))
            }
        }
    }

    if let color {
        remaining.append(AIBHighlightSpan(start: clampedStart, end: clampedEnd, color: color))
    }

    guard !remaining.isEmpty else { return [] }
    remaining.sort { $0.start < $1.start }

    var merged: [AIBHighlightSpan] = []
    for span in remaining {
        if let last = merged.last, last.color == span.color, last.end >= span.start {
            merged[merged.count - 1] = AIBHighlightSpan(
                start: last.start,
                end: max(last.end, span.end),
                color: last.color
            )
        } else {
            merged.append(span)
        }
    }
    return merged
}

public func formatCleanSelectedTextCitation(
    bookName: String,
    chapter: Int,
    startVerse: Int,
    endVerse: Int,
    selectedText: String,
    editionShortCode: String
) -> String {
    let trimmed = selectedText.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return "" }
    let range = startVerse == endVerse ? "\(startVerse)" : "\(startVerse)\u{2013}\(endVerse)"
    return "\(trimmed)\n\u{2014} \(bookName) \(chapter):\(range) (\(editionShortCode))"
}

// MARK: - Offline Reading Plans

public enum AIBPlanStatusFilter: String, Sendable, Equatable, Codable, CaseIterable, Identifiable, Hashable {
    case all
    case inProgress
    case completed

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .all: "All"
        case .inProgress: "In Progress"
        case .completed: "Completed"
        }
    }

    public func matches(_ summary: AIBPlanProgressSummary) -> Bool {
        switch self {
        case .all:
            return true
        case .inProgress:
            return summary.isInProgress
        case .completed:
            return summary.isCompleted
        }
    }
}

public enum AIBPlanCategoryFilter: String, Sendable, Equatable, Codable, CaseIterable, Identifiable, Hashable {
    case all = "all"
    case wholeBible = "whole-bible"
    case newTestament = "new-testament"
    case wisdom = "wisdom"
    case oldTestament = "old-testament"
    case topical = "topical"
    case seasonal = "seasonal"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .all: "All Categories"
        case .wholeBible: "Whole Bible"
        case .newTestament: "New Testament"
        case .wisdom: "Wisdom & Psalms"
        case .oldTestament: "Old Testament"
        case .topical: "Topical"
        case .seasonal: "Seasonal & Story"
        }
    }

    public var shortName: String {
        switch self {
        case .all: "Category"
        case .wholeBible: "Whole Bible"
        case .newTestament: "New Testament"
        case .wisdom: "Wisdom"
        case .oldTestament: "Old Testament"
        case .topical: "Topical"
        case .seasonal: "Seasonal"
        }
    }

    public func matches(_ plan: AIBReadingPlan) -> Bool {
        switch self {
        case .all:
            return true
        default:
            return plan.category == rawValue
        }
    }
}

public enum AIBPlanDurationFilter: String, Sendable, Equatable, Codable, CaseIterable, Identifiable, Hashable {
    case any
    case short3To10
    case medium14To30
    case long40To90
    case year120To365

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .any: "Any Length"
        case .short3To10: "3\u{2013}10 Days"
        case .medium14To30: "14\u{2013}30 Days"
        case .long40To90: "40\u{2013}90 Days"
        case .year120To365: "120\u{2013}365 Days"
        }
    }

    public var shortName: String {
        switch self {
        case .any: "Length"
        case .short3To10: "3\u{2013}10d"
        case .medium14To30: "14\u{2013}30d"
        case .long40To90: "40\u{2013}90d"
        case .year120To365: "120\u{2013}365d"
        }
    }

    public func matches(_ plan: AIBReadingPlan) -> Bool {
        switch self {
        case .any:
            return true
        case .short3To10:
            return (3...10).contains(plan.totalDays)
        case .medium14To30:
            return (14...30).contains(plan.totalDays)
        case .long40To90:
            return (40...90).contains(plan.totalDays)
        case .year120To365:
            return (120...365).contains(plan.totalDays)
        }
    }
}

public enum AIBPlanSortOrder: String, Sendable, Equatable, Codable, CaseIterable, Identifiable, Hashable {
    case recommended
    case shortestFirst
    case longestFirst
    case recentlyRead
    case titleAZ

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .recommended: "Recommended"
        case .shortestFirst: "Shortest (3d \u{2192} 365d)"
        case .longestFirst: "Longest (365d \u{2192} 3d)"
        case .recentlyRead: "Recently Read"
        case .titleAZ: "Title (A\u{2013}Z)"
        }
    }
}

public struct AIBReadingPlan: Sendable, Equatable, Codable, Identifiable, Hashable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let category: String
    public let categoryLabel: String
    public let tags: String
    public let totalDays: Int
    public let totalChapters: Int
    public let estimatedDailyMinutes: Int
    public let dailyPaceLabel: String
    public let sortOrder: Int

    public init(
        id: String,
        title: String,
        subtitle: String,
        category: String = "new-testament",
        categoryLabel: String = "New Testament",
        tags: String = "",
        totalDays: Int,
        totalChapters: Int = 0,
        estimatedDailyMinutes: Int = 10,
        dailyPaceLabel: String = "",
        sortOrder: Int
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.category = category
        self.categoryLabel = categoryLabel
        self.tags = tags
        self.totalDays = totalDays
        self.totalChapters = totalChapters
        self.estimatedDailyMinutes = estimatedDailyMinutes
        self.dailyPaceLabel = dailyPaceLabel
        self.sortOrder = sortOrder
    }
}

public struct AIBPlanReadingRef: Sendable, Equatable, Codable, Identifiable, Hashable {
    public var id: String { "\(bookCode):\(chapter)" }

    public let bookCode: String
    public let bookName: String
    public let chapter: Int
    public let isCompleted: Bool

    public init(
        bookCode: String,
        bookName: String,
        chapter: Int,
        isCompleted: Bool
    ) {
        self.bookCode = bookCode
        self.bookName = bookName
        self.chapter = chapter
        self.isCompleted = isCompleted
    }
}

public struct AIBReadingPlanDay: Sendable, Equatable, Codable, Identifiable, Hashable {
    public var id: String { "\(planId):\(dayNumber)" }

    public let planId: String
    public let dayNumber: Int
    public let label: String
    public let readings: [AIBPlanReadingRef]

    public var isDayComplete: Bool {
        !readings.isEmpty && readings.allSatisfy(\.isCompleted)
    }

    public init(
        planId: String,
        dayNumber: Int,
        label: String,
        readings: [AIBPlanReadingRef]
    ) {
        self.planId = planId
        self.dayNumber = dayNumber
        self.label = label
        self.readings = readings
    }
}

public struct AIBPlanProgressSummary: Sendable, Equatable, Codable, Identifiable, Hashable {
    public var id: String { plan.id }

    public let plan: AIBReadingPlan
    public let isEnrolled: Bool
    public let isActive: Bool
    public let completedReadingsCount: Int
    public let totalReadingsCount: Int
    public let completedDaysCount: Int
    public let totalDays: Int
    public let completionRatio: Double
    public let nextIncompleteDayNumber: Int
    public let currentStreakDays: Int
    public let startedAt: Date?
    public let lastReadAt: Date?
    public let completedAt: Date?
    public let lastCompletedDayAt: Date?

    public var isCompleted: Bool {
        totalReadingsCount > 0 && completedReadingsCount >= totalReadingsCount && completedDaysCount >= totalDays
    }

    public var isInProgress: Bool {
        (isEnrolled || completedReadingsCount > 0) && !isCompleted
    }

    public var remainingDaysCount: Int {
        max(0, totalDays - completedDaysCount)
    }

    public func projectedFinishDate(now: Date, calendar: Calendar = .current) -> Date? {
        guard isInProgress else { return nil }
        let remaining = remainingDaysCount
        guard remaining > 0 else { return calendar.startOfDay(for: now) }
        let completedDayToday = lastCompletedDayAt.map { calendar.isDate($0, inSameDayAs: now) } ?? false
        let offset = completedDayToday ? remaining : max(0, remaining - 1)
        return calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: now))
    }

    public init(
        plan: AIBReadingPlan,
        isEnrolled: Bool,
        isActive: Bool,
        completedReadingsCount: Int,
        totalReadingsCount: Int,
        completedDaysCount: Int,
        totalDays: Int,
        completionRatio: Double,
        nextIncompleteDayNumber: Int,
        currentStreakDays: Int,
        startedAt: Date? = nil,
        lastReadAt: Date? = nil,
        completedAt: Date? = nil,
        lastCompletedDayAt: Date? = nil
    ) {
        self.plan = plan
        self.isEnrolled = isEnrolled
        self.isActive = isActive
        self.completedReadingsCount = completedReadingsCount
        self.totalReadingsCount = totalReadingsCount
        self.completedDaysCount = completedDaysCount
        self.totalDays = totalDays
        self.completionRatio = completionRatio
        self.nextIncompleteDayNumber = nextIncompleteDayNumber
        self.currentStreakDays = currentStreakDays
        self.startedAt = startedAt
        self.lastReadAt = lastReadAt
        self.completedAt = completedAt
        self.lastCompletedDayAt = lastCompletedDayAt
    }
}

// MARK: - Reader Preferences

public struct ReaderPreferences: Sendable, Equatable, Codable {
    public static let defaultEditionSlug = "clear-modern"
    public static let defaultBookCode = "JHN"
    public static let defaultChapter = 1
    public static let defaultVerse = 1
    public static let defaultFontScale: Double = 1.0
    public static let fontScaleRange: ClosedRange<Double> = 0.75...1.80
    public static let defaultLineSpacingMultiplier: Double = 1.45
    public static let lineSpacingRange: ClosedRange<Double> = 1.10...2.00

    public var editionSlug: String
    public var bookCode: String
    public var chapter: Int
    public var verse: Int
    public var fontScale: Double
    public var isFlowingParagraphMode: Bool
    public var appearanceMode: AIBAppearanceMode
    public var lineSpacingMultiplier: Double
    public var showVerseNumbers: Bool
    public var showChapterHeadings: Bool
    public var hasCompletedOnboarding: Bool

    public init(
        editionSlug: String = ReaderPreferences.defaultEditionSlug,
        bookCode: String = ReaderPreferences.defaultBookCode,
        chapter: Int = ReaderPreferences.defaultChapter,
        verse: Int = ReaderPreferences.defaultVerse,
        fontScale: Double = ReaderPreferences.defaultFontScale,
        isFlowingParagraphMode: Bool = false,
        appearanceMode: AIBAppearanceMode = .system,
        lineSpacingMultiplier: Double = ReaderPreferences.defaultLineSpacingMultiplier,
        showVerseNumbers: Bool = true,
        showChapterHeadings: Bool = true,
        hasCompletedOnboarding: Bool = false
    ) {
        self.editionSlug = editionSlug
        self.bookCode = bookCode
        self.chapter = max(1, chapter)
        self.verse = max(1, verse)
        self.fontScale = Self.clampFontScale(fontScale)
        self.isFlowingParagraphMode = isFlowingParagraphMode
        self.appearanceMode = appearanceMode
        self.lineSpacingMultiplier = Self.clampLineSpacing(lineSpacingMultiplier)
        self.showVerseNumbers = showVerseNumbers
        self.showChapterHeadings = showChapterHeadings
        self.hasCompletedOnboarding = hasCompletedOnboarding
    }

    public static func clampFontScale(_ scale: Double) -> Double {
        guard scale.isFinite else { return defaultFontScale }
        return min(max(scale, fontScaleRange.lowerBound), fontScaleRange.upperBound)
    }

    public static func clampLineSpacing(_ value: Double) -> Double {
        guard value.isFinite else { return defaultLineSpacingMultiplier }
        return min(max(value, lineSpacingRange.lowerBound), lineSpacingRange.upperBound)
    }

    public static let `default` = ReaderPreferences()
}
