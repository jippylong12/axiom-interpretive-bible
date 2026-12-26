import SwiftUI

/// Serene 3-stage first-run onboarding welcome guide for Axiom Interpretive Bible.
/// Introduces the CC0 open manuscripts, six offline editions, and quiet reading controls,
/// while allowing immediate exit via the top-right close button.
public struct OnboardingView: View {
    private struct Stage: Identifiable, Sendable {
        let id: Int
        let symbolName: String
        let headline: String
        let subtitle: String
        let showsWebsiteLink: Bool
    }

    private static let projectURL = URL(string: "https://aibproject.org")!

    private static let stages: [Stage] = [
        Stage(
            id: 0,
            symbolName: "book.closed",
            headline: "Axiom Interpretive Bible",
            subtitle: "Open, CC0 Public Domain scripture drafted directly from Greek, Hebrew, and Aramaic manuscripts — free to read, quote, and share with zero licensing walls.",
            showsWebsiteLink: false
        ),
        Stage(
            id: 1,
            symbolName: "books.vertical",
            headline: "Six Transparent Editions, 100% Offline",
            subtitle: "Read AIBM (Clear Modern) alongside five distinct translation traditions, search every verse instantly offline, and keep private highlights, study notes, and reading plans strictly on your device.",
            showsWebsiteLink: false
        ),
        Stage(
            id: 2,
            symbolName: "text.alignleft",
            headline: "Built for Deep, Quiet Reading",
            subtitle: "Adjust typography, line spacing, flowing paragraphs, or hide verse and chapter numbers for uninterrupted study. Explore the open translation project and flavor creeds at aibproject.org.",
            showsWebsiteLink: true
        ),
    ]

    private let onDismiss: () -> Void
    @State private var currentPage: Int = 0

    public init(onDismiss: @escaping () -> Void) {
        self.onDismiss = onDismiss
    }

    private var isLastStage: Bool {
        currentPage >= Self.stages.count - 1
    }

    public var body: some View {
        VStack(spacing: 0) {
            topBar

            TabView(selection: $currentPage) {
                ForEach(Self.stages) { stage in
                    stagePage(stage)
                        .tag(stage.id)
                }
            }
            #if os(iOS)
            .tabViewStyle(.page(indexDisplayMode: .never))
            #endif

            bottomBar
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AIBTheme.paper.ignoresSafeArea())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("onboarding.screen")
    }

    // MARK: - Top Bar

    private var topBar: some View {
        HStack(alignment: .center) {
            Text("\(currentPage + 1) of \(Self.stages.count)")
                .font(.subheadline.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(AIBTheme.inkMuted)
                .accessibilityIdentifier("onboarding.stepIndicator")

            Spacer(minLength: 12)

            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(AIBTheme.inkSecondary)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Skip welcome guide")
            .accessibilityIdentifier("onboarding.closeButton")
        }
        .frame(maxWidth: 520)
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 4)
    }

    // MARK: - Stage Content

    private func stagePage(_ stage: Stage) -> some View {
        ViewThatFits(in: .vertical) {
            stageBody(stage)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)

            ScrollView(.vertical, showsIndicators: false) {
                stageBody(stage)
                    .padding(.vertical, 16)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func stageBody(_ stage: Stage) -> some View {
        VStack(spacing: 24) {
            emblem(for: stage)

            VStack(spacing: 14) {
                Text(stage.headline)
                    .font(.system(.title2, design: .serif, weight: .semibold))
                    .foregroundStyle(AIBTheme.ink)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                Text(stage.subtitle)
                    .font(.body)
                    .lineSpacing(4)
                    .foregroundStyle(AIBTheme.inkSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if stage.showsWebsiteLink {
                Link(destination: Self.projectURL) {
                    HStack(spacing: 6) {
                        Text("Visit aibproject.org")
                        Image(systemName: "arrow.up.right")
                            .font(.caption.weight(.semibold))
                    }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(AIBTheme.primary)
                    .padding(.horizontal, 18)
                    .frame(minHeight: 44)
                    .background(AIBTheme.paperElevated, in: Capsule())
                    .overlay(
                        Capsule()
                            .stroke(AIBTheme.rule, lineWidth: 1)
                    )
                }
                .accessibilityIdentifier("onboarding.websiteLink")
            }
        }
        .frame(maxWidth: 460)
        .padding(.horizontal, 28)
    }

    private func emblem(for stage: Stage) -> some View {
        ZStack {
            Circle()
                .fill(AIBTheme.paperElevated)
                .frame(width: 96, height: 96)
                .overlay(
                    Circle()
                        .stroke(AIBTheme.accentGold.opacity(0.45), lineWidth: 1)
                )

            Circle()
                .fill(AIBTheme.primary.opacity(0.10))
                .frame(width: 74, height: 74)
                .overlay(
                    Circle()
                        .stroke(AIBTheme.primary.opacity(0.22), lineWidth: 1)
                )

            Image(systemName: stage.symbolName)
                .font(.system(size: 32, weight: .regular))
                .foregroundStyle(AIBTheme.primary, AIBTheme.accentGold)
                .accessibilityHidden(true)
        }
    }

    // MARK: - Bottom Bar

    private var bottomBar: some View {
        VStack(spacing: 20) {
            pageIndicator

            Button(action: handlePrimaryAction) {
                Text(isLastStage ? "Start Reading" : "Next")
                    .font(.headline)
                    .foregroundStyle(AIBTheme.paper)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(AIBTheme.primary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("onboarding.primaryButton")
        }
        .frame(maxWidth: 460)
        .padding(.horizontal, 24)
        .padding(.top, 12)
        .padding(.bottom, 28)
    }

    private var pageIndicator: some View {
        HStack(spacing: 8) {
            ForEach(Self.stages) { stage in
                let isCurrent = stage.id == currentPage
                Capsule()
                    .fill(isCurrent ? AIBTheme.primary : AIBTheme.rule)
                    .frame(width: isCurrent ? 22 : 8, height: 8)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: currentPage)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Page \(currentPage + 1) of \(Self.stages.count)")
        .accessibilityIdentifier("onboarding.pageIndicator")
    }

    private func handlePrimaryAction() {
        if isLastStage {
            onDismiss()
        } else {
            withAnimation(.easeInOut(duration: 0.28)) {
                currentPage += 1
            }
        }
    }
}
