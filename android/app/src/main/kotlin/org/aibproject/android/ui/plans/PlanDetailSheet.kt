package org.aibproject.android.ui.plans

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.sizeIn
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.OpenInNew
import androidx.compose.material.icons.outlined.RestartAlt
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.Checkbox
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import org.aibproject.android.model.AibPlanProgressSummary
import org.aibproject.android.model.AibReadingPlanDay
import org.aibproject.android.ui.theme.tabularFiguresStyle

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun PlanDetailSheet(
    summary: AibPlanProgressSummary,
    days: List<AibReadingPlanDay>,
    metadataLabel: String? = null,
    isActivePlan: Boolean,
    hasAnyActivePlan: Boolean,
    bookNamesByCode: Map<String, String>,
    onDismiss: () -> Unit,
    onEnrollPlan: (String) -> Unit,
    onToggleDayCompleted: (planId: String, dayNumber: Int, completed: Boolean) -> Unit,
    onSetReadingCompleted: (planId: String, dayNumber: Int, readingIndex: Int, completed: Boolean) -> Unit,
    onOpenPlanReading: (planId: String, dayNumber: Int, bookCode: String, chapter: Int) -> Unit,
    onResetPlan: (String) -> Unit,
) {
    val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    var showResetDialog by remember { mutableStateOf(false) }

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = sheetState,
        containerColor = MaterialTheme.colorScheme.surface,
    ) {
        PlanDetailSheetContent(
            summary = summary,
            days = days,
            metadataLabel = metadataLabel,
            isActivePlan = isActivePlan,
            hasAnyActivePlan = hasAnyActivePlan,
            bookNamesByCode = bookNamesByCode,
            onEnrollPlan = onEnrollPlan,
            onToggleDayCompleted = onToggleDayCompleted,
            onSetReadingCompleted = onSetReadingCompleted,
            onOpenPlanReading = onOpenPlanReading,
            onRequestReset = { showResetDialog = true },
        )
    }

    if (showResetDialog) {
        AlertDialog(
            onDismissRequest = { showResetDialog = false },
            containerColor = MaterialTheme.colorScheme.surface,
            title = {
                Text(
                    text = "Reset ${summary.plan.title}?",
                    style = MaterialTheme.typography.titleLarge,
                )
            },
            text = {
                Text(
                    text = "This clears all completed readings and resets progress for this plan back to 0%.",
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            },
            confirmButton = {
                Button(
                    onClick = {
                        showResetDialog = false
                        onResetPlan(summary.plan.id)
                    },
                    modifier = Modifier.sizeIn(minHeight = 48.dp),
                ) {
                    Text(text = "Reset Plan")
                }
            },
            dismissButton = {
                TextButton(
                    onClick = { showResetDialog = false },
                    modifier = Modifier.sizeIn(minHeight = 48.dp),
                ) {
                    Text(text = "Cancel")
                }
            },
        )
    }
}

@Composable
internal fun PlanDetailSheetContent(
    summary: AibPlanProgressSummary,
    days: List<AibReadingPlanDay>,
    metadataLabel: String? = null,
    isActivePlan: Boolean,
    hasAnyActivePlan: Boolean,
    bookNamesByCode: Map<String, String>,
    onEnrollPlan: (String) -> Unit,
    onToggleDayCompleted: (planId: String, dayNumber: Int, completed: Boolean) -> Unit,
    onSetReadingCompleted: (planId: String, dayNumber: Int, readingIndex: Int, completed: Boolean) -> Unit,
    onOpenPlanReading: (planId: String, dayNumber: Int, bookCode: String, chapter: Int) -> Unit,
    onRequestReset: () -> Unit,
) {
    Column(
        modifier = Modifier.fillMaxWidth(),
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 20.dp, vertical = 8.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween,
            ) {
                Column(modifier = Modifier.weight(1f)) {
                    Text(
                        text = "${summary.plan.categoryLabel} · ${summary.plan.totalDays} days",
                        style = tabularFiguresStyle(MaterialTheme.typography.labelMedium),
                        color = MaterialTheme.colorScheme.primary,
                    )
                    Text(
                        text = summary.plan.title,
                        style = MaterialTheme.typography.titleLarge,
                        color = MaterialTheme.colorScheme.onSurface,
                    )
                    Text(
                        text = "${summary.completedDaysCount}/${summary.plan.totalDays} days · ${summary.completedReadingsCount}/${summary.totalReadingsCount} readings · ${summary.progressPercent}%",
                        style = tabularFiguresStyle(MaterialTheme.typography.labelMedium),
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                    if (!metadataLabel.isNullOrBlank()) {
                        Text(
                            text = metadataLabel,
                            style = tabularFiguresStyle(MaterialTheme.typography.labelSmall),
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                }

                if (summary.isEnrolled || summary.completedReadingsCount > 0) {
                    IconButton(
                        onClick = onRequestReset,
                        modifier = Modifier.sizeIn(minWidth = 48.dp, minHeight = 48.dp),
                    ) {
                        Icon(
                            imageVector = Icons.Outlined.RestartAlt,
                            contentDescription = "Reset plan",
                            tint = MaterialTheme.colorScheme.primary,
                        )
                    }
                }
            }

            LinearProgressIndicator(
                progress = { (summary.progressPercent / 100f).coerceIn(0f, 1f) },
                modifier = Modifier.fillMaxWidth(),
                color = MaterialTheme.colorScheme.primary,
                trackColor = MaterialTheme.colorScheme.surfaceVariant,
            )

            if (!isActivePlan) {
                Button(
                    onClick = { onEnrollPlan(summary.plan.id) },
                    modifier = Modifier.sizeIn(minHeight = 48.dp),
                ) {
                    Text(text = if (hasAnyActivePlan) "Switch" else "Start")
                }
            }
        }

        HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)

        LazyColumn(
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(max = 460.dp),
            contentPadding = PaddingValues(bottom = 24.dp),
        ) {
            items(
                items = days,
                key = { "${it.planId}-day-${it.dayNumber}" },
            ) { day ->
                PlanDayRow(
                    day = day,
                    bookNamesByCode = bookNamesByCode,
                    onToggleDayCompleted = { completed ->
                        onToggleDayCompleted(summary.plan.id, day.dayNumber, completed)
                    },
                    onSetReadingCompleted = { readingIndex, completed ->
                        onSetReadingCompleted(summary.plan.id, day.dayNumber, readingIndex, completed)
                    },
                    onOpenReading = { bookCode, chapter ->
                        onOpenPlanReading(summary.plan.id, day.dayNumber, bookCode, chapter)
                    },
                )
                HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)
            }
        }
    }
}

@Composable
private fun PlanDayRow(
    day: AibReadingPlanDay,
    bookNamesByCode: Map<String, String>,
    onToggleDayCompleted: (Boolean) -> Unit,
    onSetReadingCompleted: (readingIndex: Int, completed: Boolean) -> Unit,
    onOpenReading: (bookCode: String, chapter: Int) -> Unit,
) {
    if (day.readings.size == 1) {
        val singleRef = day.readings.first()
        val readingLabel = formatReadingRef(singleRef, bookNamesByCode)
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(start = 16.dp, end = 8.dp, top = 6.dp, bottom = 6.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Row(
                modifier = Modifier
                    .weight(1f)
                    .sizeIn(minHeight = 48.dp)
                    .clickable { onOpenReading(singleRef.bookCode, singleRef.startChapter) },
                verticalAlignment = Alignment.CenterVertically,
            ) {
                DayBadge(
                    dayNumber = day.dayNumber,
                    isCompleted = day.isDayCompleted,
                )
                Spacer(modifier = Modifier.width(10.dp))
                Text(
                    text = day.label.ifBlank { readingLabel },
                    style = MaterialTheme.typography.titleMedium,
                    color = MaterialTheme.colorScheme.onSurface,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f),
                )
            }
            Box(
                modifier = Modifier.sizeIn(minWidth = 48.dp, minHeight = 48.dp),
                contentAlignment = Alignment.Center,
            ) {
                Checkbox(
                    checked = day.isDayCompleted,
                    onCheckedChange = onToggleDayCompleted,
                    modifier = Modifier.semantics {
                        contentDescription = "Mark Day ${day.dayNumber} complete"
                    },
                )
            }
            IconButton(
                onClick = { onOpenReading(singleRef.bookCode, singleRef.startChapter) },
                modifier = Modifier.sizeIn(minWidth = 48.dp, minHeight = 48.dp),
            ) {
                Icon(
                    imageVector = Icons.AutoMirrored.Outlined.OpenInNew,
                    contentDescription = "Open $readingLabel",
                    tint = MaterialTheme.colorScheme.primary,
                )
            }
        }
        return
    }

    Column(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 16.dp, vertical = 10.dp),
        verticalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            DayBadge(
                dayNumber = day.dayNumber,
                isCompleted = day.isDayCompleted,
            )
            Spacer(modifier = Modifier.width(10.dp))
            Text(
                text = day.label,
                style = MaterialTheme.typography.titleMedium,
                color = MaterialTheme.colorScheme.onSurface,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f),
            )
            Box(
                modifier = Modifier.sizeIn(minWidth = 48.dp, minHeight = 48.dp),
                contentAlignment = Alignment.Center,
            ) {
                Checkbox(
                    checked = day.isDayCompleted,
                    onCheckedChange = onToggleDayCompleted,
                    modifier = Modifier.semantics {
                        contentDescription = "Mark Day ${day.dayNumber} complete"
                    },
                )
            }
        }

        day.readings.forEachIndexed { index, ref ->
            val isCompleted = index in day.completedReadingIndices
            val readingLabel = formatReadingRef(ref, bookNamesByCode)
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .sizeIn(minHeight = 48.dp)
                    .clickable { onOpenReading(ref.bookCode, ref.startChapter) }
                    .padding(start = 4.dp, end = 4.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Box(
                    modifier = Modifier.sizeIn(minWidth = 48.dp, minHeight = 48.dp),
                    contentAlignment = Alignment.Center,
                ) {
                    Checkbox(
                        checked = isCompleted,
                        onCheckedChange = { checked -> onSetReadingCompleted(index, checked) },
                        modifier = Modifier.semantics {
                            contentDescription = "Check $readingLabel"
                        },
                    )
                }
                Text(
                    text = readingLabel,
                    style = tabularFiguresStyle(MaterialTheme.typography.bodyMedium),
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.weight(1f),
                )
                Icon(
                    imageVector = Icons.AutoMirrored.Outlined.OpenInNew,
                    contentDescription = "Open $readingLabel",
                    tint = MaterialTheme.colorScheme.primary,
                    modifier = Modifier.padding(end = 8.dp),
                )
            }
        }
    }
}

@Composable
private fun DayBadge(
    dayNumber: Int,
    isCompleted: Boolean,
) {
    Surface(
        color = if (isCompleted) {
            MaterialTheme.colorScheme.primaryContainer
        } else {
            MaterialTheme.colorScheme.surfaceVariant
        },
        shape = RoundedCornerShape(6.dp),
        border = BorderStroke(1.dp, MaterialTheme.colorScheme.outlineVariant),
    ) {
        Text(
            text = "Day $dayNumber",
            style = tabularFiguresStyle(MaterialTheme.typography.labelMedium),
            color = if (isCompleted) {
                MaterialTheme.colorScheme.onPrimaryContainer
            } else {
                MaterialTheme.colorScheme.onSurfaceVariant
            },
            modifier = Modifier.padding(horizontal = 8.dp, vertical = 3.dp),
        )
    }
}
