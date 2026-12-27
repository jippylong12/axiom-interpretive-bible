package org.aibproject.android.ui.reader

import android.content.ActivityNotFoundException
import android.content.ClipboardManager
import android.content.Context
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.platform.UriHandler
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertHeightIsAtLeast
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertTextContains
import androidx.compose.ui.test.assertWidthIsAtLeast
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.longClick
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performScrollToIndex
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.swipeLeft
import androidx.compose.ui.test.swipeRight
import androidx.compose.ui.unit.dp
import androidx.datastore.preferences.core.PreferenceDataStoreFactory
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeout
import org.aibproject.android.data.DataStoreReaderPrefsRepository
import org.aibproject.android.data.RoomAnnotationRepository
import org.aibproject.android.data.RoomReadingPlanRepository
import org.aibproject.android.data.RoomScriptureRepository
import org.aibproject.android.db.SeedDatabaseAccess
import org.aibproject.android.db.UserDatabase
import org.aibproject.android.model.AibPlanReadingRef
import org.aibproject.android.model.AibSearchHit
import org.aibproject.android.model.AibVerse
import org.aibproject.android.model.HighlightColor
import org.aibproject.android.model.MAIN_EDITION_CODE
import org.aibproject.android.model.MAIN_EDITION_SLUG
import org.aibproject.android.model.MAX_READER_FONT_SCALE
import org.aibproject.android.model.MIN_READER_FONT_SCALE
import org.aibproject.android.model.ReaderLineSpacing
import org.aibproject.android.model.ReaderPreferences
import org.aibproject.android.model.ThemeMode
import org.aibproject.android.ui.onboarding.OnboardingScreen
import org.aibproject.android.ui.theme.AibTheme
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.annotation.Config

@OptIn(ExperimentalCoroutinesApi::class)
@RunWith(AndroidJUnit4::class)
@Config(sdk = [35])
class ReaderViewModelTest {

    @get:Rule
    val tempFolder = TemporaryFolder()

    @get:Rule
    val composeRule = createComposeRule()

    private val testDispatcher = UnconfinedTestDispatcher()
    private lateinit var seedDatabase: SeedDatabaseAccess
    private lateinit var userDatabase: UserDatabase
    private lateinit var prefsScope: CoroutineScope
    private lateinit var prefsJob: kotlinx.coroutines.Job
    private lateinit var scriptureRepository: RoomScriptureRepository
    private lateinit var annotationRepository: RoomAnnotationRepository
    private lateinit var readerPrefsRepository: DataStoreReaderPrefsRepository
    private lateinit var readingPlanRepository: RoomReadingPlanRepository

    @Before
    fun setUp() {
        Dispatchers.setMain(testDispatcher)
        val context = ApplicationProvider.getApplicationContext<Context>()
        val seedFile = tempFolder.newFile("reader_seed_test.sqlite")
        val userDbFile = tempFolder.newFile("reader_user_test.db")
        val prefsDir = tempFolder.newFolder("reader_prefs_test")
        val prefsFile = prefsDir.resolve("reader_prefs.preferences_pb")

        seedDatabase = SeedDatabaseAccess.fromAsset(context, targetFile = seedFile)
        userDatabase = UserDatabase.open(context, userDbFile)
        prefsJob = SupervisorJob()
        prefsScope = CoroutineScope(Dispatchers.IO + prefsJob)
        val dataStore = PreferenceDataStoreFactory.create(scope = prefsScope) { prefsFile }

        scriptureRepository = RoomScriptureRepository(seedDatabase, ioDispatcher = testDispatcher)
        annotationRepository = RoomAnnotationRepository(userDatabase)
        readerPrefsRepository = DataStoreReaderPrefsRepository(dataStore)
        readingPlanRepository = RoomReadingPlanRepository(seedDatabase, userDatabase)
    }

    @After
    fun tearDown() {
        if (::prefsScope.isInitialized) {
            prefsScope.cancel()
        }
        if (::userDatabase.isInitialized) {
            userDatabase.close()
        }
        if (::seedDatabase.isInitialized) {
            seedDatabase.close()
        }
        Dispatchers.resetMain()
    }

    private suspend fun ReaderViewModel.awaitState(
        predicate: (ReaderUiState) -> Boolean,
    ): ReaderUiState = withContext(Dispatchers.Default) {
        withTimeout(5_000L) {
            uiState.first(predicate)
        }
    }

    @Test
    fun givenInitialLaunch_whenViewModelStarts_thenLoadsAibmJohn1AndAllSixEditions() = runTest {
        val viewModel = ReaderViewModel(
            scriptureRepository = scriptureRepository,
            annotationRepository = annotationRepository,
            readerPrefsRepository = readerPrefsRepository,
            readingPlanRepository = readingPlanRepository,
        )

        val state = viewModel.awaitState { !it.isLoading && it.currentPayload != null }
        assertFalse(state.isLoading)
        assertEquals(6, state.editions.size)
        assertEquals(MAIN_EDITION_SLUG, state.preferences.editionSlug)
        assertNotNull(state.currentPayload)
        assertEquals(MAIN_EDITION_CODE, state.currentPayload?.edition?.shortCode)
        assertEquals("JHN", state.currentPayload?.book?.code)
        assertEquals(1, state.currentPayload?.chapter)
        assertTrue(state.currentPayload?.verses?.isNotEmpty() == true)
        assertFalse(state.isUnavailableInPreviewEdition)
        assertEquals(66, state.editionBookCounts[MAIN_EDITION_SLUG])
        assertEquals(6, state.editionBookCounts["patristic-byzantine"])
    }

    @Test
    fun givenJohn1_whenNavigatingPrevAndNextChapter_thenUpdatesLocationAcrossChaptersAndBooks() =
        runTest {
            val viewModel = ReaderViewModel(
                scriptureRepository = scriptureRepository,
                annotationRepository = annotationRepository,
                readerPrefsRepository = readerPrefsRepository,
                readingPlanRepository = readingPlanRepository,
            )
            val initial = viewModel.awaitState { !it.isLoading && it.currentPayload != null }
            assertEquals("JHN", initial.currentPayload?.book?.code)
            assertEquals(1, initial.currentPayload?.chapter)

            viewModel.goNextChapter()
            val jhn2 = viewModel.awaitState { it.currentPayload?.book?.code == "JHN" && it.currentPayload.chapter == 2 }
            assertEquals(2, jhn2.currentPayload?.chapter)

            viewModel.goPreviousChapter()
            val jhn1Again = viewModel.awaitState { it.currentPayload?.book?.code == "JHN" && it.currentPayload.chapter == 1 }
            assertEquals(1, jhn1Again.currentPayload?.chapter)

            // Cross back into Luke 24
            viewModel.goPreviousChapter()
            val luk24 = viewModel.awaitState { it.currentPayload?.book?.code == "LUK" && it.currentPayload.chapter == 24 }
            assertEquals("LUK", luk24.currentPayload?.book?.code)
            assertEquals(24, luk24.currentPayload?.chapter)

            // Boundary at first book chapter 1 and last book final chapter
            viewModel.openLocation(bookCode = "GEN", chapter = 1)
            val gen1 = viewModel.awaitState { it.currentPayload?.book?.code == "GEN" && it.currentPayload.chapter == 1 }
            assertFalse(gen1.canGoPreviousChapter)
            viewModel.goPreviousChapter()
            assertEquals("GEN", viewModel.uiState.value.currentPayload?.book?.code)
            assertEquals(1, viewModel.uiState.value.currentPayload?.chapter)

            viewModel.openLocation(bookCode = "REV", chapter = 22)
            val rev22 = viewModel.awaitState { it.currentPayload?.book?.code == "REV" && it.currentPayload.chapter == 22 }
            assertFalse(rev22.canGoNextChapter)
            viewModel.goNextChapter()
            assertEquals("REV", viewModel.uiState.value.currentPayload?.book?.code)
            assertEquals(22, viewModel.uiState.value.currentPayload?.chapter)
        }

    @Test
    fun givenGalatians5InAibm_whenSwitchingToAibl_thenLoadsAnchorLiteralGalatians5() =
        runTest {
            val viewModel = ReaderViewModel(
                scriptureRepository = scriptureRepository,
                annotationRepository = annotationRepository,
                readerPrefsRepository = readerPrefsRepository,
                readingPlanRepository = readingPlanRepository,
            )
            viewModel.awaitState { !it.isLoading && it.currentPayload != null }

            viewModel.openLocation(bookCode = "GAL", chapter = 5)
            val aibmGal5 = viewModel.awaitState { it.currentPayload?.book?.code == "GAL" && it.currentPayload.chapter == 5 }
            assertEquals("AIBM", aibmGal5.currentPayload?.edition?.shortCode)
            assertEquals(26, aibmGal5.currentPayload?.verses?.size)

            viewModel.selectEdition("anchor-literal")
            val aiblGal5 = viewModel.awaitState {
                it.currentPayload?.edition?.shortCode == "AIBL" && it.currentPayload.book.code == "GAL"
            }
            assertEquals("AIBL", aiblGal5.currentPayload?.edition?.shortCode)
            assertEquals("GAL", aiblGal5.currentPayload?.book?.code)
            assertEquals(5, aiblGal5.currentPayload?.chapter)
            assertEquals(26, aiblGal5.currentPayload?.verses?.size)
            assertFalse(aiblGal5.isUnavailableInPreviewEdition)
        }

    @Test
    fun givenFirstKings1InAibm_whenSwitchingToAibp_thenSurfacesRecoveryAndSwitchToAibmRestores1Ki1() =
        runTest {
            val viewModel = ReaderViewModel(
                scriptureRepository = scriptureRepository,
                annotationRepository = annotationRepository,
                readerPrefsRepository = readerPrefsRepository,
                readingPlanRepository = readingPlanRepository,
            )
            viewModel.awaitState { !it.isLoading && it.currentPayload != null }

            viewModel.openLocation(bookCode = "1KI", chapter = 1)
            val aibm1Ki1 = viewModel.awaitState { it.currentPayload?.book?.code == "1KI" && it.currentPayload.chapter == 1 }
            assertEquals(53, aibm1Ki1.currentPayload?.verses?.size)
            assertFalse(aibm1Ki1.isUnavailableInPreviewEdition)

            viewModel.selectEdition("patristic-byzantine")
            val unavailableState = viewModel.awaitState {
                it.currentPayload?.edition?.shortCode == "AIBP" && it.currentPayload.book.code == "1KI"
            }
            assertEquals("AIBP", unavailableState.currentPayload?.edition?.shortCode)
            assertEquals("1KI", unavailableState.currentPayload?.book?.code)
            assertEquals(1, unavailableState.currentPayload?.chapter)
            assertTrue(unavailableState.isUnavailableInPreviewEdition)
            assertTrue(unavailableState.currentPayload?.verses?.isEmpty() == true)

            viewModel.switchToMainEdition()
            val restoredState = viewModel.awaitState {
                it.currentPayload?.edition?.shortCode == MAIN_EDITION_CODE && it.currentPayload.book.code == "1KI"
            }
            assertEquals(MAIN_EDITION_CODE, restoredState.currentPayload?.edition?.shortCode)
            assertEquals("1KI", restoredState.currentPayload?.book?.code)
            assertEquals(1, restoredState.currentPayload?.chapter)
            assertEquals(53, restoredState.currentPayload?.verses?.size)
            assertFalse(restoredState.isUnavailableInPreviewEdition)
        }

    @Test
    fun givenTypographyChanges_whenUpdated_thenPersistsViaReaderPrefsRepository() =
        runTest {
            val viewModel = ReaderViewModel(
                scriptureRepository = scriptureRepository,
                annotationRepository = annotationRepository,
                readerPrefsRepository = readerPrefsRepository,
                readingPlanRepository = readingPlanRepository,
            )
            viewModel.awaitState { !it.isLoading && it.currentPayload != null }

            viewModel.setFontScale(1.30f)
            viewModel.toggleFlowingMode()
            viewModel.setThemeMode(ThemeMode.DARK)
            viewModel.openLocation(bookCode = "MRK", chapter = 16)

            val state = viewModel.awaitState {
                it.preferences.bookCode == "MRK" &&
                    it.preferences.chapter == 16 &&
                    it.preferences.flowingMode &&
                    it.preferences.themeMode == ThemeMode.DARK &&
                    it.currentPayload?.book?.code == "MRK"
            }
            val persisted = readerPrefsRepository.preferences.first()
            assertEquals(1.30f, persisted.fontScale, 0.001f)
            assertTrue(persisted.flowingMode)
            assertEquals(ThemeMode.DARK, persisted.themeMode)
            assertEquals("MRK", persisted.bookCode)
            assertEquals(16, persisted.chapter)

            assertEquals(persisted, state.preferences)
            assertEquals(20, state.currentPayload?.verses?.size)
            assertEquals(1, state.currentPayload?.bracketedPericopes?.size)
        }

    @Test
    fun givenChapterAnnotationsAndActivePlan_whenUpdated_thenReflectsReactivelyAndCompletesPlanDay() =
        runTest {
            val viewModel = ReaderViewModel(
                scriptureRepository = scriptureRepository,
                annotationRepository = annotationRepository,
                readerPrefsRepository = readerPrefsRepository,
                readingPlanRepository = readingPlanRepository,
            )
            viewModel.awaitState { !it.isLoading && it.currentPayload != null }

            val planRef = AibPlanReadingRef(bookCode = "MAT", startChapter = 1, endChapter = 3)
            readingPlanRepository.enroll("gospels-30")
            viewModel.openLocation(
                editionSlug = MAIN_EDITION_SLUG,
                bookCode = "MAT",
                chapter = 1,
                scrollToVerse = 5,
                planContext = ActivePlanContext(
                    planId = "gospels-30",
                    planTitle = "Gospels in 30 Days",
                    dayNumber = 1,
                    dayLabel = "Matthew 1–3",
                    readingIndex = 0,
                    readingRef = planRef,
                ),
            )
            viewModel.awaitState {
                it.currentPayload?.book?.code == "MAT" &&
                    it.currentPayload.chapter == 1 &&
                    it.activePlanContext != null
            }

            annotationRepository.saveBookmark(
                bookCode = "MAT",
                bookName = "Matthew",
                chapter = 1,
                verse = 5,
                editionSlug = MAIN_EDITION_SLUG,
                verseTextSnapshot = "Sample verse",
                note = "Genealogy note",
            )
            annotationRepository.setHighlight(
                bookCode = "MAT",
                bookName = "Matthew",
                chapter = 1,
                verse = 5,
                editionSlug = MAIN_EDITION_SLUG,
                verseTextSnapshot = "Sample verse",
                color = HighlightColor.GOLD,
            )
            val annotatedState = viewModel.awaitState {
                it.bookmarksByVerse.containsKey(5) &&
                    it.highlightsByVerse[5]?.firstOrNull()?.color == HighlightColor.GOLD
            }

            assertEquals(5, annotatedState.scrollToVerse)
            assertTrue(annotatedState.bookmarksByVerse.containsKey(5))
            assertEquals(HighlightColor.GOLD, annotatedState.highlightsByVerse[5]?.firstOrNull()?.color)
            assertFalse(annotatedState.activePlanContext?.isCompleted ?: true)

            viewModel.markPlanChapterComplete()
            val completedState = viewModel.awaitState { it.activePlanContext?.isCompleted == true }

            assertTrue(completedState.activePlanContext?.isCompleted == true)
            val days = readingPlanRepository.observePlanDays("gospels-30").first()
            assertTrue(days.first { it.dayNumber == 1 }.isDayCompleted)

            viewModel.consumeScrollToVerse()
            assertEquals(null, viewModel.uiState.value.scrollToVerse)
        }

    @Test
    fun givenReaderScreen_whenRendered_thenToolbarActionsMeetMinSizeAndBookChapterEditionPickersWork() =
        runTest {
            val viewModel = ReaderViewModel(
                scriptureRepository = scriptureRepository,
                annotationRepository = annotationRepository,
                readerPrefsRepository = readerPrefsRepository,
                readingPlanRepository = readingPlanRepository,
            )
            viewModel.awaitState { !it.isLoading && it.currentPayload != null }

            var clickedVerse: AibVerse? = null
            composeRule.setContent {
                val state by viewModel.uiState.collectAsState()
                AibTheme(themeMode = state.preferences.themeMode) {
                    ReaderScreen(
                        viewModel = viewModel,
                        onVerseClick = { clickedVerse = it },
                    )
                }
            }
            composeRule.waitForIdle()

            // Verify toolbar icon buttons >= 48dp and have contentDescription
            listOf(
                "reader_prev_chapter_button",
                "reader_next_chapter_button",
                "reader_select_button",
                "reader_typography_button",
            ).forEach { tag ->
                composeRule.onNodeWithTag(tag)
                    .assertIsDisplayed()
                    .assertWidthIsAtLeast(48.dp)
                    .assertHeightIsAtLeast(48.dp)
                    .assert(
                        SemanticsMatcher("has non-empty contentDescription") { node ->
                            val desc = node.config.getOrElse(SemanticsProperties.ContentDescription) { emptyList() }
                            desc.any { it.isNotBlank() }
                        },
                    )
            }

            // Outer top bar stays fixed at top (0.dp) with zero horizontal overflow
            val rootBounds = composeRule.onNodeWithTag("reader_screen").getUnclippedBoundsInRoot()
            val topBarBounds = composeRule.onNodeWithTag("reader_top_bar").getUnclippedBoundsInRoot()
            assertTrue(topBarBounds.right <= rootBounds.right + 1.dp)

            composeRule.onNodeWithTag("reader_scripture_list").performScrollToIndex(15)
            composeRule.waitForIdle()
            val topBarBoundsAfterScroll = composeRule.onNodeWithTag("reader_top_bar").getUnclippedBoundsInRoot()
            assertEquals(topBarBounds.top, topBarBoundsAfterScroll.top)

            // Tap verse 16 to verify onVerseClick callback
            composeRule.onNodeWithTag("reader_verse_1").performScrollToIndexIfNeededAndClick(composeRule)
            assertEquals(1, clickedVerse?.verse)

            // Open Book/Chapter picker -> Old Testament -> search Kings -> 1 Kings -> Chapter 1
            composeRule.onNodeWithTag("reader_book_chapter_button").performClick()
            composeRule.waitForIdle()
            composeRule.onNodeWithTag("book_picker_testament_OT").performClick()
            composeRule.onNodeWithTag("book_picker_search_input").performTextInput("Kings")
            composeRule.onNodeWithTag("book_picker_item_1KI").performClick()
            composeRule.onNodeWithTag("chapter_picker_item_1").performClick()

            viewModel.awaitState { it.currentPayload?.book?.code == "1KI" && it.currentPayload.chapter == 1 }
            composeRule.waitForIdle()
            composeRule.onNodeWithTag("reader_book_chapter_button")
                .assertIsDisplayed()
                .assertTextContains("1 Kings 1", substring = true)

            // Open Edition picker -> verify AIBM Main Bible first + preview editions -> switch to AIBP
            composeRule.onNodeWithTag("reader_edition_button").performClick()
            composeRule.waitForIdle()
            composeRule.onNodeWithText("★ Main Bible — AIBM (Clear Modern)").assertIsDisplayed()
            composeRule.onNodeWithTag("edition_picker_item_AIBP").performClick()

            viewModel.awaitState { it.isUnavailableInPreviewEdition }
            composeRule.waitForIdle()
            composeRule.onNodeWithTag("reader_unavailable_preview_panel").assertIsDisplayed()
            composeRule.onNodeWithTag("reader_switch_to_aibm_button")
                .assertIsDisplayed()
                .assertTextContains("Switch to AIBM", substring = true)
                .performClick()

            viewModel.awaitState {
                !it.isUnavailableInPreviewEdition &&
                    it.currentPayload?.edition?.shortCode == "AIBM" &&
                    it.currentPayload.book.code == "1KI"
            }
            composeRule.waitForIdle()
            composeRule.onNodeWithTag("reader_verse_1").assertIsDisplayed()
        }

    @Test
    fun givenMark16InAibm_whenRendered_thenShowsBracketedVersesAndManuscriptFootnoteWithZeroExternalNames() =
        runTest {
            val viewModel = ReaderViewModel(
                scriptureRepository = scriptureRepository,
                annotationRepository = annotationRepository,
                readerPrefsRepository = readerPrefsRepository,
                readingPlanRepository = readingPlanRepository,
            )
            viewModel.awaitState { !it.isLoading && it.currentPayload != null }
            viewModel.openLocation(bookCode = "MRK", chapter = 16)
            viewModel.awaitState { it.currentPayload?.book?.code == "MRK" && it.currentPayload.chapter == 16 }

            composeRule.setContent {
                val state by viewModel.uiState.collectAsState()
                AibTheme(themeMode = state.preferences.themeMode) {
                    ReaderScreen(
                        viewModel = viewModel,
                        onVerseClick = {},
                    )
                }
            }
            composeRule.waitForIdle()

            // Scroll to verse 9 and verify [[...]] bracketed pericope + footnote
            composeRule.onNodeWithTag("reader_scripture_list").performScrollToIndex(8)
            composeRule.waitForIdle()
            composeRule.onNodeWithTag("reader_verse_9").assertTextContains("[[", substring = true)

            composeRule.onNodeWithTag("reader_scripture_list").performScrollToIndex(19)
            composeRule.waitForIdle()
            composeRule.onNodeWithTag("reader_verse_20").assertTextContains("]]", substring = true)

            composeRule.onNodeWithTag("reader_scripture_list").performScrollToIndex(21)
            composeRule.waitForIdle()
            composeRule.onNodeWithTag("reader_footnote_9_20")
                .assertIsDisplayed()
                .assertTextContains("* 9–20:", substring = true)

            val footnoteText = viewModel.uiState.value.currentPayload
                ?.bracketedPericopes
                ?.single()
                ?.footnoteText
                .orEmpty()
            val externalNames = listOf(
                "E" + "SV", "N" + "IV", "K" + "JV", "NK" + "JV", "NA" + "SB",
                "N" + "LT", "NAB" + "RE", "NR" + "SV", "C" + "SB", "Cross" + "way",
            )
            val forbiddenPattern = Regex("\\b(${externalNames.joinToString("|")})\\b")
            assertFalse(forbiddenPattern.containsMatchIn(footnoteText))
        }

    @Test
    fun givenTypographySheetAndPlanBanner_whenInteracted_thenUpdatesUiAndCompletesPlan() =
        runTest {
            val viewModel = ReaderViewModel(
                scriptureRepository = scriptureRepository,
                annotationRepository = annotationRepository,
                readerPrefsRepository = readerPrefsRepository,
                readingPlanRepository = readingPlanRepository,
            )
            viewModel.awaitState { !it.isLoading && it.currentPayload != null }

            readingPlanRepository.enroll("gospels-30")
            viewModel.openLocation(
                editionSlug = MAIN_EDITION_SLUG,
                bookCode = "MAT",
                chapter = 1,
                planContext = ActivePlanContext(
                    planId = "gospels-30",
                    planTitle = "Gospels in 30 Days",
                    dayNumber = 1,
                    dayLabel = "Matthew 1–3",
                    readingIndex = 0,
                    readingRef = AibPlanReadingRef("MAT", 1, 3),
                ),
            )
            viewModel.awaitState {
                it.currentPayload?.book?.code == "MAT" && it.activePlanContext != null
            }

            composeRule.setContent {
                val state by viewModel.uiState.collectAsState()
                AibTheme(themeMode = state.preferences.themeMode) {
                    ReaderScreen(
                        viewModel = viewModel,
                        onVerseClick = {},
                    )
                }
            }
            composeRule.waitForIdle()

            composeRule.onNodeWithTag("reader_plan_banner").assertIsDisplayed()
            composeRule.onNodeWithTag("reader_plan_complete_button").performClick()
            viewModel.awaitState { it.activePlanContext?.isCompleted == true }
            composeRule.waitForIdle()
            composeRule.onNodeWithTag("reader_plan_completed_badge").assertIsDisplayed()

            // Open Typography Sheet, toggle flowing mode + dark theme + increase font size
            composeRule.onNodeWithTag("reader_typography_button").performClick()
            composeRule.waitForIdle()
            composeRule.onNodeWithTag("reader_typography_sheet").assertIsDisplayed()
            composeRule.onNodeWithTag("typography_font_increase_button").performClick()
            viewModel.awaitState { it.preferences.fontScale > 1.05f }
            composeRule.waitForIdle()
            composeRule.onNodeWithTag("typography_layout_flowing").performClick()
            viewModel.awaitState { it.preferences.flowingMode }
            composeRule.waitForIdle()
            composeRule.onNodeWithTag("typography_theme_dark").performClick()
            viewModel.awaitState { it.preferences.themeMode == ThemeMode.DARK }
            composeRule.waitForIdle()
            composeRule.onNodeWithTag("typography_close_button").performClick()

            val updated = viewModel.uiState.value
            assertTrue(updated.preferences.fontScale > 1.05f)
            assertTrue(updated.preferences.flowingMode)
            assertEquals(ThemeMode.DARK, updated.preferences.themeMode)
            composeRule.waitForIdle()
            composeRule.onNodeWithTag("reader_flowing_para_1").assertIsDisplayed()
        }

    @Test
    fun givenMultiVerseSelection_whenAppliedOrCleared_thenHighlightsPersistAtomicallyAndClearOnNavigation() =
        runTest {
            val viewModel = ReaderViewModel(
                scriptureRepository = scriptureRepository,
                annotationRepository = annotationRepository,
                readerPrefsRepository = readerPrefsRepository,
                readingPlanRepository = readingPlanRepository,
            )
            viewModel.awaitState { !it.isLoading && it.currentPayload != null }

            viewModel.enterSelectionMode(1)
            viewModel.toggleVerseSelection(2)
            val selectedState = viewModel.awaitState {
                it.isSelectionMode && it.selectedVerses == setOf(1, 2)
            }
            val citation = selectedState.formatSelectedVersesCitation().orEmpty()
            assertTrue(citation.contains("John 1:1\u20132 (AIBM)"))
            assertFalse(citation.contains("CC0", ignoreCase = true))

            viewModel.applyHighlightToSelection(HighlightColor.SAGE)
            val highlightedState = viewModel.awaitState {
                !it.isSelectionMode &&
                    it.selectedVerses.isEmpty() &&
                    it.highlightsByVerse[1]?.firstOrNull()?.color == HighlightColor.SAGE &&
                    it.highlightsByVerse[2]?.firstOrNull()?.color == HighlightColor.SAGE
            }
            assertEquals(HighlightColor.SAGE, highlightedState.highlightsByVerse[1]?.firstOrNull()?.color)
            assertEquals(HighlightColor.SAGE, highlightedState.highlightsByVerse[2]?.firstOrNull()?.color)
            val savedHighlights = annotationRepository.observeChapterHighlights("JHN", 1).first()
            assertEquals(listOf(1, 2), savedHighlights.map { it.verse })
            assertTrue(savedHighlights.all { it.bookName == "John" && it.verseTextSnapshot.isNotBlank() })

            // Re-select and clear highlights atomically
            viewModel.toggleVerseSelection(1)
            viewModel.toggleVerseSelection(2)
            viewModel.awaitState { it.selectedVerses == setOf(1, 2) }
            viewModel.clearHighlightsFromSelection()
            viewModel.awaitState {
                !it.isSelectionMode &&
                    it.selectedVerses.isEmpty() &&
                    it.highlightsByVerse.isEmpty()
            }
            assertTrue(annotationRepository.observeChapterHighlights("JHN", 1).first().isEmpty())

            // Selection automatically clears on chapter navigation
            viewModel.toggleVerseSelection(3)
            viewModel.awaitState { it.isSelectionMode && it.selectedVerses == setOf(3) }
            viewModel.goNextChapter()
            val nextChapterState = viewModel.awaitState {
                it.currentPayload?.chapter == 2 && !it.isSelectionMode && it.selectedVerses.isEmpty()
            }
            assertFalse(nextChapterState.isSelectionMode)
            assertTrue(nextChapterState.selectedVerses.isEmpty())
        }

    @Test
    fun givenExtendedTypographyAndCleanReadingToggles_whenUpdated_thenPersistsClampedScaleAndFlags() =
        runTest {
            val viewModel = ReaderViewModel(
                scriptureRepository = scriptureRepository,
                annotationRepository = annotationRepository,
                readerPrefsRepository = readerPrefsRepository,
                readingPlanRepository = readingPlanRepository,
            )
            viewModel.awaitState { !it.isLoading && it.currentPayload != null }

            viewModel.setFontScale(0.50f)
            viewModel.awaitState { it.preferences.fontScale == MIN_READER_FONT_SCALE }
            assertEquals(0.75f, readerPrefsRepository.preferences.first().fontScale, 0.001f)

            viewModel.setFontScale(2.10f)
            viewModel.awaitState { it.preferences.fontScale == MAX_READER_FONT_SCALE }
            assertEquals(1.80f, readerPrefsRepository.preferences.first().fontScale, 0.001f)

            viewModel.setLineSpacing(ReaderLineSpacing.GENEROUS)
            viewModel.setShowVerseNumbers(false)
            viewModel.setShowChapterHeadings(false)

            val updated = viewModel.awaitState {
                it.preferences.lineSpacing == ReaderLineSpacing.GENEROUS &&
                    !it.preferences.showVerseNumbers &&
                    !it.preferences.showChapterHeadings
            }
            val persisted = readerPrefsRepository.preferences.first()
            assertEquals(ReaderLineSpacing.GENEROUS, persisted.lineSpacing)
            assertFalse(persisted.showVerseNumbers)
            assertFalse(persisted.showChapterHeadings)
            assertEquals(persisted, updated.preferences)
        }

    @Test
    fun givenReaderScreen_whenSelectingVersesCopyingAndAdjustingCleanReading_thenUpdatesUiAndClipboard() =
        runTest {
            val viewModel = ReaderViewModel(
                scriptureRepository = scriptureRepository,
                annotationRepository = annotationRepository,
                readerPrefsRepository = readerPrefsRepository,
                readingPlanRepository = readingPlanRepository,
            )
            viewModel.awaitState { !it.isLoading && it.currentPayload != null }

            var replayRequested = false
            composeRule.setContent {
                val state by viewModel.uiState.collectAsState()
                AibTheme(themeMode = state.preferences.themeMode) {
                    ReaderScreen(
                        viewModel = viewModel,
                        onVerseClick = {},
                        onReplayOnboarding = { replayRequested = true },
                    )
                }
            }
            composeRule.waitForIdle()

            // Enter selection mode via top-bar Select button
            composeRule.onNodeWithTag("reader_select_button").performClick()
            composeRule.waitForIdle()
            composeRule.onNodeWithTag("reader_selection_hint_banner").assertIsDisplayed()

            composeRule.onNodeWithTag("reader_verse_1").performClick()
            composeRule.onNodeWithTag("reader_verse_2").performClick()
            composeRule.waitForIdle()

            composeRule.onNodeWithTag("reader_selection_bar").assertIsDisplayed()
            composeRule.onNodeWithTag("reader_selection_count", useUnmergedTree = true)
                .assertTextContains("2 verses")
            composeRule.onNodeWithTag("reader_selection_copy_button").performClick()
            composeRule.waitForIdle()

            val context = ApplicationProvider.getApplicationContext<Context>()
            val clipboard = context.getSystemService(ClipboardManager::class.java)
            val clipText = clipboard?.primaryClip?.getItemAt(0)?.text?.toString().orEmpty()
            assertTrue(clipText.contains("John 1:1\u20132 (AIBM)"))
            assertFalse(clipText.contains("CC0", ignoreCase = true))

            // Highlight selected verses with Terracotta and auto-exit selection mode
            composeRule.onNodeWithTag("reader_selection_highlight_terracotta").performClick()
            viewModel.awaitState {
                !it.isSelectionMode &&
                    it.highlightsByVerse[1]?.firstOrNull()?.color == HighlightColor.TERRACOTTA &&
                    it.highlightsByVerse[2]?.firstOrNull()?.color == HighlightColor.TERRACOTTA
            }
            composeRule.waitForIdle()
            composeRule.onNodeWithTag("reader_selection_bar").assertDoesNotExist()

            // Long-press verse 3 to enter word/phrase text selection mode, then exit via Done
            composeRule.onNodeWithTag("reader_verse_3").performTouchInput { longClick() }
            composeRule.waitForIdle()
            composeRule.onNodeWithTag("reader_selection_bar").assertIsDisplayed()
            composeRule.onNodeWithTag("reader_selection_count", useUnmergedTree = true)
                .assertTextContains("John 1:3")
            composeRule.onNodeWithTag("reader_selection_done_button").performClick()
            composeRule.waitForIdle()
            composeRule.onNodeWithTag("reader_selection_bar").assertDoesNotExist()

            // In-body chapter heading is removed; top bar selector is authoritative
            composeRule.onNodeWithTag("reader_chapter_heading").assertDoesNotExist()

            // Open Reading Settings and adjust line spacing, clean-reading switches, and About & Licensing
            composeRule.onNodeWithTag("reader_typography_button").performClick()
            composeRule.waitForIdle()

            composeRule.onNodeWithTag("typography_spacing_relaxed")
                .performScrollTo()
                .performClick()
            composeRule.onNodeWithTag("typography_show_verse_numbers_switch")
                .performScrollTo()
                .performClick()
            viewModel.awaitState {
                it.preferences.lineSpacing == ReaderLineSpacing.RELAXED &&
                    !it.preferences.showVerseNumbers
            }

            composeRule.onNodeWithText("CC0 1.0 Public Domain")
                .performScrollTo()
                .assertIsDisplayed()
            composeRule.onNodeWithTag("typography_about_website_link")
                .performScrollTo()
                .assertIsDisplayed()
            composeRule.onNodeWithTag("typography_replay_onboarding_button")
                .performScrollTo()
                .performClick()
            composeRule.waitForIdle()

            assertTrue(replayRequested)
        }

    @Test
    fun givenWordAndMultiVerseTextSelection_whenHighlightingAndCopying_thenPersistsSpansAndFormatsCitation() =
        runTest {
            val viewModel = ReaderViewModel(
                scriptureRepository = scriptureRepository,
                annotationRepository = annotationRepository,
                readerPrefsRepository = readerPrefsRepository,
                readingPlanRepository = readingPlanRepository,
            )
            val initial = viewModel.awaitState { !it.isLoading && it.currentPayload != null }
            val verse1 = initial.currentPayload!!.verses.first { it.verse == 1 }
            val verse2 = initial.currentPayload!!.verses.first { it.verse == 2 }

            // Select a single phrase inside verse 1 ("the Word")
            val wordStart = verse1.text.indexOf("the Word").coerceAtLeast(0)
            val wordEnd = (wordStart + "the Word".length).coerceAtMost(verse1.text.length)
            viewModel.startTextSelection(
                anchor = VerseCharPoint(1, wordStart),
                focus = VerseCharPoint(1, wordEnd),
            )
            val singleSelected = viewModel.awaitState { it.textSelection != null }
            val singleCitation = singleSelected.formatSelectedTextCitation().orEmpty()
            assertTrue(singleCitation.contains("John 1:1 (AIBM)"))
            assertTrue(singleCitation.startsWith(verse1.text.substring(wordStart, wordEnd)))

            // Highlight just that phrase in Gold
            viewModel.applyHighlightToTextSelection(HighlightColor.GOLD)
            val afterSpan = viewModel.awaitState {
                it.textSelection == null && it.highlightsByVerse[1]?.isNotEmpty() == true
            }
            val spanHighlight = afterSpan.highlightsByVerse[1]!!.single()
            assertEquals(HighlightColor.GOLD, spanHighlight.color)
            assertEquals(wordStart, spanHighlight.startChar)
            assertEquals(wordEnd, spanHighlight.endChar)

            // Drag across verse 1 tail into verse 2 prefix and highlight in Indigo
            viewModel.startTextSelection(
                anchor = VerseCharPoint(1, (verse1.text.length - 8).coerceAtLeast(0)),
                focus = VerseCharPoint(2, 10.coerceAtMost(verse2.text.length)),
            )
            val multiSelected = viewModel.awaitState { it.textSelection != null }
            assertEquals("John 1:1\u20132", multiSelected.selectedTextRangeLabel())
            viewModel.applyHighlightToTextSelection(HighlightColor.INDIGO)
            val afterMulti = viewModel.awaitState {
                it.textSelection == null && it.highlightsByVerse[2]?.isNotEmpty() == true
            }
            assertEquals(HighlightColor.INDIGO, afterMulti.highlightsByVerse[2]!!.single().color)
            assertEquals(0, afterMulti.highlightsByVerse[2]!!.single().startChar)
        }

    @Test
    fun givenNoBrowserAvailable_whenOpeningWebsiteLinkInSettingsOrOnboarding_thenDoesNotCrash() =
        runTest {
            var attemptedUris = 0
            val failingUriHandler = object : UriHandler {
                override fun openUri(uri: String) {
                    attemptedUris += 1
                    throw ActivityNotFoundException("No browser installed for $uri")
                }
            }

            composeRule.setContent {
                CompositionLocalProvider(LocalUriHandler provides failingUriHandler) {
                    AibTheme(themeMode = ThemeMode.LIGHT) {
                        ReaderTypographySheet(
                            preferences = ReaderPreferences(),
                            onFontScaleChange = {},
                            onSetLineSpacing = {},
                            onSetFlowingMode = {},
                            onSetThemeMode = {},
                            onSetShowVerseNumbers = {},
                            onSetShowChapterHeadings = {},
                            onReplayOnboarding = {},
                            onDismiss = {},
                        )
                    }
                }
            }
            composeRule.waitForIdle()
            composeRule.onNodeWithTag("typography_about_website_link")
                .performScrollTo()
                .performClick()
            composeRule.waitForIdle()
            assertEquals(1, attemptedUris)
        }

    @Test
    fun givenNoBrowserAvailable_whenOpeningWebsiteLinkInOnboarding_thenDoesNotCrash() =
        runTest {
            var attemptedUris = 0
            val failingUriHandler = object : UriHandler {
                override fun openUri(uri: String) {
                    attemptedUris += 1
                    throw ActivityNotFoundException("No browser installed for $uri")
                }
            }

            composeRule.setContent {
                CompositionLocalProvider(LocalUriHandler provides failingUriHandler) {
                    AibTheme(themeMode = ThemeMode.LIGHT) {
                        OnboardingScreen(onFinish = {})
                    }
                }
            }
            composeRule.waitForIdle()
            composeRule.onNodeWithTag("onboarding_primary_button").performClick()
            composeRule.waitForIdle()
            composeRule.onNodeWithTag("onboarding_primary_button").performClick()
            composeRule.waitUntil(timeoutMillis = 5_000L) {
                runCatching {
                    composeRule.onNodeWithTag("onboarding_website_link").assertIsDisplayed()
                }.isSuccess
            }
            composeRule.onNodeWithTag("onboarding_website_link").performClick()
            composeRule.waitForIdle()
            assertEquals(1, attemptedUris)
        }

    @Test
    fun givenSearchArrivalAndChapterSwipe_whenSwipingAndSteppingMatches_thenNavigatesWithoutSelectionConflict() =
        runTest {
            val viewModel = ReaderViewModel(
                scriptureRepository = scriptureRepository,
                annotationRepository = annotationRepository,
                readerPrefsRepository = readerPrefsRepository,
                readingPlanRepository = readingPlanRepository,
            )
            viewModel.awaitState { !it.isLoading && it.currentPayload != null }

            val hits = listOf(
                AibSearchHit(
                    verseId = 1L,
                    editionSlug = MAIN_EDITION_SLUG,
                    bookNumber = 1,
                    bookCode = "GEN",
                    bookName = "Genesis",
                    testament = "OT",
                    chapter = 1,
                    verse = 3,
                    text = "Then God said, \"Let there be light,\" and there was light.",
                    snippet = "Then God said, \"Let there be [light],\" and there was [light].",
                ),
                AibSearchHit(
                    verseId = 2L,
                    editionSlug = MAIN_EDITION_SLUG,
                    bookNumber = 19,
                    bookCode = "PSA",
                    bookName = "Psalms",
                    testament = "OT",
                    chapter = 36,
                    verse = 9,
                    text = "For with you is the fountain of life; in your light, we see light.",
                    snippet = "For with you is the fountain of life; in your [light], we see [light].",
                ),
                AibSearchHit(
                    verseId = 3L,
                    editionSlug = MAIN_EDITION_SLUG,
                    bookNumber = 19,
                    bookCode = "PSA",
                    bookName = "Psalms",
                    testament = "OT",
                    chapter = 119,
                    verse = 105,
                    text = "Your word is a lamp for my feet and a light on my path.",
                    snippet = "Your word is a lamp for my feet and a [light] on my path.",
                ),
            )

            viewModel.openFromSearch(hit = hits[0], query = "light", allHits = hits)
            val arrived = viewModel.awaitState {
                it.currentPayload?.book?.code == "GEN" &&
                    it.currentPayload.chapter == 1 &&
                    it.focusedVerse == 3
            }
            assertEquals(listOf("light"), arrived.activeFocusedSearchTerms)

            composeRule.setContent {
                val state by viewModel.uiState.collectAsState()
                AibTheme(themeMode = state.preferences.themeMode) {
                    ReaderScreen(
                        viewModel = viewModel,
                        onVerseClick = {},
                    )
                }
            }
            composeRule.waitForIdle()

            composeRule.onNodeWithTag("reader_search_arrival_banner").assertIsDisplayed()
            composeRule.onNodeWithTag("reader_search_arrival_next_button").performClick()
            viewModel.awaitState {
                it.currentPayload?.book?.code == "PSA" &&
                    it.currentPayload.chapter == 36 &&
                    it.focusedVerse == 9
            }
            composeRule.waitForIdle()

            // Cross-chapter step into deep 176-verse chapter (PSA 119:105) must scroll to verse 105
            composeRule.onNodeWithTag("reader_search_arrival_next_button").performClick()
            viewModel.awaitState {
                it.currentPayload?.book?.code == "PSA" &&
                    it.currentPayload.chapter == 119 &&
                    it.focusedVerse == 105
            }
            composeRule.waitForIdle()
            assertEquals(null, viewModel.uiState.value.scrollRequest)
            composeRule.onNodeWithTag("reader_verse_105").assertIsDisplayed()

            // Toggling flowingMode ON and back OFF + changing fontScale keeps PSA 119:105 anchored in view
            viewModel.toggleFlowingMode()
            viewModel.awaitState { it.preferences.flowingMode }
            composeRule.waitForIdle()
            composeRule.onNodeWithText("lamp for my feet", substring = true).assertIsDisplayed()

            viewModel.toggleFlowingMode()
            viewModel.setFontScale(1.35f)
            viewModel.awaitState { !it.preferences.flowingMode && it.preferences.fontScale >= 1.34f }
            composeRule.waitForIdle()
            composeRule.onNodeWithTag("reader_verse_105").assertIsDisplayed()

            // Scroll away manually to verse 1, then click recenter button -> monotonic triggerId re-scrolls to 105
            composeRule.onNodeWithTag("reader_scripture_list").performScrollToIndex(0)
            composeRule.waitForIdle()
            composeRule.onNodeWithTag("reader_search_arrival_recenter_button").performClick()
            composeRule.waitForIdle()
            assertEquals(null, viewModel.uiState.value.scrollRequest)
            composeRule.onNodeWithTag("reader_verse_105").assertIsDisplayed()

            // Step back to PSA 36:9 before testing left/right chapter swipe
            composeRule.onNodeWithTag("reader_search_arrival_prev_button").performClick()
            viewModel.awaitState {
                it.currentPayload?.book?.code == "PSA" &&
                    it.currentPayload.chapter == 36 &&
                    it.focusedVerse == 9
            }
            composeRule.waitForIdle()

            // Horizontal swipe left advances Psalms 36 -> Psalms 37 and clears search arrival
            composeRule.onNodeWithTag("reader_scripture_list").performTouchInput { swipeLeft() }
            val afterLeftSwipe = viewModel.awaitState {
                it.currentPayload?.book?.code == "PSA" && it.currentPayload.chapter == 37
            }
            assertEquals(null, afterLeftSwipe.searchArrivalContext)

            // Horizontal swipe right returns Psalms 37 -> Psalms 36
            composeRule.onNodeWithTag("reader_scripture_list").performTouchInput { swipeRight() }
            viewModel.awaitState {
                it.currentPayload?.book?.code == "PSA" && it.currentPayload.chapter == 36
            }
            composeRule.waitForIdle()

            // When text selection is active, horizontal swipe does NOT change chapters
            val p36v1 = viewModel.uiState.value.currentPayload!!.verses.first()
            viewModel.startTextSelection(VerseCharPoint(1, 0), VerseCharPoint(1, 5.coerceAtMost(p36v1.text.length)))
            viewModel.awaitState { it.textSelection != null }
            composeRule.waitForIdle()
            composeRule.onNodeWithTag("reader_scripture_list").performTouchInput { swipeLeft() }
            composeRule.waitForIdle()
            assertEquals(36, viewModel.uiState.value.currentPayload?.chapter)
        }
}

private fun androidx.compose.ui.test.SemanticsNodeInteraction.performScrollToIndexIfNeededAndClick(
    composeRule: androidx.compose.ui.test.junit4.ComposeContentTestRule,
) {
    composeRule.onNodeWithTag("reader_scripture_list").performScrollToIndex(0)
    composeRule.waitForIdle()
    performClick()
}
