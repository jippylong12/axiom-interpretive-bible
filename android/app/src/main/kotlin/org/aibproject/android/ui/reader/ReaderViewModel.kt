package org.aibproject.android.ui.reader

import androidx.compose.runtime.Immutable
import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelProvider
import androidx.lifecycle.viewModelScope
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.drop
import kotlinx.coroutines.flow.flatMapLatest
import kotlinx.coroutines.flow.flow
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import org.aibproject.android.domain.AnnotationRepository
import org.aibproject.android.domain.ReaderPrefsRepository
import org.aibproject.android.domain.ReadingPlanRepository
import org.aibproject.android.domain.ScriptureRepository
import org.aibproject.android.model.AibBook
import org.aibproject.android.model.AibBookmark
import org.aibproject.android.model.AibChapterPayload
import org.aibproject.android.model.AibEdition
import org.aibproject.android.model.AibHighlight
import org.aibproject.android.model.AibPlanReadingRef
import org.aibproject.android.model.AibVerse
import org.aibproject.android.model.HighlightColor
import org.aibproject.android.model.MAIN_EDITION_SLUG
import org.aibproject.android.model.ReaderLineSpacing
import org.aibproject.android.model.ReaderPreferences
import org.aibproject.android.model.ThemeMode
import org.aibproject.android.model.VerseHighlightSpanRequest
import org.aibproject.android.model.formatCleanMultiVerseCitation
import org.aibproject.android.model.formatCleanSelectedTextCitation

@Immutable
data class ActivePlanContext(
    val planId: String,
    val planTitle: String,
    val dayNumber: Int,
    val dayLabel: String,
    val readingIndex: Int,
    val readingRef: AibPlanReadingRef,
    val isCompleted: Boolean = false,
)

@Immutable
data class ReaderUiState(
    val preferences: ReaderPreferences = ReaderPreferences(),
    val editions: List<AibEdition> = emptyList(),
    val editionBookCounts: Map<String, Int> = emptyMap(),
    val books: List<AibBook> = emptyList(),
    val currentPayload: AibChapterPayload? = null,
    val bookmarksByVerse: Map<Int, AibBookmark> = emptyMap(),
    val highlightsByVerse: Map<Int, List<AibHighlight>> = emptyMap(),
    val activePlanContext: ActivePlanContext? = null,
    val scrollToVerse: Int? = null,
    val isSelectionMode: Boolean = false,
    val selectedVerses: Set<Int> = emptySet(),
    val textSelection: TextRangeSelection? = null,
    val isLoading: Boolean = true,
) {
    val isUnavailableInPreviewEdition: Boolean
        get() = currentPayload != null &&
            !currentPayload.isAvailableInEdition &&
            !currentPayload.edition.isMain

    val canGoPreviousChapter: Boolean
        get() {
            val payload = currentPayload ?: return false
            val firstBook = books.firstOrNull() ?: return false
            return !(payload.book.code == firstBook.code && payload.chapter <= 1)
        }

    val canGoNextChapter: Boolean
        get() {
            val payload = currentPayload ?: return false
            val lastBook = books.lastOrNull() ?: return false
            return !(payload.book.code == lastBook.code && payload.chapter >= lastBook.chapterCount)
        }

    /**
     * Formats currently selected verses into a clean multi-verse citation without license tag clutter.
     */
    fun formatSelectedVersesCitation(): String? {
        val payload = currentPayload ?: return null
        if (selectedVerses.isEmpty()) return null
        val verses = payload.verses.filter { it.verse in selectedVerses }
        if (verses.isEmpty()) return null
        return formatCleanMultiVerseCitation(
            bookName = payload.book.name,
            chapter = payload.chapter,
            verses = verses,
            editionShortCode = payload.edition.shortCode,
        )
    }

    /**
     * Extracts the exact selected text across one or more verses and formats a clean citation.
     */
    fun formatSelectedTextCitation(): String? {
        val payload = currentPayload ?: return null
        val sel = textSelection?.takeIf { !it.isEmpty } ?: return null
        val start = sel.start
        val end = sel.end
        val versesInRange = payload.verses
            .filter { it.verse in start.verse..end.verse }
            .sortedBy { it.verse }
        if (versesInRange.isEmpty()) return null

        val parts = versesInRange.mapNotNull { v ->
            val s = if (v.verse == start.verse) start.charOffset.coerceIn(0, v.text.length) else 0
            val e = if (v.verse == end.verse) end.charOffset.coerceIn(0, v.text.length) else v.text.length
            if (s < e) v.text.substring(s, e) else null
        }
        val combined = parts.joinToString(" ").trim()
        if (combined.isEmpty()) return null
        return formatCleanSelectedTextCitation(
            bookName = payload.book.name,
            chapter = payload.chapter,
            startVerse = versesInRange.first().verse,
            endVerse = versesInRange.last().verse,
            selectedText = combined,
            editionShortCode = payload.edition.shortCode,
        )
    }

    fun selectedTextRangeLabel(): String? {
        val payload = currentPayload ?: return null
        val sel = textSelection?.takeIf { !it.isEmpty } ?: return null
        val startV = sel.start.verse
        val endV = sel.end.verse
        return if (startV == endV) {
            "${payload.book.name} ${payload.chapter}:$startV"
        } else {
            "${payload.book.name} ${payload.chapter}:$startV\u2013$endV"
        }
    }

    fun selectedTextAnchorVerse(): AibVerse? {
        val payload = currentPayload ?: return null
        val sel = textSelection?.takeIf { !it.isEmpty } ?: return null
        return payload.verses.firstOrNull { it.verse == sel.start.verse }
    }
}

@OptIn(ExperimentalCoroutinesApi::class)
class ReaderViewModel(
    private val scriptureRepository: ScriptureRepository,
    private val annotationRepository: AnnotationRepository,
    private val readerPrefsRepository: ReaderPrefsRepository,
    private val readingPlanRepository: ReadingPlanRepository,
) : ViewModel() {

    private val _activePlanContext = MutableStateFlow<ActivePlanContext?>(null)
    private val _scrollToVerse = MutableStateFlow<Int?>(null)
    private val _isSelectionMode = MutableStateFlow(false)
    private val _selectedVerses = MutableStateFlow<Set<Int>>(emptySet())
    private val _textSelection = MutableStateFlow<TextRangeSelection?>(null)

    init {
        viewModelScope.launch {
            readerPrefsRepository.preferences
                .map { Triple(it.editionSlug, it.bookCode, it.chapter) }
                .distinctUntilChanged()
                .drop(1)
                .collect {
                    clearSelection()
                }
        }
    }

    private val editionsFlow: Flow<Pair<List<AibEdition>, Map<String, Int>>> = flow {
        val sortedEditions = scriptureRepository.getEditions()
            .sortedWith(compareByDescending<AibEdition> { it.isMain }.thenBy { it.sortOrder })
        val counts = sortedEditions.associate { edition ->
            val editionBooks = scriptureRepository.getBooks(edition.slug)
            edition.slug to editionBooks.count { it.translatedVerses > 0 }
        }
        emit(sortedEditions to counts)
    }

    private val resolvedPlanContextFlow: Flow<ActivePlanContext?> =
        _activePlanContext.flatMapLatest { ctx ->
            if (ctx == null) {
                flowOf(null)
            } else {
                readingPlanRepository.observePlanDays(ctx.planId).map { days ->
                    val day = days.firstOrNull { it.dayNumber == ctx.dayNumber }
                    val completed = day?.completedReadingIndices?.contains(ctx.readingIndex) ?: ctx.isCompleted
                    ctx.copy(isCompleted = completed)
                }
            }
        }

    private val chapterContentFlow: Flow<Triple<ReaderPreferences, List<AibBook>, AibChapterPayload?>> =
        readerPrefsRepository.preferences
            .map { prefs -> Triple(prefs.editionSlug, prefs.bookCode, prefs.chapter) }
            .distinctUntilChanged()
            .flatMapLatest { (editionSlug, bookCode, chapter) ->
                flow {
                    val books = scriptureRepository.getBooks(editionSlug)
                    val payload = scriptureRepository.getChapter(
                        editionSlug = editionSlug,
                        bookCode = bookCode,
                        chapter = chapter,
                    )
                    emit(books to payload)
                }
            }
            .combine(readerPrefsRepository.preferences) { (books, payload), prefs ->
                Triple(prefs, books, payload)
            }

    private val chapterAnnotationsFlow: Flow<Pair<Map<Int, AibBookmark>, Map<Int, List<AibHighlight>>>> =
        readerPrefsRepository.preferences
            .map { it.bookCode to it.chapter }
            .distinctUntilChanged()
            .flatMapLatest { (bookCode, chapter) ->
                combine(
                    annotationRepository.observeChapterBookmarks(bookCode, chapter),
                    annotationRepository.observeChapterHighlights(bookCode, chapter),
                ) { bookmarks, highlights ->
                    bookmarks.associateBy { it.verse } to highlights.groupBy { it.verse }
                }
            }

    private data class SelectionSlice(
        val scrollToVerse: Int?,
        val isSelectionMode: Boolean,
        val selectedVerses: Set<Int>,
        val textSelection: TextRangeSelection?,
    )

    val uiState: StateFlow<ReaderUiState> = combine(
        editionsFlow,
        chapterContentFlow,
        chapterAnnotationsFlow,
        resolvedPlanContextFlow,
        combine(_scrollToVerse, _isSelectionMode, _selectedVerses, _textSelection, ::SelectionSlice),
    ) { (editions, counts), (prefs, books, payload), (bookmarksByVerse, highlightsByVerse), planCtx, sel ->
        ReaderUiState(
            preferences = prefs,
            editions = editions,
            editionBookCounts = counts,
            books = books,
            currentPayload = payload,
            bookmarksByVerse = bookmarksByVerse,
            highlightsByVerse = highlightsByVerse,
            activePlanContext = planCtx,
            scrollToVerse = sel.scrollToVerse,
            isSelectionMode = sel.isSelectionMode,
            selectedVerses = sel.selectedVerses,
            textSelection = sel.textSelection,
            isLoading = false,
        )
    }.stateIn(
        scope = viewModelScope,
        started = SharingStarted.Eagerly,
        initialValue = ReaderUiState(),
    )

    fun selectEdition(slug: String) {
        clearSelection()
        viewModelScope.launch {
            readerPrefsRepository.setEdition(slug)
        }
    }

    fun switchToMainEdition() {
        selectEdition(MAIN_EDITION_SLUG)
    }

    fun openLocation(
        editionSlug: String? = null,
        bookCode: String,
        chapter: Int,
        scrollToVerse: Int? = null,
        planContext: ActivePlanContext? = null,
    ) {
        clearSelection()
        viewModelScope.launch {
            if (!editionSlug.isNullOrBlank()) {
                readerPrefsRepository.setEdition(editionSlug)
            }
            readerPrefsRepository.setLocation(bookCode, chapter.coerceAtLeast(1))
            _scrollToVerse.value = scrollToVerse
            _activePlanContext.value = planContext
        }
    }

    fun goPreviousChapter() {
        val state = uiState.value
        val currentBook = state.currentPayload?.book ?: return
        val currentChapter = state.currentPayload.chapter
        val target: Pair<String, Int>? = if (currentChapter > 1) {
            currentBook.code to (currentChapter - 1)
        } else {
            val currentIdx = state.books.indexOfFirst { it.code == currentBook.code }
            if (currentIdx > 0) {
                val prevBook = state.books[currentIdx - 1]
                prevBook.code to prevBook.chapterCount.coerceAtLeast(1)
            } else {
                null
            }
        }
        if (target != null) {
            navigateChapterRelative(target.first, target.second)
        }
    }

    fun goNextChapter() {
        val state = uiState.value
        val currentBook = state.currentPayload?.book ?: return
        val currentChapter = state.currentPayload.chapter
        val target: Pair<String, Int>? = if (currentChapter < currentBook.chapterCount) {
            currentBook.code to (currentChapter + 1)
        } else {
            val currentIdx = state.books.indexOfFirst { it.code == currentBook.code }
            if (currentIdx in 0 until state.books.lastIndex) {
                val nextBook = state.books[currentIdx + 1]
                nextBook.code to 1
            } else {
                null
            }
        }
        if (target != null) {
            navigateChapterRelative(target.first, target.second)
        }
    }

    private fun navigateChapterRelative(bookCode: String, chapter: Int) {
        clearSelection()
        viewModelScope.launch {
            readerPrefsRepository.setLocation(bookCode, chapter)
            _scrollToVerse.value = null
            val currentPlan = _activePlanContext.value
            if (currentPlan != null &&
                !(currentPlan.readingRef.bookCode == bookCode &&
                    chapter in currentPlan.readingRef.startChapter..currentPlan.readingRef.endChapter)
            ) {
                _activePlanContext.value = null
            }
        }
    }

    fun enterSelectionMode(initialVerse: Int? = null) {
        _isSelectionMode.value = true
        if (initialVerse != null) {
            _selectedVerses.update { it + initialVerse }
        }
    }

    fun toggleSelectionMode() {
        if (_isSelectionMode.value) {
            clearSelection()
        } else {
            _isSelectionMode.value = true
        }
    }

    fun toggleVerseSelection(verseNumber: Int) {
        _isSelectionMode.value = true
        _selectedVerses.update { current ->
            if (verseNumber in current) current - verseNumber else current + verseNumber
        }
    }

    fun clearSelection() {
        _isSelectionMode.value = false
        _selectedVerses.value = emptySet()
        _textSelection.value = null
    }

    fun startTextSelection(anchor: VerseCharPoint, focus: VerseCharPoint) {
        _isSelectionMode.value = false
        _selectedVerses.value = emptySet()
        val sel = TextRangeSelection(anchor = anchor, focus = focus)
        _textSelection.value = if (sel.isEmpty) null else sel
    }

    fun updateTextSelection(start: VerseCharPoint, end: VerseCharPoint) {
        val sel = TextRangeSelection(anchor = start, focus = end)
        if (!sel.isEmpty) {
            _textSelection.value = sel
        }
    }

    fun clearTextSelection() {
        _textSelection.value = null
    }

    fun applyHighlightToTextSelection(color: HighlightColor?) {
        val state = uiState.value
        val payload = state.currentPayload ?: return
        val sel = state.textSelection?.takeIf { !it.isEmpty } ?: return
        val start = sel.start
        val end = sel.end
        val requests = payload.verses
            .filter { it.verse in start.verse..end.verse }
            .sortedBy { it.verse }
            .mapNotNull { v ->
                val s = if (v.verse == start.verse) start.charOffset.coerceIn(0, v.text.length) else 0
                val e = if (v.verse == end.verse) end.charOffset.coerceIn(0, v.text.length) else v.text.length
                if (s < e) {
                    VerseHighlightSpanRequest(
                        verse = v.verse,
                        fullVerseText = v.text,
                        startChar = s,
                        endChar = e,
                    )
                } else {
                    null
                }
            }
        clearTextSelection()
        if (requests.isEmpty()) return
        viewModelScope.launch {
            annotationRepository.setHighlightSpans(
                editionSlug = payload.edition.slug,
                bookCode = payload.book.code,
                bookName = payload.book.name,
                chapter = payload.chapter,
                verseSpans = requests,
                color = color,
            )
        }
    }

    fun applyHighlightToSelection(color: HighlightColor) {
        val state = uiState.value
        val payload = state.currentPayload ?: return
        val selected = state.selectedVerses.sorted()
        if (selected.isEmpty()) return
        val snapshots = payload.verses
            .filter { it.verse in state.selectedVerses }
            .associate { it.verse to it.text }
        clearSelection()
        viewModelScope.launch {
            annotationRepository.setHighlights(
                editionSlug = payload.edition.slug,
                bookCode = payload.book.code,
                chapter = payload.chapter,
                verses = selected,
                color = color,
                bookName = payload.book.name,
                verseTextSnapshots = snapshots,
            )
        }
    }

    fun clearHighlightsFromSelection() {
        val state = uiState.value
        val payload = state.currentPayload ?: return
        val selected = state.selectedVerses.sorted()
        if (selected.isEmpty()) return
        clearSelection()
        viewModelScope.launch {
            annotationRepository.removeHighlights(
                editionSlug = payload.edition.slug,
                bookCode = payload.book.code,
                chapter = payload.chapter,
                verses = selected,
            )
        }
    }

    fun setFontScale(scale: Float) {
        viewModelScope.launch {
            readerPrefsRepository.setFontScale(scale)
        }
    }

    fun toggleFlowingMode() {
        viewModelScope.launch {
            readerPrefsRepository.setFlowingMode(!uiState.value.preferences.flowingMode)
        }
    }

    fun setThemeMode(mode: ThemeMode) {
        viewModelScope.launch {
            readerPrefsRepository.setThemeMode(mode)
        }
    }

    fun setLineSpacing(spacing: ReaderLineSpacing) {
        viewModelScope.launch {
            readerPrefsRepository.setLineSpacing(spacing)
        }
    }

    fun setShowVerseNumbers(show: Boolean) {
        viewModelScope.launch {
            readerPrefsRepository.setShowVerseNumbers(show)
        }
    }

    fun setShowChapterHeadings(show: Boolean) {
        viewModelScope.launch {
            readerPrefsRepository.setShowChapterHeadings(show)
        }
    }

    fun markPlanChapterComplete() {
        val ctx = _activePlanContext.value ?: return
        viewModelScope.launch {
            readingPlanRepository.setReadingCompleted(
                planId = ctx.planId,
                dayNumber = ctx.dayNumber,
                readingIndex = ctx.readingIndex,
                completed = true,
            )
        }
    }

    fun consumeScrollToVerse() {
        _scrollToVerse.value = null
    }

    companion object {
        fun factory(
            scriptureRepository: ScriptureRepository,
            annotationRepository: AnnotationRepository,
            readerPrefsRepository: ReaderPrefsRepository,
            readingPlanRepository: ReadingPlanRepository,
        ): ViewModelProvider.Factory = object : ViewModelProvider.Factory {
            @Suppress("UNCHECKED_CAST")
            override fun <T : ViewModel> create(modelClass: Class<T>): T {
                require(modelClass.isAssignableFrom(ReaderViewModel::class.java))
                return ReaderViewModel(
                    scriptureRepository = scriptureRepository,
                    annotationRepository = annotationRepository,
                    readerPrefsRepository = readerPrefsRepository,
                    readingPlanRepository = readingPlanRepository,
                ) as T
            }
        }
    }
}
