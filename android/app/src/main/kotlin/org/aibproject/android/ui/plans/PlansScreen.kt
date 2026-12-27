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
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.sizeIn
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.ArrowDropDown
import androidx.compose.material.icons.outlined.CalendarMonth
import androidx.compose.material.icons.outlined.Check
import androidx.compose.material.icons.outlined.Clear
import androidx.compose.material.icons.outlined.RestartAlt
import androidx.compose.material.icons.outlined.Search
import androidx.compose.material.icons.outlined.SwapVert
import androidx.compose.material3.Button
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.FilterChip
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import org.aibproject.android.model.AibPlanProgressSummary
import org.aibproject.android.model.PlanCategoryFilter
import org.aibproject.android.model.PlanDurationFilter
import org.aibproject.android.model.PlanSortOrder
import org.aibproject.android.model.PlanStatusFilter
import org.aibproject.android.model.formatPlanMetadataSummary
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
        onSearchQueryChange = viewModel::updateSearchQuery,
        onSelectStatusFilter = viewModel::selectStatusFilter,
        onSelectCategoryFilter = viewModel::selectCategoryFilter,
        onSelectDurationFilter = viewModel::selectDurationFilter,
        onSelectSortOrder = viewModel::selectSortOrder,
        onClearFilters = viewModel::clearFilters,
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
    onSearchQueryChange: (String) -> Unit,
    onSelectStatusFilter: (PlanStatusFilter) -> Unit,
    onSelectCategoryFilter: (PlanCategoryFilter) -> Unit,
    onSelectDurationFilter: (PlanDurationFilter) -> Unit,
    onSelectSortOrder: (PlanSortOrder) -> Unit,
    onClearFilters: () -> Unit,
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
                    onSearchQueryChange = onSearchQueryChange,
                    onSelectStatusFilter = onSelectStatusFilter,
                    onSelectCategoryFilter = onSelectCategoryFilter,
                    onSelectDurationFilter = onSelectDurationFilter,
                    onSelectSortOrder = onSelectSortOrder,
                    onClearFilters = onClearFilters,
                    onInspectPlan = onInspectPlan,
                    onOpenPlanReading = onOpenPlanReading,
                )

                LazyColumn(
                    modifier = Modifier
                        .weight(1f)
                        .fillMaxWidth()
                        .testTag("plans_catalog_list"),
                    contentPadding = PaddingValues(bottom = 24.dp),
                ) {
                    if (uiState.filteredSummaries.isEmpty() && !uiState.isLoading) {
                        item(key = "plans_empty_state") {
                            PlansEmptyState(
                                statusFilter = uiState.statusFilter,
                                hasActiveFilters = uiState.hasActiveFilters,
                                onClearFilters = onClearFilters,
                            )
                        }
                    } else {
                        items(
                            items = uiState.filteredSummaries,
                            key = { it.plan.id },
                        ) { summary ->
                            val isActive = summary.plan.id == uiState.activePlanId || summary.isActive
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
    }

    val inspectedSummary = uiState.inspectedPlanSummary
    if (inspectedSummary != null) {
        PlanDetailSheet(
            summary = inspectedSummary,
            days = uiState.inspectedPlanDays,
            metadataLabel = uiState.inspectedMetadataLabel,
            isActivePlan = inspectedSummary.plan.id == uiState.activePlanId || inspectedSummary.isActive,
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
    onSearchQueryChange: (String) -> Unit,
    onSelectStatusFilter: (PlanStatusFilter) -> Unit,
    onSelectCategoryFilter: (PlanCategoryFilter) -> Unit,
    onSelectDurationFilter: (PlanDurationFilter) -> Unit,
    onSelectSortOrder: (PlanSortOrder) -> Unit,
    onClearFilters: () -> Unit,
    onInspectPlan: (String) -> Unit,
    onOpenPlanReading: (planId: String, dayNumber: Int, bookCode: String, chapter: Int) -> Unit,
) {
    var sortMenuExpanded by remember { mutableStateOf(false) }
    var categoryMenuExpanded by remember { mutableStateOf(false) }
    var durationMenuExpanded by remember { mutableStateOf(false) }

    Surface(
        color = MaterialTheme.colorScheme.surface,
        modifier = Modifier.fillMaxWidth(),
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 16.dp, vertical = 10.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    text = "Reading Plans",
                    style = MaterialTheme.typography.headlineSmall,
                    color = MaterialTheme.colorScheme.onSurface,
                )

                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(4.dp),
                ) {
                    val countLabel = if (uiState.hasActiveFilters) {
                        "${uiState.filteredSummaries.size} of ${uiState.summaries.size}"
                    } else {
                        "${uiState.summaries.size} offline tracks"
                    }
                    Text(
                        text = countLabel,
                        style = tabularFiguresStyle(MaterialTheme.typography.labelMedium),
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )

                    Box {
                        IconButton(
                            onClick = { sortMenuExpanded = true },
                            modifier = Modifier
                                .sizeIn(minWidth = 48.dp, minHeight = 48.dp)
                                .testTag("plans_sort_button"),
                        ) {
                            Icon(
                                imageVector = Icons.Outlined.SwapVert,
                                contentDescription = "Sort reading plans",
                                tint = if (uiState.sortOrder == PlanSortOrder.RECOMMENDED) {
                                    MaterialTheme.colorScheme.onSurfaceVariant
                                } else {
                                    MaterialTheme.colorScheme.primary
                                },
                            )
                        }
                        DropdownMenu(
                            expanded = sortMenuExpanded,
                            onDismissRequest = { sortMenuExpanded = false },
                        ) {
                            PlanSortOrder.entries.forEach { order ->
                                DropdownMenuItem(
                                    text = { Text(order.label) },
                                    trailingIcon = if (uiState.sortOrder == order) {
                                        {
                                            Icon(
                                                imageVector = Icons.Outlined.Check,
                                                contentDescription = null,
                                                tint = MaterialTheme.colorScheme.primary,
                                            )
                                        }
                                    } else {
                                        null
                                    },
                                    onClick = {
                                        sortMenuExpanded = false
                                        onSelectSortOrder(order)
                                    },
                                )
                            }
                        }
                    }
                }
            }

            val banner = uiState.activeBanner
            if (banner != null) {
                ActivePlanBanner(
                    banner = banner,
                    onReadNext = {
                        val ref = banner.nextReading
                        if (!banner.summary.isCompleted && ref != null) {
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
            }

            OutlinedTextField(
                value = uiState.searchQuery,
                onValueChange = onSearchQueryChange,
                singleLine = true,
                placeholder = {
                    Text(
                        text = "Search 60 plans, books, topics, or days",
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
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
                            onClick = { onSearchQueryChange("") },
                            modifier = Modifier.sizeIn(minWidth = 48.dp, minHeight = 48.dp),
                        ) {
                            Icon(
                                imageVector = Icons.Outlined.Clear,
                                contentDescription = "Clear plan search",
                            )
                        }
                    }
                } else {
                    null
                },
                shape = RoundedCornerShape(10.dp),
                modifier = Modifier
                    .fillMaxWidth()
                    .testTag("plans_search_input")
                    .semantics { contentDescription = "Search reading plans" },
            )

            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(6.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                PlanStatusFilter.entries.forEach { filter ->
                    val labelText = when (filter) {
                        PlanStatusFilter.ALL -> "All (${uiState.summaries.size})"
                        PlanStatusFilter.IN_PROGRESS -> if (uiState.inProgressCount > 0) {
                            "Active (${uiState.inProgressCount})"
                        } else {
                            "In Progress"
                        }
                        PlanStatusFilter.COMPLETED -> if (uiState.completedCount > 0) {
                            "Done (${uiState.completedCount})"
                        } else {
                            "Completed"
                        }
                    }
                    FilterChip(
                        selected = uiState.statusFilter == filter,
                        onClick = { onSelectStatusFilter(filter) },
                        label = {
                            Text(
                                text = labelText,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                                style = tabularFiguresStyle(MaterialTheme.typography.labelMedium),
                            )
                        },
                    )
                }
            }

            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Box {
                    FilterChip(
                        selected = uiState.categoryFilter != PlanCategoryFilter.ALL,
                        onClick = { categoryMenuExpanded = true },
                        label = {
                            Text(
                                text = uiState.categoryFilter.label,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                        },
                        trailingIcon = {
                            Icon(
                                imageVector = Icons.Outlined.ArrowDropDown,
                                contentDescription = null,
                                modifier = Modifier.size(18.dp),
                            )
                        },
                        modifier = Modifier.testTag("plans_category_filter_chip"),
                    )
                    DropdownMenu(
                        expanded = categoryMenuExpanded,
                        onDismissRequest = { categoryMenuExpanded = false },
                    ) {
                        PlanCategoryFilter.entries.forEach { category ->
                            DropdownMenuItem(
                                text = { Text(category.label) },
                                trailingIcon = if (uiState.categoryFilter == category) {
                                    {
                                        Icon(
                                            imageVector = Icons.Outlined.Check,
                                            contentDescription = null,
                                            tint = MaterialTheme.colorScheme.primary,
                                        )
                                    }
                                } else {
                                    null
                                },
                                onClick = {
                                    categoryMenuExpanded = false
                                    onSelectCategoryFilter(category)
                                },
                            )
                        }
                    }
                }

                Box {
                    FilterChip(
                        selected = uiState.durationFilter != PlanDurationFilter.ANY,
                        onClick = { durationMenuExpanded = true },
                        label = {
                            Text(
                                text = uiState.durationFilter.label,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                        },
                        trailingIcon = {
                            Icon(
                                imageVector = Icons.Outlined.ArrowDropDown,
                                contentDescription = null,
                                modifier = Modifier.size(18.dp),
                            )
                        },
                        modifier = Modifier.testTag("plans_duration_filter_chip"),
                    )
                    DropdownMenu(
                        expanded = durationMenuExpanded,
                        onDismissRequest = { durationMenuExpanded = false },
                    ) {
                        PlanDurationFilter.entries.forEach { duration ->
                            DropdownMenuItem(
                                text = { Text(duration.label) },
                                trailingIcon = if (uiState.durationFilter == duration) {
                                    {
                                        Icon(
                                            imageVector = Icons.Outlined.Check,
                                            contentDescription = null,
                                            tint = MaterialTheme.colorScheme.primary,
                                        )
                                    }
                                } else {
                                    null
                                },
                                onClick = {
                                    durationMenuExpanded = false
                                    onSelectDurationFilter(duration)
                                },
                            )
                        }
                    }
                }

                Spacer(modifier = Modifier.weight(1f))

                if (uiState.hasActiveFilters) {
                    IconButton(
                        onClick = onClearFilters,
                        modifier = Modifier
                            .sizeIn(minWidth = 48.dp, minHeight = 48.dp)
                            .testTag("plans_clear_filters_button"),
                    ) {
                        Icon(
                            imageVector = Icons.Outlined.RestartAlt,
                            contentDescription = "Clear plan filters",
                            tint = MaterialTheme.colorScheme.primary,
                        )
                    }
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
                .padding(horizontal = 14.dp, vertical = 10.dp),
            verticalArrangement = Arrangement.spacedBy(6.dp),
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
                    if (!banner.metadataLabel.isNullOrBlank()) {
                        Text(
                            text = banner.metadataLabel,
                            style = tabularFiguresStyle(MaterialTheme.typography.labelSmall),
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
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
                        text = if (banner.summary.isCompleted) {
                            "Review Plan"
                        } else {
                            "Read Day ${banner.nextIncompleteDayNumber}"
                        },
                        style = tabularFiguresStyle(MaterialTheme.typography.labelMedium),
                    )
                }
            }
        }
    }
}

@Composable
private fun PlansEmptyState(
    statusFilter: PlanStatusFilter,
    hasActiveFilters: Boolean,
    onClearFilters: () -> Unit,
) {
    val title = when (statusFilter) {
        PlanStatusFilter.IN_PROGRESS -> "No Plans in Progress"
        PlanStatusFilter.COMPLETED -> "No Completed Plans Yet"
        PlanStatusFilter.ALL -> "No Matching Plans"
    }
    val subtitle = when (statusFilter) {
        PlanStatusFilter.IN_PROGRESS -> "Tap Start on any reading plan to track daily chapters offline."
        PlanStatusFilter.COMPLETED -> "Plans you finish 100% appear here with your completion date."
        PlanStatusFilter.ALL -> "Try adjusting your search query, category, or duration filter."
    }
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 24.dp, vertical = 48.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Text(
            text = title,
            style = MaterialTheme.typography.titleMedium,
            color = MaterialTheme.colorScheme.onSurface,
        )
        Text(
            text = subtitle,
            style = MaterialTheme.typography.bodyMedium,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            textAlign = TextAlign.Center,
        )
        if (hasActiveFilters) {
            TextButton(
                onClick = onClearFilters,
                modifier = Modifier.sizeIn(minHeight = 48.dp),
            ) {
                Text("Show All Plans")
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
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Column(
                modifier = Modifier.weight(1f),
                verticalArrangement = Arrangement.spacedBy(3.dp),
            ) {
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
                    } else if (summary.isCompleted) {
                        Surface(
                            color = MaterialTheme.colorScheme.secondaryContainer,
                            shape = RoundedCornerShape(6.dp),
                        ) {
                            Text(
                                text = "Completed",
                                style = MaterialTheme.typography.labelMedium,
                                color = MaterialTheme.colorScheme.onSecondaryContainer,
                                modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp),
                            )
                        }
                    }
                }

                val paceSuffix = if (summary.plan.dailyPaceLabel.isNotBlank()) {
                    " · ${summary.plan.dailyPaceLabel}"
                } else {
                    ""
                }
                val chaptersPart = if (summary.plan.totalChapters > 0) {
                    " · ${summary.plan.totalChapters} ch"
                } else {
                    ""
                }
                Text(
                    text = "${summary.plan.categoryLabel} · ${summary.plan.totalDays} days$chaptersPart$paceSuffix",
                    style = tabularFiguresStyle(MaterialTheme.typography.labelMedium),
                    color = MaterialTheme.colorScheme.primary,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )

                Text(
                    text = summary.plan.subtitle,
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                )
            }

            Spacer(modifier = Modifier.width(12.dp))

            if (isActive || summary.isCompleted) {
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
                    Text(text = if (summary.isEnrolled) "Resume" else "Switch")
                }
            } else {
                Button(
                    onClick = onEnroll,
                    modifier = Modifier.sizeIn(minHeight = 48.dp),
                ) {
                    Text(text = if (summary.isEnrolled) "Resume" else "Start")
                }
            }
        }

        if (summary.isEnrolled || summary.completedReadingsCount > 0) {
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
            val metaLine = formatPlanMetadataSummary(summary)
            if (!metaLine.isNullOrBlank()) {
                Text(
                    text = metaLine,
                    style = tabularFiguresStyle(MaterialTheme.typography.labelSmall),
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
    }
}
