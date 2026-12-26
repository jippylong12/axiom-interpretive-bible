package org.aibproject.android.data

import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.aibproject.android.db.SeedDatabaseAccess
import org.aibproject.android.domain.ScriptureRepository
import org.aibproject.android.model.AibBook
import org.aibproject.android.model.AibChapterPayload
import org.aibproject.android.model.AibEdition

/**
 * Offline read-only [ScriptureRepository] backed by [SeedDatabaseAccess].
 */
class RoomScriptureRepository(
    private val seedDatabase: SeedDatabaseAccess,
    private val ioDispatcher: CoroutineDispatcher = Dispatchers.IO,
) : ScriptureRepository {

    override suspend fun getEditions(): List<AibEdition> = withContext(ioDispatcher) {
        seedDatabase.listEditions()
    }

    override suspend fun getEdition(slug: String): AibEdition? = withContext(ioDispatcher) {
        seedDatabase.getEdition(slug)
    }

    override suspend fun getBooks(editionSlug: String): List<AibBook> = withContext(ioDispatcher) {
        seedDatabase.listBooks(editionSlug)
    }

    override suspend fun getChapter(
        editionSlug: String,
        bookCode: String,
        chapter: Int,
    ): AibChapterPayload? = withContext(ioDispatcher) {
        val edition = seedDatabase.getEdition(editionSlug) ?: return@withContext null
        val book = seedDatabase.getBook(bookCode = bookCode, editionSlug = editionSlug)
            ?: return@withContext null
        val verses = seedDatabase.getChapterVerses(
            editionSlug = editionSlug,
            bookCode = bookCode,
            chapter = chapter,
        )
        val pericopes = seedDatabase.getBracketedPericopes(
            bookCode = bookCode,
            chapter = chapter,
        )
        AibChapterPayload(
            edition = edition,
            book = book,
            chapter = chapter,
            verses = verses,
            bracketedPericopes = pericopes,
            isAvailableInEdition = verses.isNotEmpty(),
        )
    }
}
