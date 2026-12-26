package org.aibproject.android.ui.plans

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.sizeIn
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.CalendarMonth
import androidx.compose.material3.Button
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import org.aibproject.android.model.AibPlanProgressSummary
import org.aibproject.android.ui.theme.tabularFiguresStyle

@Composable
fun PlansScreen(
    viewModel: PlansViewModel,
    onOpenPlanReading: (planId: String, dayNumber: Int, bookCode: String, chapter: Int) -> Unit,
    modifier: Modifier = Modifier,
) {
    val uiState by viewModel.uiState.collectAsStateWithLifecycle()

    PlansScreenContent(
        uiState = uiState,
        onEnrollPlan = viewModel::enrollPlan,
        onInspectPlan = viewModel::openPlanDetail,
        onDismissPlanDetail = viewModel::closePlanDetail,
        onToggleDayCompleted = viewModel::toggleDayCompleted,
        onSetReadingCompleted = viewModel::setReadingCompleted,
        onResetPlan = viewModel::resetPlan,
        onOpenPlanReading = { planId, dayNumber, bookCode, chapter ->
            viewModel.setCurrentDay(planId, dayNumber)
            viewModel.closePlanDetail()
            onOpenPlanReading(planId, dayNumber, bookCode, chapter)
        },
        modifier = modifier,
    )
}

@Composable
internal fun PlansScreenContent(
    uiState: PlansUiState,
    onEnrollPlan: (String) -> Unit,
    onInspectPlan: (String) -> Unit,
    onDismissPlanDetail: () -> Unit,
    onToggleDayCompleted: (planId: String, dayNumber: Int, completed: Boolean) -> Unit,
    onSetReadingCompleted: (planId: String, dayNumber: Int, readingIndex: Int, completed: Boolean) -> Unit,
    onResetPlan: (String) -> Unit,
    onOpenPlanReading: (planId: String, dayNumber: Int, bookCode: String, chapter: Int) -> Unit,
    modifier: Modifier = Modifier,
) {
    Scaffold(
        modifier = modifier.fillMaxSize(),
        containerColor = MaterialTheme.colorScheme.background,
    ) { innerPadding ->
        Box(
            modifier = Modifier
                .fillMaxSize()
                .padding(innerPadding)
                .background(MaterialTheme.colorScheme.background),
            contentAlignment = Alignment.TopCenter,
        ) {
            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .widthIn(max = 840.dp),
            ) {
                PlansBoundedHeader(
                    uiState = uiState,
                    onInspectPlan = onInspectPlan,
                    onOpenPlanReading = onOpenPlanReading,
                )

                LazyColumn(
                    modifier = Modifier
                        .weight(1f)
                        .fillMaxWidth(),
                    contentPadding = PaddingValues(bottom = 24.dp),
                ) {
                    items(
                        items = uiState.summaries,
                        key = { it.plan.id },
                    ) { summary ->
                        val isActive = summary.plan.id == uiState.activePlanId
                        PlanCatalogRow(
                            summary = summary,
                            isActive = isActive,
                            hasAnyActivePlan = uiState.activePlanId != null,
                            onInspect = { onInspectPlan(summary.plan.id) },
                            onEnroll = { onEnrollPlan(summary.plan.id) },
                        )
                        HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)
                    }
                }
            }
        }
    }

    val inspectedSummary = uiState.inspectedPlanSummary
    if (inspectedSummary != null) {
        PlanDetailSheet(
            summary = inspectedSummary,
            days = uiState.inspectedPlanDays,
            isActivePlan = inspectedSummary.plan.id == uiState.activePlanId,
            hasAnyActivePlan = uiState.activePlanId != null,
            bookNamesByCode = uiState.bookNamesByCode,
            onDismiss = onDismissPlanDetail,
            onEnrollPlan = onEnrollPlan,
            onToggleDayCompleted = onToggleDayCompleted,
            onSetReadingCompleted = onSetReadingCompleted,
            onOpenPlanReading = onOpenPlanReading,
            onResetPlan = onResetPlan,
        )
    }
}

@Composable
private fun PlansBoundedHeader(
    uiState: PlansUiState,
    onInspectPlan: (String) -> Unit,
    onOpenPlanReading: (planId: String, dayNumber: Int, bookCode: String, chapter: Int) -> Unit,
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
                    text = "Reading Plans",
                    style = MaterialTheme.typography.headlineMedium,
                    color = MaterialTheme.colorScheme.onSurface,
                )
                Text(
                    text = "${uiState.summaries.size} offline tracks",
                    style = tabularFiguresStyle(MaterialTheme.typography.labelMedium),
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }

            val banner = uiState.activeBanner
            if (banner != null) {
                ActivePlanBanner(
                    banner = banner,
                    onReadNext = {
                        val ref = banner.nextReading
                        if (ref != null) {
                            onOpenPlanReading(
                                banner.summary.plan.id,
                                banner.nextIncompleteDayNumber,
                                ref.bookCode,
                                ref.startChapter,
                            )
                        } else {
                            onInspectPlan(banner.summary.plan.id)
                        }
                    },
                    onViewSchedule = { onInspectPlan(banner.summary.plan.id) },
                )
            } else {
                Surface(
                    color = MaterialTheme.colorScheme.surfaceVariant,
                    shape = RoundedCornerShape(10.dp),
                    border = BorderStroke(1.dp, MaterialTheme.colorScheme.outlineVariant),
                    modifier = Modifier.fillMaxWidth(),
                ) {
                    Text(
                        text = "Choose any offline reading plan below to track daily progress and streaks without an internet connection.",
                        style = MaterialTheme.typography.bodyMedium,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        modifier = Modifier.padding(horizontal = 14.dp, vertical = 12.dp),
                    )
                }
            }
        }
    }
    HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)
}

@Composable
private fun ActivePlanBanner(
    banner: ActivePlanBannerState,
    onReadNext: () -> Unit,
    onViewSchedule: () -> Unit,
) {
    Surface(
        color = MaterialTheme.colorScheme.surfaceVariant,
        shape = RoundedCornerShape(12.dp),
        border = BorderStroke(1.dp, MaterialTheme.colorScheme.outlineVariant),
        modifier = Modifier
            .fillMaxWidth()
            .clickable(onClick = onViewSchedule),
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 14.dp, vertical = 12.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Column(modifier = Modifier.weight(1f)) {
                    Text(
                        text = banner.summary.plan.title,
                        style = MaterialTheme.typography.titleMedium,
                        color = MaterialTheme.colorScheme.onSurface,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                    val streakSuffix = if (banner.streakDays > 0) {
                        " · ${banner.streakDays}-day streak"
                    } else {
                        ""
                    }
                    Text(
                        text = "${banner.ratioLabel}$streakSuffix",
                        style = tabularFiguresStyle(MaterialTheme.typography.labelMedium),
                        color = MaterialTheme.colorScheme.primary,
                    )
                }
                IconButton(
                    onClick = onViewSchedule,
                    modifier = Modifier.sizeIn(minWidth = 48.dp, minHeight = 48.dp),
                ) {
                    Icon(
                        imageVector = Icons.Outlined.CalendarMonth,
                        contentDescription = "View Schedule",
                        tint = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
            }

            LinearProgressIndicator(
                progress = { (banner.summary.progressPercent / 100f).coerceIn(0f, 1f) },
                modifier = Modifier.fillMaxWidth(),
                color = MaterialTheme.colorScheme.primary,
                trackColor = MaterialTheme.colorScheme.surface,
            )

            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween,
            ) {
                Text(
                    text = banner.nextReadingLabel ?: "${banner.summary.completedReadingsCount}/${banner.summary.totalReadingsCount} readings",
                    style = tabularFiguresStyle(MaterialTheme.typography.bodyMedium),
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.weight(1f),
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                Spacer(modifier = Modifier.width(12.dp))
                Button(
                    onClick = onReadNext,
                    modifier = Modifier.sizeIn(minHeight = 48.dp),
                ) {
                    Text(
                        text = "Read Day ${banner.nextIncompleteDayNumber}",
                        style = tabularFiguresStyle(MaterialTheme.typography.labelMedium),
                    )
                }
            }
        }
    }
}

@Composable
private fun PlanCatalogRow(
    summary: AibPlanProgressSummary,
    isActive: Boolean,
    hasAnyActivePlan: Boolean,
    onInspect: () -> Unit,
    onEnroll: () -> Unit,
) {
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clickable(onClick = onInspect)
            .padding(horizontal = 16.dp, vertical = 14.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Column(modifier = Modifier.weight(1f)) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    Text(
                        text = summary.plan.title,
                        style = MaterialTheme.typography.titleMedium,
                        color = MaterialTheme.colorScheme.onBackground,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f, fill = false),
                    )
                    if (isActive) {
                        Surface(
                            color = MaterialTheme.colorScheme.primaryContainer,
                            shape = RoundedCornerShape(6.dp),
                        ) {
                            Text(
                                text = "Active",
                                style = MaterialTheme.typography.labelMedium,
                                color = MaterialTheme.colorScheme.onPrimaryContainer,
                                modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp),
                            )
                        }
                    }
                }
                Text(
                    text = summary.plan.subtitle,
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                )
            }

            Spacer(modifier = Modifier.width(12.dp))

            if (isActive) {
                IconButton(
                    onClick = onInspect,
                    modifier = Modifier.sizeIn(minWidth = 48.dp, minHeight = 48.dp),
                ) {
                    Icon(
                        imageVector = Icons.Outlined.CalendarMonth,
                        contentDescription = "View Schedule",
                        tint = MaterialTheme.colorScheme.primary,
                    )
                }
            } else if (hasAnyActivePlan) {
                FilledTonalButton(
                    onClick = onEnroll,
                    modifier = Modifier.sizeIn(minHeight = 48.dp),
                ) {
                    Text(text = "Switch")
                }
            } else {
                Button(
                    onClick = onEnroll,
                    modifier = Modifier.sizeIn(minHeight = 48.dp),
                ) {
                    Text(text = "Start")
                }
            }
        }

        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            LinearProgressIndicator(
                progress = { (summary.progressPercent / 100f).coerceIn(0f, 1f) },
                modifier = Modifier.weight(1f),
                color = MaterialTheme.colorScheme.primary,
                trackColor = MaterialTheme.colorScheme.surfaceVariant,
            )
            Text(
                text = "${summary.completedDaysCount}/${summary.plan.totalDays} days · ${summary.progressPercent}%",
                style = tabularFiguresStyle(MaterialTheme.typography.labelMedium),
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
    }
}
