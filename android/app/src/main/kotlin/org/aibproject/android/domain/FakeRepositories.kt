package org.aibproject.android.domain

import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.update
import org.aibproject.android.model.AibBook
import org.aibproject.android.model.AibBookmark
import org.aibproject.android.model.AibBracketFootnote
import org.aibproject.android.model.AibChapterPayload
import org.aibproject.android.model.AibEdition
import org.aibproject.android.model.AibHighlight
import org.aibproject.android.model.AibPlanProgressSummary
import org.aibproject.android.model.AibPlanReadingRef
import org.aibproject.android.model.AibReadingPlan
import org.aibproject.android.model.AibReadingPlanDay
import org.aibproject.android.model.AibSearchHit
import org.aibproject.android.model.AibVerse
import org.aibproject.android.model.HighlightColor
import org.aibproject.android.model.HighlightSpan
import org.aibproject.android.model.MAIN_EDITION_SLUG
import org.aibproject.android.model.MAX_BOOKMARK_NOTE_LENGTH
import org.aibproject.android.model.MAX_READER_FONT_SCALE
import org.aibproject.android.model.MIN_READER_FONT_SCALE
import org.aibproject.android.model.ReaderLineSpacing
import org.aibproject.android.model.ReaderPreferences
import org.aibproject.android.model.ThemeMode
import org.aibproject.android.model.VerseHighlightSpanRequest
import org.aibproject.android.model.mergeVerseHighlightSpans

private val sampleEditions = listOf(
    AibEdition(
        slug = "anchor-literal",
        shortCode = "AIBL",
        displayName = "Anchor Literal",
        traditionFamily = "Formal Equivalence · Evangelical-Reformed Study",
        tagline = "Word-for-word structural transparency preserving Greek & Hebrew syntax.",
        creedSummary = "Translate as close to the grammatical surface of the root text as clear English allows.",
        isMain = false,
        sortOrder = 0,
    ),
    AibEdition(
        slug = "clear-modern",
        shortCode = "AIBM",
        displayName = "Clear Modern",
        traditionFamily = "Dynamic Equivalence · Contemporary Everyday",
        tagline = "Natural, idiomatic 21st-century prose translating full thought-for-thought meaning.",
        creedSummary = "Communicate the exact intended meaning in fluent contemporary language.",
        isMain = true,
        sortOrder = 1,
    ),
    AibEdition(
        slug = "patristic-byzantine",
        shortCode = "AIBP",
        displayName = "Patristic & Byzantine",
        traditionFamily = "Liturgical & Ontological · Eastern Orthodox & Byzantine Stream",
        tagline = "Reverent liturgical cadence aligned with the Byzantine manuscript tradition.",
        creedSummary = "Honor historic patristic vocabulary and liturgical rhythm.",
        isMain = false,
        sortOrder = 2,
    ),
    AibEdition(
        slug = "catholic-literary",
        shortCode = "AIBC",
        displayName = "Magisterial Literary",
        traditionFamily = "Literary & Sacramental · Catholic-Ecumenical Heritage",
        tagline = "Dignified literary prose attuned to ecclesial and sacramental continuity.",
        creedSummary = "Balance classical cadence with faithful clarity.",
        isMain = false,
        sortOrder = 3,
    ),
    AibEdition(
        slug = "messianic-hebraic",
        shortCode = "AIBH",
        displayName = "Second-Temple Hebraic",
        traditionFamily = "Jewish-Roots & First-Century Context · Messianic / Historical",
        tagline = "Preserves First-Century Jewish context, covenantal idioms, and Hebrew roots.",
        creedSummary = "Reflect the Hebraic worldview behind both Testaments.",
        isMain = false,
        sortOrder = 4,
    ),
    AibEdition(
        slug = "plain-global",
        shortCode = "AIBG",
        displayName = "Plain Global English",
        traditionFamily = "Accessible & Cross-Cultural · ESL & Bridge Translation",
        tagline = "Clear, accessible vocabulary designed for global readers.",
        creedSummary = "Use direct syntax and concrete everyday words without dilution.",
        isMain = false,
        sortOrder = 5,
    ),
)

private val sampleBooks = listOf(
    AibBook(11, "1KI", "1 Kings", "OT", 22, 22, 816, true),
    AibBook(19, "PSA", "Psalms", "OT", 150, 1, 6, false),
    AibBook(21, "ECC", "Ecclesiastes", "OT", 12, 12, 222, true),
    AibBook(27, "DAN", "Daniel", "OT", 12, 12, 357, true),
    AibBook(40, "MAT", "Matthew", "NT", 28, 28, 1068, true),
    AibBook(41, "MRK", "Mark", "NT", 16, 16, 673, true),
    AibBook(43, "JHN", "John", "NT", 21, 21, 878, true),
    AibBook(45, "ROM", "Romans", "NT", 16, 16, 432, true),
    AibBook(48, "GAL", "Galatians", "NT", 6, 6, 149, true),
)

private val sampleVerses = listOf(
    AibVerse(1L, "clear-modern", 43, "JHN", 1, 1, "In the beginning the Word already existed. The Word was with God, and the Word was God."),
    AibVerse(2L, "clear-modern", 43, "JHN", 1, 2, "He existed in the beginning with God."),
    AibVerse(3L, "clear-modern", 43, "JHN", 3, 16, "For God loved the world so deeply that he gave his one and only Son, so that everyone who trusts in him will not perish but have eternal life."),
    AibVerse(4L, "anchor-literal", 43, "JHN", 1, 1, "In the beginning was the Word, and the Word was with God, and the Word was God."),
    AibVerse(5L, "clear-modern", 45, "ROM", 8, 28, "And we know that in all things God works for the good of those who love him, who have been called according to his purpose."),
    AibVerse(6L, "clear-modern", 48, "GAL", 5, 22, "But the fruit of the Spirit is love, joy, peace, patience, kindness, goodness, faithfulness,"),
    AibVerse(7L, "clear-modern", 21, "ECC", 12, 6, "Remember him before the silver cord is snapped and the golden bowl is crushed."),
    AibVerse(8L, "clear-modern", 41, "MRK", 16, 9, "[[When Jesus rose early on the first day of the week, he appeared first to Mary Magdalene.]]"),
)

class FakeScriptureRepository(
    private val editions: List<AibEdition> = sampleEditions,
    private val books: List<AibBook> = sampleBooks,
    private val verses: List<AibVerse> = sampleVerses,
) : ScriptureRepository {
    override suspend fun getEditions(): List<AibEdition> = editions

    override suspend fun getEdition(slug: String): AibEdition? =
        editions.firstOrNull { it.slug == slug }

    override suspend fun getBooks(editionSlug: String): List<AibBook> = books

    override suspend fun getChapter(
        editionSlug: String,
        bookCode: String,
        chapter: Int,
    ): AibChapterPayload? {
        val edition = getEdition(editionSlug) ?: return null
        val book = books.firstOrNull { it.code == bookCode } ?: return null
        val chapterVerses = verses.filter {
            it.editionSlug == editionSlug && it.bookCode == bookCode && it.chapter == chapter
        }
        val pericopes = if (bookCode == "MRK" && chapter == 16) {
            listOf(
                AibBracketFootnote(
                    bookCode = "MRK",
                    chapter = 16,
                    verseStart = 9,
                    verseEnd = 20,
                    footnoteText = "The earliest and most reliable Greek manuscripts end Mark at 16:8. Later manuscripts include verses 9–20.",
                ),
            )
        } else {
            emptyList()
        }
        return AibChapterPayload(
            edition = edition,
            book = book,
            chapter = chapter,
            verses = chapterVerses,
            bracketedPericopes = pericopes,
            isAvailableInEdition = chapterVerses.isNotEmpty(),
        )
    }
}

class FakeSearchRepository(
    private val verses: List<AibVerse> = sampleVerses,
    private val books: List<AibBook> = sampleBooks,
) : SearchRepository {
    override suspend fun search(
        query: String,
        editionSlug: String,
        testament: String?,
        bookCode: String?,
        limit: Int,
    ): List<AibSearchHit> {
        val terms = query.trim().split(Regex("\\s+")).filter { it.isNotBlank() }
        if (terms.isEmpty()) return emptyList()
        val booksByCode = books.associateBy { it.code }
        return verses.asSequence()
            .filter { it.editionSlug == editionSlug }
            .filter { bookCode == null || it.bookCode == bookCode }
            .filter { v ->
                val b = booksByCode[v.bookCode]
                testament == null || b?.testament == testament
            }
            .filter { v -> terms.all { t -> v.text.contains(t, ignoreCase = true) } }
            .take(limit)
            .map { v ->
                val b = booksByCode[v.bookCode]
                AibSearchHit(
                    verseId = v.id,
                    editionSlug = v.editionSlug,
                    bookNumber = v.bookNumber,
                    bookCode = v.bookCode,
                    bookName = b?.name ?: v.bookCode,
                    testament = b?.testament ?: "NT",
                    chapter = v.chapter,
                    verse = v.verse,
                    text = v.text,
                    snippet = v.text,
                )
            }
            .toList()
    }
}

class FakeAnnotationRepository : AnnotationRepository {
    private val _bookmarks = MutableStateFlow<List<AibBookmark>>(emptyList())
    private val _highlights = MutableStateFlow<List<AibHighlight>>(emptyList())
    private var nextId = 1L

    override val bookmarks: Flow<List<AibBookmark>> = _bookmarks.asStateFlow()
    override val highlights: Flow<List<AibHighlight>> = _highlights.asStateFlow()

    override fun observeChapterBookmarks(bookCode: String, chapter: Int): Flow<List<AibBookmark>> =
        bookmarks.map { list -> list.filter { it.bookCode == bookCode && it.chapter == chapter } }

    override fun observeChapterHighlights(bookCode: String, chapter: Int): Flow<List<AibHighlight>> =
        highlights.map { list -> list.filter { it.bookCode == bookCode && it.chapter == chapter } }

    override suspend fun saveBookmark(
        bookCode: String,
        bookName: String,
        chapter: Int,
        verse: Int,
        editionSlug: String,
        verseTextSnapshot: String,
        note: String?,
    ): AibBookmark {
        val now = System.currentTimeMillis()
        val normalizedNote = note?.trim()?.take(MAX_BOOKMARK_NOTE_LENGTH)?.takeIf { it.isNotEmpty() }
        val existing = _bookmarks.value.firstOrNull {
            it.bookCode == bookCode && it.chapter == chapter && it.verse == verse
        }
        val saved = AibBookmark(
            id = existing?.id ?: nextId++,
            bookCode = bookCode,
            bookName = bookName,
            chapter = chapter,
            verse = verse,
            editionSlug = editionSlug,
            verseTextSnapshot = verseTextSnapshot,
            note = normalizedNote,
            createdAtEpochMs = existing?.createdAtEpochMs ?: now,
            updatedAtEpochMs = now,
        )
        _bookmarks.update { list ->
            listOf(saved) + list.filterNot {
                it.bookCode == bookCode && it.chapter == chapter && it.verse == verse
            }
        }
        return saved
    }

    override suspend fun restoreBookmark(bookmark: AibBookmark): AibBookmark {
        val restored = if (bookmark.id > 0L) bookmark else bookmark.copy(id = nextId++)
        _bookmarks.update { list ->
            listOf(restored) + list.filterNot {
                it.bookCode == restored.bookCode && it.chapter == restored.chapter && it.verse == restored.verse
            }
        }
        return restored
    }

    override suspend fun removeBookmark(bookCode: String, chapter: Int, verse: Int) {
        _bookmarks.update { list ->
            list.filterNot { it.bookCode == bookCode && it.chapter == chapter && it.verse == verse }
        }
    }

    override suspend fun removeBookmarkById(id: Long) {
        _bookmarks.update { list -> list.filterNot { it.id == id } }
    }

    override suspend fun setHighlight(
        bookCode: String,
        bookName: String,
        chapter: Int,
        verse: Int,
        editionSlug: String,
        verseTextSnapshot: String,
        color: HighlightColor,
    ): AibHighlight {
        val now = System.currentTimeMillis()
        val existing = _highlights.value.firstOrNull {
            it.bookCode == bookCode && it.chapter == chapter && it.verse == verse
        }
        val saved = AibHighlight(
            id = existing?.id ?: nextId++,
            bookCode = bookCode,
            bookName = bookName,
            chapter = chapter,
            verse = verse,
            editionSlug = editionSlug,
            verseTextSnapshot = verseTextSnapshot,
            color = color,
            createdAtEpochMs = existing?.createdAtEpochMs ?: now,
            updatedAtEpochMs = now,
        )
        _highlights.update { list ->
            listOf(saved) + list.filterNot {
                it.bookCode == bookCode && it.chapter == chapter && it.verse == verse
            }
        }
        return saved
    }

    override suspend fun removeHighlight(bookCode: String, chapter: Int, verse: Int) {
        _highlights.update { list ->
            list.filterNot { it.bookCode == bookCode && it.chapter == chapter && it.verse == verse }
        }
    }

    override suspend fun removeHighlightById(id: Long) {
        _highlights.update { list -> list.filterNot { it.id == id } }
    }

    override suspend fun restoreHighlight(highlight: AibHighlight): AibHighlight {
        val restored = if (highlight.id > 0L) highlight else highlight.copy(id = nextId++)
        _highlights.update { list ->
            listOf(restored) + list.filterNot { it.id == restored.id }
        }
        return restored
    }

    override suspend fun setHighlightSpans(
        editionSlug: String,
        bookCode: String,
        bookName: String,
        chapter: Int,
        verseSpans: List<VerseHighlightSpanRequest>,
        color: HighlightColor?,
    ) {
        if (verseSpans.isEmpty()) return
        val now = System.currentTimeMillis()
        _highlights.update { current ->
            val mutable = current.toMutableList()
            for (req in verseSpans) {
                val textLen = req.fullVerseText.length
                if (textLen <= 0) continue
                val existingForVerse = mutable.filter {
                    it.bookCode == bookCode && it.chapter == chapter && it.verse == req.verse
                }
                val existingSpans = existingForVerse.map { h ->
                    val s = (h.startChar ?: 0).coerceIn(0, textLen)
                    val e = (h.endChar ?: textLen).coerceIn(s, textLen)
                    HighlightSpan(s, e, h.color)
                }
                val merged = mergeVerseHighlightSpans(
                    existing = existingSpans,
                    rangeStart = req.startChar,
                    rangeEnd = req.endChar,
                    color = color,
                    textLength = textLen,
                )
                mutable.removeAll { it.bookCode == bookCode && it.chapter == chapter && it.verse == req.verse }
                val earliestCreated = existingForVerse.minOfOrNull { it.createdAtEpochMs } ?: now
                val created = merged.map { span ->
                    val isWhole = span.start <= 0 && span.end >= textLen
                    val snapshot = if (isWhole) {
                        req.fullVerseText
                    } else {
                        req.fullVerseText.substring(span.start, span.end).trim().ifEmpty { req.fullVerseText }
                    }
                    AibHighlight(
                        id = nextId++,
                        bookCode = bookCode,
                        bookName = bookName,
                        chapter = chapter,
                        verse = req.verse,
                        editionSlug = editionSlug,
                        verseTextSnapshot = snapshot,
                        color = span.color,
                        startChar = if (isWhole) null else span.start,
                        endChar = if (isWhole) null else span.end,
                        createdAtEpochMs = earliestCreated,
                        updatedAtEpochMs = now,
                    )
                }
                mutable.addAll(0, created)
            }
            mutable
        }
    }

    override suspend fun setHighlights(
        editionSlug: String,
        bookCode: String,
        chapter: Int,
        verses: List<Int>,
        color: HighlightColor,
        bookName: String,
        verseTextSnapshots: Map<Int, String>,
    ) {
        val uniqueVerses = verses.distinct()
        if (uniqueVerses.isEmpty()) return
        val now = System.currentTimeMillis()
        _highlights.update { current ->
            val verseSet = uniqueVerses.toSet()
            val existingByVerse = current
                .filter { it.bookCode == bookCode && it.chapter == chapter && it.verse in verseSet }
                .associateBy { it.verse }
            val updated = uniqueVerses.map { verse ->
                val existing = existingByVerse[verse]
                val resolvedBookName = when {
                    bookName != bookCode -> bookName
                    existing != null -> existing.bookName
                    else -> bookCode
                }
                val resolvedSnapshot = verseTextSnapshots[verse]
                    ?.takeIf { it.isNotEmpty() }
                    ?: existing?.verseTextSnapshot
                    ?: ""
                AibHighlight(
                    id = existing?.id ?: nextId++,
                    bookCode = bookCode,
                    bookName = resolvedBookName,
                    chapter = chapter,
                    verse = verse,
                    editionSlug = editionSlug,
                    verseTextSnapshot = resolvedSnapshot,
                    color = color,
                    createdAtEpochMs = existing?.createdAtEpochMs ?: now,
                    updatedAtEpochMs = now,
                )
            }
            updated + current.filterNot {
                it.bookCode == bookCode && it.chapter == chapter && it.verse in verseSet
            }
        }
    }

    override suspend fun removeHighlights(
        editionSlug: String,
        bookCode: String,
        chapter: Int,
        verses: List<Int>,
    ) {
        val verseSet = verses.toSet()
        if (verseSet.isEmpty()) return
        _highlights.update { list ->
            list.filterNot {
                it.bookCode == bookCode &&
                    it.chapter == chapter &&
                    it.verse in verseSet
            }
        }
    }
}

class FakeReaderPrefsRepository(
    initial: ReaderPreferences = ReaderPreferences(),
) : ReaderPrefsRepository {
    private val _preferences = MutableStateFlow(initial)
    override val preferences: Flow<ReaderPreferences> = _preferences.asStateFlow()

    override suspend fun setEdition(editionSlug: String) {
        _preferences.update { it.copy(editionSlug = editionSlug) }
    }

    override suspend fun setLocation(bookCode: String, chapter: Int) {
        _preferences.update { it.copy(bookCode = bookCode, chapter = chapter.coerceAtLeast(1)) }
    }

    override suspend fun setFontScale(fontScale: Float) {
        _preferences.update {
            it.copy(fontScale = fontScale.coerceIn(MIN_READER_FONT_SCALE, MAX_READER_FONT_SCALE))
        }
    }

    override suspend fun setFlowingMode(flowing: Boolean) {
        _preferences.update { it.copy(flowingMode = flowing) }
    }

    override suspend fun setThemeMode(themeMode: ThemeMode) {
        _preferences.update { it.copy(themeMode = themeMode) }
    }

    override suspend fun setLineSpacing(spacing: ReaderLineSpacing) {
        _preferences.update { it.copy(lineSpacing = spacing) }
    }

    override suspend fun setShowVerseNumbers(show: Boolean) {
        _preferences.update { it.copy(showVerseNumbers = show) }
    }

    override suspend fun setShowChapterHeadings(show: Boolean) {
        _preferences.update { it.copy(showChapterHeadings = show) }
    }

    override suspend fun setHasCompletedOnboarding(completed: Boolean) {
        _preferences.update { it.copy(hasCompletedOnboarding = completed) }
    }
}

class FakeReadingPlanRepository : ReadingPlanRepository {
    private val plans = listOf(
        AibReadingPlan("gospels-30", "Gospels in 30 Days", "Walk through Matthew, Mark, Luke, and John in one month.", 30, 1),
        AibReadingPlan("nt-90", "New Testament in 90 Days", "Read all 27 New Testament books in 90 daily readings.", 90, 2),
        AibReadingPlan("wisdom-prophecy-14", "Wisdom, Kings & Prophecy in 14 Days", "Read Psalm 23, Ecclesiastes, Daniel, and 1 Kings across two weeks.", 14, 3),
        AibReadingPlan("letters-grace-7", "Letters of Grace in 7 Days", "A one-week journey through Galatians, Ephesians, Philippians, Colossians, and Philemon.", 7, 4),
    )

    private val planDaysSeed: Map<String, List<AibReadingPlanDay>> = mapOf(
        "gospels-30" to listOf(
            AibReadingPlanDay("gospels-30", 1, "Matthew 1–3", listOf(AibPlanReadingRef("MAT", 1, 3))),
        ),
        "nt-90" to listOf(
            AibReadingPlanDay("nt-90", 1, "Matthew 1–3", listOf(AibPlanReadingRef("MAT", 1, 3))),
        ),
        "wisdom-prophecy-14" to listOf(
            AibReadingPlanDay("wisdom-prophecy-14", 1, "Psalms 23; Ecclesiastes 1–3", listOf(AibPlanReadingRef("PSA", 23, 23), AibPlanReadingRef("ECC", 1, 3))),
        ),
        "letters-grace-7" to listOf(
            AibReadingPlanDay("letters-grace-7", 1, "Galatians 1–3", listOf(AibPlanReadingRef("GAL", 1, 3))),
        ),
    )

    private val enrolled = MutableStateFlow<Map<String, Pair<Int, Long>>>(emptyMap())
    private val completed = MutableStateFlow<Map<String, Set<Pair<Int, Int>>>>(emptyMap())

    override fun observePlanSummaries(): Flow<List<AibPlanProgressSummary>> =
        combine(enrolled, completed) { enrolledMap, completedMap ->
            plans.map { plan ->
                val days = planDaysSeed[plan.id].orEmpty()
                val totalReadings = days.sumOf { it.readings.size }.coerceAtLeast(plan.totalDays)
                val doneSet = completedMap[plan.id].orEmpty()
                val doneReadings = doneSet.size
                val doneDays = days.count { d ->
                    d.readings.indices.all { idx -> (d.dayNumber to idx) in doneSet }
                }
                val enrollment = enrolledMap[plan.id]
                val pct = ((doneReadings * 100.0) / totalReadings).toInt().coerceIn(0, 100)
                AibPlanProgressSummary(
                    plan = plan,
                    isEnrolled = enrollment != null,
                    currentDay = enrollment?.first ?: 1,
                    completedDaysCount = doneDays,
                    completedReadingsCount = doneReadings,
                    totalReadingsCount = totalReadings,
                    progressPercent = pct,
                    enrolledAtEpochMs = enrollment?.second,
                )
            }
        }

    override fun observePlanDays(planId: String): Flow<List<AibReadingPlanDay>> =
        completed.map { completedMap ->
            val done = completedMap[planId].orEmpty()
            planDaysSeed[planId].orEmpty().map { day ->
                val indices = day.readings.indices.filter { idx -> (day.dayNumber to idx) in done }.toSet()
                day.copy(completedReadingIndices = indices)
            }
        }

    override suspend fun enroll(planId: String) {
        enrolled.update { map ->
            if (planId in map) map else map + (planId to (1 to System.currentTimeMillis()))
        }
    }

    override suspend fun setCurrentDay(planId: String, dayNumber: Int) {
        enrolled.update { map ->
            val existing = map[planId]
            map + (planId to (dayNumber.coerceAtLeast(1) to (existing?.second ?: System.currentTimeMillis())))
        }
    }

    override suspend fun setReadingCompleted(
        planId: String,
        dayNumber: Int,
        readingIndex: Int,
        completed: Boolean,
    ) {
        if (completed) {
            enroll(planId)
        }
        this.completed.update { map ->
            val current = map[planId].orEmpty()
            val updated = if (completed) current + (dayNumber to readingIndex) else current - (dayNumber to readingIndex)
            map + (planId to updated)
        }
    }

    override suspend fun toggleDayCompleted(planId: String, dayNumber: Int, completed: Boolean) {
        val day = planDaysSeed[planId].orEmpty().firstOrNull { it.dayNumber == dayNumber } ?: return
        if (completed) {
            enroll(planId)
        }
        this.completed.update { map ->
            val current = map[planId].orEmpty().toMutableSet()
            day.readings.indices.forEach { idx ->
                if (completed) current.add(dayNumber to idx) else current.remove(dayNumber to idx)
            }
            map + (planId to current)
        }
    }

    override suspend fun resetPlan(planId: String) {
        completed.update { it - planId }
        enrolled.update { it - planId }
    }
}
