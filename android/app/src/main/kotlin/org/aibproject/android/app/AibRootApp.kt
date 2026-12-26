package org.aibproject.android.app

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.MenuBook
import androidx.compose.material.icons.rounded.Bookmarks
import androidx.compose.material.icons.rounded.CalendarMonth
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.NavigationBarItemDefaults
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.style.TextOverflow
import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelProvider
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.navigation3.runtime.NavKey
import androidx.navigation3.runtime.entryProvider
import androidx.navigation3.runtime.rememberNavBackStack
import androidx.navigation3.ui.NavDisplay
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlinx.serialization.Serializable
import org.aibproject.android.model.AibPlanReadingRef
import org.aibproject.android.ui.onboarding.OnboardingScreen
import org.aibproject.android.ui.plans.PlansScreen
import org.aibproject.android.ui.plans.PlansViewModel
import org.aibproject.android.ui.reader.ActivePlanContext
import org.aibproject.android.ui.reader.ReaderScreen
import org.aibproject.android.ui.reader.ReaderViewModel
import org.aibproject.android.ui.saved.SavedScreen
import org.aibproject.android.ui.saved.SavedViewModel
import org.aibproject.android.ui.search.SearchScreen
import org.aibproject.android.ui.search.SearchViewModel
import org.aibproject.android.ui.theme.AibTheme
import org.aibproject.android.ui.verseactions.VerseActionSheet
import org.aibproject.android.ui.verseactions.rememberVerseActionStateHolder

@Serializable
sealed interface AibRoute : NavKey {
    @Serializable
    data object Read : AibRoute

    @Serializable
    data object Search : AibRoute

    @Serializable
    data object Saved : AibRoute

    @Serializable
    data object Plans : AibRoute
}

private enum class AibTopLevelDestination(
    val route: AibRoute,
    val label: String,
    val testTag: String,
    val icon: ImageVector,
) {
    READ(
        route = AibRoute.Read,
        label = "Read",
        testTag = "nav_tab_read",
        icon = Icons.AutoMirrored.Rounded.MenuBook,
    ),
    SEARCH(
        route = AibRoute.Search,
        label = "Search",
        testTag = "nav_tab_search",
        icon = Icons.Rounded.Search,
    ),
    SAVED(
        route = AibRoute.Saved,
        label = "Saved",
        testTag = "nav_tab_saved",
        icon = Icons.Rounded.Bookmarks,
    ),
    PLANS(
        route = AibRoute.Plans,
        label = "Plans",
        testTag = "nav_tab_plans",
        icon = Icons.Rounded.CalendarMonth,
    ),
}

@Composable
fun AibRootApp(
    container: AppContainer,
    modifier: Modifier = Modifier,
) {
    val containerKey = System.identityHashCode(container)
    val readerViewModel: ReaderViewModel = viewModel(
        key = "reader_$containerKey",
        factory = ReaderViewModel.factory(
            scriptureRepository = container.scriptureRepository,
            annotationRepository = container.annotationRepository,
            readerPrefsRepository = container.readerPrefsRepository,
            readingPlanRepository = container.readingPlanRepository,
        ),
    )
    val searchViewModel: SearchViewModel = viewModel(
        key = "search_$containerKey",
        factory = SearchViewModel.factory(
            searchRepository = container.searchRepository,
            readerPrefsRepository = container.readerPrefsRepository,
            scriptureRepository = container.scriptureRepository,
        ),
    )
    val savedViewModel: SavedViewModel = viewModel(
        key = "saved_$containerKey",
        factory = singleViewModelFactory {
            SavedViewModel(
                annotationRepository = container.annotationRepository,
                scriptureRepository = container.scriptureRepository,
            )
        },
    )
    val plansViewModel: PlansViewModel = viewModel(
        key = "plans_$containerKey",
        factory = singleViewModelFactory {
            PlansViewModel(
                readingPlanRepository = container.readingPlanRepository,
                scriptureRepository = container.scriptureRepository,
            )
        },
    )

    val readerUiState by readerViewModel.uiState.collectAsStateWithLifecycle()
    val loadedPreferences by container.readerPrefsRepository.preferences
        .collectAsStateWithLifecycle(initialValue = null)
    var replayOnboarding by rememberSaveable { mutableStateOf(false) }

    val verseActionStateHolder = rememberVerseActionStateHolder(
        annotationRepository = container.annotationRepository,
        scriptureRepository = container.scriptureRepository,
    )
    val backStack = rememberNavBackStack(AibRoute.Read)
    val currentRoute = (backStack.lastOrNull() as? AibRoute) ?: AibRoute.Read
    val scope = rememberCoroutineScope()

    fun navigateToTab(route: AibRoute) {
        if (backStack.lastOrNull() == route) return
        if (route == AibRoute.Read) {
            backStack.clear()
            backStack.add(AibRoute.Read)
        } else {
            backStack.removeAll { it != AibRoute.Read }
            if (backStack.isEmpty()) {
                backStack.add(AibRoute.Read)
            }
            backStack.add(route)
        }
    }

    val effectiveThemeMode = loadedPreferences?.themeMode ?: readerUiState.preferences.themeMode
    AibTheme(themeMode = effectiveThemeMode) {
        val prefs = loadedPreferences
        if (prefs == null) {
            // Wait for DataStore's initial emission before deciding whether to show Onboarding
            Box(
                modifier = modifier
                    .fillMaxSize()
                    .background(MaterialTheme.colorScheme.background),
            )
            return@AibTheme
        }

        val showOnboarding = !prefs.hasCompletedOnboarding || replayOnboarding
        BackHandler(enabled = replayOnboarding) {
            replayOnboarding = false
        }

        Box(modifier = modifier.fillMaxSize()) {
            Scaffold(
                modifier = Modifier
                    .fillMaxSize()
                    .testTag("aib_root_scaffold"),
                containerColor = MaterialTheme.colorScheme.background,
                bottomBar = {
                    NavigationBar(
                        modifier = Modifier.testTag("aib_bottom_nav_bar"),
                        containerColor = MaterialTheme.colorScheme.surface,
                        contentColor = MaterialTheme.colorScheme.onSurface,
                    ) {
                        AibTopLevelDestination.entries.forEach { destination ->
                            val selected = currentRoute == destination.route
                            NavigationBarItem(
                                selected = selected,
                                onClick = { navigateToTab(destination.route) },
                                icon = {
                                    Icon(
                                        imageVector = destination.icon,
                                        contentDescription = destination.label,
                                    )
                                },
                                label = {
                                    Text(
                                        text = destination.label,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis,
                                    )
                                },
                                alwaysShowLabel = true,
                                colors = NavigationBarItemDefaults.colors(
                                    selectedIconColor = MaterialTheme.colorScheme.primary,
                                    selectedTextColor = MaterialTheme.colorScheme.primary,
                                    indicatorColor = MaterialTheme.colorScheme.primaryContainer,
                                    unselectedIconColor = MaterialTheme.colorScheme.onSurfaceVariant,
                                    unselectedTextColor = MaterialTheme.colorScheme.onSurfaceVariant,
                                ),
                                modifier = Modifier.testTag(destination.testTag),
                            )
                        }
                    }
                },
            ) { innerPadding ->
                Box(
                    modifier = Modifier
                        .fillMaxSize()
                        .padding(innerPadding)
                        .consumeWindowInsets(innerPadding),
                ) {
                    NavDisplay(
                        backStack = backStack,
                        onBack = {
                            if (backStack.size > 1) {
                                backStack.removeLastOrNull()
                            }
                        },
                        entryProvider = entryProvider {
                            entry<AibRoute.Read> {
                                ReaderScreen(
                                    viewModel = readerViewModel,
                                    onVerseClick = { verse ->
                                        val payload = readerViewModel.uiState.value.currentPayload
                                        verseActionStateHolder.open(
                                            verse = verse,
                                            bookName = payload?.book?.name,
                                            editionShortCode = payload?.edition?.shortCode,
                                        )
                                    },
                                    onReplayOnboarding = {
                                        navigateToTab(AibRoute.Read)
                                        replayOnboarding = true
                                    },
                                )
                            }

                            entry<AibRoute.Search> {
                                SearchScreen(
                                    viewModel = searchViewModel,
                                    onHitClick = { hit ->
                                        scope.launch {
                                            readerViewModel.openLocation(
                                                editionSlug = hit.editionSlug,
                                                bookCode = hit.bookCode,
                                                chapter = hit.chapter,
                                                scrollToVerse = hit.verse,
                                                planContext = null,
                                            )
                                            readerViewModel.uiState.first { state ->
                                                state.currentPayload?.edition?.slug == hit.editionSlug &&
                                                    state.currentPayload.book.code == hit.bookCode &&
                                                    state.currentPayload.chapter == hit.chapter &&
                                                    state.scrollToVerse == hit.verse
                                            }
                                            navigateToTab(AibRoute.Read)
                                        }
                                    },
                                )
                            }

                            entry<AibRoute.Saved> {
                                SavedScreen(
                                    viewModel = savedViewModel,
                                    onOpenVerse = { editionSlug, bookCode, chapter, verse ->
                                        scope.launch {
                                            readerViewModel.openLocation(
                                                editionSlug = editionSlug,
                                                bookCode = bookCode,
                                                chapter = chapter,
                                                scrollToVerse = verse,
                                                planContext = null,
                                            )
                                            readerViewModel.uiState.first { state ->
                                                state.currentPayload?.edition?.slug == editionSlug &&
                                                    state.currentPayload.book.code == bookCode &&
                                                    state.currentPayload.chapter == chapter &&
                                                    state.scrollToVerse == verse
                                            }
                                            navigateToTab(AibRoute.Read)
                                        }
                                    },
                                )
                            }

                            entry<AibRoute.Plans> {
                                PlansScreen(
                                    viewModel = plansViewModel,
                                    onOpenPlanReading = { planId, dayNumber, bookCode, chapter ->
                                        scope.launch {
                                            val planTitle = plansViewModel.uiState.value.summaries
                                                .firstOrNull { it.plan.id == planId }
                                                ?.plan
                                                ?.title
                                                ?: planId
                                            val days = container.readingPlanRepository
                                                .observePlanDays(planId)
                                                .first()
                                            val day = days.firstOrNull { it.dayNumber == dayNumber }
                                            val readingIndex = day?.readings
                                                ?.indexOfFirst {
                                                    it.bookCode == bookCode &&
                                                        chapter in it.startChapter..it.endChapter
                                                }
                                                ?.takeIf { it >= 0 }
                                                ?: 0
                                            val readingRef = day?.readings?.getOrNull(readingIndex)
                                                ?: AibPlanReadingRef(
                                                    bookCode = bookCode,
                                                    startChapter = chapter,
                                                    endChapter = chapter,
                                                )

                                            readerViewModel.openLocation(
                                                bookCode = bookCode,
                                                chapter = chapter,
                                                scrollToVerse = null,
                                                planContext = ActivePlanContext(
                                                    planId = planId,
                                                    planTitle = planTitle,
                                                    dayNumber = dayNumber,
                                                    dayLabel = day?.label ?: "$bookCode $chapter",
                                                    readingIndex = readingIndex,
                                                    readingRef = readingRef,
                                                    isCompleted = readingIndex in day?.completedReadingIndices.orEmpty(),
                                                ),
                                            )
                                            navigateToTab(AibRoute.Read)
                                        }
                                    },
                                )
                            }
                        },
                        modifier = Modifier.fillMaxSize(),
                    )
                }
            }

            VerseActionSheet(stateHolder = verseActionStateHolder)

            if (showOnboarding) {
                OnboardingScreen(
                    onFinish = {
                        replayOnboarding = false
                        scope.launch {
                            container.readerPrefsRepository.setHasCompletedOnboarding(true)
                        }
                    },
                )
            }
        }
    }
}

private inline fun <reified VM : ViewModel> singleViewModelFactory(
    crossinline createVm: () -> VM,
): ViewModelProvider.Factory = object : ViewModelProvider.Factory {
    @Suppress("UNCHECKED_CAST")
    override fun <T : ViewModel> create(modelClass: Class<T>): T {
        require(modelClass.isAssignableFrom(VM::class.java))
        return createVm() as T
    }
}
