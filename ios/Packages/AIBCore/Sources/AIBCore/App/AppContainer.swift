import Foundation
import Observation

public enum AIBRootTab: String, CaseIterable, Identifiable, Sendable, Hashable {
    case read
    case search
    case saved
    case plans

    public var id: String { rawValue }
}

/// Composition root holding the offline SQLite repositories, preferences store,
/// feature view models, and cross-tab navigation state.
@MainActor
@Observable
public final class AppContainer {
    public let databaseManager: AIBDatabaseManager
    public let scriptureRepository: any ScriptureRepositoryProtocol
    public let searchRepository: any SearchRepositoryProtocol
    public let annotationRepository: any AnnotationRepositoryProtocol
    public let readingPlanRepository: any ReadingPlanRepositoryProtocol
    public let prefsStore: any ReaderPrefsStoreProtocol

    public let readerViewModel: ReaderViewModel
    public let searchViewModel: SearchViewModel
    public let savedViewModel: SavedViewModel
    public let plansViewModel: PlansViewModel

    public var selectedTab: AIBRootTab = .read
    public var activeVerseActionController: VerseActionController?
    public private(set) var annotationRefreshTrigger: Int = 0
    public var showOnboarding: Bool
    public let isUITestIsolated: Bool
    public let userDatabasePath: String

    public var activeVerseForActionSheet: AIBVerse? {
        get { activeVerseActionController?.verse }
        set {
            if let newValue {
                presentVerseActions(for: newValue)
            } else {
                activeVerseActionController = nil
            }
        }
    }

    public var readerContentIdentity: String {
        let edition = readerViewModel.currentPayload?.editionSlug
            ?? readerViewModel.currentEdition?.slug
            ?? ReaderPreferences.defaultEditionSlug
        let book = readerViewModel.currentPayload?.book.code ?? ReaderPreferences.defaultBookCode
        let chapter = readerViewModel.currentPayload?.chapter ?? ReaderPreferences.defaultChapter
        return "\(edition):\(book):\(chapter)"
    }

    public init(
        seedPath: String? = nil,
        userPath: String? = nil,
        userDefaults: UserDefaults = .standard,
        isUITestIsolated: Bool = false,
        nowProvider: @escaping @Sendable () -> Date = Date.init
    ) throws {
        let databaseManager = try AIBDatabaseManager(seedPath: seedPath, userPath: userPath)
        let scriptureRepository = GRDBScriptureRepository(databaseManager: databaseManager)
        let searchRepository = GRDBSearchRepository(databaseManager: databaseManager)
        let annotationRepository = GRDBAnnotationRepository(databaseManager: databaseManager)
        let readingPlanRepository = GRDBReadingPlanRepository(databaseManager: databaseManager)
        let prefsStore = UserDefaultsReaderPrefsStore(userDefaults: userDefaults)

        let readerViewModel = ReaderViewModel(
            scriptureRepository: scriptureRepository,
            annotationRepository: annotationRepository,
            prefsStore: prefsStore,
            readingPlanRepository: readingPlanRepository,
            nowProvider: nowProvider
        )

        let initialEditionSlug = readerViewModel.currentEdition?.slug ?? ReaderPreferences.defaultEditionSlug
        let initialEditionShortCode = readerViewModel.currentEdition?.shortCode ?? "AIBM"

        let searchViewModel = SearchViewModel(
            searchRepository: searchRepository,
            editionSlug: initialEditionSlug,
            editionShortCode: initialEditionShortCode
        )

        let savedViewModel = SavedViewModel(
            annotationRepository: annotationRepository,
            scriptureRepository: scriptureRepository
        )

        let plansViewModel = PlansViewModel(
            readingPlanRepository: readingPlanRepository,
            nowProvider: nowProvider
        )

        self.databaseManager = databaseManager
        self.scriptureRepository = scriptureRepository
        self.searchRepository = searchRepository
        self.annotationRepository = annotationRepository
        self.readingPlanRepository = readingPlanRepository
        self.prefsStore = prefsStore
        self.readerViewModel = readerViewModel
        self.searchViewModel = searchViewModel
        self.savedViewModel = savedViewModel
        self.plansViewModel = plansViewModel
        self.isUITestIsolated = isUITestIsolated
        self.userDatabasePath = databaseManager.userPath
        self.showOnboarding = !prefsStore.load().hasCompletedOnboarding

        self.savedViewModel.load()
        self.plansViewModel.load()
    }

    /// Creates the live persistent container, or an isolated ephemeral container
    /// when `-UITestResetUserDB` or `-aibResetUserData` is present in launch arguments.
    public static func liveOrUITest(
        arguments: [String] = ProcessInfo.processInfo.arguments
    ) -> AppContainer {
        do {
            return try makeLiveOrUITest(arguments: arguments)
        } catch {
            fatalError("Failed to initialize AIB AppContainer: \(error)")
        }
    }

    public static func makeLiveOrUITest(
        arguments: [String] = ProcessInfo.processInfo.arguments
    ) throws -> AppContainer {
        let resetFlags: Set<String> = ["-UITestResetUserDB", "-aibResetUserData"]
        let isUITestReset = arguments.contains { resetFlags.contains($0) }
        let shouldShowOnboarding = arguments.contains("-UITestShowOnboarding")

        if isUITestReset {
            let runID = UUID().uuidString
            let tempDir = FileManager.default.temporaryDirectory
                .appendingPathComponent("aib-uitest-\(runID)", isDirectory: true)
            try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
            let userDBPath = tempDir.appendingPathComponent("aib_user.sqlite", isDirectory: false).path

            let suiteName = "org.aibproject.ios.uitest.\(runID)"
            let defaults = UserDefaults(suiteName: suiteName) ?? .standard
            defaults.removePersistentDomain(forName: suiteName)

            if !shouldShowOnboarding {
                let prefsStore = UserDefaultsReaderPrefsStore(userDefaults: defaults)
                var prefs = prefsStore.load()
                prefs.hasCompletedOnboarding = true
                prefsStore.save(prefs)
            }

            return try AppContainer(
                seedPath: nil,
                userPath: userDBPath,
                userDefaults: defaults,
                isUITestIsolated: true
            )
        }

        return try AppContainer(
            seedPath: nil,
            userPath: nil,
            userDefaults: .standard,
            isUITestIsolated: false
        )
    }

    // MARK: - Cross-Feature Coordination

    public func presentVerseActions(for verse: AIBVerse) {
        activeVerseActionController = VerseActionController(
            verse: verse,
            bookName: readerViewModel.currentPayload?.book.name,
            editionShortCode: readerViewModel.currentEdition?.shortCode,
            annotationRepository: annotationRepository,
            scriptureRepository: scriptureRepository,
            onAnnotationChanged: { [weak self] in
                self?.handleAnnotationChanged()
            }
        )
    }

    public func handleAnnotationChanged() {
        annotationRefreshTrigger += 1
        readerViewModel.refreshAnnotations()
        savedViewModel.refreshResults()
    }

    public func completeOnboarding() {
        showOnboarding = false
        var prefs = prefsStore.load()
        prefs.hasCompletedOnboarding = true
        prefsStore.save(prefs)
    }

    public func replayOnboarding() {
        showOnboarding = true
    }

    public func openFromSearch(_ hit: AIBSearchHit) {
        readerViewModel.openLocation(
            bookCode: hit.bookCode,
            chapter: hit.chapter,
            highlightVerse: hit.verse,
            planContext: nil,
            editionSlug: hit.editionSlug
        )
        selectedTab = .read
    }

    public func openFromSaved(
        editionSlug: String,
        bookCode: String,
        chapter: Int,
        verse: Int
    ) {
        readerViewModel.openLocation(
            bookCode: bookCode,
            chapter: chapter,
            highlightVerse: verse,
            planContext: nil,
            editionSlug: editionSlug
        )
        selectedTab = .read
    }

    public func openFromPlan(
        planId: String,
        dayNumber: Int,
        bookCode: String,
        chapter: Int
    ) {
        readerViewModel.openLocation(
            bookCode: bookCode,
            chapter: chapter,
            highlightVerse: nil,
            planContext: (planId: planId, dayNumber: dayNumber)
        )
        selectedTab = .read
    }

    public func syncTabState(for tab: AIBRootTab) {
        switch tab {
        case .read:
            readerViewModel.refreshAnnotations()
            readerViewModel.refreshActivePlanState()
        case .search:
            syncSearchEdition()
        case .saved:
            savedViewModel.load()
        case .plans:
            plansViewModel.refreshPlans()
        }
    }

    public func syncSearchEdition() {
        if let edition = readerViewModel.currentEdition {
            searchViewModel.syncEdition(slug: edition.slug, shortCode: edition.shortCode)
        }
    }
}

public typealias AIBAppContainer = AppContainer
