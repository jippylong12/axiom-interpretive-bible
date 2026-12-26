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

        return ReaderPreferences(
            editionSlug: editionSlug,
            bookCode: bookCode,
            chapter: chapter,
            verse: verse,
            fontScale: fontScale,
            isFlowingParagraphMode: isFlowingParagraphMode,
            appearanceMode: appearanceMode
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
            appearanceMode: preferences.appearanceMode
        )

        userDefaults.set(normalized.editionSlug, forKey: Keys.editionSlug)
        userDefaults.set(normalized.bookCode, forKey: Keys.bookCode)
        userDefaults.set(normalized.chapter, forKey: Keys.chapter)
        userDefaults.set(normalized.verse, forKey: Keys.verse)
        userDefaults.set(normalized.fontScale, forKey: Keys.fontScale)
        userDefaults.set(normalized.isFlowingParagraphMode, forKey: Keys.isFlowingParagraphMode)
        userDefaults.set(normalized.appearanceMode.rawValue, forKey: Keys.appearanceMode)
    }
}
