package org.aibproject.android.ui.reader

import android.content.ClipData
import android.content.ClipboardManager
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.detectTapGestures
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
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.InlineTextContent
import androidx.compose.foundation.text.appendInlineContent
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowLeft
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowRight
import androidx.compose.material.icons.outlined.BookmarkAdd
import androidx.compose.material.icons.outlined.Checklist
import androidx.compose.material.icons.outlined.Circle
import androidx.compose.material.icons.rounded.AutoStories
import androidx.compose.material.icons.rounded.Bookmark
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.ContentCopy
import androidx.compose.material.icons.rounded.FormatColorReset
import androidx.compose.material.icons.rounded.KeyboardArrowDown
import androidx.compose.material.icons.rounded.KeyboardArrowUp
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material.icons.rounded.Tune
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChange
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalViewConfiguration
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.text
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.Placeholder
import androidx.compose.ui.text.PlaceholderVerticalAlign
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import org.aibproject.android.model.AibBracketFootnote
import org.aibproject.android.model.AibChapterPayload
import org.aibproject.android.model.AibSearchHit
import org.aibproject.android.model.AibVerse
import org.aibproject.android.model.HighlightColor
import org.aibproject.android.model.MAIN_EDITION_CODE
import org.aibproject.android.model.ReaderLineSpacing
import org.aibproject.android.model.ThemeMode
import org.aibproject.android.ui.theme.AibHighlightColors
import org.aibproject.android.ui.theme.scriptureBodyStyle
import org.aibproject.android.ui.theme.tabularFiguresStyle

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
        onStartTextSelection = viewModel::startTextSelection,
        onUpdateTextSelection = viewModel::updateTextSelection,
        onApplyHighlightToTextSelection = viewModel::applyHighlightToTextSelection,
        onClearTextSelection = viewModel::clearTextSelection,
        onPreviousSearchHit = viewModel::goPreviousSearchHit,
        onNextSearchHit = viewModel::goNextSearchHit,
        onRecenterSearchArrival = viewModel::recenterSearchArrival,
        onDismissSearchArrival = viewModel::dismissSearchArrival,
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
    onStartTextSelection: (VerseCharPoint, VerseCharPoint) -> Unit = { _, _ -> },
    onUpdateTextSelection: (VerseCharPoint, VerseCharPoint) -> Unit = { _, _ -> },
    onApplyHighlightToTextSelection: (HighlightColor?) -> Unit = {},
    onClearTextSelection: () -> Unit = {},
    onPreviousSearchHit: () -> Unit = {},
    onNextSearchHit: () -> Unit = {},
    onRecenterSearchArrival: () -> Unit = {},
    onDismissSearchArrival: () -> Unit = {},
    onReplayOnboarding: () -> Unit = {},
) {
    var showBookChapterSheet by rememberSaveable { mutableStateOf(false) }
    var showEditionSheet by rememberSaveable { mutableStateOf(false) }
    var showTypographySheet by rememberSaveable { mutableStateOf(false) }
    var copiedSelectionFeedback by remember { mutableStateOf(false) }

    val snackbarHostState = remember { SnackbarHostState() }
    val scope = rememberCoroutineScope()
    val context = LocalContext.current

    LaunchedEffect(uiState.selectedVerses, uiState.textSelection) {
        if (uiState.selectedVerses.isEmpty() && uiState.textSelection == null) {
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
                            shape = RoundedCornerShape(22.dp),
                            color = MaterialTheme.colorScheme.surfaceVariant,
                            contentColor = MaterialTheme.colorScheme.onSurface,
                            modifier = Modifier
                                .weight(1f, fill = false)
                                .heightIn(min = 48.dp)
                                .semantics {
                                    text = AnnotatedString("$currentBookName $currentChapter")
                                }
                                .testTag("reader_book_chapter_button"),
                        ) {
                            Row(
                                modifier = Modifier.padding(horizontal = 12.dp, vertical = 10.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(3.dp),
                            ) {
                                Text(
                                    text = currentBookName,
                                    style = tabularFiguresStyle(MaterialTheme.typography.titleMedium).copy(
                                        fontSize = 18.sp,
                                        fontWeight = FontWeight.SemiBold,
                                    ),
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                    modifier = Modifier
                                        .weight(1f, fill = false)
                                        .clearAndSetSemantics {},
                                )
                                Text(
                                    text = " $currentChapter",
                                    style = tabularFiguresStyle(MaterialTheme.typography.titleMedium).copy(
                                        fontSize = 18.sp,
                                        fontWeight = FontWeight.SemiBold,
                                    ),
                                    maxLines = 1,
                                    softWrap = false,
                                    modifier = Modifier.clearAndSetSemantics {},
                                )
                                Icon(
                                    imageVector = Icons.Rounded.KeyboardArrowDown,
                                    contentDescription = "Choose book and chapter",
                                    modifier = Modifier.requiredSize(20.dp),
                                )
                            }
                        }

                        Surface(
                            onClick = { showEditionSheet = true },
                            shape = RoundedCornerShape(20.dp),
                            color = MaterialTheme.colorScheme.primaryContainer,
                            contentColor = MaterialTheme.colorScheme.onPrimaryContainer,
                            modifier = Modifier
                                .heightIn(min = 44.dp)
                                .testTag("reader_edition_button"),
                        ) {
                            Row(
                                modifier = Modifier.padding(horizontal = 9.dp, vertical = 8.dp),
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

            val searchCtx = uiState.searchArrivalContext
            val searchHit = searchCtx?.currentHit
            if (searchCtx != null &&
                searchHit != null &&
                searchHit.bookCode == payload?.book?.code &&
                searchHit.chapter == payload.chapter
            ) {
                SearchArrivalGuidanceBanner(
                    context = searchCtx,
                    hit = searchHit,
                    onRecenter = onRecenterSearchArrival,
                    onPreviousHit = onPreviousSearchHit,
                    onNextHit = onNextSearchHit,
                    onDismiss = onDismissSearchArrival,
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
                            onPreviousChapter = onPreviousChapter,
                            onNextChapter = onNextChapter,
                            onVerseClick = onVerseClick,
                            onToggleVerseSelection = onToggleVerseSelection,
                            onStartTextSelection = onStartTextSelection,
                            onUpdateTextSelection = onUpdateTextSelection,
                            onClearTextSelection = onClearTextSelection,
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
                    val activeTextSel = uiState.textSelection?.takeIf { !it.isEmpty }
                    if (activeTextSel != null) {
                        val rangeLabel = uiState.selectedTextRangeLabel() ?: "Selected text"
                        val anchorVerse = uiState.selectedTextAnchorVerse()
                        ReaderSelectionActionBar(
                            label = rangeLabel,
                            copiedFeedback = copiedSelectionFeedback,
                            onApplyHighlight = { color -> onApplyHighlightToTextSelection(color) },
                            onClearHighlights = { onApplyHighlightToTextSelection(null) },
                            onCopy = {
                                val citation = uiState.formatSelectedTextCitation()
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
                            onBookmark = anchorVerse?.let { verse ->
                                {
                                    onClearTextSelection()
                                    onVerseClick(verse)
                                }
                            },
                            onDone = onClearTextSelection,
                            modifier = Modifier.padding(horizontal = 16.dp, vertical = 12.dp),
                        )
                    } else if (uiState.selectedVerses.isNotEmpty()) {
                        val selectedCount = uiState.selectedVerses.size
                        ReaderSelectionActionBar(
                            label = "$selectedCount ${if (selectedCount == 1) "verse" else "verses"}",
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
                            onBookmark = null,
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
        ReaderTypographySheet(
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
private fun SearchArrivalGuidanceBanner(
    context: SearchArrivalContext,
    hit: AibSearchHit,
    onRecenter: () -> Unit,
    onPreviousHit: () -> Unit,
    onNextHit: () -> Unit,
    onDismiss: () -> Unit,
) {
    Surface(
        color = MaterialTheme.colorScheme.surfaceVariant,
        contentColor = MaterialTheme.colorScheme.onSurface,
        modifier = Modifier
            .fillMaxWidth()
            .testTag("reader_search_arrival_banner"),
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(start = 16.dp, end = 4.dp, top = 4.dp, bottom = 4.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            Row(
                modifier = Modifier
                    .weight(1f)
                    .heightIn(min = 48.dp)
                    .clickable(onClick = onRecenter)
                    .testTag("reader_search_arrival_recenter_button"),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Icon(
                    imageVector = Icons.Rounded.Search,
                    contentDescription = null,
                    tint = MaterialTheme.colorScheme.primary,
                    modifier = Modifier.size(18.dp),
                )
                Column {
                    val countSuffix = if (context.hits.size > 1) {
                        " \u00B7 ${context.currentIndex + 1} of ${context.hits.size}"
                    } else {
                        ""
                    }
                    Text(
                        text = "\"${context.query}\"$countSuffix",
                        style = tabularFiguresStyle(MaterialTheme.typography.labelMedium),
                        color = MaterialTheme.colorScheme.primary,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                    Text(
                        text = "${hit.bookName} ${hit.chapter}:${hit.verse}",
                        style = tabularFiguresStyle(MaterialTheme.typography.titleSmall),
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }

            if (context.hits.size > 1) {
                IconButton(
                    onClick = onPreviousHit,
                    enabled = context.canGoPreviousHit,
                    modifier = Modifier
                        .size(48.dp)
                        .testTag("reader_search_arrival_prev_button"),
                ) {
                    Icon(
                        imageVector = Icons.Rounded.KeyboardArrowUp,
                        contentDescription = "Previous search match",
                    )
                }
                IconButton(
                    onClick = onNextHit,
                    enabled = context.canGoNextHit,
                    modifier = Modifier
                        .size(48.dp)
                        .testTag("reader_search_arrival_next_button"),
                ) {
                    Icon(
                        imageVector = Icons.Rounded.KeyboardArrowDown,
                        contentDescription = "Next search match",
                    )
                }
            }

            IconButton(
                onClick = onDismiss,
                modifier = Modifier
                    .size(48.dp)
                    .testTag("reader_search_arrival_dismiss_button"),
            ) {
                Icon(
                    imageVector = Icons.Rounded.Close,
                    contentDescription = "Dismiss search guidance",
                )
            }
        }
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
    onPreviousChapter: () -> Unit,
    onNextChapter: () -> Unit,
    onVerseClick: (AibVerse) -> Unit,
    onToggleVerseSelection: (AibVerse) -> Unit,
    onStartTextSelection: (VerseCharPoint, VerseCharPoint) -> Unit,
    onUpdateTextSelection: (VerseCharPoint, VerseCharPoint) -> Unit,
    onClearTextSelection: () -> Unit,
    onScrollToVerseConsumed: () -> Unit,
) {
    val listState = rememberLazyListState()
    val verses = payload.verses
    val flowingParagraphs = if (uiState.preferences.flowingMode) {
        verses.chunked(5)
    } else {
        emptyList()
    }
    val selectionRegistry = remember(
        payload.edition.slug,
        payload.book.code,
        payload.chapter,
        uiState.preferences.flowingMode,
    ) {
        ChapterSelectionRegistry()
    }

    fun targetItemIndexForVerse(targetVerse: Int): Int =
        if (uiState.preferences.flowingMode) {
            val paraIdx = flowingParagraphs.indexOfFirst { chunk -> chunk.any { it.verse == targetVerse } }
            if (paraIdx >= 0) paraIdx else 0
        } else {
            val verseIdx = verses.indexOfFirst { it.verse == targetVerse }
            if (verseIdx >= 0) verseIdx else 0
        }

    LaunchedEffect(payload.edition.slug, payload.book.code, payload.chapter) {
        val pendingReq = uiState.scrollRequest
        val hasMatchingPendingScroll = pendingReq != null &&
            (pendingReq.editionSlug == null || pendingReq.editionSlug == payload.edition.slug) &&
            pendingReq.bookCode == payload.book.code &&
            pendingReq.chapter == payload.chapter
        if (!hasMatchingPendingScroll) {
            listState.scrollToItem(0)
        }
    }

    LaunchedEffect(
        payload.edition.slug,
        payload.book.code,
        payload.chapter,
        uiState.scrollRequest?.triggerId,
    ) {
        val req = uiState.scrollRequest ?: return@LaunchedEffect
        val matchesChapter = (req.editionSlug == null || req.editionSlug == payload.edition.slug) &&
            req.bookCode == payload.book.code &&
            req.chapter == payload.chapter
        if (!matchesChapter) return@LaunchedEffect

        val targetItemIndex = targetItemIndexForVerse(req.verse)
        try {
            listState.animateScrollToItem(targetItemIndex)
        } finally {
            onScrollToVerseConsumed()
        }
    }

    val typographyReflowKey = remember(
        payload.edition.slug,
        payload.book.code,
        payload.chapter,
        uiState.preferences.flowingMode,
        uiState.preferences.fontScale,
        uiState.preferences.lineSpacing,
        uiState.preferences.showVerseNumbers,
    ) {
        listOf(
            payload.edition.slug,
            payload.book.code,
            payload.chapter,
            uiState.preferences.flowingMode,
            uiState.preferences.fontScale,
            uiState.preferences.lineSpacing,
            uiState.preferences.showVerseNumbers,
        )
    }
    var lastTypographyChapter by remember { mutableStateOf<Triple<String, String, Int>?>(null) }
    var lastTypographyReflowKey by remember { mutableStateOf<List<Any>?>(null) }

    LaunchedEffect(typographyReflowKey) {
        val currentChapter = Triple(payload.edition.slug, payload.book.code, payload.chapter)
        val sameChapterReflow = lastTypographyChapter == currentChapter &&
            lastTypographyReflowKey != null &&
            lastTypographyReflowKey != typographyReflowKey
        lastTypographyChapter = currentChapter
        lastTypographyReflowKey = typographyReflowKey

        val pinnedVerse = uiState.focusedVerse
        if (sameChapterReflow && pinnedVerse != null && uiState.scrollRequest == null) {
            listState.scrollToItem(targetItemIndexForVerse(pinnedVerse))
        }
    }

    val hasSelectionBar = uiState.selectedVerses.isNotEmpty() ||
        (uiState.textSelection != null && !uiState.textSelection.isEmpty)
    val swipeEnabled = !uiState.isSelectionMode && uiState.textSelection == null
    val density = LocalDensity.current
    val viewConfig = LocalViewConfiguration.current
    val swipeThresholdPx = with(density) { 64.dp.toPx() }
    val currentCanPrev by rememberUpdatedState(uiState.canGoPreviousChapter)
    val currentCanNext by rememberUpdatedState(uiState.canGoNextChapter)
    val currentOnPrev by rememberUpdatedState(onPreviousChapter)
    val currentOnNext by rememberUpdatedState(onNextChapter)
    val currentSwipeEnabled by rememberUpdatedState(swipeEnabled)

    Box(
        modifier = Modifier
            .fillMaxSize()
            .pointerInput(Unit) {
                awaitEachGesture {
                    awaitFirstDown(requireUnconsumed = false, pass = PointerEventPass.Initial)
                    if (!currentSwipeEnabled) return@awaitEachGesture

                    var totalDx = 0f
                    var totalDy = 0f
                    var lockedHorizontal = false
                    var rejected = false

                    while (true) {
                        val event = awaitPointerEvent(PointerEventPass.Initial)
                        val change = event.changes.firstOrNull() ?: break
                        if (!change.pressed) break

                        if (!currentSwipeEnabled) {
                            rejected = true
                            break
                        }

                        val delta = change.positionChange()
                        totalDx += delta.x
                        totalDy += delta.y

                        if (!lockedHorizontal) {
                            val absDx = kotlin.math.abs(totalDx)
                            val absDy = kotlin.math.abs(totalDy)
                            if (absDy > viewConfig.touchSlop && absDy >= absDx) {
                                rejected = true
                                break
                            }
                            if (absDx > viewConfig.touchSlop * 1.4f && absDx > absDy * 1.65f) {
                                if ((totalDx < 0f && !currentCanNext) || (totalDx > 0f && !currentCanPrev)) {
                                    rejected = true
                                    break
                                }
                                lockedHorizontal = true
                            }
                        }

                        if (lockedHorizontal) {
                            change.consume()
                        }
                    }

                    if (!rejected && lockedHorizontal && currentSwipeEnabled) {
                        if (totalDx <= -swipeThresholdPx && currentCanNext) {
                            currentOnNext()
                        } else if (totalDx >= swipeThresholdPx && currentCanPrev) {
                            currentOnPrev()
                        }
                    }
                }
            },
    ) {
        LazyColumn(
            state = listState,
            modifier = Modifier
                .fillMaxSize()
                .testTag("reader_scripture_list"),
            contentPadding = PaddingValues(
                start = 20.dp,
                top = 16.dp,
                end = 20.dp,
                bottom = if (hasSelectionBar) 160.dp else 24.dp,
            ),
            verticalArrangement = Arrangement.spacedBy(if (uiState.preferences.flowingMode) 16.dp else 10.dp),
        ) {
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
                            selectionRegistry = selectionRegistry,
                            onVerseClick = { verse ->
                                if (uiState.textSelection != null) {
                                    onClearTextSelection()
                                } else if (uiState.isSelectionMode) {
                                    onToggleVerseSelection(verse)
                                } else {
                                    onVerseClick(verse)
                                }
                            },
                            onStartTextSelection = onStartTextSelection,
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
                            selectionRegistry = selectionRegistry,
                            onVerseClick = {
                                if (uiState.textSelection != null) {
                                    onClearTextSelection()
                                } else if (uiState.isSelectionMode) {
                                    onToggleVerseSelection(verse)
                                } else {
                                    onVerseClick(verse)
                                }
                            },
                            onStartTextSelection = onStartTextSelection,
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

        val activeTextSelection = uiState.textSelection?.takeIf { !it.isEmpty }
        if (activeTextSelection != null) {
            SelectionDragHandlesOverlay(
                selection = activeTextSelection,
                registry = selectionRegistry,
                onUpdateSelection = onUpdateTextSelection,
                modifier = Modifier.fillMaxSize(),
            )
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

@Composable
private fun VerseRowItem(
    verse: AibVerse,
    uiState: ReaderUiState,
    darkTheme: Boolean,
    selectionRegistry: ChapterSelectionRegistry,
    onVerseClick: () -> Unit,
    onStartTextSelection: (VerseCharPoint, VerseCharPoint) -> Unit,
) {
    val bookmark = uiState.bookmarksByVerse[verse.verse]
    val isSelected = verse.verse in uiState.selectedVerses
    val bodyStyle = scriptureBodyStyle(uiState.preferences.fontScale, uiState.preferences.lineSpacing)
    val supSize = (bodyStyle.fontSize.value * 0.66f).sp
    val blockKey = "verse_${verse.verse}"

    val styled = buildStyledScriptureText(
        verses = listOf(verse),
        showVerseNumbers = uiState.preferences.showVerseNumbers,
        supSize = supSize,
        verseNumberColor = MaterialTheme.colorScheme.primary,
        highlightsByVerse = uiState.highlightsByVerse,
        darkTheme = darkTheme,
        checklistSelectedVerses = emptySet(),
        checklistSelectionTint = Color.Transparent,
        textSelection = uiState.textSelection,
        textSelectionTint = MaterialTheme.colorScheme.primary.copy(alpha = if (darkTheme) 0.34f else 0.24f),
        focusedVerse = uiState.focusedVerse,
        focusedSearchTerms = uiState.activeFocusedSearchTerms,
        focusedVerseWash = MaterialTheme.colorScheme.primary.copy(alpha = 0.16f),
        focusedTermFill = MaterialTheme.colorScheme.primary.copy(alpha = 0.36f),
    )

    var layoutResult by remember { mutableStateOf<TextLayoutResult?>(null) }
    val currentMappings by rememberUpdatedState(styled.mappings)
    val currentOnVerseClick by rememberUpdatedState(onVerseClick)
    val currentOnStartSelection by rememberUpdatedState(onStartTextSelection)

    DisposableEffect(selectionRegistry, blockKey) {
        onDispose {
            selectionRegistry.unregister(blockKey)
        }
    }

    val selectionShape = RoundedCornerShape(12.dp)
    val rowModifier = Modifier
        .fillMaxWidth()
        .then(
            if (isSelected) {
                Modifier
                    .clip(selectionShape)
                    .background(MaterialTheme.colorScheme.primaryContainer.copy(alpha = 0.42f))
                    .border(
                        width = 1.dp,
                        color = MaterialTheme.colorScheme.primary.copy(alpha = 0.55f),
                        shape = selectionShape,
                    )
            } else {
                Modifier
            },
        )
        .padding(
            horizontal = if (uiState.isSelectionMode) 8.dp else 0.dp,
            vertical = if (uiState.isSelectionMode) 6.dp else 4.dp,
        )
        .semantics(mergeDescendants = true) {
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
                    .clickable(onClick = onVerseClick)
                    .testTag("reader_verse_checkbox_${verse.verse}"),
            )
        }
        Text(
            text = styled.annotated,
            style = bodyStyle,
            color = MaterialTheme.colorScheme.onBackground,
            onTextLayout = { result ->
                layoutResult = result
                selectionRegistry.updateLayout(blockKey, result, currentMappings)
            },
            modifier = Modifier
                .weight(1f)
                .onGloballyPositioned { coords ->
                    selectionRegistry.updatePosition(blockKey, coords.positionInRoot())
                }
                .pointerInput(verse.verse) {
                    detectTapGestures(
                        onTap = { currentOnVerseClick() },
                        onLongPress = { offset ->
                            val layout = layoutResult ?: return@detectTapGestures
                            val annotatedIdx = layout.getOffsetForPosition(offset)
                            val point = mapAnnotatedOffsetToVersePoint(annotatedIdx, currentMappings)
                                ?: VerseCharPoint(verse.verse, 0)
                            val bounds = wordBoundsAt(verse.text, point.charOffset)
                            currentOnStartSelection(
                                VerseCharPoint(verse.verse, bounds.first),
                                VerseCharPoint(verse.verse, bounds.last),
                            )
                        },
                    )
                },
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
    selectionRegistry: ChapterSelectionRegistry,
    onVerseClick: (AibVerse) -> Unit,
    onStartTextSelection: (VerseCharPoint, VerseCharPoint) -> Unit,
) {
    val bodyStyle = scriptureBodyStyle(uiState.preferences.fontScale, uiState.preferences.lineSpacing)
    val supSize = (bodyStyle.fontSize.value * 0.66f).sp
    val bookmarkInlineId = "bookmark_icon"
    val blockKey = "para_${verses.first().verse}"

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

    val styled = buildStyledScriptureText(
        verses = verses,
        showVerseNumbers = uiState.preferences.showVerseNumbers,
        supSize = supSize,
        verseNumberColor = MaterialTheme.colorScheme.primary,
        highlightsByVerse = uiState.highlightsByVerse,
        darkTheme = darkTheme,
        checklistSelectedVerses = uiState.selectedVerses,
        checklistSelectionTint = MaterialTheme.colorScheme.primaryContainer.copy(alpha = 0.6f),
        textSelection = uiState.textSelection,
        textSelectionTint = MaterialTheme.colorScheme.primary.copy(alpha = if (darkTheme) 0.34f else 0.24f),
        bookmarkedVerses = uiState.bookmarksByVerse.keys,
        bookmarkInlineId = bookmarkInlineId,
        appendInlineBookmark = { appendInlineContent(bookmarkInlineId, "[bookmark]") },
        focusedVerse = uiState.focusedVerse,
        focusedSearchTerms = uiState.activeFocusedSearchTerms,
        focusedVerseWash = MaterialTheme.colorScheme.primary.copy(alpha = 0.16f),
        focusedTermFill = MaterialTheme.colorScheme.primary.copy(alpha = 0.36f),
    )

    var layoutResult by remember { mutableStateOf<TextLayoutResult?>(null) }
    val currentMappings by rememberUpdatedState(styled.mappings)
    val currentOnVerseClick by rememberUpdatedState(onVerseClick)
    val currentOnStartSelection by rememberUpdatedState(onStartTextSelection)

    DisposableEffect(selectionRegistry, blockKey) {
        onDispose {
            selectionRegistry.unregister(blockKey)
        }
    }

    Text(
        text = styled.annotated,
        inlineContent = inlineContent,
        style = bodyStyle,
        color = MaterialTheme.colorScheme.onBackground,
        onTextLayout = { result ->
            layoutResult = result
            selectionRegistry.updateLayout(blockKey, result, currentMappings)
        },
        modifier = Modifier
            .fillMaxWidth()
            .onGloballyPositioned { coords ->
                selectionRegistry.updatePosition(blockKey, coords.positionInRoot())
            }
            .pointerInput(blockKey) {
                detectTapGestures(
                    onTap = { offset ->
                        val layout = layoutResult ?: return@detectTapGestures
                        val annotatedIdx = layout.getOffsetForPosition(offset)
                        val tappedVerse = findVerseAtAnnotatedOffset(annotatedIdx, currentMappings)
                            ?: verses.firstOrNull()
                            ?: return@detectTapGestures
                        currentOnVerseClick(tappedVerse)
                    },
                    onLongPress = { offset ->
                        val layout = layoutResult ?: return@detectTapGestures
                        val annotatedIdx = layout.getOffsetForPosition(offset)
                        val point = mapAnnotatedOffsetToVersePoint(annotatedIdx, currentMappings)
                            ?: return@detectTapGestures
                        val verseObj = verses.firstOrNull { it.verse == point.verse } ?: return@detectTapGestures
                        val bounds = wordBoundsAt(verseObj.text, point.charOffset)
                        currentOnStartSelection(
                            VerseCharPoint(verseObj.verse, bounds.first),
                            VerseCharPoint(verseObj.verse, bounds.last),
                        )
                    },
                )
            }
            .testTag("reader_flowing_para_${verses.first().verse}"),
    )
}

@Composable
private fun ReaderSelectionActionBar(
    label: String,
    copiedFeedback: Boolean,
    onApplyHighlight: (HighlightColor) -> Unit,
    onClearHighlights: () -> Unit,
    onCopy: () -> Unit,
    onBookmark: (() -> Unit)?,
    onDone: () -> Unit,
    modifier: Modifier = Modifier,
) {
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
                horizontalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                Text(
                    text = label,
                    style = tabularFiguresStyle(MaterialTheme.typography.titleSmall),
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier
                        .weight(1f)
                        .testTag("reader_selection_count"),
                )

                if (onBookmark != null) {
                    IconButton(
                        onClick = onBookmark,
                        modifier = Modifier
                            .sizeIn(minWidth = 44.dp, minHeight = 44.dp)
                            .testTag("reader_selection_bookmark_button"),
                    ) {
                        Icon(
                            imageVector = Icons.Outlined.BookmarkAdd,
                            contentDescription = "Bookmark verse",
                        )
                    }
                }

                FilledTonalButton(
                    onClick = onCopy,
                    modifier = Modifier
                        .heightIn(min = 44.dp)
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
                        .heightIn(min = 44.dp)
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
                                contentDescription = "Highlight selection ${color.label}"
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
                        contentDescription = "Clear highlights on selection",
                    )
                }
            }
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
