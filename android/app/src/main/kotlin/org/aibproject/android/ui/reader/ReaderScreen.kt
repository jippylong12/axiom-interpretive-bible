package org.aibproject.android.ui.reader

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.clickable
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
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.sizeIn
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.InlineTextContent
import androidx.compose.foundation.text.appendInlineContent
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.FormatListBulleted
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowLeft
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowRight
import androidx.compose.material.icons.automirrored.rounded.Subject
import androidx.compose.material.icons.rounded.AutoStories
import androidx.compose.material.icons.rounded.Bookmark
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.KeyboardArrowDown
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
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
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
import org.aibproject.android.model.AibBracketFootnote
import org.aibproject.android.model.AibChapterPayload
import org.aibproject.android.model.AibVerse
import org.aibproject.android.model.MAIN_EDITION_CODE
import org.aibproject.android.model.ThemeMode
import org.aibproject.android.ui.theme.AibHighlightColors
import org.aibproject.android.ui.theme.scriptureBodyStyle
import org.aibproject.android.ui.theme.tabularFiguresStyle

@Composable
fun ReaderScreen(
    viewModel: ReaderViewModel,
    onVerseClick: (AibVerse) -> Unit,
    modifier: Modifier = Modifier,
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
        onMarkPlanChapterComplete = viewModel::markPlanChapterComplete,
        onScrollToVerseConsumed = viewModel::consumeScrollToVerse,
        onVerseClick = onVerseClick,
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
) {
    var showBookChapterSheet by rememberSaveable { mutableStateOf(false) }
    var showEditionSheet by rememberSaveable { mutableStateOf(false) }
    var showTypographySheet by rememberSaveable { mutableStateOf(false) }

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
                        horizontalArrangement = Arrangement.spacedBy(6.dp),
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
                                modifier = Modifier.padding(horizontal = 10.dp, vertical = 10.dp),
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
                                modifier = Modifier.padding(horizontal = 10.dp, vertical = 10.dp),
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
                        onScrollToVerseConsumed = onScrollToVerseConsumed,
                    )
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
            onSetFlowingMode = onSetFlowingMode,
            onSetThemeMode = onSetThemeMode,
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

    LaunchedEffect(payload.edition.slug, payload.book.code, payload.chapter, uiState.scrollToVerse) {
        val targetVerse = uiState.scrollToVerse ?: return@LaunchedEffect
        val targetItemIndex = if (uiState.preferences.flowingMode) {
            val paraIdx = flowingParagraphs.indexOfFirst { chunk -> chunk.any { it.verse == targetVerse } }
            if (paraIdx >= 0) paraIdx + 1 else 0
        } else {
            val verseIdx = verses.indexOfFirst { it.verse == targetVerse }
            if (verseIdx >= 0) verseIdx + 1 else 0
        }
        listState.animateScrollToItem(targetItemIndex)
        onScrollToVerseConsumed()
    }

    LazyColumn(
        state = listState,
        modifier = Modifier
            .fillMaxSize()
            .testTag("reader_scripture_list"),
        contentPadding = PaddingValues(horizontal = 20.dp, vertical = 20.dp),
        verticalArrangement = Arrangement.spacedBy(if (uiState.preferences.flowingMode) 14.dp else 10.dp),
    ) {
        item(key = "chapter_header_${payload.edition.slug}_${payload.book.code}_${payload.chapter}") {
            CenteredMeasureBox {
                Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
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
                        onVerseClick = onVerseClick,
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
                        onVerseClick = { onVerseClick(verse) },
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

@Composable
private fun VerseRowItem(
    verse: AibVerse,
    uiState: ReaderUiState,
    darkTheme: Boolean,
    onVerseClick: () -> Unit,
) {
    val highlight = uiState.highlightsByVerse[verse.verse]
    val bookmark = uiState.bookmarksByVerse[verse.verse]
    val bodyStyle = scriptureBodyStyle(uiState.preferences.fontScale)
    val supSize = (bodyStyle.fontSize.value * 0.66f).sp

    val annotated = buildAnnotatedString {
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
        val textStyle = if (highlight != null) {
            SpanStyle(background = AibHighlightColors.container(highlight.color, darkTheme))
        } else {
            SpanStyle()
        }
        withStyle(textStyle) {
            append(verse.text)
        }
    }

    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clickable(onClick = onVerseClick)
            .padding(vertical = 2.dp)
            .testTag("reader_verse_${verse.verse}"),
        verticalAlignment = Alignment.Top,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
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
    val bodyStyle = scriptureBodyStyle(uiState.preferences.fontScale)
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

    val annotated: AnnotatedString = buildAnnotatedString {
        verses.forEachIndexed { index, verse ->
            val highlight = uiState.highlightsByVerse[verse.verse]
            val isBookmarked = uiState.bookmarksByVerse.containsKey(verse.verse)
            withLink(
                LinkAnnotation.Clickable(
                    tag = "verse_${verse.verse}",
                    linkInteractionListener = { onVerseClick(verse) },
                ),
            ) {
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
                if (isBookmarked) {
                    appendInlineContent(bookmarkInlineId, "[bookmark]")
                    append("\u00A0")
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
