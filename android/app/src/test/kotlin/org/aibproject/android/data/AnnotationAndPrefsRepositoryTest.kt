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
import org.aibproject.android.model.HighlightColor
import org.aibproject.android.model.MAX_BOOKMARK_NOTE_LENGTH
import org.aibproject.android.model.MAX_READER_FONT_SCALE
import org.aibproject.android.model.MIN_READER_FONT_SCALE
import org.aibproject.android.model.ReaderPreferences
import org.aibproject.android.model.ThemeMode
import org.junit.Assert.assertEquals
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
    fun bookmarkClamps350CharNoteTo280UpdatesInPlaceAndSupportsDeleteRestoreUndo() = runTest {
        val context = ApplicationProvider.getApplicationContext<Context>()
        val dbFile = tempFolder.newFile("bookmark_test.db")
        val db = UserDatabase.open(context, dbFile)
        var currentTime = 1_766_700_000_000L
        try {
            val repo = RoomAnnotationRepository(db, nowMs = { currentTime })
            val longNote = "A".repeat(350)
            val verseText = "And we know that in all things God works for the good of those who love him."

            val created = repo.saveBookmark(
                bookCode = "ROM",
                bookName = "Romans",
                chapter = 8,
                verse = 28,
                editionSlug = "clear-modern",
                verseTextSnapshot = verseText,
                note = longNote,
            )

            assertTrue(created.id > 0L)
            assertEquals(MAX_BOOKMARK_NOTE_LENGTH, created.note?.length)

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

            assertEquals(created.id, edited.id)
            assertEquals(created.createdAtEpochMs, edited.createdAtEpochMs)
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
    fun readerPreferencesPersistAcrossFreshDataStoreRepositoryInstances() = runTest {
        val prefsDir = tempFolder.newFolder("datastore_prefs")
        val prefsFile = prefsDir.resolve("reader_prefs.preferences_pb")

        val job1 = SupervisorJob()
        val scope1 = CoroutineScope(Dispatchers.IO + job1)
        try {
            val ds1 = PreferenceDataStoreFactory.create(scope = scope1) { prefsFile }
            val repo1 = DataStoreReaderPrefsRepository(ds1)

            // Verify defaults
            assertEquals(ReaderPreferences(), repo1.preferences.first())

            // Verify font scale clamping bounds
            repo1.setFontScale(0.50f)
            assertEquals(MIN_READER_FONT_SCALE, repo1.preferences.first().fontScale)
            repo1.setFontScale(2.00f)
            assertEquals(MAX_READER_FONT_SCALE, repo1.preferences.first().fontScale)

            // Save target acceptance values
            repo1.setEdition("anchor-literal")
            repo1.setLocation("DAN", 3)
            repo1.setFontScale(1.25f)
            repo1.setFlowingMode(true)
            repo1.setThemeMode(ThemeMode.DARK)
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
                    fontScale = 1.25f,
                    flowingMode = true,
                    themeMode = ThemeMode.DARK,
                ),
                reopened,
            )
        } finally {
            scope2.cancel()
            job2.join()
        }
    }
}
