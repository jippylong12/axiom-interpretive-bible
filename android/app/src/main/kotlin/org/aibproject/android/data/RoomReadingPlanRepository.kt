package org.aibproject.android.data

import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.flowOn
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import org.aibproject.android.db.PlanCompletedReadingEntity
import org.aibproject.android.db.PlanEnrollmentEntity
import org.aibproject.android.db.ReadingPlanDao
import org.aibproject.android.db.SeedDatabaseAccess
import org.aibproject.android.db.UserDatabase
import org.aibproject.android.domain.ReadingPlanRepository
import org.aibproject.android.model.AibPlanProgressSummary
import org.aibproject.android.model.AibReadingPlanDay
import org.aibproject.android.model.nextIncompleteDayNumber
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId

/**
 * Room + Seed SQLite implementation of [ReadingPlanRepository].
 */
class RoomReadingPlanRepository(
    private val seedDatabaseAccess: SeedDatabaseAccess,
    private val readingPlanDao: ReadingPlanDao,
    private val nowEpochMillis: () -> Long = System::currentTimeMillis,
    private val zoneId: ZoneId = ZoneId.systemDefault(),
    private val ioDispatcher: CoroutineDispatcher = Dispatchers.IO,
) : ReadingPlanRepository {

    constructor(
        seedDatabaseAccess: SeedDatabaseAccess,
        userDatabase: UserDatabase,
        nowEpochMillis: () -> Long = System::currentTimeMillis,
        zoneId: ZoneId = ZoneId.systemDefault(),
        ioDispatcher: CoroutineDispatcher = Dispatchers.IO,
    ) : this(
        seedDatabaseAccess = seedDatabaseAccess,
        readingPlanDao = userDatabase.readingPlanDao(),
        nowEpochMillis = nowEpochMillis,
        zoneId = zoneId,
        ioDispatcher = ioDispatcher,
    )

    private val writeMutex = Mutex()

    fun observeActivePlanId(): Flow<String?> =
        readingPlanDao.observeEnrollments().map { enrollments ->
            enrollments.firstOrNull { it.isActive }?.planId
        }

    fun observeNextIncompleteDayNumber(planId: String): Flow<Int> =
        observePlanDays(planId).map { days -> days.nextIncompleteDayNumber() }

    suspend fun nextIncompleteDayNumber(planId: String): Int =
        observeNextIncompleteDayNumber(planId).first()

    data class PlanDaysSnapshot(
        val days: List<AibReadingPlanDay>,
        val streakDays: Int,
        val lastReadAtEpochMs: Long? = null,
        val lastCompletedDayAtEpochMs: Long? = null,
    )

    fun observePlanDaysWithStreak(planId: String): Flow<PlanDaysSnapshot> =
        readingPlanDao.observeCompletedReadings(planId).map { completedReadings ->
            val rawDays = seedDatabaseAccess.getReadingPlanDays(planId)
            val days = mapPlanDays(rawDays, completedReadings)
            val streakDays = computeStreakDays(
                days = rawDays,
                completedReadings = completedReadings,
            )
            val lastReadAtMs = completedReadings.maxOfOrNull { it.completedAtEpochMs }
            val completedByDay = completedReadings.groupBy(PlanCompletedReadingEntity::dayNumber)
            val lastCompletedDayAtMs = rawDays.mapNotNull { day ->
                if (day.readings.isEmpty()) return@mapNotNull null
                val dayEntities = completedByDay[day.dayNumber].orEmpty()
                    .filter { it.readingIndex in day.readings.indices }
                if (dayEntities.map { it.readingIndex }.toSet().size >= day.readings.size) {
                    dayEntities.maxOfOrNull { it.completedAtEpochMs }
                } else {
                    null
                }
            }.maxOrNull()
            PlanDaysSnapshot(
                days = days,
                streakDays = streakDays,
                lastReadAtEpochMs = lastReadAtMs,
                lastCompletedDayAtEpochMs = lastCompletedDayAtMs,
            )
        }.flowOn(ioDispatcher)

    fun observeCurrentStreakDays(planId: String): Flow<Int> =
        readingPlanDao.observeCompletedReadings(planId).map { completedReadings ->
            computeStreakDays(
                days = seedDatabaseAccess.getReadingPlanDays(planId),
                completedReadings = completedReadings,
            )
        }.flowOn(ioDispatcher)

    suspend fun currentStreakDays(planId: String): Int =
        observeCurrentStreakDays(planId).first()

    override fun observePlanSummaries(): Flow<List<AibPlanProgressSummary>> =
        combine(
            readingPlanDao.observeEnrollments(),
            readingPlanDao.observeAllCompletedReadings(),
        ) { enrollments, completedReadings ->
            val enrollmentsByPlan = enrollments.associateBy(PlanEnrollmentEntity::planId)
            val completedByPlan = completedReadings.groupBy(PlanCompletedReadingEntity::planId)
            seedDatabaseAccess.listReadingPlans().map { plan ->
                val days = seedDatabaseAccess.getReadingPlanDays(plan.id)
                val planCompleted = completedByPlan[plan.id].orEmpty()
                val completedByDay = planCompleted
                    .groupBy({ it.dayNumber }, { it.readingIndex })
                    .mapValues { it.value.toSet() }

                val totalReadingsCount = days.sumOf { it.readings.size }
                val completedReadingsCount = days.sumOf { day ->
                    val doneIndices = completedByDay[day.dayNumber].orEmpty()
                    day.readings.indices.count { it in doneIndices }
                }
                val completedDaysCount = days.count { day ->
                    val doneIndices = completedByDay[day.dayNumber].orEmpty()
                    day.readings.isNotEmpty() && day.readings.indices.all { it in doneIndices }
                }
                val progressPercent = if (totalReadingsCount <= 0) {
                    0
                } else {
                    ((completedReadingsCount * 100.0) / totalReadingsCount).toInt().coerceIn(0, 100)
                }
                val enrollment = enrollmentsByPlan[plan.id]
                val lastReadAtMs = planCompleted.maxOfOrNull { it.completedAtEpochMs }
                val earliestReadAtMs = planCompleted.minOfOrNull { it.completedAtEpochMs }
                val startedAtMs = listOfNotNull(enrollment?.enrolledAtEpochMs, earliestReadAtMs).minOrNull()
                val completedEntitiesByDay = planCompleted.groupBy(PlanCompletedReadingEntity::dayNumber)
                val lastCompletedDayAtMs = days.mapNotNull { day ->
                    if (day.readings.isEmpty()) return@mapNotNull null
                    val dayEntities = completedEntitiesByDay[day.dayNumber].orEmpty()
                        .filter { it.readingIndex in day.readings.indices }
                    if (dayEntities.map { it.readingIndex }.toSet().size >= day.readings.size) {
                        dayEntities.maxOfOrNull { it.completedAtEpochMs }
                    } else {
                        null
                    }
                }.maxOrNull()
                val isCompleted = totalReadingsCount > 0 &&
                    completedReadingsCount >= totalReadingsCount &&
                    completedDaysCount >= plan.totalDays
                val completedAtMs = if (isCompleted) (lastReadAtMs ?: startedAtMs) else null
                AibPlanProgressSummary(
                    plan = plan,
                    isEnrolled = enrollment != null || completedReadingsCount > 0,
                    currentDay = enrollment?.currentDay ?: 1,
                    completedDaysCount = completedDaysCount,
                    completedReadingsCount = completedReadingsCount,
                    totalReadingsCount = totalReadingsCount,
                    progressPercent = progressPercent,
                    enrolledAtEpochMs = startedAtMs,
                    isActive = enrollment?.isActive == true,
                    lastReadAtEpochMs = lastReadAtMs,
                    completedAtEpochMs = completedAtMs,
                    lastCompletedDayAtEpochMs = lastCompletedDayAtMs,
                )
            }
        }.flowOn(ioDispatcher)

    override fun observePlanDays(planId: String): Flow<List<AibReadingPlanDay>> =
        readingPlanDao.observeCompletedReadings(planId).map { completedReadings ->
            mapPlanDays(
                rawDays = seedDatabaseAccess.getReadingPlanDays(planId),
                completedReadings = completedReadings,
            )
        }.flowOn(ioDispatcher)

    private fun mapPlanDays(
        rawDays: List<AibReadingPlanDay>,
        completedReadings: List<PlanCompletedReadingEntity>,
    ): List<AibReadingPlanDay> {
        val completedByDay = completedReadings
            .groupBy({ it.dayNumber }, { it.readingIndex })
            .mapValues { it.value.toSet() }
        return rawDays.map { day ->
            val doneIndices = completedByDay[day.dayNumber].orEmpty()
                .filter { it in day.readings.indices }
                .toSet()
            day.copy(completedReadingIndices = doneIndices)
        }
    }

    override suspend fun enroll(planId: String) {
        if (withContext(ioDispatcher) { seedDatabaseAccess.getReadingPlan(planId) } == null) return
        writeMutex.withLock {
            val now = nowEpochMillis()
            val enrollments = readingPlanDao.observeEnrollments().first()
            enrollments
                .filter { it.planId != planId && it.isActive }
                .forEach { other ->
                    readingPlanDao.upsertEnrollment(
                        other.copy(isActive = false, updatedAtEpochMs = now),
                    )
                }
            val existing = enrollments.firstOrNull { it.planId == planId }
            val updated = existing?.copy(
                isActive = true,
                updatedAtEpochMs = now,
            ) ?: PlanEnrollmentEntity(
                planId = planId,
                currentDay = 1,
                isActive = true,
                enrolledAtEpochMs = now,
                updatedAtEpochMs = now,
            )
            readingPlanDao.upsertEnrollment(updated)
        }
    }

    override suspend fun setCurrentDay(planId: String, dayNumber: Int) {
        val plan = withContext(ioDispatcher) { seedDatabaseAccess.getReadingPlan(planId) } ?: return
        val clampedDay = dayNumber.coerceIn(1, plan.totalDays.coerceAtLeast(1))
        writeMutex.withLock {
            val now = nowEpochMillis()
            val enrollments = readingPlanDao.observeEnrollments().first()
            val existing = enrollments.firstOrNull { it.planId == planId }
            val updated = existing?.copy(
                currentDay = clampedDay,
                updatedAtEpochMs = now,
            ) ?: PlanEnrollmentEntity(
                planId = planId,
                currentDay = clampedDay,
                isActive = enrollments.none { it.isActive },
                enrolledAtEpochMs = now,
                updatedAtEpochMs = now,
            )
            readingPlanDao.upsertEnrollment(updated)
        }
    }

    private suspend fun ensureEnrolledLocked(planId: String, now: Long) {
        val enrollments = readingPlanDao.observeEnrollments().first()
        if (enrollments.any { it.planId == planId }) return
        readingPlanDao.upsertEnrollment(
            PlanEnrollmentEntity(
                planId = planId,
                currentDay = 1,
                isActive = enrollments.none { it.isActive },
                enrolledAtEpochMs = now,
                updatedAtEpochMs = now,
            ),
        )
    }

    override suspend fun setReadingCompleted(
        planId: String,
        dayNumber: Int,
        readingIndex: Int,
        completed: Boolean,
    ) {
        val day = withContext(ioDispatcher) { seedDatabaseAccess.getReadingPlanDays(planId) }
            .firstOrNull { it.dayNumber == dayNumber }
            ?: return
        if (readingIndex !in day.readings.indices) return
        writeMutex.withLock {
            if (completed) {
                val now = nowEpochMillis()
                ensureEnrolledLocked(planId, now)
                readingPlanDao.upsertCompletedReading(
                    PlanCompletedReadingEntity(
                        planId = planId,
                        dayNumber = dayNumber,
                        readingIndex = readingIndex,
                        completedAtEpochMs = now,
                    ),
                )
            } else {
                readingPlanDao.deleteCompletedReading(
                    planId = planId,
                    dayNumber = dayNumber,
                    readingIndex = readingIndex,
                )
            }
        }
    }

    override suspend fun toggleDayCompleted(planId: String, dayNumber: Int, completed: Boolean) {
        val day = withContext(ioDispatcher) { seedDatabaseAccess.getReadingPlanDays(planId) }
            .firstOrNull { it.dayNumber == dayNumber }
            ?: return
        writeMutex.withLock {
            if (completed) {
                val now = nowEpochMillis()
                ensureEnrolledLocked(planId, now)
                day.readings.indices.forEach { readingIndex ->
                    readingPlanDao.upsertCompletedReading(
                        PlanCompletedReadingEntity(
                            planId = planId,
                            dayNumber = dayNumber,
                            readingIndex = readingIndex,
                            completedAtEpochMs = now,
                        ),
                    )
                }
            } else {
                day.readings.indices.forEach { readingIndex ->
                    readingPlanDao.deleteCompletedReading(
                        planId = planId,
                        dayNumber = dayNumber,
                        readingIndex = readingIndex,
                    )
                }
            }
        }
    }

    override suspend fun resetPlan(planId: String) {
        writeMutex.withLock {
            readingPlanDao.deleteAllCompletedForPlan(planId)
            readingPlanDao.deleteEnrollment(planId)
        }
    }

    private fun computeStreakDays(
        days: List<AibReadingPlanDay>,
        completedReadings: List<PlanCompletedReadingEntity>,
    ): Int {
        if (days.isEmpty() || completedReadings.isEmpty()) return 0
        val completedByDay = completedReadings.groupBy(PlanCompletedReadingEntity::dayNumber)
        val completedDates: Set<LocalDate> = buildSet {
            for (day in days) {
                if (day.readings.isEmpty()) continue
                val dayCompletions = completedByDay[day.dayNumber].orEmpty()
                    .filter { it.readingIndex in day.readings.indices }
                val completedIndices = dayCompletions.map { it.readingIndex }.toSet()
                if (completedIndices.size >= day.readings.size) {
                    val completedAtMs = dayCompletions.maxOf { it.completedAtEpochMs }
                    add(Instant.ofEpochMilli(completedAtMs).atZone(zoneId).toLocalDate())
                }
            }
        }
        val today = Instant.ofEpochMilli(nowEpochMillis()).atZone(zoneId).toLocalDate()
        var cursor = when {
            today in completedDates -> today
            today.minusDays(1) in completedDates -> today.minusDays(1)
            else -> return 0
        }
        var streak = 0
        while (cursor in completedDates) {
            streak++
            cursor = cursor.minusDays(1)
        }
        return streak
    }
}
