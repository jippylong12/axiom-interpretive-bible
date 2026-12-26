package org.aibproject.android.data

import android.content.Context
import androidx.datastore.preferences.core.PreferenceDataStoreFactory
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.test.runTest
import org.aibproject.android.db.SeedDatabaseAccess
import org.aibproject.android.db.UserDatabase
import org.aibproject.android.domain.FakeAnnotationRepository
import org.aibproject.android.domain.FakeReaderPrefsRepository
import org.aibproject.android.model.AibVerse
import org.aibproject.android.model.HighlightColor
import org.aibproject.android.model.MAX_BOOKMARK_NOTE_LENGTH
import org.aibproject.android.model.MAX_READER_FONT_SCALE
import org.aibproject.android.model.MIN_READER_FONT_SCALE
import org.aibproject.android.model.ReaderLineSpacing
import org.aibproject.android.model.ReaderPreferences
import org.aibproject.android.model.ThemeMode
import org.aibproject.android.model.formatCleanMultiVerseCitation
import org.aibproject.android.model.formatCleanVerseCitation
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.annotation.Config

@RunWith(AndroidJUnit4::class)
@Config(sdk = [35])
class AnnotationAndPrefsRepositoryTest {

    @get:Rule
    val tempFolder = TemporaryFolder()

    @Test
    fun bookmarkAllows4000CharNoteClampsOver4000UpdatesInPlaceAndSupportsDeleteRestoreUndo() = runTest {
        val context = ApplicationProvider.getApplicationContext<Context>()
        val dbFile = tempFolder.newFile("bookmark_test.db")
        val db = UserDatabase.open(context, dbFile)
        var currentTime = 1_766_700_000_000L
        try {
            val repo = RoomAnnotationRepository(db, nowMs = { currentTime })
            assertEquals(4_000, MAX_BOOKMARK_NOTE_LENGTH)

            val exactLimitNote = "B".repeat(4_000)
            val overLimitNote = "A".repeat(4_250)
            val verseText = "And we know that in all things God works for the good of those who love him."

            val createdExact = repo.saveBookmark(
                bookCode = "ROM",
                bookName = "Romans",
                chapter = 8,
                verse = 28,
                editionSlug = "clear-modern",
                verseTextSnapshot = verseText,
                note = exactLimitNote,
            )

            assertTrue(createdExact.id > 0L)
            assertEquals(4_000, createdExact.note?.length)
            assertEquals(exactLimitNote, createdExact.note)

            val createdClamped = repo.saveBookmark(
                bookCode = "ROM",
                bookName = "Romans",
                chapter = 8,
                verse = 28,
                editionSlug = "clear-modern",
                verseTextSnapshot = verseText,
                note = overLimitNote,
            )

            assertEquals(createdExact.id, createdClamped.id)
            assertEquals(MAX_BOOKMARK_NOTE_LENGTH, createdClamped.note?.length)

            val chapterBookmarks = repo.observeChapterBookmarks("ROM", 8).first()
            assertEquals(1, chapterBookmarks.size)
            assertEquals(28, chapterBookmarks.single().verse)
            assertEquals(MAX_BOOKMARK_NOTE_LENGTH, chapterBookmarks.single().note?.length)

            // Update in place on same (book_code, chapter, verse)
            currentTime += 5_000L
            val edited = repo.saveBookmark(
                bookCode = "ROM",
                bookName = "Romans",
                chapter = 8,
                verse = 28,
                editionSlug = "clear-modern",
                verseTextSnapshot = verseText,
                note = "Updated note",
            )

            assertEquals(createdExact.id, edited.id)
            assertEquals(createdExact.createdAtEpochMs, edited.createdAtEpochMs)
            assertEquals(currentTime, edited.updatedAtEpochMs)
            assertEquals("Updated note", edited.note)

            val allAfterEdit = repo.bookmarks.first()
            assertEquals(1, allAfterEdit.size)

            // Delete + restore undo
            repo.removeBookmarkById(edited.id)
            assertTrue(repo.bookmarks.first().isEmpty())

            val restored = repo.restoreBookmark(edited)
            assertEquals(edited.id, restored.id)
            assertEquals("Updated note", restored.note)
            assertEquals(1, repo.bookmarks.first().size)
        } finally {
            db.close()
        }
    }

    @Test
    fun highlightsFilterByColorSupportSwitchingAndRemoveWhenNullPassed() = runTest {
        val context = ApplicationProvider.getApplicationContext<Context>()
        val dbFile = tempFolder.newFile("highlight_test.db")
        val db = UserDatabase.open(context, dbFile)
        var currentTime = 1_766_700_010_000L
        try {
            val repo = RoomAnnotationRepository(db, nowMs = { currentTime })
            val galText = "But the fruit of the Spirit is love, joy, peace, patience, kindness, goodness, faithfulness,"
            val eccText = "For everything there is a season, and a time for every matter under heaven:"

            val galHighlight = repo.setHighlight(
                bookCode = "GAL",
                bookName = "Galatians",
                chapter = 5,
                verse = 22,
                editionSlug = "clear-modern",
                verseTextSnapshot = galText,
                color = HighlightColor.GOLD,
            )
            val eccHighlight = repo.setHighlight(
                bookCode = "ECC",
                bookName = "Ecclesiastes",
                chapter = 3,
                verse = 1,
                editionSlug = "clear-modern",
                verseTextSnapshot = eccText,
                color = HighlightColor.SAGE,
            )

            assertEquals(HighlightColor.GOLD, galHighlight.color)
            assertEquals(HighlightColor.SAGE, eccHighlight.color)

            val sageOnly = repo.observeFilteredHighlights(colorFilter = HighlightColor.SAGE).first()
            assertEquals(1, sageOnly.size)
            assertEquals("ECC", sageOnly.single().bookCode)
            assertEquals(3, sageOnly.single().chapter)
            assertEquals(1, sageOnly.single().verse)
            assertEquals(eccText, sageOnly.single().verseTextSnapshot)

            // Switch color on GAL 5:22 in place across all 4 swatches
            currentTime += 1_000L
            val switched = repo.setHighlight(
                bookCode = "GAL",
                bookName = "Galatians",
                chapter = 5,
                verse = 22,
                editionSlug = "clear-modern",
                verseTextSnapshot = galText,
                color = HighlightColor.INDIGO,
            )
            assertEquals(galHighlight.id, switched.id)
            assertEquals(HighlightColor.INDIGO, switched.color)
            assertEquals(2, repo.highlights.first().size)

            // Passing null removes the highlight
            val cleared = repo.updateHighlightColor(
                bookCode = "GAL",
                bookName = "Galatians",
                chapter = 5,
                verse = 22,
                editionSlug = "clear-modern",
                verseTextSnapshot = galText,
                color = null,
            )
            assertNull(cleared)
            assertTrue(repo.observeChapterHighlights("GAL", 5).first().isEmpty())
            assertEquals(1, repo.highlights.first().size)

            // Remove remaining highlight explicitly
            repo.removeHighlight("ECC", 3, 1)
            assertTrue(repo.highlights.first().isEmpty())
        } finally {
            db.close()
        }
    }

    @Test
    fun annotationsSurviveSeedDatabaseReload() = runTest {
        val context = ApplicationProvider.getApplicationContext<Context>()
        val seedFile = tempFolder.newFile("isolated_seed.sqlite")
        val userDbFile = tempFolder.newFile("isolated_user.db")

        val seed1 = SeedDatabaseAccess.fromAsset(context, targetFile = seedFile)
        val romVerse = try {
            seed1.getChapterVerses("clear-modern", "ROM", 8).first { it.verse == 28 }
        } finally {
            seed1.close()
        }

        val db1 = UserDatabase.open(context, userDbFile)
        try {
            val repo1 = RoomAnnotationRepository(db1)
            repo1.saveBookmark(
                bookCode = romVerse.bookCode,
                bookName = "Romans",
                chapter = romVerse.chapter,
                verse = romVerse.verse,
                editionSlug = romVerse.editionSlug,
                verseTextSnapshot = romVerse.text,
                note = "Survives seed reload",
            )
            repo1.setHighlight(
                bookCode = romVerse.bookCode,
                bookName = "Romans",
                chapter = romVerse.chapter,
                verse = romVerse.verse,
                editionSlug = romVerse.editionSlug,
                verseTextSnapshot = romVerse.text,
                color = HighlightColor.TERRACOTTA,
            )
        } finally {
            db1.close()
        }

        // Simulate a seed database replacement / reload while user DB stays separate
        seedFile.delete()
        val seed2 = SeedDatabaseAccess.fromAsset(context, targetFile = seedFile)
        try {
            assertTrue(seed2.getChapterVerses("clear-modern", "ROM", 8).any { it.verse == 28 })
        } finally {
            seed2.close()
        }

        val db2 = UserDatabase.open(context, userDbFile)
        try {
            val repo2 = RoomAnnotationRepository(db2)
            val bookmarks = repo2.observeFilteredBookmarks("Survives seed").first()
            assertEquals(1, bookmarks.size)
            assertEquals("ROM", bookmarks.single().bookCode)
            assertEquals(romVerse.text, bookmarks.single().verseTextSnapshot)

            val highlights = repo2.observeFilteredHighlights(HighlightColor.TERRACOTTA).first()
            assertEquals(1, highlights.size)
            assertEquals(HighlightColor.TERRACOTTA, highlights.single().color)
        } finally {
            db2.close()
        }
    }

    @Test
    fun batchHighlightsUpsertAndRemoveAtomicallyAcrossVerses() = runTest {
        val context = ApplicationProvider.getApplicationContext<Context>()
        val dbFile = tempFolder.newFile("batch_highlight_test.db")
        val db = UserDatabase.open(context, dbFile)
        var currentTime = 1_766_700_020_000L
        try {
            val repo = RoomAnnotationRepository(db, nowMs = { currentTime })
            val initial = repo.setHighlight(
                bookCode = "GAL",
                bookName = "Galatians",
                chapter = 5,
                verse = 22,
                editionSlug = "clear-modern",
                verseTextSnapshot = "But the fruit of the Spirit is love, joy, peace,",
                color = HighlightColor.GOLD,
            )

            currentTime += 1_000L
            repo.setHighlights(
                editionSlug = "clear-modern",
                bookCode = "GAL",
                chapter = 5,
                verses = listOf(22, 23, 24),
                color = HighlightColor.SAGE,
            )

            val chapterHighlights = repo.observeChapterHighlights("GAL", 5).first()
            assertEquals(listOf(22, 23, 24), chapterHighlights.map { it.verse })
            assertTrue(chapterHighlights.all { it.color == HighlightColor.SAGE })
            val updatedV22 = chapterHighlights.first { it.verse == 22 }
            assertEquals(initial.id, updatedV22.id)
            assertEquals(initial.createdAtEpochMs, updatedV22.createdAtEpochMs)
            assertEquals("Galatians", updatedV22.bookName)
            assertEquals("But the fruit of the Spirit is love, joy, peace,", updatedV22.verseTextSnapshot)

            repo.removeHighlights(
                editionSlug = "clear-modern",
                bookCode = "GAL",
                chapter = 5,
                verses = listOf(22, 24),
            )

            val remaining = repo.observeChapterHighlights("GAL", 5).first()
            assertEquals(listOf(23), remaining.map { it.verse })
            assertEquals(HighlightColor.SAGE, remaining.single().color)

            // Cross-edition batch highlight removal still clears verse highlights stored under another edition
            repo.removeHighlights(
                editionSlug = "anchor-literal",
                bookCode = "GAL",
                chapter = 5,
                verses = listOf(23),
            )
            assertTrue(repo.observeChapterHighlights("GAL", 5).first().isEmpty())

            // Verify FakeAnnotationRepository batch highlight parity (including cross-edition removal)
            val fakeRepo = FakeAnnotationRepository()
            fakeRepo.setHighlights("clear-modern", "GAL", 5, listOf(22, 23, 24), HighlightColor.INDIGO)
            assertEquals(listOf(22, 23, 24), fakeRepo.observeChapterHighlights("GAL", 5).first().map { it.verse })
            fakeRepo.removeHighlights("clear-modern", "GAL", 5, listOf(22, 24))
            assertEquals(listOf(23), fakeRepo.observeChapterHighlights("GAL", 5).first().map { it.verse })
            fakeRepo.removeHighlights("anchor-literal", "GAL", 5, listOf(23))
            assertTrue(fakeRepo.observeChapterHighlights("GAL", 5).first().isEmpty())
        } finally {
            db.close()
        }
    }

    @Test
    fun cleanCitationsFormatSingleContiguousAndNonContiguousVersesWithoutCc0() {
        val single = formatCleanVerseCitation(
            bookName = "Romans",
            chapter = 8,
            verse = 28,
            text = "And we know that in all things God works for the good of those who love him.",
            editionShortCode = "AIBM",
        )
        assertEquals(
            "And we know that in all things God works for the good of those who love him.\n\u2014 Romans 8:28 (AIBM)",
            single,
        )
        assertFalse(single.contains("CC0", ignoreCase = true))

        val v22 = AibVerse(1L, "clear-modern", 48, "GAL", 5, 22, "But the fruit of the Spirit is love,")
        val v23 = AibVerse(2L, "clear-modern", 48, "GAL", 5, 23, "gentleness, and self-control.")
        val v24 = AibVerse(3L, "clear-modern", 48, "GAL", 5, 24, "Those who belong to Christ Jesus have crucified the flesh.")
        val v26 = AibVerse(4L, "clear-modern", 48, "GAL", 5, 26, "Let us not become conceited.")

        val contiguous = formatCleanMultiVerseCitation(
            bookName = "Galatians",
            chapter = 5,
            verses = listOf(v23, v22),
            editionShortCode = "AIBM",
        )
        assertEquals(
            "But the fruit of the Spirit is love, gentleness, and self-control.\n\u2014 Galatians 5:22\u201323 (AIBM)",
            contiguous,
        )
        assertFalse(contiguous.contains("CC0", ignoreCase = true))

        val nonContiguous = formatCleanMultiVerseCitation(
            bookName = "Galatians",
            chapter = 5,
            verses = listOf(v22, v24),
            editionShortCode = "AIBM",
        )
        assertEquals(
            "But the fruit of the Spirit is love, Those who belong to Christ Jesus have crucified the flesh.\n\u2014 Galatians 5:22, 24 (AIBM)",
            nonContiguous,
        )
        assertFalse(nonContiguous.contains("CC0", ignoreCase = true))

        val mixed = formatCleanMultiVerseCitation(
            bookName = "Galatians",
            chapter = 5,
            verses = listOf(v22, v23, v26),
            editionShortCode = "AIBM",
        )
        assertEquals(
            "But the fruit of the Spirit is love, gentleness, and self-control. Let us not become conceited.\n\u2014 Galatians 5:22\u201323, 26 (AIBM)",
            mixed,
        )
        assertFalse(mixed.contains("CC0", ignoreCase = true))
    }

    @Test
    fun readerPreferencesPersistAcrossFreshDataStoreRepositoryInstances() = runTest {
        val prefsDir = tempFolder.newFolder("datastore_prefs")
        val prefsFile = prefsDir.resolve("reader_prefs.preferences_pb")

        assertEquals(0.75f, MIN_READER_FONT_SCALE)
        assertEquals(1.80f, MAX_READER_FONT_SCALE)
        assertEquals(ReaderLineSpacing.STANDARD, ReaderLineSpacing.fromStorageKey("unknown"))

        val job1 = SupervisorJob()
        val scope1 = CoroutineScope(Dispatchers.IO + job1)
        try {
            val ds1 = PreferenceDataStoreFactory.create(scope = scope1) { prefsFile }
            val repo1 = DataStoreReaderPrefsRepository(ds1)

            // Verify defaults
            assertEquals(ReaderPreferences(), repo1.preferences.first())

            // Verify font scale clamping bounds (0.75f..1.80f)
            repo1.setFontScale(0.50f)
            assertEquals(0.75f, repo1.preferences.first().fontScale)
            repo1.setFontScale(2.20f)
            assertEquals(1.80f, repo1.preferences.first().fontScale)

            // Save target acceptance values
            repo1.setEdition("anchor-literal")
            repo1.setLocation("DAN", 3)
            repo1.setFontScale(1.65f)
            repo1.setFlowingMode(true)
            repo1.setThemeMode(ThemeMode.DARK)
            repo1.setLineSpacing(ReaderLineSpacing.RELAXED)
            repo1.setShowVerseNumbers(false)
            repo1.setShowChapterHeadings(false)
            repo1.setHasCompletedOnboarding(true)
        } finally {
            scope1.cancel()
            job1.join()
        }

        val job2 = SupervisorJob()
        val scope2 = CoroutineScope(Dispatchers.IO + job2)
        try {
            val ds2 = PreferenceDataStoreFactory.create(scope = scope2) { prefsFile }
            val repo2 = DataStoreReaderPrefsRepository(ds2)

            val reopened = repo2.preferences.first()
            assertEquals(
                ReaderPreferences(
                    editionSlug = "anchor-literal",
                    bookCode = "DAN",
                    chapter = 3,
                    fontScale = 1.65f,
                    flowingMode = true,
                    themeMode = ThemeMode.DARK,
                    lineSpacing = ReaderLineSpacing.RELAXED,
                    showVerseNumbers = false,
                    showChapterHeadings = false,
                    hasCompletedOnboarding = true,
                ),
                reopened,
            )

            // Verify FakeReaderPrefsRepository parity for new prefs setters
            val fakePrefs = FakeReaderPrefsRepository()
            fakePrefs.setFontScale(0.60f)
            assertEquals(0.75f, fakePrefs.preferences.first().fontScale)
            fakePrefs.setFontScale(1.90f)
            assertEquals(1.80f, fakePrefs.preferences.first().fontScale)
            fakePrefs.setLineSpacing(ReaderLineSpacing.GENEROUS)
            fakePrefs.setShowVerseNumbers(false)
            fakePrefs.setShowChapterHeadings(false)
            fakePrefs.setHasCompletedOnboarding(true)
            assertEquals(ReaderLineSpacing.GENEROUS, fakePrefs.preferences.first().lineSpacing)
            assertFalse(fakePrefs.preferences.first().showVerseNumbers)
            assertFalse(fakePrefs.preferences.first().showChapterHeadings)
            assertTrue(fakePrefs.preferences.first().hasCompletedOnboarding)
        } finally {
            scope2.cancel()
            job2.join()
        }
    }
}
