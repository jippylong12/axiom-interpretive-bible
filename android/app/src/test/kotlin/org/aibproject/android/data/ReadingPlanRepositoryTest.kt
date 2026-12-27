package org.aibproject.android.data

import android.content.Context
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.test.runTest
import org.aibproject.android.db.SeedDatabaseAccess
import org.aibproject.android.db.UserDatabase
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.annotation.Config
import java.time.Instant
import java.time.ZoneId

@RunWith(AndroidJUnit4::class)
@Config(sdk = [35])
class ReadingPlanRepositoryTest {

    @get:Rule
    val tempFolder = TemporaryFolder()

    private lateinit var seedDb: SeedDatabaseAccess
    private lateinit var userDb: UserDatabase
    private var nowMillis: Long = 1_798_243_200_000L // 2026-12-26T00:00:00Z
    private val utcZone: ZoneId = ZoneId.of("UTC")

    @Before
    fun setUp() {
        val context = ApplicationProvider.getApplicationContext<Context>()
        val seedFile = tempFolder.newFile("seed_test.sqlite")
        val userFile = tempFolder.newFile("user_test.db")
        seedDb = SeedDatabaseAccess.fromAsset(context = context, targetFile = seedFile)
        userDb = UserDatabase.open(context = context, dbFile = userFile)
    }

    @After
    fun tearDown() {
        userDb.close()
        seedDb.close()
    }

    private fun createRepository(zoneId: ZoneId = utcZone): RoomReadingPlanRepository =
        RoomReadingPlanRepository(
            seedDatabaseAccess = seedDb,
            readingPlanDao = userDb.readingPlanDao(),
            nowEpochMillis = { nowMillis },
            zoneId = zoneId,
        )

    @Test
    fun observePlanSummariesEmitsAllFourBuiltInPlansAtZeroProgressWithValidReferences() = runTest {
        val repo = createRepository()

        val summaries = repo.observePlanSummaries().first()
        assertEquals(60, summaries.size)
        assertEquals(
            listOf("gospels-30", "nt-90", "wisdom-prophecy-14", "letters-grace-7"),
            summaries.take(4).map { it.plan.id },
        )
        val allowedDurations = setOf(3, 5, 7, 10, 14, 21, 30, 40, 60, 90, 120, 180, 365)
        summaries.forEach { summary ->
            assertTrue(summary.plan.totalDays in allowedDurations)
            assertTrue(summary.plan.category.isNotBlank())
            assertFalse(summary.isEnrolled)
            assertEquals(1, summary.currentDay)
            assertEquals(0, summary.completedDaysCount)
            assertEquals(0, summary.completedReadingsCount)
            assertEquals(0, summary.progressPercent)
            assertNull(summary.enrolledAtEpochMs)
            assertTrue(summary.totalReadingsCount >= summary.plan.totalDays)

            val days = repo.observePlanDays(summary.plan.id).first()
            assertEquals(summary.plan.totalDays, days.size)
            days.forEach { day ->
                assertTrue(day.readings.isNotEmpty())
                assertFalse(day.isDayCompleted)
                day.readings.forEach { ref ->
                    assertTrue(ref.bookCode.isNotBlank())
                    assertTrue(ref.startChapter >= 1)
                    assertTrue(ref.endChapter >= ref.startChapter)
                }
            }
        }
    }

    @Test
    fun enrollSwitchesActivePlanAndSetCurrentDayAndResetUpdatesEnrollment() = runTest {
        val repo = createRepository()
        assertNull(repo.observeActivePlanId().first())

        repo.enroll("gospels-30")
        assertEquals("gospels-30", repo.observeActivePlanId().first())
        val afterFirstEnroll = repo.observePlanSummaries().first().associateBy { it.plan.id }
        assertTrue(afterFirstEnroll.getValue("gospels-30").isEnrolled)
        assertEquals(1, afterFirstEnroll.getValue("gospels-30").currentDay)
        assertEquals(nowMillis, afterFirstEnroll.getValue("gospels-30").enrolledAtEpochMs)

        repo.setCurrentDay("gospels-30", 5)
        assertEquals(
            5,
            repo.observePlanSummaries().first().first { it.plan.id == "gospels-30" }.currentDay,
        )

        nowMillis += 60_000L
        repo.enroll("letters-grace-7")
        assertEquals("letters-grace-7", repo.observeActivePlanId().first())
        val afterSwitch = repo.observePlanSummaries().first().associateBy { it.plan.id }
        assertTrue(afterSwitch.getValue("gospels-30").isEnrolled)
        assertEquals(5, afterSwitch.getValue("gospels-30").currentDay)
        assertTrue(afterSwitch.getValue("letters-grace-7").isEnrolled)
        assertEquals(1, afterSwitch.getValue("letters-grace-7").currentDay)
        assertEquals(nowMillis, afterSwitch.getValue("letters-grace-7").enrolledAtEpochMs)

        repo.resetPlan("gospels-30")
        val afterReset = repo.observePlanSummaries().first().associateBy { it.plan.id }
        assertFalse(afterReset.getValue("gospels-30").isEnrolled)
        assertEquals(1, afterReset.getValue("gospels-30").currentDay)
        assertNull(afterReset.getValue("gospels-30").enrolledAtEpochMs)
        assertEquals("letters-grace-7", repo.observeActivePlanId().first())
    }

    @Test
    fun completingDaysAndUncheckingAndResettingUpdatesCountsNextDayAndStreak() = runTest {
        val repo = createRepository()
        repo.enroll("letters-grace-7")

        nowMillis = Instant.parse("2026-12-25T10:00:00Z").toEpochMilli()
        repo.toggleDayCompleted("letters-grace-7", dayNumber = 1, completed = true)

        nowMillis = Instant.parse("2026-12-26T10:00:00Z").toEpochMilli()
        repo.toggleDayCompleted("letters-grace-7", dayNumber = 2, completed = true)

        val summaryTwoDays = repo.observePlanSummaries().first().first { it.plan.id == "letters-grace-7" }
        assertEquals(2, summaryTwoDays.completedDaysCount)
        assertEquals(2, summaryTwoDays.completedReadingsCount)
        assertEquals(9, summaryTwoDays.totalReadingsCount)
        assertEquals(22, summaryTwoDays.progressPercent)
        assertEquals(3, repo.nextIncompleteDayNumber("letters-grace-7"))
        assertEquals(2, repo.currentStreakDays("letters-grace-7"))

        // Still active if user has not read yet on the following day (yesterday counts).
        nowMillis = Instant.parse("2026-12-27T10:00:00Z").toEpochMilli()
        assertEquals(2, repo.currentStreakDays("letters-grace-7"))

        // Streak breaks after skipping a full calendar day.
        nowMillis = Instant.parse("2026-12-28T10:00:00Z").toEpochMilli()
        assertEquals(0, repo.currentStreakDays("letters-grace-7"))

        // Unchecking Day 1 reading updates completedDaysCount, nextIncompleteDayNumber, and streak.
        nowMillis = Instant.parse("2026-12-26T10:00:00Z").toEpochMilli()
        repo.setReadingCompleted("letters-grace-7", dayNumber = 1, readingIndex = 0, completed = false)

        val afterUncheck = repo.observePlanSummaries().first().first { it.plan.id == "letters-grace-7" }
        assertEquals(1, afterUncheck.completedDaysCount)
        assertEquals(1, afterUncheck.completedReadingsCount)
        assertEquals(11, afterUncheck.progressPercent)
        assertEquals(1, repo.nextIncompleteDayNumber("letters-grace-7"))
        assertEquals(1, repo.currentStreakDays("letters-grace-7"))

        val daysAfterUncheck = repo.observePlanDays("letters-grace-7").first()
        assertFalse(daysAfterUncheck.first { it.dayNumber == 1 }.isDayCompleted)
        assertTrue(daysAfterUncheck.first { it.dayNumber == 2 }.isDayCompleted)

        // Reset clears all completions back to 0%.
        repo.resetPlan("letters-grace-7")
        val afterReset = repo.observePlanSummaries().first().first { it.plan.id == "letters-grace-7" }
        assertFalse(afterReset.isEnrolled)
        assertEquals(0, afterReset.completedDaysCount)
        assertEquals(0, afterReset.completedReadingsCount)
        assertEquals(0, afterReset.progressPercent)
        assertEquals(1, repo.nextIncompleteDayNumber("letters-grace-7"))
        assertEquals(0, repo.currentStreakDays("letters-grace-7"))
    }

    @Test
    fun partialDayCompletionUpdatesReadingRatioWithoutCompletingDayOrStreak() = runTest {
        val repo = createRepository()
        repo.enroll("letters-grace-7")

        nowMillis = Instant.parse("2026-12-26T10:00:00Z").toEpochMilli()
        repo.setReadingCompleted("letters-grace-7", dayNumber = 6, readingIndex = 0, completed = true)

        val partialSummary = repo.observePlanSummaries().first().first { it.plan.id == "letters-grace-7" }
        assertEquals(0, partialSummary.completedDaysCount)
        assertEquals(1, partialSummary.completedReadingsCount)
        assertEquals(9, partialSummary.totalReadingsCount)
        assertEquals(11, partialSummary.progressPercent)
        assertEquals(0, repo.currentStreakDays("letters-grace-7"))

        val day6Partial = repo.observePlanDays("letters-grace-7").first().first { it.dayNumber == 6 }
        assertEquals(setOf(0), day6Partial.completedReadingIndices)
        assertFalse(day6Partial.isDayCompleted)

        repo.setReadingCompleted("letters-grace-7", dayNumber = 6, readingIndex = 1, completed = true)

        val fullSummary = repo.observePlanSummaries().first().first { it.plan.id == "letters-grace-7" }
        assertEquals(1, fullSummary.completedDaysCount)
        assertEquals(2, fullSummary.completedReadingsCount)
        assertEquals(22, fullSummary.progressPercent)
        assertEquals(1, repo.currentStreakDays("letters-grace-7"))

        val day6Full = repo.observePlanDays("letters-grace-7").first().first { it.dayNumber == 6 }
        assertEquals(setOf(0, 1), day6Full.completedReadingIndices)
        assertTrue(day6Full.isDayCompleted)
    }

    @Test
    fun streakRespectsInjectedTimeZoneBoundary() = runTest {
        val repo = createRepository(zoneId = ZoneId.of("America/Los_Angeles"))
        repo.enroll("letters-grace-7")

        // 2026-12-26T04:00:00Z is 2026-12-25T20:00:00-08:00 in Los Angeles.
        nowMillis = Instant.parse("2026-12-26T04:00:00Z").toEpochMilli()
        repo.toggleDayCompleted("letters-grace-7", dayNumber = 1, completed = true)

        // 2026-12-26T18:00:00Z is 2026-12-26T10:00:00-08:00 in Los Angeles.
        nowMillis = Instant.parse("2026-12-26T18:00:00Z").toEpochMilli()
        repo.toggleDayCompleted("letters-grace-7", dayNumber = 2, completed = true)

        nowMillis = Instant.parse("2026-12-26T20:00:00Z").toEpochMilli()
        assertEquals(2, repo.currentStreakDays("letters-grace-7"))
    }

    @Test
    fun seedReadsDispatchOntoInjectedIoDispatcher() = runTest {
        val dispatchCount = java.util.concurrent.atomic.AtomicInteger(0)
        val countingDispatcher = object : kotlinx.coroutines.CoroutineDispatcher() {
            override fun dispatch(context: kotlin.coroutines.CoroutineContext, block: Runnable) {
                dispatchCount.incrementAndGet()
                kotlinx.coroutines.Dispatchers.IO.dispatch(context, block)
            }
        }
        val repo = RoomReadingPlanRepository(
            seedDatabaseAccess = seedDb,
            readingPlanDao = userDb.readingPlanDao(),
            nowEpochMillis = { nowMillis },
            zoneId = utcZone,
            ioDispatcher = countingDispatcher,
        )

        val summaries = repo.observePlanSummaries().first()
        assertEquals(60, summaries.size)
        repo.enroll("letters-grace-7")
        assertTrue(
            "Expected RoomReadingPlanRepository to dispatch seed SQLite reads onto ioDispatcher",
            dispatchCount.get() >= 2,
        )
    }

    @Test
    fun completingReadingWithoutPriorEnrollPreservesOriginalStartDateAndSteadyProjectedFinishOnPartialDay() = runTest {
        val repo = createRepository()
        val t1 = Instant.parse("2026-12-25T10:00:00Z").toEpochMilli()
        val t2 = Instant.parse("2026-12-28T15:00:00Z").toEpochMilli()
        val expectedDec27StartOfDay = Instant.parse("2026-12-27T00:00:00Z").toEpochMilli()

        // Complete 1 of Day 1's 2 range readings in easter-triduum-3 at t1 without calling enroll()
        nowMillis = t1
        repo.setReadingCompleted("easter-triduum-3", dayNumber = 1, readingIndex = 0, completed = true)

        val afterPartial = repo.observePlanSummaries().first().first { it.plan.id == "easter-triduum-3" }
        assertTrue(afterPartial.isEnrolled)
        assertEquals(t1, afterPartial.enrolledAtEpochMs)
        assertEquals(0, afterPartial.completedDaysCount)
        assertEquals(
            expectedDec27StartOfDay,
            afterPartial.projectedFinishEpochMs(nowEpochMs = t1, zoneId = utcZone),
        )

        // Calling enroll() days later at t2 must keep startedAt / enrolledAtEpochMs anchored at t1
        nowMillis = t2
        repo.enroll("easter-triduum-3")
        val afterLaterEnroll = repo.observePlanSummaries().first().first { it.plan.id == "easter-triduum-3" }
        assertTrue(afterLaterEnroll.isEnrolled)
        assertTrue(afterLaterEnroll.isActive)
        assertEquals(t1, afterLaterEnroll.enrolledAtEpochMs)
    }
}
