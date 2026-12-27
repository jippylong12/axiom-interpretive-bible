package org.aibproject.android.db

import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteException
import androidx.core.content.pm.PackageInfoCompat
import kotlinx.serialization.json.Json
import org.aibproject.android.model.AibBook
import org.aibproject.android.model.AibBracketFootnote
import org.aibproject.android.model.AibEdition
import org.aibproject.android.model.AibPlanReadingRef
import org.aibproject.android.model.AibReadingPlan
import org.aibproject.android.model.AibReadingPlanDay
import org.aibproject.android.model.AibSearchHit
import org.aibproject.android.model.AibVerse
import org.aibproject.android.model.MAIN_EDITION_SLUG
import java.io.Closeable
import java.io.File

class SeedDatabaseAccess private constructor(
    private val db: SQLiteDatabase,
) : Closeable {

    fun listEditions(): List<AibEdition> {
        val result = mutableListOf<AibEdition>()
        db.rawQuery(
            """
            SELECT slug, short_code, display_name, tradition_family, tagline, creed_summary, is_main, sort_order
            FROM editions
            ORDER BY sort_order ASC
            """.trimIndent(),
            null,
        ).use { cursor ->
            while (cursor.moveToNext()) {
                result += AibEdition(
                    slug = cursor.getString(0),
                    shortCode = cursor.getString(1),
                    displayName = cursor.getString(2),
                    traditionFamily = cursor.getString(3),
                    tagline = cursor.getString(4),
                    creedSummary = cursor.getString(5),
                    isMain = cursor.getInt(6) != 0,
                    sortOrder = cursor.getInt(7),
                )
            }
        }
        return result
    }

    fun getEdition(slug: String): AibEdition? {
        db.rawQuery(
            """
            SELECT slug, short_code, display_name, tradition_family, tagline, creed_summary, is_main, sort_order
            FROM editions
            WHERE slug = ?
            LIMIT 1
            """.trimIndent(),
            arrayOf(slug),
        ).use { cursor ->
            if (!cursor.moveToFirst()) return null
            return AibEdition(
                slug = cursor.getString(0),
                shortCode = cursor.getString(1),
                displayName = cursor.getString(2),
                traditionFamily = cursor.getString(3),
                tagline = cursor.getString(4),
                creedSummary = cursor.getString(5),
                isMain = cursor.getInt(6) != 0,
                sortOrder = cursor.getInt(7),
            )
        }
    }

    fun listBooks(editionSlug: String = MAIN_EDITION_SLUG): List<AibBook> {
        val result = mutableListOf<AibBook>()
        db.rawQuery(
            """
            SELECT b.book_number,
                   b.code,
                   b.name,
                   b.testament,
                   b.chapter_count,
                   COALESCE(eb.translated_chapters, 0) AS translated_chapters,
                   COALESCE(eb.translated_verses, 0) AS translated_verses,
                   COALESCE(eb.is_complete, 0) AS is_complete
            FROM books b
            LEFT JOIN edition_books eb
                ON eb.book_code = b.code AND eb.edition_slug = ?
            ORDER BY b.book_number ASC
            """.trimIndent(),
            arrayOf(editionSlug),
        ).use { cursor ->
            while (cursor.moveToNext()) {
                result += AibBook(
                    bookNumber = cursor.getInt(0),
                    code = cursor.getString(1),
                    name = cursor.getString(2),
                    testament = cursor.getString(3),
                    chapterCount = cursor.getInt(4),
                    translatedChapters = cursor.getInt(5),
                    translatedVerses = cursor.getInt(6),
                    isComplete = cursor.getInt(7) != 0,
                )
            }
        }
        return result
    }

    fun getBook(bookCode: String, editionSlug: String = MAIN_EDITION_SLUG): AibBook? {
        db.rawQuery(
            """
            SELECT b.book_number,
                   b.code,
                   b.name,
                   b.testament,
                   b.chapter_count,
                   COALESCE(eb.translated_chapters, 0) AS translated_chapters,
                   COALESCE(eb.translated_verses, 0) AS translated_verses,
                   COALESCE(eb.is_complete, 0) AS is_complete
            FROM books b
            LEFT JOIN edition_books eb
                ON eb.book_code = b.code AND eb.edition_slug = ?
            WHERE b.code = ?
            LIMIT 1
            """.trimIndent(),
            arrayOf(editionSlug, bookCode),
        ).use { cursor ->
            if (!cursor.moveToFirst()) return null
            return AibBook(
                bookNumber = cursor.getInt(0),
                code = cursor.getString(1),
                name = cursor.getString(2),
                testament = cursor.getString(3),
                chapterCount = cursor.getInt(4),
                translatedChapters = cursor.getInt(5),
                translatedVerses = cursor.getInt(6),
                isComplete = cursor.getInt(7) != 0,
            )
        }
    }

    fun countVerses(editionSlug: String): Int {
        db.rawQuery(
            "SELECT COUNT(*) FROM verses WHERE edition_slug = ?",
            arrayOf(editionSlug),
        ).use { cursor ->
            return if (cursor.moveToFirst()) cursor.getInt(0) else 0
        }
    }

    fun getChapterVerses(
        editionSlug: String,
        bookCode: String,
        chapter: Int,
    ): List<AibVerse> {
        val result = mutableListOf<AibVerse>()
        db.rawQuery(
            """
            SELECT id, edition_slug, book_number, book_code, chapter, verse, text
            FROM verses
            WHERE edition_slug = ? AND book_code = ? AND chapter = ?
            ORDER BY verse ASC
            """.trimIndent(),
            arrayOf(editionSlug, bookCode, chapter.toString()),
        ).use { cursor ->
            while (cursor.moveToNext()) {
                result += AibVerse(
                    id = cursor.getLong(0),
                    editionSlug = cursor.getString(1),
                    bookNumber = cursor.getInt(2),
                    bookCode = cursor.getString(3),
                    chapter = cursor.getInt(4),
                    verse = cursor.getInt(5),
                    text = cursor.getString(6),
                )
            }
        }
        return result
    }

    fun getBracketedPericopes(
        bookCode: String,
        chapter: Int,
    ): List<AibBracketFootnote> {
        val result = mutableListOf<AibBracketFootnote>()
        db.rawQuery(
            """
            SELECT book_code, chapter, verse_start, verse_end, footnote_text
            FROM bracketed_pericopes
            WHERE book_code = ? AND chapter = ?
            ORDER BY verse_start ASC
            """.trimIndent(),
            arrayOf(bookCode, chapter.toString()),
        ).use { cursor ->
            while (cursor.moveToNext()) {
                result += AibBracketFootnote(
                    bookCode = cursor.getString(0),
                    chapter = cursor.getInt(1),
                    verseStart = cursor.getInt(2),
                    verseEnd = cursor.getInt(3),
                    footnoteText = cursor.getString(4),
                )
            }
        }
        return result
    }

    fun searchVersesFts(
        editionSlug: String,
        ftsMatchQuery: String,
        testament: String? = null,
        bookCode: String? = null,
        limit: Int = 100,
    ): List<AibSearchHit> {
        val sanitized = sanitizeFtsQuery(ftsMatchQuery) ?: return emptyList()
        val args = mutableListOf(sanitized, editionSlug)
        val extraFilters = StringBuilder()
        if (!testament.isNullOrBlank()) {
            extraFilters.append(" AND b.testament = ?")
            args.add(testament)
        }
        if (!bookCode.isNullOrBlank()) {
            extraFilters.append(" AND v.book_code = ?")
            args.add(bookCode)
        }
        args.add(limit.coerceIn(1, 500).toString())

        val sql = """
            SELECT v.id,
                   v.edition_slug,
                   v.book_number,
                   v.book_code,
                   b.name,
                   b.testament,
                   v.chapter,
                   v.verse,
                   v.text,
                   snippet(verses_fts, '[', ']', '…', 4, 18) AS hit_snippet
            FROM verses_fts
            JOIN verses v ON v.id = verses_fts.docid
            JOIN books b ON b.code = v.book_code
            WHERE verses_fts.text MATCH ?
              AND v.edition_slug = ?
              $extraFilters
            ORDER BY v.book_number ASC, v.chapter ASC, v.verse ASC
            LIMIT ?
        """.trimIndent()

        return try {
            val hits = mutableListOf<AibSearchHit>()
            db.rawQuery(sql, args.toTypedArray()).use { cursor ->
                while (cursor.moveToNext()) {
                    hits += AibSearchHit(
                        verseId = cursor.getLong(0),
                        editionSlug = cursor.getString(1),
                        bookNumber = cursor.getInt(2),
                        bookCode = cursor.getString(3),
                        bookName = cursor.getString(4),
                        testament = cursor.getString(5),
                        chapter = cursor.getInt(6),
                        verse = cursor.getInt(7),
                        text = cursor.getString(8),
                        snippet = cursor.getString(9).orEmpty(),
                    )
                }
            }
            hits
        } catch (_: SQLiteException) {
            emptyList()
        }
    }

    private val cachedReadingPlans: List<AibReadingPlan> by lazy(LazyThreadSafetyMode.SYNCHRONIZED) {
        val columns = mutableSetOf<String>()
        db.rawQuery("PRAGMA table_info(reading_plans)", null).use { cursor ->
            val nameIdx = cursor.getColumnIndex("name")
            while (cursor.moveToNext()) {
                if (nameIdx >= 0) {
                    columns += cursor.getString(nameIdx)
                }
            }
        }
        val hasEnriched = "category" in columns &&
            "category_label" in columns &&
            "tags" in columns &&
            "total_chapters" in columns &&
            "estimated_daily_minutes" in columns &&
            "daily_pace_label" in columns

        val result = mutableListOf<AibReadingPlan>()
        val sql = if (hasEnriched) {
            """
            SELECT id, title, subtitle, total_days, sort_order,
                   category, category_label, tags, total_chapters,
                   estimated_daily_minutes, daily_pace_label
            FROM reading_plans
            ORDER BY sort_order ASC
            """.trimIndent()
        } else {
            """
            SELECT id, title, subtitle, total_days, sort_order
            FROM reading_plans
            ORDER BY sort_order ASC
            """.trimIndent()
        }
        db.rawQuery(sql, null).use { cursor ->
            while (cursor.moveToNext()) {
                result += if (hasEnriched) {
                    AibReadingPlan(
                        id = cursor.getString(0),
                        title = cursor.getString(1),
                        subtitle = cursor.getString(2),
                        totalDays = cursor.getInt(3),
                        sortOrder = cursor.getInt(4),
                        category = cursor.getString(5),
                        categoryLabel = cursor.getString(6),
                        tags = cursor.getString(7),
                        totalChapters = cursor.getInt(8),
                        estimatedDailyMinutes = cursor.getInt(9),
                        dailyPaceLabel = cursor.getString(10),
                    )
                } else {
                    AibReadingPlan(
                        id = cursor.getString(0),
                        title = cursor.getString(1),
                        subtitle = cursor.getString(2),
                        totalDays = cursor.getInt(3),
                        sortOrder = cursor.getInt(4),
                    )
                }
            }
        }
        result
    }

    private val cachedReadingPlansById: Map<String, AibReadingPlan> by lazy(LazyThreadSafetyMode.SYNCHRONIZED) {
        cachedReadingPlans.associateBy(AibReadingPlan::id)
    }

    private val cachedPlanDaysByPlan: Map<String, List<AibReadingPlanDay>> by lazy(LazyThreadSafetyMode.SYNCHRONIZED) {
        val grouped = LinkedHashMap<String, MutableList<AibReadingPlanDay>>()
        db.rawQuery(
            """
            SELECT plan_id, day_number, label, readings_json
            FROM reading_plan_days
            ORDER BY plan_id ASC, day_number ASC
            """.trimIndent(),
            null,
        ).use { cursor ->
            while (cursor.moveToNext()) {
                val planId = cursor.getString(0)
                val refs = json.decodeFromString<List<AibPlanReadingRef>>(cursor.getString(3))
                grouped.getOrPut(planId) { mutableListOf() } += AibReadingPlanDay(
                    planId = planId,
                    dayNumber = cursor.getInt(1),
                    label = cursor.getString(2),
                    readings = refs,
                )
            }
        }
        grouped
    }

    fun listReadingPlans(): List<AibReadingPlan> = cachedReadingPlans

    fun getReadingPlan(planId: String): AibReadingPlan? = cachedReadingPlansById[planId]

    fun getReadingPlanDays(planId: String): List<AibReadingPlanDay> =
        cachedPlanDaysByPlan[planId].orEmpty()

    override fun close() {
        if (db.isOpen) {
            db.close()
        }
    }

    companion object {
        private val json = Json { ignoreUnknownKeys = true }
        private val ftsReservedKeywords = setOf("AND", "OR", "NOT", "NEAR")

        fun fromAsset(
            context: Context,
            assetName: String = "aib_seed.sqlite",
            targetFile: File = File(context.noBackupFilesDir, assetName),
        ): SeedDatabaseAccess {
            targetFile.parentFile?.mkdirs()
            val stampFile = File(targetFile.parentFile, "${targetFile.name}.stamp")
            val expectedStamp = runCatching {
                val pkgInfo = context.packageManager.getPackageInfo(context.packageName, 0)
                "${PackageInfoCompat.getLongVersionCode(pkgInfo)}:${pkgInfo.lastUpdateTime}"
            }.getOrDefault("local")

            val currentStamp = if (stampFile.exists()) stampFile.readText() else ""
            if (!targetFile.exists() || targetFile.length() == 0L || currentStamp != expectedStamp) {
                val tempCopy = File.createTempFile("aib_seed_", ".tmp", targetFile.parentFile)
                try {
                    context.assets.open(assetName).use { input ->
                        tempCopy.outputStream().use { output ->
                            input.copyTo(output)
                        }
                    }
                    if (!tempCopy.renameTo(targetFile)) {
                        tempCopy.copyTo(targetFile, overwrite = true)
                    }
                    stampFile.writeText(expectedStamp)
                } finally {
                    if (tempCopy.exists()) {
                        tempCopy.delete()
                    }
                }
            }
            return fromFile(targetFile)
        }

        fun fromFile(dbFile: File): SeedDatabaseAccess {
            val db = SQLiteDatabase.openDatabase(
                dbFile.absolutePath,
                null,
                SQLiteDatabase.OPEN_READONLY,
            )
            return SeedDatabaseAccess(db)
        }

        fun sanitizeFtsQuery(rawQuery: String): String? {
            val trimmed = rawQuery.trim()
            if (trimmed.isEmpty()) return null

            // Preserve balanced exact phrase if the user wraps the query in quotes.
            // Inside FTS4 quotes, words like "and", "or", "not", "near" are literal terms, not operators.
            if (trimmed.startsWith('"') && trimmed.endsWith('"') && trimmed.length >= 3) {
                val innerTokens = trimmed.substring(1, trimmed.length - 1)
                    .split(Regex("[^\\p{L}\\p{N}]+"))
                    .filter { it.isNotBlank() }
                if (innerTokens.isEmpty()) return null
                return "\"${innerTokens.joinToString(" ")}\""
            }

            // In SQLite FTS4, only uppercase AND/OR/NOT/NEAR are boolean operators;
            // lowercase words like "not" or "and" are ordinary search terms.
            val tokens = trimmed
                .split(Regex("[^\\p{L}\\p{N}]+"))
                .filter { it.isNotBlank() && it !in ftsReservedKeywords }
            if (tokens.isEmpty()) return null
            return tokens.joinToString(" ")
        }
    }
}
