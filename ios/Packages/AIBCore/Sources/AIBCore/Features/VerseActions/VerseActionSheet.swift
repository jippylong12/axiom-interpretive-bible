import SwiftUI

public struct VerseActionSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable private var controller: VerseActionController

    public init(controller: VerseActionController) {
        self._controller = Bindable(controller)
    }

    public init(
        verse: AIBVerse,
        bookName: String? = nil,
        editionShortCode: String? = nil,
        annotationRepository: any AnnotationRepositoryProtocol,
        scriptureRepository: (any ScriptureRepositoryProtocol)? = nil,
        onAnnotationChanged: (() -> Void)? = nil
    ) {
        let controller = VerseActionController(
            verse: verse,
            bookName: bookName,
            editionShortCode: editionShortCode,
            annotationRepository: annotationRepository,
            scriptureRepository: scriptureRepository,
            onAnnotationChanged: onAnnotationChanged
        )
        self._controller = Bindable(controller)
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                headerRow
                versePreviewCard
                highlightSection
                Divider().overlay(AIBTheme.rule)
                bookmarkSection
                copyVerseButton
            }
            .padding(.horizontal, 18)
            .padding(.top, 16)
            .padding(.bottom, 24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(AIBTheme.paper)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private var headerRow: some View {
        HStack(spacing: 12) {
            Text(controller.headerTitle)
                .font(.headline.monospacedDigit())
                .foregroundStyle(AIBTheme.ink)
                .accessibilityIdentifier("verseAction.header")

            Spacer()

            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(AIBTheme.inkMuted)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close")
            .accessibilityIdentifier("verseAction.closeButton")
        }
    }

    private var versePreviewCard: some View {
        Text(controller.verse.text)
            .font(.system(.subheadline, design: .serif))
            .foregroundStyle(AIBTheme.ink)
            .fixedSize(horizontal: false, vertical: true)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                controller.currentHighlight.map { AIBTheme.highlightFill(for: $0) } ?? AIBTheme.paperElevated,
                in: RoundedRectangle(cornerRadius: 10)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(AIBTheme.rule, lineWidth: 1)
            )
    }

    private var highlightSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Highlight")
                .font(.caption.weight(.semibold))
                .foregroundStyle(AIBTheme.inkSecondary)

            HStack(spacing: 14) {
                ForEach(HighlightColor.allCases) { color in
                    let isSelected = controller.currentHighlight == color
                    Button {
                        controller.toggleHighlight(color)
                    } label: {
                        ZStack {
                            Circle()
                                .fill(AIBTheme.highlightSwatch(for: color))
                                .frame(width: 30, height: 30)

                            if isSelected {
                                Circle()
                                    .strokeBorder(AIBTheme.ink, lineWidth: 2.5)
                                    .frame(width: 38, height: 38)
                            }
                        }
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Highlight \(color.displayName)")
                    .accessibilityValue(isSelected ? "Selected" : "Not selected")
                    .accessibilityIdentifier("verseAction.highlight.\(color.rawValue)")
                }

                Spacer()

                Button {
                    controller.clearHighlight()
                } label: {
                    Image(systemName: "xmark.circle")
                        .font(.title3)
                        .foregroundStyle(controller.currentHighlight == nil ? AIBTheme.inkMuted : AIBTheme.ink)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .disabled(controller.currentHighlight == nil)
                .accessibilityLabel("Clear Highlight")
                .accessibilityIdentifier("verseAction.highlight.clear")
            }
        }
    }

    private var bookmarkSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(
                    "Bookmark & Note",
                    systemImage: controller.isBookmarked ? "bookmark.fill" : "bookmark"
                )
                .font(.caption.weight(.semibold))
                .foregroundStyle(controller.isBookmarked ? AIBTheme.primary : AIBTheme.inkSecondary)

                Spacer()

                Text(controller.noteCharacterCountText)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(
                        controller.noteText.count >= AIBBookmark.maxNoteLength
                            ? AIBTheme.primary
                            : AIBTheme.inkMuted
                    )
                    .accessibilityIdentifier("verseAction.noteCounter")
            }

            TextField("Add an optional personal note...", text: $controller.noteText, axis: .vertical)
                .lineLimit(2...4)
                .padding(10)
                .background(AIBTheme.paperElevated, in: RoundedRectangle(cornerRadius: 10))
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(AIBTheme.rule, lineWidth: 1)
                )
                .foregroundStyle(AIBTheme.ink)
                .accessibilityLabel("Personal Note")
                .accessibilityIdentifier("verseAction.noteField")

            HStack(spacing: 10) {
                Button {
                    controller.saveBookmark()
                } label: {
                    Label(
                        controller.isBookmarked ? "Save Note" : "Save Bookmark",
                        systemImage: "bookmark.fill"
                    )
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(AIBTheme.primary, in: RoundedRectangle(cornerRadius: 10))
                    .contentShape(RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(controller.isBookmarked ? "Save Note" : "Save Bookmark")
                .accessibilityIdentifier("verseAction.saveBookmarkButton")

                if controller.isBookmarked {
                    Button(role: .destructive) {
                        controller.removeBookmark()
                    } label: {
                        Label("Remove", systemImage: "trash")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 14)
                            .frame(minWidth: 44, minHeight: 44)
                            .background(AIBTheme.paperSunken, in: RoundedRectangle(cornerRadius: 10))
                            .contentShape(RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Remove Bookmark")
                    .accessibilityIdentifier("verseAction.removeBookmarkButton")
                }
            }
        }
    }

    private var copyVerseButton: some View {
        Button {
            controller.copyVerse()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: controller.didCopyRecently ? "checkmark.circle.fill" : "doc.on.doc")
                Text(controller.didCopyRecently ? "Copied" : "Copy Verse (CC0)")
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(controller.didCopyRecently ? AIBTheme.primary : AIBTheme.ink)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(AIBTheme.paperElevated, in: RoundedRectangle(cornerRadius: 10))
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(controller.didCopyRecently ? AIBTheme.primary : AIBTheme.rule, lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(controller.didCopyRecently ? "Copied" : "Copy Verse")
        .accessibilityIdentifier("verseAction.copyButton")
    }
}
