package org.aibproject.android.ui.verseactions

import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import org.aibproject.android.domain.AnnotationRepository
import org.aibproject.android.domain.ScriptureRepository
import org.aibproject.android.model.AibVerse
import org.aibproject.android.model.HighlightColor
import org.aibproject.android.model.MAIN_EDITION_CODE
import org.aibproject.android.model.MAIN_EDITION_SLUG
import org.aibproject.android.model.MAX_BOOKMARK_NOTE_LENGTH

@Immutable
data class VerseActionUiState(
    val activeVerse: AibVerse? = null,
    val bookName: String = "",
    val editionShortCode: String = "",
    val activeHighlight: HighlightColor? = null,
    val isBookmarked: Boolean = false,
    val savedNote: String? = null,
    val noteDraft: String = "",
    val copiedFeedback: Boolean = false,
) {
    val isSheetOpen: Boolean
        get() = activeVerse != null

    val headerTitle: String
        get() {
            val verse = activeVerse ?: return ""
            val resolvedBook = bookName.ifBlank { verse.bookCode }
            val resolvedCode = editionShortCode.ifBlank {
                if (verse.editionSlug == MAIN_EDITION_SLUG) MAIN_EDITION_CODE else verse.editionSlug.uppercase()
            }
            return "$resolvedBook ${verse.chapter}:${verse.verse} · $resolvedCode"
        }

    val noteCharCount: Int
        get() = noteDraft.length

    val maxNoteLength: Int
        get() = MAX_BOOKMARK_NOTE_LENGTH

    val hasHighlight: Boolean
        get() = activeHighlight != null
}

/**
 * Formats an offline CC0 verse citation for clipboard copy.
 */
fun formatCc0VerseCitation(
    verseText: String,
    bookName: String,
    chapter: Int,
    verse: Int,
    editionShortCode: String,
): String = "\"$verseText\" — $bookName $chapter:$verse ($editionShortCode, CC0)"

/**
 * State holder for the contextual Verse Action bottom sheet (highlight, bookmark/note, CC0 copy).
 */
class VerseActionStateHolder(
    private val annotationRepository: AnnotationRepository,
    private val scriptureRepository: ScriptureRepository? = null,
    private val scope: CoroutineScope,
) {
    private val _uiState = MutableStateFlow(VerseActionUiState())
    val uiState: StateFlow<VerseActionUiState> = _uiState.asStateFlow()

    private var observationJob: Job? = null
    private var noteEditedLocally: Boolean = false

    fun open(
        verse: AibVerse,
        bookName: String? = null,
        editionShortCode: String? = null,
    ) {
        observationJob?.cancel()
        noteEditedLocally = false

        val initialBookName = bookName?.takeIf { it.isNotBlank() } ?: verse.bookCode
        val initialEditionCode = editionShortCode?.takeIf { it.isNotBlank() }
            ?: defaultEditionCode(verse.editionSlug)

        _uiState.value = VerseActionUiState(
            activeVerse = verse,
            bookName = initialBookName,
            editionShortCode = initialEditionCode,
        )

        observationJob = scope.launch {
            if (bookName.isNullOrBlank() || editionShortCode.isNullOrBlank()) {
                val (resolvedBook, resolvedCode) = resolveMetadata(
                    verse = verse,
                    fallbackBookName = initialBookName,
                    fallbackEditionCode = initialEditionCode,
                )
                _uiState.update { current ->
                    if (isSameVerse(current.activeVerse, verse)) {
                        current.copy(
                            bookName = resolvedBook,
                            editionShortCode = resolvedCode,
                        )
                    } else {
                        current
                    }
                }
            }

            combine(
                annotationRepository.observeChapterBookmarks(verse.bookCode, verse.chapter),
                annotationRepository.observeChapterHighlights(verse.bookCode, verse.chapter),
            ) { bookmarks, highlights ->
                val matchingBookmark = bookmarks.firstOrNull { it.verse == verse.verse }
                val matchingHighlight = highlights.firstOrNull { it.verse == verse.verse }
                matchingBookmark to matchingHighlight
            }.collect { (bookmark, highlight) ->
                _uiState.update { current ->
                    if (current.activeVerse == null) return@update current
                    current.copy(
                        activeHighlight = highlight?.color,
                        isBookmarked = bookmark != null,
                        savedNote = bookmark?.note,
                        noteDraft = if (noteEditedLocally) current.noteDraft else bookmark?.note.orEmpty(),
                    )
                }
            }
        }
    }

    fun dismiss() {
        observationJob?.cancel()
        observationJob = null
        noteEditedLocally = false
        _uiState.value = VerseActionUiState()
    }

    fun setHighlight(color: HighlightColor) {
        val state = _uiState.value
        val verse = state.activeVerse ?: return
        _uiState.update { it.copy(activeHighlight = color) }
        scope.launch {
            val (bookName, _) = resolveMetadata(
                verse = verse,
                fallbackBookName = state.bookName,
                fallbackEditionCode = state.editionShortCode,
            )
            annotationRepository.setHighlight(
                bookCode = verse.bookCode,
                bookName = bookName,
                chapter = verse.chapter,
                verse = verse.verse,
                editionSlug = verse.editionSlug,
                verseTextSnapshot = verse.text,
                color = color,
            )
        }
    }

    fun toggleHighlight(color: HighlightColor) {
        if (_uiState.value.activeHighlight == color) {
            clearHighlight()
        } else {
            setHighlight(color)
        }
    }

    fun clearHighlight() {
        val verse = _uiState.value.activeVerse ?: return
        _uiState.update { it.copy(activeHighlight = null) }
        scope.launch {
            annotationRepository.removeHighlight(
                bookCode = verse.bookCode,
                chapter = verse.chapter,
                verse = verse.verse,
            )
        }
    }

    fun onNoteDraftChange(rawNote: String) {
        noteEditedLocally = true
        val clamped = rawNote.take(MAX_BOOKMARK_NOTE_LENGTH)
        _uiState.update { it.copy(noteDraft = clamped) }
    }

    fun saveBookmark() {
        val state = _uiState.value
        val verse = state.activeVerse ?: return
        val noteToSave = state.noteDraft.take(MAX_BOOKMARK_NOTE_LENGTH)
        noteEditedLocally = false
        scope.launch {
            val (bookName, _) = resolveMetadata(
                verse = verse,
                fallbackBookName = state.bookName,
                fallbackEditionCode = state.editionShortCode,
            )
            val saved = annotationRepository.saveBookmark(
                bookCode = verse.bookCode,
                bookName = bookName,
                chapter = verse.chapter,
                verse = verse.verse,
                editionSlug = verse.editionSlug,
                verseTextSnapshot = verse.text,
                note = noteToSave,
            )
            _uiState.update { current ->
                if (!isSameVerse(current.activeVerse, verse)) return@update current
                current.copy(
                    isBookmarked = true,
                    savedNote = saved.note,
                    noteDraft = saved.note.orEmpty(),
                )
            }
        }
    }

    fun removeBookmark() {
        val verse = _uiState.value.activeVerse ?: return
        noteEditedLocally = false
        scope.launch {
            annotationRepository.removeBookmark(
                bookCode = verse.bookCode,
                chapter = verse.chapter,
                verse = verse.verse,
            )
            _uiState.update { current ->
                if (!isSameVerse(current.activeVerse, verse)) return@update current
                current.copy(
                    isBookmarked = false,
                    savedNote = null,
                    noteDraft = "",
                )
            }
        }
    }

    fun toggleBookmark() {
        if (_uiState.value.isBookmarked) {
            removeBookmark()
        } else {
            saveBookmark()
        }
    }

    fun formatCc0CopyText(): String {
        val state = _uiState.value
        val verse = state.activeVerse ?: return ""
        val bookName = state.bookName.ifBlank { verse.bookCode }
        val editionCode = state.editionShortCode.ifBlank { defaultEditionCode(verse.editionSlug) }
        return formatCc0VerseCitation(
            verseText = verse.text,
            bookName = bookName,
            chapter = verse.chapter,
            verse = verse.verse,
            editionShortCode = editionCode,
        )
    }

    fun onCopyToClipboard(copyAction: (String) -> Unit): String {
        val formatted = formatCc0CopyText()
        if (formatted.isNotEmpty()) {
            copyAction(formatted)
            _uiState.update { it.copy(copiedFeedback = true) }
        }
        return formatted
    }

    private suspend fun resolveMetadata(
        verse: AibVerse,
        fallbackBookName: String,
        fallbackEditionCode: String,
    ): Pair<String, String> {
        val resolvedBook = if (fallbackBookName != verse.bookCode && fallbackBookName.isNotBlank()) {
            fallbackBookName
        } else {
            scriptureRepository?.getBooks(verse.editionSlug)
                ?.firstOrNull { it.code == verse.bookCode }
                ?.name
                ?: verse.bookCode
        }
        val resolvedCode = if (fallbackEditionCode.isNotBlank() &&
            fallbackEditionCode != verse.editionSlug.uppercase()
        ) {
            fallbackEditionCode
        } else {
            scriptureRepository?.getEdition(verse.editionSlug)?.shortCode
                ?: defaultEditionCode(verse.editionSlug)
        }
        return resolvedBook to resolvedCode
    }

    private fun isSameVerse(current: AibVerse?, target: AibVerse): Boolean =
        current != null &&
            current.id == target.id &&
            current.bookCode == target.bookCode &&
            current.chapter == target.chapter &&
            current.verse == target.verse

    private fun defaultEditionCode(editionSlug: String): String =
        if (editionSlug == MAIN_EDITION_SLUG) MAIN_EDITION_CODE else editionSlug.uppercase()
}

@Composable
fun rememberVerseActionStateHolder(
    annotationRepository: AnnotationRepository,
    scriptureRepository: ScriptureRepository? = null,
): VerseActionStateHolder {
    val scope = rememberCoroutineScope()
    return remember(annotationRepository, scriptureRepository, scope) {
        VerseActionStateHolder(
            annotationRepository = annotationRepository,
            scriptureRepository = scriptureRepository,
            scope = scope,
        )
    }
}
