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

    public init(
        id: String,
        editionSlug: String,
        bookCode: String,
        chapter: Int,
        verse: Int,
        color: HighlightColor,
        updatedAt: Date,
        bookName: String = "",
        previewText: String = ""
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
    }
}

// MARK: - Offline Reading Plans

public struct AIBReadingPlan: Sendable, Equatable, Codable, Identifiable, Hashable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let totalDays: Int
    public let sortOrder: Int

    public init(
        id: String,
        title: String,
        subtitle: String,
        totalDays: Int,
        sortOrder: Int
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.totalDays = totalDays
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
        currentStreakDays: Int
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
