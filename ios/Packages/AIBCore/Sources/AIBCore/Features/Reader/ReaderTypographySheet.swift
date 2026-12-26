import SwiftUI

public struct ReaderTypographySheet: View {
    @Environment(\.dismiss) private var dismiss

    @Bindable private var viewModel: ReaderViewModel

    public init(viewModel: ReaderViewModel) {
        self.viewModel = viewModel
    }

    private var scalePercentage: Int {
        Int((viewModel.fontScale * 100.0).rounded())
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    appearanceSection
                    fontScaleSection
                    layoutSection
                    previewSection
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
                    viewModel.setFontScale(viewModel.fontScale - 0.1)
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
                    viewModel.setFontScale(viewModel.fontScale + 0.1)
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

    private var layoutSection: some View {
        VStack(alignment: .leading, spacing: 10) {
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

            (
                Text("1 ")
                    .font(AIBTheme.verseNumberFont(scale: viewModel.fontScale))
                    .foregroundStyle(AIBTheme.inkMuted)
                    .baselineOffset(4)
                + Text("In the beginning the Word already existed. The Word was with God, and the Word was God.")
                    .font(AIBTheme.scriptureFont(scale: viewModel.fontScale))
                    .foregroundStyle(AIBTheme.ink)
            )
            .lineSpacing(6)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(14)
        .background(AIBTheme.paperSunken, in: RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(AIBTheme.rule, lineWidth: 1)
        )
    }
}
