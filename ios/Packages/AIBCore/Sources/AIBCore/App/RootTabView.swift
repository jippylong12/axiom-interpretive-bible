import SwiftUI

/// Root 4-tab shell (`Read`, `Search`, `Saved`, `Plans`) connecting offline scripture
/// reading, verse actions, FTS5 search, saved annotations, and reading plans.
public struct RootTabView: View {
    @Bindable private var container: AppContainer

    public init(container: AppContainer) {
        self.container = container
    }

    public var body: some View {
        TabView(selection: $container.selectedTab) {
            ReaderScreen(
                viewModel: container.readerViewModel,
                onVerseTapped: { verse in
                    container.presentVerseActions(for: verse)
                },
                annotationRefreshTrigger: container.annotationRefreshTrigger,
                onAnnotationsChanged: {
                    container.handleAnnotationChanged()
                },
                onReplayOnboarding: {
                    container.replayOnboarding()
                }
            )
            .tabItem {
                Label("Read", systemImage: "book")
            }
            .tag(AIBRootTab.read)

            SearchScreen(
                viewModel: container.searchViewModel,
                onSelectHit: { hit in
                    container.openFromSearch(hit)
                }
            )
            .tabItem {
                Label("Search", systemImage: "magnifyingglass")
            }
            .tag(AIBRootTab.search)

            SavedScreen(
                viewModel: container.savedViewModel,
                onOpenVerse: { editionSlug, bookCode, chapter, verse in
                    container.openFromSaved(
                        editionSlug: editionSlug,
                        bookCode: bookCode,
                        chapter: chapter,
                        verse: verse
                    )
                }
            )
            .tabItem {
                Label("Saved", systemImage: "bookmark")
            }
            .tag(AIBRootTab.saved)

            PlansScreen(
                viewModel: container.plansViewModel,
                onOpenPlanReading: { planId, dayNumber, bookCode, chapter in
                    container.openFromPlan(
                        planId: planId,
                        dayNumber: dayNumber,
                        bookCode: bookCode,
                        chapter: chapter
                    )
                }
            )
            .tabItem {
                Label("Plans", systemImage: "checklist")
            }
            .tag(AIBRootTab.plans)
        }
        .tint(AIBTheme.primary)
        .preferredColorScheme(AIBTheme.colorScheme(for: container.readerViewModel.appearanceMode))
        .onChange(of: container.selectedTab) { _, newTab in
            container.syncTabState(for: newTab)
        }
        .onChange(of: container.readerViewModel.currentEdition?.slug) { _, _ in
            container.syncSearchEdition()
        }
        .sheet(item: $container.activeVerseForActionSheet) { _ in
            if let controller = container.activeVerseActionController {
                VerseActionSheet(controller: controller)
                    .preferredColorScheme(AIBTheme.colorScheme(for: container.readerViewModel.appearanceMode))
            }
        }
        #if os(iOS)
        .fullScreenCover(
            isPresented: $container.showOnboarding,
            onDismiss: {
                container.completeOnboarding()
            }
        ) {
            OnboardingView(onDismiss: {
                container.completeOnboarding()
            })
            .preferredColorScheme(AIBTheme.colorScheme(for: container.readerViewModel.appearanceMode))
        }
        #else
        .sheet(
            isPresented: $container.showOnboarding,
            onDismiss: {
                container.completeOnboarding()
            }
        ) {
            OnboardingView(onDismiss: {
                container.completeOnboarding()
            })
            .preferredColorScheme(AIBTheme.colorScheme(for: container.readerViewModel.appearanceMode))
        }
        #endif
    }
}
