import SwiftUI

public struct SearchScreen: View {
    @Bindable private var viewModel: SearchViewModel
    private let onSelectHit: (AIBSearchHit) -> Void

    public init(
        viewModel: SearchViewModel,
        onSelectHit: @escaping (AIBSearchHit) -> Void = { _ in }
    ) {
        self.viewModel = viewModel
        self.onSelectHit = onSelectHit
    }

    public var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                searchHeader
                Divider().overlay(AIBTheme.rule)
                resultsViewport
            }
            .background(AIBTheme.paper)
            .navigationTitle("Search")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
        }
    }

    private var searchHeader: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(AIBTheme.inkMuted)
                    .accessibilityHidden(true)

                TextField("Search scripture...", text: $viewModel.query)
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    #endif
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .foregroundStyle(AIBTheme.ink)
                    .accessibilityLabel("Search Scripture")
                    .accessibilityIdentifier("search.queryField")

                if !viewModel.query.isEmpty {
                    Button {
                        viewModel.clearSearch()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(AIBTheme.inkMuted)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear Search")
                    .accessibilityIdentifier("search.clearQueryButton")
                }
            }
            .padding(.leading, 12)
            .padding(.trailing, viewModel.query.isEmpty ? 12 : 4)
            .frame(minHeight: 44)
            .background(AIBTheme.paper, in: RoundedRectangle(cornerRadius: 10))
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(AIBTheme.rule, lineWidth: 1)
            )

            Picker("Testament", selection: $viewModel.testamentFilter) {
                ForEach(SearchTestamentFilter.allCases) { filter in
                    Text(filter.displayName).tag(filter)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityLabel("Testament Filter")
            .accessibilityIdentifier("search.testamentFilter")

            HStack(spacing: 8) {
                Text(viewModel.editionShortCode)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AIBTheme.primary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(AIBTheme.paperSunken, in: Capsule())

                Spacer()

                Text(viewModel.resultCountText)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(AIBTheme.inkSecondary)
                    .accessibilityIdentifier("search.resultCount")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(AIBTheme.paperElevated)
    }

    @ViewBuilder
    private var resultsViewport: some View {
        if viewModel.isQueryEmpty {
            ScrollView {
                VStack(spacing: 12) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 32, weight: .light))
                        .foregroundStyle(AIBTheme.inkMuted)
                        .accessibilityHidden(true)

                    Text("Search Offline Scripture")
                        .font(.headline)
                        .foregroundStyle(AIBTheme.ink)

                    Text("Search words or phrases across \(viewModel.editionShortCode) instantly without an internet connection.")
                        .font(.subheadline)
                        .foregroundStyle(AIBTheme.inkSecondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 28)
                .padding(.top, 56)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if viewModel.hits.isEmpty {
            ScrollView {
                VStack(spacing: 14) {
                    Image(systemName: "doc.text.magnifyingglass")
                        .font(.system(size: 32, weight: .light))
                        .foregroundStyle(AIBTheme.inkMuted)
                        .accessibilityHidden(true)

                    Text("No Matching Verses")
                        .font(.headline)
                        .foregroundStyle(AIBTheme.ink)

                    Text(zeroResultsMessage)
                        .font(.subheadline)
                        .foregroundStyle(AIBTheme.inkSecondary)
                        .multilineTextAlignment(.center)

                    if viewModel.testamentFilter != .all {
                        Button {
                            viewModel.clearFilters()
                        } label: {
                            Text("Clear Filters")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 20)
                                .frame(minHeight: 44)
                                .background(AIBTheme.primary, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Clear Filters")
                        .accessibilityIdentifier("search.clearFiltersButton")
                    } else {
                        Button {
                            viewModel.clearSearch()
                        } label: {
                            Text("Clear Search")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(AIBTheme.primary)
                                .padding(.horizontal, 20)
                                .frame(minHeight: 44)
                                .background(AIBTheme.paperElevated, in: Capsule())
                                .overlay(Capsule().stroke(AIBTheme.rule, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Clear Search")
                        .accessibilityIdentifier("search.clearSearchButton")
                    }
                }
                .padding(.horizontal, 28)
                .padding(.top, 56)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            List(viewModel.hits) { hit in
                Button {
                    onSelectHit(hit)
                } label: {
                    HStack(alignment: .top, spacing: 12) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("\(hit.bookName) \(hit.chapter):\(hit.verse)")
                                .font(.subheadline.weight(.semibold).monospacedDigit())
                                .foregroundStyle(AIBTheme.primary)

                            Text(SearchViewModel.highlightedText(hit.text, matchedTerms: hit.matchedTerms))
                                .font(.system(.body, design: .serif))
                                .foregroundStyle(AIBTheme.ink)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AIBTheme.inkMuted)
                            .padding(.top, 4)
                            .accessibilityHidden(true)
                    }
                    .padding(.vertical, 6)
                    .frame(minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .listRowBackground(AIBTheme.paper)
                .listRowSeparatorTint(AIBTheme.rule)
                .accessibilityIdentifier("search.hit.\(hit.bookCode).\(hit.chapter).\(hit.verse)")
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var zeroResultsMessage: String {
        if viewModel.testamentFilter == .all {
            return "No verses matched \"\(viewModel.trimmedQuery)\" in \(viewModel.editionShortCode)."
        }
        return "No verses matched \"\(viewModel.trimmedQuery)\" in \(viewModel.testamentFilter.displayName)."
    }
}
