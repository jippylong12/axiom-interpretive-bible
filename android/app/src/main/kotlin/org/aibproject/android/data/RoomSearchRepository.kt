package org.aibproject.android.data

import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.aibproject.android.db.SeedDatabaseAccess
import org.aibproject.android.domain.SearchRepository
import org.aibproject.android.model.AibSearchHit

/**
 * Offline FTS4 [SearchRepository] backed by [SeedDatabaseAccess].
 */
class RoomSearchRepository(
    private val seedDatabase: SeedDatabaseAccess,
    private val ioDispatcher: CoroutineDispatcher = Dispatchers.IO,
) : SearchRepository {

    override suspend fun search(
        query: String,
        editionSlug: String,
        testament: String?,
        bookCode: String?,
        limit: Int,
    ): List<AibSearchHit> {
        if (limit <= 0) return emptyList()
        if (SeedDatabaseAccess.sanitizeFtsQuery(query) == null) return emptyList()
        return withContext(ioDispatcher) {
            seedDatabase.searchVersesFts(
                editionSlug = editionSlug,
                ftsMatchQuery = query,
                testament = testament,
                bookCode = bookCode,
                limit = limit,
            )
        }
    }
}
