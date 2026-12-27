import SwiftUI

public struct EditionPickerSheet: View {
    @Environment(\.dismiss) private var dismiss

    private let editions: [AIBEdition]
    private let currentEditionSlug: String
    private let bookCoverage: [String: (available: Int, total: Int)]
    private let onSelect: (String) -> Void

    public init(
        editions: [AIBEdition],
        currentEditionSlug: String,
        bookCoverage: [String: (available: Int, total: Int)],
        onSelect: @escaping (String) -> Void
    ) {
        self.editions = editions
        self.currentEditionSlug = currentEditionSlug
        self.bookCoverage = bookCoverage
        self.onSelect = onSelect
    }

    private var mainEdition: AIBEdition? {
        editions.first(where: \.isMain)
    }

    private var previewEditions: [AIBEdition] {
        editions.filter { !$0.isMain }
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if let main = mainEdition {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("★ Main Bible")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(AIBTheme.accentGold)
                                .textCase(.uppercase)

                            editionCard(main, isFeaturedMain: true)
                        }
                    }

                    if !previewEditions.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Comparative Axiom Study Samplers")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(AIBTheme.inkSecondary)
                                .textCase(.uppercase)

                            ForEach(previewEditions) { edition in
                                editionCard(edition, isFeaturedMain: false)
                            }
                        }
                    }
                }
                .padding(16)
            }
            .background(AIBTheme.paper.ignoresSafeArea())
            .navigationTitle("AIB Editions")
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
                    .accessibilityIdentifier("editionPicker.closeButton")
                }
            }
        }
    }

    private func editionCard(_ edition: AIBEdition, isFeaturedMain: Bool) -> some View {
        let isSelected = edition.slug == currentEditionSlug
        let coverage = bookCoverage[edition.slug]
        let coverageText: String = if edition.isMain, let coverage, coverage.total > 0 {
            coverage.available == coverage.total
                ? "Complete \(coverage.total)-book Bible"
                : "\(coverage.available) of \(coverage.total) books"
        } else if let coverage, coverage.available > 0 {
            "12 comparative chapters (\(coverage.available) books)"
        } else {
            "12 comparative chapters"
        }

        let titleText = isFeaturedMain
            ? "★ Main Bible — \(edition.shortCode) (\(edition.displayName))"
            : "\(edition.shortCode) · \(edition.displayName)"

        return Button {
            onSelect(edition.slug)
            dismiss()
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(titleText)
                            .font(.headline)
                            .foregroundStyle(AIBTheme.ink)
                            .multilineTextAlignment(.leading)

                        Text(edition.traditionFamily)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(AIBTheme.primary)
                            .multilineTextAlignment(.leading)
                    }

                    Spacer(minLength: 8)

                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.title3)
                            .foregroundStyle(AIBTheme.primary)
                            .accessibilityLabel("Selected")
                    }
                }

                Text(edition.tagline)
                    .font(.subheadline)
                    .foregroundStyle(AIBTheme.inkSecondary)
                    .multilineTextAlignment(.leading)

                HStack(spacing: 8) {
                    Text(coverageText)
                        .font(.caption.weight(.medium).monospacedDigit())
                        .foregroundStyle(AIBTheme.inkSecondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(AIBTheme.paperSunken, in: Capsule())

                    if !edition.isMain {
                        Text("Curated Study Sampler")
                            .font(.caption)
                            .foregroundStyle(AIBTheme.inkMuted)
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .background(
                AIBTheme.paperElevated,
                in: RoundedRectangle(cornerRadius: 12)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(
                        isSelected ? AIBTheme.primary : (isFeaturedMain ? AIBTheme.accentGold.opacity(0.6) : AIBTheme.rule),
                        lineWidth: isSelected ? 2 : 1
                    )
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("editionPicker.edition.\(edition.shortCode)")
    }
}
