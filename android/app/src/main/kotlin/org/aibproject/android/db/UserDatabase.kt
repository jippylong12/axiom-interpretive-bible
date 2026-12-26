package org.aibproject.android.db

import android.content.Context
import androidx.room.ColumnInfo
import androidx.room.Dao
import androidx.room.Database
import androidx.room.Entity
import androidx.room.Index
import androidx.room.Insert
import androidx.room.OnConflictStrategy
import androidx.room.PrimaryKey
import androidx.room.Query
import androidx.room.Room
import androidx.room.RoomDatabase
import androidx.room.Transaction
import androidx.room.migration.Migration
import androidx.sqlite.db.SupportSQLiteDatabase
import kotlinx.coroutines.flow.Flow
import java.io.File

@Entity(
    tableName = "bookmarks",
    indices = [Index(value = ["book_code", "chapter", "verse"], unique = true)],
)
data class BookmarkEntity(
    @PrimaryKey(autoGenerate = true)
    val id: Long = 0L,
    @ColumnInfo(name = "book_code")
    val bookCode: String,
    @ColumnInfo(name = "book_name")
    val bookName: String,
    val chapter: Int,
    val verse: Int,
    @ColumnInfo(name = "edition_slug")
    val editionSlug: String,
    @ColumnInfo(name = "verse_text_snapshot")
    val verseTextSnapshot: String,
    val note: String? = null,
    @ColumnInfo(name = "created_at_epoch_ms")
    val createdAtEpochMs: Long,
    @ColumnInfo(name = "updated_at_epoch_ms")
    val updatedAtEpochMs: Long,
)

@Entity(
    tableName = "highlights",
    indices = [Index(value = ["book_code", "chapter", "verse"])],
)
data class HighlightEntity(
    @PrimaryKey(autoGenerate = true)
    val id: Long = 0L,
    @ColumnInfo(name = "book_code")
    val bookCode: String,
    @ColumnInfo(name = "book_name")
    val bookName: String,
    val chapter: Int,
    val verse: Int,
    @ColumnInfo(name = "edition_slug")
    val editionSlug: String,
    @ColumnInfo(name = "verse_text_snapshot")
    val verseTextSnapshot: String,
    @ColumnInfo(name = "color_key")
    val colorKey: String,
    @ColumnInfo(name = "start_char")
    val startChar: Int? = null,
    @ColumnInfo(name = "end_char")
    val endChar: Int? = null,
    @ColumnInfo(name = "created_at_epoch_ms")
    val createdAtEpochMs: Long,
    @ColumnInfo(name = "updated_at_epoch_ms")
    val updatedAtEpochMs: Long,
)

@Entity(tableName = "plan_enrollments")
data class PlanEnrollmentEntity(
    @PrimaryKey
    @ColumnInfo(name = "plan_id")
    val planId: String,
    @ColumnInfo(name = "current_day")
    val currentDay: Int,
    @ColumnInfo(name = "is_active")
    val isActive: Boolean,
    @ColumnInfo(name = "enrolled_at_epoch_ms")
    val enrolledAtEpochMs: Long,
    @ColumnInfo(name = "updated_at_epoch_ms")
    val updatedAtEpochMs: Long,
)

@Entity(
    tableName = "plan_completed_readings",
    primaryKeys = ["plan_id", "day_number", "reading_index"],
)
data class PlanCompletedReadingEntity(
    @ColumnInfo(name = "plan_id")
    val planId: String,
    @ColumnInfo(name = "day_number")
    val dayNumber: Int,
    @ColumnInfo(name = "reading_index")
    val readingIndex: Int,
    @ColumnInfo(name = "completed_at_epoch_ms")
    val completedAtEpochMs: Long,
)

@Dao
interface BookmarkDao {
    @Query("SELECT * FROM bookmarks ORDER BY updated_at_epoch_ms DESC, id DESC")
    fun observeAll(): Flow<List<BookmarkEntity>>

    @Query("SELECT * FROM bookmarks WHERE book_code = :bookCode AND chapter = :chapter ORDER BY verse ASC")
    fun observeForChapter(bookCode: String, chapter: Int): Flow<List<BookmarkEntity>>

    @Query("SELECT * FROM bookmarks WHERE book_code = :bookCode AND chapter = :chapter AND verse = :verse LIMIT 1")
    suspend fun getByVerse(bookCode: String, chapter: Int, verse: Int): BookmarkEntity?

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsert(entity: BookmarkEntity): Long

    @Query("DELETE FROM bookmarks WHERE id = :id")
    suspend fun deleteById(id: Long)

    @Query("DELETE FROM bookmarks WHERE book_code = :bookCode AND chapter = :chapter AND verse = :verse")
    suspend fun deleteByVerse(bookCode: String, chapter: Int, verse: Int)
}

@Dao
interface HighlightDao {
    @Query("SELECT * FROM highlights ORDER BY updated_at_epoch_ms DESC, id DESC")
    fun observeAll(): Flow<List<HighlightEntity>>

    @Query("SELECT * FROM highlights WHERE book_code = :bookCode AND chapter = :chapter ORDER BY verse ASC, start_char ASC, id ASC")
    fun observeForChapter(bookCode: String, chapter: Int): Flow<List<HighlightEntity>>

    @Query("SELECT * FROM highlights WHERE book_code = :bookCode AND chapter = :chapter AND verse = :verse ORDER BY start_char ASC, id ASC")
    suspend fun getAllByVerse(bookCode: String, chapter: Int, verse: Int): List<HighlightEntity>

    @Query("SELECT * FROM highlights WHERE book_code = :bookCode AND chapter = :chapter AND verse = :verse LIMIT 1")
    suspend fun getByVerse(bookCode: String, chapter: Int, verse: Int): HighlightEntity?

    @Query("SELECT * FROM highlights WHERE book_code = :bookCode AND chapter = :chapter AND verse IN (:verses)")
    suspend fun getByVerses(bookCode: String, chapter: Int, verses: List<Int>): List<HighlightEntity>

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsert(entity: HighlightEntity): Long

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun insertAll(entities: List<HighlightEntity>)

    @Transaction
    suspend fun upsertAll(entities: List<HighlightEntity>) {
        if (entities.isEmpty()) return
        insertAll(entities)
    }

    @Query("DELETE FROM highlights WHERE id = :id")
    suspend fun deleteById(id: Long)

    @Query("DELETE FROM highlights WHERE book_code = :bookCode AND chapter = :chapter AND verse = :verse")
    suspend fun deleteByVerse(bookCode: String, chapter: Int, verse: Int)

    @Query(
        "DELETE FROM highlights WHERE book_code = :bookCode AND chapter = :chapter AND verse IN (:verses)",
    )
    suspend fun deleteForVersesQuery(
        bookCode: String,
        chapter: Int,
        verses: List<Int>,
    )

    @Transaction
    suspend fun deleteForVerses(
        bookCode: String,
        chapter: Int,
        verses: List<Int>,
    ) {
        if (verses.isEmpty()) return
        verses.distinct().chunked(500).forEach { chunk ->
            deleteForVersesQuery(bookCode, chapter, chunk)
        }
    }
}

@Dao
interface ReadingPlanDao {
    @Query("SELECT * FROM plan_enrollments ORDER BY enrolled_at_epoch_ms DESC")
    fun observeEnrollments(): Flow<List<PlanEnrollmentEntity>>

    @Query("SELECT * FROM plan_enrollments WHERE plan_id = :planId LIMIT 1")
    fun observeEnrollment(planId: String): Flow<PlanEnrollmentEntity?>

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsertEnrollment(entity: PlanEnrollmentEntity)

    @Query("DELETE FROM plan_enrollments WHERE plan_id = :planId")
    suspend fun deleteEnrollment(planId: String)

    @Query("SELECT * FROM plan_completed_readings WHERE plan_id = :planId ORDER BY day_number ASC, reading_index ASC")
    fun observeCompletedReadings(planId: String): Flow<List<PlanCompletedReadingEntity>>

    @Query("SELECT * FROM plan_completed_readings ORDER BY plan_id ASC, day_number ASC, reading_index ASC")
    fun observeAllCompletedReadings(): Flow<List<PlanCompletedReadingEntity>>

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsertCompletedReading(entity: PlanCompletedReadingEntity)

    @Query("DELETE FROM plan_completed_readings WHERE plan_id = :planId AND day_number = :dayNumber AND reading_index = :readingIndex")
    suspend fun deleteCompletedReading(planId: String, dayNumber: Int, readingIndex: Int)

    @Query("DELETE FROM plan_completed_readings WHERE plan_id = :planId")
    suspend fun deleteAllCompletedForPlan(planId: String)
}

@Database(
    entities = [
        BookmarkEntity::class,
        HighlightEntity::class,
        PlanEnrollmentEntity::class,
        PlanCompletedReadingEntity::class,
    ],
    version = 2,
    exportSchema = false,
)
abstract class UserDatabase : RoomDatabase() {
    abstract fun bookmarkDao(): BookmarkDao
    abstract fun highlightDao(): HighlightDao
    abstract fun readingPlanDao(): ReadingPlanDao

    companion object {
        val MIGRATION_1_2: Migration = object : Migration(1, 2) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL(
                    """
                    CREATE TABLE IF NOT EXISTS highlights_new (
                        id INTEGER PRIMARY KEY AUTOINCREMENT NOT NULL,
                        book_code TEXT NOT NULL,
                        book_name TEXT NOT NULL,
                        chapter INTEGER NOT NULL,
                        verse INTEGER NOT NULL,
                        edition_slug TEXT NOT NULL,
                        verse_text_snapshot TEXT NOT NULL,
                        color_key TEXT NOT NULL,
                        start_char INTEGER,
                        end_char INTEGER,
                        created_at_epoch_ms INTEGER NOT NULL,
                        updated_at_epoch_ms INTEGER NOT NULL
                    )
                    """.trimIndent(),
                )
                db.execSQL(
                    """
                    INSERT INTO highlights_new (
                        id, book_code, book_name, chapter, verse, edition_slug,
                        verse_text_snapshot, color_key, start_char, end_char,
                        created_at_epoch_ms, updated_at_epoch_ms
                    )
                    SELECT
                        id, book_code, book_name, chapter, verse, edition_slug,
                        verse_text_snapshot, color_key, NULL, NULL,
                        created_at_epoch_ms, updated_at_epoch_ms
                    FROM highlights
                    """.trimIndent(),
                )
                db.execSQL("DROP TABLE highlights")
                db.execSQL("ALTER TABLE highlights_new RENAME TO highlights")
                db.execSQL(
                    "CREATE INDEX IF NOT EXISTS index_highlights_book_code_chapter_verse ON highlights (book_code, chapter, verse)",
                )
            }
        }

        fun open(
            context: Context,
            dbFile: File? = null,
        ): UserDatabase = Room.databaseBuilder(
            context.applicationContext,
            UserDatabase::class.java,
            dbFile?.absolutePath ?: "aib_user.db",
        ).addMigrations(MIGRATION_1_2).build()
    }
}
