package org.aibproject.android.model

import androidx.compose.runtime.Immutable
import kotlinx.serialization.Serializable

const val MAIN_EDITION_SLUG = "clear-modern"
const val MAIN_EDITION_CODE = "AIBM"
const val MAX_BOOKMARK_NOTE_LENGTH: Int = 4_000
const val MIN_READER_FONT_SCALE = 0.75f
const val MAX_READER_FONT_SCALE = 1.80f
const val DEFAULT_READER_FONT_SCALE = 1.0f

@Immutable
data class AibEdition(
    val slug: String,
    val shortCode: String,
    val displayName: String,
    val traditionFamily: String,
    val tagline: String,
    val creedSummary: String,
    val isMain: Boolean,
    val sortOrder: Int,
)

@Immutable
data class AibBook(
    val bookNumber: Int,
    val code: String,
    val name: String,
    val testament: String,
    val chapterCount: Int,
    val translatedChapters: Int,
    val translatedVerses: Int,
    val isComplete: Boolean,
)

@Immutable
data class AibVerse(
    val id: Long,
    val editionSlug: String,
    val bookNumber: Int,
    val bookCode: String,
    val chapter: Int,
    val verse: Int,
    val text: String,
)

@Immutable
data class AibBracketFootnote(
    val bookCode: String,
    val chapter: Int,
    val verseStart: Int,
    val verseEnd: Int,
    val footnoteText: String,
)

@Immutable
data class AibChapterPayload(
    val edition: AibEdition,
    val book: AibBook,
    val chapter: Int,
    val verses: List<AibVerse>,
    val bracketedPericopes: List<AibBracketFootnote>,
    val isAvailableInEdition: Boolean,
)

@Immutable
data class AibSearchHit(
    val verseId: Long,
    val editionSlug: String,
    val bookNumber: Int,
    val bookCode: String,
    val bookName: String,
    val testament: String,
    val chapter: Int,
    val verse: Int,
    val text: String,
    val snippet: String,
)

enum class HighlightColor(val key: String, val label: String) {
    GOLD("gold", "Gold"),
    TERRACOTTA("terracotta", "Terracotta"),
    SAGE("sage", "Sage"),
    INDIGO("indigo", "Indigo"),
    ;

    companion object {
        fun fromKey(key: String?): HighlightColor =
            entries.firstOrNull { it.key.equals(key, ignoreCase = true) } ?: GOLD
    }
}

@Immutable
data class AibBookmark(
    val id: Long = 0L,
    val bookCode: String,
    val bookName: String,
    val chapter: Int,
    val verse: Int,
    val editionSlug: String,
    val verseTextSnapshot: String,
    val note: String? = null,
    val createdAtEpochMs: Long,
    val updatedAtEpochMs: Long,
)

@Immutable
data class AibHighlight(
    val id: Long = 0L,
    val bookCode: String,
    val bookName: String,
    val chapter: Int,
    val verse: Int,
    val editionSlug: String,
    val verseTextSnapshot: String,
    val color: HighlightColor,
    val startChar: Int? = null,
    val endChar: Int? = null,
    val createdAtEpochMs: Long,
    val updatedAtEpochMs: Long,
) {
    val isWholeVerse: Boolean
        get() = startChar == null || endChar == null
}

@Immutable
data class HighlightSpan(
    val start: Int,
    val end: Int,
    val color: HighlightColor,
)

@Immutable
data class VerseHighlightSpanRequest(
    val verse: Int,
    val fullVerseText: String,
    val startChar: Int,
    val endChar: Int,
)

/**
 * Applies [color] (or clears when `null`) to `[rangeStart, rangeEnd)` within a verse of length
 * [textLength], splitting/trimming overlapping spans and coalescing adjacent spans of equal color.
 */
fun mergeVerseHighlightSpans(
    existing: List<HighlightSpan>,
    rangeStart: Int,
    rangeEnd: Int,
    color: HighlightColor?,
    textLength: Int,
): List<HighlightSpan> {
    if (textLength <= 0) return emptyList()
    val clampedStart = rangeStart.coerceIn(0, textLength)
    val clampedEnd = rangeEnd.coerceIn(0, textLength)
    if (clampedStart >= clampedEnd) return existing

    val remaining = mutableListOf<HighlightSpan>()
    for (span in existing) {
        val s = span.start.coerceIn(0, textLength)
        val e = span.end.coerceIn(0, textLength)
        if (s >= e) continue
        if (e <= clampedStart || s >= clampedEnd) {
            remaining += HighlightSpan(s, e, span.color)
        } else {
            if (s < clampedStart) {
                remaining += HighlightSpan(s, clampedStart, span.color)
            }
            if (e > clampedEnd) {
                remaining += HighlightSpan(clampedEnd, e, span.color)
            }
        }
    }

    if (color != null) {
        remaining += HighlightSpan(clampedStart, clampedEnd, color)
    }

    if (remaining.isEmpty()) return emptyList()
    remaining.sortBy { it.start }

    val merged = mutableListOf<HighlightSpan>()
    for (span in remaining) {
        val last = merged.lastOrNull()
        if (last != null && last.color == span.color && last.end >= span.start) {
            merged[merged.lastIndex] = last.copy(end = maxOf(last.end, span.end))
        } else {
            merged += span
        }
    }
    return merged
}

@Immutable
data class AibReadingPlan(
    val id: String,
    val title: String,
    val subtitle: String,
    val totalDays: Int,
    val sortOrder: Int,
)

@Immutable
@Serializable
data class AibPlanReadingRef(
    val bookCode: String,
    val startChapter: Int,
    val endChapter: Int,
)

@Immutable
data class AibReadingPlanDay(
    val planId: String,
    val dayNumber: Int,
    val label: String,
    val readings: List<AibPlanReadingRef>,
    val completedReadingIndices: Set<Int> = emptySet(),
) {
    val isDayCompleted: Boolean
        get() = readings.isNotEmpty() && completedReadingIndices.size >= readings.size
}

@Immutable
data class AibPlanProgressSummary(
    val plan: AibReadingPlan,
    val isEnrolled: Boolean,
    val currentDay: Int,
    val completedDaysCount: Int,
    val completedReadingsCount: Int,
    val totalReadingsCount: Int,
    val progressPercent: Int,
    val enrolledAtEpochMs: Long? = null,
)

enum class ThemeMode(val key: String) {
    SYSTEM("system"),
    LIGHT("light"),
    DARK("dark"),
    ;

    companion object {
        fun fromKey(key: String?): ThemeMode =
            entries.firstOrNull { it.key.equals(key, ignoreCase = true) } ?: SYSTEM
    }
}

enum class ReaderLineSpacing(
    val label: String,
    val multiplier: Float,
) {
    COMPACT("Compact", 1.32f),
    STANDARD("Standard", 1.52f),
    RELAXED("Relaxed", 1.72f),
    GENEROUS("Generous", 1.95f),
    ;

    val storageKey: String
        get() = name.lowercase()

    companion object {
        fun fromStorageKey(key: String?): ReaderLineSpacing =
            entries.firstOrNull {
                it.storageKey.equals(key, ignoreCase = true) ||
                    it.name.equals(key, ignoreCase = true)
            } ?: STANDARD
    }
}

@Immutable
data class ReaderPreferences(
    val editionSlug: String = MAIN_EDITION_SLUG,
    val bookCode: String = "JHN",
    val chapter: Int = 1,
    val fontScale: Float = DEFAULT_READER_FONT_SCALE,
    val flowingMode: Boolean = false,
    val themeMode: ThemeMode = ThemeMode.SYSTEM,
    val lineSpacing: ReaderLineSpacing = ReaderLineSpacing.STANDARD,
    val showVerseNumbers: Boolean = true,
    val showChapterHeadings: Boolean = true,
    val hasCompletedOnboarding: Boolean = false,
)

/**
 * Shared filter predicate for matching bookmarks and highlights by reference, verse text, or note.
 */
fun matchesAnnotationQuery(
    query: String,
    bookCode: String,
    bookName: String,
    chapter: Int,
    verse: Int,
    verseText: String,
    note: String? = null,
): Boolean {
    val referenceByName = "$bookName $chapter:$verse"
    val referenceByCode = "$bookCode $chapter:$verse"
    return bookName.contains(query, ignoreCase = true) ||
        bookCode.contains(query, ignoreCase = true) ||
        referenceByName.contains(query, ignoreCase = true) ||
        referenceByCode.contains(query, ignoreCase = true) ||
        verseText.contains(query, ignoreCase = true) ||
        (note?.contains(query, ignoreCase = true) == true)
}

/**
 * Formats a single verse citation for clipboard sharing without license tag clutter.
 */
fun formatCleanVerseCitation(
    bookName: String,
    chapter: Int,
    verse: Int,
    text: String,
    editionShortCode: String,
): String = "${text.trim()}\n\u2014 $bookName $chapter:$verse ($editionShortCode)"

/**
 * Formats one or more verses from a chapter into a clean citation with compressed verse ranges.
 */
fun formatCleanMultiVerseCitation(
    bookName: String,
    chapter: Int,
    verses: List<AibVerse>,
    editionShortCode: String,
): String {
    if (verses.isEmpty()) return ""
    val sorted = verses.distinctBy { it.verse }.sortedBy { it.verse }
    if (sorted.size == 1) {
        val single = sorted.first()
        return formatCleanVerseCitation(
            bookName = bookName,
            chapter = chapter,
            verse = single.verse,
            text = single.text,
            editionShortCode = editionShortCode,
        )
    }
    val joinedText = sorted.joinToString(" ") { it.text.trim() }
    val verseRange = formatVerseNumberRanges(sorted.map { it.verse })
    return "$joinedText\n\u2014 $bookName $chapter:$verseRange ($editionShortCode)"
}

/**
 * Formats an arbitrary selected Scripture text span (single-verse or multi-verse) with a clean citation.
 */
fun formatCleanSelectedTextCitation(
    bookName: String,
    chapter: Int,
    startVerse: Int,
    endVerse: Int,
    selectedText: String,
    editionShortCode: String,
): String {
    val trimmed = selectedText.trim()
    if (trimmed.isEmpty()) return ""
    val range = if (startVerse == endVerse) "$startVerse" else "$startVerse\u2013$endVerse"
    return "$trimmed\n\u2014 $bookName $chapter:$range ($editionShortCode)"
}

private fun formatVerseNumberRanges(verseNumbers: List<Int>): String {
    if (verseNumbers.isEmpty()) return ""
    val sorted = verseNumbers.distinct().sorted()
    val parts = mutableListOf<String>()
    var runStart = sorted.first()
    var runEnd = runStart
    for (index in 1 until sorted.size) {
        val current = sorted[index]
        if (current == runEnd + 1) {
            runEnd = current
        } else {
            parts += if (runStart == runEnd) "$runStart" else "$runStart\u2013$runEnd"
            runStart = current
            runEnd = current
        }
    }
    parts += if (runStart == runEnd) "$runStart" else "$runStart\u2013$runEnd"
    return parts.joinToString(", ")
}

/**
 * Returns the first incomplete day number in a reading plan schedule, or the final day if all are complete.
 */
fun List<AibReadingPlanDay>.nextIncompleteDayNumber(): Int =
    if (isEmpty()) 1 else firstOrNull { !it.isDayCompleted }?.dayNumber ?: last().dayNumber
