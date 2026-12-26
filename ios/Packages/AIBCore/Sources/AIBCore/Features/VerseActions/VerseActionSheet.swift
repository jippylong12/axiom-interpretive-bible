import SwiftUI

@MainActor
final class VerseActionControllerBox {
    var verseID: String?
    var controller: VerseActionController?

    func resolve(
        verseID: String,
        make: () -> VerseActionController
    ) -> VerseActionController {
        if let controller, self.verseID == verseID {
            return controller
        }
        let created = make()
        self.verseID = verseID
        self.controller = created
        return created
    }
}

public struct VerseActionSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var ownedBox: VerseActionControllerBox
    private let externalController: VerseActionController?
    private let verseID: String
    private let makeController: () -> VerseActionController

    private var controller: VerseActionController {
        externalController ?? ownedBox.resolve(verseID: verseID, make: makeController)
    }

    public init(controller: VerseActionController) {
        self.externalController = controller
        self.verseID = controller.verse.id
        self.makeController = { controller }
        self._ownedBox = State(initialValue: VerseActionControllerBox())
    }

    public init(
        verse: AIBVerse,
        bookName: String? = nil,
        editionShortCode: String? = nil,
        annotationRepository: any AnnotationRepositoryProtocol,
        scriptureRepository: (any ScriptureRepositoryProtocol)? = nil,
        onAnnotationChanged: (() -> Void)? = nil
    ) {
        self.externalController = nil
        self.verseID = verse.id
        self.makeController = {
            VerseActionController(
                verse: verse,
                bookName: bookName,
                editionShortCode: editionShortCode,
                annotationRepository: annotationRepository,
                scriptureRepository: scriptureRepository,
                onAnnotationChanged: onAnnotationChanged
            )
        }
        self._ownedBox = State(initialValue: VerseActionControllerBox())
    }

    public var body: some View {
        let controller = self.controller
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                headerRow(controller: controller)
                versePreviewCard(controller: controller)
                highlightSection(controller: controller)
                Divider().overlay(AIBTheme.rule)
                bookmarkSection(controller: controller)
                copyVerseButton(controller: controller)
            }
            .padding(.horizontal, 18)
            .padding(.top, 16)
            .padding(.bottom, 32)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(AIBTheme.paper.ignoresSafeArea())
        .presentationDetents([.fraction(0.78), .large])
        .presentationDragIndicator(.visible)
    }

    private func headerRow(controller: VerseActionController) -> some View {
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

    private func versePreviewCard(controller: VerseActionController) -> some View {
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

    private func highlightSection(controller: VerseActionController) -> some View {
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

    private func bookmarkSection(controller: VerseActionController) -> some View {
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

            ZStack(alignment: .topLeading) {
                if controller.noteText.isEmpty {
                    Text("Add an optional personal note...")
                        .font(.body)
                        .foregroundStyle(AIBTheme.inkMuted)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 14)
                        .allowsHitTesting(false)
                }

                TextEditor(text: Bindable(controller).noteText)
                    .font(.body)
                    .foregroundStyle(AIBTheme.ink)
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .frame(minHeight: 150, maxHeight: 260)
                    .accessibilityLabel("Personal Note")
                    .accessibilityIdentifier("verseAction.noteField")
            }
            .background(AIBTheme.paperElevated, in: RoundedRectangle(cornerRadius: 10))
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(AIBTheme.rule, lineWidth: 1)
            )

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

    private func copyVerseButton(controller: VerseActionController) -> some View {
        Button {
            controller.copyVerse()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: controller.didCopyRecently ? "checkmark.circle.fill" : "doc.on.doc")
                Text(controller.didCopyRecently ? "Copied" : "Copy Verse")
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
