import Foundation
import Observation

@MainActor
@Observable
public final class ReaderViewModel {
    private let scriptureRepository: any ScriptureRepositoryProtocol
    private let annotationRepository: any AnnotationRepositoryProtocol
    private let prefsStore: any ReaderPrefsStoreProtocol
    private let readingPlanRepository: any ReadingPlanRepositoryProtocol
    private let nowProvider: @Sendable () -> Date

    public private(set) var editions: [AIBEdition] = []
    public private(set) var currentEdition: AIBEdition?
    public private(set) var books: [AIBBook] = []
    public private(set) var currentPayload: AIBChapterPayload?
    public private(set) var chapterBookmarks: [Int: AIBBookmark] = [:]
    public private(set) var chapterHighlights: [Int: AIBHighlight] = [:]
    public var selectedVerseNumber: Int?
    public private(set) var activePlanContext: (planId: String, dayNumber: Int)?
    public private(set) var activePlanTitle: String?
    public private(set) var isActivePlanChapterCompleted: Bool = false
    public private(set) var isUnavailableInPreviewEdition: Bool = false
    public private(set) var scrollToVerseTrigger: Int = 0
    public private(set) var editionBookCoverage: [String: (available: Int, total: Int)] = [:]
    public private(set) var errorMessage: String?

    public private(set) var fontScale: Double
    public private(set) var isFlowingParagraphMode: Bool
    public private(set) var appearanceMode: AIBAppearanceMode

    private var preferences: ReaderPreferences

    public init(
        scriptureRepository: any ScriptureRepositoryProtocol,
        annotationRepository: any AnnotationRepositoryProtocol,
        prefsStore: any ReaderPrefsStoreProtocol,
        readingPlanRepository: any ReadingPlanRepositoryProtocol,
        nowProvider: @escaping @Sendable () -> Date = Date.init
    ) {
        self.scriptureRepository = scriptureRepository
        self.annotationRepository = annotationRepository
        self.prefsStore = prefsStore
        self.readingPlanRepository = readingPlanRepository
        self.nowProvider = nowProvider

        let loaded = prefsStore.load()
        self.preferences = loaded
        self.fontScale = loaded.fontScale
        self.isFlowingParagraphMode = loaded.isFlowingParagraphMode
        self.appearanceMode = loaded.appearanceMode

        loadInitialState()
    }

    private func loadInitialState() {
        do {
            let loadedEditions = try scriptureRepository.listEditions()
            editions = loadedEditions

            let resolvedSlug: String
            if loadedEditions.contains(where: { $0.slug == preferences.editionSlug }) {
                resolvedSlug = preferences.editionSlug
            } else {
                resolvedSlug = loadedEditions.first(where: \.isMain)?.slug
                    ?? ReaderPreferences.defaultEditionSlug
            }
            preferences.editionSlug = resolvedSlug
            currentEdition = loadedEditions.first { $0.slug == resolvedSlug }

            // Precompute book coverage counts for the Edition Picker sheet
            var coverage: [String: (available: Int, total: Int)] = [:]
            for edition in loadedEditions {
                let editionBooks = try scriptureRepository.listBooks(editionSlug: edition.slug)
                let availableCount = editionBooks.filter(\.isAvailableInEdition).count
                coverage[edition.slug] = (available: availableCount, total: editionBooks.count)
                if edition.slug == resolvedSlug {
                    books = editionBooks
                }
            }
            editionBookCoverage = coverage

            loadCurrentChapterAndAnnotations()
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func selectEdition(slug: String) {
        guard editions.contains(where: { $0.slug == slug }) else { return }
        preferences.editionSlug = slug
        currentEdition = editions.first { $0.slug == slug }

        do {
            books = try scriptureRepository.listBooks(editionSlug: slug)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }

        loadCurrentChapterAndAnnotations()
        prefsStore.save(preferences)
    }

    public func switchToMainEdition() {
        let mainSlug = editions.first(where: \.isMain)?.slug ?? ReaderPreferences.defaultEditionSlug
        selectEdition(slug: mainSlug)
    }

    public func openLocation(
        bookCode: String,
        chapter: Int,
        highlightVerse: Int? = nil,
        planContext: (planId: String, dayNumber: Int)? = nil,
        editionSlug: String? = nil
    ) {
        if let editionSlug, editions.contains(where: { $0.slug == editionSlug }), editionSlug != preferences.editionSlug {
            preferences.editionSlug = editionSlug
            currentEdition = editions.first { $0.slug == editionSlug }
            do {
                books = try scriptureRepository.listBooks(editionSlug: editionSlug)
            } catch {
                errorMessage = error.localizedDescription
            }
        }

        preferences.bookCode = bookCode
        preferences.chapter = max(1, chapter)
        preferences.verse = highlightVerse ?? 1
        selectedVerseNumber = highlightVerse
        activePlanContext = planContext
        if highlightVerse != nil {
            scrollToVerseTrigger += 1
        }

        loadCurrentChapterAndAnnotations()
        refreshActivePlanState()
        prefsStore.save(preferences)
    }

    public var canGoPrevious: Bool {
        currentPayload?.previousChapter != nil
    }

    public var canGoNext: Bool {
        currentPayload?.nextChapter != nil
    }

    public func goPreviousChapter() {
        guard let target = currentPayload?.previousChapter else { return }
        navigateToChapterTarget(target)
    }

    public func goNextChapter() {
        guard let target = currentPayload?.nextChapter else { return }
        navigateToChapterTarget(target)
    }

    private func navigateToChapterTarget(_ target: AIBChapterNavTarget) {
        let preservedPlanContext = preservedPlanContextIfChapterBelongs(
            bookCode: target.bookCode,
            chapter: target.chapter
        )
        openLocation(
            bookCode: target.bookCode,
            chapter: target.chapter,
            highlightVerse: nil,
            planContext: preservedPlanContext
        )
    }

    private func preservedPlanContextIfChapterBelongs(
        bookCode: String,
        chapter: Int
    ) -> (planId: String, dayNumber: Int)? {
        guard let context = activePlanContext else { return nil }
        guard let days = try? readingPlanRepository.loadPlanDays(planId: context.planId),
              let day = days.first(where: { $0.dayNumber == context.dayNumber }),
              day.readings.contains(where: { $0.bookCode == bookCode && $0.chapter == chapter }) else {
            return nil
        }
        return context
    }

    public func setFontScale(_ scale: Double) {
        let clamped = ReaderPreferences.clampFontScale(scale)
        preferences.fontScale = clamped
        fontScale = clamped
        prefsStore.save(preferences)
    }

    public func toggleFlowingMode() {
        let next = !preferences.isFlowingParagraphMode
        preferences.isFlowingParagraphMode = next
        isFlowingParagraphMode = next
        prefsStore.save(preferences)
    }

    public func setAppearanceMode(_ mode: AIBAppearanceMode) {
        preferences.appearanceMode = mode
        appearanceMode = mode
        prefsStore.save(preferences)
    }

    public func markPlanChapterComplete() {
        guard let context = activePlanContext, let payload = currentPayload else { return }
        do {
            try readingPlanRepository.setReadingCompleted(
                planId: context.planId,
                dayNumber: context.dayNumber,
                bookCode: payload.book.code,
                chapter: payload.chapter,
                completed: true,
                now: nowProvider()
            )
            refreshActivePlanState()
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func refreshAnnotations() {
        do {
            let result = try annotationRepository.annotationsForChapter(
                editionSlug: preferences.editionSlug,
                bookCode: preferences.bookCode,
                chapter: preferences.chapter
            )
            chapterBookmarks = result.bookmarks
            chapterHighlights = result.highlights
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func reloadAnnotations() {
        refreshAnnotations()
    }

    private func loadCurrentChapterAndAnnotations() {
        do {
            let payload = try scriptureRepository.loadChapter(
                editionSlug: preferences.editionSlug,
                bookCode: preferences.bookCode,
                chapter: preferences.chapter
            )
            currentPayload = payload

            let isMainEdition = currentEdition?.isMain ?? true
            isUnavailableInPreviewEdition = !isMainEdition && (payload.verses.isEmpty || !payload.book.isAvailableInEdition)

            refreshAnnotations()
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func refreshActivePlanState() {
        guard let context = activePlanContext else {
            activePlanTitle = nil
            isActivePlanChapterCompleted = false
            return
        }
        do {
            let summaries = try readingPlanRepository.listPlans(now: nowProvider())
            activePlanTitle = summaries.first { $0.plan.id == context.planId }?.plan.title
            let days = try readingPlanRepository.loadPlanDays(planId: context.planId)
            if let day = days.first(where: { $0.dayNumber == context.dayNumber }),
               let reading = day.readings.first(where: {
                   $0.bookCode == preferences.bookCode && $0.chapter == preferences.chapter
               }) {
                isActivePlanChapterCompleted = reading.isCompleted
            } else {
                isActivePlanChapterCompleted = false
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
