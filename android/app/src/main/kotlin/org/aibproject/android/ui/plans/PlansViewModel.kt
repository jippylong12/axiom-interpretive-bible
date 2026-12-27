package org.aibproject.android.ui.plans

import androidx.compose.runtime.Immutable
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewModelScope
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.flatMapLatest
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import org.aibproject.android.data.RoomReadingPlanRepository
import org.aibproject.android.domain.ReadingPlanRepository
import org.aibproject.android.domain.ScriptureRepository
import org.aibproject.android.model.AibPlanProgressSummary
import org.aibproject.android.model.AibPlanReadingRef
import org.aibproject.android.model.AibReadingPlanDay
import org.aibproject.android.model.PlanCategoryFilter
import org.aibproject.android.model.PlanDurationFilter
import org.aibproject.android.model.PlanSortOrder
import org.aibproject.android.model.PlanStatusFilter
import org.aibproject.android.model.formatPlanMetadataSummary
import org.aibproject.android.model.nextIncompleteDayNumber
import java.time.ZoneId

@Immutable
data class ActivePlanBannerState(
    val summary: AibPlanProgressSummary,
    val nextIncompleteDayNumber: Int,
    val nextReading: AibPlanReadingRef?,
    val nextReadingLabel: String?,
    val streakDays: Int,
    val ratioLabel: String,
    val metadataLabel: String? = null,
)

@Immutable
data class PlansUiState(
    val activePlanId: String? = null,
    val activeBanner: ActivePlanBannerState? = null,
    val summaries: List<AibPlanProgressSummary> = emptyList(),
    val filteredSummaries: List<AibPlanProgressSummary> = emptyList(),
    val searchQuery: String = "",
    val statusFilter: PlanStatusFilter = PlanStatusFilter.ALL,
    val categoryFilter: PlanCategoryFilter = PlanCategoryFilter.ALL,
    val durationFilter: PlanDurationFilter = PlanDurationFilter.ANY,
    val sortOrder: PlanSortOrder = PlanSortOrder.RECOMMENDED,
    val inProgressCount: Int = 0,
    val completedCount: Int = 0,
    val hasActiveFilters: Boolean = false,
    val inspectedPlanId: String? = null,
    val inspectedPlanSummary: AibPlanProgressSummary? = null,
    val inspectedPlanDays: List<AibReadingPlanDay> = emptyList(),
    val inspectedMetadataLabel: String? = null,
    val bookNamesByCode: Map<String, String> = emptyMap(),
    val isLoading: Boolean = true,
)

private data class ActivePlanDetail(
    val planId: String,
    val days: List<AibReadingPlanDay>,
    val nextIncompleteDayNumber: Int,
    val streakDays: Int,
    val lastReadAtEpochMs: Long? = null,
    val lastCompletedDayAtEpochMs: Long? = null,
)

private data class InspectedPlanState(
    val planId: String?,
    val days: List<AibReadingPlanDay>,
)

private data class PlanFilterControls(
    val searchQuery: String = "",
    val statusFilter: PlanStatusFilter = PlanStatusFilter.ALL,
    val categoryFilter: PlanCategoryFilter = PlanCategoryFilter.ALL,
    val durationFilter: PlanDurationFilter = PlanDurationFilter.ANY,
    val sortOrder: PlanSortOrder = PlanSortOrder.RECOMMENDED,
)

/**
 * Coordinates the Offline Reading Plans screen: active plan banner, 60 built-in plans catalog,
 * instant search/filter/sort, progress metadata, day-by-day checklist sheet, and confirmed resets.
 */
@OptIn(ExperimentalCoroutinesApi::class)
class PlansViewModel(
    private val readingPlanRepository: ReadingPlanRepository,
    private val scriptureRepository: ScriptureRepository? = null,
    private val nowEpochMillis: () -> Long = System::currentTimeMillis,
    private val zoneId: ZoneId = ZoneId.systemDefault(),
) : ViewModel() {

    private val inspectedPlanId = MutableStateFlow<String?>(null)
    private val bookNamesByCode = MutableStateFlow<Map<String, String>>(emptyMap())
    private val filterControls = MutableStateFlow(PlanFilterControls())

    init {
        if (scriptureRepository != null) {
            viewModelScope.launch {
                val books = runCatching { scriptureRepository.getBooks() }.getOrNull().orEmpty()
                if (books.isNotEmpty()) {
                    bookNamesByCode.value = books.associate { it.code to it.name }
                }
            }
        }
    }

    private val summariesFlow: Flow<List<AibPlanProgressSummary>> =
        readingPlanRepository.observePlanSummaries()

    private val activePlanIdFlow: Flow<String?> =
        if (readingPlanRepository is RoomReadingPlanRepository) {
            readingPlanRepository.observeActivePlanId()
        } else {
            summariesFlow.map { summaries ->
                summaries
                    .filter { it.isEnrolled }
                    .maxByOrNull { it.enrolledAtEpochMs ?: 0L }
                    ?.plan
                    ?.id
            }
        }

    private val activeDetailFlow: Flow<ActivePlanDetail?> = activePlanIdFlow.flatMapLatest { planId ->
        if (planId == null) {
            flowOf(null)
        } else if (readingPlanRepository is RoomReadingPlanRepository) {
            readingPlanRepository.observePlanDaysWithStreak(planId).map { snapshot ->
                ActivePlanDetail(
                    planId = planId,
                    days = snapshot.days,
                    nextIncompleteDayNumber = snapshot.days.nextIncompleteDayNumber(),
                    streakDays = snapshot.streakDays,
                    lastReadAtEpochMs = snapshot.lastReadAtEpochMs,
                    lastCompletedDayAtEpochMs = snapshot.lastCompletedDayAtEpochMs,
                )
            }
        } else {
            readingPlanRepository.observePlanDays(planId).map { days ->
                ActivePlanDetail(
                    planId = planId,
                    days = days,
                    nextIncompleteDayNumber = days.nextIncompleteDayNumber(),
                    streakDays = 0,
                )
            }
        }
    }

    private val inspectedStateFlow: Flow<InspectedPlanState> = inspectedPlanId.flatMapLatest { planId ->
        if (planId == null) {
            flowOf(InspectedPlanState(planId = null, days = emptyList()))
        } else {
            readingPlanRepository.observePlanDays(planId).map { days ->
                InspectedPlanState(planId = planId, days = days)
            }
        }
    }

    val uiState: StateFlow<PlansUiState> = combine(
        summariesFlow,
        activeDetailFlow,
        inspectedStateFlow,
        bookNamesByCode,
        filterControls,
    ) { summaries, activeDetail, inspected, bookNames, controls ->
        val nowMs = nowEpochMillis()
        val rawActiveSummary = activeDetail?.let { detail ->
            summaries.firstOrNull { it.plan.id == detail.planId }
        }
        val activeSummary = if (activeDetail != null && rawActiveSummary != null) {
            val totalReadingsCount = activeDetail.days.sumOf { it.readings.size }
            val completedReadingsCount = activeDetail.days.sumOf { day ->
                day.readings.indices.count { it in day.completedReadingIndices }
            }
            val completedDaysCount = activeDetail.days.count { it.isDayCompleted }
            val progressPercent = if (totalReadingsCount <= 0) {
                0
            } else {
                ((completedReadingsCount * 100.0) / totalReadingsCount).toInt().coerceIn(0, 100)
            }
            val isCompleted = totalReadingsCount > 0 &&
                completedReadingsCount >= totalReadingsCount &&
                completedDaysCount >= rawActiveSummary.plan.totalDays
            val resolvedLastReadMs = activeDetail.lastReadAtEpochMs ?: rawActiveSummary.lastReadAtEpochMs
            val resolvedLastCompletedDayMs = activeDetail.lastCompletedDayAtEpochMs ?: rawActiveSummary.lastCompletedDayAtEpochMs
            rawActiveSummary.copy(
                isActive = true,
                completedDaysCount = completedDaysCount,
                completedReadingsCount = completedReadingsCount,
                totalReadingsCount = totalReadingsCount,
                progressPercent = progressPercent,
                lastReadAtEpochMs = resolvedLastReadMs,
                lastCompletedDayAtEpochMs = resolvedLastCompletedDayMs,
                completedAtEpochMs = if (isCompleted) {
                    resolvedLastReadMs ?: rawActiveSummary.completedAtEpochMs ?: rawActiveSummary.enrolledAtEpochMs ?: nowMs
                } else {
                    null
                },
            )
        } else {
            rawActiveSummary
        }
        val synchronizedSummaries = summaries.map { summary ->
            when {
                activeSummary != null && summary.plan.id == activeSummary.plan.id -> activeSummary
                activeDetail != null -> summary.copy(isActive = false)
                else -> summary
            }
        }
        val activeBanner = if (activeDetail != null && activeSummary != null) {
            val targetDay = activeDetail.days.firstOrNull {
                it.dayNumber == activeDetail.nextIncompleteDayNumber
            } ?: activeDetail.days.firstOrNull()
            val nextReading = targetDay?.readings?.withIndex()
                ?.firstOrNull { (index, _) -> index !in targetDay.completedReadingIndices }
                ?.value
                ?: targetDay?.readings?.firstOrNull()
            val ratioLabel = if (activeSummary.isCompleted) {
                "Completed · ${activeSummary.plan.totalDays} of ${activeSummary.plan.totalDays} days · 100%"
            } else {
                "Day ${activeDetail.nextIncompleteDayNumber} of ${activeSummary.plan.totalDays} · ${activeSummary.progressPercent}%"
            }

            ActivePlanBannerState(
                summary = activeSummary,
                nextIncompleteDayNumber = activeDetail.nextIncompleteDayNumber,
                nextReading = nextReading,
                nextReadingLabel = nextReading?.let { formatReadingRef(it, bookNames) },
                streakDays = activeDetail.streakDays,
                ratioLabel = ratioLabel,
                metadataLabel = formatPlanMetadataSummary(activeSummary, nowMs, zoneId),
            )
        } else {
            null
        }

        val inspectedSummary = inspected.planId?.let { id ->
            synchronizedSummaries.firstOrNull { it.plan.id == id }
        }

        val filtered = filterAndSortPlans(
            summaries = synchronizedSummaries,
            activePlanId = activeDetail?.planId,
            controls = controls,
        )
        val hasFilters = controls.searchQuery.isNotBlank() ||
            controls.statusFilter != PlanStatusFilter.ALL ||
            controls.categoryFilter != PlanCategoryFilter.ALL ||
            controls.durationFilter != PlanDurationFilter.ANY

        PlansUiState(
            activePlanId = activeDetail?.planId,
            activeBanner = activeBanner,
            summaries = synchronizedSummaries,
            filteredSummaries = filtered,
            searchQuery = controls.searchQuery,
            statusFilter = controls.statusFilter,
            categoryFilter = controls.categoryFilter,
            durationFilter = controls.durationFilter,
            sortOrder = controls.sortOrder,
            inProgressCount = synchronizedSummaries.count { it.isInProgress },
            completedCount = synchronizedSummaries.count { it.isCompleted },
            hasActiveFilters = hasFilters,
            inspectedPlanId = inspected.planId,
            inspectedPlanSummary = inspectedSummary,
            inspectedPlanDays = inspected.days,
            inspectedMetadataLabel = inspectedSummary?.let { formatPlanMetadataSummary(it, nowMs, zoneId) },
            bookNamesByCode = bookNames,
            isLoading = false,
        )
    }.stateIn(
        scope = viewModelScope,
        started = SharingStarted.Eagerly,
        initialValue = PlansUiState(),
    )

    fun updateSearchQuery(query: String) {
        filterControls.update { it.copy(searchQuery = query) }
    }

    fun selectStatusFilter(filter: PlanStatusFilter) {
        filterControls.update { it.copy(statusFilter = filter) }
    }

    fun selectCategoryFilter(filter: PlanCategoryFilter) {
        filterControls.update { it.copy(categoryFilter = filter) }
    }

    fun selectDurationFilter(filter: PlanDurationFilter) {
        filterControls.update { it.copy(durationFilter = filter) }
    }

    fun selectSortOrder(order: PlanSortOrder) {
        filterControls.update { it.copy(sortOrder = order) }
    }

    fun clearFilters() {
        filterControls.update {
            it.copy(
                searchQuery = "",
                statusFilter = PlanStatusFilter.ALL,
                categoryFilter = PlanCategoryFilter.ALL,
                durationFilter = PlanDurationFilter.ANY,
            )
        }
    }

    fun enrollPlan(planId: String) {
        viewModelScope.launch {
            readingPlanRepository.enroll(planId)
        }
    }

    fun openPlanDetail(planId: String) {
        inspectedPlanId.value = planId
    }

    fun closePlanDetail() {
        inspectedPlanId.value = null
    }

    fun setCurrentDay(planId: String, dayNumber: Int) {
        viewModelScope.launch {
            readingPlanRepository.setCurrentDay(planId, dayNumber)
        }
    }

    fun setReadingCompleted(
        planId: String,
        dayNumber: Int,
        readingIndex: Int,
        completed: Boolean,
    ) {
        viewModelScope.launch {
            readingPlanRepository.setReadingCompleted(
                planId = planId,
                dayNumber = dayNumber,
                readingIndex = readingIndex,
                completed = completed,
            )
        }
    }

    fun toggleDayCompleted(planId: String, dayNumber: Int, completed: Boolean) {
        viewModelScope.launch {
            readingPlanRepository.toggleDayCompleted(
                planId = planId,
                dayNumber = dayNumber,
                completed = completed,
            )
        }
    }

    fun resetPlan(planId: String) {
        viewModelScope.launch {
            readingPlanRepository.resetPlan(planId)
        }
    }

    private fun filterAndSortPlans(
        summaries: List<AibPlanProgressSummary>,
        activePlanId: String?,
        controls: PlanFilterControls,
    ): List<AibPlanProgressSummary> {
        val tokens = controls.searchQuery
            .trim()
            .lowercase()
            .split(Regex("\\s+"))
            .filter { it.isNotBlank() }

        val matched = summaries.filter { summary ->
            if (!controls.statusFilter.matches(summary)) return@filter false
            if (!controls.categoryFilter.matches(summary.plan)) return@filter false
            if (!controls.durationFilter.matches(summary.plan)) return@filter false
            if (tokens.isEmpty()) return@filter true

            val haystack = buildString {
                append(summary.plan.title).append(' ')
                append(summary.plan.subtitle).append(' ')
                append(summary.plan.categoryLabel).append(' ')
                append(summary.plan.category).append(' ')
                append(summary.plan.tags).append(' ')
                append(summary.plan.totalDays).append(" days ")
                append(summary.plan.totalDays).append("d ")
                append(summary.plan.dailyPaceLabel)
            }.lowercase()
            tokens.all { haystack.contains(it) }
        }

        return when (controls.sortOrder) {
            PlanSortOrder.RECOMMENDED -> matched.sortedWith(
                Comparator { a, b ->
                    val aActive = a.plan.id == activePlanId || a.isActive
                    val bActive = b.plan.id == activePlanId || b.isActive
                    if (aActive != bActive) return@Comparator if (aActive) -1 else 1
                    if (a.isInProgress != b.isInProgress) return@Comparator if (a.isInProgress) -1 else 1
                    if (a.isInProgress && b.isInProgress) {
                        val aTime = a.lastReadAtEpochMs ?: a.enrolledAtEpochMs ?: 0L
                        val bTime = b.lastReadAtEpochMs ?: b.enrolledAtEpochMs ?: 0L
                        if (aTime != bTime) return@Comparator bTime.compareTo(aTime)
                    }
                    a.plan.sortOrder.compareTo(b.plan.sortOrder)
                },
            )
            PlanSortOrder.SHORTEST_FIRST -> matched.sortedWith(
                compareBy<AibPlanProgressSummary> { it.plan.totalDays }
                    .thenBy { it.plan.sortOrder },
            )
            PlanSortOrder.LONGEST_FIRST -> matched.sortedWith(
                compareByDescending<AibPlanProgressSummary> { it.plan.totalDays }
                    .thenBy { it.plan.sortOrder },
            )
            PlanSortOrder.RECENTLY_READ -> matched.sortedWith(
                Comparator { a, b ->
                    val aTime = a.lastReadAtEpochMs ?: a.enrolledAtEpochMs
                    val bTime = b.lastReadAtEpochMs ?: b.enrolledAtEpochMs
                    if (aTime != null && bTime != null && aTime != bTime) {
                        return@Comparator bTime.compareTo(aTime)
                    }
                    if (aTime != null && bTime == null) return@Comparator -1
                    if (aTime == null && bTime != null) return@Comparator 1
                    a.plan.sortOrder.compareTo(b.plan.sortOrder)
                },
            )
            PlanSortOrder.TITLE_AZ -> matched.sortedWith(
                Comparator { a, b ->
                    val cmp = a.plan.title.compareTo(b.plan.title, ignoreCase = true)
                    if (cmp != 0) cmp else a.plan.sortOrder.compareTo(b.plan.sortOrder)
                },
            )
        }
    }
}

internal fun formatReadingRef(
    ref: AibPlanReadingRef,
    bookNamesByCode: Map<String, String>,
): String {
    val bookLabel = bookNamesByCode[ref.bookCode] ?: ref.bookCode
    return if (ref.startChapter == ref.endChapter) {
        "$bookLabel ${ref.startChapter}"
    } else {
        "$bookLabel ${ref.startChapter}\u2013${ref.endChapter}"
    }
}
