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
            headline: "Complete 66-Book Bible, 100% Offline",
            subtitle: "Read all 66 canonical books (31,085 verses) in AIBM (AIB Modern), compare curated chapters across five sister translation charters, search every verse instantly offline, and keep highlights, study notes, and 60 reading plans strictly on your device.",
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

    @ViewBuilder
    private func emblem(for stage: Stage) -> some View {
        if stage.id == 0 {
            AIBFinePressLogoMark()
                .frame(width: 88, height: 88)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .stroke(AIBTheme.accentGold.opacity(0.35), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.18), radius: 8, y: 4)
                .accessibilityHidden(true)
        } else {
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

/// Pure vector SwiftUI Canvas rendering of the approved 2D Fine-Press Inline brand logo
/// (Open 6-folio Bible, calligraphic inline Gold 'A', and double-layered crimson/gold ribbon).
private struct AIBFinePressLogoMark: View {
    var body: some View {
        Canvas { context, size in
            let s = min(size.width, size.height) / 1024.0

            func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(x: x * s, y: y * s)
            }

            // 1. Deep Obsidian background
            let bgRect = CGRect(origin: .zero, size: size)
            context.fill(
                Path(bgRect),
                with: .linearGradient(
                    Gradient(colors: [
                        Color(red: 0x17 / 255.0, green: 0x1B / 255.0, blue: 0x26 / 255.0),
                        Color(red: 0x0C / 255.0, green: 0x0E / 255.0, blue: 0x14 / 255.0),
                    ]),
                    startPoint: .zero,
                    endPoint: CGPoint(x: 0, y: size.height)
                )
            )

            let goldShading = GraphicsContext.Shading.linearGradient(
                Gradient(colors: [
                    Color(red: 0xF5 / 255.0, green: 0xD2 / 255.0, blue: 0x87 / 255.0),
                    Color(red: 0xE1 / 255.0, green: 0xB1 / 255.0, blue: 0x5B / 255.0),
                    Color(red: 0xBE / 255.0, green: 0x88 / 255.0, blue: 0x31 / 255.0),
                ]),
                startPoint: pt(370, 176),
                endPoint: pt(654, 524)
            )

            // 2. Arched crossbar + Calligraphic Fine-Press 'A'
            var crossbar = Path()
            crossbar.move(to: pt(420, 418))
            crossbar.addQuadCurve(to: pt(604, 418), control: pt(512, 400))
            crossbar.addLine(to: pt(614, 450))
            crossbar.addQuadCurve(to: pt(410, 450), control: pt(512, 432))
            crossbar.closeSubpath()
            context.fill(crossbar, with: goldShading)

            var letterA = Path()
            letterA.move(to: pt(492, 176))
            letterA.addQuadCurve(to: pt(534, 176), control: pt(512, 172))
            letterA.addCurve(to: pt(668, 508), control1: pt(574, 288), control2: pt(616, 398))
            letterA.addCurve(to: pt(596, 516), control1: pt(642, 508), control2: pt(618, 511))
            letterA.addCurve(to: pt(508, 258), control1: pt(564, 426), control2: pt(535, 338))
            letterA.addCurve(to: pt(418, 515), control1: pt(482, 338), control2: pt(452, 426))
            letterA.addCurve(to: pt(364, 508), control1: pt(401, 511), control2: pt(381, 508))
            letterA.addCurve(to: pt(492, 176), control1: pt(412, 398), control2: pt(454, 288))
            letterA.closeSubpath()
            context.fill(letterA, with: goldShading)

            // Carved inline typographic groove down primary right stem
            var groove = Path()
            groove.move(to: pt(519, 210))
            groove.addCurve(to: pt(634, 496), control1: pt(554, 306), control2: pt(592, 400))
            context.stroke(
                groove,
                with: .color(Color(red: 0x12 / 255.0, green: 0x15 / 255.0, blue: 0x1E / 255.0)),
                style: StrokeStyle(lineWidth: 8 * s, lineCap: .round)
            )

            // 3. Double-layer gold & crimson medallion ribbon
            var ribbonBack = Path()
            ribbonBack.move(to: pt(485, 790))
            ribbonBack.addLine(to: pt(539, 790))
            ribbonBack.addLine(to: pt(543, 877))
            ribbonBack.addLine(to: pt(512, 851))
            ribbonBack.addLine(to: pt(481, 877))
            ribbonBack.closeSubpath()
            context.fill(ribbonBack, with: .color(Color(red: 0xDD / 255.0, green: 0xA9 / 255.0, blue: 0x52 / 255.0)))

            var ribbonFront = Path()
            ribbonFront.move(to: pt(490, 790))
            ribbonFront.addLine(to: pt(534, 790))
            ribbonFront.addLine(to: pt(537, 869))
            ribbonFront.addLine(to: pt(512, 846))
            ribbonFront.addLine(to: pt(487, 869))
            ribbonFront.closeSubpath()
            context.fill(ribbonFront, with: .color(Color(red: 0xCA / 255.0, green: 0x4C / 255.0, blue: 0x33 / 255.0)))

            // 4. Sculpted Gold Binding Cradle
            var binding = Path()
            binding.move(to: pt(512, 618))
            binding.addCurve(to: pt(200, 594), control1: pt(444, 576), control2: pt(332, 564))
            binding.addLine(to: pt(200, 756))
            binding.addCurve(to: pt(488, 803), control1: pt(320, 748), control2: pt(434, 764))
            binding.addQuadCurve(to: pt(536, 803), control: pt(512, 816))
            binding.addCurve(to: pt(824, 756), control1: pt(590, 764), control2: pt(704, 748))
            binding.addLine(to: pt(824, 594))
            binding.addCurve(to: pt(512, 618), control1: pt(692, 564), control2: pt(580, 576))
            binding.closeSubpath()
            context.fill(binding, with: .color(Color(red: 0xB8 / 255.0, green: 0x83 / 255.0, blue: 0x2E / 255.0)))

            // 5. Fanned 6-Folio Scripture Pages
            func drawPagePair(insetX: CGFloat, topY: CGFloat, botY: CGFloat, spineTop: CGFloat, spineBot: CGFloat, color: Color) {
                var leftP = Path()
                leftP.move(to: pt(505, spineTop))
                leftP.addCurve(to: pt(insetX, topY), control1: pt(440, topY - 4), control2: pt(340, topY - 14))
                leftP.addLine(to: pt(insetX, botY))
                leftP.addCurve(to: pt(505, spineBot), control1: pt(340, botY - 14), control2: pt(440, botY + 2))
                leftP.closeSubpath()
                context.fill(leftP, with: .color(color))

                var rightP = Path()
                rightP.move(to: pt(519, spineTop))
                rightP.addCurve(to: pt(1024 - insetX, topY), control1: pt(584, topY - 4), control2: pt(684, topY - 14))
                rightP.addLine(to: pt(1024 - insetX, botY))
                rightP.addCurve(to: pt(519, spineBot), control1: pt(684, botY - 14), control2: pt(584, botY + 2))
                rightP.closeSubpath()
                context.fill(rightP, with: .color(color))
            }

            drawPagePair(insetX: 214, topY: 576, botY: 736, spineTop: 606, spineBot: 786, color: Color(red: 0xBC / 255.0, green: 0xAC / 255.0, blue: 0x8F / 255.0))
            drawPagePair(insetX: 226, topY: 566, botY: 724, spineTop: 600, spineBot: 778, color: Color(red: 0xDA / 255.0, green: 0xCD / 255.0, blue: 0xB6 / 255.0))
            drawPagePair(insetX: 238, topY: 556, botY: 712, spineTop: 593, spineBot: 769, color: Color(red: 0xF9 / 255.0, green: 0xF4 / 255.0, blue: 0xEA / 255.0))
        }
    }
}
