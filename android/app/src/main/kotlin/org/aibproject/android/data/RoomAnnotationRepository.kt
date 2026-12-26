package org.aibproject.android.data

import androidx.room.withTransaction
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.map
import org.aibproject.android.db.BookmarkEntity
import org.aibproject.android.db.HighlightEntity
import org.aibproject.android.db.UserDatabase
import org.aibproject.android.domain.AnnotationRepository
import org.aibproject.android.model.AibBookmark
import org.aibproject.android.model.AibHighlight
import org.aibproject.android.model.HighlightColor
import org.aibproject.android.model.MAX_BOOKMARK_NOTE_LENGTH
import org.aibproject.android.model.matchesAnnotationQuery

/**
 * Room-backed [AnnotationRepository] storing user bookmarks and highlights in [UserDatabase].
 */
class RoomAnnotationRepository(
    private val userDatabase: UserDatabase,
    private val nowMs: () -> Long = System::currentTimeMillis,
) : AnnotationRepository {

    private val bookmarkDao = userDatabase.bookmarkDao()
    private val highlightDao = userDatabase.highlightDao()

    override val bookmarks: Flow<List<AibBookmark>> =
        bookmarkDao.observeAll().map { entities -> entities.map { it.toDomain() } }

    override val highlights: Flow<List<AibHighlight>> =
        highlightDao.observeAll().map { entities -> entities.map { it.toDomain() } }

    override fun observeChapterBookmarks(bookCode: String, chapter: Int): Flow<List<AibBookmark>> =
        bookmarkDao.observeForChapter(bookCode, chapter).map { entities ->
            entities.map { it.toDomain() }
        }

    override fun observeChapterHighlights(bookCode: String, chapter: Int): Flow<List<AibHighlight>> =
        highlightDao.observeForChapter(bookCode, chapter).map { entities ->
            entities.map { it.toDomain() }
        }

    /**
     * Observes bookmarks optionally filtered by book name, book code, verse text, or note.
     */
    fun observeFilteredBookmarks(searchQuery: String = ""): Flow<List<AibBookmark>> {
        val trimmed = searchQuery.trim()
        if (trimmed.isEmpty()) return bookmarks
        return bookmarks.map { list ->
            list.filter { item ->
                matchesAnnotationQuery(
                    query = trimmed,
                    bookCode = item.bookCode,
                    bookName = item.bookName,
                    chapter = item.chapter,
                    verse = item.verse,
                    verseText = item.verseTextSnapshot,
                    note = item.note,
                )
            }
        }
    }

    /**
     * Observes highlights optionally filtered by [colorFilter] and/or [searchQuery].
     */
    fun observeFilteredHighlights(
        colorFilter: HighlightColor? = null,
        searchQuery: String = "",
    ): Flow<List<AibHighlight>> {
        val trimmed = searchQuery.trim()
        if (colorFilter == null && trimmed.isEmpty()) return highlights
        return highlights.map { list ->
            list.filter { item ->
                val colorMatches = colorFilter == null || item.color == colorFilter
                val queryMatches = trimmed.isEmpty() || matchesAnnotationQuery(
                    query = trimmed,
                    bookCode = item.bookCode,
                    bookName = item.bookName,
                    chapter = item.chapter,
                    verse = item.verse,
                    verseText = item.verseTextSnapshot,
                    note = null,
                )
                colorMatches && queryMatches
            }
        }
    }

    override suspend fun saveBookmark(
        bookCode: String,
        bookName: String,
        chapter: Int,
        verse: Int,
        editionSlug: String,
        verseTextSnapshot: String,
        note: String?,
    ): AibBookmark {
        val now = nowMs()
        val normalizedNote = normalizeNote(note)
        val existing = bookmarkDao.getByVerse(bookCode, chapter, verse)
        val entity = BookmarkEntity(
            id = existing?.id ?: 0L,
            bookCode = bookCode,
            bookName = bookName,
            chapter = chapter,
            verse = verse,
            editionSlug = editionSlug,
            verseTextSnapshot = verseTextSnapshot,
            note = normalizedNote,
            createdAtEpochMs = existing?.createdAtEpochMs ?: now,
            updatedAtEpochMs = now,
        )
        val rowId = bookmarkDao.upsert(entity)
        val savedId = existing?.id ?: rowId
        return entity.copy(id = savedId).toDomain()
    }

    override suspend fun restoreBookmark(bookmark: AibBookmark): AibBookmark {
        val existing = bookmarkDao.getByVerse(bookmark.bookCode, bookmark.chapter, bookmark.verse)
        val normalizedNote = normalizeNote(bookmark.note)
        val targetId = existing?.id ?: bookmark.id.coerceAtLeast(0L)
        val entity = BookmarkEntity(
            id = targetId,
            bookCode = bookmark.bookCode,
            bookName = bookmark.bookName,
            chapter = bookmark.chapter,
            verse = bookmark.verse,
            editionSlug = bookmark.editionSlug,
            verseTextSnapshot = bookmark.verseTextSnapshot,
            note = normalizedNote,
            createdAtEpochMs = bookmark.createdAtEpochMs,
            updatedAtEpochMs = bookmark.updatedAtEpochMs,
        )
        val rowId = bookmarkDao.upsert(entity)
        val resolvedId = if (targetId > 0L) targetId else rowId
        return entity.copy(id = resolvedId).toDomain()
    }

    override suspend fun removeBookmark(bookCode: String, chapter: Int, verse: Int) {
        bookmarkDao.deleteByVerse(bookCode, chapter, verse)
    }

    override suspend fun removeBookmarkById(id: Long) {
        bookmarkDao.deleteById(id)
    }

    override suspend fun setHighlight(
        bookCode: String,
        bookName: String,
        chapter: Int,
        verse: Int,
        editionSlug: String,
        verseTextSnapshot: String,
        color: HighlightColor,
    ): AibHighlight {
        val now = nowMs()
        val existing = highlightDao.getByVerse(bookCode, chapter, verse)
        val entity = HighlightEntity(
            id = existing?.id ?: 0L,
            bookCode = bookCode,
            bookName = bookName,
            chapter = chapter,
            verse = verse,
            editionSlug = editionSlug,
            verseTextSnapshot = verseTextSnapshot,
            colorKey = color.key,
            createdAtEpochMs = existing?.createdAtEpochMs ?: now,
            updatedAtEpochMs = now,
        )
        val rowId = highlightDao.upsert(entity)
        val savedId = existing?.id ?: rowId
        return entity.copy(id = savedId).toDomain()
    }

    /**
     * Sets a highlight color or removes the highlight when [color] is `null`.
     */
    suspend fun updateHighlightColor(
        bookCode: String,
        bookName: String,
        chapter: Int,
        verse: Int,
        editionSlug: String,
        verseTextSnapshot: String,
        color: HighlightColor?,
    ): AibHighlight? {
        if (color == null) {
            removeHighlight(bookCode, chapter, verse)
            return null
        }
        return setHighlight(
            bookCode = bookCode,
            bookName = bookName,
            chapter = chapter,
            verse = verse,
            editionSlug = editionSlug,
            verseTextSnapshot = verseTextSnapshot,
            color = color,
        )
    }

    override suspend fun removeHighlight(bookCode: String, chapter: Int, verse: Int) {
        highlightDao.deleteByVerse(bookCode, chapter, verse)
    }

    override suspend fun setHighlights(
        editionSlug: String,
        bookCode: String,
        chapter: Int,
        verses: List<Int>,
        color: HighlightColor,
        bookName: String,
        verseTextSnapshots: Map<Int, String>,
    ) {
        val uniqueVerses = verses.distinct()
        if (uniqueVerses.isEmpty()) return
        val now = nowMs()
        userDatabase.withTransaction {
            val existingByVerse = uniqueVerses
                .chunked(500)
                .flatMap { chunk -> highlightDao.getByVerses(bookCode, chapter, chunk) }
                .associateBy { it.verse }
            val entities = uniqueVerses.map { verse ->
                val existing = existingByVerse[verse]
                val resolvedBookName = when {
                    bookName != bookCode -> bookName
                    existing != null -> existing.bookName
                    else -> bookCode
                }
                val resolvedSnapshot = verseTextSnapshots[verse]
                    ?.takeIf { it.isNotEmpty() }
                    ?: existing?.verseTextSnapshot
                    ?: ""
                HighlightEntity(
                    id = existing?.id ?: 0L,
                    bookCode = bookCode,
                    bookName = resolvedBookName,
                    chapter = chapter,
                    verse = verse,
                    editionSlug = editionSlug,
                    verseTextSnapshot = resolvedSnapshot,
                    colorKey = color.key,
                    createdAtEpochMs = existing?.createdAtEpochMs ?: now,
                    updatedAtEpochMs = now,
                )
            }
            highlightDao.upsertAll(entities)
        }
    }

    override suspend fun removeHighlights(
        editionSlug: String,
        bookCode: String,
        chapter: Int,
        verses: List<Int>,
    ) {
        val uniqueVerses = verses.distinct()
        if (uniqueVerses.isEmpty()) return
        highlightDao.deleteForVerses(
            editionSlug = editionSlug,
            bookCode = bookCode,
            chapter = chapter,
            verses = uniqueVerses,
        )
    }

    private fun normalizeNote(note: String?): String? =
        note?.trim()?.take(MAX_BOOKMARK_NOTE_LENGTH)?.takeIf { it.isNotEmpty() }

    private fun BookmarkEntity.toDomain(): AibBookmark = AibBookmark(
        id = id,
        bookCode = bookCode,
        bookName = bookName,
        chapter = chapter,
        verse = verse,
        editionSlug = editionSlug,
        verseTextSnapshot = verseTextSnapshot,
        note = note,
        createdAtEpochMs = createdAtEpochMs,
        updatedAtEpochMs = updatedAtEpochMs,
    )

    private fun HighlightEntity.toDomain(): AibHighlight = AibHighlight(
        id = id,
        bookCode = bookCode,
        bookName = bookName,
        chapter = chapter,
        verse = verse,
        editionSlug = editionSlug,
        verseTextSnapshot = verseTextSnapshot,
        color = HighlightColor.fromKey(colorKey),
        createdAtEpochMs = createdAtEpochMs,
        updatedAtEpochMs = updatedAtEpochMs,
    )
}
