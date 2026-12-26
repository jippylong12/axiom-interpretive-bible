package org.aibproject.android.app

import android.content.Context
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assert
import androidx.compose.ui.test.assertHeightIsAtLeast
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertTextContains
import androidx.compose.ui.test.assertWidthIsAtLeast
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasAnyDescendant
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasScrollAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performScrollToIndex
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.unit.dp
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.test.UnconfinedTestDispatcher
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import org.aibproject.android.model.ThemeMode
import org.junit.After
import org.junit.Assert.assertEquals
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
class AIBOfflineJourneysComposeTest {

    private val testDispatcher = UnconfinedTestDispatcher()

    @get:Rule
    val tempFolder = TemporaryFolder()

    @get:Rule
    val composeRule = createComposeRule(effectContext = testDispatcher)

    private lateinit var container: AppContainer

    @Before
    fun setUp() {
        Dispatchers.setMain(testDispatcher)
        val context = ApplicationProvider.getApplicationContext<Context>()
        val isolatedDir = tempFolder.newFolder("aib_root_test")
        container = AppContainer.createIsolatedForTest(
            context = context,
            tempDir = isolatedDir,
            ioDispatcher = testDispatcher,
        )
    }

    @After
    fun tearDown() {
        if (::container.isInitialized) {
            container.close()
        }
        Dispatchers.resetMain()
    }

    private fun mountRootApp(completeOnboardingFirst: Boolean = true) {
        if (completeOnboardingFirst) {
            runBlocking {
                container.readerPrefsRepository.setHasCompletedOnboarding(true)
            }
        }
        composeRule.setContent {
            AibRootApp(container = container)
        }
        val expectedTag = if (completeOnboardingFirst) "reader_verse_1" else "onboarding_screen"
        composeRule.waitUntil(timeoutMillis = 5_000L) {
            runCatching {
                composeRule.onNodeWithTag(expectedTag).assertExists()
            }.isSuccess
        }
    }

    @Test
    fun firstRunOnboarding_displaysThreeSwipeableStagesAndExitsViaTopRightClose() = runTest {
        mountRootApp(completeOnboardingFirst = false)

        // Stage 1: Root-Manuscript CC0 Bible
        composeRule.onNodeWithTag("onboarding_screen").assertIsDisplayed()
        composeRule.onNodeWithText("Root-Manuscript CC0 Bible").assertIsDisplayed()

        // Advance to Stage 2: Six Offline Editions & Study Tools
        composeRule.onNodeWithTag("onboarding_primary_button").performClick()
        composeRule.waitUntil(timeoutMillis = 5_000L) {
            runCatching {
                composeRule.onNodeWithText("Six Offline Editions & Study Tools").assertIsDisplayed()
            }.isSuccess
        }

        // Advance to Stage 3: Quiet, Distraction-Free Reading + aibproject.org link + Start Reading
        composeRule.onNodeWithTag("onboarding_primary_button").performClick()
        composeRule.waitUntil(timeoutMillis = 5_000L) {
            runCatching {
                composeRule.onNodeWithText("Quiet, Distraction-Free Reading").assertIsDisplayed()
            }.isSuccess
        }
        composeRule.onNodeWithTag("onboarding_website_link").assertIsDisplayed()
        composeRule.onNodeWithText("Start Reading").assertIsDisplayed()

        // Exit via top-right X button and verify hasCompletedOnboarding persists
        composeRule.onNodeWithTag("onboarding_skip_button").performClick()
        composeRule.waitUntil(timeoutMillis = 5_000L) {
            runCatching {
                composeRule.onNodeWithTag("reader_verse_1").assertIsDisplayed()
            }.isSuccess
        }
        composeRule.onNodeWithTag("onboarding_screen").assertDoesNotExist()
        assertTrue(container.readerPrefsRepository.preferences.first().hasCompletedOnboarding)
    }

    @Test
    fun givenAibRootApp_whenRendered_thenAllFourTabsMeetAccessibilityViewportBoundsAndThemeModes() =
        runTest {
            mountRootApp()

            val rootBounds = composeRule.onNodeWithTag("aib_root_scaffold").getUnclippedBoundsInRoot()
            val navBarBounds = composeRule.onNodeWithTag("aib_bottom_nav_bar").getUnclippedBoundsInRoot()
            assertTrue(navBarBounds.right <= rootBounds.right + 1.dp)

            listOf(
                "nav_tab_read" to "Read",
                "nav_tab_search" to "Search",
                "nav_tab_saved" to "Saved",
                "nav_tab_plans" to "Plans",
            ).forEach { (tag, label) ->
                val tabNode = composeRule.onNodeWithTag(tag)
                tabNode
                    .assertIsDisplayed()
                    .assertWidthIsAtLeast(48.dp)
                    .assertHeightIsAtLeast(48.dp)
                    .assert(
                        SemanticsMatcher("has accessible label $label") { node ->
                            val desc = node.config.getOrElse(SemanticsProperties.ContentDescription) { emptyList() }
                            val text = node.config.getOrElse(SemanticsProperties.Text) { emptyList() }
                            desc.any { it.contains(label, ignoreCase = true) } ||
                                text.any { it.text.contains(label, ignoreCase = true) }
                        },
                    )
                val tabBounds = tabNode.getUnclippedBoundsInRoot()
                assertTrue(tabBounds.right <= rootBounds.right + 1.dp)
            }

            // Verify Warm Linen / Obsidian Vellum theme switching updates DataStore preferences cleanly
            composeRule.onNodeWithTag("reader_typography_button").performClick()
            composeRule.waitForIdle()
            composeRule.onNodeWithTag("typography_theme_dark").performClick()
            composeRule.waitUntil(timeoutMillis = 5_000L) {
                runCatching {
                    composeRule.onNodeWithTag("reader_book_chapter_button").assertExists()
                }.isSuccess
            }
            assertEquals(ThemeMode.DARK, container.readerPrefsRepository.preferences.first().themeMode)

            composeRule.onNodeWithTag("typography_theme_light").performClick()
            composeRule.waitForIdle()
            assertEquals(ThemeMode.LIGHT, container.readerPrefsRepository.preferences.first().themeMode)
            composeRule.onNodeWithTag("typography_close_button").performClick()
            composeRule.waitForIdle()

            // Verify all 4 tabs switch cleanly
            composeRule.onNodeWithTag("nav_tab_search").performClick()
            composeRule.waitForIdle()
            composeRule.onNodeWithText("Search Offline Scripture").assertIsDisplayed()

            composeRule.onNodeWithTag("nav_tab_saved").performClick()
            composeRule.waitForIdle()
            composeRule.onNodeWithText("Saved Library").assertIsDisplayed()

            composeRule.onNodeWithTag("nav_tab_plans").performClick()
            composeRule.waitForIdle()
            composeRule.onNodeWithText("Reading Plans").assertIsDisplayed()

            composeRule.onNodeWithTag("nav_tab_read").performClick()
            composeRule.waitForIdle()
            composeRule.onNodeWithTag("reader_book_chapter_button").assertTextContains("John 1", substring = true)
        }

    @Test
    fun journey1_readJohn1JumpToMark16AssertFootnoteAndSwitchGalatians5FromAibmToAibl() {
        mountRootApp()

        // 1. Verify initial John 1 in AIBM
        composeRule.onNodeWithTag("reader_book_chapter_button").assertTextContains("John 1", substring = true)
        composeRule.onNodeWithTag("reader_edition_button").assertTextContains("AIBM", substring = true)
        composeRule.onNodeWithTag("reader_verse_1")
            .assertIsDisplayed()
            .assertTextContains("In the beginning, the Word already existed", substring = true)

        // 2. Jump to Mark 16 and verify [[ bracketed pericope + bottom * footnote
        composeRule.onNodeWithTag("reader_book_chapter_button").performClick()
        composeRule.waitForIdle()
        composeRule.onNodeWithTag("book_picker_search_input").performTextInput("Mark")
        composeRule.onNodeWithTag("book_picker_item_MRK").performClick()
        composeRule.onNodeWithTag("chapter_picker_item_16").performClick()
        composeRule.waitUntil(timeoutMillis = 5_000L) {
            runCatching {
                composeRule.onNodeWithTag("reader_book_chapter_button")
                    .assertTextContains("Mark 16", substring = true)
            }.isSuccess
        }

        composeRule.onNodeWithTag("reader_scripture_list").performScrollToIndex(9)
        composeRule.waitForIdle()
        composeRule.onNodeWithTag("reader_verse_9").assertTextContains("[[", substring = true)

        composeRule.onNodeWithTag("reader_scripture_list").performScrollToIndex(22)
        composeRule.waitForIdle()
        composeRule.onNodeWithTag("reader_footnote_9_20")
            .assertIsDisplayed()
            .assertTextContains("* 9–20:", substring = true)

        // 3. Open Galatians 5 in AIBM, switch to AIBL, and assert distinct text
        composeRule.onNodeWithTag("reader_book_chapter_button").performClick()
        composeRule.waitForIdle()
        composeRule.onNodeWithTag("book_picker_search_input").performTextInput("Galatians")
        composeRule.onNodeWithTag("book_picker_item_GAL").performClick()
        composeRule.onNodeWithTag("chapter_picker_item_5").performClick()
        composeRule.waitUntil(timeoutMillis = 5_000L) {
            runCatching {
                composeRule.onNodeWithTag("reader_book_chapter_button")
                    .assertTextContains("Galatians 5", substring = true)
            }.isSuccess
        }
        composeRule.onNodeWithTag("reader_verse_1")
            .assertTextContains("Christ has set us free", substring = true)

        composeRule.onNodeWithTag("reader_edition_button").performClick()
        composeRule.waitForIdle()
        composeRule.onNodeWithTag("edition_picker_item_AIBL").performClick()
        composeRule.waitUntil(timeoutMillis = 5_000L) {
            runCatching {
                composeRule.onNodeWithTag("reader_edition_button")
                    .assertTextContains("AIBL", substring = true)
            }.isSuccess
        }
        composeRule.onNodeWithTag("reader_verse_1")
            .assertTextContains("For freedom Christ set us free", substring = true)
    }

    @Test
    fun journey2_tapVerseApplyGoldHighlightAndBookmarkNoteThenVerifySavedSegmentsAndReturnToVerse() {
        mountRootApp()

        // Tap John 1:1 to open VerseActionSheet
        composeRule.onNodeWithTag("reader_verse_1").performClick()
        composeRule.waitForIdle()
        composeRule.onNodeWithText("John 1:1 · AIBM").assertIsDisplayed()

        // Apply GOLD highlight + bookmark note
        composeRule.onNodeWithContentDescription("Highlight Gold").performClick()
        composeRule.onNodeWithContentDescription("Personal bookmark note")
            .performTextInput("Word at the beginning")
        composeRule.onNodeWithText("Save Bookmark")
            .performScrollTo()
            .performClick()
        composeRule.waitUntil(timeoutMillis = 5_000L) {
            runCatching {
                composeRule.onNodeWithText("Save Note").assertExists()
            }.isSuccess
        }
        composeRule.onNodeWithText("Copy Verse")
            .performScrollTo()
            .assertIsDisplayed()
        composeRule.onNodeWithContentDescription("Close verse actions").performClick()
        composeRule.waitForIdle()

        // Verify bookmark badge appears on John 1:1, then move away to John 2
        composeRule.waitUntil(timeoutMillis = 5_000L) {
            runCatching {
                composeRule.onNodeWithTag("reader_verse_bookmark_1", useUnmergedTree = true)
                    .assertIsDisplayed()
            }.isSuccess
        }
        composeRule.onNodeWithTag("reader_next_chapter_button").performClick()
        composeRule.waitUntil(timeoutMillis = 5_000L) {
            runCatching {
                composeRule.onNodeWithTag("reader_book_chapter_button")
                    .assertTextContains("John 2", substring = true)
            }.isSuccess
        }

        // Switch to Saved tab and verify both Bookmarks and Highlights segments
        composeRule.onNodeWithTag("nav_tab_saved").performClick()
        composeRule.waitForIdle()
        composeRule.onNodeWithText("Bookmarks (1)").assertIsDisplayed()
        composeRule.onAllNodesWithText("John 1:1").onFirst().assertIsDisplayed()
        composeRule.onAllNodesWithText("Word at the beginning").onFirst().assertIsDisplayed()

        composeRule.onNodeWithText("Highlights (1)").performClick()
        composeRule.waitForIdle()
        composeRule.onAllNodesWithText("John 1:1").onFirst().assertIsDisplayed()
        composeRule.onAllNodesWithText("Gold")[1].assertIsDisplayed()

        // Tap saved highlight row to return to John 1:1 in Reader
        composeRule.onAllNodesWithText("John 1:1").onFirst().performClick()
        composeRule.waitUntil(timeoutMillis = 5_000L) {
            runCatching {
                composeRule.onNodeWithTag("reader_book_chapter_button")
                    .assertTextContains("John 1", substring = true)
                composeRule.onNodeWithTag("reader_verse_bookmark_1", useUnmergedTree = true)
                    .assertIsDisplayed()
            }.isSuccess
        }
    }

    @Test
    fun journey3_searchSilverCordVerifyEcclesiastes126AndOpenInReader() {
        mountRootApp()

        composeRule.onNodeWithTag("nav_tab_search").performClick()
        composeRule.waitForIdle()

        composeRule.onNodeWithContentDescription("Search Scripture input")
            .performTextInput("\"silver cord\"")
        testDispatcher.scheduler.advanceTimeBy(300L)
        testDispatcher.scheduler.runCurrent()
        composeRule.mainClock.advanceTimeBy(300L)

        composeRule.waitUntil(timeoutMillis = 5_000L) {
            runCatching {
                composeRule.onNodeWithContentDescription("Open Ecclesiastes 12:6 in Reader")
                    .assertIsDisplayed()
            }.isSuccess
        }
        composeRule.onNodeWithText("Ecclesiastes 12:6").assertIsDisplayed()
        composeRule.onNodeWithContentDescription("Open Ecclesiastes 12:6 in Reader").performClick()

        composeRule.waitUntil(timeoutMillis = 5_000L) {
            runCatching {
                composeRule.onNodeWithTag("reader_book_chapter_button")
                    .assertTextContains("Ecclesiastes 12", substring = true)
                composeRule.onNodeWithTag("reader_verse_6").assertIsDisplayed()
            }.isSuccess
        }
        composeRule.mainClock.advanceTimeBy(500L)
        composeRule.waitForIdle()
        composeRule.onNodeWithTag("reader_verse_6")
            .assertIsDisplayed()
            .assertTextContains("silver cord", substring = true)
        composeRule.onNodeWithTag("reader_verse_1").assertDoesNotExist()
    }

    @Test
    fun journey4_enrollLettersOfGraceReadDay1AndCompleteFromReaderBanner() {
        mountRootApp()

        composeRule.onNodeWithTag("nav_tab_plans").performClick()
        composeRule.waitForIdle()

        // Scroll to Letters of Grace in 7 Days and start it directly from its catalog row
        composeRule.onNode(hasScrollAction())
            .performScrollToNode(hasText("Letters of Grace in 7 Days"))
        composeRule.onNode(
            matcher = hasText("Start") and hasAnyAncestor(
                hasClickAction() and hasAnyDescendant(hasText("Letters of Grace in 7 Days")),
            ),
            useUnmergedTree = true,
        ).performClick()
        composeRule.waitUntil(timeoutMillis = 5_000L) {
            runCatching {
                composeRule.onNodeWithText("Read Day 1").assertIsDisplayed()
            }.isSuccess
        }

        composeRule.onNodeWithText("Read Day 1").performClick()

        // Verify Reader lands on Galatians 1 with active plan banner
        composeRule.waitUntil(timeoutMillis = 5_000L) {
            runCatching {
                composeRule.onNodeWithTag("reader_plan_banner").assertIsDisplayed()
                composeRule.onNodeWithTag("reader_book_chapter_button")
                    .assertTextContains("Galatians 1", substring = true)
            }.isSuccess
        }
        composeRule.onNodeWithTag("reader_plan_banner").assertIsDisplayed()
        composeRule.onNodeWithText("Letters of Grace in 7 Days").assertIsDisplayed()
        composeRule.onNodeWithText("Day 1 · Galatians 1–3").assertIsDisplayed()

        // Mark Day 1 complete from Reader banner
        composeRule.onNodeWithTag("reader_plan_complete_button").performClick()
        composeRule.waitUntil(timeoutMillis = 5_000L) {
            runCatching {
                composeRule.onNodeWithTag("reader_plan_completed_badge").assertIsDisplayed()
            }.isSuccess
        }

        // Verify Plans tab reflects completed Day 1 progress live
        composeRule.onNodeWithTag("nav_tab_plans").performClick()
        composeRule.waitUntil(timeoutMillis = 5_000L) {
            runCatching {
                composeRule.onNodeWithText("Read Day 2").assertIsDisplayed()
            }.isSuccess
        }
        composeRule.onNodeWithText("Day 2 of 7 · 11%", substring = true).assertIsDisplayed()
    }
}
