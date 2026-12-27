import Foundation
import Observation

public struct AIBVerseCharPoint: Sendable, Equatable, Comparable, Hashable {
    public let verse: Int
    public let charOffset: Int

    public init(verse: Int, charOffset: Int) {
        self.verse = verse
        self.charOffset = charOffset
    }

    public static func < (lhs: AIBVerseCharPoint, rhs: AIBVerseCharPoint) -> Bool {
        if lhs.verse != rhs.verse { return lhs.verse < rhs.verse }
        return lhs.charOffset < rhs.charOffset
    }
}

public struct AIBTextRangeSelection: Sendable, Equatable, Hashable {
    public let anchor: AIBVerseCharPoint
    public let focus: AIBVerseCharPoint

    public var start: AIBVerseCharPoint { min(anchor, focus) }
    public var end: AIBVerseCharPoint { max(anchor, focus) }
    public var isEmpty: Bool { start == end }

    public init(anchor: AIBVerseCharPoint, focus: AIBVerseCharPoint) {
        self.anchor = anchor
        self.focus = focus
    }
}

public struct AIBSearchArrivalContext: Sendable, Equatable {
    public let query: String
    public let hits: [AIBSearchHit]
    public let currentIndex: Int

    public init(query: String, hits: [AIBSearchHit], currentIndex: Int) {
        self.query = query
        self.hits = hits
        self.currentIndex = currentIndex
    }

    public var currentHit: AIBSearchHit? {
        guard hits.indices.contains(currentIndex) else { return nil }
        return hits[currentIndex]
    }

    public var canGoPreviousHit: Bool { currentIndex > 0 }
    public var canGoNextHit: Bool { currentIndex + 1 < hits.count }
}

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
    public private(set) var chapterHighlightSpans: [Int: [AIBHighlight]] = [:]
    public var selectedVerseNumber: Int?
    public private(set) var focusedVerseNumber: Int?
    public var textSelection: AIBTextRangeSelection?
    public private(set) var searchArrivalContext: AIBSearchArrivalContext?
    public private(set) var activePlanContext: (planId: String, dayNumber: Int)?
    public private(set) var activePlanTitle: String?
    public private(set) var isActivePlanChapterCompleted: Bool = false
    public private(set) var isUnavailableInPreviewEdition: Bool = false
    public private(set) var scrollToVerseTrigger: Int = 0
    public private(set) var editionBookCoverage: [String: (available: Int, total: Int)] = [:]
    public private(set) var errorMessage: String?

    public private(set) var fontScale: Double
    public private(set) var lineSpacingMultiplier: Double
    public private(set) var isFlowingParagraphMode: Bool
    public private(set) var showVerseNumbers: Bool
    public private(set) var showChapterHeadings: Bool
    public private(set) var appearanceMode: AIBAppearanceMode
    public var selectedVerseNumbers: Set<Int> = []

    public var isMultiSelectMode: Bool { !selectedVerseNumbers.isEmpty }

    public var activeFocusedSearchTerms: [String] {
        guard let hit = searchArrivalContext?.currentHit,
              let payload = currentPayload,
              hit.editionSlug == payload.editionSlug,
              hit.bookCode == payload.book.code,
              hit.chapter == payload.chapter,
              focusedVerseNumber == hit.verse else {
            return []
        }
        return hit.matchedTerms
    }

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
        self.lineSpacingMultiplier = loaded.lineSpacingMultiplier
        self.isFlowingParagraphMode = loaded.isFlowingParagraphMode
        self.showVerseNumbers = loaded.showVerseNumbers
        self.showChapterHeadings = loaded.showChapterHeadings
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
        selectedVerseNumbers.removeAll()
        textSelection = nil
        focusedVerseNumber = nil
        searchArrivalContext = nil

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
        editionSlug: String? = nil,
        preservingSearchArrival: AIBSearchArrivalContext? = nil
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
        focusedVerseNumber = highlightVerse
        selectedVerseNumbers.removeAll()
        textSelection = nil
        searchArrivalContext = preservingSearchArrival
        activePlanContext = planContext
        if highlightVerse != nil {
            scrollToVerseTrigger += 1
        }

        loadCurrentChapterAndAnnotations()
        refreshActivePlanState()
        prefsStore.save(preferences)
    }

    public func openFromSearch(
        hit: AIBSearchHit,
        query: String,
        allHits: [AIBSearchHit]
    ) {
        let resolvedHits = allHits.isEmpty ? [hit] : allHits
        let index = resolvedHits.firstIndex(where: { $0.id == hit.id }) ?? 0
        let context = AIBSearchArrivalContext(
            query: query,
            hits: resolvedHits,
            currentIndex: index
        )
        openLocation(
            bookCode: hit.bookCode,
            chapter: hit.chapter,
            highlightVerse: hit.verse,
            planContext: nil,
            editionSlug: hit.editionSlug,
            preservingSearchArrival: context
        )
    }

    public func goPreviousSearchHit() {
        guard let context = searchArrivalContext, context.canGoPreviousHit else { return }
        let nextIndex = context.currentIndex - 1
        let targetHit = context.hits[nextIndex]
        let updated = AIBSearchArrivalContext(
            query: context.query,
            hits: context.hits,
            currentIndex: nextIndex
        )
        openLocation(
            bookCode: targetHit.bookCode,
            chapter: targetHit.chapter,
            highlightVerse: targetHit.verse,
            planContext: nil,
            editionSlug: targetHit.editionSlug,
            preservingSearchArrival: updated
        )
    }

    public func goNextSearchHit() {
        guard let context = searchArrivalContext, context.canGoNextHit else { return }
        let nextIndex = context.currentIndex + 1
        let targetHit = context.hits[nextIndex]
        let updated = AIBSearchArrivalContext(
            query: context.query,
            hits: context.hits,
            currentIndex: nextIndex
        )
        openLocation(
            bookCode: targetHit.bookCode,
            chapter: targetHit.chapter,
            highlightVerse: targetHit.verse,
            planContext: nil,
            editionSlug: targetHit.editionSlug,
            preservingSearchArrival: updated
        )
    }

    public func recenterSearchArrival() {
        guard let hit = searchArrivalContext?.currentHit else { return }
        focusedVerseNumber = hit.verse
        scrollToVerseTrigger += 1
    }

    public func dismissSearchArrival() {
        searchArrivalContext = nil
        focusedVerseNumber = nil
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

    public func setLineSpacing(_ multiplier: Double) {
        let clamped = ReaderPreferences.clampLineSpacing(multiplier)
        preferences.lineSpacingMultiplier = clamped
        lineSpacingMultiplier = clamped
        prefsStore.save(preferences)
    }

    public func toggleFlowingMode() {
        let next = !preferences.isFlowingParagraphMode
        preferences.isFlowingParagraphMode = next
        isFlowingParagraphMode = next
        prefsStore.save(preferences)
    }

    public func setShowVerseNumbers(_ show: Bool) {
        preferences.showVerseNumbers = show
        showVerseNumbers = show
        prefsStore.save(preferences)
    }

    public func setShowChapterHeadings(_ show: Bool) {
        preferences.showChapterHeadings = show
        showChapterHeadings = show
        prefsStore.save(preferences)
    }

    public func setAppearanceMode(_ mode: AIBAppearanceMode) {
        preferences.appearanceMode = mode
        appearanceMode = mode
        prefsStore.save(preferences)
    }

    public func setHasCompletedOnboarding(_ completed: Bool) {
        preferences.hasCompletedOnboarding = completed
        prefsStore.save(preferences)
    }

    public func resetTypographyDefaults() {
        preferences.fontScale = ReaderPreferences.defaultFontScale
        preferences.lineSpacingMultiplier = ReaderPreferences.defaultLineSpacingMultiplier
        preferences.isFlowingParagraphMode = false
        preferences.showVerseNumbers = true
        preferences.showChapterHeadings = true
        preferences.appearanceMode = .system

        fontScale = preferences.fontScale
        lineSpacingMultiplier = preferences.lineSpacingMultiplier
        isFlowingParagraphMode = preferences.isFlowingParagraphMode
        showVerseNumbers = preferences.showVerseNumbers
        showChapterHeadings = preferences.showChapterHeadings
        appearanceMode = preferences.appearanceMode

        prefsStore.save(preferences)
    }

    // MARK: - Multi-Verse Selection & Highlighting

    public func toggleVerseSelection(_ verseNumber: Int) {
        if selectedVerseNumbers.contains(verseNumber) {
            selectedVerseNumbers.remove(verseNumber)
        } else {
            selectedVerseNumbers.insert(verseNumber)
        }
    }

    public func clearVerseSelection() {
        selectedVerseNumbers.removeAll()
        textSelection = nil
    }

    // MARK: - Word & Multi-Verse Drag Text Selection

    public func setTextSelection(_ selection: AIBTextRangeSelection?) {
        if let selection, !selection.isEmpty {
            selectedVerseNumbers.removeAll()
            textSelection = selection
        } else {
            textSelection = nil
        }
    }

    public func clearTextSelection() {
        textSelection = nil
    }

    public func applyHighlightToTextSelection(_ color: HighlightColor?) async {
        guard let payload = currentPayload,
              let sel = textSelection,
              !sel.isEmpty else { return }

        let start = sel.start
        let end = sel.end
        let requests: [AIBVerseHighlightSpanRequest] = payload.verses
            .filter { $0.verse >= start.verse && $0.verse <= end.verse }
            .sorted { $0.verse < $1.verse }
            .compactMap { v in
                let textLen = (v.text as NSString).length
                let s = v.verse == start.verse ? min(max(start.charOffset, 0), textLen) : 0
                let e = v.verse == end.verse ? min(max(end.charOffset, 0), textLen) : textLen
                guard s < e else { return nil }
                return AIBVerseHighlightSpanRequest(
                    verse: v.verse,
                    fullVerseText: v.text,
                    startChar: s,
                    endChar: e
                )
            }

        textSelection = nil
        guard !requests.isEmpty else { return }
        do {
            try await annotationRepository.setHighlightSpans(
                editionSlug: payload.editionSlug,
                bookCode: payload.book.code,
                chapter: payload.chapter,
                verseSpans: requests,
                color: color
            )
            refreshAnnotations()
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func formattedSelectedTextCopyText() -> String {
        guard let payload = currentPayload,
              let sel = textSelection,
              !sel.isEmpty else { return "" }
        let start = sel.start
        let end = sel.end
        let versesInRange = payload.verses
            .filter { $0.verse >= start.verse && $0.verse <= end.verse }
            .sorted { $0.verse < $1.verse }
        guard let firstVerse = versesInRange.first, let lastVerse = versesInRange.last else { return "" }

        let pieces: [String] = versesInRange.compactMap { v in
            let ns = v.text as NSString
            let s = v.verse == start.verse ? min(max(start.charOffset, 0), ns.length) : 0
            let e = v.verse == end.verse ? min(max(end.charOffset, 0), ns.length) : ns.length
            guard s < e else { return nil }
            return ns.substring(with: NSRange(location: s, length: e - s))
        }
        let combined = pieces.joined(separator: " ")
        let shortCode = currentEdition?.shortCode ?? AIBEdition.fallbackShortCode(for: payload.editionSlug)
        return formatCleanSelectedTextCitation(
            bookName: payload.book.name,
            chapter: payload.chapter,
            startVerse: firstVerse.verse,
            endVerse: lastVerse.verse,
            selectedText: combined,
            editionShortCode: shortCode
        )
    }

    public func selectedTextRangeLabel() -> String? {
        guard let payload = currentPayload,
              let sel = textSelection,
              !sel.isEmpty else { return nil }
        let startV = sel.start.verse
        let endV = sel.end.verse
        if startV == endV {
            return "\(payload.book.name) \(payload.chapter):\(startV)"
        }
        return "\(payload.book.name) \(payload.chapter):\(startV)\u{2013}\(endV)"
    }

    public func selectedTextAnchorVerse() -> AIBVerse? {
        guard let payload = currentPayload,
              let sel = textSelection,
              !sel.isEmpty else { return nil }
        return payload.verses.first { $0.verse == sel.start.verse }
    }

    public func applyHighlightToSelectedVerses(_ color: HighlightColor?) async {
        let verses = selectedVerseNumbers.sorted()
        guard !verses.isEmpty else { return }
        do {
            try await annotationRepository.setHighlights(
                editionSlug: preferences.editionSlug,
                bookCode: preferences.bookCode,
                chapter: preferences.chapter,
                verses: verses,
                color: color
            )
            refreshAnnotations()
            clearVerseSelection()
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func formattedMultiVerseCopyText() -> String {
        guard let payload = currentPayload, !selectedVerseNumbers.isEmpty else { return "" }
        let selectedVerses = payload.verses
            .filter { selectedVerseNumbers.contains($0.verse) }
            .sorted { $0.verse < $1.verse }
        guard !selectedVerses.isEmpty else { return "" }

        let joinedText = selectedVerses.map(\.text).joined(separator: " ")
        let verseNumbers = selectedVerses.map(\.verse)
        let verseReference: String
        if verseNumbers.count == 1 {
            verseReference = "\(verseNumbers[0])"
        } else if let first = verseNumbers.first, let last = verseNumbers.last, last - first + 1 == verseNumbers.count {
            verseReference = "\(first)\u{2013}\(last)"
        } else {
            verseReference = verseNumbers.map(String.init).joined(separator: ", ")
        }

        let shortCode = currentEdition?.shortCode ?? AIBEdition.fallbackShortCode(for: payload.editionSlug)
        return "\(joinedText)\n\u{2014} \(payload.book.name) \(payload.chapter):\(verseReference) (\(shortCode))"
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
            let spans = try annotationRepository.chapterHighlightSpans(
                editionSlug: preferences.editionSlug,
                bookCode: preferences.bookCode,
                chapter: preferences.chapter
            )
            chapterBookmarks = result.bookmarks
            chapterHighlights = result.highlights
            chapterHighlightSpans = spans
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

    public func refreshActivePlanState() {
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
