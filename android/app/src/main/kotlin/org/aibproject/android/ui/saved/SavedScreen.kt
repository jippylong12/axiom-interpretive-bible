package org.aibproject.android.ui.saved

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.sizeIn
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Close
import androidx.compose.material.icons.outlined.DeleteOutline
import androidx.compose.material.icons.outlined.Edit
import androidx.compose.material.icons.outlined.Search
import androidx.compose.material3.Button
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.FilterChipDefaults
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.SnackbarDuration
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.SnackbarResult
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import org.aibproject.android.model.AibBookmark
import org.aibproject.android.model.AibHighlight
import org.aibproject.android.model.HighlightColor
import org.aibproject.android.ui.theme.AibHighlightColors
import org.aibproject.android.ui.theme.scriptureBodyStyle
import org.aibproject.android.ui.theme.tabularFiguresStyle

@Composable
fun SavedScreen(
    viewModel: SavedViewModel,
    onOpenVerse: (editionSlug: String, bookCode: String, chapter: Int, verse: Int) -> Unit,
    modifier: Modifier = Modifier,
) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    val snackbarHostState = remember { SnackbarHostState() }

    val pendingUndo = uiState.pendingUndo
    LaunchedEffect(pendingUndo?.eventId) {
        if (pendingUndo != null) {
            val result = snackbarHostState.showSnackbar(
                message = pendingUndo.message,
                actionLabel = "Undo",
                duration = SnackbarDuration.Short,
            )
            if (result == SnackbarResult.ActionPerformed) {
                viewModel.undoLastDelete()
            } else {
                viewModel.dismissUndo()
            }
        }
    }

    SavedScreenContent(
        uiState = uiState,
        snackbarHostState = snackbarHostState,
        onSelectTab = viewModel::selectTab,
        onUpdateSearchQuery = viewModel::updateSearchQuery,
        onToggleColorFilter = viewModel::toggleColorFilter,
        onClearFilters = viewModel::clearFilters,
        onDeleteBookmark = viewModel::deleteBookmark,
        onDeleteHighlight = viewModel::deleteHighlight,
        onEditBookmarkNote = viewModel::startEditingBookmarkNote,
        onEditingNoteChange = viewModel::onEditingNoteChange,
        onDismissEditBookmarkNote = viewModel::dismissEditBookmarkNote,
        onSaveEditedBookmarkNote = viewModel::saveEditedBookmarkNote,
        onOpenVerse = onOpenVerse,
        modifier = modifier,
    )
}

@Composable
internal fun SavedScreenContent(
    uiState: SavedUiState,
    snackbarHostState: SnackbarHostState,
    onSelectTab: (SavedTab) -> Unit,
    onUpdateSearchQuery: (String) -> Unit,
    onToggleColorFilter: (HighlightColor) -> Unit,
    onClearFilters: () -> Unit,
    onDeleteBookmark: (AibBookmark) -> Unit,
    onDeleteHighlight: (AibHighlight) -> Unit,
    onEditBookmarkNote: (AibBookmark) -> Unit,
    onEditingNoteChange: (String) -> Unit,
    onDismissEditBookmarkNote: () -> Unit,
    onSaveEditedBookmarkNote: () -> Unit,
    onOpenVerse: (editionSlug: String, bookCode: String, chapter: Int, verse: Int) -> Unit,
    modifier: Modifier = Modifier,
) {
    val isDarkTheme = MaterialTheme.colorScheme.background.luminance() < 0.5f

    Scaffold(
        modifier = modifier.fillMaxSize(),
        containerColor = MaterialTheme.colorScheme.background,
        snackbarHost = { SnackbarHost(hostState = snackbarHostState) },
    ) { innerPadding ->
        Box(
            modifier = Modifier
                .fillMaxSize()
                .padding(innerPadding),
            contentAlignment = Alignment.TopCenter,
        ) {
            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .widthIn(max = 840.dp),
            ) {
                SavedBoundedHeader(
                    uiState = uiState,
                    onSelectTab = onSelectTab,
                    onUpdateSearchQuery = onUpdateSearchQuery,
                    onToggleColorFilter = onToggleColorFilter,
                )

                Box(
                    modifier = Modifier
                        .weight(1f)
                        .fillMaxWidth(),
                ) {
                    when (uiState.selectedTab) {
                        SavedTab.BOOKMARKS -> {
                            if (uiState.bookmarks.isEmpty()) {
                                SavedEmptyState(
                                    title = if (uiState.totalBookmarksCount == 0) {
                                        "No bookmarks yet"
                                    } else {
                                        "No bookmarks match your filter"
                                    },
                                    subtitle = if (uiState.totalBookmarksCount == 0) {
                                        "Tap any verse while reading to save a bookmark and personal note offline."
                                    } else {
                                        "Try clearing your search filter to view all saved bookmarks."
                                    },
                                    showClearFilters = uiState.totalBookmarksCount > 0 &&
                                        uiState.searchQuery.isNotBlank(),
                                    onClearFilters = onClearFilters,
                                )
                            } else {
                                LazyColumn(
                                    modifier = Modifier.fillMaxSize(),
                                    contentPadding = PaddingValues(bottom = 24.dp),
                                ) {
                                    items(
                                        items = uiState.bookmarks,
                                        key = { "bookmark-${it.bookCode}-${it.chapter}-${it.verse}-${it.id}" },
                                    ) { bookmark ->
                                        BookmarkRow(
                                            bookmark = bookmark,
                                            editionCode = uiState.editionCodesBySlug[bookmark.editionSlug]
                                                ?: "AIBM",
                                            onClick = {
                                                onOpenVerse(
                                                    bookmark.editionSlug,
                                                    bookmark.bookCode,
                                                    bookmark.chapter,
                                                    bookmark.verse,
                                                )
                                            },
                                            onEditNote = { onEditBookmarkNote(bookmark) },
                                            onDelete = { onDeleteBookmark(bookmark) },
                                        )
                                        HorizontalDivider(
                                            color = MaterialTheme.colorScheme.outlineVariant,
                                        )
                                    }
                                }
                            }
                        }

                        SavedTab.HIGHLIGHTS -> {
                            if (uiState.highlights.isEmpty()) {
                                val hasFilters = uiState.searchQuery.isNotBlank() ||
                                    uiState.selectedColorFilter != null
                                SavedEmptyState(
                                    title = if (uiState.totalHighlightsCount == 0) {
                                        "No highlights yet"
                                    } else {
                                        "No highlights match your filter"
                                    },
                                    subtitle = if (uiState.totalHighlightsCount == 0) {
                                        "Select a verse while reading to highlight it in Gold, Terracotta, Sage, or Indigo."
                                    } else {
                                        "Try clearing the color or search filter to view all highlights."
                                    },
                                    showClearFilters = uiState.totalHighlightsCount > 0 && hasFilters,
                                    onClearFilters = onClearFilters,
                                )
                            } else {
                                LazyColumn(
                                    modifier = Modifier.fillMaxSize(),
                                    contentPadding = PaddingValues(bottom = 24.dp),
                                ) {
                                    items(
                                        items = uiState.highlights,
                                        key = { "highlight-${it.bookCode}-${it.chapter}-${it.verse}-${it.id}" },
                                    ) { highlight ->
                                        HighlightRow(
                                            highlight = highlight,
                                            editionCode = uiState.editionCodesBySlug[highlight.editionSlug]
                                                ?: "AIBM",
                                            isDarkTheme = isDarkTheme,
                                            onClick = {
                                                onOpenVerse(
                                                    highlight.editionSlug,
                                                    highlight.bookCode,
                                                    highlight.chapter,
                                                    highlight.verse,
                                                )
                                            },
                                            onDelete = { onDeleteHighlight(highlight) },
                                        )
                                        HorizontalDivider(
                                            color = MaterialTheme.colorScheme.outlineVariant,
                                        )
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    val editingBookmark = uiState.editingBookmark
    if (editingBookmark != null) {
        EditBookmarkNoteSheet(
            bookmark = editingBookmark,
            editionCode = uiState.editionCodesBySlug[editingBookmark.editionSlug] ?: "AIBM",
            noteDraft = uiState.editingNoteDraft,
            maxNoteLength = uiState.maxNoteLength,
            onNoteDraftChange = onEditingNoteChange,
            onDismiss = onDismissEditBookmarkNote,
            onSave = onSaveEditedBookmarkNote,
        )
    }
}

@Composable
private fun SavedBoundedHeader(
    uiState: SavedUiState,
    onSelectTab: (SavedTab) -> Unit,
    onUpdateSearchQuery: (String) -> Unit,
    onToggleColorFilter: (HighlightColor) -> Unit,
) {
    Surface(
        color = MaterialTheme.colorScheme.surface,
        modifier = Modifier.fillMaxWidth(),
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 16.dp, vertical = 14.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    text = "Saved Library",
                    style = MaterialTheme.typography.headlineMedium,
                    color = MaterialTheme.colorScheme.onSurface,
                )
                Text(
                    text = "${countLabel(uiState.totalBookmarksCount, "bookmark")} · ${countLabel(uiState.totalHighlightsCount, "highlight")}",
                    style = tabularFiguresStyle(MaterialTheme.typography.labelMedium),
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }

            SingleChoiceSegmentedButtonRow(
                modifier = Modifier.fillMaxWidth(),
            ) {
                SavedTab.entries.forEachIndexed { index, tab ->
                    val count = if (tab == SavedTab.BOOKMARKS) {
                        uiState.totalBookmarksCount
                    } else {
                        uiState.totalHighlightsCount
                    }
                    SegmentedButton(
                        selected = uiState.selectedTab == tab,
                        onClick = { onSelectTab(tab) },
                        shape = SegmentedButtonDefaults.itemShape(
                            index = index,
                            count = SavedTab.entries.size,
                        ),
                        modifier = Modifier.sizeIn(minHeight = 48.dp),
                    ) {
                        Text(
                            text = "${tab.label} ($count)",
                            style = tabularFiguresStyle(MaterialTheme.typography.labelMedium),
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                }
            }

            OutlinedTextField(
                value = uiState.searchQuery,
                onValueChange = onUpdateSearchQuery,
                modifier = Modifier.fillMaxWidth(),
                singleLine = true,
                placeholder = {
                    Text(
                        text = if (uiState.selectedTab == SavedTab.BOOKMARKS) {
                            "Filter bookmarks, notes, or references"
                        } else {
                            "Filter highlights or references"
                        },
                        style = MaterialTheme.typography.bodyMedium,
                    )
                },
                leadingIcon = {
                    Icon(
                        imageVector = Icons.Outlined.Search,
                        contentDescription = null,
                    )
                },
                trailingIcon = if (uiState.searchQuery.isNotEmpty()) {
                    {
                        IconButton(
                            onClick = { onUpdateSearchQuery("") },
                            modifier = Modifier.sizeIn(minWidth = 48.dp, minHeight = 48.dp),
                        ) {
                            Icon(
                                imageVector = Icons.Outlined.Close,
                                contentDescription = "Clear search",
                            )
                        }
                    }
                } else {
                    null
                },
                colors = OutlinedTextFieldDefaults.colors(
                    focusedContainerColor = MaterialTheme.colorScheme.background,
                    unfocusedContainerColor = MaterialTheme.colorScheme.background,
                    focusedBorderColor = MaterialTheme.colorScheme.primary,
                    unfocusedBorderColor = MaterialTheme.colorScheme.outlineVariant,
                ),
                shape = RoundedCornerShape(10.dp),
            )

            if (uiState.selectedTab == SavedTab.HIGHLIGHTS) {
                FlowRow(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    verticalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    HighlightColor.entries.forEach { color ->
                        val selected = uiState.selectedColorFilter == color
                        FilterChip(
                            selected = selected,
                            onClick = { onToggleColorFilter(color) },
                            modifier = Modifier.sizeIn(minHeight = 48.dp),
                            leadingIcon = {
                                Box(
                                    modifier = Modifier
                                        .size(12.dp)
                                        .clip(CircleShape)
                                        .background(AibHighlightColors.swatch(color)),
                                )
                            },
                            label = {
                                Text(
                                    text = color.label,
                                    style = MaterialTheme.typography.labelMedium,
                                )
                            },
                            colors = FilterChipDefaults.filterChipColors(
                                selectedContainerColor = MaterialTheme.colorScheme.secondaryContainer,
                                selectedLabelColor = MaterialTheme.colorScheme.onSecondaryContainer,
                            ),
                        )
                    }
                }
            }
        }
    }
    HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)
}

@Composable
private fun BookmarkRow(
    bookmark: AibBookmark,
    editionCode: String,
    onClick: () -> Unit,
    onEditNote: () -> Unit,
    onDelete: () -> Unit,
) {
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clickable(onClick = onClick)
            .padding(start = 16.dp, end = 8.dp, top = 12.dp, bottom = 12.dp),
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                text = "${bookmark.bookName} ${bookmark.chapter}:${bookmark.verse}",
                style = tabularFiguresStyle(MaterialTheme.typography.titleMedium),
                color = MaterialTheme.colorScheme.primary,
            )
            Spacer(modifier = Modifier.width(8.dp))
            EditionBadge(code = editionCode)
            Spacer(modifier = Modifier.weight(1f))
            IconButton(
                onClick = onEditNote,
                modifier = Modifier.sizeIn(minWidth = 48.dp, minHeight = 48.dp),
            ) {
                Icon(
                    imageVector = Icons.Outlined.Edit,
                    contentDescription = if (bookmark.note.isNullOrBlank()) "Add note" else "Edit note",
                    tint = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
            IconButton(
                onClick = onDelete,
                modifier = Modifier.sizeIn(minWidth = 48.dp, minHeight = 48.dp),
            ) {
                Icon(
                    imageVector = Icons.Outlined.DeleteOutline,
                    contentDescription = "Delete",
                    tint = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
        }

        Text(
            text = bookmark.verseTextSnapshot,
            style = MaterialTheme.typography.bodyLarge.copy(fontFamily = FontFamily.Serif),
            color = MaterialTheme.colorScheme.onBackground,
            maxLines = 3,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.padding(end = 12.dp),
        )

        if (!bookmark.note.isNullOrBlank()) {
            Surface(
                color = MaterialTheme.colorScheme.surfaceVariant,
                shape = RoundedCornerShape(8.dp),
                border = BorderStroke(1.dp, MaterialTheme.colorScheme.outlineVariant),
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(end = 12.dp)
                    .clickable(onClick = onEditNote),
            ) {
                Text(
                    text = bookmark.note,
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 6,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.padding(horizontal = 10.dp, vertical = 8.dp),
                )
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun EditBookmarkNoteSheet(
    bookmark: AibBookmark,
    editionCode: String,
    noteDraft: String,
    maxNoteLength: Int,
    onNoteDraftChange: (String) -> Unit,
    onDismiss: () -> Unit,
    onSave: () -> Unit,
) {
    val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = sheetState,
        containerColor = MaterialTheme.colorScheme.surface,
        contentColor = MaterialTheme.colorScheme.onSurface,
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .imePadding()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 20.dp, vertical = 12.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Row(
                    modifier = Modifier.weight(1f),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    Text(
                        text = "${bookmark.bookName} ${bookmark.chapter}:${bookmark.verse}",
                        style = tabularFiguresStyle(MaterialTheme.typography.titleLarge),
                        color = MaterialTheme.colorScheme.onSurface,
                    )
                    EditionBadge(code = editionCode)
                }
                IconButton(
                    onClick = onDismiss,
                    modifier = Modifier.sizeIn(minWidth = 48.dp, minHeight = 48.dp),
                ) {
                    Icon(
                        imageVector = Icons.Outlined.Close,
                        contentDescription = "Close note editor",
                    )
                }
            }

            Text(
                text = bookmark.verseTextSnapshot,
                style = scriptureBodyStyle(fontScale = 0.9f),
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                maxLines = 3,
                overflow = TextOverflow.Ellipsis,
            )

            OutlinedTextField(
                value = noteDraft,
                onValueChange = onNoteDraftChange,
                modifier = Modifier
                    .fillMaxWidth()
                    .semantics { contentDescription = "Bookmark note editor" },
                label = { Text("Bookmark note") },
                placeholder = { Text("Write a personal note…") },
                minLines = 5,
                maxLines = 10,
                supportingText = {
                    Text(
                        text = "${noteDraft.length}/$maxNoteLength",
                        style = tabularFiguresStyle(MaterialTheme.typography.labelMedium),
                        textAlign = TextAlign.End,
                        modifier = Modifier.fillMaxWidth(),
                    )
                },
            )

            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(12.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                OutlinedButton(
                    onClick = onDismiss,
                    modifier = Modifier
                        .heightIn(min = 48.dp)
                        .semantics { contentDescription = "Cancel note edit" },
                ) {
                    Text("Cancel")
                }
                Button(
                    onClick = onSave,
                    modifier = Modifier
                        .weight(1f)
                        .heightIn(min = 48.dp)
                        .semantics { contentDescription = "Save bookmark note" },
                ) {
                    Text("Save Note")
                }
            }

            Spacer(modifier = Modifier.height(12.dp))
        }
    }
}

@Composable
private fun HighlightRow(
    highlight: AibHighlight,
    editionCode: String,
    isDarkTheme: Boolean,
    onClick: () -> Unit,
    onDelete: () -> Unit,
) {
    val swatchColor = AibHighlightColors.swatch(highlight.color)
    val tintColor = AibHighlightColors.container(highlight.color, darkTheme = isDarkTheme)

    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clickable(onClick = onClick)
            .padding(start = 16.dp, end = 8.dp, top = 12.dp, bottom = 12.dp),
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Box(
                modifier = Modifier
                    .size(10.dp)
                    .clip(CircleShape)
                    .background(swatchColor),
            )
            Spacer(modifier = Modifier.width(8.dp))
            Text(
                text = "${highlight.bookName} ${highlight.chapter}:${highlight.verse}",
                style = tabularFiguresStyle(MaterialTheme.typography.titleMedium),
                color = MaterialTheme.colorScheme.primary,
            )
            Spacer(modifier = Modifier.width(8.dp))
            EditionBadge(code = editionCode)
            Spacer(modifier = Modifier.width(6.dp))
            Text(
                text = highlight.color.label,
                style = MaterialTheme.typography.labelMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            Spacer(modifier = Modifier.weight(1f))
            IconButton(
                onClick = onDelete,
                modifier = Modifier.sizeIn(minWidth = 48.dp, minHeight = 48.dp),
            ) {
                Icon(
                    imageVector = Icons.Outlined.DeleteOutline,
                    contentDescription = "Delete",
                    tint = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
        }

        Surface(
            color = tintColor,
            shape = RoundedCornerShape(8.dp),
            modifier = Modifier
                .fillMaxWidth()
                .padding(end = 12.dp),
        ) {
            Text(
                text = highlight.verseTextSnapshot,
                style = MaterialTheme.typography.bodyLarge.copy(fontFamily = FontFamily.Serif),
                color = MaterialTheme.colorScheme.onBackground,
                maxLines = 3,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.padding(horizontal = 10.dp, vertical = 8.dp),
            )
        }
    }
}

@Composable
private fun EditionBadge(code: String) {
    Surface(
        color = MaterialTheme.colorScheme.surfaceVariant,
        shape = RoundedCornerShape(6.dp),
        border = BorderStroke(1.dp, MaterialTheme.colorScheme.outlineVariant),
    ) {
        Text(
            text = code,
            style = tabularFiguresStyle(MaterialTheme.typography.labelMedium),
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp),
        )
    }
}

@Composable
private fun SavedEmptyState(
    title: String,
    subtitle: String,
    showClearFilters: Boolean,
    onClearFilters: () -> Unit,
) {
    Box(
        modifier = Modifier
            .fillMaxSize()
            .padding(24.dp),
        contentAlignment = Alignment.Center,
    ) {
        Column(
            modifier = Modifier.widthIn(max = 360.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Text(
                text = title,
                style = MaterialTheme.typography.titleLarge,
                color = MaterialTheme.colorScheme.onBackground,
                textAlign = TextAlign.Center,
            )
            Text(
                text = subtitle,
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                textAlign = TextAlign.Center,
            )
            if (showClearFilters) {
                Spacer(modifier = Modifier.height(4.dp))
                OutlinedButton(
                    onClick = onClearFilters,
                    modifier = Modifier.sizeIn(minHeight = 48.dp),
                ) {
                    Text(text = "Clear filters")
                }
            }
        }
    }
}

private fun countLabel(count: Int, singular: String): String =
    if (count == 1) "$count $singular" else "$count ${singular}s"
