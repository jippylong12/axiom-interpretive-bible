import SwiftUI

public struct ReaderScreen: View {
    @Bindable private var viewModel: ReaderViewModel
    private let onVerseTapped: (AIBVerse) -> Void
    private let annotationRefreshTrigger: Int

    @State private var isBookPickerPresented = false
    @State private var isEditionPickerPresented = false
    @State private var isTypographySheetPresented = false

    public init(
        viewModel: ReaderViewModel,
        onVerseTapped: @escaping (AIBVerse) -> Void = { _ in },
        annotationRefreshTrigger: Int = 0
    ) {
        self.viewModel = viewModel
        self.onVerseTapped = onVerseTapped
        self.annotationRefreshTrigger = annotationRefreshTrigger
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

                readingScrollPane
            }
            .background(AIBTheme.paper.ignoresSafeArea())
            #if os(iOS)
            .toolbar(.hidden, for: .navigationBar)
            #endif
        }
        .onChange(of: annotationRefreshTrigger) { _, _ in
            viewModel.refreshAnnotations()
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
        .sheet(isPresented: $isTypographySheetPresented) {
            ReaderTypographySheet(viewModel: viewModel)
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
                            .font(.headline)
                            .foregroundStyle(AIBTheme.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)

                        Image(systemName: "chevron.down")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AIBTheme.inkSecondary)
                    }
                    .padding(.horizontal, 12)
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
                        chapterHeader(payload)
                            .padding(.horizontal, 20)
                            .padding(.top, 20)
                            .padding(.bottom, 16)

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
                if viewModel.selectedVerseNumber == nil {
                    proxy.scrollTo("reader.top", anchor: .top)
                }
            }
            .onChange(of: viewModel.currentPayload?.chapter) { _, _ in
                if viewModel.selectedVerseNumber == nil {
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
              let target = viewModel.selectedVerseNumber else { return }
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

    private func chapterHeader(_ payload: AIBChapterPayload) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(activeEditionShortCode) \u{00B7} \(activeEditionDisplayName)")
                .font(.caption.weight(.semibold))
                .foregroundStyle(AIBTheme.inkMuted)
                .textCase(.uppercase)

            Text("\(payload.book.name) \(payload.chapter)")
                .font(.system(size: 28, weight: .semibold, design: .serif))
                .foregroundStyle(AIBTheme.ink)
        }
    }

    private func verseRow(_ verse: AIBVerse, footnotes: [AIBBracketFootnote]) -> some View {
        let highlight = viewModel.chapterHighlights[verse.verse]
        let isBookmarked = viewModel.chapterBookmarks[verse.verse] != nil
        let isSelected = viewModel.selectedVerseNumber == verse.verse
        let hasFootnoteMarker = footnotes.contains { $0.verseStart == verse.verse }

        let backgroundColor: Color = if let highlight {
            AIBTheme.highlightFill(for: highlight.color)
        } else if isSelected {
            AIBTheme.primary.opacity(0.08)
        } else {
            Color.clear
        }

        let isParagraphBreak = viewModel.isFlowingParagraphMode && (verse.verse % 4 == 0)

        return Button {
            viewModel.selectedVerseNumber = verse.verse
            onVerseTapped(verse)
        } label: {
            HStack(alignment: .top, spacing: 6) {
                verseContentText(
                    verse: verse,
                    isBookmarked: isBookmarked,
                    hasFootnoteMarker: hasFootnoteMarker
                )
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
                    .stroke(isSelected ? AIBTheme.primary.opacity(0.45) : Color.clear, lineWidth: 1)
            )
            .padding(.bottom, isParagraphBreak ? 10 : 0)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("reader.verse.\(verse.verse)")
    }

    private func verseContentText(
        verse: AIBVerse,
        isBookmarked: Bool,
        hasFootnoteMarker: Bool
    ) -> Text {
        let numberText = Text("\(verse.verse) ")
            .font(AIBTheme.verseNumberFont(scale: viewModel.fontScale))
            .foregroundStyle(isBookmarked ? AIBTheme.primary : AIBTheme.inkMuted)
            .baselineOffset(4)

        let bodyText = Text(verse.text)
            .font(AIBTheme.scriptureFont(scale: viewModel.fontScale))
            .foregroundStyle(AIBTheme.ink)

        if hasFootnoteMarker {
            let marker = Text(" *")
                .font(AIBTheme.verseNumberFont(scale: viewModel.fontScale))
                .foregroundStyle(AIBTheme.primary)
                .baselineOffset(4)
            return numberText + bodyText + marker
        }

        return numberText + bodyText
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

    private var unavailablePreviewCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "book.closed")
                    .font(.title2)
                    .foregroundStyle(AIBTheme.primary)

                Text("\(activeBookName) is not yet in \(activeEditionShortCode)")
                    .font(.headline)
                    .foregroundStyle(AIBTheme.ink)
            }

            Text("\(activeEditionDisplayName) is a specialized preview edition with focused chapter coverage. You can return to the complete Main Bible right away to read \(activeBookName) \(activeChapterNumber).")
                .font(.subheadline)
                .foregroundStyle(AIBTheme.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Button {
                viewModel.switchToMainEdition()
            } label: {
                Text("Switch to AIBM (Main Bible)")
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
