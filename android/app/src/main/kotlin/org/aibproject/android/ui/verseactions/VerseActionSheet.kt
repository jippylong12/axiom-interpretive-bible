package org.aibproject.android.ui.verseactions

import android.content.ClipData
import android.content.ClipboardManager
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.sizeIn
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Bookmark
import androidx.compose.material.icons.filled.BookmarkBorder
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.ContentCopy
import androidx.compose.material.icons.filled.FormatColorReset
import androidx.compose.material3.Button
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import org.aibproject.android.model.HighlightColor
import org.aibproject.android.ui.theme.AibHighlightColors
import org.aibproject.android.ui.theme.scriptureBodyStyle
import org.aibproject.android.ui.theme.tabularFiguresStyle

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun VerseActionSheet(
    stateHolder: VerseActionStateHolder,
    modifier: Modifier = Modifier,
    onDismiss: () -> Unit = { stateHolder.dismiss() },
) {
    val uiState by stateHolder.uiState.collectAsStateWithLifecycle()
    if (!uiState.isSheetOpen) return

    val context = LocalContext.current
    val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = sheetState,
        containerColor = MaterialTheme.colorScheme.surface,
        contentColor = MaterialTheme.colorScheme.onSurface,
        modifier = modifier,
    ) {
        VerseActionSheetContent(
            uiState = uiState,
            onDismiss = onDismiss,
            onToggleHighlight = stateHolder::toggleHighlight,
            onClearHighlight = stateHolder::clearHighlight,
            onToggleBookmark = stateHolder::toggleBookmark,
            onNoteDraftChange = stateHolder::onNoteDraftChange,
            onSaveBookmark = stateHolder::saveBookmark,
            onRemoveBookmark = stateHolder::removeBookmark,
            onCopyCc0 = {
                stateHolder.onCopyToClipboard { formatted ->
                    val clipboard = context.getSystemService(ClipboardManager::class.java)
                    clipboard?.setPrimaryClip(ClipData.newPlainText("Verse citation", formatted))
                }
            },
        )
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun VerseActionSheetContent(
    uiState: VerseActionUiState,
    onDismiss: () -> Unit,
    onToggleHighlight: (HighlightColor) -> Unit,
    onClearHighlight: () -> Unit,
    onToggleBookmark: () -> Unit,
    onNoteDraftChange: (String) -> Unit,
    onSaveBookmark: () -> Unit,
    onRemoveBookmark: () -> Unit,
    onCopyCc0: () -> Unit,
    modifier: Modifier = Modifier,
) {
    Column(
        modifier = modifier
            .fillMaxWidth()
            .imePadding()
            .verticalScroll(rememberScrollState())
            .padding(horizontal = 20.dp, vertical = 8.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                text = uiState.headerTitle,
                style = tabularFiguresStyle(MaterialTheme.typography.titleLarge),
                color = MaterialTheme.colorScheme.onSurface,
                modifier = Modifier.weight(1f),
            )
            IconButton(
                onClick = onDismiss,
                modifier = Modifier.sizeIn(minWidth = 48.dp, minHeight = 48.dp),
            ) {
                Icon(
                    imageVector = Icons.Default.Close,
                    contentDescription = "Close verse actions",
                )
            }
        }

        uiState.activeVerse?.text?.let { verseText ->
            Text(
                text = verseText,
                style = scriptureBodyStyle(fontScale = 0.9f),
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                maxLines = 3,
                overflow = TextOverflow.Ellipsis,
            )
        }

        HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)

        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Text(
                text = "Highlight",
                style = MaterialTheme.typography.titleMedium,
                color = MaterialTheme.colorScheme.onSurface,
            )
            FlowRow(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(10.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp),
                itemVerticalAlignment = Alignment.CenterVertically,
            ) {
                HighlightColor.entries.forEach { color ->
                    val isSelected = uiState.activeHighlight == color
                    HighlightSwatchButton(
                        color = color,
                        isSelected = isSelected,
                        onClick = { onToggleHighlight(color) },
                    )
                }
                OutlinedButton(
                    onClick = onClearHighlight,
                    enabled = uiState.hasHighlight,
                    modifier = Modifier
                        .sizeIn(minWidth = 48.dp, minHeight = 48.dp)
                        .semantics { contentDescription = "Clear highlight" },
                ) {
                    Icon(
                        imageVector = Icons.Default.FormatColorReset,
                        contentDescription = null,
                        modifier = Modifier.size(18.dp),
                    )
                    Spacer(modifier = Modifier.width(6.dp))
                    Text("Clear")
                }
            }
        }

        HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)

        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    text = "Bookmark & Note",
                    style = MaterialTheme.typography.titleMedium,
                    color = MaterialTheme.colorScheme.onSurface,
                )
                FilledTonalButton(
                    onClick = onToggleBookmark,
                    modifier = Modifier
                        .heightIn(min = 48.dp)
                        .semantics {
                            contentDescription = if (uiState.isBookmarked) {
                                "Bookmarked, tap to remove"
                            } else {
                                "Bookmark verse"
                            }
                        },
                ) {
                    Icon(
                        imageVector = if (uiState.isBookmarked) {
                            Icons.Default.Bookmark
                        } else {
                            Icons.Default.BookmarkBorder
                        },
                        contentDescription = null,
                        modifier = Modifier.size(18.dp),
                    )
                    Spacer(modifier = Modifier.width(6.dp))
                    Text(if (uiState.isBookmarked) "Bookmarked" else "Bookmark")
                }
            }

            OutlinedTextField(
                value = uiState.noteDraft,
                onValueChange = onNoteDraftChange,
                modifier = Modifier
                    .fillMaxWidth()
                    .semantics { contentDescription = "Personal bookmark note" },
                label = { Text("Personal note (optional)") },
                placeholder = { Text("Add a short note…") },
                minLines = 2,
                maxLines = 4,
                supportingText = {
                    Text(
                        text = "${uiState.noteCharCount}/${uiState.maxNoteLength}",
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
                Button(
                    onClick = onSaveBookmark,
                    modifier = Modifier
                        .weight(1f)
                        .heightIn(min = 48.dp)
                        .semantics {
                            contentDescription = if (uiState.isBookmarked) {
                                "Save bookmark note"
                            } else {
                                "Save bookmark"
                            }
                        },
                ) {
                    Text(if (uiState.isBookmarked) "Save Note" else "Save Bookmark")
                }
                if (uiState.isBookmarked) {
                    OutlinedButton(
                        onClick = onRemoveBookmark,
                        modifier = Modifier
                            .heightIn(min = 48.dp)
                            .semantics { contentDescription = "Remove bookmark" },
                    ) {
                        Text("Remove")
                    }
                }
            }
        }

        HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)

        FilledTonalButton(
            onClick = onCopyCc0,
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(min = 48.dp)
                .semantics {
                    contentDescription = if (uiState.copiedFeedback) {
                        "Copied to clipboard"
                    } else {
                        "Copy verse with CC0 citation"
                    }
                },
        ) {
            Icon(
                imageVector = if (uiState.copiedFeedback) Icons.Default.Check else Icons.Default.ContentCopy,
                contentDescription = null,
                modifier = Modifier.size(18.dp),
            )
            Spacer(modifier = Modifier.width(8.dp))
            Text(if (uiState.copiedFeedback) "Copied" else "Copy Verse (CC0)")
        }

        Spacer(modifier = Modifier.heightIn(min = 12.dp))
    }
}

@Composable
private fun HighlightSwatchButton(
    color: HighlightColor,
    isSelected: Boolean,
    onClick: () -> Unit,
) {
    val swatchColor = AibHighlightColors.swatch(color)
    val description = if (isSelected) {
        "${color.label} highlight, selected"
    } else {
        "Highlight ${color.label}"
    }
    val outerBorder = if (isSelected) {
        BorderStroke(2.5.dp, MaterialTheme.colorScheme.onSurface)
    } else {
        BorderStroke(1.dp, MaterialTheme.colorScheme.outlineVariant)
    }

    Box(
        modifier = Modifier
            .requiredSize(48.dp)
            .clip(CircleShape)
            .border(outerBorder, CircleShape)
            .clickable(role = Role.Button, onClick = onClick)
            .semantics {
                contentDescription = description
                selected = isSelected
            },
        contentAlignment = Alignment.Center,
    ) {
        Box(
            modifier = Modifier
                .size(36.dp)
                .clip(CircleShape)
                .background(swatchColor),
            contentAlignment = Alignment.Center,
        ) {
            if (isSelected) {
                Icon(
                    imageVector = Icons.Default.Check,
                    contentDescription = null,
                    tint = Color.White,
                    modifier = Modifier.size(18.dp),
                )
            }
        }
    }
}
