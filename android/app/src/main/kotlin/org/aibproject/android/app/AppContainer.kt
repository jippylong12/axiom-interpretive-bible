package org.aibproject.android.app

import android.content.Context
import androidx.datastore.core.DataStore
import androidx.datastore.preferences.core.PreferenceDataStoreFactory
import androidx.datastore.preferences.core.Preferences
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import org.aibproject.android.data.DataStoreReaderPrefsRepository
import org.aibproject.android.data.RoomAnnotationRepository
import org.aibproject.android.data.RoomReadingPlanRepository
import org.aibproject.android.data.RoomScriptureRepository
import org.aibproject.android.data.RoomSearchRepository
import org.aibproject.android.data.readerPrefsDataStore
import org.aibproject.android.db.SeedDatabaseAccess
import org.aibproject.android.db.UserDatabase
import org.aibproject.android.domain.AnnotationRepository
import org.aibproject.android.domain.ReaderPrefsRepository
import org.aibproject.android.domain.ReadingPlanRepository
import org.aibproject.android.domain.ScriptureRepository
import org.aibproject.android.domain.SearchRepository
import java.io.Closeable
import java.io.File

/**
 * Dependency container wiring offline SQLite, Room, DataStore, and repositories for [AibRootApp].
 */
class AppContainer private constructor(
    val seedDatabaseAccess: SeedDatabaseAccess,
    val userDatabase: UserDatabase,
    val readerPrefsDataStore: DataStore<Preferences>,
    val scriptureRepository: ScriptureRepository,
    val searchRepository: SearchRepository,
    val annotationRepository: AnnotationRepository,
    val readerPrefsRepository: ReaderPrefsRepository,
    val readingPlanRepository: ReadingPlanRepository,
    private val ownedScope: CoroutineScope? = null,
) : Closeable {

    override fun close() {
        ownedScope?.cancel()
        userDatabase.close()
        seedDatabaseAccess.close()
    }

    companion object {
        @Volatile
        private var productionInstance: AppContainer? = null

        /**
         * Returns the process-wide production [AppContainer] backed by `aib_seed.sqlite`,
         * persistent Room `aib_user.db`, and `reader_prefs` DataStore.
         */
        fun getProduction(context: Context): AppContainer {
            productionInstance?.let { return it }
            return synchronized(this) {
                productionInstance ?: createProduction(context.applicationContext).also {
                    productionInstance = it
                }
            }
        }

        fun createProduction(context: Context): AppContainer {
            val appContext = context.applicationContext
            val seedDatabase = SeedDatabaseAccess.fromAsset(appContext)
            val userDatabase = UserDatabase.open(appContext)
            val dataStore = appContext.readerPrefsDataStore
            return buildContainer(
                seedDatabase = seedDatabase,
                userDatabase = userDatabase,
                dataStore = dataStore,
                ioDispatcher = Dispatchers.IO,
                ownedScope = null,
            )
        }

        /**
         * Creates a fully isolated [AppContainer] inside [tempDir] for Robolectric/Compose tests
         * so tests never read or mutate the persistent `aib_user.db` or `reader_prefs`.
         */
        fun createIsolatedForTest(
            context: Context,
            tempDir: File,
            ioDispatcher: CoroutineDispatcher = Dispatchers.IO,
        ): AppContainer {
            tempDir.mkdirs()
            val seedFile = File(tempDir, "test_seed.sqlite")
            val userDbFile = File(tempDir, "test_user.db")
            val prefsFile = File(tempDir, "test_reader_prefs.preferences_pb")

            val seedDatabase = SeedDatabaseAccess.fromAsset(context, targetFile = seedFile)
            val userDatabase = UserDatabase.open(context, dbFile = userDbFile)
            val prefsScope = CoroutineScope(SupervisorJob() + ioDispatcher)
            val dataStore = PreferenceDataStoreFactory.create(scope = prefsScope) { prefsFile }

            return buildContainer(
                seedDatabase = seedDatabase,
                userDatabase = userDatabase,
                dataStore = dataStore,
                ioDispatcher = ioDispatcher,
                ownedScope = prefsScope,
            )
        }

        private fun buildContainer(
            seedDatabase: SeedDatabaseAccess,
            userDatabase: UserDatabase,
            dataStore: DataStore<Preferences>,
            ioDispatcher: CoroutineDispatcher,
            ownedScope: CoroutineScope?,
        ): AppContainer {
            val scriptureRepository = RoomScriptureRepository(seedDatabase, ioDispatcher = ioDispatcher)
            val searchRepository = RoomSearchRepository(seedDatabase, ioDispatcher = ioDispatcher)
            val annotationRepository = RoomAnnotationRepository(userDatabase)
            val readerPrefsRepository = DataStoreReaderPrefsRepository(dataStore)
            val readingPlanRepository = RoomReadingPlanRepository(
                seedDatabaseAccess = seedDatabase,
                userDatabase = userDatabase,
                ioDispatcher = ioDispatcher,
            )

            return AppContainer(
                seedDatabaseAccess = seedDatabase,
                userDatabase = userDatabase,
                readerPrefsDataStore = dataStore,
                scriptureRepository = scriptureRepository,
                searchRepository = searchRepository,
                annotationRepository = annotationRepository,
                readerPrefsRepository = readerPrefsRepository,
                readingPlanRepository = readingPlanRepository,
                ownedScope = ownedScope,
            )
        }
    }
}
