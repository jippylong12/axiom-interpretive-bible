import SwiftUI

/// Segmented Saved Library view showing Bookmarks (with inline note editing)
/// and Highlights (with 4-color swatch filtering), in-place search, and Undo delete.
public struct SavedScreen: View {
    @Bindable private var viewModel: SavedViewModel
    @State private var expandedBookmarkNoteIDs: Set<String> = []
    private let onOpenVerse: (String, String, Int, Int) -> Void

    public init(
        viewModel: SavedViewModel,
        onOpenVerse: @escaping (String, String, Int, Int) -> Void = { _, _, _, _ in }
    ) {
        self.viewModel = viewModel
        self.onOpenVerse = onOpenVerse
    }

    public var body: some View {
        VStack(spacing: 0) {
            headerView

            Divider()
                .overlay(AIBTheme.rule)

            contentArea
        }
        .background(AIBTheme.paper.ignoresSafeArea())
        .safeAreaInset(edge: .bottom) {
            if let lastDeleted = viewModel.lastDeleted {
                undoToastBanner(for: lastDeleted)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("saved.screen")
        .onAppear {
            viewModel.load()
        }
    }

    // MARK: - Bounded Header

    private var headerView: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Saved Library")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(AIBTheme.ink)

                Spacer(minLength: 8)

                Text(activeCountText)
                    .font(.caption.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(AIBTheme.inkMuted)
            }

            Picker("Library", selection: $viewModel.segment) {
                ForEach(SavedSegment.allCases) { segment in
                    Text(segment.title).tag(segment)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("saved.segment.picker")

            searchField

            if viewModel.segment == .highlights {
                swatchFilterStrip
            }

            if let errorMessage = viewModel.errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(AIBTheme.paperElevated)
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(AIBTheme.inkMuted)
                .accessibilityHidden(true)

            TextField(searchPlaceholder, text: $viewModel.searchQuery)
                .font(.subheadline)
                .foregroundStyle(AIBTheme.ink)
                #if os(iOS)
                .textInputAutocapitalization(.never)
                #endif
                .autocorrectionDisabled()
                .accessibilityIdentifier("saved.search.field")

            if !viewModel.searchQuery.isEmpty {
                Button {
                    viewModel.updateSearchQuery("")
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(AIBTheme.inkMuted)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.leading, 12)
        .padding(.trailing, viewModel.searchQuery.isEmpty ? 12 : 4)
        .frame(minHeight: 44)
        .background(AIBTheme.paperSunken)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(AIBTheme.rule, lineWidth: 1)
        )
    }

    private var swatchFilterStrip: some View {
        FilterPillFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
            swatchPill(
                title: "All",
                swatchColor: nil,
                isSelected: viewModel.selectedColor == nil,
                identifier: "saved.filter.all",
                accessibilityLabel: "Show all highlight colors"
            ) {
                viewModel.selectColor(nil)
            }

            ForEach(HighlightColor.allCases) { color in
                swatchPill(
                    title: color.displayName,
                    swatchColor: AIBTheme.highlightSwatch(for: color),
                    isSelected: viewModel.selectedColor == color,
                    identifier: "saved.filter.\(color.rawValue)",
                    accessibilityLabel: "Filter by \(color.displayName)"
                ) {
                    viewModel.selectColor(color)
                }
            }
        }
    }

    @ViewBuilder
    private func swatchPill(
        title: String,
        swatchColor: Color?,
        isSelected: Bool,
        identifier: String,
        accessibilityLabel: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let swatchColor {
                    Circle()
                        .fill(swatchColor)
                        .frame(width: 10, height: 10)
                }
                Text(title)
                    .font(.caption.weight(isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? AIBTheme.ink : AIBTheme.inkSecondary)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(isSelected ? AIBTheme.paper : AIBTheme.paperSunken)
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .stroke(isSelected ? AIBTheme.primary : AIBTheme.rule, lineWidth: isSelected ? 1.5 : 1)
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityIdentifier(identifier)
    }

    // MARK: - Content Area

    @ViewBuilder
    private var contentArea: some View {
        switch viewModel.segment {
        case .bookmarks:
            if viewModel.bookmarks.isEmpty {
                emptyStateView(
                    icon: "bookmark",
                    title: hasActiveFilters ? "No Matching Bookmarks" : "No Saved Bookmarks Yet",
                    message: hasActiveFilters
                        ? "Try clearing your search to see all saved bookmarks."
                        : "Tap any verse while reading to bookmark it and add a personal note.",
                    showClearFilters: hasActiveFilters
                )
            } else {
                List {
                    ForEach(viewModel.bookmarks) { bookmark in
                        bookmarkRow(bookmark)
                            .listRowBackground(AIBTheme.paper)
                            .listRowSeparatorTint(AIBTheme.rule)
                            .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16))
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    viewModel.deleteBookmark(bookmark)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .scrollDismissesKeyboard(.interactively)
            }

        case .highlights:
            if viewModel.highlights.isEmpty {
                emptyStateView(
                    icon: "highlighter",
                    title: hasActiveFilters ? "No Matching Highlights" : "No Highlights Yet",
                    message: hasActiveFilters
                        ? "Try clearing your search or selecting a different highlight color."
                        : "Tap any verse while reading to highlight it in Amber Gold, Terracotta, Sage, or Indigo.",
                    showClearFilters: hasActiveFilters
                )
            } else {
                List {
                    ForEach(viewModel.highlights) { highlight in
                        highlightRow(highlight)
                            .listRowBackground(AIBTheme.paper)
                            .listRowSeparatorTint(AIBTheme.rule)
                            .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16))
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    viewModel.deleteHighlight(highlight)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .scrollDismissesKeyboard(.interactively)
            }
        }
    }

    // MARK: - Structured List Rows

    @ViewBuilder
    private func bookmarkRow(_ bookmark: AIBBookmark) -> some View {
        let isEditing = viewModel.editingBookmarkID == bookmark.id

        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 8) {
                Button {
                    onOpenVerse(
                        bookmark.editionSlug,
                        bookmark.bookCode,
                        bookmark.chapter,
                        bookmark.verse
                    )
                } label: {
                    HStack(spacing: 8) {
                        Text(viewModel.referenceTitle(
                            bookCode: bookmark.bookCode,
                            bookName: bookmark.bookName,
                            chapter: bookmark.chapter,
                            verse: bookmark.verse
                        ))
                        .font(.headline)
                        .monospacedDigit()
                        .foregroundStyle(AIBTheme.ink)

                        editionBadge(viewModel.editionShortCode(for: bookmark.editionSlug))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("saved.bookmark.row.\(bookmark.bookCode).\(bookmark.chapter).\(bookmark.verse)")

                Button {
                    if isEditing {
                        viewModel.cancelEditingNote()
                    } else {
                        viewModel.beginEditingNote(for: bookmark)
                    }
                } label: {
                    Image(systemName: isEditing ? "xmark" : "pencil")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(AIBTheme.inkSecondary)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isEditing ? "Cancel editing note" : "Edit note")

                Button(role: .destructive) {
                    viewModel.deleteBookmark(bookmark)
                } label: {
                    Image(systemName: "trash")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(AIBTheme.inkSecondary)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Delete bookmark")
            }

            if !bookmark.previewText.isEmpty {
                Button {
                    onOpenVerse(
                        bookmark.editionSlug,
                        bookmark.bookCode,
                        bookmark.chapter,
                        bookmark.verse
                    )
                } label: {
                    Text(bookmark.previewText)
                        .font(.subheadline)
                        .foregroundStyle(AIBTheme.inkSecondary)
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
            }

            if isEditing {
                inlineNoteEditor
            } else if !bookmark.note.isEmpty {
                bookmarkNoteDisplay(bookmark)
            }
        }
    }

    @ViewBuilder
    private func bookmarkNoteDisplay(_ bookmark: AIBBookmark) -> some View {
        let isExpanded = expandedBookmarkNoteIDs.contains(bookmark.id)
        let isLongNote = bookmark.note.count > 260
            || bookmark.note.components(separatedBy: "\n").count > 5

        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 8) {
                Rectangle()
                    .fill(AIBTheme.primary)
                    .frame(width: 3)
                    .clipShape(Capsule())

                Text(bookmark.note)
                    .font(.callout)
                    .foregroundStyle(AIBTheme.ink)
                    .lineLimit(isExpanded ? nil : 6)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            if isLongNote {
                Button {
                    if isExpanded {
                        expandedBookmarkNoteIDs.remove(bookmark.id)
                    } else {
                        expandedBookmarkNoteIDs.insert(bookmark.id)
                    }
                } label: {
                    Text(isExpanded ? "Show less" : "Show more")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AIBTheme.primary)
                        .padding(.leading, 11)
                        .frame(minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isExpanded ? "Show less of note" : "Show full note")
            }
        }
        .padding(.top, 2)
    }

    private var inlineNoteEditor: some View {
        let noteBinding = Binding<String>(
            get: { viewModel.editingNoteText },
            set: { newValue in
                viewModel.editingNoteText = String(newValue.prefix(AIBBookmark.maxNoteLength))
            }
        )

        return VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .topLeading) {
                if viewModel.editingNoteText.isEmpty {
                    Text("Add a personal note...")
                        .font(.callout)
                        .foregroundStyle(AIBTheme.inkMuted)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 14)
                        .allowsHitTesting(false)
                }

                TextEditor(text: noteBinding)
                    .font(.callout)
                    .foregroundStyle(AIBTheme.ink)
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .frame(minHeight: 140, maxHeight: 240)
                    .accessibilityLabel("Bookmark Note")
                    .accessibilityIdentifier("saved.bookmark.noteEditor")
            }
            .background(AIBTheme.paperSunken)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(AIBTheme.rule, lineWidth: 1)
            )

            HStack {
                Text("\(viewModel.editingNoteText.count) / \(AIBBookmark.maxNoteLength)")
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(
                        viewModel.editingNoteText.count >= AIBBookmark.maxNoteLength
                            ? AIBTheme.primary
                            : AIBTheme.inkMuted
                    )
                    .accessibilityIdentifier("saved.bookmark.noteCounter")

                Spacer()

                Button("Cancel") {
                    viewModel.cancelEditingNote()
                }
                .buttonStyle(.plain)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(AIBTheme.inkSecondary)
                .frame(minHeight: 44)
                .padding(.horizontal, 12)

                Button("Save") {
                    viewModel.saveEditedNote()
                }
                .buttonStyle(.plain)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .background(AIBTheme.primary)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
        }
        .padding(.top, 4)
    }

    @ViewBuilder
    private func highlightRow(_ highlight: AIBHighlight) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 8) {
                Button {
                    onOpenVerse(
                        highlight.editionSlug,
                        highlight.bookCode,
                        highlight.chapter,
                        highlight.verse
                    )
                } label: {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(AIBTheme.highlightSwatch(for: highlight.color))
                            .frame(width: 12, height: 12)

                        Text(viewModel.referenceTitle(
                            bookCode: highlight.bookCode,
                            bookName: highlight.bookName,
                            chapter: highlight.chapter,
                            verse: highlight.verse
                        ))
                        .font(.headline)
                        .monospacedDigit()
                        .foregroundStyle(AIBTheme.ink)

                        editionBadge(viewModel.editionShortCode(for: highlight.editionSlug))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("saved.highlight.row.\(highlight.bookCode).\(highlight.chapter).\(highlight.verse)")

                Button(role: .destructive) {
                    viewModel.deleteHighlight(highlight)
                } label: {
                    Image(systemName: "trash")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(AIBTheme.inkSecondary)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Delete highlight")
            }

            if !highlight.previewText.isEmpty {
                Button {
                    onOpenVerse(
                        highlight.editionSlug,
                        highlight.bookCode,
                        highlight.chapter,
                        highlight.verse
                    )
                } label: {
                    Text(highlight.previewText)
                        .font(.subheadline)
                        .foregroundStyle(AIBTheme.ink)
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(AIBTheme.highlightFill(for: highlight.color))
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Subviews

    @ViewBuilder
    private func editionBadge(_ code: String) -> some View {
        Text(code)
            .font(.caption2.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(AIBTheme.inkSecondary)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(AIBTheme.paperSunken)
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .stroke(AIBTheme.rule, lineWidth: 1)
            )
    }

    @ViewBuilder
    private func emptyStateView(
        icon: String,
        title: String,
        message: String,
        showClearFilters: Bool
    ) -> some View {
        VStack(spacing: 12) {
            Spacer()

            Image(systemName: icon)
                .font(.system(size: 32, weight: .regular))
                .foregroundStyle(AIBTheme.inkMuted)
                .accessibilityHidden(true)

            Text(title)
                .font(.headline)
                .foregroundStyle(AIBTheme.ink)

            Text(message)
                .font(.subheadline)
                .foregroundStyle(AIBTheme.inkSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 320)

            if showClearFilters {
                Button("Clear Filters") {
                    viewModel.clearFilters()
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AIBTheme.primary)
                .frame(minHeight: 44)
                .padding(.horizontal, 16)
            }

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 24)
    }

    @ViewBuilder
    private func undoToastBanner(for deleted: DeletedAnnotation) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "arrow.uturn.backward.circle.fill")
                .foregroundStyle(AIBTheme.accentGold)
                .accessibilityHidden(true)

            Text(deleted.bannerMessage)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(AIBTheme.ink)

            Spacer(minLength: 8)

            Button("Undo") {
                viewModel.undoLastDelete()
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(AIBTheme.primary)
            .frame(minWidth: 44, minHeight: 44)
            .accessibilityIdentifier("saved.undo.button")

            Button {
                viewModel.dismissUndoToast()
            } label: {
                Image(systemName: "xmark")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AIBTheme.inkMuted)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss undo notice")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 4)
        .background(AIBTheme.paperElevated)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(AIBTheme.rule, lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.08), radius: 8, x: 0, y: 2)
        .padding(.horizontal, 16)
        .padding(.bottom, 10)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("saved.undo.banner")
    }

    // MARK: - Helpers

    private var activeCountText: String {
        switch viewModel.segment {
        case .bookmarks:
            "\(viewModel.bookmarks.count) saved"
        case .highlights:
            "\(viewModel.highlights.count) highlighted"
        }
    }

    private var searchPlaceholder: String {
        switch viewModel.segment {
        case .bookmarks:
            "Search bookmarks, verses, or notes"
        case .highlights:
            "Search highlighted verses"
        }
    }

    private var hasActiveFilters: Bool {
        let trimmed = viewModel.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return true }
        return viewModel.segment == .highlights && viewModel.selectedColor != nil
    }
}

/// Wrapping flow layout so swatch filter pills wrap cleanly without horizontal scrolling.
private struct FilterPillFlowLayout: Layout {
    let horizontalSpacing: CGFloat
    let verticalSpacing: CGFloat

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var rowHeight: CGFloat = 0
        var maxUsedWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > 0 && currentX + size.width > maxWidth {
                currentX = 0
                currentY += rowHeight + verticalSpacing
                rowHeight = 0
            }
            maxUsedWidth = max(maxUsedWidth, currentX + size.width)
            currentX += size.width + horizontalSpacing
            rowHeight = max(rowHeight, size.height)
        }

        return CGSize(
            width: proposal.width ?? maxUsedWidth,
            height: currentY + rowHeight
        )
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) {
        var currentX = bounds.minX
        var currentY = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > bounds.minX && currentX + size.width > bounds.maxX {
                currentX = bounds.minX
                currentY += rowHeight + verticalSpacing
                rowHeight = 0
            }
            subview.place(
                at: CGPoint(x: currentX, y: currentY),
                proposal: ProposedViewSize(size)
            )
            currentX += size.width + horizontalSpacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
