import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

public struct ReaderScreen: View {
    @Bindable private var viewModel: ReaderViewModel
    private let onVerseTapped: (AIBVerse) -> Void
    private let annotationRefreshTrigger: Int
    private let onAnnotationsChanged: (() -> Void)?
    private let onReplayOnboarding: (() -> Void)?

    @State private var isBookPickerPresented = false
    @State private var isEditionPickerPresented = false
    @State private var isTypographySheetPresented = false
    @State private var isMultiSelectArmed = false
    @State private var didCopyMultiSelect = false
    @State private var copyFeedbackTask: Task<Void, Never>?
    @State private var pendingReplayOnboarding = false

    public init(
        viewModel: ReaderViewModel,
        onVerseTapped: @escaping (AIBVerse) -> Void = { _ in },
        annotationRefreshTrigger: Int = 0,
        onAnnotationsChanged: (() -> Void)? = nil,
        onReplayOnboarding: (() -> Void)? = nil
    ) {
        self.viewModel = viewModel
        self.onVerseTapped = onVerseTapped
        self.annotationRefreshTrigger = annotationRefreshTrigger
        self.onAnnotationsChanged = onAnnotationsChanged
        self.onReplayOnboarding = onReplayOnboarding
    }

    private var isInMultiSelectMode: Bool {
        viewModel.isMultiSelectMode || isMultiSelectArmed
    }

    private var scriptureLineSpacing: CGFloat {
        max(0, 19.0 * viewModel.fontScale * (viewModel.lineSpacingMultiplier - 1.0))
    }

    public func reloadAnnotations() {
        viewModel.refreshAnnotations()
    }

    private var activeBookName: String {
        viewModel.currentPayload?.book.name ?? "Scripture"
    }

    private var activeChapterNumber: Int {
        viewModel.currentPayload?.chapter ?? 1
    }

    private var activeEditionShortCode: String {
        viewModel.currentEdition?.shortCode ?? "AIBM"
    }

    private var activeEditionDisplayName: String {
        viewModel.currentEdition?.displayName ?? "Clear Modern"
    }

    public var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                fixedTopBar
                Divider().overlay(AIBTheme.rule)

                if let planContext = viewModel.activePlanContext {
                    activePlanBanner(planContext: planContext)
                    Divider().overlay(AIBTheme.rule)
                }

                if let searchContext = viewModel.searchArrivalContext,
                   let hit = searchContext.currentHit,
                   hit.bookCode == viewModel.currentPayload?.book.code,
                   hit.chapter == viewModel.currentPayload?.chapter {
                    searchArrivalBanner(context: searchContext, hit: hit)
                    Divider().overlay(AIBTheme.rule)
                }

                readingScrollPane
            }
            .background(AIBTheme.paper.ignoresSafeArea())
            .safeAreaInset(edge: .bottom) {
                if let activeTextSel = viewModel.textSelection, !activeTextSel.isEmpty {
                    textSelectionActionBar
                        .padding(.horizontal, 12)
                        .padding(.bottom, 8)
                } else if !viewModel.selectedVerseNumbers.isEmpty {
                    multiSelectActionBar
                        .padding(.horizontal, 12)
                        .padding(.bottom, 8)
                }
            }
            #if os(iOS)
            .toolbar(.hidden, for: .navigationBar)
            #endif
        }
        .onChange(of: annotationRefreshTrigger) { _, _ in
            viewModel.refreshAnnotations()
        }
        .onChange(of: viewModel.currentPayload?.book.code) { _, _ in
            isMultiSelectArmed = false
        }
        .onChange(of: viewModel.currentPayload?.chapter) { _, _ in
            isMultiSelectArmed = false
        }
        .onChange(of: viewModel.currentEdition?.slug) { _, _ in
            isMultiSelectArmed = false
        }
        .onChange(of: viewModel.selectedVerseNumbers.isEmpty) { _, isEmpty in
            if isEmpty && viewModel.textSelection == nil {
                copyFeedbackTask?.cancel()
                didCopyMultiSelect = false
            }
        }
        .onChange(of: viewModel.textSelection) { _, newSel in
            if newSel == nil && viewModel.selectedVerseNumbers.isEmpty {
                copyFeedbackTask?.cancel()
                didCopyMultiSelect = false
            }
        }
        .sheet(isPresented: $isBookPickerPresented) {
            BookChapterPickerSheet(
                books: viewModel.books,
                currentBookCode: viewModel.currentPayload?.book.code ?? ReaderPreferences.defaultBookCode,
                currentChapter: activeChapterNumber,
                editionShortCode: activeEditionShortCode,
                onSelect: { bookCode, chapter in
                    viewModel.openLocation(bookCode: bookCode, chapter: chapter)
                }
            )
        }
        .sheet(isPresented: $isEditionPickerPresented) {
            EditionPickerSheet(
                editions: viewModel.editions,
                currentEditionSlug: viewModel.currentEdition?.slug ?? ReaderPreferences.defaultEditionSlug,
                bookCoverage: viewModel.editionBookCoverage,
                onSelect: { slug in
                    viewModel.selectEdition(slug: slug)
                }
            )
        }
        .sheet(
            isPresented: $isTypographySheetPresented,
            onDismiss: {
                if pendingReplayOnboarding {
                    pendingReplayOnboarding = false
                    onReplayOnboarding?()
                }
            }
        ) {
            ReaderTypographySheet(
                viewModel: viewModel,
                onReplayOnboarding: onReplayOnboarding == nil ? nil : {
                    pendingReplayOnboarding = true
                }
            )
        }
    }

    // MARK: - Fixed Top Bar

    private var fixedTopBar: some View {
        VStack(spacing: 2) {
            HStack(spacing: 8) {
                Button {
                    isBookPickerPresented = true
                } label: {
                    HStack(spacing: 6) {
                        Text("\(activeBookName) \(activeChapterNumber)")
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(AIBTheme.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.78)

                        Image(systemName: "chevron.down")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(AIBTheme.inkSecondary)
                    }
                    .padding(.horizontal, 14)
                    .frame(minHeight: 44)
                    .background(AIBTheme.paperElevated, in: Capsule())
                    .overlay(
                        Capsule().stroke(AIBTheme.rule, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Select Book and Chapter, \(activeBookName) \(activeChapterNumber)")
                .accessibilityIdentifier("reader.bookChapterButton")

                Spacer(minLength: 8)

                Button {
                    isEditionPickerPresented = true
                } label: {
                    HStack(spacing: 5) {
                        Text(activeEditionShortCode)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(AIBTheme.primary)
                            .lineLimit(1)

                        Image(systemName: "chevron.down")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(AIBTheme.primary)
                    }
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .background(AIBTheme.paperElevated, in: Capsule())
                    .overlay(
                        Capsule().stroke(AIBTheme.accentGold.opacity(0.65), lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Select Edition, \(activeEditionShortCode) \(activeEditionDisplayName)")
                .accessibilityIdentifier("reader.editionButton")
            }
            .padding(.horizontal, 12)
            .padding(.top, 6)

            HStack(spacing: 4) {
                Button {
                    viewModel.goPreviousChapter()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.body.weight(.medium))
                        .foregroundStyle(viewModel.canGoPrevious ? AIBTheme.ink : AIBTheme.inkMuted.opacity(0.45))
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!viewModel.canGoPrevious)
                .accessibilityLabel("Previous Chapter")
                .accessibilityIdentifier("reader.prevChapterButton")

                Button {
                    viewModel.goNextChapter()
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.body.weight(.medium))
                        .foregroundStyle(viewModel.canGoNext ? AIBTheme.ink : AIBTheme.inkMuted.opacity(0.45))
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!viewModel.canGoNext)
                .accessibilityLabel("Next Chapter")
                .accessibilityIdentifier("reader.nextChapterButton")

                Spacer(minLength: 8)

                if let payload = viewModel.currentPayload, !payload.verses.isEmpty {
                    Text("\(payload.verses.count) verses")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(AIBTheme.inkMuted)
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                Button {
                    if isInMultiSelectMode {
                        isMultiSelectArmed = false
                        viewModel.clearVerseSelection()
                    } else {
                        isMultiSelectArmed = true
                    }
                } label: {
                    Image(systemName: isInMultiSelectMode ? "checkmark.circle.fill" : "checkmark.circle")
                        .font(.body.weight(.medium))
                        .foregroundStyle(isInMultiSelectMode ? AIBTheme.primary : AIBTheme.ink)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isInMultiSelectMode ? "Exit Verse Selection" : "Select Verses")
                .accessibilityValue(isInMultiSelectMode ? "Active" : "Inactive")
                .accessibilityIdentifier("reader.multiSelectButton")

                Button {
                    viewModel.toggleFlowingMode()
                } label: {
                    Image(systemName: viewModel.isFlowingParagraphMode ? "list.number" : "paragraphsign")
                        .font(.body.weight(.medium))
                        .foregroundStyle(AIBTheme.ink)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Toggle Paragraph or Verse Layout")
                .accessibilityIdentifier("reader.layoutToggleButton")

                Button {
                    isTypographySheetPresented = true
                } label: {
                    Image(systemName: "textformat.size")
                        .font(.body.weight(.medium))
                        .foregroundStyle(AIBTheme.ink)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Reading Settings")
                .accessibilityIdentifier("reader.typographyButton")
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 2)
        }
        .background(AIBTheme.paper)
    }

    // MARK: - Active Plan Banner

    private func activePlanBanner(planContext: (planId: String, dayNumber: Int)) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(viewModel.activePlanTitle ?? "Reading Plan")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AIBTheme.primary)
                    .lineLimit(1)

                Text("Day \(planContext.dayNumber) \u{00B7} \(activeBookName) \(activeChapterNumber)")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(AIBTheme.ink)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            if viewModel.isActivePlanChapterCompleted {
                Label("Completed", systemImage: "checkmark.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AIBTheme.highlightSwatch(for: .sage))
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("reader.planCompletedBadge")
            } else {
                Button {
                    viewModel.markPlanChapterComplete()
                } label: {
                    Text("Mark Complete")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 44)
                        .background(AIBTheme.primary, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("reader.markPlanCompleteButton")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .background(AIBTheme.paperSunken)
    }

    // MARK: - Search Arrival Guidance Strip

    private func searchArrivalBanner(context: AIBSearchArrivalContext, hit: AIBSearchHit) -> some View {
        HStack(spacing: 8) {
            Button {
                viewModel.recenterSearchArrival()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AIBTheme.primary)

                    VStack(alignment: .leading, spacing: 1) {
                        let countSuffix = context.hits.count > 1
                            ? " \u{00B7} \(context.currentIndex + 1) of \(context.hits.count)"
                            : ""
                        Text("\"\(context.query)\"\(countSuffix)")
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .foregroundStyle(AIBTheme.primary)
                            .lineLimit(1)

                        Text("\(hit.bookName) \(hit.chapter):\(hit.verse)")
                            .font(.subheadline.weight(.semibold).monospacedDigit())
                            .foregroundStyle(AIBTheme.ink)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Jump to \(hit.bookName) \(hit.chapter):\(hit.verse) for search \(context.query)")
            .accessibilityIdentifier("reader.searchArrival.recenterButton")

            if context.hits.count > 1 {
                Button {
                    viewModel.goPreviousSearchHit()
                } label: {
                    Image(systemName: "chevron.up")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(context.canGoPreviousHit ? AIBTheme.ink : AIBTheme.inkMuted.opacity(0.4))
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!context.canGoPreviousHit)
                .accessibilityLabel("Previous Search Match")
                .accessibilityIdentifier("reader.searchArrival.prevHitButton")

                Button {
                    viewModel.goNextSearchHit()
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(context.canGoNextHit ? AIBTheme.ink : AIBTheme.inkMuted.opacity(0.4))
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!context.canGoNextHit)
                .accessibilityLabel("Next Search Match")
                .accessibilityIdentifier("reader.searchArrival.nextHitButton")
            }

            Button {
                viewModel.dismissSearchArrival()
            } label: {
                Image(systemName: "xmark")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AIBTheme.inkSecondary)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss Search Guidance")
            .accessibilityIdentifier("reader.searchArrival.dismissButton")
        }
        .padding(.leading, 14)
        .padding(.trailing, 6)
        .padding(.vertical, 4)
        .background(AIBTheme.paperSunken)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("reader.searchArrivalBanner")
    }

    // MARK: - Reading Scroll Pane

    private var readingScrollPane: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 0) {
                    Color.clear
                        .frame(height: 1)
                        .id("reader.top")

                    if viewModel.isUnavailableInPreviewEdition {
                        unavailablePreviewCard
                            .padding(.horizontal, 20)
                            .padding(.top, 28)
                    } else if let payload = viewModel.currentPayload {
                        #if canImport(UIKit)
                        if isInMultiSelectMode {
                            LazyVStack(
                                alignment: .leading,
                                spacing: viewModel.isFlowingParagraphMode ? 2 : 6
                            ) {
                                ForEach(payload.verses) { verse in
                                    verseRow(verse, footnotes: payload.footnotes)
                                        .id(Self.verseRowIdentity(
                                            editionSlug: payload.editionSlug,
                                            bookCode: payload.book.code,
                                            chapter: payload.chapter,
                                            verse: verse.verse
                                        ))
                                }
                            }
                            .padding(.horizontal, 14)
                            .padding(.top, 12)
                        } else {
                            AIBSelectableChapterTextView(
                                payload: payload,
                                fontScale: viewModel.fontScale,
                                lineSpacingMultiplier: viewModel.lineSpacingMultiplier,
                                isFlowingMode: viewModel.isFlowingParagraphMode,
                                showVerseNumbers: viewModel.showVerseNumbers,
                                bookmarksByVerse: viewModel.chapterBookmarks,
                                highlightSpansByVerse: viewModel.chapterHighlightSpans,
                                activeTextSelection: viewModel.textSelection,
                                focusedVerse: viewModel.focusedVerseNumber,
                                focusedSearchTerms: viewModel.activeFocusedSearchTerms,
                                scrollToVerse: viewModel.focusedVerseNumber,
                                scrollToVerseTrigger: viewModel.scrollToVerseTrigger,
                                onTextSelectionChanged: { selection in
                                    viewModel.setTextSelection(selection)
                                }
                            )
                            .padding(.top, 4)
                        }
                        #else
                        LazyVStack(
                            alignment: .leading,
                            spacing: viewModel.isFlowingParagraphMode ? 2 : 6
                        ) {
                            ForEach(payload.verses) { verse in
                                verseRow(verse, footnotes: payload.footnotes)
                                    .id(Self.verseRowIdentity(
                                        editionSlug: payload.editionSlug,
                                        bookCode: payload.book.code,
                                        chapter: payload.chapter,
                                        verse: verse.verse
                                    ))
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.top, 12)
                        #endif

                        if !payload.footnotes.isEmpty {
                            manuscriptFootnotesBlock(payload.footnotes)
                                .padding(.horizontal, 20)
                                .padding(.top, 24)
                        }

                        chapterFooterNavigation(payload)
                            .padding(.horizontal, 20)
                            .padding(.top, 28)
                            .padding(.bottom, 40)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                #if canImport(UIKit)
                .background(
                    AIBChapterSwipeScrollAttachment(
                        isEnabled: !isInMultiSelectMode
                            && viewModel.textSelection == nil
                            && !viewModel.isUnavailableInPreviewEdition,
                        canGoPrevious: viewModel.canGoPrevious,
                        canGoNext: viewModel.canGoNext,
                        onSwipePrevious: {
                            withAnimation(.easeOut(duration: 0.18)) {
                                viewModel.goPreviousChapter()
                            }
                        },
                        onSwipeNext: {
                            withAnimation(.easeOut(duration: 0.18)) {
                                viewModel.goNextChapter()
                            }
                        }
                    )
                    .frame(width: 0, height: 0)
                )
                #endif
            }
            .onAppear {
                scrollToTargetIfNeeded(using: proxy)
            }
            .onChange(of: viewModel.scrollToVerseTrigger) { _, _ in
                Task { @MainActor in
                    await Task.yield()
                    scrollToTargetIfNeeded(using: proxy)
                }
            }
            .onChange(of: viewModel.currentPayload?.book.code) { _, _ in
                if viewModel.focusedVerseNumber == nil {
                    proxy.scrollTo("reader.top", anchor: .top)
                }
            }
            .onChange(of: viewModel.currentPayload?.chapter) { _, _ in
                if viewModel.focusedVerseNumber == nil {
                    proxy.scrollTo("reader.top", anchor: .top)
                }
            }
        }
    }

    static func verseRowIdentity(
        editionSlug: String,
        bookCode: String,
        chapter: Int,
        verse: Int
    ) -> String {
        "\(editionSlug)-\(bookCode)-\(chapter)-\(verse)"
    }

    private func scrollToTargetIfNeeded(using proxy: ScrollViewProxy) {
        guard let payload = viewModel.currentPayload,
              let target = viewModel.focusedVerseNumber else { return }
        let targetID = Self.verseRowIdentity(
            editionSlug: payload.editionSlug,
            bookCode: payload.book.code,
            chapter: payload.chapter,
            verse: target
        )
        withAnimation(.easeInOut(duration: 0.25)) {
            proxy.scrollTo(targetID, anchor: .center)
        }
    }

    private func verseRow(_ verse: AIBVerse, footnotes: [AIBBracketFootnote]) -> some View {
        let highlight = viewModel.chapterHighlights[verse.verse]
        let isBookmarked = viewModel.chapterBookmarks[verse.verse] != nil
        let isMultiSelected = viewModel.selectedVerseNumbers.contains(verse.verse)
        let isSingleSelected = !isInMultiSelectMode && viewModel.selectedVerseNumber == verse.verse
        let hasFootnoteMarker = footnotes.contains { $0.verseStart == verse.verse }

        let backgroundColor: Color = if isMultiSelected {
            AIBTheme.primary.opacity(0.14)
        } else if let highlight {
            AIBTheme.highlightFill(for: highlight.color)
        } else if isSingleSelected {
            AIBTheme.primary.opacity(0.08)
        } else {
            Color.clear
        }

        let borderColor: Color = if isMultiSelected {
            AIBTheme.primary
        } else if isSingleSelected {
            AIBTheme.primary.opacity(0.45)
        } else {
            Color.clear
        }

        let isParagraphBreak = viewModel.isFlowingParagraphMode && (verse.verse % 4 == 0)

        return HStack(alignment: .top, spacing: 8) {
            if isInMultiSelectMode {
                Image(systemName: isMultiSelected ? "checkmark.circle.fill" : "circle")
                    .font(.body)
                    .foregroundStyle(isMultiSelected ? AIBTheme.primary : AIBTheme.inkMuted)
                    .padding(.top, 3)
            }

            verseContentText(
                verse: verse,
                isBookmarked: isBookmarked,
                hasFootnoteMarker: hasFootnoteMarker
            )
            .lineSpacing(scriptureLineSpacing)
            .frame(maxWidth: .infinity, alignment: .leading)
            .multilineTextAlignment(.leading)

            if isBookmarked {
                Image(systemName: "bookmark.fill")
                    .font(.caption2)
                    .foregroundStyle(AIBTheme.primary)
                    .padding(.top, 4)
                    .accessibilityLabel("Bookmarked")
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, viewModel.isFlowingParagraphMode ? 3 : 7)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(backgroundColor)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(borderColor, lineWidth: isMultiSelected ? 1.5 : 1)
        )
        .padding(.bottom, isParagraphBreak ? 10 : 0)
        .contentShape(Rectangle())
        .onTapGesture {
            if isInMultiSelectMode {
                viewModel.toggleVerseSelection(verse.verse)
                if !viewModel.isMultiSelectMode {
                    isMultiSelectArmed = false
                }
            } else {
                viewModel.selectedVerseNumber = verse.verse
                onVerseTapped(verse)
            }
        }
        .onLongPressGesture(minimumDuration: 0.45) {
            isMultiSelectArmed = true
            viewModel.toggleVerseSelection(verse.verse)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityValue(isMultiSelected ? "Selected" : "")
        .accessibilityIdentifier("reader.verse.\(verse.verse)")
    }

    private func verseContentText(
        verse: AIBVerse,
        isBookmarked: Bool,
        hasFootnoteMarker: Bool
    ) -> Text {
        let bodyText = Text(verse.text)
            .font(AIBTheme.scriptureFont(scale: viewModel.fontScale))
            .foregroundStyle(AIBTheme.ink)

        let combinedBody: Text
        if viewModel.showVerseNumbers {
            let numberText = Text("\(verse.verse) ")
                .font(AIBTheme.verseNumberFont(scale: viewModel.fontScale))
                .foregroundStyle(isBookmarked ? AIBTheme.primary : AIBTheme.inkMuted)
                .baselineOffset(4)
            combinedBody = numberText + bodyText
        } else {
            combinedBody = bodyText
        }

        if hasFootnoteMarker {
            let marker = Text(" *")
                .font(AIBTheme.verseNumberFont(scale: viewModel.fontScale))
                .foregroundStyle(AIBTheme.primary)
                .baselineOffset(4)
            return combinedBody + marker
        }

        return combinedBody
    }

    // MARK: - Word / Multi-Verse Drag Text Selection Action Bar

    private var textSelectionActionBar: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                Text(viewModel.selectedTextRangeLabel() ?? "Selected")
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(AIBTheme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)

                Spacer(minLength: 4)

                if let anchorVerse = viewModel.selectedTextAnchorVerse() {
                    let isBookmarked = viewModel.chapterBookmarks[anchorVerse.verse] != nil
                    Button {
                        viewModel.clearTextSelection()
                        viewModel.selectedVerseNumber = anchorVerse.verse
                        onVerseTapped(anchorVerse)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: isBookmarked ? "bookmark.fill" : "bookmark")
                            Text("Bookmark")
                                .lineLimit(1)
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(isBookmarked ? AIBTheme.primary : AIBTheme.ink)
                        .padding(.horizontal, 10)
                        .frame(minWidth: 44, minHeight: 44)
                        .background(AIBTheme.paperSunken, in: Capsule())
                        .overlay(
                            Capsule().stroke(isBookmarked ? AIBTheme.primary : AIBTheme.rule, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                    .fixedSize(horizontal: true, vertical: false)
                    .accessibilityLabel("Bookmark and Note")
                    .accessibilityIdentifier("reader.textSelect.bookmarkButton")
                }

                Button {
                    let formatted = viewModel.formattedSelectedTextCopyText()
                    if !formatted.isEmpty {
                        copyToPasteboard(formatted)
                        didCopyMultiSelect = true
                        copyFeedbackTask?.cancel()
                        copyFeedbackTask = Task { @MainActor in
                            try? await Task.sleep(for: .seconds(1.5))
                            if !Task.isCancelled {
                                didCopyMultiSelect = false
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: didCopyMultiSelect ? "checkmark.circle.fill" : "doc.on.doc")
                        Text(didCopyMultiSelect ? "Copied" : "Copy")
                            .lineLimit(1)
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(didCopyMultiSelect ? AIBTheme.primary : AIBTheme.ink)
                    .padding(.horizontal, 10)
                    .frame(minWidth: 44, minHeight: 44)
                    .background(AIBTheme.paperSunken, in: Capsule())
                    .overlay(
                        Capsule().stroke(didCopyMultiSelect ? AIBTheme.primary : AIBTheme.rule, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityIdentifier("reader.textSelect.copyButton")

                Button {
                    viewModel.clearTextSelection()
                } label: {
                    Image(systemName: "xmark")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AIBTheme.inkSecondary)
                        .frame(minWidth: 44, minHeight: 44)
                        .background(AIBTheme.paperSunken, in: Circle())
                        .overlay(
                            Circle().stroke(AIBTheme.rule, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Done")
                .accessibilityIdentifier("reader.textSelect.doneButton")
            }

            HStack(spacing: 8) {
                ForEach(HighlightColor.allCases) { color in
                    Button {
                        Task {
                            await viewModel.applyHighlightToTextSelection(color)
                            onAnnotationsChanged?()
                        }
                    } label: {
                        Circle()
                            .fill(AIBTheme.highlightSwatch(for: color))
                            .frame(width: 28, height: 28)
                            .overlay(
                                Circle().stroke(AIBTheme.ink.opacity(0.2), lineWidth: 1)
                            )
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Highlight \(color.displayName)")
                    .accessibilityIdentifier("reader.textSelect.highlight.\(color.rawValue)")
                }

                Spacer(minLength: 4)

                Button {
                    Task {
                        await viewModel.applyHighlightToTextSelection(nil)
                        onAnnotationsChanged?()
                    }
                } label: {
                    Image(systemName: "eraser")
                        .font(.body.weight(.medium))
                        .foregroundStyle(AIBTheme.inkSecondary)
                        .frame(minWidth: 44, minHeight: 44)
                        .background(AIBTheme.paperSunken, in: Circle())
                        .overlay(
                            Circle().stroke(AIBTheme.rule, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear Highlight")
                .accessibilityIdentifier("reader.textSelect.clearHighlight")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: 520)
        .background(AIBTheme.paperElevated, in: RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(AIBTheme.rule, lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.12), radius: 10, x: 0, y: 4)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("reader.textSelectBar")
    }

    // MARK: - Multi-Verse Floating Action Bar

    private var multiSelectActionBar: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                Text("\(viewModel.selectedVerseNumbers.count) selected")
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(AIBTheme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)

                Spacer(minLength: 4)

                if let firstVerseNum = viewModel.selectedVerseNumbers.min(),
                   let anchorVerse = viewModel.currentPayload?.verses.first(where: { $0.verse == firstVerseNum }) {
                    let isBookmarked = viewModel.chapterBookmarks[anchorVerse.verse] != nil
                    Button {
                        isMultiSelectArmed = false
                        viewModel.clearVerseSelection()
                        viewModel.selectedVerseNumber = anchorVerse.verse
                        onVerseTapped(anchorVerse)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: isBookmarked ? "bookmark.fill" : "bookmark")
                            Text("Bookmark")
                                .lineLimit(1)
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(isBookmarked ? AIBTheme.primary : AIBTheme.ink)
                        .padding(.horizontal, 10)
                        .frame(minWidth: 44, minHeight: 44)
                        .background(AIBTheme.paperSunken, in: Capsule())
                        .overlay(
                            Capsule().stroke(isBookmarked ? AIBTheme.primary : AIBTheme.rule, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                    .fixedSize(horizontal: true, vertical: false)
                    .accessibilityLabel("Bookmark and Note")
                    .accessibilityIdentifier("reader.multiSelect.bookmarkButton")
                }

                Button {
                    let formatted = viewModel.formattedMultiVerseCopyText()
                    if !formatted.isEmpty {
                        copyToPasteboard(formatted)
                        didCopyMultiSelect = true
                        copyFeedbackTask?.cancel()
                        copyFeedbackTask = Task { @MainActor in
                            try? await Task.sleep(for: .seconds(1.5))
                            if !Task.isCancelled {
                                didCopyMultiSelect = false
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: didCopyMultiSelect ? "checkmark.circle.fill" : "doc.on.doc")
                        Text(didCopyMultiSelect ? "Copied" : "Copy")
                            .lineLimit(1)
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(didCopyMultiSelect ? AIBTheme.primary : AIBTheme.ink)
                    .padding(.horizontal, 10)
                    .frame(minWidth: 44, minHeight: 44)
                    .background(AIBTheme.paperSunken, in: Capsule())
                    .overlay(
                        Capsule().stroke(didCopyMultiSelect ? AIBTheme.primary : AIBTheme.rule, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityIdentifier("reader.multiSelect.copyButton")

                Button {
                    isMultiSelectArmed = false
                    viewModel.clearVerseSelection()
                } label: {
                    Image(systemName: "xmark")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AIBTheme.inkSecondary)
                        .frame(minWidth: 44, minHeight: 44)
                        .background(AIBTheme.paperSunken, in: Circle())
                        .overlay(
                            Circle().stroke(AIBTheme.rule, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Done")
                .accessibilityIdentifier("reader.multiSelect.doneButton")
            }

            HStack(spacing: 8) {
                ForEach(HighlightColor.allCases) { color in
                    Button {
                        Task {
                            await viewModel.applyHighlightToSelectedVerses(color)
                            isMultiSelectArmed = false
                            onAnnotationsChanged?()
                        }
                    } label: {
                        Circle()
                            .fill(AIBTheme.highlightSwatch(for: color))
                            .frame(width: 28, height: 28)
                            .overlay(
                                Circle().stroke(AIBTheme.ink.opacity(0.2), lineWidth: 1)
                            )
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Highlight \(color.displayName)")
                    .accessibilityIdentifier("reader.multiSelect.highlight.\(color.rawValue)")
                }

                Spacer(minLength: 4)

                Button {
                    Task {
                        await viewModel.applyHighlightToSelectedVerses(nil)
                        isMultiSelectArmed = false
                        onAnnotationsChanged?()
                    }
                } label: {
                    Image(systemName: "eraser")
                        .font(.body.weight(.medium))
                        .foregroundStyle(AIBTheme.inkSecondary)
                        .frame(minWidth: 44, minHeight: 44)
                        .background(AIBTheme.paperSunken, in: Circle())
                        .overlay(
                            Circle().stroke(AIBTheme.rule, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear Highlight")
                .accessibilityIdentifier("reader.multiSelect.clearHighlight")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: 520)
        .background(AIBTheme.paperElevated, in: RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(AIBTheme.rule, lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.12), radius: 10, x: 0, y: 4)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("reader.multiSelectBar")
    }

    private func copyToPasteboard(_ text: String) {
        #if canImport(UIKit)
        UIPasteboard.general.string = text
        #elseif canImport(AppKit)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #endif
    }

    private func manuscriptFootnotesBlock(_ footnotes: [AIBBracketFootnote]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Manuscript Note")
                .font(.caption.weight(.semibold))
                .foregroundStyle(AIBTheme.inkSecondary)
                .textCase(.uppercase)

            ForEach(footnotes) { footnote in
                let rangeLabel = footnote.verseStart == footnote.verseEnd
                    ? "Verse \(footnote.verseStart)"
                    : "Verses \(footnote.verseStart)\u{2013}\(footnote.verseEnd)"

                HStack(alignment: .top, spacing: 6) {
                    Text("*")
                        .font(AIBTheme.footnoteFont(scale: viewModel.fontScale).weight(.bold))
                        .foregroundStyle(AIBTheme.primary)

                    Text("\(rangeLabel): \(footnote.footnoteText)")
                        .font(AIBTheme.footnoteFont(scale: viewModel.fontScale))
                        .foregroundStyle(AIBTheme.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AIBTheme.paperSunken, in: RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(AIBTheme.rule, lineWidth: 1)
        )
        .accessibilityIdentifier("reader.manuscriptFootnotes")
    }

    private func chapterFooterNavigation(_ payload: AIBChapterPayload) -> some View {
        HStack(spacing: 12) {
            if let prev = payload.previousChapter {
                Button {
                    viewModel.goPreviousChapter()
                } label: {
                    Label("\(prev.bookCode) \(prev.chapter)", systemImage: "chevron.left")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(AIBTheme.inkSecondary)
                        .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
            }

            Spacer()

            if let next = payload.nextChapter {
                Button {
                    viewModel.goNextChapter()
                } label: {
                    HStack(spacing: 4) {
                        Text("\(next.bookCode) \(next.chapter)")
                        Image(systemName: "chevron.right")
                    }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(AIBTheme.inkSecondary)
                    .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, 12)
        .overlay(alignment: .top) {
            Divider().overlay(AIBTheme.rule)
        }
    }

    private static let comparativeSamplePassages: [(label: String, bookCode: String, chapter: Int)] = [
        ("John 1", "JHN", 1),
        ("John 3", "JHN", 3),
        ("Psalm 23", "PSA", 23),
        ("Romans 8", "ROM", 8),
        ("Galatians 5", "GAL", 5),
        ("Philippians 2", "PHP", 2),
        ("Philemon 1", "PHM", 1),
    ]

    private var unavailablePreviewCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "books.vertical")
                    .font(.title2)
                    .foregroundStyle(AIBTheme.primary)

                Text("Comparative Study Sampler (\(activeEditionShortCode))")
                    .font(.headline)
                    .foregroundStyle(AIBTheme.ink)
            }

            Text("\(activeEditionDisplayName) provides 12 curated reference chapters across six books so you can compare how different translation axioms render the same Greek and Hebrew manuscripts. Open a comparative chapter in \(activeEditionShortCode) below, or return to the complete 66-book Main Bible (AIBM) to read \(activeBookName) \(activeChapterNumber).")
                .font(.subheadline)
                .foregroundStyle(AIBTheme.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 112, maximum: 160), spacing: 8)],
                alignment: .leading,
                spacing: 8
            ) {
                ForEach(Self.comparativeSamplePassages, id: \.label) { sample in
                    Button {
                        viewModel.openLocation(bookCode: sample.bookCode, chapter: sample.chapter)
                    } label: {
                        Text(sample.label)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AIBTheme.ink)
                            .frame(maxWidth: .infinity, minHeight: 38)
                            .background(AIBTheme.paperSunken, in: RoundedRectangle(cornerRadius: 8))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(AIBTheme.rule, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("reader.samplePassage.\(sample.bookCode).\(sample.chapter)")
                }
            }

            Button {
                viewModel.switchToMainEdition()
            } label: {
                Text("Switch to AIBM (Complete 66-Book Bible)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.white)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(AIBTheme.primary, in: RoundedRectangle(cornerRadius: 10))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("reader.switchToMainEditionButton")
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AIBTheme.paperElevated, in: RoundedRectangle(cornerRadius: 14))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(AIBTheme.rule, lineWidth: 1)
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("reader.unavailablePreviewCard")
    }
}

#if canImport(UIKit)
/// Attaches a horizontal-only UIPanGestureRecognizer to the enclosing reading UIScrollView
/// so swiping left/right navigates chapters without conflicting with vertical scrolling
/// or long-press drag text selection/highlighting.
private struct AIBChapterSwipeScrollAttachment: UIViewRepresentable {
    let isEnabled: Bool
    let canGoPrevious: Bool
    let canGoNext: Bool
    let onSwipePrevious: () -> Void
    let onSwipeNext: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> ProbeView {
        let view = ProbeView()
        view.backgroundColor = .clear
        view.isUserInteractionEnabled = false
        view.coordinator = context.coordinator
        syncCoordinator(context.coordinator)
        return view
    }

    func updateUIView(_ uiView: ProbeView, context: Context) {
        syncCoordinator(context.coordinator)
        uiView.attachIfNeeded()
    }

    private func syncCoordinator(_ coordinator: Coordinator) {
        coordinator.isEnabled = isEnabled
        coordinator.canGoPrevious = canGoPrevious
        coordinator.canGoNext = canGoNext
        coordinator.onSwipePrevious = onSwipePrevious
        coordinator.onSwipeNext = onSwipeNext
    }

    final class ProbeView: UIView {
        weak var coordinator: Coordinator?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            attachIfNeeded()
        }

        func attachIfNeeded() {
            guard window != nil, let coordinator else { return }
            var ancestor: UIView? = superview
            while let current = ancestor {
                if let scrollView = current as? UIScrollView, scrollView.isScrollEnabled {
                    coordinator.attach(to: scrollView)
                    break
                }
                ancestor = current.superview
            }
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var isEnabled: Bool = true
        var canGoPrevious: Bool = false
        var canGoNext: Bool = false
        var onSwipePrevious: () -> Void = {}
        var onSwipeNext: () -> Void = {}

        private weak var attachedScrollView: UIScrollView?
        private var panRecognizer: UIPanGestureRecognizer?

        func attach(to scrollView: UIScrollView) {
            if attachedScrollView === scrollView, panRecognizer != nil {
                return
            }
            if let oldPan = panRecognizer {
                attachedScrollView?.removeGestureRecognizer(oldPan)
            }
            let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
            pan.maximumNumberOfTouches = 1
            pan.cancelsTouchesInView = true
            pan.delegate = self
            scrollView.addGestureRecognizer(pan)
            attachedScrollView = scrollView
            panRecognizer = pan
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard isEnabled,
                  let pan = gestureRecognizer as? UIPanGestureRecognizer,
                  let view = pan.view else {
                return false
            }

            // Never steal touches while a UITextView inside the chapter has an active selection
            if Self.hasActiveTextSelection(in: view) {
                return false
            }

            let velocity = pan.velocity(in: view)
            guard abs(velocity.x) > max(90, abs(velocity.y) * 1.6) else {
                return false
            }

            if velocity.x < 0 {
                return canGoNext
            } else {
                return canGoPrevious
            }
        }

        private static func hasActiveTextSelection(in root: UIView) -> Bool {
            if let textView = root as? UITextView, textView.selectedRange.length > 0 {
                return true
            }
            for sub in root.subviews where hasActiveTextSelection(in: sub) {
                return true
            }
            return false
        }

        @objc private func handlePan(_ pan: UIPanGestureRecognizer) {
            guard pan.state == .ended, let view = pan.view else { return }
            let translation = pan.translation(in: view)
            let velocity = pan.velocity(in: view)

            // Guard against diagonal drift over the course of the swipe
            guard abs(translation.x) > abs(translation.y) * 1.25 else { return }

            if (translation.x <= -54 || (translation.x <= -34 && velocity.x <= -360)), canGoNext {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                onSwipeNext()
            } else if (translation.x >= 54 || (translation.x >= 34 && velocity.x >= 360)), canGoPrevious {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                onSwipePrevious()
            }
        }
    }
}
#endif
