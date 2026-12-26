package org.aibproject.android.ui.search

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.sizeIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.Clear
import androidx.compose.material.icons.filled.Search
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import org.aibproject.android.model.AibSearchHit
import org.aibproject.android.ui.theme.tabularFiguresStyle

private val ftsSnippetBracketRegex = Regex("(?<!\\[)\\[([^\\[\\]]+)\\](?!\\])")

@Composable
fun SearchScreen(
    viewModel: SearchViewModel,
    onHitClick: (AibSearchHit) -> Unit,
    modifier: Modifier = Modifier,
) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    SearchScreenContent(
        uiState = uiState,
        onQueryChange = viewModel::onQueryChange,
        onTestamentFilterChange = viewModel::onTestamentFilterChange,
        onSubmitSearch = viewModel::submitSearch,
        onClearQuery = viewModel::clearQuery,
        onClearFilters = viewModel::clearFilters,
        onHitClick = onHitClick,
        modifier = modifier,
    )
}

@Composable
fun SearchScreenContent(
    uiState: SearchUiState,
    onQueryChange: (String) -> Unit,
    onTestamentFilterChange: (SearchTestamentFilter) -> Unit,
    onSubmitSearch: () -> Unit,
    onClearQuery: () -> Unit,
    onClearFilters: () -> Unit,
    onHitClick: (AibSearchHit) -> Unit,
    modifier: Modifier = Modifier,
) {
    val focusManager = LocalFocusManager.current
    val filters = SearchTestamentFilter.entries

    Column(
        modifier = modifier
            .fillMaxSize()
            .background(MaterialTheme.colorScheme.background)
            .imePadding(),
    ) {
        Surface(
            color = MaterialTheme.colorScheme.surface,
            tonalElevation = 1.dp,
            modifier = Modifier.fillMaxWidth(),
        ) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 16.dp, vertical = 12.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(
                        text = "Search",
                        style = MaterialTheme.typography.headlineMedium,
                        color = MaterialTheme.colorScheme.onSurface,
                    )
                    Surface(
                        color = MaterialTheme.colorScheme.surfaceVariant,
                        shape = RoundedCornerShape(8.dp),
                    ) {
                        Text(
                            text = uiState.editionShortCode,
                            style = tabularFiguresStyle(MaterialTheme.typography.labelMedium),
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier.padding(horizontal = 10.dp, vertical = 4.dp),
                        )
                    }
                }

                OutlinedTextField(
                    value = uiState.query,
                    onValueChange = onQueryChange,
                    modifier = Modifier
                        .fillMaxWidth()
                        .heightIn(min = 56.dp)
                        .semantics { contentDescription = "Search Scripture input" },
                    singleLine = true,
                    placeholder = {
                        Text(
                            text = "Search words or \"exact phrase\"",
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    },
                    leadingIcon = {
                        Icon(
                            imageVector = Icons.Default.Search,
                            contentDescription = null,
                        )
                    },
                    trailingIcon = if (uiState.query.isNotEmpty()) {
                        {
                            IconButton(
                                onClick = onClearQuery,
                                modifier = Modifier.sizeIn(minWidth = 48.dp, minHeight = 48.dp),
                            ) {
                                Icon(
                                    imageVector = Icons.Default.Clear,
                                    contentDescription = "Clear search query",
                                )
                            }
                        }
                    } else {
                        null
                    },
                    keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
                    keyboardActions = KeyboardActions(
                        onSearch = {
                            onSubmitSearch()
                            focusManager.clearFocus()
                        },
                    ),
                )

                SingleChoiceSegmentedButtonRow(
                    modifier = Modifier
                        .fillMaxWidth()
                        .heightIn(min = 50.dp),
                ) {
                    filters.forEachIndexed { index, filter ->
                        SegmentedButton(
                            selected = uiState.testamentFilter == filter,
                            onClick = { onTestamentFilterChange(filter) },
                            shape = SegmentedButtonDefaults.itemShape(
                                index = index,
                                count = filters.size,
                            ),
                            modifier = Modifier
                                .heightIn(min = 50.dp)
                                .semantics { contentDescription = "Filter ${filter.label}" },
                            label = {
                                Text(
                                    text = filter.label,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                )
                            },
                        )
                    }
                }

                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(top = 2.dp),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    val countLabel = when {
                        uiState.isInitialPrompt -> "Offline full-text index ready"
                        uiState.isSearching && uiState.hits.isEmpty() -> "Searching…"
                        uiState.resultCount == 1 -> "1 result"
                        else -> "${uiState.resultCount} results"
                    }
                    Text(
                        text = countLabel,
                        style = tabularFiguresStyle(MaterialTheme.typography.labelMedium),
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                    Text(
                        text = "${uiState.editionShortCode} · ${uiState.testamentFilter.label}",
                        style = tabularFiguresStyle(MaterialTheme.typography.labelMedium),
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
            }
        }

        HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)

        Box(
            modifier = Modifier
                .weight(1f)
                .fillMaxWidth(),
        ) {
            when {
                uiState.isInitialPrompt -> {
                    SearchInitialPrompt(
                        editionShortCode = uiState.editionShortCode,
                        modifier = Modifier.align(Alignment.Center),
                    )
                }

                uiState.isSearching && uiState.hits.isEmpty() -> {
                    CircularProgressIndicator(
                        modifier = Modifier.align(Alignment.Center),
                    )
                }

                uiState.isEmptyResult -> {
                    SearchEmptyState(
                        query = uiState.query,
                        testamentFilter = uiState.testamentFilter,
                        hasActiveFilters = uiState.hasActiveFilters,
                        onClearFilters = onClearFilters,
                        onClearQuery = onClearQuery,
                        modifier = Modifier.align(Alignment.Center),
                    )
                }

                else -> {
                    LazyColumn(
                        modifier = Modifier.fillMaxSize(),
                        contentPadding = PaddingValues(vertical = 8.dp),
                    ) {
                        items(
                            items = uiState.hits,
                            key = { it.verseId },
                        ) { hit ->
                            SearchHitRow(
                                hit = hit,
                                query = uiState.query,
                                onClick = { onHitClick(hit) },
                            )
                            HorizontalDivider(
                                color = MaterialTheme.colorScheme.outlineVariant,
                                modifier = Modifier.padding(horizontal = 16.dp),
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun SearchInitialPrompt(
    editionShortCode: String,
    modifier: Modifier = Modifier,
) {
    Column(
        modifier = modifier
            .verticalScroll(rememberScrollState())
            .padding(horizontal = 24.dp, vertical = 16.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Icon(
            imageVector = Icons.Default.Search,
            contentDescription = null,
            tint = MaterialTheme.colorScheme.primary,
            modifier = Modifier.size(36.dp),
        )
        Text(
            text = "Search Offline Scripture",
            style = MaterialTheme.typography.titleLarge,
            color = MaterialTheme.colorScheme.onBackground,
            textAlign = TextAlign.Center,
        )
        Text(
            text = "Type keywords or wrap words in quotes for an exact phrase across $editionShortCode.",
            style = MaterialTheme.typography.bodyMedium,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            textAlign = TextAlign.Center,
        )
    }
}

@Composable
private fun SearchEmptyState(
    query: String,
    testamentFilter: SearchTestamentFilter,
    hasActiveFilters: Boolean,
    onClearFilters: () -> Unit,
    onClearQuery: () -> Unit,
    modifier: Modifier = Modifier,
) {
    Column(
        modifier = modifier
            .verticalScroll(rememberScrollState())
            .padding(horizontal = 24.dp, vertical = 16.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Text(
            text = "No verses matched",
            style = MaterialTheme.typography.titleLarge,
            color = MaterialTheme.colorScheme.onBackground,
            textAlign = TextAlign.Center,
        )
        val scopeLabel = if (hasActiveFilters) {
            "in ${testamentFilter.label}"
        } else {
            "in the active edition"
        }
        Text(
            text = "No results for \"${query.trim()}\" $scopeLabel.",
            style = MaterialTheme.typography.bodyMedium,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            textAlign = TextAlign.Center,
        )
        Spacer(modifier = Modifier.height(2.dp))
        Row(
            horizontalArrangement = Arrangement.spacedBy(12.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            if (hasActiveFilters) {
                Button(
                    onClick = onClearFilters,
                    modifier = Modifier.defaultMinSize(minHeight = 48.dp),
                ) {
                    Text("Clear Filters")
                }
            }
            OutlinedButton(
                onClick = onClearQuery,
                modifier = Modifier.defaultMinSize(minHeight = 48.dp),
            ) {
                Text("Clear Search")
            }
        }
    }
}

@Composable
private fun SearchHitRow(
    hit: AibSearchHit,
    query: String,
    onClick: () -> Unit,
) {
    val accentColor = MaterialTheme.colorScheme.primary
    val accentContainer = MaterialTheme.colorScheme.primaryContainer
    val rawSnippet = hit.snippet.ifBlank { hit.text }
    val highlightedSnippet = remember(rawSnippet, query, accentColor, accentContainer) {
        buildHighlightedSnippet(
            snippet = rawSnippet,
            query = query,
            accentColor = accentColor,
            accentContainer = accentContainer,
        )
    }

    Row(
        modifier = Modifier
            .fillMaxWidth()
            .defaultMinSize(minHeight = 48.dp)
            .clickable(onClick = onClick)
            .semantics {
                contentDescription = "Open ${hit.bookName} ${hit.chapter}:${hit.verse} in Reader"
            }
            .padding(horizontal = 16.dp, vertical = 14.dp),
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(
            modifier = Modifier.weight(1f),
            verticalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            Row(
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    text = "${hit.bookName} ${hit.chapter}:${hit.verse}",
                    style = tabularFiguresStyle(MaterialTheme.typography.titleMedium),
                    color = MaterialTheme.colorScheme.primary,
                )
                Text(
                    text = hit.testament,
                    style = tabularFiguresStyle(MaterialTheme.typography.labelMedium),
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
            Text(
                text = highlightedSnippet,
                style = MaterialTheme.typography.bodyLarge,
                color = MaterialTheme.colorScheme.onSurface,
            )
        }
        Icon(
            imageVector = Icons.AutoMirrored.Filled.KeyboardArrowRight,
            contentDescription = null,
            tint = MaterialTheme.colorScheme.onSurfaceVariant,
        )
    }
}

internal fun buildHighlightedSnippet(
    snippet: String,
    query: String,
    accentColor: Color,
    accentContainer: Color,
): AnnotatedString {
    val highlightStyle = SpanStyle(
        fontWeight = FontWeight.Bold,
        color = accentColor,
        background = accentContainer,
    )
    val bracketMatches = ftsSnippetBracketRegex.findAll(snippet).toList()
    if (bracketMatches.isNotEmpty()) {
        return buildAnnotatedString {
            var cursor = 0
            for (match in bracketMatches) {
                if (match.range.first > cursor) {
                    append(snippet.substring(cursor, match.range.first))
                }
                withStyle(highlightStyle) {
                    append(match.groupValues[1])
                }
                cursor = match.range.last + 1
            }
            if (cursor < snippet.length) {
                append(snippet.substring(cursor))
            }
        }
    }

    val terms = query
        .split(Regex("[^\\p{L}\\p{N}]+"))
        .filter { it.isNotBlank() }
        .distinctBy { it.lowercase() }
    if (terms.isEmpty()) return AnnotatedString(snippet)

    val termRegex = Regex(
        pattern = terms.joinToString("|") { Regex.escape(it) },
        option = RegexOption.IGNORE_CASE,
    )
    val termMatches = termRegex.findAll(snippet).toList()
    if (termMatches.isEmpty()) return AnnotatedString(snippet)

    return buildAnnotatedString {
        var cursor = 0
        for (match in termMatches) {
            if (match.range.first > cursor) {
                append(snippet.substring(cursor, match.range.first))
            }
            withStyle(highlightStyle) {
                append(match.value)
            }
            cursor = match.range.last + 1
        }
        if (cursor < snippet.length) {
            append(snippet.substring(cursor))
        }
    }
}
