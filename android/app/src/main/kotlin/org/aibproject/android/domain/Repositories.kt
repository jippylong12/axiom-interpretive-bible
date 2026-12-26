package org.aibproject.android.domain

import kotlinx.coroutines.flow.Flow
import org.aibproject.android.model.AibBook
import org.aibproject.android.model.AibBookmark
import org.aibproject.android.model.AibChapterPayload
import org.aibproject.android.model.AibEdition
import org.aibproject.android.model.AibHighlight
import org.aibproject.android.model.AibPlanProgressSummary
import org.aibproject.android.model.AibReadingPlanDay
import org.aibproject.android.model.AibSearchHit
import org.aibproject.android.model.HighlightColor
import org.aibproject.android.model.MAIN_EDITION_SLUG
import org.aibproject.android.model.ReaderLineSpacing
import org.aibproject.android.model.ReaderPreferences
import org.aibproject.android.model.ThemeMode
import org.aibproject.android.model.VerseHighlightSpanRequest

interface ScriptureRepository {
    suspend fun getEditions(): List<AibEdition>
    suspend fun getEdition(slug: String): AibEdition?
    suspend fun getBooks(editionSlug: String = MAIN_EDITION_SLUG): List<AibBook>
    suspend fun getChapter(
        editionSlug: String,
        bookCode: String,
        chapter: Int,
    ): AibChapterPayload?
}

interface SearchRepository {
    suspend fun search(
        query: String,
        editionSlug: String = MAIN_EDITION_SLUG,
        testament: String? = null,
        bookCode: String? = null,
        limit: Int = 100,
    ): List<AibSearchHit>
}

interface AnnotationRepository {
    val bookmarks: Flow<List<AibBookmark>>
    val highlights: Flow<List<AibHighlight>>

    fun observeChapterBookmarks(bookCode: String, chapter: Int): Flow<List<AibBookmark>>
    fun observeChapterHighlights(bookCode: String, chapter: Int): Flow<List<AibHighlight>>

    suspend fun saveBookmark(
        bookCode: String,
        bookName: String,
        chapter: Int,
        verse: Int,
        editionSlug: String,
        verseTextSnapshot: String,
        note: String? = null,
    ): AibBookmark

    suspend fun restoreBookmark(bookmark: AibBookmark): AibBookmark
    suspend fun removeBookmark(bookCode: String, chapter: Int, verse: Int)
    suspend fun removeBookmarkById(id: Long)

    suspend fun setHighlight(
        bookCode: String,
        bookName: String,
        chapter: Int,
        verse: Int,
        editionSlug: String,
        verseTextSnapshot: String,
        color: HighlightColor,
    ): AibHighlight

    suspend fun removeHighlight(bookCode: String, chapter: Int, verse: Int)
    suspend fun removeHighlightById(id: Long)
    suspend fun restoreHighlight(highlight: AibHighlight): AibHighlight

    suspend fun setHighlightSpans(
        editionSlug: String,
        bookCode: String,
        bookName: String,
        chapter: Int,
        verseSpans: List<VerseHighlightSpanRequest>,
        color: HighlightColor?,
    )

    suspend fun setHighlights(
        editionSlug: String,
        bookCode: String,
        chapter: Int,
        verses: List<Int>,
        color: HighlightColor,
        bookName: String = bookCode,
        verseTextSnapshots: Map<Int, String> = emptyMap(),
    )

    suspend fun removeHighlights(
        editionSlug: String,
        bookCode: String,
        chapter: Int,
        verses: List<Int>,
    )
}

interface ReaderPrefsRepository {
    val preferences: Flow<ReaderPreferences>

    suspend fun setEdition(editionSlug: String)
    suspend fun setLocation(bookCode: String, chapter: Int)
    suspend fun setFontScale(fontScale: Float)
    suspend fun setFlowingMode(flowing: Boolean)
    suspend fun setThemeMode(themeMode: ThemeMode)
    suspend fun setLineSpacing(spacing: ReaderLineSpacing)
    suspend fun setShowVerseNumbers(show: Boolean)
    suspend fun setShowChapterHeadings(show: Boolean)
    suspend fun setHasCompletedOnboarding(completed: Boolean)
}

interface ReadingPlanRepository {
    fun observePlanSummaries(): Flow<List<AibPlanProgressSummary>>
    fun observePlanDays(planId: String): Flow<List<AibReadingPlanDay>>

    suspend fun enroll(planId: String)
    suspend fun setCurrentDay(planId: String, dayNumber: Int)
    suspend fun setReadingCompleted(
        planId: String,
        dayNumber: Int,
        readingIndex: Int,
        completed: Boolean,
    )

    suspend fun toggleDayCompleted(planId: String, dayNumber: Int, completed: Boolean)
    suspend fun resetPlan(planId: String)
}
