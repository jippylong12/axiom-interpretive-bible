import SwiftUI

public struct ReaderTypographySheet: View {
    @Environment(\.dismiss) private var dismiss

    @Bindable private var viewModel: ReaderViewModel
    private let onReplayOnboarding: (() -> Void)?

    private struct LineSpacingPreset: Identifiable {
        let id: String
        let label: String
        let value: Double
    }

    private static let lineSpacingPresets: [LineSpacingPreset] = [
        LineSpacingPreset(id: "compact", label: "Compact", value: 1.15),
        LineSpacingPreset(id: "standard", label: "Standard", value: 1.45),
        LineSpacingPreset(id: "relaxed", label: "Relaxed", value: 1.65),
        LineSpacingPreset(id: "generous", label: "Generous", value: 1.90)
    ]

    public init(
        viewModel: ReaderViewModel,
        onReplayOnboarding: (() -> Void)? = nil
    ) {
        self.viewModel = viewModel
        self.onReplayOnboarding = onReplayOnboarding
    }

    private var scalePercentage: Int {
        Int((viewModel.fontScale * 100.0).rounded())
    }

    private var hasCustomTypography: Bool {
        abs(viewModel.fontScale - ReaderPreferences.defaultFontScale) > 0.01
            || abs(viewModel.lineSpacingMultiplier - ReaderPreferences.defaultLineSpacingMultiplier) > 0.01
            || viewModel.isFlowingParagraphMode
            || !viewModel.showVerseNumbers
            || !viewModel.showChapterHeadings
            || viewModel.appearanceMode != .system
    }

    private var previewLineSpacing: CGFloat {
        max(0, 19.0 * viewModel.fontScale * (viewModel.lineSpacingMultiplier - 1.0))
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    appearanceSection
                    fontScaleSection
                    lineSpacingSection
                    layoutSection
                    previewSection
                    if hasCustomTypography {
                        resetDefaultsButton
                    }
                    aboutSection
                }
                .padding(16)
            }
            .background(AIBTheme.paper.ignoresSafeArea())
            .navigationTitle("Reading Settings")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .frame(minWidth: 44, minHeight: 44)
                    .accessibilityLabel("Close")
                    .accessibilityIdentifier("typography.closeButton")
                }
            }
        }
    }

    private var appearanceSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Appearance")
                .font(.caption.weight(.semibold))
                .foregroundStyle(AIBTheme.inkSecondary)
                .textCase(.uppercase)

            Picker(
                "Appearance",
                selection: Binding(
                    get: { viewModel.appearanceMode },
                    set: { viewModel.setAppearanceMode($0) }
                )
            ) {
                ForEach(AIBAppearanceMode.allCases) { mode in
                    Text(mode.displayName)
                        .tag(mode)
                        .accessibilityIdentifier("typography.appearance.\(mode.rawValue)")
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("typography.appearancePicker")
        }
        .padding(14)
        .background(AIBTheme.paperElevated, in: RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(AIBTheme.rule, lineWidth: 1)
        )
    }

    private var fontScaleSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Text Size")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AIBTheme.inkSecondary)
                    .textCase(.uppercase)

                Spacer()

                Text("\(scalePercentage)%")
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(AIBTheme.ink)

                if abs(viewModel.fontScale - ReaderPreferences.defaultFontScale) > 0.01 {
                    Button {
                        viewModel.setFontScale(ReaderPreferences.defaultFontScale)
                    } label: {
                        Text("Reset")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(AIBTheme.primary)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("typography.resetFontButton")
                }
            }

            HStack(spacing: 12) {
                Button {
                    viewModel.setFontScale(viewModel.fontScale - 0.05)
                } label: {
                    Image(systemName: "textformat.size.smaller")
                        .frame(minWidth: 44, minHeight: 44)
                }
                .buttonStyle(.bordered)
                .disabled(viewModel.fontScale <= ReaderPreferences.fontScaleRange.lowerBound + 0.001)
                .accessibilityLabel("Decrease Text Size")
                .accessibilityIdentifier("typography.decreaseFontButton")

                Slider(
                    value: Binding(
                        get: { viewModel.fontScale },
                        set: { viewModel.setFontScale($0) }
                    ),
                    in: ReaderPreferences.fontScaleRange,
                    step: 0.05
                )
                .tint(AIBTheme.primary)
                .accessibilityLabel("Text Size")
                .accessibilityIdentifier("typography.fontScaleSlider")

                Button {
                    viewModel.setFontScale(viewModel.fontScale + 0.05)
                } label: {
                    Image(systemName: "textformat.size.larger")
                        .frame(minWidth: 44, minHeight: 44)
                }
                .buttonStyle(.bordered)
                .disabled(viewModel.fontScale >= ReaderPreferences.fontScaleRange.upperBound - 0.001)
                .accessibilityLabel("Increase Text Size")
                .accessibilityIdentifier("typography.increaseFontButton")
            }
        }
        .padding(14)
        .background(AIBTheme.paperElevated, in: RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(AIBTheme.rule, lineWidth: 1)
        )
    }

    private var lineSpacingSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Line Spacing")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AIBTheme.inkSecondary)
                    .textCase(.uppercase)

                Spacer()

                Text(String(format: "%.2f\u{00D7}", viewModel.lineSpacingMultiplier))
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(AIBTheme.ink)
            }

            HStack(spacing: 8) {
                ForEach(Self.lineSpacingPresets) { preset in
                    let isSelected = abs(viewModel.lineSpacingMultiplier - preset.value) < 0.02
                    Button {
                        viewModel.setLineSpacing(preset.value)
                    } label: {
                        Text(preset.label)
                            .font(.caption.weight(isSelected ? .semibold : .medium))
                            .foregroundStyle(isSelected ? AIBTheme.primary : AIBTheme.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(isSelected ? AIBTheme.primary.opacity(0.12) : AIBTheme.paperSunken)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(isSelected ? AIBTheme.primary : AIBTheme.rule, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Line Spacing \(preset.label)")
                    .accessibilityValue(isSelected ? "Selected" : "Not selected")
                    .accessibilityIdentifier("typography.lineSpacing.\(preset.id)")
                }
            }
        }
        .padding(14)
        .background(AIBTheme.paperElevated, in: RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(AIBTheme.rule, lineWidth: 1)
        )
    }

    private var layoutSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Layout")
                .font(.caption.weight(.semibold))
                .foregroundStyle(AIBTheme.inkSecondary)
                .textCase(.uppercase)

            Picker(
                "Reading Layout",
                selection: Binding(
                    get: { viewModel.isFlowingParagraphMode },
                    set: { newValue in
                        if newValue != viewModel.isFlowingParagraphMode {
                            viewModel.toggleFlowingMode()
                        }
                    }
                )
            ) {
                Label("Verse by Verse", systemImage: "list.number")
                    .tag(false)
                Label("Paragraphs", systemImage: "paragraphsign")
                    .tag(true)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("typography.layoutPicker")

            Divider().overlay(AIBTheme.rule)

            Toggle(
                "Verse Numbers",
                isOn: Binding(
                    get: { viewModel.showVerseNumbers },
                    set: { viewModel.setShowVerseNumbers($0) }
                )
            )
            .tint(AIBTheme.primary)
            .frame(minHeight: 44)
            .accessibilityIdentifier("typography.showVerseNumbersToggle")

            Toggle(
                "Chapter Headings",
                isOn: Binding(
                    get: { viewModel.showChapterHeadings },
                    set: { viewModel.setShowChapterHeadings($0) }
                )
            )
            .tint(AIBTheme.primary)
            .frame(minHeight: 44)
            .accessibilityIdentifier("typography.showChapterHeadingsToggle")
        }
        .padding(14)
        .background(AIBTheme.paperElevated, in: RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(AIBTheme.rule, lineWidth: 1)
        )
    }

    private var previewSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Sample")
                .font(.caption.weight(.semibold))
                .foregroundStyle(AIBTheme.inkSecondary)
                .textCase(.uppercase)

            let bodyText = Text("In the beginning the Word already existed. The Word was with God, and the Word was God.")
                .font(AIBTheme.scriptureFont(scale: viewModel.fontScale))
                .foregroundStyle(AIBTheme.ink)

            Group {
                if viewModel.showVerseNumbers {
                    Text("1 ")
                        .font(AIBTheme.verseNumberFont(scale: viewModel.fontScale))
                        .foregroundStyle(AIBTheme.inkMuted)
                        .baselineOffset(4)
                    + bodyText
                } else {
                    bodyText
                }
            }
            .lineSpacing(previewLineSpacing)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(14)
        .background(AIBTheme.paperSunken, in: RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(AIBTheme.rule, lineWidth: 1)
        )
    }

    private var resetDefaultsButton: some View {
        Button {
            viewModel.resetTypographyDefaults()
        } label: {
            Text("Reset to Default Reading Settings")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(AIBTheme.primary)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(AIBTheme.paperElevated, in: RoundedRectangle(cornerRadius: 12))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(AIBTheme.rule, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("typography.resetDefaultsButton")
    }

    private var aboutSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("About & Licensing")
                .font(.caption.weight(.semibold))
                .foregroundStyle(AIBTheme.inkSecondary)
                .textCase(.uppercase)

            Text("Axiom Interpretive Bible is released under CC0 1.0 Public Domain with zero licensing walls—free to read, copy, teach, and share offline.")
                .font(.footnote)
                .foregroundStyle(AIBTheme.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            if let projectURL = URL(string: "https://aibproject.org") {
                Link(destination: projectURL) {
                    HStack(spacing: 6) {
                        Image(systemName: "globe")
                        Text("aibproject.org")
                        Spacer()
                        Image(systemName: "arrow.up.right")
                            .font(.caption)
                    }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(AIBTheme.primary)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .accessibilityIdentifier("typography.websiteLink")
            }

            if let onReplayOnboarding {
                Divider().overlay(AIBTheme.rule)

                Button {
                    dismiss()
                    onReplayOnboarding()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "sparkles")
                        Text("Replay Welcome Guide")
                        Spacer()
                    }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(AIBTheme.ink)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("typography.replayOnboardingButton")
            }
        }
        .padding(14)
        .background(AIBTheme.paperElevated, in: RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(AIBTheme.rule, lineWidth: 1)
        )
        .accessibilityIdentifier("typography.aboutSection")
    }
}
