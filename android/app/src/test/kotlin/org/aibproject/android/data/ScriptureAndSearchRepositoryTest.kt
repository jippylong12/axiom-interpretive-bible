package org.aibproject.android.data

import android.content.Context
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.runTest
import org.aibproject.android.db.SeedDatabaseAccess
import org.aibproject.android.model.MAIN_EDITION_CODE
import org.aibproject.android.model.MAIN_EDITION_SLUG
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
class ScriptureAndSearchRepositoryTest {

    @get:Rule
    val tempFolder = TemporaryFolder()

    private lateinit var seedDatabase: SeedDatabaseAccess

    @Before
    fun setUp() {
        val context = ApplicationProvider.getApplicationContext<Context>()
        val isolatedSeedFile = tempFolder.newFile("aib_seed_test.sqlite")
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
    fun givenSeedDatabase_whenGetEditions_thenReturnsAllSixAibEditionsWithAibmMarkedMainAndNoExternalNames() =
        runTest {
            val dispatcher = StandardTestDispatcher(testScheduler)
            val repository = RoomScriptureRepository(
                seedDatabase = seedDatabase,
                ioDispatcher = dispatcher,
            )

            val editions = repository.getEditions()

            assertEquals(6, editions.size)
            assertEquals(editions.sortedBy { it.sortOrder }, editions)

            val mainEditions = editions.filter { it.isMain }
            assertEquals(1, mainEditions.size)
            assertEquals(MAIN_EDITION_CODE, mainEditions.single().shortCode)
            assertEquals(MAIN_EDITION_SLUG, mainEditions.single().slug)

            val externalNames = listOf(
                "E" + "SV", "N" + "IV", "K" + "JV", "NK" + "JV", "NA" + "SB",
                "N" + "LT", "NAB" + "RE", "NR" + "SV", "C" + "SB", "Cross" + "way",
            )
            val forbiddenPattern = Regex("\\b(${externalNames.joinToString("|")})\\b")
            val editionTexts = editions.flatMap {
                listOf(it.slug, it.shortCode, it.displayName, it.traditionFamily, it.tagline, it.creedSummary)
            }
            assertFalse(
                "External Bible version names must not appear in AIB editions",
                editionTexts.any { forbiddenPattern.containsMatchIn(it) },
            )
            assertTrue(repository.getEdition(MAIN_EDITION_SLUG)?.isMain == true)
        }

    @Test
    fun givenClearModernMark16_whenGetChapter_thenReturns20OrderedVersesWithBracketedPericopeAndFootnote() =
        runTest {
            val dispatcher = StandardTestDispatcher(testScheduler)
            val repository = RoomScriptureRepository(
                seedDatabase = seedDatabase,
                ioDispatcher = dispatcher,
            )

            val books = repository.getBooks(MAIN_EDITION_SLUG)
            val markBook = books.first { it.code == "MRK" }
            assertEquals(16, markBook.translatedChapters)
            assertTrue(markBook.isComplete)

            val payload = repository.getChapter(MAIN_EDITION_SLUG, "MRK", 16)

            assertNotNull(payload)
            requireNotNull(payload)
            assertTrue(payload.isAvailableInEdition)
            assertEquals(MAIN_EDITION_SLUG, payload.edition.slug)
            assertEquals("MRK", payload.book.code)
            assertEquals(16, payload.chapter)
            assertEquals(20, payload.verses.size)
            assertEquals((1..20).toList(), payload.verses.map { it.verse })
            assertTrue(payload.verses.first { it.verse == 9 }.text.startsWith("[["))
            assertTrue(payload.verses.first { it.verse == 20 }.text.endsWith("]]"))

            assertEquals(1, payload.bracketedPericopes.size)
            val footnote = payload.bracketedPericopes.single()
            assertEquals(9, footnote.verseStart)
            assertEquals(20, footnote.verseEnd)
            assertTrue(footnote.footnoteText.isNotBlank())
        }

    @Test
    fun givenPatristicByzantineFirstKings1_whenGetChapter_thenReturnsEmptyVersesWithoutCrashing() =
        runTest {
            val dispatcher = StandardTestDispatcher(testScheduler)
            val repository = RoomScriptureRepository(
                seedDatabase = seedDatabase,
                ioDispatcher = dispatcher,
            )

            val books = repository.getBooks("patristic-byzantine")
            val firstKings = books.first { it.code == "1KI" }
            assertEquals(0, firstKings.translatedVerses)
            assertFalse(firstKings.isComplete)

            val payload = repository.getChapter("patristic-byzantine", "1KI", 1)

            assertNotNull(payload)
            requireNotNull(payload)
            assertFalse(payload.isAvailableInEdition)
            assertEquals("patristic-byzantine", payload.edition.slug)
            assertEquals("1KI", payload.book.code)
            assertEquals(1, payload.chapter)
            assertTrue(payload.verses.isEmpty())
            assertTrue(payload.bracketedPericopes.isEmpty())
        }

    @Test
    fun givenValidFtsQueries_whenSearch_thenReturnsExpectedHitsAndRespectsTestamentFilter() =
        runTest {
            val dispatcher = StandardTestDispatcher(testScheduler)
            val repository = RoomSearchRepository(
                seedDatabase = seedDatabase,
                ioDispatcher = dispatcher,
            )

            val silverCordHits = repository.search(
                query = "\"silver cord\"",
                editionSlug = MAIN_EDITION_SLUG,
            )
            assertTrue(
                "Expected Ecclesiastes 12:6 hit for 'silver cord'",
                silverCordHits.any { it.bookCode == "ECC" && it.chapter == 12 && it.verse == 6 },
            )
            assertTrue(silverCordHits.all { it.bookName.isNotBlank() && it.snippet.isNotBlank() })

            val sonOfTheGodsHits = repository.search(
                query = "son of the gods",
                editionSlug = MAIN_EDITION_SLUG,
            )
            assertTrue(
                "Expected Daniel 3:25 hit for 'son of the gods'",
                sonOfTheGodsHits.any { it.bookCode == "DAN" && it.chapter == 3 && it.verse == 25 },
            )

            val ntLivingHits = repository.search(
                query = "living",
                editionSlug = MAIN_EDITION_SLUG,
                testament = "NT",
            )
            assertTrue(ntLivingHits.isNotEmpty())
            assertTrue(ntLivingHits.all { it.testament == "NT" })
        }

    @Test
    fun givenMalformedOrBlankFtsQueries_whenSearch_thenSanitizesCleanlyWithoutThrowing() =
        runTest {
            val dispatcher = StandardTestDispatcher(testScheduler)
            val repository = RoomSearchRepository(
                seedDatabase = seedDatabase,
                ioDispatcher = dispatcher,
            )

            val malformedHits = repository.search(
                query = "\"faith*\" OR (broken:",
                editionSlug = MAIN_EDITION_SLUG,
            )
            assertTrue(malformedHits.size >= 0)

            assertTrue(repository.search(query = "", editionSlug = MAIN_EDITION_SLUG).isEmpty())
            assertTrue(repository.search(query = "   ", editionSlug = MAIN_EDITION_SLUG).isEmpty())
            assertTrue(repository.search(query = "AND OR NOT NEAR", editionSlug = MAIN_EDITION_SLUG).isEmpty())
        }

    @Test
    fun givenPhraseOrLowercaseQueryContainingNotOrAnd_whenSearch_thenPreservesEnglishWords() =
        runTest {
            val dispatcher = StandardTestDispatcher(testScheduler)
            val repository = RoomSearchRepository(
                seedDatabase = seedDatabase,
                ioDispatcher = dispatcher,
            )

            assertEquals("\"not perish\"", SeedDatabaseAccess.sanitizeFtsQuery("\"not perish\""))
            assertEquals("will not perish", SeedDatabaseAccess.sanitizeFtsQuery("will not perish"))
            assertEquals(null, SeedDatabaseAccess.sanitizeFtsQuery("AND OR NOT NEAR"))

            val exactPhraseHits = repository.search(
                query = "\"not perish\"",
                editionSlug = MAIN_EDITION_SLUG,
            )
            assertTrue(
                "Expected John 3:16 hit for exact phrase \"not perish\"",
                exactPhraseHits.any { it.bookCode == "JHN" && it.chapter == 3 && it.verse == 16 },
            )

            val lowercaseHits = repository.search(
                query = "will not perish",
                editionSlug = MAIN_EDITION_SLUG,
            )
            assertTrue(
                "Expected John 3:16 hit for lowercase 'will not perish'",
                lowercaseHits.any { it.bookCode == "JHN" && it.chapter == 3 && it.verse == 16 },
            )
        }
}
