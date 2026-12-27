package org.aibproject.android.ui.savedplans

import android.content.Context
import androidx.compose.ui.test.assertHeightIsAtLeast
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertWidthIsAtLeast
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.isSelectable
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithContentDescription
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextReplacement
import androidx.compose.ui.unit.dp
import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelProvider
import androidx.lifecycle.ViewModelStore
import androidx.lifecycle.viewmodel.CreationExtras
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeout
import org.aibproject.android.data.RoomAnnotationRepository
import org.aibproject.android.data.RoomReadingPlanRepository
import org.aibproject.android.data.RoomScriptureRepository
import org.aibproject.android.db.SeedDatabaseAccess
import org.aibproject.android.db.UserDatabase
import org.aibproject.android.domain.FakeScriptureRepository
import org.aibproject.android.model.HighlightColor
import org.aibproject.android.model.MAX_BOOKMARK_NOTE_LENGTH
import org.aibproject.android.model.PlanCategoryFilter
import org.aibproject.android.model.PlanDurationFilter
import org.aibproject.android.model.PlanSortOrder
import org.aibproject.android.model.PlanStatusFilter
import org.aibproject.android.model.ThemeMode
import org.aibproject.android.ui.plans.PlansScreen
import org.aibproject.android.ui.plans.PlansViewModel
import org.aibproject.android.ui.saved.SavedScreen
import org.aibproject.android.ui.saved.SavedTab
import org.aibproject.android.ui.saved.SavedViewModel
import org.aibproject.android.ui.theme.AibTheme
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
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

@OptIn(ExperimentalCoroutinesApi::class)
@RunWith(AndroidJUnit4::class)
@Config(sdk = [35])
class SavedAndPlansViewModelTest {

    @get:Rule
    val tempFolder = TemporaryFolder()

    @get:Rule
    val composeRule = createComposeRule()

    private lateinit var seedDb: SeedDatabaseAccess
    private lateinit var userDb: UserDatabase
    private lateinit var viewModelStore: ViewModelStore
    private var nowMillis = Instant.parse("2026-12-26T10:00:00Z").toEpochMilli()
    private val utcZone = ZoneId.of("UTC")

    @Before
    fun setUp() {
        Dispatchers.setMain(UnconfinedTestDispatcher())
        viewModelStore = ViewModelStore()
        val context = ApplicationProvider.getApplicationContext<Context>()
        val seedFile = tempFolder.newFile("saved_plans_seed.sqlite")
        val userDbFile = tempFolder.newFile("saved_plans_user.db")
        seedDb = SeedDatabaseAccess.fromAsset(context = context, targetFile = seedFile)
        userDb = UserDatabase.open(context, userDbFile)
    }

    @After
    fun tearDown() {
        viewModelStore.clear()
        userDb.close()
        seedDb.close()
        Dispatchers.resetMain()
    }

    private inline fun <reified T : ViewModel> registerViewModel(
        key: String,
        crossinline creator: () -> T,
    ): T {
        val provider = ViewModelProvider(
            viewModelStore,
            object : ViewModelProvider.Factory {
                @Suppress("UNCHECKED_CAST")
                override fun <V : ViewModel> create(modelClass: Class<V>, extras: CreationExtras): V =
                    creator() as V
            },
        )
        return provider[key, T::class.java]
    }

    private suspend fun <T> Flow<T>.awaitMatching(
        timeoutMs: Long = 5_000L,
        predicate: (T) -> Boolean,
    ): T = withContext(Dispatchers.Default) {
        withTimeout(timeoutMs) {
            first(predicate)
        }
    }

    @Test
    fun savedViewModelSwitchesTabsFiltersByHighlightColorAndRestoresDeletedBookmarkAndHighlight() = runTest {
        val annotationRepo = RoomAnnotationRepository(userDb, nowMs = { nowMillis })
        val scriptureRepo = FakeScriptureRepository()

        val savedBookmark = annotationRepo.saveBookmark(
            bookCode = "ROM",
            bookName = "Romans",
            chapter = 8,
            verse = 28,
            editionSlug = "clear-modern",
            verseTextSnapshot = "And we know that in all things God works for the good of those who love him.",
            note = "Anchor verse for trials",
        )
        nowMillis += 1_000L
        val goldHighlight = annotationRepo.setHighlight(
            bookCode = "GAL",
            bookName = "Galatians",
            chapter = 5,
            verse = 22,
            editionSlug = "clear-modern",
            verseTextSnapshot = "But the fruit of the Spirit is love, joy, peace, patience, kindness, goodness, faithfulness,",
            color = HighlightColor.GOLD,
        )
        nowMillis += 1_000L
        annotationRepo.setHighlight(
            bookCode = "ECC",
            bookName = "Ecclesiastes",
            chapter = 3,
            verse = 1,
            editionSlug = "clear-modern",
            verseTextSnapshot = "For everything there is a season, and a time for every matter under heaven:",
            color = HighlightColor.SAGE,
        )

        val viewModel = registerViewModel("saved-vm") {
            SavedViewModel(
                annotationRepository = annotationRepo,
                scriptureRepository = scriptureRepo,
            )
        }

        val initial = viewModel.uiState.awaitMatching {
            it.bookmarks.size == 1 && it.highlights.size == 2
        }
        assertEquals(SavedTab.BOOKMARKS, initial.selectedTab)
        assertEquals("AIBM", initial.editionCodesBySlug["clear-modern"])
        assertEquals(savedBookmark, initial.bookmarks.single())

        viewModel.selectTab(SavedTab.HIGHLIGHTS)
        val highlightsTabState = viewModel.uiState.awaitMatching {
            it.selectedTab == SavedTab.HIGHLIGHTS && it.highlights.size == 2
        }
        assertNull(highlightsTabState.selectedColorFilter)

        viewModel.selectColorFilter(HighlightColor.SAGE)
        val sageFiltered = viewModel.uiState.awaitMatching {
            it.selectedColorFilter == HighlightColor.SAGE && it.highlights.size == 1
        }
        assertEquals("ECC", sageFiltered.highlights.single().bookCode)

        viewModel.toggleColorFilter(HighlightColor.SAGE)
        viewModel.updateSearchQuery("Spirit")
        val queryFiltered = viewModel.uiState.awaitMatching {
            it.selectedColorFilter == null && it.highlights.size == 1 && it.highlights.single().bookCode == "GAL"
        }
        assertEquals(HighlightColor.GOLD, queryFiltered.highlights.single().color)

        // Delete highlight + Undo restoration
        viewModel.deleteHighlight(goldHighlight)
        viewModel.uiState.awaitMatching {
            it.totalHighlightsCount == 1 && it.pendingUndo != null
        }
        viewModel.undoLastDelete()
        val afterHighlightUndo = viewModel.uiState.awaitMatching {
            it.totalHighlightsCount == 2 && it.pendingUndo == null
        }
        val restoredGold = afterHighlightUndo.highlights.first { it.bookCode == "GAL" }
        assertEquals(HighlightColor.GOLD, restoredGold.color)
        assertEquals(goldHighlight.verseTextSnapshot, restoredGold.verseTextSnapshot)

        // Delete bookmark + Undo restoration identically
        viewModel.clearFilters()
        viewModel.selectTab(SavedTab.BOOKMARKS)
        viewModel.deleteBookmark(savedBookmark)
        viewModel.uiState.awaitMatching {
            it.bookmarks.isEmpty() && it.pendingUndo != null
        }
        viewModel.undoLastDelete()
        val afterBookmarkUndo = viewModel.uiState.awaitMatching {
            it.bookmarks.size == 1 && it.pendingUndo == null
        }
        assertEquals(savedBookmark, afterBookmarkUndo.bookmarks.single())
    }

    @Test
    fun plansViewModelEnrollmentProgressRecalculationSwitchAndReset() = runTest {
        val planRepo = RoomReadingPlanRepository(
            seedDatabaseAccess = seedDb,
            readingPlanDao = userDb.readingPlanDao(),
            nowEpochMillis = { nowMillis },
            zoneId = utcZone,
        )
        val scriptureRepo = RoomScriptureRepository(seedDb)
        val viewModel = registerViewModel("plans-vm") {
            PlansViewModel(
                readingPlanRepository = planRepo,
                scriptureRepository = scriptureRepo,
            )
        }

        val initial = viewModel.uiState.awaitMatching { !it.isLoading && it.summaries.size == 60 }
        assertNull(initial.activePlanId)
        assertNull(initial.activeBanner)
        assertEquals(60, initial.filteredSummaries.size)
        assertEquals(
            listOf("gospels-30", "nt-90", "wisdom-prophecy-14", "letters-grace-7"),
            initial.summaries.take(4).map { it.plan.id },
        )
        assertTrue(initial.summaries.all { it.progressPercent == 0 && !it.isEnrolled })

        // Verify search, category, duration, and sort controls
        viewModel.selectCategoryFilter(PlanCategoryFilter.WHOLE_BIBLE)
        val wholeBibleFiltered = viewModel.uiState.awaitMatching {
            it.categoryFilter == PlanCategoryFilter.WHOLE_BIBLE && it.filteredSummaries.size == 7
        }
        assertTrue(wholeBibleFiltered.filteredSummaries.all { it.plan.category == "whole-bible" })

        viewModel.selectDurationFilter(PlanDurationFilter.YEAR_120_365)
        val yearFiltered = viewModel.uiState.awaitMatching {
            it.durationFilter == PlanDurationFilter.YEAR_120_365
        }
        assertTrue(yearFiltered.filteredSummaries.all { it.plan.totalDays >= 120 })

        viewModel.clearFilters()
        viewModel.updateSearchQuery("Chronological 365")
        val searchFiltered = viewModel.uiState.awaitMatching {
            it.searchQuery == "Chronological 365" && it.filteredSummaries.isNotEmpty()
        }
        assertTrue(searchFiltered.filteredSummaries.any { it.plan.id == "bible-chronological-365" })

        viewModel.clearFilters()
        viewModel.selectSortOrder(PlanSortOrder.SHORTEST_FIRST)
        val shortestSorted = viewModel.uiState.awaitMatching {
            it.sortOrder == PlanSortOrder.SHORTEST_FIRST && it.filteredSummaries.size == 60
        }
        assertEquals(3, shortestSorted.filteredSummaries.first().plan.totalDays)
        assertEquals(365, shortestSorted.filteredSummaries.last().plan.totalDays)
        viewModel.selectSortOrder(PlanSortOrder.RECOMMENDED)
        viewModel.uiState.awaitMatching { it.sortOrder == PlanSortOrder.RECOMMENDED }

        // Enroll in gospels-30
        viewModel.enrollPlan("gospels-30")
        val enrolled = viewModel.uiState.awaitMatching {
            it.activePlanId == "gospels-30" && it.activeBanner != null
        }
        val banner1 = enrolled.activeBanner!!
        assertEquals(1, banner1.nextIncompleteDayNumber)
        assertEquals("Day 1 of 30 · 0%", banner1.ratioLabel)
        assertEquals("MAT", banner1.nextReading?.bookCode)
        assertEquals(1, banner1.nextReading?.startChapter)

        // Open schedule and check off Day 1 readings -> advances nextIncompleteDayNumber to 2
        viewModel.openPlanDetail("gospels-30")
        val detailOpened = viewModel.uiState.awaitMatching {
            it.inspectedPlanId == "gospels-30" && it.inspectedPlanDays.size == 30
        }
        val day1Readings = detailOpened.inspectedPlanDays.first { it.dayNumber == 1 }.readings
        day1Readings.indices.forEach { readingIndex ->
            viewModel.setReadingCompleted("gospels-30", dayNumber = 1, readingIndex = readingIndex, completed = true)
        }

        val afterDay1 = viewModel.uiState.awaitMatching {
            it.activeBanner?.nextIncompleteDayNumber == 2
        }
        val afterDay1Banner = afterDay1.activeBanner!!
        val expectedPctAfterDay1 = ((day1Readings.size * 100.0) / afterDay1Banner.summary.totalReadingsCount).toInt()
        assertEquals(1, afterDay1Banner.summary.completedDaysCount)
        assertEquals(expectedPctAfterDay1, afterDay1Banner.summary.progressPercent)
        assertEquals("Day 2 of 30 · $expectedPctAfterDay1%", afterDay1Banner.ratioLabel)
        assertEquals(1, afterDay1Banner.streakDays)

        // Uncheck Day 1 reading -> recalculates back to Day 1 and 0%
        viewModel.setReadingCompleted("gospels-30", dayNumber = 1, readingIndex = 0, completed = false)
        val afterUncheck = viewModel.uiState.awaitMatching {
            it.activeBanner?.nextIncompleteDayNumber == 1 && it.activeBanner.summary.progressPercent == 0
        }
        assertEquals(0, afterUncheck.activeBanner!!.summary.completedDaysCount)
        assertEquals("Day 1 of 30 · 0%", afterUncheck.activeBanner.ratioLabel)

        // Complete Day 1 again, then reset -> clears progress back to 0% and clears active enrollment
        viewModel.toggleDayCompleted("gospels-30", dayNumber = 1, completed = true)
        viewModel.uiState.awaitMatching { it.activeBanner?.nextIncompleteDayNumber == 2 }

        // Switch active plan to letters-grace-7 -> updates activeBanner while keeping gospels-30 enrolled
        viewModel.enrollPlan("letters-grace-7")
        val afterSwitch = viewModel.uiState.awaitMatching {
            it.activePlanId == "letters-grace-7" &&
                it.activeBanner?.summary?.plan?.id == "letters-grace-7"
        }
        assertEquals("Day 1 of 7 · 0%", afterSwitch.activeBanner!!.ratioLabel)
        assertTrue(afterSwitch.summaries.first { it.plan.id == "gospels-30" }.isEnrolled)

        viewModel.resetPlan("gospels-30")
        val afterReset = viewModel.uiState.awaitMatching {
            val gospels = it.summaries.first { s -> s.plan.id == "gospels-30" }
            !gospels.isEnrolled && gospels.progressPercent == 0
        }
        val gospelsSummary = afterReset.summaries.first { it.plan.id == "gospels-30" }
        assertFalse(gospelsSummary.isEnrolled)
        assertEquals(0, gospelsSummary.completedDaysCount)
        assertEquals(0, gospelsSummary.completedReadingsCount)
        assertEquals(0, gospelsSummary.progressPercent)
        assertEquals("letters-grace-7", afterReset.activePlanId)

        viewModel.resetPlan("letters-grace-7")
        val allCleared = viewModel.uiState.awaitMatching {
            it.activePlanId == null && it.activeBanner == null &&
                !it.summaries.first { s -> s.plan.id == "letters-grace-7" }.isEnrolled
        }
        assertNull(allCleared.activeBanner)

        // Complete a 3-day plan across dates and verify In Progress -> Completed + metadata timestamps
        nowMillis = Instant.parse("2026-12-25T10:00:00Z").toEpochMilli()
        val startMs = nowMillis
        viewModel.enrollPlan("easter-triduum-3")
        viewModel.selectStatusFilter(PlanStatusFilter.IN_PROGRESS)
        val inProg = viewModel.uiState.awaitMatching {
            it.statusFilter == PlanStatusFilter.IN_PROGRESS &&
                it.filteredSummaries.map { s -> s.plan.id } == listOf("easter-triduum-3")
        }
        assertEquals(startMs, inProg.filteredSummaries.single().enrolledAtEpochMs)

        viewModel.toggleDayCompleted("easter-triduum-3", dayNumber = 1, completed = true)
        nowMillis = Instant.parse("2026-12-26T10:00:00Z").toEpochMilli()
        viewModel.toggleDayCompleted("easter-triduum-3", dayNumber = 2, completed = true)
        nowMillis = Instant.parse("2026-12-27T10:00:00Z").toEpochMilli()
        val finishMs = nowMillis
        viewModel.toggleDayCompleted("easter-triduum-3", dayNumber = 3, completed = true)

        viewModel.selectStatusFilter(PlanStatusFilter.COMPLETED)
        val completedState = viewModel.uiState.awaitMatching {
            it.statusFilter == PlanStatusFilter.COMPLETED &&
                it.filteredSummaries.map { s -> s.plan.id } == listOf("easter-triduum-3")
        }
        val completedPlan = completedState.filteredSummaries.single()
        assertTrue(completedPlan.isCompleted)
        assertEquals(startMs, completedPlan.enrolledAtEpochMs)
        assertEquals(finishMs, completedPlan.completedAtEpochMs)
        viewModel.clearFilters()
    }

    @Test
    fun savedScreenUiSwitchesSegmentsFiltersColorUndoesDeleteAndOpensVerse() = runTest {
        val annotationRepo = RoomAnnotationRepository(userDb, nowMs = { nowMillis })
        val scriptureRepo = FakeScriptureRepository()

        annotationRepo.saveBookmark(
            bookCode = "ROM",
            bookName = "Romans",
            chapter = 8,
            verse = 28,
            editionSlug = "clear-modern",
            verseTextSnapshot = "And we know that in all things God works for the good of those who love him.",
            note = "Hold fast",
        )
        annotationRepo.setHighlight(
            bookCode = "GAL",
            bookName = "Galatians",
            chapter = 5,
            verse = 22,
            editionSlug = "clear-modern",
            verseTextSnapshot = "But the fruit of the Spirit is love, joy, peace, patience, kindness, goodness, faithfulness,",
            color = HighlightColor.GOLD,
        )
        annotationRepo.setHighlight(
            bookCode = "ECC",
            bookName = "Ecclesiastes",
            chapter = 3,
            verse = 1,
            editionSlug = "clear-modern",
            verseTextSnapshot = "For everything there is a season, and a time for every matter under heaven:",
            color = HighlightColor.SAGE,
        )

        val viewModel = registerViewModel("saved-ui-vm") {
            SavedViewModel(annotationRepo, scriptureRepo)
        }
        var openedTarget: List<Any>? = null

        composeRule.setContent {
            AibTheme(themeMode = ThemeMode.LIGHT) {
                SavedScreen(
                    viewModel = viewModel,
                    onOpenVerse = { editionSlug, bookCode, chapter, verse ->
                        openedTarget = listOf(editionSlug, bookCode, chapter, verse)
                    },
                )
            }
        }

        composeRule.waitUntil(5_000L) {
            composeRule.onAllNodesWithText("Romans 8:28").fetchSemanticsNodes().isNotEmpty()
        }

        // Verify Delete button has >= 48dp touch target and contentDescription = "Delete"
        composeRule.onNodeWithContentDescription("Delete")
            .assertIsDisplayed()
            .assertWidthIsAtLeast(48.dp)
            .assertHeightIsAtLeast(48.dp)

        // Clicking row jumps to reader callback
        composeRule.onNodeWithText("Romans 8:28").performClick()
        assertEquals(listOf("clear-modern", "ROM", 8, 28), openedTarget)

        // Delete bookmark and click Undo in Snackbar
        composeRule.onNodeWithContentDescription("Delete").performClick()
        composeRule.waitUntil(5_000L) {
            composeRule.onAllNodesWithText("Undo").fetchSemanticsNodes().isNotEmpty()
        }
        composeRule.onNodeWithText("Undo").performClick()
        composeRule.waitUntil(5_000L) {
            composeRule.onAllNodesWithText("Romans 8:28").fetchSemanticsNodes().isNotEmpty()
        }

        // Switch to Highlights tab and filter by Sage swatch chip
        composeRule.onNodeWithText("Highlights (2)").performClick()
        composeRule.waitUntil(5_000L) {
            composeRule.onAllNodesWithText("Galatians 5:22").fetchSemanticsNodes().isNotEmpty()
        }
        composeRule.onNode(hasText("Sage") and isSelectable()).performClick()
        composeRule.waitUntil(5_000L) {
            composeRule.onAllNodesWithText("Galatians 5:22").fetchSemanticsNodes().isEmpty()
        }
        composeRule.onNodeWithText("Ecclesiastes 3:1").assertIsDisplayed()
    }

    @Test
    fun plansScreenAndDetailSheetEnrollCheckOffOpenReaderAndConfirmReset() = runTest {
        val planRepo = RoomReadingPlanRepository(
            seedDatabaseAccess = seedDb,
            readingPlanDao = userDb.readingPlanDao(),
            nowEpochMillis = { nowMillis },
            zoneId = utcZone,
        )
        val scriptureRepo = RoomScriptureRepository(seedDb)
        val viewModel = registerViewModel("plans-ui-vm") {
            PlansViewModel(planRepo, scriptureRepo)
        }
        var openedReading: List<Any>? = null

        composeRule.setContent {
            AibTheme(themeMode = ThemeMode.DARK) {
                PlansScreen(
                    viewModel = viewModel,
                    onOpenPlanReading = { planId, dayNumber, bookCode, chapter ->
                        openedReading = listOf(planId, dayNumber, bookCode, chapter)
                    },
                )
            }
        }

        composeRule.waitUntil(5_000L) {
            composeRule.onAllNodesWithText("Gospels in 30 Days").fetchSemanticsNodes().isNotEmpty()
        }

        // Enroll via first Start button (Gospels in 30 Days)
        composeRule.onAllNodesWithText("Start").onFirst().performClick()
        composeRule.waitUntil(5_000L) {
            composeRule.onAllNodesWithText("Read Day 1").fetchSemanticsNodes().isNotEmpty()
        }

        // Verify View Schedule icon target >= 48dp and Read Day 1 jump callback
        composeRule.onAllNodesWithContentDescription("View Schedule").onFirst()
            .assertIsDisplayed()
            .assertWidthIsAtLeast(48.dp)
            .assertHeightIsAtLeast(48.dp)

        composeRule.onNodeWithText("Read Day 1").performClick()
        assertNotNull(openedReading)
        assertEquals(listOf("gospels-30", 1, "MAT", 1), openedReading)

        // Open PlanDetailSheet and check off Day 1
        composeRule.onAllNodesWithContentDescription("View Schedule").onFirst().performClick()
        composeRule.waitUntil(5_000L) {
            composeRule.onAllNodesWithContentDescription("Mark Day 1 complete").fetchSemanticsNodes().isNotEmpty()
        }
        composeRule.onNodeWithContentDescription("Mark Day 1 complete").performClick()

        composeRule.waitUntil(5_000L) {
            composeRule.onAllNodesWithText("Read Day 2").fetchSemanticsNodes().isNotEmpty()
        }

        // Reset plan icon opens confirmation AlertDialog before clearing progress
        composeRule.onNodeWithContentDescription("Reset plan").performClick()
        composeRule.waitUntil(5_000L) {
            composeRule.onAllNodesWithText("Reset Gospels in 30 Days?").fetchSemanticsNodes().isNotEmpty()
        }
        composeRule.onNodeWithText("Reset Plan").performClick()
        composeRule.waitUntil(5_000L) {
            composeRule.onAllNodesWithText("Read Day 2").fetchSemanticsNodes().isEmpty()
        }
    }

    @Test
    fun savedViewModelEditsBookmarkNoteWith4000CharLimitAndPersistsMultiParagraphNote() = runTest {
        val annotationRepo = RoomAnnotationRepository(userDb, nowMs = { nowMillis })
        val scriptureRepo = FakeScriptureRepository()

        val savedBookmark = annotationRepo.saveBookmark(
            bookCode = "ROM",
            bookName = "Romans",
            chapter = 8,
            verse = 28,
            editionSlug = "clear-modern",
            verseTextSnapshot = "And we know that in all things God works for the good of those who love him.",
            note = "Initial note",
        )

        val viewModel = registerViewModel("saved-edit-vm") {
            SavedViewModel(
                annotationRepository = annotationRepo,
                scriptureRepository = scriptureRepo,
            )
        }

        viewModel.uiState.awaitMatching { it.bookmarks.size == 1 }

        viewModel.startEditingBookmarkNote(savedBookmark)
        val editingState = viewModel.uiState.awaitMatching { it.editingBookmark != null }
        assertEquals("Initial note", editingState.editingNoteDraft)
        assertEquals(MAX_BOOKMARK_NOTE_LENGTH, editingState.maxNoteLength)

        // Clamps above 4,000 chars and dismisses cleanly without mutating saved bookmark
        viewModel.onEditingNoteChange("Z".repeat(MAX_BOOKMARK_NOTE_LENGTH + 200))
        val clampedState = viewModel.uiState.awaitMatching {
            it.editingNoteDraft.length == MAX_BOOKMARK_NOTE_LENGTH
        }
        assertEquals(MAX_BOOKMARK_NOTE_LENGTH, clampedState.editingNoteDraft.length)

        viewModel.dismissEditBookmarkNote()
        val dismissedState = viewModel.uiState.awaitMatching { it.editingBookmark == null }
        assertEquals("", dismissedState.editingNoteDraft)
        assertEquals("Initial note", dismissedState.bookmarks.single().note)

        // Save a multi-paragraph note well past the legacy 280-char limit
        val longMultiParagraphNote = "First paragraph: ${"a".repeat(350)}\n\nSecond paragraph: ${"b".repeat(400)}"
        viewModel.startEditingBookmarkNote(savedBookmark)
        viewModel.onEditingNoteChange(longMultiParagraphNote)
        viewModel.saveEditedBookmarkNote()

        val savedState = viewModel.uiState.awaitMatching {
            it.editingBookmark == null && it.bookmarks.singleOrNull()?.note == longMultiParagraphNote
        }
        assertEquals(longMultiParagraphNote, savedState.bookmarks.single().note)
    }

    @Test
    fun savedScreenUiEditsBookmarkNoteUpTo4000CharsAndDisplaysMultiLineNote() = runTest {
        val annotationRepo = RoomAnnotationRepository(userDb, nowMs = { nowMillis })
        val scriptureRepo = FakeScriptureRepository()
        val initialNote = "Line 1: Context\nLine 2: Cross reference\nLine 3: Application"

        annotationRepo.saveBookmark(
            bookCode = "ROM",
            bookName = "Romans",
            chapter = 8,
            verse = 28,
            editionSlug = "clear-modern",
            verseTextSnapshot = "And we know that in all things God works for the good of those who love him.",
            note = initialNote,
        )

        val viewModel = registerViewModel("saved-edit-ui-vm") {
            SavedViewModel(annotationRepo, scriptureRepo)
        }

        composeRule.setContent {
            AibTheme(themeMode = ThemeMode.LIGHT) {
                SavedScreen(
                    viewModel = viewModel,
                    onOpenVerse = { _, _, _, _ -> },
                )
            }
        }

        composeRule.waitUntil(5_000L) {
            composeRule.onAllNodesWithText(initialNote).fetchSemanticsNodes().isNotEmpty()
        }
        composeRule.onNodeWithText(initialNote).assertIsDisplayed()

        // Open bookmark note editor via 48dp Edit note icon
        composeRule.onNodeWithContentDescription("Edit note")
            .assertIsDisplayed()
            .assertWidthIsAtLeast(48.dp)
            .assertHeightIsAtLeast(48.dp)
            .performClick()

        composeRule.waitUntil(5_000L) {
            composeRule.onAllNodesWithContentDescription("Bookmark note editor").fetchSemanticsNodes().isNotEmpty()
        }
        composeRule.onNodeWithText("${initialNote.length}/$MAX_BOOKMARK_NOTE_LENGTH").assertIsDisplayed()

        // Verify 4,000-char clamping in editor counter
        val overLimitText = "N".repeat(MAX_BOOKMARK_NOTE_LENGTH + 100)
        composeRule.onNodeWithContentDescription("Bookmark note editor")
            .performTextReplacement(overLimitText)
        composeRule.waitUntil(5_000L) {
            composeRule.onAllNodesWithText("$MAX_BOOKMARK_NOTE_LENGTH/$MAX_BOOKMARK_NOTE_LENGTH")
                .fetchSemanticsNodes().isNotEmpty()
        }

        // Save a >280-char multi-line note and verify it renders on the card
        val updatedNote = "Updated reflection line 1\nLine 2 past 280 chars: ${"k".repeat(300)}"
        composeRule.onNodeWithContentDescription("Bookmark note editor")
            .performTextReplacement(updatedNote)
        composeRule.onNodeWithContentDescription("Save bookmark note")
            .performScrollTo()
            .assertHeightIsAtLeast(48.dp)
            .performClick()

        composeRule.waitUntil(5_000L) {
            composeRule.onAllNodesWithText(updatedNote).fetchSemanticsNodes().isNotEmpty()
        }
        composeRule.onNodeWithText(updatedNote).assertIsDisplayed()
    }
}
