package org.aibproject.android.ui.search

import android.content.ClipboardManager
import android.content.Context
import androidx.compose.ui.test.assertHeightIsAtLeast
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.assertWidthIsAtLeast
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithContentDescription
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextReplacement
import androidx.compose.ui.unit.dp
import androidx.room.Room
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.TestDispatcher
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import org.aibproject.android.data.RoomAnnotationRepository
import org.aibproject.android.data.RoomScriptureRepository
import org.aibproject.android.data.RoomSearchRepository
import org.aibproject.android.db.SeedDatabaseAccess
import org.aibproject.android.db.UserDatabase
import org.aibproject.android.domain.FakeAnnotationRepository
import org.aibproject.android.domain.FakeReaderPrefsRepository
import org.aibproject.android.domain.FakeScriptureRepository
import org.aibproject.android.domain.FakeSearchRepository
import org.aibproject.android.model.AibSearchHit
import org.aibproject.android.model.AibVerse
import org.aibproject.android.model.HighlightColor
import org.aibproject.android.model.MAIN_EDITION_CODE
import org.aibproject.android.model.MAIN_EDITION_SLUG
import org.aibproject.android.model.MAX_BOOKMARK_NOTE_LENGTH
import org.aibproject.android.model.ThemeMode
import org.aibproject.android.ui.theme.AibTheme
import org.aibproject.android.ui.verseactions.VerseActionSheet
import org.aibproject.android.ui.verseactions.VerseActionStateHolder
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.rules.TestWatcher
import org.junit.runner.Description
import org.junit.runner.RunWith
import org.robolectric.annotation.Config

@OptIn(ExperimentalCoroutinesApi::class)
@RunWith(AndroidJUnit4::class)
@Config(sdk = [35])
class SearchViewModelTest {

    @get:Rule
    val tempFolder = TemporaryFolder()

    @get:Rule
    val composeTestRule = createComposeRule()

    private val testDispatcher = StandardTestDispatcher()

    @get:Rule
    val mainDispatcherRule = MainDispatcherRule(testDispatcher)

    private lateinit var seedDatabase: SeedDatabaseAccess

    @Before
    fun setUp() {
        val context = ApplicationProvider.getApplicationContext<Context>()
        val isolatedSeedFile = tempFolder.newFile("aib_seed_search_test.sqlite")
        seedDatabase = SeedDatabaseAccess.fromAsset(
            context = context,
            targetFile = isolatedSeedFile,
        )
    }

    @After
    fun tearDown() {
        if (::seedDatabase.isInitialized) {
            seedDatabase.close()
        }
    }

    @Test
    fun givenSearchViewModelOnAibm_whenSearchingSilverCordAndSwitchingToNewTestament_thenYieldsZeroAndResettingFiltersRestoresHit() =
        runTest(testDispatcher) {
            val searchRepository = RoomSearchRepository(seedDatabase, ioDispatcher = testDispatcher)
            val scriptureRepository = RoomScriptureRepository(seedDatabase, ioDispatcher = testDispatcher)
            val prefsRepository = FakeReaderPrefsRepository()

            val viewModel = SearchViewModel(
                searchRepository = searchRepository,
                readerPrefsRepository = prefsRepository,
                scriptureRepository = scriptureRepository,
                debounceMs = 0L,
            )

            advanceUntilIdle()
            assertEquals(MAIN_EDITION_CODE, viewModel.uiState.value.editionShortCode)
            assertTrue(viewModel.uiState.value.isInitialPrompt)

            viewModel.onQueryChange("\"silver cord\"")
            advanceUntilIdle()

            val initialState = viewModel.uiState.value
            assertFalse(initialState.isInitialPrompt)
            assertTrue(
                "Expected Ecclesiastes 12:6 hit for 'silver cord'",
                initialState.hits.any { it.bookCode == "ECC" && it.chapter == 12 && it.verse == 6 },
            )
            assertEquals(initialState.hits.size, initialState.resultCount)

            viewModel.onTestamentFilterChange(SearchTestamentFilter.NEW_TESTAMENT)
            advanceUntilIdle()

            val ntState = viewModel.uiState.value
            assertEquals(SearchTestamentFilter.NEW_TESTAMENT, ntState.testamentFilter)
            assertTrue(ntState.hits.isEmpty())
            assertEquals(0, ntState.resultCount)
            assertTrue(ntState.isEmptyResult)

            viewModel.clearFilters()
            advanceUntilIdle()

            val restoredState = viewModel.uiState.value
            assertEquals(SearchTestamentFilter.ALL, restoredState.testamentFilter)
            assertTrue(
                "Expected Ecclesiastes 12:6 hit to be restored after resetting filters",
                restoredState.hits.any { it.bookCode == "ECC" && it.chapter == 12 && it.verse == 6 },
            )
        }

    @Test
    fun givenSearchViewModel_whenSwitchingAllOtNtAndSubmittingMalformedQueries_thenFiltersAndSanitizesCleanly() =
        runTest(testDispatcher) {
            val searchRepository = RoomSearchRepository(seedDatabase, ioDispatcher = testDispatcher)
            val scriptureRepository = RoomScriptureRepository(seedDatabase, ioDispatcher = testDispatcher)
            val prefsRepository = FakeReaderPrefsRepository()

            val viewModel = SearchViewModel(
                searchRepository = searchRepository,
                readerPrefsRepository = prefsRepository,
                scriptureRepository = scriptureRepository,
                debounceMs = 0L,
            )

            viewModel.onQueryChange("resurrection")
            advanceUntilIdle()
            assertTrue(viewModel.uiState.value.hits.any { it.testament == "NT" })

            viewModel.onQueryChange("living")
            advanceUntilIdle()
            val allHits = viewModel.uiState.value.hits
            assertTrue(allHits.isNotEmpty())

            viewModel.onTestamentFilterChange(SearchTestamentFilter.OLD_TESTAMENT)
            advanceUntilIdle()
            val otHits = viewModel.uiState.value.hits
            assertTrue(otHits.isNotEmpty())
            assertTrue(otHits.all { it.testament == "OT" })

            viewModel.onTestamentFilterChange(SearchTestamentFilter.NEW_TESTAMENT)
            advanceUntilIdle()
            val ntHits = viewModel.uiState.value.hits
            assertTrue(ntHits.isNotEmpty())
            assertTrue(ntHits.all { it.testament == "NT" })

            viewModel.onTestamentFilterChange(SearchTestamentFilter.ALL)
            viewModel.onQueryChange("\"faith*\" OR (broken:")
            advanceUntilIdle()
            assertFalse(viewModel.uiState.value.isSearching)

            viewModel.onQueryChange("AND OR NOT NEAR")
            advanceUntilIdle()
            assertTrue(viewModel.uiState.value.hits.isEmpty())
            assertTrue(viewModel.uiState.value.isEmptyResult)

            viewModel.clearQuery()
            advanceUntilIdle()
            assertEquals("", viewModel.uiState.value.query)
            assertTrue(viewModel.uiState.value.isInitialPrompt)
        }

    @Test
    fun givenVerseActionStateHolderOnRom828_whenSettingGoldHighlightSavingNoteAndFormattingCleanCitation_thenUpdatesRepoAndFormatsCitation() =
        runTest(testDispatcher) {
            val context = ApplicationProvider.getApplicationContext<Context>()
            val userDbFile = tempFolder.newFile("user_verse_actions_test.db")
            val directExecutor = java.util.concurrent.Executor { it.run() }
            val userDb = Room.databaseBuilder(
                context.applicationContext,
                UserDatabase::class.java,
                userDbFile.absolutePath,
            )
                .allowMainThreadQueries()
                .setQueryExecutor(directExecutor)
                .setTransactionExecutor(directExecutor)
                .build()
            try {
                val annotationRepository = RoomAnnotationRepository(userDb)
                val scriptureRepository = RoomScriptureRepository(seedDatabase, ioDispatcher = testDispatcher)
                val rom8 = scriptureRepository.getChapter(MAIN_EDITION_SLUG, "ROM", 8)!!
                val rom828 = rom8.verses.first { it.verse == 28 }

                val stateHolder = VerseActionStateHolder(
                    annotationRepository = annotationRepository,
                    scriptureRepository = scriptureRepository,
                    scope = this,
                )

                try {
                    stateHolder.open(rom828)
                    advanceUntilIdle()

                    assertEquals("Romans 8:28 · AIBM", stateHolder.uiState.value.headerTitle)

                    // Set GOLD highlight
                    stateHolder.setHighlight(HighlightColor.GOLD)
                    advanceUntilIdle()

                    assertEquals(HighlightColor.GOLD, stateHolder.uiState.value.activeHighlight)
                    val highlights = annotationRepository.observeChapterHighlights("ROM", 8).first()
                    assertEquals(1, highlights.size)
                    assertEquals(HighlightColor.GOLD, highlights.single().color)
                    assertEquals("Romans", highlights.single().bookName)

                    // Toggle GOLD off & set SAGE then clear
                    stateHolder.toggleHighlight(HighlightColor.GOLD)
                    advanceUntilIdle()
                    assertEquals(null, stateHolder.uiState.value.activeHighlight)
                    assertTrue(annotationRepository.observeChapterHighlights("ROM", 8).first().isEmpty())

                    stateHolder.toggleHighlight(HighlightColor.SAGE)
                    advanceUntilIdle()
                    assertEquals(HighlightColor.SAGE, stateHolder.uiState.value.activeHighlight)
                    stateHolder.clearHighlight()
                    advanceUntilIdle()
                    assertEquals(null, stateHolder.uiState.value.activeHighlight)
                    assertTrue(annotationRepository.observeChapterHighlights("ROM", 8).first().isEmpty())

                    // Re-set GOLD as final state check
                    stateHolder.setHighlight(HighlightColor.GOLD)
                    advanceUntilIdle()
                    assertEquals(HighlightColor.GOLD, annotationRepository.observeChapterHighlights("ROM", 8).first().single().color)

                    // 4,000-char note clamping and save
                    val overLimitNote = "X".repeat(MAX_BOOKMARK_NOTE_LENGTH + 150)
                    stateHolder.onNoteDraftChange(overLimitNote)
                    assertEquals(MAX_BOOKMARK_NOTE_LENGTH, stateHolder.uiState.value.noteDraft.length)
                    assertEquals(MAX_BOOKMARK_NOTE_LENGTH, stateHolder.uiState.value.noteCharCount)

                    stateHolder.saveBookmark()
                    advanceUntilIdle()

                    assertTrue(stateHolder.uiState.value.isBookmarked)
                    val bookmarks = annotationRepository.observeChapterBookmarks("ROM", 8).first()
                    assertEquals(1, bookmarks.size)
                    assertEquals(MAX_BOOKMARK_NOTE_LENGTH, bookmarks.single().note?.length)
                    assertEquals("Romans", bookmarks.single().bookName)

                    // Clean copy formatting + feedback (no CC0 clutter)
                    var copiedPayload = ""
                    val formatted = stateHolder.onCopyToClipboard { copiedPayload = it }
                    assertTrue(stateHolder.uiState.value.copiedFeedback)
                    assertEquals(formatted, copiedPayload)
                    assertEquals("${rom828.text.trim()}\n\u2014 Romans 8:28 (AIBM)", formatted)
                    assertFalse(formatted.contains("CC0", ignoreCase = true))

                    // Remove bookmark
                    stateHolder.removeBookmark()
                    advanceUntilIdle()
                    assertFalse(stateHolder.uiState.value.isBookmarked)
                    assertTrue(annotationRepository.observeChapterBookmarks("ROM", 8).first().isEmpty())
                } finally {
                    stateHolder.dismiss()
                    userDb.close()
                }
            } finally {
                if (userDb.isOpen) userDb.close()
            }
        }

    @Test
    fun searchScreenUi_supportsSegmentedFiltersClearFiltersRecoveryAndHitClickInLightTheme() {
        val searchRepository = FakeSearchRepository()
        val scriptureRepository = FakeScriptureRepository()
        val prefsRepository = FakeReaderPrefsRepository()
        val viewModel = SearchViewModel(
            searchRepository = searchRepository,
            readerPrefsRepository = prefsRepository,
            scriptureRepository = scriptureRepository,
            debounceMs = 0L,
        )
        var clickedHit: AibSearchHit? = null

        composeTestRule.setContent {
            AibTheme(themeMode = ThemeMode.LIGHT) {
                SearchScreen(
                    viewModel = viewModel,
                    onHitClick = { clickedHit = it },
                )
            }
        }

        testDispatcher.scheduler.advanceUntilIdle()
        composeTestRule.waitForIdle()

        composeTestRule.onNodeWithText("Search Offline Scripture").assertIsDisplayed()
        composeTestRule.onNodeWithContentDescription("Filter All")
            .assertHeightIsAtLeast(48.dp)
            .assertIsSelected()
        composeTestRule.onNodeWithContentDescription("Filter Old Testament")
            .assertHeightIsAtLeast(48.dp)
        composeTestRule.onNodeWithContentDescription("Filter New Testament")
            .assertHeightIsAtLeast(48.dp)

        composeTestRule.onNodeWithContentDescription("Search Scripture input")
            .performTextInput("silver cord")
        testDispatcher.scheduler.advanceUntilIdle()
        composeTestRule.waitForIdle()

        composeTestRule.onNodeWithText("1 result").assertIsDisplayed()
        composeTestRule.onNodeWithText("Ecclesiastes 12:6").assertIsDisplayed()

        composeTestRule.onNodeWithContentDescription("Filter New Testament").performClick()
        testDispatcher.scheduler.advanceUntilIdle()
        composeTestRule.waitForIdle()

        composeTestRule.onNodeWithText("0 results").assertIsDisplayed()
        composeTestRule.onNodeWithText("Clear Filters")
            .performScrollTo()
            .assertIsDisplayed()
            .assertHeightIsAtLeast(48.dp)
            .performClick()
        testDispatcher.scheduler.advanceUntilIdle()
        composeTestRule.waitForIdle()

        composeTestRule.onNodeWithText("1 result").assertIsDisplayed()
        composeTestRule.onNodeWithContentDescription("Open Ecclesiastes 12:6 in Reader")
            .assertHeightIsAtLeast(48.dp)
            .performClick()

        assertEquals("ECC", clickedHit?.bookCode)
        assertEquals(12, clickedHit?.chapter)
        assertEquals(6, clickedHit?.verse)
    }

    @Test
    fun verseActionSheetUi_supportsHighlights4000CharNoteAndCleanCopyInDarkTheme() {
        val context = ApplicationProvider.getApplicationContext<Context>()
        val annotationRepository = FakeAnnotationRepository()
        val scriptureRepository = FakeScriptureRepository()
        val rom828 = AibVerse(
            id = 5L,
            editionSlug = MAIN_EDITION_SLUG,
            bookNumber = 45,
            bookCode = "ROM",
            chapter = 8,
            verse = 28,
            text = "And we know that in all things God works for the good of those who love him, who have been called according to his purpose.",
        )

        lateinit var stateHolder: VerseActionStateHolder
        composeTestRule.setContent {
            AibTheme(themeMode = ThemeMode.DARK) {
                stateHolder = org.aibproject.android.ui.verseactions.rememberVerseActionStateHolder(
                    annotationRepository = annotationRepository,
                    scriptureRepository = scriptureRepository,
                )
                VerseActionSheet(stateHolder = stateHolder)
            }
        }

        composeTestRule.runOnIdle {
            stateHolder.open(rom828, bookName = "Romans", editionShortCode = MAIN_EDITION_CODE)
        }
        testDispatcher.scheduler.advanceUntilIdle()
        composeTestRule.waitForIdle()

        composeTestRule.onNodeWithText("Romans 8:28 · AIBM").assertIsDisplayed()

        // All 4 highlight swatches + Clear meet >= 48dp touch targets and contentDescriptions
        HighlightColor.entries.forEach { color ->
            composeTestRule.onAllNodesWithContentDescription("Highlight ${color.label}")
                .onFirst()
                .assertWidthIsAtLeast(48.dp)
                .assertHeightIsAtLeast(48.dp)
        }
        composeTestRule.onNodeWithContentDescription("Clear highlight")
            .assertWidthIsAtLeast(48.dp)
            .assertHeightIsAtLeast(48.dp)

        // Select GOLD highlight
        composeTestRule.onNodeWithContentDescription("Highlight Gold").performClick()
        testDispatcher.scheduler.advanceUntilIdle()
        composeTestRule.waitForIdle()
        composeTestRule.onNodeWithContentDescription("Gold highlight, selected")
            .assertIsSelected()

        // Note clamping at 4,000 chars + counter + Save
        val longInput = "N".repeat(MAX_BOOKMARK_NOTE_LENGTH + 100)
        composeTestRule.onNodeWithContentDescription("Personal bookmark note")
            .performScrollTo()
            .performTextReplacement(longInput)
        testDispatcher.scheduler.advanceUntilIdle()
        composeTestRule.waitForIdle()
        composeTestRule.onNodeWithText("${MAX_BOOKMARK_NOTE_LENGTH}/${MAX_BOOKMARK_NOTE_LENGTH}")
            .performScrollTo()
            .assertIsDisplayed()

        composeTestRule.onNodeWithContentDescription("Save bookmark")
            .performScrollTo()
            .assertHeightIsAtLeast(48.dp)
            .performClick()
        testDispatcher.scheduler.advanceUntilIdle()
        composeTestRule.waitForIdle()
        composeTestRule.onNodeWithContentDescription("Remove bookmark")
            .performScrollTo()
            .assertIsDisplayed()
            .assertHeightIsAtLeast(48.dp)

        // Clean copy citation + immediate "Copied" feedback (no CC0 clutter)
        composeTestRule.onNodeWithText("Copy Verse")
            .performScrollTo()
            .assertIsDisplayed()
        composeTestRule.onNodeWithContentDescription("Copy verse")
            .performScrollTo()
            .assertHeightIsAtLeast(48.dp)
            .performClick()
        testDispatcher.scheduler.advanceUntilIdle()
        composeTestRule.waitForIdle()

        composeTestRule.onNodeWithText("Copied")
            .performScrollTo()
            .assertIsDisplayed()
        val clipboard = context.getSystemService(ClipboardManager::class.java)
        val clipText = clipboard?.primaryClip?.getItemAt(0)?.text?.toString().orEmpty()
        assertEquals("${rom828.text.trim()}\n\u2014 Romans 8:28 (AIBM)", clipText)
        assertFalse(clipText.contains("CC0", ignoreCase = true))
    }

    @Test
    fun highlightedSnippet_highlightsFtsMarkersWhilePreservingDoubleBracketPericopes() {
        val accent = androidx.compose.ui.graphics.Color(0xFF9A4420)
        val container = androidx.compose.ui.graphics.Color(0xFFF4DFD4)

        val ftsAnnotated = buildHighlightedSnippet(
            snippet = "[[When Jesus [rose] early on the first day]]",
            query = "rose",
            accentColor = accent,
            accentContainer = container,
        )
        assertEquals("[[When Jesus rose early on the first day]]", ftsAnnotated.text)
        assertEquals(1, ftsAnnotated.spanStyles.size)
        val span = ftsAnnotated.spanStyles.single()
        assertEquals("rose", ftsAnnotated.text.substring(span.start, span.end))
        assertEquals(accent, span.item.color)

        val fallbackAnnotated = buildHighlightedSnippet(
            snippet = "Remember him before the silver cord is snapped.",
            query = "\"silver cord\"",
            accentColor = accent,
            accentContainer = container,
        )
        assertEquals(2, fallbackAnnotated.spanStyles.size)
        assertEquals(
            listOf("silver", "cord"),
            fallbackAnnotated.spanStyles.map { fallbackAnnotated.text.substring(it.start, it.end) },
        )
    }

    @Test
    fun givenVerseActionStateHolder_whenDismissedBeforeSaveBookmarkCompletes_thenStaleWriteDoesNotMutateState() =
        runTest(testDispatcher) {
            val baseRepo = FakeAnnotationRepository()
            val saveGate = kotlinx.coroutines.CompletableDeferred<Unit>()
            val delayedRepo = object : org.aibproject.android.domain.AnnotationRepository by baseRepo {
                override suspend fun saveBookmark(
                    bookCode: String,
                    bookName: String,
                    chapter: Int,
                    verse: Int,
                    editionSlug: String,
                    verseTextSnapshot: String,
                    note: String?,
                ): org.aibproject.android.model.AibBookmark {
                    saveGate.await()
                    return baseRepo.saveBookmark(
                        bookCode = bookCode,
                        bookName = bookName,
                        chapter = chapter,
                        verse = verse,
                        editionSlug = editionSlug,
                        verseTextSnapshot = verseTextSnapshot,
                        note = note,
                    )
                }
            }
            val verse1 = AibVerse(1L, MAIN_EDITION_SLUG, 43, "JHN", 1, 1, "In the beginning...")
            val verse2 = AibVerse(2L, MAIN_EDITION_SLUG, 43, "JHN", 1, 2, "He was with God...")

            val stateHolder = VerseActionStateHolder(
                annotationRepository = delayedRepo,
                scriptureRepository = FakeScriptureRepository(),
                scope = this,
            )

            stateHolder.open(verse1, bookName = "John", editionShortCode = MAIN_EDITION_CODE)
            stateHolder.onNoteDraftChange("Stale note")
            stateHolder.saveBookmark()

            // Switch to verse 2 before verse 1's saveBookmark completes
            stateHolder.open(verse2, bookName = "John", editionShortCode = MAIN_EDITION_CODE)
            saveGate.complete(Unit)
            advanceUntilIdle()

            assertEquals(verse2, stateHolder.uiState.value.activeVerse)
            assertFalse("Stale save for verse 1 must not mark verse 2 bookmarked", stateHolder.uiState.value.isBookmarked)
            assertEquals("", stateHolder.uiState.value.noteDraft)
            stateHolder.dismiss()
        }
}

@OptIn(ExperimentalCoroutinesApi::class)
class MainDispatcherRule(
    private val dispatcher: TestDispatcher,
) : TestWatcher() {
    override fun starting(description: Description) {
        Dispatchers.setMain(dispatcher)
    }

    override fun finished(description: Description) {
        Dispatchers.resetMain()
    }
}
