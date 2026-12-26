package org.aibproject.android.ui.search

import androidx.compose.runtime.Immutable
import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelProvider
import androidx.lifecycle.viewModelScope
import kotlinx.coroutines.FlowPreview
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.debounce
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import org.aibproject.android.domain.FakeReaderPrefsRepository
import org.aibproject.android.domain.ReaderPrefsRepository
import org.aibproject.android.domain.ScriptureRepository
import org.aibproject.android.domain.SearchRepository
import org.aibproject.android.model.AibSearchHit
import org.aibproject.android.model.MAIN_EDITION_CODE
import org.aibproject.android.model.MAIN_EDITION_SLUG

enum class SearchTestamentFilter(
    val label: String,
    val testamentCode: String?,
) {
    ALL("All", null),
    OLD_TESTAMENT("Old Testament", "OT"),
    NEW_TESTAMENT("New Testament", "NT"),
}

@Immutable
data class SearchUiState(
    val query: String = "",
    val editionSlug: String = MAIN_EDITION_SLUG,
    val editionShortCode: String = MAIN_EDITION_CODE,
    val testamentFilter: SearchTestamentFilter = SearchTestamentFilter.ALL,
    val hits: List<AibSearchHit> = emptyList(),
    val isSearching: Boolean = false,
) {
    val isInitialPrompt: Boolean
        get() = query.isBlank()

    val resultCount: Int
        get() = hits.size

    val hasActiveFilters: Boolean
        get() = testamentFilter != SearchTestamentFilter.ALL

    val isEmptyResult: Boolean
        get() = !isInitialPrompt && !isSearching && hits.isEmpty()
}

private data class SearchCriteria(
    val query: String,
    val testamentFilter: SearchTestamentFilter,
    val editionSlug: String,
)

/**
 * ViewModel for offline FTS4 Scripture search with All / OT / NT testament filtering.
 */
@OptIn(FlowPreview::class)
class SearchViewModel(
    private val searchRepository: SearchRepository,
    private val readerPrefsRepository: ReaderPrefsRepository = FakeReaderPrefsRepository(),
    private val scriptureRepository: ScriptureRepository? = null,
    private val debounceMs: Long = 150L,
) : ViewModel() {

    private val queryFlow = MutableStateFlow("")
    private val filterFlow = MutableStateFlow(SearchTestamentFilter.ALL)
    private val submitNonceFlow = MutableStateFlow(0L)

    private val _uiState = MutableStateFlow(SearchUiState())
    val uiState: StateFlow<SearchUiState> = _uiState.asStateFlow()

    init {
        val editionFlow = readerPrefsRepository.preferences
            .map { it.editionSlug }
            .distinctUntilChanged()

        val debouncedQueryFlow = if (debounceMs > 0L) {
            queryFlow.debounce { q -> if (q.isBlank()) 0L else debounceMs }
        } else {
            queryFlow
        }

        viewModelScope.launch {
            editionFlow.collectLatest { slug ->
                val shortCode = resolveEditionShortCode(slug)
                _uiState.update { state ->
                    state.copy(
                        editionSlug = slug,
                        editionShortCode = shortCode,
                    )
                }
            }
        }

        viewModelScope.launch {
            combine(
                debouncedQueryFlow,
                filterFlow,
                editionFlow,
                submitNonceFlow,
            ) { query, filter, editionSlug, _ ->
                SearchCriteria(
                    query = query,
                    testamentFilter = filter,
                    editionSlug = editionSlug,
                )
            }.collectLatest { criteria ->
                if (criteria.query.isBlank()) {
                    _uiState.update { state ->
                        state.copy(
                            hits = emptyList(),
                            isSearching = false,
                        )
                    }
                    return@collectLatest
                }

                _uiState.update { it.copy(isSearching = true) }
                val hits = searchRepository.search(
                    query = criteria.query,
                    editionSlug = criteria.editionSlug,
                    testament = criteria.testamentFilter.testamentCode,
                )
                _uiState.update { state ->
                    state.copy(
                        hits = hits,
                        isSearching = false,
                    )
                }
            }
        }
    }

    fun onQueryChange(newQuery: String) {
        queryFlow.value = newQuery
        _uiState.update { state ->
            if (newQuery.isBlank()) {
                state.copy(
                    query = newQuery,
                    hits = emptyList(),
                    isSearching = false,
                )
            } else {
                state.copy(query = newQuery)
            }
        }
    }

    fun onTestamentFilterChange(filter: SearchTestamentFilter) {
        filterFlow.value = filter
        _uiState.update { it.copy(testamentFilter = filter) }
    }

    fun submitSearch() {
        submitNonceFlow.update { it + 1L }
    }

    /**
     * Resets active filters back to [SearchTestamentFilter.ALL] while preserving the query.
     */
    fun clearFilters() {
        onTestamentFilterChange(SearchTestamentFilter.ALL)
    }

    /**
     * Clears the search query back to the initial prompt state.
     */
    fun clearQuery() {
        onQueryChange("")
    }

    private suspend fun resolveEditionShortCode(editionSlug: String): String {
        val loaded = scriptureRepository?.getEdition(editionSlug)?.shortCode
        if (!loaded.isNullOrBlank()) return loaded
        return if (editionSlug == MAIN_EDITION_SLUG) MAIN_EDITION_CODE else editionSlug.uppercase()
    }

    companion object {
        fun factory(
            searchRepository: SearchRepository,
            readerPrefsRepository: ReaderPrefsRepository,
            scriptureRepository: ScriptureRepository,
        ): ViewModelProvider.Factory = object : ViewModelProvider.Factory {
            @Suppress("UNCHECKED_CAST")
            override fun <T : ViewModel> create(modelClass: Class<T>): T {
                return SearchViewModel(
                    searchRepository = searchRepository,
                    readerPrefsRepository = readerPrefsRepository,
                    scriptureRepository = scriptureRepository,
                ) as T
            }
        }
    }
}
