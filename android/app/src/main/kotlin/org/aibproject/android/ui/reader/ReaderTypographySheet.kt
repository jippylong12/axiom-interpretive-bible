package org.aibproject.android.ui.reader

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.sizeIn
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.AutoStories
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.Language
import androidx.compose.material.icons.rounded.Remove
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SheetValue
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Slider
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberBottomSheetState
import androidx.compose.material3.rememberSliderState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import org.aibproject.android.model.MAX_READER_FONT_SCALE
import org.aibproject.android.model.MIN_READER_FONT_SCALE
import org.aibproject.android.model.ReaderLineSpacing
import org.aibproject.android.model.ReaderPreferences
import org.aibproject.android.model.ThemeMode
import org.aibproject.android.ui.theme.scriptureBodyStyle
import org.aibproject.android.ui.theme.tabularFiguresStyle
import kotlin.math.abs
import kotlin.math.roundToInt

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ReaderTypographySheet(
    preferences: ReaderPreferences,
    onFontScaleChange: (Float) -> Unit,
    onSetLineSpacing: (ReaderLineSpacing) -> Unit,
    onSetFlowingMode: (Boolean) -> Unit,
    onSetThemeMode: (ThemeMode) -> Unit,
    onSetShowVerseNumbers: (Boolean) -> Unit,
    onSetShowChapterHeadings: (Boolean) -> Unit,
    onReplayOnboarding: () -> Unit,
    onDismiss: () -> Unit,
    modifier: Modifier = Modifier,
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
        modifier = modifier.testTag("reader_typography_sheet"),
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
                    onClick = {
                        try {
                            uriHandler.openUri("https://aibproject.org")
                        } catch (_: RuntimeException) {
                            // No browser handler available on offline/restricted device.
                        }
                    },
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
