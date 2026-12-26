import Foundation

/// Durable `UserDefaults`-backed store for `ReaderPreferences`.
public final class UserDefaultsReaderPrefsStore: ReaderPrefsStoreProtocol, @unchecked Sendable {
    private enum Keys {
        static let editionSlug = "aib.readerPrefs.editionSlug"
        static let bookCode = "aib.readerPrefs.bookCode"
        static let chapter = "aib.readerPrefs.chapter"
        static let verse = "aib.readerPrefs.verse"
        static let fontScale = "aib.readerPrefs.fontScale"
        static let isFlowingParagraphMode = "aib.readerPrefs.isFlowingParagraphMode"
        static let appearanceMode = "aib.readerPrefs.appearanceMode"
        static let lineSpacingMultiplier = "aib.readerPrefs.lineSpacingMultiplier"
        static let showVerseNumbers = "aib.readerPrefs.showVerseNumbers"
        static let showChapterHeadings = "aib.readerPrefs.showChapterHeadings"
        static let hasCompletedOnboarding = "aib.readerPrefs.hasCompletedOnboarding"
    }

    private let userDefaults: UserDefaults

    public init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
    }

    public func load() -> ReaderPreferences {
        let defaults = ReaderPreferences.default

        let storedEdition = userDefaults.string(forKey: Keys.editionSlug)
        let editionSlug = (storedEdition?.isEmpty == false) ? storedEdition! : defaults.editionSlug

        let storedBook = userDefaults.string(forKey: Keys.bookCode)
        let bookCode = (storedBook?.isEmpty == false) ? storedBook! : defaults.bookCode

        let chapter = userDefaults.object(forKey: Keys.chapter) != nil
            ? userDefaults.integer(forKey: Keys.chapter)
            : defaults.chapter

        let verse = userDefaults.object(forKey: Keys.verse) != nil
            ? userDefaults.integer(forKey: Keys.verse)
            : defaults.verse

        let fontScale = userDefaults.object(forKey: Keys.fontScale) != nil
            ? userDefaults.double(forKey: Keys.fontScale)
            : defaults.fontScale

        let isFlowingParagraphMode = userDefaults.object(forKey: Keys.isFlowingParagraphMode) != nil
            ? userDefaults.bool(forKey: Keys.isFlowingParagraphMode)
            : defaults.isFlowingParagraphMode

        let appearanceMode = userDefaults.string(forKey: Keys.appearanceMode)
            .flatMap(AIBAppearanceMode.init(rawValue:))
            ?? defaults.appearanceMode

        let lineSpacingMultiplier = userDefaults.object(forKey: Keys.lineSpacingMultiplier) != nil
            ? userDefaults.double(forKey: Keys.lineSpacingMultiplier)
            : defaults.lineSpacingMultiplier

        let showVerseNumbers = userDefaults.object(forKey: Keys.showVerseNumbers) != nil
            ? userDefaults.bool(forKey: Keys.showVerseNumbers)
            : defaults.showVerseNumbers

        let showChapterHeadings = userDefaults.object(forKey: Keys.showChapterHeadings) != nil
            ? userDefaults.bool(forKey: Keys.showChapterHeadings)
            : defaults.showChapterHeadings

        let hasCompletedOnboarding = userDefaults.object(forKey: Keys.hasCompletedOnboarding) != nil
            ? userDefaults.bool(forKey: Keys.hasCompletedOnboarding)
            : defaults.hasCompletedOnboarding

        return ReaderPreferences(
            editionSlug: editionSlug,
            bookCode: bookCode,
            chapter: chapter,
            verse: verse,
            fontScale: fontScale,
            isFlowingParagraphMode: isFlowingParagraphMode,
            appearanceMode: appearanceMode,
            lineSpacingMultiplier: lineSpacingMultiplier,
            showVerseNumbers: showVerseNumbers,
            showChapterHeadings: showChapterHeadings,
            hasCompletedOnboarding: hasCompletedOnboarding
        )
    }

    public func save(_ preferences: ReaderPreferences) {
        let normalized = ReaderPreferences(
            editionSlug: preferences.editionSlug.isEmpty ? ReaderPreferences.defaultEditionSlug : preferences.editionSlug,
            bookCode: preferences.bookCode.isEmpty ? ReaderPreferences.defaultBookCode : preferences.bookCode,
            chapter: preferences.chapter,
            verse: preferences.verse,
            fontScale: preferences.fontScale,
            isFlowingParagraphMode: preferences.isFlowingParagraphMode,
            appearanceMode: preferences.appearanceMode,
            lineSpacingMultiplier: preferences.lineSpacingMultiplier,
            showVerseNumbers: preferences.showVerseNumbers,
            showChapterHeadings: preferences.showChapterHeadings,
            hasCompletedOnboarding: preferences.hasCompletedOnboarding
        )

        userDefaults.set(normalized.editionSlug, forKey: Keys.editionSlug)
        userDefaults.set(normalized.bookCode, forKey: Keys.bookCode)
        userDefaults.set(normalized.chapter, forKey: Keys.chapter)
        userDefaults.set(normalized.verse, forKey: Keys.verse)
        userDefaults.set(normalized.fontScale, forKey: Keys.fontScale)
        userDefaults.set(normalized.isFlowingParagraphMode, forKey: Keys.isFlowingParagraphMode)
        userDefaults.set(normalized.appearanceMode.rawValue, forKey: Keys.appearanceMode)
        userDefaults.set(normalized.lineSpacingMultiplier, forKey: Keys.lineSpacingMultiplier)
        userDefaults.set(normalized.showVerseNumbers, forKey: Keys.showVerseNumbers)
        userDefaults.set(normalized.showChapterHeadings, forKey: Keys.showChapterHeadings)
        userDefaults.set(normalized.hasCompletedOnboarding, forKey: Keys.hasCompletedOnboarding)
    }
}
