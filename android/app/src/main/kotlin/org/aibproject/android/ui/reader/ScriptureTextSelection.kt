package org.aibproject.android.ui.reader

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.size
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.BaselineShift
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import org.aibproject.android.model.AibHighlight
import org.aibproject.android.model.AibVerse
import org.aibproject.android.ui.theme.AibHighlightColors
import kotlin.math.abs
import kotlin.math.roundToInt

@Immutable
data class VerseCharPoint(
    val verse: Int,
    val charOffset: Int,
) : Comparable<VerseCharPoint> {
    override fun compareTo(other: VerseCharPoint): Int =
        compareValuesBy(this, other, { it.verse }, { it.charOffset })
}

@Immutable
data class TextRangeSelection(
    val anchor: VerseCharPoint,
    val focus: VerseCharPoint,
) {
    val start: VerseCharPoint
        get() = if (anchor <= focus) anchor else focus

    val end: VerseCharPoint
        get() = if (anchor <= focus) focus else anchor

    val isEmpty: Boolean
        get() = start == end
}

@Immutable
data class VerseTextSpanMapping(
    val verse: AibVerse,
    val blockStartInAnnotated: Int,
    val textStartInAnnotated: Int,
    val textEndInAnnotated: Int,
)

@Immutable
data class StyledScriptureText(
    val annotated: AnnotatedString,
    val mappings: List<VerseTextSpanMapping>,
)

class SelectableBlockEntry(
    val blockKey: String,
    var layoutResult: TextLayoutResult? = null,
    var positionInRoot: Offset = Offset.Zero,
    var mappings: List<VerseTextSpanMapping> = emptyList(),
)

/**
 * Tracks visible verse/paragraph text layouts in root coordinates so drag-handle selection
 * works seamlessly across words and across multiple verses in both Verse-by-Verse and Flowing modes.
 */
class ChapterSelectionRegistry {
    private val entries = mutableStateMapOf<String, SelectableBlockEntry>()
    var layoutRevision by mutableIntStateOf(0)
        private set

    fun updateLayout(
        blockKey: String,
        layoutResult: TextLayoutResult,
        mappings: List<VerseTextSpanMapping>,
    ) {
        val entry = entries.getOrPut(blockKey) { SelectableBlockEntry(blockKey) }
        entry.layoutResult = layoutResult
        entry.mappings = mappings
        layoutRevision++
    }

    fun updatePosition(blockKey: String, positionInRoot: Offset) {
        val entry = entries.getOrPut(blockKey) { SelectableBlockEntry(blockKey) }
        if (entry.positionInRoot != positionInRoot) {
            entry.positionInRoot = positionInRoot
            layoutRevision++
        }
    }

    fun unregister(blockKey: String) {
        if (entries.remove(blockKey) != null) {
            layoutRevision++
        }
    }

    fun clear() {
        if (entries.isNotEmpty()) {
            entries.clear()
            layoutRevision++
        }
    }

    fun hitTestRootPosition(rootPosition: Offset): VerseCharPoint? {
        var bestEntry: SelectableBlockEntry? = null
        var bestVerticalDist = Float.MAX_VALUE

        for (entry in entries.values) {
            val layout = entry.layoutResult ?: continue
            if (entry.mappings.isEmpty()) continue
            val top = entry.positionInRoot.y
            val bottom = top + layout.size.height
            val vDist = when {
                rootPosition.y < top -> top - rootPosition.y
                rootPosition.y > bottom -> rootPosition.y - bottom
                else -> 0f
            }
            if (vDist < bestVerticalDist) {
                bestVerticalDist = vDist
                bestEntry = entry
            }
        }

        val target = bestEntry ?: return null
        val layout = target.layoutResult ?: return null
        val local = Offset(
            x = (rootPosition.x - target.positionInRoot.x).coerceIn(0f, layout.size.width.toFloat()),
            y = (rootPosition.y - target.positionInRoot.y).coerceIn(0f, layout.size.height.toFloat()),
        )
        val rawOffset = layout.getOffsetForPosition(local)
        return mapAnnotatedOffsetToVersePoint(rawOffset, target.mappings)
    }

    fun handleAnchorInRoot(point: VerseCharPoint, isEnd: Boolean): Offset? {
        // Read layoutRevision so Compose recomposes handle positions on scroll/layout.
        @Suppress("UNUSED_VARIABLE")
        val rev = layoutRevision
        for (entry in entries.values) {
            val layout = entry.layoutResult ?: continue
            val mapping = entry.mappings.firstOrNull { it.verse.verse == point.verse } ?: continue
            val textLen = mapping.verse.text.length
            val clamped = point.charOffset.coerceIn(0, textLen)
            val annotatedIndex = mapping.textStartInAnnotated + clamped
            val maxIndex = layout.layoutInput.text.length
            if (maxIndex == 0) continue

            val rect = if (isEnd && annotatedIndex > mapping.textStartInAnnotated) {
                val prevIndex = (annotatedIndex - 1).coerceIn(0, maxIndex - 1)
                val box = layout.getBoundingBox(prevIndex)
                Offset(box.right, box.bottom)
            } else {
                val idx = annotatedIndex.coerceIn(0, maxIndex - 1)
                val box = layout.getBoundingBox(idx)
                Offset(box.left, box.bottom)
            }
            return entry.positionInRoot + rect
        }
        return null
    }
}

fun mapAnnotatedOffsetToVersePoint(
    annotatedOffset: Int,
    mappings: List<VerseTextSpanMapping>,
): VerseCharPoint? {
    if (mappings.isEmpty()) return null
    val exact = mappings.firstOrNull {
        annotatedOffset in it.blockStartInAnnotated..it.textEndInAnnotated
    }
    if (exact != null) {
        val local = (annotatedOffset - exact.textStartInAnnotated).coerceIn(0, exact.verse.text.length)
        return VerseCharPoint(exact.verse.verse, local)
    }
    // Nearest mapping by distance
    val nearest = mappings.minByOrNull { m ->
        when {
            annotatedOffset < m.blockStartInAnnotated -> m.blockStartInAnnotated - annotatedOffset
            annotatedOffset > m.textEndInAnnotated -> annotatedOffset - m.textEndInAnnotated
            else -> 0
        }
    } ?: return null
    val local = (annotatedOffset - nearest.textStartInAnnotated).coerceIn(0, nearest.verse.text.length)
    return VerseCharPoint(nearest.verse.verse, local)
}

fun findVerseAtAnnotatedOffset(
    annotatedOffset: Int,
    mappings: List<VerseTextSpanMapping>,
): AibVerse? {
    if (mappings.isEmpty()) return null
    return mappings.firstOrNull {
        annotatedOffset in it.blockStartInAnnotated..it.textEndInAnnotated
    }?.verse ?: mappings.minByOrNull { m ->
        when {
            annotatedOffset < m.blockStartInAnnotated -> m.blockStartInAnnotated - annotatedOffset
            annotatedOffset > m.textEndInAnnotated -> annotatedOffset - m.textEndInAnnotated
            else -> 0
        }
    }?.verse
}

/**
 * Expands a tapped/long-pressed character offset to the enclosing word boundaries.
 */
fun wordBoundsAt(text: String, offset: Int): IntRange {
    if (text.isEmpty()) return 0..0
    var idx = offset.coerceIn(0, text.lastIndex)
    if (!isWordChar(text[idx])) {
        // Look left or right for nearest word char
        val left = (idx downTo 0).firstOrNull { isWordChar(text[it]) }
        val right = (idx until text.length).firstOrNull { isWordChar(text[it]) }
        idx = when {
            left != null && right != null -> if (idx - left <= right - idx) left else right
            right != null -> right
            left != null -> left
            else -> return idx..(idx + 1).coerceAtMost(text.length)
        }
    }
    var start = idx
    while (start > 0 && isWordChar(text[start - 1])) {
        start--
    }
    var end = idx + 1
    while (end < text.length && isWordChar(text[end])) {
        end++
    }
    return start..end
}

private fun isWordChar(ch: Char): Boolean =
    ch.isLetterOrDigit() || ch == '\'' || ch == '\u2019' || ch == '-'

/**
 * Builds an [AnnotatedString] with verse numbers, persisted span/whole-verse highlights,
 * checklist selection tint, and active drag-range selection tint, plus exact verse offset mappings.
 */
fun buildStyledScriptureText(
    verses: List<AibVerse>,
    showVerseNumbers: Boolean,
    supSize: TextUnit,
    verseNumberColor: Color,
    highlightsByVerse: Map<Int, List<AibHighlight>>,
    darkTheme: Boolean,
    checklistSelectedVerses: Set<Int>,
    checklistSelectionTint: Color,
    textSelection: TextRangeSelection?,
    textSelectionTint: Color,
    bookmarkedVerses: Set<Int> = emptySet(),
    bookmarkInlineId: String? = null,
    appendInlineBookmark: (AnnotatedString.Builder.() -> Unit)? = null,
    focusedVerse: Int? = null,
    focusedSearchTerms: List<String> = emptyList(),
    focusedVerseWash: Color = Color.Transparent,
    focusedTermFill: Color = Color.Transparent,
): StyledScriptureText {
    val cleanedTerms = focusedSearchTerms.map { it.trim() }.filter { it.isNotEmpty() }
    val mappings = mutableListOf<VerseTextSpanMapping>()
    val annotated = buildAnnotatedString {
        verses.forEachIndexed { index, verse ->
            val blockStart = length
            val isFocused = (focusedVerse == verse.verse)
            if (showVerseNumbers) {
                withStyle(
                    SpanStyle(
                        fontSize = if (isFocused) supSize * 1.08f else supSize,
                        fontWeight = if (isFocused) FontWeight.Bold else FontWeight.SemiBold,
                        baselineShift = BaselineShift.Superscript,
                        fontFeatureSettings = "tnum",
                        color = verseNumberColor,
                        background = if (isFocused) focusedTermFill else Color.Transparent,
                    ),
                ) {
                    append(if (isFocused) "\u00A0${verse.verse}\u00A0" else "${verse.verse}\u00A0")
                }
                if (isFocused) append("\u00A0")
            } else if (isFocused) {
                withStyle(
                    SpanStyle(
                        fontWeight = FontWeight.Bold,
                        color = verseNumberColor,
                    ),
                ) {
                    append("\u25B8\u00A0")
                }
            }
            if (bookmarkInlineId != null && verse.verse in bookmarkedVerses && appendInlineBookmark != null) {
                appendInlineBookmark()
                append("\u00A0")
            }

            val textStart = length
            append(verse.text)
            val textEnd = length
            mappings += VerseTextSpanMapping(
                verse = verse,
                blockStartInAnnotated = blockStart,
                textStartInAnnotated = textStart,
                textEndInAnnotated = textEnd,
            )

            // Apply search/saved arrival wash behind the focused verse
            if (isFocused && verse.text.isNotEmpty() && focusedVerseWash != Color.Transparent) {
                addStyle(
                    style = SpanStyle(background = focusedVerseWash),
                    start = textStart,
                    end = textEnd,
                )
            }

            // Apply persisted highlights (whole-verse or word/phrase spans)
            val verseHighlights = highlightsByVerse[verse.verse].orEmpty()
            for (h in verseHighlights) {
                val s = (h.startChar ?: 0).coerceIn(0, verse.text.length)
                val e = (h.endChar ?: verse.text.length).coerceIn(s, verse.text.length)
                if (s < e) {
                    addStyle(
                        style = SpanStyle(background = AibHighlightColors.container(h.color, darkTheme)),
                        start = textStart + s,
                        end = textStart + e,
                    )
                }
            }

            // Emphasize exact matched search terms inside the focused target verse
            if (isFocused && cleanedTerms.isNotEmpty() && verse.text.isNotEmpty()) {
                for (term in cleanedTerms) {
                    var startIdx = 0
                    while (startIdx < verse.text.length) {
                        val found = verse.text.indexOf(term, startIndex = startIdx, ignoreCase = true)
                        if (found < 0) break
                        val endIdx = (found + term.length).coerceAtMost(verse.text.length)
                        if (found < endIdx) {
                            addStyle(
                                style = SpanStyle(
                                    background = focusedTermFill,
                                    fontWeight = FontWeight.SemiBold,
                                    textDecoration = TextDecoration.Underline,
                                ),
                                start = textStart + found,
                                end = textStart + endIdx,
                            )
                        }
                        startIdx = endIdx
                    }
                }
            }

            // Apply checklist multi-select tint
            if (verse.verse in checklistSelectedVerses && verse.text.isNotEmpty()) {
                addStyle(
                    style = SpanStyle(background = checklistSelectionTint),
                    start = textStart,
                    end = textEnd,
                )
            }

            // Apply active drag-range text selection tint
            if (textSelection != null && !textSelection.isEmpty) {
                val selStart = textSelection.start
                val selEnd = textSelection.end
                if (verse.verse in selStart.verse..selEnd.verse) {
                    val localStart = if (verse.verse == selStart.verse) {
                        selStart.charOffset.coerceIn(0, verse.text.length)
                    } else {
                        0
                    }
                    val localEnd = if (verse.verse == selEnd.verse) {
                        selEnd.charOffset.coerceIn(0, verse.text.length)
                    } else {
                        verse.text.length
                    }
                    if (localStart < localEnd) {
                        addStyle(
                            style = SpanStyle(background = textSelectionTint),
                            start = textStart + localStart,
                            end = textStart + localEnd,
                        )
                    }
                }
            }

            if (index < verses.lastIndex) {
                append(" ")
            }
        }
    }
    return StyledScriptureText(annotated = annotated, mappings = mappings)
}

@Composable
fun SelectionDragHandlesOverlay(
    selection: TextRangeSelection,
    registry: ChapterSelectionRegistry,
    onUpdateSelection: (start: VerseCharPoint, end: VerseCharPoint) -> Unit,
    modifier: Modifier = Modifier,
) {
    var overlayOriginInRoot by remember { mutableStateOf(Offset.Zero) }
    val handleColor = MaterialTheme.colorScheme.primary
    val density = LocalDensity.current
    val handleTouchPx = with(density) { 44.dp.toPx() }
    val halfTouchPx = handleTouchPx / 2f

    val currentSelection by rememberUpdatedState(selection)
    val currentOnUpdate by rememberUpdatedState(onUpdateSelection)

    val startRoot = registry.handleAnchorInRoot(selection.start, isEnd = false)
    val endRoot = registry.handleAnchorInRoot(selection.end, isEnd = true)

    Box(
        modifier = modifier
            .fillMaxSize()
            .onGloballyPositioned { coords ->
                overlayOriginInRoot = coords.positionInRoot()
            },
    ) {
        if (startRoot != null) {
            val local = startRoot - overlayOriginInRoot
            SelectionTeardropHandle(
                isEnd = false,
                color = handleColor,
                modifier = Modifier
                    .offset {
                        IntOffset(
                            x = (local.x - halfTouchPx).roundToInt(),
                            y = (local.y - 4f).roundToInt(),
                        )
                    }
                    .size(44.dp)
                    .pointerInput(Unit) {
                        var dragRootPos = Offset.Zero
                        detectDragGestures(
                            onDragStart = {
                                dragRootPos = registry.handleAnchorInRoot(currentSelection.start, isEnd = false)
                                    ?: startRoot
                            },
                            onDrag = { change, dragAmount ->
                                change.consume()
                                dragRootPos += dragAmount
                                // Hit-test slightly above the teardrop tip so it tracks the text line naturally
                                val hit = registry.hitTestRootPosition(
                                    Offset(dragRootPos.x, dragRootPos.y - 18f),
                                ) ?: return@detectDragGestures
                                val fixedEnd = currentSelection.end
                                if (hit < fixedEnd) {
                                    currentOnUpdate(hit, fixedEnd)
                                } else if (hit > fixedEnd) {
                                    currentOnUpdate(fixedEnd, hit)
                                }
                            },
                        )
                    }
                    .testTag("reader_selection_handle_start"),
            )
        }

        if (endRoot != null) {
            val local = endRoot - overlayOriginInRoot
            SelectionTeardropHandle(
                isEnd = true,
                color = handleColor,
                modifier = Modifier
                    .offset {
                        IntOffset(
                            x = (local.x - halfTouchPx).roundToInt(),
                            y = (local.y - 4f).roundToInt(),
                        )
                    }
                    .size(44.dp)
                    .pointerInput(Unit) {
                        var dragRootPos = Offset.Zero
                        detectDragGestures(
                            onDragStart = {
                                dragRootPos = registry.handleAnchorInRoot(currentSelection.end, isEnd = true)
                                    ?: endRoot
                            },
                            onDrag = { change, dragAmount ->
                                change.consume()
                                dragRootPos += dragAmount
                                val hit = registry.hitTestRootPosition(
                                    Offset(dragRootPos.x, dragRootPos.y - 18f),
                                ) ?: return@detectDragGestures
                                val fixedStart = currentSelection.start
                                if (hit > fixedStart) {
                                    currentOnUpdate(fixedStart, hit)
                                } else if (hit < fixedStart) {
                                    currentOnUpdate(hit, fixedStart)
                                }
                            },
                        )
                    }
                    .testTag("reader_selection_handle_end"),
            )
        }
    }
}

@Composable
private fun SelectionTeardropHandle(
    isEnd: Boolean,
    color: Color,
    modifier: Modifier = Modifier,
) {
    Canvas(modifier = modifier) {
        val radius = 10.dp.toPx()
        val tipX = size.width / 2f
        val tipY = 2.dp.toPx()
        val centerY = tipY + radius + 3.dp.toPx()
        val centerX = if (isEnd) tipX + radius * 0.45f else tipX - radius * 0.45f

        drawCircle(
            color = color,
            radius = radius,
            center = Offset(centerX, centerY),
        )
        val path = Path().apply {
            moveTo(tipX, tipY)
            if (isEnd) {
                lineTo(centerX, centerY - radius)
                lineTo(centerX - radius, centerY)
            } else {
                lineTo(centerX + radius, centerY)
                lineTo(centerX, centerY - radius)
            }
            close()
        }
        drawPath(path = path, color = color)
    }
}
