package org.aibproject.android.ui.reader

import android.content.ClipData
import android.content.ClipboardManager
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.sizeIn
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.InlineTextContent
import androidx.compose.foundation.text.appendInlineContent
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.FormatListBulleted
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowLeft
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowRight
import androidx.compose.material.icons.automirrored.rounded.Subject
import androidx.compose.material.icons.outlined.Checklist
import androidx.compose.material.icons.outlined.Circle
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.AutoStories
import androidx.compose.material.icons.rounded.Bookmark
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.ContentCopy
import androidx.compose.material.icons.rounded.FormatColorReset
import androidx.compose.material.icons.rounded.KeyboardArrowDown
import androidx.compose.material.icons.rounded.Language
import androidx.compose.material.icons.rounded.Remove
import androidx.compose.material.icons.rounded.Tune
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SheetValue
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Slider
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.material3.rememberBottomSheetState
import androidx.compose.material3.rememberSliderState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.LinkAnnotation
import androidx.compose.ui.text.Placeholder
import androidx.compose.ui.text.PlaceholderVerticalAlign
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.BaselineShift
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withLink
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import org.aibproject.android.model.AibBracketFootnote
import org.aibproject.android.model.AibChapterPayload
import org.aibproject.android.model.AibVerse
import org.aibproject.android.model.HighlightColor
import org.aibproject.android.model.MAIN_EDITION_CODE
import org.aibproject.android.model.MAX_READER_FONT_SCALE
import org.aibproject.android.model.MIN_READER_FONT_SCALE
import org.aibproject.android.model.ReaderLineSpacing
import org.aibproject.android.model.ReaderPreferences
import org.aibproject.android.model.ThemeMode
import org.aibproject.android.ui.theme.AibHighlightColors
import org.aibproject.android.ui.theme.scriptureBodyStyle
import org.aibproject.android.ui.theme.tabularFiguresStyle
import kotlin.math.abs
import kotlin.math.roundToInt

@Composable
fun ReaderScreen(
    viewModel: ReaderViewModel,
    onVerseClick: (AibVerse) -> Unit,
    modifier: Modifier = Modifier,
    onReplayOnboarding: () -> Unit = {},
) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()
    ReaderScreen(
        uiState = uiState,
        onSelectLocation = { bookCode, chapter ->
            viewModel.openLocation(bookCode = bookCode, chapter = chapter)
        },
        onSelectEdition = viewModel::selectEdition,
        onSwitchToMainEdition = viewModel::switchToMainEdition,
        onPreviousChapter = viewModel::goPreviousChapter,
        onNextChapter = viewModel::goNextChapter,
        onSetFontScale = viewModel::setFontScale,
        onSetFlowingMode = { flowing ->
            if (flowing != uiState.preferences.flowingMode) {
                viewModel.toggleFlowingMode()
            }
        },
        onToggleFlowingMode = viewModel::toggleFlowingMode,
        onSetThemeMode = viewModel::setThemeMode,
        onSetLineSpacing = viewModel::setLineSpacing,
        onSetShowVerseNumbers = viewModel::setShowVerseNumbers,
        onSetShowChapterHeadings = viewModel::setShowChapterHeadings,
        onMarkPlanChapterComplete = viewModel::markPlanChapterComplete,
        onScrollToVerseConsumed = viewModel::consumeScrollToVerse,
        onVerseClick = onVerseClick,
        onToggleSelectionMode = viewModel::toggleSelectionMode,
        onVerseLongClick = { verse -> viewModel.enterSelectionMode(verse.verse) },
        onToggleVerseSelection = { verse -> viewModel.toggleVerseSelection(verse.verse) },
        onApplyHighlightToSelection = viewModel::applyHighlightToSelection,
        onClearHighlightsFromSelection = viewModel::clearHighlightsFromSelection,
        onClearSelection = viewModel::clearSelection,
        onReplayOnboarding = onReplayOnboarding,
        modifier = modifier,
    )
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ReaderScreen(
    uiState: ReaderUiState,
    onSelectLocation: (bookCode: String, chapter: Int) -> Unit,
    onSelectEdition: (editionSlug: String) -> Unit,
    onSwitchToMainEdition: () -> Unit,
    onPreviousChapter: () -> Unit,
    onNextChapter: () -> Unit,
    onSetFontScale: (Float) -> Unit,
    onSetFlowingMode: (Boolean) -> Unit,
    onToggleFlowingMode: () -> Unit,
    onSetThemeMode: (ThemeMode) -> Unit,
    onMarkPlanChapterComplete: () -> Unit,
    onScrollToVerseConsumed: () -> Unit,
    onVerseClick: (AibVerse) -> Unit,
    modifier: Modifier = Modifier,
    onSetLineSpacing: (ReaderLineSpacing) -> Unit = {},
    onSetShowVerseNumbers: (Boolean) -> Unit = {},
    onSetShowChapterHeadings: (Boolean) -> Unit = {},
    onToggleSelectionMode: () -> Unit = {},
    onVerseLongClick: (AibVerse) -> Unit = {},
    onToggleVerseSelection: (AibVerse) -> Unit = {},
    onApplyHighlightToSelection: (HighlightColor) -> Unit = {},
    onClearHighlightsFromSelection: () -> Unit = {},
    onClearSelection: () -> Unit = {},
    onReplayOnboarding: () -> Unit = {},
) {
    var showBookChapterSheet by rememberSaveable { mutableStateOf(false) }
    var showEditionSheet by rememberSaveable { mutableStateOf(false) }
    var showTypographySheet by rememberSaveable { mutableStateOf(false) }
    var copiedSelectionFeedback by remember { mutableStateOf(false) }

    val snackbarHostState = remember { SnackbarHostState() }
    val scope = rememberCoroutineScope()
    val context = LocalContext.current

    LaunchedEffect(uiState.selectedVerses) {
        if (uiState.selectedVerses.isEmpty()) {
            copiedSelectionFeedback = false
        }
    }

    LaunchedEffect(copiedSelectionFeedback) {
        if (copiedSelectionFeedback) {
            delay(1_600L)
            copiedSelectionFeedback = false
        }
    }

    val payload = uiState.currentPayload
    val currentBookName = payload?.book?.name ?: uiState.preferences.bookCode
    val currentChapter = payload?.chapter ?: uiState.preferences.chapter
    val currentEditionCode = payload?.edition?.shortCode ?: MAIN_EDITION_CODE

    val darkTheme = when (uiState.preferences.themeMode) {
        ThemeMode.SYSTEM -> isSystemInDarkTheme()
        ThemeMode.LIGHT -> false
        ThemeMode.DARK -> true
    }

    Scaffold(
        modifier = modifier
            .fillMaxSize()
            .testTag("reader_screen"),
        containerColor = MaterialTheme.colorScheme.background,
        topBar = {
            TopAppBar(
                modifier = Modifier.testTag("reader_top_bar"),
                colors = TopAppBarDefaults.topAppBarColors(
                    containerColor = MaterialTheme.colorScheme.surface,
                    titleContentColor = MaterialTheme.colorScheme.onSurface,
                ),
                title = {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(4.dp),
                    ) {
                        Surface(
                            onClick = { showBookChapterSheet = true },
                            shape = RoundedCornerShape(20.dp),
                            color = MaterialTheme.colorScheme.surfaceVariant,
                            contentColor = MaterialTheme.colorScheme.onSurface,
                            modifier = Modifier
                                .weight(1f, fill = false)
                                .heightIn(min = 48.dp)
                                .testTag("reader_book_chapter_button"),
                        ) {
                            Row(
                                modifier = Modifier.padding(horizontal = 8.dp, vertical = 10.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(2.dp),
                            ) {
                                Text(
                                    text = "$currentBookName $currentChapter",
                                    style = tabularFiguresStyle(MaterialTheme.typography.titleSmall),
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                )
                                Icon(
                                    imageVector = Icons.Rounded.KeyboardArrowDown,
                                    contentDescription = "Choose book and chapter",
                                    modifier = Modifier.size(18.dp),
                                )
                            }
                        }

                        Surface(
                            onClick = { showEditionSheet = true },
                            shape = RoundedCornerShape(20.dp),
                            color = MaterialTheme.colorScheme.primaryContainer,
                            contentColor = MaterialTheme.colorScheme.onPrimaryContainer,
                            modifier = Modifier
                                .heightIn(min = 48.dp)
                                .testTag("reader_edition_button"),
                        ) {
                            Row(
                                modifier = Modifier.padding(horizontal = 8.dp, vertical = 10.dp),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                Text(
                                    text = currentEditionCode,
                                    style = MaterialTheme.typography.labelLarge,
                                    maxLines = 1,
                                    softWrap = false,
                                )
                            }
                        }
                    }
                },
                actions = {
                    IconButton(
                        onClick = onPreviousChapter,
                        enabled = uiState.canGoPreviousChapter,
                        modifier = Modifier
                            .size(48.dp)
                            .testTag("reader_prev_chapter_button"),
                    ) {
                        Icon(
                            imageVector = Icons.AutoMirrored.Rounded.KeyboardArrowLeft,
                            contentDescription = "Previous chapter",
                        )
                    }

                    IconButton(
                        onClick = onNextChapter,
                        enabled = uiState.canGoNextChapter,
                        modifier = Modifier
                            .size(48.dp)
                            .testTag("reader_next_chapter_button"),
                    ) {
                        Icon(
                            imageVector = Icons.AutoMirrored.Rounded.KeyboardArrowRight,
                            contentDescription = "Next chapter",
                        )
                    }

                    IconButton(
                        onClick = onToggleSelectionMode,
                        modifier = Modifier
                            .size(48.dp)
                            .testTag("reader_select_button"),
                    ) {
                        Icon(
                            imageVector = Icons.Outlined.Checklist,
                            contentDescription = if (uiState.isSelectionMode) {
                                "Exit verse selection"
                            } else {
                                "Select verses"
                            },
                            tint = if (uiState.isSelectionMode) {
                                MaterialTheme.colorScheme.primary
                            } else {
                                MaterialTheme.colorScheme.onSurface
                            },
                        )
                    }

                    IconButton(
                        onClick = onToggleFlowingMode,
                        modifier = Modifier
                            .size(48.dp)
                            .testTag("reader_layout_toggle_button"),
                    ) {
                        Icon(
                            imageVector = if (uiState.preferences.flowingMode) {
                                Icons.AutoMirrored.Rounded.FormatListBulleted
                            } else {
                                Icons.AutoMirrored.Rounded.Subject
                            },
                            contentDescription = if (uiState.preferences.flowingMode) {
                                "Switch to verse-by-verse layout"
                            } else {
                                "Switch to flowing paragraph layout"
                            },
                        )
                    }

                    IconButton(
                        onClick = { showTypographySheet = true },
                        modifier = Modifier
                            .size(48.dp)
                            .testTag("reader_typography_button"),
                    ) {
                        Icon(
                            imageVector = Icons.Rounded.Tune,
                            contentDescription = "Reading typography settings",
                        )
                    }
                },
            )
        },
    ) { innerPadding ->
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(innerPadding),
        ) {
            uiState.activePlanContext?.let { planContext ->
                ActiveReadingPlanBanner(
                    planContext = planContext,
                    onMarkComplete = onMarkPlanChapterComplete,
                )
            }

            if (uiState.isSelectionMode && uiState.selectedVerses.isEmpty()) {
                Surface(
                    color = MaterialTheme.colorScheme.surfaceVariant,
                    contentColor = MaterialTheme.colorScheme.onSurface,
                    modifier = Modifier
                        .fillMaxWidth()
                        .testTag("reader_selection_hint_banner"),
                ) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(horizontal = 16.dp, vertical = 4.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.SpaceBetween,
                    ) {
                        Text(
                            text = "Tap verses to highlight or copy",
                            style = MaterialTheme.typography.bodyMedium,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                        TextButton(
                            onClick = onClearSelection,
                            modifier = Modifier
                                .heightIn(min = 48.dp)
                                .testTag("reader_selection_hint_done_button"),
                        ) {
                            Text("Done")
                        }
                    }
                }
            }

            Box(
                modifier = Modifier
                    .weight(1f)
                    .fillMaxWidth(),
            ) {
                when {
                    uiState.isLoading && payload == null -> {
                        Box(
                            modifier = Modifier.fillMaxSize(),
                            contentAlignment = Alignment.Center,
                        ) {
                            CircularProgressIndicator()
                        }
                    }

                    uiState.isUnavailableInPreviewEdition && payload != null -> {
                        UnavailableInPreviewPane(
                            payload = payload,
                            translatedBookCount = uiState.editionBookCounts[payload.edition.slug] ?: 0,
                            onSwitchToMainEdition = onSwitchToMainEdition,
                            onChooseBook = { showBookChapterSheet = true },
                        )
                    }

                    payload != null && !payload.isAvailableInEdition -> {
                        EmptyMainChapterPane(
                            payload = payload,
                            onChooseBook = { showBookChapterSheet = true },
                        )
                    }

                    payload != null -> {
                        ScriptureChapterPane(
                            payload = payload,
                            uiState = uiState,
                            darkTheme = darkTheme,
                            onVerseClick = onVerseClick,
                            onVerseLongClick = onVerseLongClick,
                            onToggleVerseSelection = onToggleVerseSelection,
                            onScrollToVerseConsumed = onScrollToVerseConsumed,
                        )
                    }
                }

                Column(
                    modifier = Modifier
                        .align(Alignment.BottomCenter)
                        .fillMaxWidth(),
                    horizontalAlignment = Alignment.CenterHorizontally,
                ) {
                    SnackbarHost(hostState = snackbarHostState)
                    if (uiState.selectedVerses.isNotEmpty()) {
                        ReaderSelectionActionBar(
                            selectedCount = uiState.selectedVerses.size,
                            copiedFeedback = copiedSelectionFeedback,
                            onApplyHighlight = onApplyHighlightToSelection,
                            onClearHighlights = onClearHighlightsFromSelection,
                            onCopy = {
                                val citation = uiState.formatSelectedVersesCitation()
                                if (!citation.isNullOrBlank()) {
                                    val clipboard = context.getSystemService(ClipboardManager::class.java)
                                    clipboard?.setPrimaryClip(
                                        ClipData.newPlainText("Scripture citation", citation),
                                    )
                                    copiedSelectionFeedback = true
                                    scope.launch {
                                        snackbarHostState.currentSnackbarData?.dismiss()
                                        snackbarHostState.showSnackbar("Copied citation to clipboard")
                                    }
                                }
                            },
                            onDone = onClearSelection,
                            modifier = Modifier.padding(horizontal = 16.dp, vertical = 12.dp),
                        )
                    }
                }
            }
        }
    }

    if (showBookChapterSheet) {
        BookChapterPickerSheet(
            books = uiState.books,
            currentBookCode = uiState.preferences.bookCode,
            currentChapter = uiState.preferences.chapter,
            onSelectBookChapter = onSelectLocation,
            onDismiss = { showBookChapterSheet = false },
        )
    }

    if (showEditionSheet) {
        EditionPickerSheet(
            editions = uiState.editions,
            editionBookCounts = uiState.editionBookCounts,
            currentEditionSlug = uiState.preferences.editionSlug,
            onSelectEdition = onSelectEdition,
            onDismiss = { showEditionSheet = false },
        )
    }

    if (showTypographySheet) {
        ReaderReadingSettingsSheet(
            preferences = uiState.preferences,
            onFontScaleChange = onSetFontScale,
            onSetLineSpacing = onSetLineSpacing,
            onSetFlowingMode = onSetFlowingMode,
            onSetThemeMode = onSetThemeMode,
            onSetShowVerseNumbers = onSetShowVerseNumbers,
            onSetShowChapterHeadings = onSetShowChapterHeadings,
            onReplayOnboarding = {
                showTypographySheet = false
                onReplayOnboarding()
            },
            onDismiss = { showTypographySheet = false },
        )
    }
}

@Composable
private fun ActiveReadingPlanBanner(
    planContext: ActivePlanContext,
    onMarkComplete: () -> Unit,
) {
    Surface(
        color = MaterialTheme.colorScheme.secondaryContainer,
        contentColor = MaterialTheme.colorScheme.onSecondaryContainer,
        modifier = Modifier
            .fillMaxWidth()
            .testTag("reader_plan_banner"),
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 16.dp, vertical = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Column(modifier = Modifier.weight(1f)) {
                Text(
                    text = planContext.planTitle,
                    style = MaterialTheme.typography.labelMedium,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                Text(
                    text = "Day ${planContext.dayNumber} · ${planContext.dayLabel}",
                    style = tabularFiguresStyle(MaterialTheme.typography.titleSmall),
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
            if (planContext.isCompleted) {
                Surface(
                    shape = RoundedCornerShape(18.dp),
                    color = MaterialTheme.colorScheme.primaryContainer,
                    contentColor = MaterialTheme.colorScheme.onPrimaryContainer,
                    modifier = Modifier
                        .heightIn(min = 48.dp)
                        .testTag("reader_plan_completed_badge"),
                ) {
                    Row(
                        modifier = Modifier.padding(horizontal = 12.dp, vertical = 10.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(6.dp),
                    ) {
                        Icon(
                            imageVector = Icons.Rounded.CheckCircle,
                            contentDescription = "Reading completed",
                            modifier = Modifier.size(18.dp),
                        )
                        Text(
                            text = "Completed",
                            style = MaterialTheme.typography.labelLarge,
                        )
                    }
                }
            } else {
                FilledTonalButton(
                    onClick = onMarkComplete,
                    modifier = Modifier
                        .heightIn(min = 48.dp)
                        .testTag("reader_plan_complete_button"),
                ) {
                    Text(text = "Complete")
                }
            }
        }
    }
}

@Composable
private fun UnavailableInPreviewPane(
    payload: AibChapterPayload,
    translatedBookCount: Int,
    onSwitchToMainEdition: () -> Unit,
    onChooseBook: () -> Unit,
) {
    Box(
        modifier = Modifier
            .fillMaxSize()
            .padding(24.dp)
            .testTag("reader_unavailable_preview_panel"),
        contentAlignment = Alignment.Center,
    ) {
        Surface(
            shape = RoundedCornerShape(20.dp),
            color = MaterialTheme.colorScheme.surface,
            border = BorderStroke(1.dp, MaterialTheme.colorScheme.outlineVariant),
            modifier = Modifier.widthIn(max = 520.dp),
        ) {
            Column(
                modifier = Modifier.padding(24.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                Icon(
                    imageVector = Icons.Rounded.AutoStories,
                    contentDescription = null,
                    tint = MaterialTheme.colorScheme.primary,
                    modifier = Modifier.size(36.dp),
                )
                Text(
                    text = "${payload.book.name} ${payload.chapter} is not yet in ${payload.edition.shortCode}",
                    style = tabularFiguresStyle(MaterialTheme.typography.titleLarge),
                    textAlign = TextAlign.Center,
                )
                Text(
                    text = "${payload.edition.displayName} (${payload.edition.shortCode}) is a preview edition currently covering $translatedBookCount books. Switch to the Main Bible (AIBM) to continue reading ${payload.book.name} ${payload.chapter}.",
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    textAlign = TextAlign.Center,
                )
                Spacer(modifier = Modifier.height(4.dp))
                Button(
                    onClick = onSwitchToMainEdition,
                    modifier = Modifier
                        .fillMaxWidth()
                        .heightIn(min = 48.dp)
                        .testTag("reader_switch_to_aibm_button"),
                ) {
                    Text(text = "Switch to AIBM (Main Bible)")
                }
                TextButton(
                    onClick = onChooseBook,
                    modifier = Modifier
                        .heightIn(min = 48.dp)
                        .testTag("reader_unavailable_pick_book_button"),
                ) {
                    Text(text = "Browse available books")
                }
            }
        }
    }
}

@Composable
private fun EmptyMainChapterPane(
    payload: AibChapterPayload,
    onChooseBook: () -> Unit,
) {
    Box(
        modifier = Modifier
            .fillMaxSize()
            .padding(24.dp),
        contentAlignment = Alignment.Center,
    ) {
        Surface(
            shape = RoundedCornerShape(20.dp),
            color = MaterialTheme.colorScheme.surface,
            border = BorderStroke(1.dp, MaterialTheme.colorScheme.outlineVariant),
            modifier = Modifier.widthIn(max = 520.dp),
        ) {
            Column(
                modifier = Modifier.padding(24.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                Text(
                    text = "${payload.book.name} ${payload.chapter} is not yet translated",
                    style = tabularFiguresStyle(MaterialTheme.typography.titleLarge),
                    textAlign = TextAlign.Center,
                )
                Text(
                    text = "This chapter is not yet included in ${payload.edition.displayName} (${payload.edition.shortCode}).",
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    textAlign = TextAlign.Center,
                )
                OutlinedButton(
                    onClick = onChooseBook,
                    modifier = Modifier.heightIn(min = 48.dp),
                ) {
                    Text(text = "Choose another chapter")
                }
            }
        }
    }
}

@Composable
private fun ScriptureChapterPane(
    payload: AibChapterPayload,
    uiState: ReaderUiState,
    darkTheme: Boolean,
    onVerseClick: (AibVerse) -> Unit,
    onVerseLongClick: (AibVerse) -> Unit,
    onToggleVerseSelection: (AibVerse) -> Unit,
    onScrollToVerseConsumed: () -> Unit,
) {
    val listState = rememberLazyListState()
    val verses = payload.verses
    val flowingParagraphs = if (uiState.preferences.flowingMode) {
        verses.chunked(5)
    } else {
        emptyList()
    }

    LaunchedEffect(payload.edition.slug, payload.book.code, payload.chapter) {
        if (uiState.scrollToVerse == null) {
            listState.scrollToItem(0)
        }
    }

    LaunchedEffect(
        payload.edition.slug,
        payload.book.code,
        payload.chapter,
        uiState.scrollToVerse,
        uiState.preferences.showChapterHeadings,
    ) {
        val targetVerse = uiState.scrollToVerse ?: return@LaunchedEffect
        val headerOffset = if (uiState.preferences.showChapterHeadings) 1 else 0
        val targetItemIndex = if (uiState.preferences.flowingMode) {
            val paraIdx = flowingParagraphs.indexOfFirst { chunk -> chunk.any { it.verse == targetVerse } }
            if (paraIdx >= 0) paraIdx + headerOffset else 0
        } else {
            val verseIdx = verses.indexOfFirst { it.verse == targetVerse }
            if (verseIdx >= 0) verseIdx + headerOffset else 0
        }
        listState.animateScrollToItem(targetItemIndex)
        onScrollToVerseConsumed()
    }

    LazyColumn(
        state = listState,
        modifier = Modifier
            .fillMaxSize()
            .testTag("reader_scripture_list"),
        contentPadding = PaddingValues(
            start = 20.dp,
            top = 20.dp,
            end = 20.dp,
            bottom = if (uiState.selectedVerses.isNotEmpty()) 148.dp else 20.dp,
        ),
        verticalArrangement = Arrangement.spacedBy(if (uiState.preferences.flowingMode) 14.dp else 10.dp),
    ) {
        if (uiState.preferences.showChapterHeadings) {
            item(key = "chapter_header_${payload.edition.slug}_${payload.book.code}_${payload.chapter}") {
                CenteredMeasureBox {
                    Column(
                        modifier = Modifier.testTag("reader_chapter_heading"),
                        verticalArrangement = Arrangement.spacedBy(4.dp),
                    ) {
                        Text(
                            text = "${payload.book.name} ${payload.chapter}",
                            style = tabularFiguresStyle(MaterialTheme.typography.headlineMedium),
                            color = MaterialTheme.colorScheme.onBackground,
                        )
                        Text(
                            text = "${payload.edition.shortCode} · ${payload.edition.displayName}",
                            style = MaterialTheme.typography.labelMedium,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                        Spacer(modifier = Modifier.height(6.dp))
                    }
                }
            }
        }

        if (uiState.preferences.flowingMode) {
            items(
                items = flowingParagraphs,
                key = { chunk -> "para_${payload.book.code}_${payload.chapter}_${chunk.first().verse}" },
            ) { chunk ->
                CenteredMeasureBox {
                    FlowingParagraphItem(
                        verses = chunk,
                        uiState = uiState,
                        darkTheme = darkTheme,
                        onVerseClick = { verse ->
                            if (uiState.isSelectionMode) {
                                onToggleVerseSelection(verse)
                            } else {
                                onVerseClick(verse)
                            }
                        },
                    )
                }
            }
        } else {
            items(
                items = verses,
                key = { verse -> "verse_${verse.editionSlug}_${verse.bookCode}_${verse.chapter}_${verse.verse}" },
            ) { verse ->
                CenteredMeasureBox {
                    VerseRowItem(
                        verse = verse,
                        uiState = uiState,
                        darkTheme = darkTheme,
                        onVerseClick = {
                            if (uiState.isSelectionMode) {
                                onToggleVerseSelection(verse)
                            } else {
                                onVerseClick(verse)
                            }
                        },
                        onVerseLongClick = { onVerseLongClick(verse) },
                    )
                }
            }
        }

        if (payload.bracketedPericopes.isNotEmpty()) {
            item(key = "footnotes_divider_${payload.book.code}_${payload.chapter}") {
                CenteredMeasureBox {
                    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        Spacer(modifier = Modifier.height(8.dp))
                        HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)
                    }
                }
            }
            items(
                items = payload.bracketedPericopes,
                key = { fn -> "fn_${fn.bookCode}_${fn.chapter}_${fn.verseStart}_${fn.verseEnd}" },
            ) { footnote ->
                CenteredMeasureBox {
                    ManuscriptFootnoteItem(footnote = footnote)
                }
            }
        }
    }
}

@Composable
private fun CenteredMeasureBox(
    content: @Composable () -> Unit,
) {
    Box(
        modifier = Modifier.fillMaxWidth(),
        contentAlignment = Alignment.TopCenter,
    ) {
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .widthIn(max = 680.dp),
        ) {
            content()
        }
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun VerseRowItem(
    verse: AibVerse,
    uiState: ReaderUiState,
    darkTheme: Boolean,
    onVerseClick: () -> Unit,
    onVerseLongClick: () -> Unit,
) {
    val highlight = uiState.highlightsByVerse[verse.verse]
    val bookmark = uiState.bookmarksByVerse[verse.verse]
    val isSelected = verse.verse in uiState.selectedVerses
    val bodyStyle = scriptureBodyStyle(uiState.preferences.fontScale, uiState.preferences.lineSpacing)
    val supSize = (bodyStyle.fontSize.value * 0.66f).sp

    val annotated = buildAnnotatedString {
        if (uiState.preferences.showVerseNumbers) {
            withStyle(
                SpanStyle(
                    fontSize = supSize,
                    fontWeight = FontWeight.SemiBold,
                    baselineShift = BaselineShift.Superscript,
                    fontFeatureSettings = "tnum",
                    color = MaterialTheme.colorScheme.primary,
                ),
            ) {
                append("${verse.verse}\u00A0")
            }
        }
        val textStyle = if (highlight != null) {
            SpanStyle(background = AibHighlightColors.container(highlight.color, darkTheme))
        } else {
            SpanStyle()
        }
        withStyle(textStyle) {
            append(verse.text)
        }
    }

    val selectionShape = RoundedCornerShape(12.dp)
    val rowBackground = if (isSelected) {
        MaterialTheme.colorScheme.primaryContainer.copy(alpha = 0.42f)
    } else {
        Color.Transparent
    }
    val rowModifier = Modifier
        .fillMaxWidth()
        .clip(selectionShape)
        .background(rowBackground)
        .then(
            if (isSelected) {
                Modifier.border(
                    width = 1.dp,
                    color = MaterialTheme.colorScheme.primary.copy(alpha = 0.55f),
                    shape = selectionShape,
                )
            } else {
                Modifier
            },
        )
        .combinedClickable(
            onClick = onVerseClick,
            onLongClick = onVerseLongClick,
        )
        .padding(
            horizontal = if (uiState.isSelectionMode) 8.dp else 0.dp,
            vertical = if (uiState.isSelectionMode) 6.dp else 2.dp,
        )
        .semantics {
            if (uiState.isSelectionMode) {
                selected = isSelected
            }
        }
        .testTag("reader_verse_${verse.verse}")

    Row(
        modifier = rowModifier,
        verticalAlignment = Alignment.Top,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        if (uiState.isSelectionMode) {
            Icon(
                imageVector = if (isSelected) Icons.Rounded.CheckCircle else Icons.Outlined.Circle,
                contentDescription = if (isSelected) {
                    "Verse ${verse.verse} selected"
                } else {
                    "Select verse ${verse.verse}"
                },
                tint = if (isSelected) {
                    MaterialTheme.colorScheme.primary
                } else {
                    MaterialTheme.colorScheme.outline
                },
                modifier = Modifier
                    .padding(top = 4.dp)
                    .size(20.dp)
                    .testTag("reader_verse_checkbox_${verse.verse}"),
            )
        }
        Text(
            text = annotated,
            style = bodyStyle,
            color = MaterialTheme.colorScheme.onBackground,
            modifier = Modifier.weight(1f),
        )
        if (bookmark != null) {
            Icon(
                imageVector = Icons.Rounded.Bookmark,
                contentDescription = "Bookmarked verse ${verse.verse}",
                tint = MaterialTheme.colorScheme.primary,
                modifier = Modifier
                    .padding(top = 6.dp)
                    .size(16.dp)
                    .testTag("reader_verse_bookmark_${verse.verse}"),
            )
        }
    }
}

@Composable
private fun FlowingParagraphItem(
    verses: List<AibVerse>,
    uiState: ReaderUiState,
    darkTheme: Boolean,
    onVerseClick: (AibVerse) -> Unit,
) {
    val bodyStyle = scriptureBodyStyle(uiState.preferences.fontScale, uiState.preferences.lineSpacing)
    val supSize = (bodyStyle.fontSize.value * 0.66f).sp
    val bookmarkInlineId = "bookmark_icon"

    val inlineContent = mapOf(
        bookmarkInlineId to InlineTextContent(
            Placeholder(
                width = 14.sp,
                height = 14.sp,
                placeholderVerticalAlign = PlaceholderVerticalAlign.TextCenter,
            ),
        ) {
            Icon(
                imageVector = Icons.Rounded.Bookmark,
                contentDescription = null,
                tint = MaterialTheme.colorScheme.primary,
                modifier = Modifier.fillMaxSize(),
            )
        },
    )

    val selectionTint = MaterialTheme.colorScheme.primaryContainer.copy(alpha = 0.6f)
    val annotated: AnnotatedString = buildAnnotatedString {
        verses.forEachIndexed { index, verse ->
            val highlight = uiState.highlightsByVerse[verse.verse]
            val isBookmarked = uiState.bookmarksByVerse.containsKey(verse.verse)
            val isSelected = verse.verse in uiState.selectedVerses
            withLink(
                LinkAnnotation.Clickable(
                    tag = "verse_${verse.verse}",
                    linkInteractionListener = { onVerseClick(verse) },
                ),
            ) {
                if (uiState.preferences.showVerseNumbers) {
                    withStyle(
                        SpanStyle(
                            fontSize = supSize,
                            fontWeight = FontWeight.SemiBold,
                            baselineShift = BaselineShift.Superscript,
                            fontFeatureSettings = "tnum",
                            color = MaterialTheme.colorScheme.primary,
                        ),
                    ) {
                        append("${verse.verse}\u00A0")
                    }
                }
                if (isBookmarked) {
                    appendInlineContent(bookmarkInlineId, "[bookmark]")
                    append("\u00A0")
                }
                val textStyle = when {
                    isSelected -> SpanStyle(background = selectionTint)
                    highlight != null -> SpanStyle(
                        background = AibHighlightColors.container(highlight.color, darkTheme),
                    )
                    else -> SpanStyle()
                }
                withStyle(textStyle) {
                    append(verse.text)
                }
            }
            if (index < verses.lastIndex) {
                append(" ")
            }
        }
    }

    Text(
        text = annotated,
        inlineContent = inlineContent,
        style = bodyStyle,
        color = MaterialTheme.colorScheme.onBackground,
        modifier = Modifier
            .fillMaxWidth()
            .testTag("reader_flowing_para_${verses.first().verse}"),
    )
}

@Composable
private fun ReaderSelectionActionBar(
    selectedCount: Int,
    copiedFeedback: Boolean,
    onApplyHighlight: (HighlightColor) -> Unit,
    onClearHighlights: () -> Unit,
    onCopy: () -> Unit,
    onDone: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val countLabel = "$selectedCount ${if (selectedCount == 1) "verse" else "verses"}"
    Surface(
        modifier = modifier
            .fillMaxWidth()
            .widthIn(max = 600.dp)
            .testTag("reader_selection_bar"),
        shape = RoundedCornerShape(24.dp),
        color = MaterialTheme.colorScheme.surface,
        contentColor = MaterialTheme.colorScheme.onSurface,
        tonalElevation = 4.dp,
        shadowElevation = 6.dp,
        border = BorderStroke(1.dp, MaterialTheme.colorScheme.outlineVariant),
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 16.dp, vertical = 10.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Text(
                    text = countLabel,
                    style = tabularFiguresStyle(MaterialTheme.typography.titleSmall),
                    modifier = Modifier
                        .weight(1f)
                        .testTag("reader_selection_count"),
                )

                FilledTonalButton(
                    onClick = onCopy,
                    modifier = Modifier
                        .heightIn(min = 48.dp)
                        .testTag("reader_selection_copy_button"),
                ) {
                    Icon(
                        imageVector = if (copiedFeedback) Icons.Rounded.Check else Icons.Rounded.ContentCopy,
                        contentDescription = null,
                        modifier = Modifier.size(18.dp),
                    )
                    Spacer(modifier = Modifier.width(6.dp))
                    Text(text = if (copiedFeedback) "Copied" else "Copy")
                }

                TextButton(
                    onClick = onDone,
                    modifier = Modifier
                        .heightIn(min = 48.dp)
                        .testTag("reader_selection_done_button"),
                ) {
                    Text(text = "Done")
                }
            }

            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                HighlightColor.entries.forEach { color ->
                    Box(
                        modifier = Modifier
                            .requiredSize(48.dp)
                            .clip(CircleShape)
                            .border(1.dp, MaterialTheme.colorScheme.outlineVariant, CircleShape)
                            .clickable(role = Role.Button, onClick = { onApplyHighlight(color) })
                            .semantics {
                                contentDescription = "Highlight selected verses ${color.label}"
                            }
                            .testTag("reader_selection_highlight_${color.key}"),
                        contentAlignment = Alignment.Center,
                    ) {
                        Box(
                            modifier = Modifier
                                .size(32.dp)
                                .clip(CircleShape)
                                .background(AibHighlightColors.swatch(color)),
                        )
                    }
                }

                Spacer(modifier = Modifier.weight(1f))

                IconButton(
                    onClick = onClearHighlights,
                    modifier = Modifier
                        .sizeIn(minWidth = 48.dp, minHeight = 48.dp)
                        .testTag("reader_selection_clear_highlight_button"),
                ) {
                    Icon(
                        imageVector = Icons.Rounded.FormatColorReset,
                        contentDescription = "Clear highlights on selected verses",
                    )
                }
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun ReaderReadingSettingsSheet(
    preferences: ReaderPreferences,
    onFontScaleChange: (Float) -> Unit,
    onSetLineSpacing: (ReaderLineSpacing) -> Unit,
    onSetFlowingMode: (Boolean) -> Unit,
    onSetThemeMode: (ThemeMode) -> Unit,
    onSetShowVerseNumbers: (Boolean) -> Unit,
    onSetShowChapterHeadings: (Boolean) -> Unit,
    onReplayOnboarding: () -> Unit,
    onDismiss: () -> Unit,
) {
    val sheetState = rememberBottomSheetState(
        initialValue = SheetValue.Hidden,
        enabledValues = setOf(SheetValue.Hidden, SheetValue.Expanded),
    )
    val sliderState = rememberSliderState(
        value = preferences.fontScale,
        trackRange = MIN_READER_FONT_SCALE..MAX_READER_FONT_SCALE,
    )
    val uriHandler = LocalUriHandler.current

    LaunchedEffect(preferences.fontScale) {
        if (abs(sliderState.value - preferences.fontScale) > 0.005f) {
            sliderState.value = preferences.fontScale
        }
    }

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = sheetState,
        containerColor = MaterialTheme.colorScheme.surface,
        modifier = Modifier.testTag("reader_typography_sheet"),
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 20.dp)
                .padding(bottom = 28.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    text = "Reading Settings",
                    style = MaterialTheme.typography.titleLarge,
                    modifier = Modifier.weight(1f),
                )
                IconButton(
                    onClick = onDismiss,
                    modifier = Modifier
                        .sizeIn(minWidth = 48.dp, minHeight = 48.dp)
                        .testTag("typography_close_button"),
                ) {
                    Icon(
                        imageVector = Icons.Rounded.Close,
                        contentDescription = "Close reading settings",
                    )
                }
            }

            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(
                        text = "Text Size",
                        style = MaterialTheme.typography.titleMedium,
                        modifier = Modifier.weight(1f),
                    )
                    Text(
                        text = "${(preferences.fontScale * 100f).roundToInt()}%",
                        style = tabularFiguresStyle(MaterialTheme.typography.labelMedium),
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }

                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    IconButton(
                        onClick = {
                            onFontScaleChange((preferences.fontScale - 0.1f).coerceAtLeast(MIN_READER_FONT_SCALE))
                        },
                        enabled = preferences.fontScale > MIN_READER_FONT_SCALE + 0.01f,
                        modifier = Modifier
                            .sizeIn(minWidth = 48.dp, minHeight = 48.dp)
                            .testTag("typography_font_decrease_button"),
                    ) {
                        Icon(
                            imageVector = Icons.Rounded.Remove,
                            contentDescription = "Decrease text size",
                        )
                    }

                    Slider(
                        state = sliderState,
                        onValueChange = { value ->
                            sliderState.value = value
                            onFontScaleChange(value)
                        },
                        modifier = Modifier
                            .weight(1f)
                            .testTag("typography_font_slider"),
                    )

                    IconButton(
                        onClick = {
                            onFontScaleChange((preferences.fontScale + 0.1f).coerceAtMost(MAX_READER_FONT_SCALE))
                        },
                        enabled = preferences.fontScale < MAX_READER_FONT_SCALE - 0.01f,
                        modifier = Modifier
                            .sizeIn(minWidth = 48.dp, minHeight = 48.dp)
                            .testTag("typography_font_increase_button"),
                    ) {
                        Icon(
                            imageVector = Icons.Rounded.Add,
                            contentDescription = "Increase text size",
                        )
                    }
                }

                Surface(
                    shape = RoundedCornerShape(12.dp),
                    color = MaterialTheme.colorScheme.surfaceVariant,
                    modifier = Modifier.fillMaxWidth(),
                ) {
                    Text(
                        text = "In the beginning the Word already existed.",
                        style = scriptureBodyStyle(preferences.fontScale, preferences.lineSpacing),
                        color = MaterialTheme.colorScheme.onSurface,
                        modifier = Modifier.padding(14.dp),
                    )
                }
            }

            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(
                    text = "Layout",
                    style = MaterialTheme.typography.titleMedium,
                )
                SingleChoiceSegmentedButtonRow(modifier = Modifier.fillMaxWidth()) {
                    val layoutOptions = listOf(false to "Verse by verse", true to "Flowing")
                    layoutOptions.forEachIndexed { index, (flowing, label) ->
                        SegmentedButton(
                            selected = preferences.flowingMode == flowing,
                            onClick = { onSetFlowingMode(flowing) },
                            shape = SegmentedButtonDefaults.itemShape(
                                index = index,
                                count = layoutOptions.size,
                            ),
                            modifier = Modifier.testTag(
                                if (flowing) "typography_layout_flowing" else "typography_layout_verse",
                            ),
                        ) {
                            Text(
                                text = label,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                        }
                    }
                }
            }

            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(
                    text = "Theme",
                    style = MaterialTheme.typography.titleMedium,
                )
                SingleChoiceSegmentedButtonRow(modifier = Modifier.fillMaxWidth()) {
                    val themeOptions = listOf(
                        ThemeMode.SYSTEM to "System",
                        ThemeMode.LIGHT to "Light",
                        ThemeMode.DARK to "Dark",
                    )
                    themeOptions.forEachIndexed { index, (mode, label) ->
                        SegmentedButton(
                            selected = preferences.themeMode == mode,
                            onClick = { onSetThemeMode(mode) },
                            shape = SegmentedButtonDefaults.itemShape(
                                index = index,
                                count = themeOptions.size,
                            ),
                            modifier = Modifier.testTag("typography_theme_${mode.key}"),
                        ) {
                            Text(
                                text = label,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                        }
                    }
                }
            }

            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(
                    text = "Line Spacing",
                    style = MaterialTheme.typography.titleMedium,
                )
                SingleChoiceSegmentedButtonRow(modifier = Modifier.fillMaxWidth()) {
                    val spacingOptions = ReaderLineSpacing.entries
                    spacingOptions.forEachIndexed { index, spacing ->
                        SegmentedButton(
                            selected = preferences.lineSpacing == spacing,
                            onClick = { onSetLineSpacing(spacing) },
                            shape = SegmentedButtonDefaults.itemShape(
                                index = index,
                                count = spacingOptions.size,
                            ),
                            icon = {},
                            modifier = Modifier.testTag("typography_spacing_${spacing.storageKey}"),
                        ) {
                            Text(
                                text = spacing.label,
                                style = MaterialTheme.typography.labelMedium,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                        }
                    }
                }
            }

            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(
                    text = "Clean Reading",
                    style = MaterialTheme.typography.titleMedium,
                )
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .heightIn(min = 48.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.SpaceBetween,
                ) {
                    Text(
                        text = "Show Verse Numbers",
                        style = MaterialTheme.typography.bodyLarge,
                        modifier = Modifier.weight(1f),
                    )
                    Switch(
                        checked = preferences.showVerseNumbers,
                        onCheckedChange = onSetShowVerseNumbers,
                        modifier = Modifier.testTag("typography_show_verse_numbers_switch"),
                    )
                }
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .heightIn(min = 48.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.SpaceBetween,
                ) {
                    Text(
                        text = "Show Chapter Headings",
                        style = MaterialTheme.typography.bodyLarge,
                        modifier = Modifier.weight(1f),
                    )
                    Switch(
                        checked = preferences.showChapterHeadings,
                        onCheckedChange = onSetShowChapterHeadings,
                        modifier = Modifier.testTag("typography_show_chapter_headings_switch"),
                    )
                }
            }

            HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)

            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(
                    text = "About & Licensing",
                    style = MaterialTheme.typography.titleMedium,
                )
                Text(
                    text = "CC0 1.0 Public Domain",
                    style = MaterialTheme.typography.labelLarge,
                    color = MaterialTheme.colorScheme.primary,
                )
                Text(
                    text = "Axiom Interpretive Bible is dedicated to the CC0 1.0 Universal Public Domain. Copy, quote, print, and share Scripture freely with zero copyright restrictions.",
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
                TextButton(
                    onClick = { uriHandler.openUri("https://aibproject.org") },
                    modifier = Modifier
                        .heightIn(min = 48.dp)
                        .testTag("typography_about_website_link"),
                ) {
                    Icon(
                        imageVector = Icons.Rounded.Language,
                        contentDescription = null,
                        modifier = Modifier.size(18.dp),
                    )
                    Spacer(modifier = Modifier.width(6.dp))
                    Text(text = "https://aibproject.org")
                }
                OutlinedButton(
                    onClick = onReplayOnboarding,
                    modifier = Modifier
                        .fillMaxWidth()
                        .heightIn(min = 48.dp)
                        .testTag("typography_replay_onboarding_button"),
                ) {
                    Icon(
                        imageVector = Icons.Rounded.AutoStories,
                        contentDescription = null,
                        modifier = Modifier.size(18.dp),
                    )
                    Spacer(modifier = Modifier.width(8.dp))
                    Text(text = "Replay Welcome Guide")
                }
            }

            Spacer(modifier = Modifier.height(4.dp))
        }
    }
}

@Composable
private fun ManuscriptFootnoteItem(footnote: AibBracketFootnote) {
    val rangeLabel = if (footnote.verseStart == footnote.verseEnd) {
        "${footnote.verseStart}"
    } else {
        "${footnote.verseStart}–${footnote.verseEnd}"
    }
    val annotated = buildAnnotatedString {
        withStyle(
            SpanStyle(
                color = MaterialTheme.colorScheme.primary,
                fontWeight = FontWeight.SemiBold,
                fontFeatureSettings = "tnum",
            ),
        ) {
            append("* $rangeLabel: ")
        }
        append(footnote.footnoteText)
    }
    Text(
        text = annotated,
        style = MaterialTheme.typography.bodyMedium,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
        modifier = Modifier
            .fillMaxWidth()
            .padding(vertical = 4.dp)
            .testTag("reader_footnote_${footnote.verseStart}_${footnote.verseEnd}"),
    )
}
