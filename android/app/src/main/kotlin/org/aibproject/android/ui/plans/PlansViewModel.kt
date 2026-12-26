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
import kotlinx.coroutines.launch
import org.aibproject.android.data.RoomReadingPlanRepository
import org.aibproject.android.domain.ReadingPlanRepository
import org.aibproject.android.domain.ScriptureRepository
import org.aibproject.android.model.AibPlanProgressSummary
import org.aibproject.android.model.AibPlanReadingRef
import org.aibproject.android.model.AibReadingPlanDay
import org.aibproject.android.model.nextIncompleteDayNumber

@Immutable
data class ActivePlanBannerState(
    val summary: AibPlanProgressSummary,
    val nextIncompleteDayNumber: Int,
    val nextReading: AibPlanReadingRef?,
    val nextReadingLabel: String?,
    val streakDays: Int,
    val ratioLabel: String,
)

@Immutable
data class PlansUiState(
    val activePlanId: String? = null,
    val activeBanner: ActivePlanBannerState? = null,
    val summaries: List<AibPlanProgressSummary> = emptyList(),
    val inspectedPlanId: String? = null,
    val inspectedPlanSummary: AibPlanProgressSummary? = null,
    val inspectedPlanDays: List<AibReadingPlanDay> = emptyList(),
    val bookNamesByCode: Map<String, String> = emptyMap(),
    val isLoading: Boolean = true,
)

private data class ActivePlanDetail(
    val planId: String,
    val days: List<AibReadingPlanDay>,
    val nextIncompleteDayNumber: Int,
    val streakDays: Int,
)

private data class InspectedPlanState(
    val planId: String?,
    val days: List<AibReadingPlanDay>,
)

/**
 * Coordinates the Offline Reading Plans screen: active plan banner, 4 built-in plans catalog,
 * day-by-day checklist sheet, completion toggles, and confirmed plan resets.
 */
@OptIn(ExperimentalCoroutinesApi::class)
class PlansViewModel(
    private val readingPlanRepository: ReadingPlanRepository,
    private val scriptureRepository: ScriptureRepository? = null,
) : ViewModel() {

    private val inspectedPlanId = MutableStateFlow<String?>(null)
    private val bookNamesByCode = MutableStateFlow<Map<String, String>>(emptyMap())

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
    ) { summaries, activeDetail, inspected, bookNames ->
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
            rawActiveSummary.copy(
                completedDaysCount = completedDaysCount,
                completedReadingsCount = completedReadingsCount,
                totalReadingsCount = totalReadingsCount,
                progressPercent = progressPercent,
            )
        } else {
            rawActiveSummary
        }
        val synchronizedSummaries = if (activeSummary != null) {
            summaries.map { summary ->
                if (summary.plan.id == activeSummary.plan.id) activeSummary else summary
            }
        } else {
            summaries
        }
        val activeBanner = if (activeDetail != null && activeSummary != null) {
            val targetDay = activeDetail.days.firstOrNull {
                it.dayNumber == activeDetail.nextIncompleteDayNumber
            } ?: activeDetail.days.firstOrNull()
            val nextReading = targetDay?.readings?.withIndex()
                ?.firstOrNull { (index, _) -> index !in targetDay.completedReadingIndices }
                ?.value
                ?: targetDay?.readings?.firstOrNull()

            ActivePlanBannerState(
                summary = activeSummary,
                nextIncompleteDayNumber = activeDetail.nextIncompleteDayNumber,
                nextReading = nextReading,
                nextReadingLabel = nextReading?.let { formatReadingRef(it, bookNames) },
                streakDays = activeDetail.streakDays,
                ratioLabel = "Day ${activeDetail.nextIncompleteDayNumber} of ${activeSummary.plan.totalDays} · ${activeSummary.progressPercent}%",
            )
        } else {
            null
        }

        val inspectedSummary = inspected.planId?.let { id ->
            synchronizedSummaries.firstOrNull { it.plan.id == id }
        }

        PlansUiState(
            activePlanId = activeDetail?.planId,
            activeBanner = activeBanner,
            summaries = synchronizedSummaries,
            inspectedPlanId = inspected.planId,
            inspectedPlanSummary = inspectedSummary,
            inspectedPlanDays = inspected.days,
            bookNamesByCode = bookNames,
            isLoading = false,
        )
    }.stateIn(
        scope = viewModelScope,
        started = SharingStarted.Eagerly,
        initialValue = PlansUiState(),
    )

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
}

internal fun formatReadingRef(
    ref: AibPlanReadingRef,
    bookNamesByCode: Map<String, String>,
): String {
    val bookLabel = bookNamesByCode[ref.bookCode] ?: ref.bookCode
    return if (ref.startChapter == ref.endChapter) {
        "$bookLabel ${ref.startChapter}"
    } else {
        "$bookLabel ${ref.startChapter}–${ref.endChapter}"
    }
}
