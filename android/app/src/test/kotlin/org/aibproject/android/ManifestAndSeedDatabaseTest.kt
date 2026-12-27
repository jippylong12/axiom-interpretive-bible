package org.aibproject.android

import android.content.Context
import android.content.pm.PackageManager
import androidx.compose.ui.graphics.Color
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.test.runTest
import org.aibproject.android.db.BookmarkEntity
import org.aibproject.android.db.HighlightEntity
import org.aibproject.android.db.PlanCompletedReadingEntity
import org.aibproject.android.db.PlanEnrollmentEntity
import org.aibproject.android.db.SeedDatabaseAccess
import org.aibproject.android.db.UserDatabase
import org.aibproject.android.domain.FakeAnnotationRepository
import org.aibproject.android.domain.FakeReaderPrefsRepository
import org.aibproject.android.domain.FakeReadingPlanRepository
import org.aibproject.android.domain.FakeScriptureRepository
import org.aibproject.android.domain.FakeSearchRepository
import org.aibproject.android.model.HighlightColor
import org.aibproject.android.ui.theme.AibDarkColorScheme
import org.aibproject.android.ui.theme.AibLightColorScheme
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.annotation.Config

@RunWith(AndroidJUnit4::class)
@Config(sdk = [35])
class ManifestAndSeedDatabaseTest {

    @get:Rule
    val tempFolder = TemporaryFolder()

    @Test
    fun manifestDeclaresZeroInternetOrNetworkPermissions() {
        val context = ApplicationProvider.getApplicationContext<Context>()
        val packageInfo = context.packageManager.getPackageInfo(
            context.packageName,
            PackageManager.GET_PERMISSIONS,
        )
        val requested = packageInfo.requestedPermissions?.toList().orEmpty()
        assertFalse(
            "INTERNET permission must never be declared",
            requested.contains("android.permission.INTERNET"),
        )
        assertFalse(
            "ACCESS_NETWORK_STATE permission must never be declared",
            requested.contains("android.permission.ACCESS_NETWORK_STATE"),
        )
        assertFalse(
            "No network permissions should be present, found: $requested",
            requested.any { it.contains("INTERNET", ignoreCase = true) || it.contains("NETWORK", ignoreCase = true) },
        )
        assertEquals("AIB", context.getString(R.string.app_name))
        assertEquals(
            "AIB",
            context.packageManager.getApplicationLabel(context.applicationInfo).toString(),
        )
    }

    @Test
    fun seedDatabaseCopiesToIsolatedTempDirAndQueriesEditionsBooksVersesFtsAndPlans() {
        val context = ApplicationProvider.getApplicationContext<Context>()
        val isolatedSeedFile = tempFolder.newFile("isolated_seed.sqlite")
        val seed = SeedDatabaseAccess.fromAsset(
            context = context,
            targetFile = isolatedSeedFile,
        )
        try {
            val editions = seed.listEditions()
            assertEquals(6, editions.size)
            val mainEditions = editions.filter { it.isMain }
            assertEquals(1, mainEditions.size)
            assertEquals("AIBM", mainEditions.single().shortCode)
            assertEquals("clear-modern", mainEditions.single().slug)

            val books = seed.listBooks("clear-modern")
            assertTrue("Expected >= 30 books, got ${books.size}", books.size >= 30)

            val aibmVerseCount = seed.countVerses("clear-modern")
            assertTrue("Expected >= 9300 AIBM verses, got $aibmVerseCount", aibmVerseCount >= 9300)

            val john1 = seed.getChapterVerses("clear-modern", "JHN", 1)
            assertTrue(john1.isNotEmpty())

            val daniel3 = seed.getChapterVerses("clear-modern", "DAN", 3)
            assertTrue(daniel3.isNotEmpty())

            val mark16Pericopes = seed.getBracketedPericopes("MRK", 16)
            assertEquals(1, mark16Pericopes.size)
            assertEquals(9, mark16Pericopes.single().verseStart)
            assertEquals(20, mark16Pericopes.single().verseEnd)

            val ftsHits = seed.searchVersesFts("clear-modern", "\"silver cord\"")
            assertTrue("Expected FTS4 hit for silver cord", ftsHits.any { it.bookCode == "ECC" && it.chapter == 12 && it.verse == 6 })

            val malformedHits = seed.searchVersesFts("clear-modern", "\"faith*\" OR (")
            assertTrue("Malformed FTS query should safely return hits or empty without throwing", malformedHits.size >= 0)

            val plans = seed.listReadingPlans()
            assertEquals(60, plans.size)
            assertEquals(
                listOf("gospels-30", "nt-90", "wisdom-prophecy-14", "letters-grace-7"),
                plans.take(4).map { it.id },
            )
            val gospelsDays = seed.getReadingPlanDays("gospels-30")
            assertEquals(30, gospelsDays.size)
            assertEquals("MAT", gospelsDays.first().readings.first().bookCode)
            assertEquals(1, gospelsDays.first().readings.first().startChapter)
            assertEquals(3, gospelsDays.first().readings.first().endChapter)

            val externalNames = listOf(
                "E" + "SV", "N" + "IV", "K" + "JV", "NK" + "JV", "NA" + "SB",
                "N" + "LT", "NAB" + "RE", "NR" + "SV", "C" + "SB", "Cross" + "way",
            )
            val forbiddenPattern = Regex("\\b(${externalNames.joinToString("|")})\\b")
            val allStrings = editions.flatMap { listOf(it.displayName, it.tagline, it.creedSummary) } +
                plans.flatMap { listOf(it.title, it.subtitle, it.categoryLabel, it.tags) } +
                mark16Pericopes.map { it.footnoteText } +
                john1.map { it.text }
            assertFalse(
                "External Bible names must never appear in seed content",
                allStrings.any { forbiddenPattern.containsMatchIn(it) },
            )
        } finally {
            seed.close()
        }
    }

    @Test
    fun userDatabaseOpensInIsolatedTempFileAndSupportsBookmarksHighlightsAndPlans() = runTest {
        val context = ApplicationProvider.getApplicationContext<Context>()
        val isolatedUserDb = tempFolder.newFile("isolated_user.db")
        val db = UserDatabase.open(context, isolatedUserDb)
        try {
            val now = 1_766_700_000_000L
            val bookmarkId = db.bookmarkDao().upsert(
                BookmarkEntity(
                    bookCode = "ROM",
                    bookName = "Romans",
                    chapter = 8,
                    verse = 28,
                    editionSlug = "clear-modern",
                    verseTextSnapshot = "And we know that for those who love God...",
                    note = "Anchor verse",
                    createdAtEpochMs = now,
                    updatedAtEpochMs = now,
                ),
            )
            assertTrue(bookmarkId > 0)
            val savedBookmark = db.bookmarkDao().getByVerse("ROM", 8, 28)
            assertNotNull(savedBookmark)
            assertEquals("Anchor verse", savedBookmark?.note)

            db.highlightDao().upsert(
                HighlightEntity(
                    bookCode = "GAL",
                    bookName = "Galatians",
                    chapter = 5,
                    verse = 22,
                    editionSlug = "clear-modern",
                    verseTextSnapshot = "But the fruit of the Spirit is love...",
                    colorKey = HighlightColor.GOLD.key,
                    createdAtEpochMs = now,
                    updatedAtEpochMs = now,
                ),
            )
            val highlights = db.highlightDao().observeAll().first()
            assertEquals(1, highlights.size)
            assertEquals("gold", highlights.single().colorKey)

            db.readingPlanDao().upsertEnrollment(
                PlanEnrollmentEntity(
                    planId = "gospels-30",
                    currentDay = 1,
                    isActive = true,
                    enrolledAtEpochMs = now,
                    updatedAtEpochMs = now,
                ),
            )
            db.readingPlanDao().upsertCompletedReading(
                PlanCompletedReadingEntity(
                    planId = "gospels-30",
                    dayNumber = 1,
                    readingIndex = 0,
                    completedAtEpochMs = now,
                ),
            )
            val completed = db.readingPlanDao().observeCompletedReadings("gospels-30").first()
            assertEquals(1, completed.size)
        } finally {
            db.close()
        }
    }

    @Test
    fun themeTokensAndFakeRepositoriesProvideExpectedDefaults() = runTest {
        assertEquals(Color(0xFFF7F3EB), AibLightColorScheme.background)
        assertEquals(Color(0xFFFDFBF7), AibLightColorScheme.surface)
        assertEquals(Color(0xFFEFE9DC), AibLightColorScheme.surfaceVariant)
        assertEquals(Color(0xFF1D1A16), AibLightColorScheme.onBackground)
        assertEquals(Color(0xFF9A4420), AibLightColorScheme.primary)
        assertEquals(Color(0xFF966B1D), AibLightColorScheme.secondary)

        assertEquals(Color(0xFF121317), AibDarkColorScheme.background)
        assertEquals(Color(0xFF181A20), AibDarkColorScheme.surface)
        assertEquals(Color(0xFF0D0E12), AibDarkColorScheme.surfaceVariant)
        assertEquals(Color(0xFFEFE9DE), AibDarkColorScheme.onBackground)
        assertEquals(Color(0xFFE0A958), AibDarkColorScheme.primary)
        assertEquals(Color(0xFFE0A958), AibDarkColorScheme.secondary)

        val scriptureRepo = FakeScriptureRepository()
        assertEquals(6, scriptureRepo.getEditions().size)
        val searchRepo = FakeSearchRepository()
        assertTrue(searchRepo.search("Word").isNotEmpty())
        val annotationRepo = FakeAnnotationRepository()
        annotationRepo.saveBookmark("JHN", "John", 3, 16, "clear-modern", "For God so loved...", "Note")
        assertEquals(1, annotationRepo.bookmarks.first().size)
        val prefsRepo = FakeReaderPrefsRepository()
        assertEquals("clear-modern", prefsRepo.preferences.first().editionSlug)
        val planRepo = FakeReadingPlanRepository()
        planRepo.enroll("gospels-30")
        assertTrue(planRepo.observePlanSummaries().first().first { it.plan.id == "gospels-30" }.isEnrolled)
    }

    @Test
    @Config(sdk = [26])
    fun seedDatabaseWritesPackageVersionStampOnMinSdk26() {
        val context = ApplicationProvider.getApplicationContext<Context>()
        val isolatedSeedFile = tempFolder.newFile("api26_seed.sqlite")
        val seed = SeedDatabaseAccess.fromAsset(
            context = context,
            targetFile = isolatedSeedFile,
        )
        try {
            assertEquals(6, seed.listEditions().size)
            val stampFile = java.io.File(isolatedSeedFile.parentFile, "${isolatedSeedFile.name}.stamp")
            assertTrue("Expected stamp file to be written", stampFile.exists())
            val stamp = stampFile.readText()
            assertTrue("Expected version:timestamp stamp on API 26, got '$stamp'", stamp != "local" && stamp.contains(":"))
        } finally {
            seed.close()
        }
    }
}
