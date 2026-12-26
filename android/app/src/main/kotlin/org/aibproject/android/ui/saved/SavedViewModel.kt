package org.aibproject.android.ui.saved

import androidx.compose.runtime.Immutable
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch
import org.aibproject.android.domain.AnnotationRepository
import org.aibproject.android.domain.ScriptureRepository
import org.aibproject.android.model.AibBookmark
import org.aibproject.android.model.AibHighlight
import org.aibproject.android.model.HighlightColor

enum class SavedTab(val label: String) {
    BOOKMARKS("Bookmarks"),
    HIGHLIGHTS("Highlights"),
}

sealed interface LastDeletedAnnotation {
    data class Bookmark(val bookmark: AibBookmark) : LastDeletedAnnotation
    data class Highlight(val highlight: AibHighlight) : LastDeletedAnnotation
}

@Immutable
data class PendingSavedUndo(
    val eventId: Long,
    val deleted: LastDeletedAnnotation,
    val message: String,
)

@Immutable
data class SavedUiState(
    val selectedTab: SavedTab = SavedTab.BOOKMARKS,
    val searchQuery: String = "",
    val selectedColorFilter: HighlightColor? = null,
    val bookmarks: List<AibBookmark> = emptyList(),
    val highlights: List<AibHighlight> = emptyList(),
    val totalBookmarksCount: Int = 0,
    val totalHighlightsCount: Int = 0,
    val editionCodesBySlug: Map<String, String> = DEFAULT_EDITION_CODES,
    val pendingUndo: PendingSavedUndo? = null,
)

private data class SavedFilterState(
    val selectedTab: SavedTab,
    val searchQuery: String,
    val selectedColorFilter: HighlightColor?,
)

private data class SavedDataState(
    val bookmarks: List<AibBookmark>,
    val highlights: List<AibHighlight>,
    val editionCodesBySlug: Map<String, String>,
    val pendingUndo: PendingSavedUndo?,
)

private val DEFAULT_EDITION_CODES: Map<String, String> = mapOf(
    "anchor-literal" to "AIBL",
    "clear-modern" to "AIBM",
    "patristic-byzantine" to "AIBP",
    "catholic-literary" to "AIBC",
    "messianic-hebraic" to "AIBH",
    "plain-global" to "AIBG",
)

/**
 * Coordinates the segmented Saved Library screen (Bookmarks & Highlights) with live search,
 * highlight color filtering, deletion, and single-step Undo restoration.
 */
class SavedViewModel(
    private val annotationRepository: AnnotationRepository,
    private val scriptureRepository: ScriptureRepository? = null,
) : ViewModel() {

    private val selectedTab = MutableStateFlow(SavedTab.BOOKMARKS)
    private val searchQuery = MutableStateFlow("")
    private val selectedColorFilter = MutableStateFlow<HighlightColor?>(null)
    private val editionCodesBySlug = MutableStateFlow(DEFAULT_EDITION_CODES)
    private val pendingUndo = MutableStateFlow<PendingSavedUndo?>(null)
    private var undoSequence = 0L

    init {
        if (scriptureRepository != null) {
            viewModelScope.launch {
                val editions = runCatching { scriptureRepository.getEditions() }.getOrNull().orEmpty()
                if (editions.isNotEmpty()) {
                    editionCodesBySlug.value = DEFAULT_EDITION_CODES + editions.associate {
                        it.slug to it.shortCode
                    }
                }
            }
        }
    }

    private val filterFlow = combine(
        selectedTab,
        searchQuery,
        selectedColorFilter,
        ::SavedFilterState,
    )

    private val dataFlow = combine(
        annotationRepository.bookmarks,
        annotationRepository.highlights,
        editionCodesBySlug,
        pendingUndo,
        ::SavedDataState,
    )

    val uiState: StateFlow<SavedUiState> = combine(filterFlow, dataFlow) { filter, data ->
        val trimmed = filter.searchQuery.trim()
        val filteredBookmarks = if (trimmed.isEmpty()) {
            data.bookmarks
        } else {
            data.bookmarks.filter { item ->
                matchesSavedQuery(
                    query = trimmed,
                    bookCode = item.bookCode,
                    bookName = item.bookName,
                    chapter = item.chapter,
                    verse = item.verse,
                    verseText = item.verseTextSnapshot,
                    note = item.note,
                )
            }
        }
        val filteredHighlights = data.highlights.filter { item ->
            val colorMatches = filter.selectedColorFilter == null || item.color == filter.selectedColorFilter
            val queryMatches = trimmed.isEmpty() || matchesSavedQuery(
                query = trimmed,
                bookCode = item.bookCode,
                bookName = item.bookName,
                chapter = item.chapter,
                verse = item.verse,
                verseText = item.verseTextSnapshot,
                note = null,
            )
            colorMatches && queryMatches
        }

        SavedUiState(
            selectedTab = filter.selectedTab,
            searchQuery = filter.searchQuery,
            selectedColorFilter = filter.selectedColorFilter,
            bookmarks = filteredBookmarks,
            highlights = filteredHighlights,
            totalBookmarksCount = data.bookmarks.size,
            totalHighlightsCount = data.highlights.size,
            editionCodesBySlug = data.editionCodesBySlug,
            pendingUndo = data.pendingUndo,
        )
    }.stateIn(
        scope = viewModelScope,
        started = SharingStarted.Eagerly,
        initialValue = SavedUiState(),
    )

    fun selectTab(tab: SavedTab) {
        selectedTab.value = tab
    }

    fun updateSearchQuery(query: String) {
        searchQuery.value = query
    }

    fun selectColorFilter(color: HighlightColor?) {
        selectedColorFilter.value = color
    }

    fun toggleColorFilter(color: HighlightColor) {
        selectedColorFilter.value = if (selectedColorFilter.value == color) null else color
    }

    fun clearFilters() {
        searchQuery.value = ""
        selectedColorFilter.value = null
    }

    fun deleteBookmark(bookmark: AibBookmark) {
        undoSequence += 1L
        pendingUndo.value = PendingSavedUndo(
            eventId = undoSequence,
            deleted = LastDeletedAnnotation.Bookmark(bookmark),
            message = "Removed ${bookmark.bookName} ${bookmark.chapter}:${bookmark.verse}",
        )
        viewModelScope.launch {
            if (bookmark.id > 0L) {
                annotationRepository.removeBookmarkById(bookmark.id)
            } else {
                annotationRepository.removeBookmark(bookmark.bookCode, bookmark.chapter, bookmark.verse)
            }
        }
    }

    fun deleteHighlight(highlight: AibHighlight) {
        undoSequence += 1L
        pendingUndo.value = PendingSavedUndo(
            eventId = undoSequence,
            deleted = LastDeletedAnnotation.Highlight(highlight),
            message = "Removed ${highlight.bookName} ${highlight.chapter}:${highlight.verse} highlight",
        )
        viewModelScope.launch {
            annotationRepository.removeHighlight(highlight.bookCode, highlight.chapter, highlight.verse)
        }
    }

    fun undoLastDelete() {
        val pending = pendingUndo.value ?: return
        pendingUndo.value = null
        viewModelScope.launch {
            when (val item = pending.deleted) {
                is LastDeletedAnnotation.Bookmark -> {
                    annotationRepository.restoreBookmark(item.bookmark)
                }
                is LastDeletedAnnotation.Highlight -> {
                    val h = item.highlight
                    annotationRepository.setHighlight(
                        bookCode = h.bookCode,
                        bookName = h.bookName,
                        chapter = h.chapter,
                        verse = h.verse,
                        editionSlug = h.editionSlug,
                        verseTextSnapshot = h.verseTextSnapshot,
                        color = h.color,
                    )
                }
            }
        }
    }

    fun dismissUndo() {
        pendingUndo.value = null
    }

    private fun matchesSavedQuery(
        query: String,
        bookCode: String,
        bookName: String,
        chapter: Int,
        verse: Int,
        verseText: String,
        note: String?,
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
}
