package org.aibproject.android.data

import android.content.Context
import androidx.datastore.core.DataStore
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.booleanPreferencesKey
import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.core.emptyPreferences
import androidx.datastore.preferences.core.floatPreferencesKey
import androidx.datastore.preferences.core.intPreferencesKey
import androidx.datastore.preferences.core.stringPreferencesKey
import androidx.datastore.preferences.preferencesDataStore
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.catch
import kotlinx.coroutines.flow.map
import org.aibproject.android.domain.ReaderPrefsRepository
import org.aibproject.android.model.DEFAULT_READER_FONT_SCALE
import org.aibproject.android.model.MAIN_EDITION_SLUG
import org.aibproject.android.model.MAX_READER_FONT_SCALE
import org.aibproject.android.model.MIN_READER_FONT_SCALE
import org.aibproject.android.model.ReaderLineSpacing
import org.aibproject.android.model.ReaderPreferences
import org.aibproject.android.model.ThemeMode
import java.io.IOException

val Context.readerPrefsDataStore: DataStore<Preferences> by preferencesDataStore(name = "reader_prefs")

/**
 * Jetpack DataStore-backed [ReaderPrefsRepository] for durable reader settings and last-read location.
 */
class DataStoreReaderPrefsRepository(
    private val dataStore: DataStore<Preferences>,
) : ReaderPrefsRepository {

    override val preferences: Flow<ReaderPreferences> = dataStore.data
        .catch { exception ->
            if (exception is IOException) {
                emit(emptyPreferences())
            } else {
                throw exception
            }
        }
        .map { prefs ->
            ReaderPreferences(
                editionSlug = prefs[KEY_EDITION_SLUG]
                    ?.takeIf { it.isNotBlank() }
                    ?: MAIN_EDITION_SLUG,
                bookCode = prefs[KEY_BOOK_CODE]
                    ?.takeIf { it.isNotBlank() }
                    ?: DEFAULT_BOOK_CODE,
                chapter = (prefs[KEY_CHAPTER] ?: DEFAULT_CHAPTER).coerceAtLeast(1),
                fontScale = (prefs[KEY_FONT_SCALE] ?: DEFAULT_READER_FONT_SCALE)
                    .coerceIn(MIN_READER_FONT_SCALE, MAX_READER_FONT_SCALE),
                flowingMode = prefs[KEY_FLOWING_MODE] ?: false,
                themeMode = ThemeMode.fromKey(prefs[KEY_THEME_MODE]),
                lineSpacing = ReaderLineSpacing.fromStorageKey(prefs[KEY_LINE_SPACING]),
                showVerseNumbers = prefs[KEY_SHOW_VERSE_NUMBERS] ?: true,
                showChapterHeadings = prefs[KEY_SHOW_CHAPTER_HEADINGS] ?: true,
                hasCompletedOnboarding = prefs[KEY_HAS_COMPLETED_ONBOARDING] ?: false,
            )
        }

    override suspend fun setEdition(editionSlug: String) {
        val normalized = editionSlug.trim().ifEmpty { MAIN_EDITION_SLUG }
        dataStore.edit { prefs ->
            prefs[KEY_EDITION_SLUG] = normalized
        }
    }

    override suspend fun setLocation(bookCode: String, chapter: Int) {
        val normalizedBook = bookCode.trim().ifEmpty { DEFAULT_BOOK_CODE }
        val normalizedChapter = chapter.coerceAtLeast(1)
        dataStore.edit { prefs ->
            prefs[KEY_BOOK_CODE] = normalizedBook
            prefs[KEY_CHAPTER] = normalizedChapter
        }
    }

    override suspend fun setFontScale(fontScale: Float) {
        val clamped = fontScale.coerceIn(MIN_READER_FONT_SCALE, MAX_READER_FONT_SCALE)
        dataStore.edit { prefs ->
            prefs[KEY_FONT_SCALE] = clamped
        }
    }

    override suspend fun setFlowingMode(flowing: Boolean) {
        dataStore.edit { prefs ->
            prefs[KEY_FLOWING_MODE] = flowing
        }
    }

    override suspend fun setThemeMode(themeMode: ThemeMode) {
        dataStore.edit { prefs ->
            prefs[KEY_THEME_MODE] = themeMode.key
        }
    }

    override suspend fun setLineSpacing(spacing: ReaderLineSpacing) {
        dataStore.edit { prefs ->
            prefs[KEY_LINE_SPACING] = spacing.storageKey
        }
    }

    override suspend fun setShowVerseNumbers(show: Boolean) {
        dataStore.edit { prefs ->
            prefs[KEY_SHOW_VERSE_NUMBERS] = show
        }
    }

    override suspend fun setShowChapterHeadings(show: Boolean) {
        dataStore.edit { prefs ->
            prefs[KEY_SHOW_CHAPTER_HEADINGS] = show
        }
    }

    override suspend fun setHasCompletedOnboarding(completed: Boolean) {
        dataStore.edit { prefs ->
            prefs[KEY_HAS_COMPLETED_ONBOARDING] = completed
        }
    }

    private companion object {
        const val DEFAULT_BOOK_CODE = "JHN"
        const val DEFAULT_CHAPTER = 1

        val KEY_EDITION_SLUG = stringPreferencesKey("edition_slug")
        val KEY_BOOK_CODE = stringPreferencesKey("book_code")
        val KEY_CHAPTER = intPreferencesKey("chapter")
        val KEY_FONT_SCALE = floatPreferencesKey("font_scale")
        val KEY_FLOWING_MODE = booleanPreferencesKey("flowing_mode")
        val KEY_THEME_MODE = stringPreferencesKey("theme_mode")
        val KEY_LINE_SPACING = stringPreferencesKey("line_spacing")
        val KEY_SHOW_VERSE_NUMBERS = booleanPreferencesKey("show_verse_numbers")
        val KEY_SHOW_CHAPTER_HEADINGS = booleanPreferencesKey("show_chapter_headings")
        val KEY_HAS_COMPLETED_ONBOARDING = booleanPreferencesKey("has_completed_onboarding")
    }
}
