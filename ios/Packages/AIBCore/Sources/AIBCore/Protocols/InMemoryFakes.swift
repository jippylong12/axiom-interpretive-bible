import Foundation

// MARK: - InMemoryScriptureRepository

public final class InMemoryScriptureRepository: ScriptureRepositoryProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private let editions: [AIBEdition]
    private let books: [AIBBook]
    private let versesByKey: [String: [AIBVerse]]
    private let footnotesByKey: [String: [AIBBracketFootnote]]

    public init(
        editions: [AIBEdition] = InMemoryScriptureRepository.defaultEditions,
        books: [AIBBook] = InMemoryScriptureRepository.defaultBooks,
        verses: [AIBVerse] = InMemoryScriptureRepository.defaultVerses,
        footnotes: [AIBBracketFootnote] = InMemoryScriptureRepository.defaultFootnotes
    ) {
        self.editions = editions.sorted { $0.sortOrder < $1.sortOrder }
        self.books = books.sorted { $0.bookNumber < $1.bookNumber }

        var groupedVerses: [String: [AIBVerse]] = [:]
        for verse in verses {
            let key = "\(verse.editionSlug):\(verse.bookCode):\(verse.chapter)"
            groupedVerses[key, default: []].append(verse)
        }
        for (key, list) in groupedVerses {
            groupedVerses[key] = list.sorted { $0.verse < $1.verse }
        }
        self.versesByKey = groupedVerses

        var groupedFootnotes: [String: [AIBBracketFootnote]] = [:]
        for note in footnotes {
            let key = "\(note.bookCode):\(note.chapter)"
            groupedFootnotes[key, default: []].append(note)
        }
        for (key, list) in groupedFootnotes {
            groupedFootnotes[key] = list.sorted { $0.verseStart < $1.verseStart }
        }
        self.footnotesByKey = groupedFootnotes
    }

    public func listEditions() throws -> [AIBEdition] {
        lock.withLock { editions }
    }

    public func listBooks(editionSlug: String) throws -> [AIBBook] {
        lock.withLock {
            books.map { book in
                var chapters = Set<Int>()
                var verseCount = 0
                for (key, verses) in versesByKey where key.hasPrefix("\(editionSlug):\(book.code):") {
                    if let first = verses.first {
                        chapters.insert(first.chapter)
                        verseCount += verses.count
                    }
                }
                return AIBBook(
                    bookNumber: book.bookNumber,
                    code: book.code,
                    name: book.name,
                    testament: book.testament,
                    chapterCount: book.chapterCount,
                    translatedChapters: chapters.count,
                    translatedVerses: verseCount,
                    isComplete: chapters.count >= book.chapterCount
                )
            }
        }
    }

    public func availableChapters(editionSlug: String, bookCode: String) throws -> [Int] {
        lock.withLock {
            let prefix = "\(editionSlug):\(bookCode):"
            return versesByKey.compactMap { key, verses -> Int? in
                guard key.hasPrefix(prefix), !verses.isEmpty else { return nil }
                return verses.first?.chapter
            }.sorted()
        }
    }

    public func loadChapter(editionSlug: String, bookCode: String, chapter: Int) throws -> AIBChapterPayload {
        let editionBooks = try listBooks(editionSlug: editionSlug)
        let book = editionBooks.first { $0.code == bookCode }
            ?? AIBBook(
                bookNumber: 0,
                code: bookCode,
                name: bookCode,
                testament: "NT",
                chapterCount: max(1, chapter),
                translatedChapters: 0,
                translatedVerses: 0,
                isComplete: false
            )

        return lock.withLock {
            let key = "\(editionSlug):\(bookCode):\(chapter)"
            let verses = versesByKey[key] ?? []
            let footnotes = footnotesByKey["\(bookCode):\(chapter)"] ?? []

            var orderedTargets: [AIBChapterNavTarget] = []
            for b in editionBooks {
                let prefix = "\(editionSlug):\(b.code):"
                let chs = versesByKey.compactMap { k, v -> Int? in
                    guard k.hasPrefix(prefix), !v.isEmpty else { return nil }
                    return v.first?.chapter
                }.sorted()
                for c in chs {
                    orderedTargets.append(AIBChapterNavTarget(bookCode: b.code, chapter: c))
                }
            }

            let currentTarget = AIBChapterNavTarget(bookCode: bookCode, chapter: chapter)
            var previous: AIBChapterNavTarget?
            var next: AIBChapterNavTarget?
            if let idx = orderedTargets.firstIndex(of: currentTarget) {
                if idx > 0 { previous = orderedTargets[idx - 1] }
                if idx + 1 < orderedTargets.count { next = orderedTargets[idx + 1] }
            }

            return AIBChapterPayload(
                editionSlug: editionSlug,
                book: book,
                chapter: chapter,
                verses: verses,
                footnotes: footnotes,
                previousChapter: previous,
                nextChapter: next
            )
        }
    }

    // MARK: - Default Preview Fixtures

    public static let defaultEditions: [AIBEdition] = [
        AIBEdition(
            slug: "clear-modern",
            shortCode: "AIBM",
            displayName: "Clear Modern",
            traditionFamily: "Dynamic Equivalence · Contemporary Everyday",
            tagline: "Natural, idiomatic 21st-century prose translating full thought units.",
            creedSummary: "Communicate the exact intended meaning in natural modern English.",
            isMain: true,
            sortOrder: 0
        ),
        AIBEdition(
            slug: "anchor-literal",
            shortCode: "AIBL",
            displayName: "Anchor Literal",
            traditionFamily: "Formal Equivalence · Study",
            tagline: "Word-for-word structural transparency preserving Greek & Hebrew syntax.",
            creedSummary: "Translate as close to the grammatical surface as clear English permits.",
            isMain: false,
            sortOrder: 1
        ),
        AIBEdition(
            slug: "patristic-byzantine",
            shortCode: "AIBP",
            displayName: "Patristic & Byzantine",
            traditionFamily: "Historic Liturgical · Eastern Christian",
            tagline: "Reverent cadence aligned with historic liturgical and Byzantine witness.",
            creedSummary: "Honor historic patristic vocabulary and elevated liturgical register.",
            isMain: false,
            sortOrder: 2
        ),
    ]

    public static let defaultBooks: [AIBBook] = [
        AIBBook(bookNumber: 11, code: "1KI", name: "1 Kings", testament: "OT", chapterCount: 22, translatedChapters: 1, translatedVerses: 1, isComplete: false),
        AIBBook(bookNumber: 21, code: "ECC", name: "Ecclesiastes", testament: "OT", chapterCount: 12, translatedChapters: 1, translatedVerses: 1, isComplete: false),
        AIBBook(bookNumber: 27, code: "DAN", name: "Daniel", testament: "OT", chapterCount: 12, translatedChapters: 1, translatedVerses: 1, isComplete: false),
        AIBBook(bookNumber: 41, code: "MRK", name: "Mark", testament: "NT", chapterCount: 16, translatedChapters: 1, translatedVerses: 2, isComplete: false),
        AIBBook(bookNumber: 43, code: "JHN", name: "John", testament: "NT", chapterCount: 21, translatedChapters: 1, translatedVerses: 3, isComplete: false),
        AIBBook(bookNumber: 45, code: "ROM", name: "Romans", testament: "NT", chapterCount: 16, translatedChapters: 1, translatedVerses: 1, isComplete: false),
        AIBBook(bookNumber: 48, code: "GAL", name: "Galatians", testament: "NT", chapterCount: 6, translatedChapters: 1, translatedVerses: 2, isComplete: false),
    ]

    public static let defaultVerses: [AIBVerse] = [
        AIBVerse(editionSlug: "clear-modern", bookNumber: 11, bookCode: "1KI", chapter: 1, verse: 1, text: "King David was now old and well advanced in years."),
        AIBVerse(editionSlug: "clear-modern", bookNumber: 21, bookCode: "ECC", chapter: 12, verse: 6, text: "Remember him before the silver cord snaps and the golden bowl is crushed."),
        AIBVerse(editionSlug: "clear-modern", bookNumber: 27, bookCode: "DAN", chapter: 3, verse: 25, text: "He exclaimed, \"Look! I see four men untied and walking around in the middle of the fire, and the fourth looks like a son of the gods.\""),
        AIBVerse(editionSlug: "clear-modern", bookNumber: 41, bookCode: "MRK", chapter: 16, verse: 8, text: "Trembling and bewildered, the women ran out and fled from the tomb."),
        AIBVerse(editionSlug: "clear-modern", bookNumber: 41, bookCode: "MRK", chapter: 16, verse: 9, text: "[[When Jesus rose early on the first day of the week, he appeared first to Mary Magdalene.]]"),
        AIBVerse(editionSlug: "clear-modern", bookNumber: 43, bookCode: "JHN", chapter: 1, verse: 1, text: "In the beginning the Word already existed. The Word was with God, and the Word was God."),
        AIBVerse(editionSlug: "clear-modern", bookNumber: 43, bookCode: "JHN", chapter: 1, verse: 2, text: "He was with God from the very beginning."),
        AIBVerse(editionSlug: "clear-modern", bookNumber: 43, bookCode: "JHN", chapter: 3, verse: 16, text: "For God loved the world so deeply that he gave his one and only Son."),
        AIBVerse(editionSlug: "clear-modern", bookNumber: 45, bookCode: "ROM", chapter: 8, verse: 28, text: "We know that in all things God works for the good of those who love him."),
        AIBVerse(editionSlug: "clear-modern", bookNumber: 48, bookCode: "GAL", chapter: 5, verse: 22, text: "But the fruit the Spirit produces is love, joy, peace, patience, kindness, goodness, faithfulness,"),
        AIBVerse(editionSlug: "anchor-literal", bookNumber: 48, bookCode: "GAL", chapter: 5, verse: 22, text: "But the fruit of the Spirit is love, joy, peace, longsuffering, kindness, goodness, faithfulness,"),
    ]

    public static let defaultFootnotes: [AIBBracketFootnote] = [
        AIBBracketFootnote(
            bookCode: "MRK",
            chapter: 16,
            verseStart: 9,
            verseEnd: 20,
            footnoteText: "Earliest extant Greek manuscripts omit verses 9\u{2013}20; double brackets mark traditional manuscript readings retained for historical continuity."
        ),
    ]
}

// MARK: - InMemorySearchRepository

public final class InMemorySearchRepository: SearchRepositoryProtocol, @unchecked Sendable {
    private let verses: [AIBVerse]
    private let booksByCode: [String: AIBBook]

    public init(
        verses: [AIBVerse] = InMemoryScriptureRepository.defaultVerses,
        books: [AIBBook] = InMemoryScriptureRepository.defaultBooks
    ) {
        self.verses = verses
        self.booksByCode = Dictionary(uniqueKeysWithValues: books.map { ($0.code, $0) })
    }

    public func search(
        editionSlug: String,
        query: String,
        testamentFilter: String?,
        bookCodeFilter: String?,
        limit: Int
    ) throws -> [AIBSearchHit] {
        let terms = query
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            .filter { !$0.isEmpty }
        guard !terms.isEmpty else { return [] }

        let hits = verses.compactMap { verse -> AIBSearchHit? in
            guard verse.editionSlug == editionSlug else { return nil }
            let book = booksByCode[verse.bookCode]
            if let testamentFilter, book?.testament != testamentFilter { return nil }
            if let bookCodeFilter, verse.bookCode != bookCodeFilter { return nil }

            let lowered = verse.text.lowercased()
            guard terms.allSatisfy({ lowered.contains($0) }) else { return nil }
            return AIBSearchHit(
                editionSlug: verse.editionSlug,
                bookCode: verse.bookCode,
                bookName: book?.name ?? verse.bookCode,
                chapter: verse.chapter,
                verse: verse.verse,
                text: verse.text,
                matchedTerms: terms
            )
        }
        return Array(hits.prefix(max(0, limit)))
    }
}

// MARK: - InMemoryAnnotationRepository

public final class InMemoryAnnotationRepository: AnnotationRepositoryProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private var bookmarks: [String: AIBBookmark] = [:]
    private var highlights: [String: [AIBHighlight]] = [:]
    private let bookNames: [String: String]
    private let versePreviews: [String: String]

    public init(
        initialBookmarks: [AIBBookmark] = [],
        initialHighlights: [AIBHighlight] = [],
        books: [AIBBook] = InMemoryScriptureRepository.defaultBooks,
        verses: [AIBVerse] = InMemoryScriptureRepository.defaultVerses
    ) {
        self.bookNames = Dictionary(uniqueKeysWithValues: books.map { ($0.code, $0.name) })
        self.versePreviews = Dictionary(
            uniqueKeysWithValues: verses.map {
                ("\($0.editionSlug):\($0.bookCode):\($0.chapter):\($0.verse)", $0.text)
            }
        )
        for bm in initialBookmarks {
            self.bookmarks[Self.verseKey(bm.editionSlug, bm.bookCode, bm.chapter, bm.verse)] = bm
        }
        for hl in initialHighlights {
            let key = Self.verseKey(hl.editionSlug, hl.bookCode, hl.chapter, hl.verse)
            self.highlights[key, default: []].append(hl)
        }
    }

    private static func verseKey(_ editionSlug: String, _ bookCode: String, _ chapter: Int, _ verse: Int) -> String {
        "\(editionSlug):\(bookCode):\(chapter):\(verse)"
    }

    public func annotationsForChapter(
        editionSlug: String,
        bookCode: String,
        chapter: Int
    ) throws -> (bookmarks: [Int: AIBBookmark], highlights: [Int: AIBHighlight]) {
        lock.withLock {
            var chBookmarks: [Int: AIBBookmark] = [:]
            for bm in bookmarks.values where bm.editionSlug == editionSlug && bm.bookCode == bookCode && bm.chapter == chapter {
                chBookmarks[bm.verse] = bm
            }
            var chHighlights: [Int: AIBHighlight] = [:]
            for list in highlights.values {
                for hl in list where hl.editionSlug == editionSlug && hl.bookCode == bookCode && hl.chapter == chapter {
                    if chHighlights[hl.verse] == nil || hl.isWholeVerse {
                        chHighlights[hl.verse] = hl
                    }
                }
            }
            return (chBookmarks, chHighlights)
        }
    }

    public func chapterHighlightSpans(
        editionSlug: String,
        bookCode: String,
        chapter: Int
    ) throws -> [Int: [AIBHighlight]] {
        lock.withLock {
            var grouped: [Int: [AIBHighlight]] = [:]
            for list in highlights.values {
                for hl in list where hl.editionSlug == editionSlug && hl.bookCode == bookCode && hl.chapter == chapter {
                    grouped[hl.verse, default: []].append(hl)
                }
            }
            return grouped
        }
    }

    @discardableResult
    public func upsertBookmark(
        editionSlug: String,
        bookCode: String,
        chapter: Int,
        verse: Int,
        note: String
    ) throws -> AIBBookmark {
        let trimmed = String(note.trimmingCharacters(in: .whitespacesAndNewlines).prefix(AIBBookmark.maxNoteLength))
        let key = Self.verseKey(editionSlug, bookCode, chapter, verse)
        return lock.withLock {
            let existing = bookmarks[key]
            let updated = AIBBookmark(
                id: existing?.id ?? UUID().uuidString,
                editionSlug: editionSlug,
                bookCode: bookCode,
                chapter: chapter,
                verse: verse,
                note: trimmed,
                createdAt: existing?.createdAt ?? Date(),
                bookName: bookNames[bookCode] ?? bookCode,
                previewText: versePreviews[key] ?? ""
            )
            bookmarks[key] = updated
            return updated
        }
    }

    public func removeBookmark(id: String) throws {
        lock.withLock {
            if let key = bookmarks.first(where: { $0.value.id == id })?.key {
                bookmarks.removeValue(forKey: key)
            }
        }
    }

    @discardableResult
    public func toggleBookmark(
        editionSlug: String,
        bookCode: String,
        chapter: Int,
        verse: Int
    ) throws -> Bool {
        let key = Self.verseKey(editionSlug, bookCode, chapter, verse)
        return lock.withLock {
            if bookmarks[key] != nil {
                bookmarks.removeValue(forKey: key)
                return false
            }
            let created = AIBBookmark(
                id: UUID().uuidString,
                editionSlug: editionSlug,
                bookCode: bookCode,
                chapter: chapter,
                verse: verse,
                note: "",
                createdAt: Date(),
                bookName: bookNames[bookCode] ?? bookCode,
                previewText: versePreviews[key] ?? ""
            )
            bookmarks[key] = created
            return true
        }
    }

    public func setHighlight(
        editionSlug: String,
        bookCode: String,
        chapter: Int,
        verse: Int,
        color: HighlightColor?
    ) throws {
        let now = Date()
        lock.withLock {
            applyHighlightLocked(
                editionSlug: editionSlug,
                bookCode: bookCode,
                chapter: chapter,
                verse: verse,
                color: color,
                updatedAt: now
            )
        }
    }

    public func setHighlights(
        editionSlug: String,
        bookCode: String,
        chapter: Int,
        verses: [Int],
        color: HighlightColor?
    ) async throws {
        let uniqueVerses = Set(verses)
        guard !uniqueVerses.isEmpty else { return }

        let now = Date()
        lock.withLock {
            for verse in uniqueVerses {
                applyHighlightLocked(
                    editionSlug: editionSlug,
                    bookCode: bookCode,
                    chapter: chapter,
                    verse: verse,
                    color: color,
                    updatedAt: now
                )
            }
        }
    }

    public func setHighlightSpans(
        editionSlug: String,
        bookCode: String,
        chapter: Int,
        verseSpans: [AIBVerseHighlightSpanRequest],
        color: HighlightColor?
    ) async throws {
        guard !verseSpans.isEmpty else { return }
        let now = Date()
        lock.withLock {
            for req in verseSpans {
                let textLen = (req.fullVerseText as NSString).length
                guard textLen > 0 else { continue }
                let key = Self.verseKey(editionSlug, bookCode, chapter, req.verse)
                let existingSpans = (highlights[key] ?? []).map { hl in
                    let s = min(max(hl.startChar ?? 0, 0), textLen)
                    let e = min(max(hl.endChar ?? textLen, s), textLen)
                    return AIBHighlightSpan(start: s, end: e, color: hl.color)
                }
                let merged = mergeVerseHighlightSpans(
                    existing: existingSpans,
                    rangeStart: req.startChar,
                    rangeEnd: req.endChar,
                    color: color,
                    textLength: textLen
                )
                if merged.isEmpty {
                    highlights.removeValue(forKey: key)
                    continue
                }
                let nsText = req.fullVerseText as NSString
                highlights[key] = merged.map { span in
                    let isWhole = span.start <= 0 && span.end >= textLen
                    let preview = isWhole
                        ? req.fullVerseText
                        : nsText.substring(with: NSRange(location: span.start, length: span.end - span.start))
                            .trimmingCharacters(in: .whitespacesAndNewlines)
                    return AIBHighlight(
                        id: UUID().uuidString,
                        editionSlug: editionSlug,
                        bookCode: bookCode,
                        chapter: chapter,
                        verse: req.verse,
                        color: span.color,
                        updatedAt: now,
                        bookName: bookNames[bookCode] ?? bookCode,
                        previewText: preview,
                        startChar: isWhole ? nil : span.start,
                        endChar: isWhole ? nil : span.end
                    )
                }
            }
        }
    }

    public func removeHighlight(id: String) throws {
        lock.withLock {
            for (key, list) in highlights {
                let filtered = list.filter { $0.id != id }
                if filtered.isEmpty {
                    highlights.removeValue(forKey: key)
                } else {
                    highlights[key] = filtered
                }
            }
        }
    }

    public func restoreHighlight(_ highlight: AIBHighlight) throws {
        lock.withLock {
            let key = Self.verseKey(highlight.editionSlug, highlight.bookCode, highlight.chapter, highlight.verse)
            var list = highlights[key] ?? []
            list.removeAll { $0.id == highlight.id }
            list.append(highlight)
            highlights[key] = list
        }
    }

    private func applyHighlightLocked(
        editionSlug: String,
        bookCode: String,
        chapter: Int,
        verse: Int,
        color: HighlightColor?,
        updatedAt: Date
    ) {
        let key = Self.verseKey(editionSlug, bookCode, chapter, verse)
        guard let color else {
            highlights.removeValue(forKey: key)
            return
        }
        let existing = highlights[key]?.first(where: \.isWholeVerse) ?? highlights[key]?.first
        highlights[key] = [
            AIBHighlight(
                id: existing?.id ?? UUID().uuidString,
                editionSlug: editionSlug,
                bookCode: bookCode,
                chapter: chapter,
                verse: verse,
                color: color,
                updatedAt: updatedAt,
                bookName: bookNames[bookCode] ?? bookCode,
                previewText: versePreviews[key] ?? ""
            )
        ]
    }

    public func listBookmarks(searchQuery: String?) throws -> [AIBBookmark] {
        let needle = searchQuery?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
        return lock.withLock {
            bookmarks.values
                .filter { bm in
                    guard !needle.isEmpty else { return true }
                    return bm.note.lowercased().contains(needle)
                        || bm.bookName.lowercased().contains(needle)
                        || bm.previewText.lowercased().contains(needle)
                }
                .sorted { $0.createdAt > $1.createdAt }
        }
    }

    public func listHighlights(
        colorFilter: HighlightColor?,
        searchQuery: String?
    ) throws -> [AIBHighlight] {
        let needle = searchQuery?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
        return lock.withLock {
            highlights.values
                .flatMap { $0 }
                .filter { hl in
                    if let colorFilter, hl.color != colorFilter { return false }
                    guard !needle.isEmpty else { return true }
                    return hl.bookName.lowercased().contains(needle)
                        || hl.previewText.lowercased().contains(needle)
                }
                .sorted { $0.updatedAt > $1.updatedAt }
        }
    }
}

// MARK: - InMemoryReaderPrefsStore

public final class InMemoryReaderPrefsStore: ReaderPrefsStoreProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private var prefs: ReaderPreferences

    public init(initial: ReaderPreferences = .default) {
        self.prefs = initial
    }

    public func load() -> ReaderPreferences {
        lock.withLock { prefs }
    }

    public func save(_ preferences: ReaderPreferences) {
        lock.withLock { prefs = preferences }
    }
}

// MARK: - InMemoryReadingPlanRepository

public final class InMemoryReadingPlanRepository: ReadingPlanRepositoryProtocol, @unchecked Sendable {
    private struct ReadingCompletionKey: Hashable {
        let planId: String
        let dayNumber: Int
        let bookCode: String
        let chapter: Int
    }

    private let lock = NSLock()
    private let plans: [AIBReadingPlan]
    private let daysByPlan: [String: [AIBReadingPlanDay]]
    private var activePlanId: String?
    private var enrolledPlans: Set<String> = []
    private var enrollmentDates: [String: Date] = [:]
    private var completions: [ReadingCompletionKey: Date] = [:]

    public init(
        plans: [AIBReadingPlan] = InMemoryReadingPlanRepository.defaultPlans,
        daysByPlan: [String: [AIBReadingPlanDay]] = InMemoryReadingPlanRepository.defaultDaysByPlan
    ) {
        self.plans = plans.sorted { $0.sortOrder < $1.sortOrder }
        self.daysByPlan = daysByPlan
    }

    public func listPlans(now: Date) throws -> [AIBPlanProgressSummary] {
        lock.withLock {
            plans.map { plan in
                let days = buildDaysLocked(planId: plan.id)
                let totalReadings = days.reduce(0) { $0 + $1.readings.count }
                let completedReadings = days.reduce(0) { $0 + $1.readings.filter(\.isCompleted).count }
                let completedDays = days.filter(\.isDayComplete).count
                let ratio = totalReadings > 0 ? Double(completedReadings) / Double(totalReadings) : 0.0
                let nextIncomplete = days.first(where: { !$0.isDayComplete })?.dayNumber ?? max(1, plan.totalDays)
                let streak = computeStreakLocked(planId: plan.id, now: now)
                let planDates = completions
                    .filter { $0.key.planId == plan.id }
                    .map(\.value)
                let lastReadAt = planDates.max()
                let startedAt = [enrollmentDates[plan.id], planDates.min()].compactMap { $0 }.min()
                let lastCompletedDayAt: Date? = days.compactMap { day -> Date? in
                    guard day.isDayComplete else { return nil }
                    return day.readings.compactMap { ref in
                        completions[ReadingCompletionKey(
                            planId: plan.id,
                            dayNumber: day.dayNumber,
                            bookCode: ref.bookCode,
                            chapter: ref.chapter
                        )]
                    }.max()
                }.max()
                let isCompleted = totalReadings > 0 && completedReadings >= totalReadings && completedDays >= plan.totalDays
                let completedAt = isCompleted ? (lastReadAt ?? startedAt) : nil
                return AIBPlanProgressSummary(
                    plan: plan,
                    isEnrolled: enrolledPlans.contains(plan.id),
                    isActive: activePlanId == plan.id,
                    completedReadingsCount: completedReadings,
                    totalReadingsCount: totalReadings,
                    completedDaysCount: completedDays,
                    totalDays: plan.totalDays,
                    completionRatio: ratio,
                    nextIncompleteDayNumber: nextIncomplete,
                    currentStreakDays: streak,
                    startedAt: startedAt,
                    lastReadAt: lastReadAt,
                    completedAt: completedAt,
                    lastCompletedDayAt: lastCompletedDayAt
                )
            }
        }
    }

    public func loadPlanDays(planId: String) throws -> [AIBReadingPlanDay] {
        lock.withLock { buildDaysLocked(planId: planId) }
    }

    public func setActivePlan(planId: String, now: Date) throws {
        lock.withLock {
            enrolledPlans.insert(planId)
            if enrollmentDates[planId] == nil {
                enrollmentDates[planId] = now
            }
            activePlanId = planId
        }
    }

    public func setReadingCompleted(
        planId: String,
        dayNumber: Int,
        bookCode: String,
        chapter: Int,
        completed: Bool,
        now: Date
    ) throws {
        lock.withLock {
            let key = ReadingCompletionKey(
                planId: planId,
                dayNumber: dayNumber,
                bookCode: bookCode,
                chapter: chapter
            )
            if completed {
                enrolledPlans.insert(planId)
                if enrollmentDates[planId] == nil {
                    enrollmentDates[planId] = now
                }
                if activePlanId == nil {
                    activePlanId = planId
                }
                completions[key] = now
            } else {
                completions.removeValue(forKey: key)
            }
        }
    }

    public func setDayCompleted(
        planId: String,
        dayNumber: Int,
        completed: Bool,
        now: Date
    ) throws {
        lock.withLock {
            guard let day = daysByPlan[planId]?.first(where: { $0.dayNumber == dayNumber }) else { return }
            if completed {
                enrolledPlans.insert(planId)
                if enrollmentDates[planId] == nil {
                    enrollmentDates[planId] = now
                }
                if activePlanId == nil {
                    activePlanId = planId
                }
            }
            for ref in day.readings {
                let key = ReadingCompletionKey(
                    planId: planId,
                    dayNumber: dayNumber,
                    bookCode: ref.bookCode,
                    chapter: ref.chapter
                )
                if completed {
                    completions[key] = now
                } else {
                    completions.removeValue(forKey: key)
                }
            }
        }
    }

    public func resetPlanProgress(planId: String) throws {
        lock.withLock {
            enrolledPlans.remove(planId)
            enrollmentDates.removeValue(forKey: planId)
            if activePlanId == planId { activePlanId = nil }
            completions = completions.filter { $0.key.planId != planId }
        }
    }

    private func buildDaysLocked(planId: String) -> [AIBReadingPlanDay] {
        (daysByPlan[planId] ?? []).map { day in
            let updatedReadings = day.readings.map { ref in
                let key = ReadingCompletionKey(
                    planId: planId,
                    dayNumber: day.dayNumber,
                    bookCode: ref.bookCode,
                    chapter: ref.chapter
                )
                return AIBPlanReadingRef(
                    bookCode: ref.bookCode,
                    bookName: ref.bookName,
                    chapter: ref.chapter,
                    isCompleted: completions[key] != nil
                )
            }
            return AIBReadingPlanDay(
                planId: day.planId,
                dayNumber: day.dayNumber,
                label: day.label,
                readings: updatedReadings
            )
        }
    }

    private func computeStreakLocked(planId: String, now: Date) -> Int {
        let calendar = Calendar.current
        let dates = completions
            .filter { $0.key.planId == planId }
            .map { calendar.startOfDay(for: $0.value) }
        let uniqueDays = Set(dates)
        guard !uniqueDays.isEmpty else { return 0 }

        var cursor = calendar.startOfDay(for: now)
        if !uniqueDays.contains(cursor),
           let yesterday = calendar.date(byAdding: .day, value: -1, to: cursor),
           uniqueDays.contains(yesterday) {
            cursor = yesterday
        }

        var streak = 0
        while uniqueDays.contains(cursor) {
            streak += 1
            guard let prev = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = prev
        }
        return streak
    }

    public static let defaultPlans: [AIBReadingPlan] = [
        AIBReadingPlan(id: "gospels-30", title: "Gospels in 30 Days", subtitle: "Walk through Matthew, Mark, Luke, and John in 30 daily readings.", totalDays: 30, sortOrder: 0),
        AIBReadingPlan(id: "letters-grace-7", title: "Letters of Grace in 7 Days", subtitle: "Read Galatians, Ephesians, Philippians, and Colossians in one week.", totalDays: 7, sortOrder: 3),
    ]

    public static let defaultDaysByPlan: [String: [AIBReadingPlanDay]] = [
        "gospels-30": [
            AIBReadingPlanDay(
                planId: "gospels-30",
                dayNumber: 1,
                label: "Matthew 1\u{2013}3",
                readings: [
                    AIBPlanReadingRef(bookCode: "MAT", bookName: "Matthew", chapter: 1, isCompleted: false),
                    AIBPlanReadingRef(bookCode: "MAT", bookName: "Matthew", chapter: 2, isCompleted: false),
                    AIBPlanReadingRef(bookCode: "MAT", bookName: "Matthew", chapter: 3, isCompleted: false),
                ]
            ),
        ],
        "letters-grace-7": [
            AIBReadingPlanDay(
                planId: "letters-grace-7",
                dayNumber: 1,
                label: "Galatians 1\u{2013}3",
                readings: [
                    AIBPlanReadingRef(bookCode: "GAL", bookName: "Galatians", chapter: 1, isCompleted: false),
                    AIBPlanReadingRef(bookCode: "GAL", bookName: "Galatians", chapter: 2, isCompleted: false),
                    AIBPlanReadingRef(bookCode: "GAL", bookName: "Galatians", chapter: 3, isCompleted: false),
                ]
            ),
            AIBReadingPlanDay(
                planId: "letters-grace-7",
                dayNumber: 2,
                label: "Galatians 4\u{2013}6",
                readings: [
                    AIBPlanReadingRef(bookCode: "GAL", bookName: "Galatians", chapter: 4, isCompleted: false),
                    AIBPlanReadingRef(bookCode: "GAL", bookName: "Galatians", chapter: 5, isCompleted: false),
                    AIBPlanReadingRef(bookCode: "GAL", bookName: "Galatians", chapter: 6, isCompleted: false),
                ]
            ),
        ],
    ]
}
