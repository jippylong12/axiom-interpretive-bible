import SwiftUI

/// Offline Reading Plans screen featuring the top Active Plan Summary Strip
/// and the structured catalog of all 4 offline plans.
public struct PlansScreen: View {
    @Bindable private var viewModel: PlansViewModel
    private let onOpenPlanReading: (String, Int, String, Int) -> Void

    public init(
        viewModel: PlansViewModel,
        onOpenPlanReading: @escaping (String, Int, String, Int) -> Void = { _, _, _, _ in }
    ) {
        self.viewModel = viewModel
        self.onOpenPlanReading = onOpenPlanReading
    }

    public var body: some View {
        VStack(spacing: 0) {
            headerView

            Divider()
                .overlay(AIBTheme.rule)

            catalogList
        }
        .background(AIBTheme.paper.ignoresSafeArea())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("plans.screen")
        .sheet(item: $viewModel.presentedPlan) { summary in
            PlanDetailSheet(
                summary: summary,
                viewModel: viewModel,
                onOpenPlanReading: onOpenPlanReading
            )
            #if os(macOS)
            .frame(minWidth: 460, minHeight: 560)
            #endif
        }
        .onAppear {
            viewModel.load()
        }
    }

    // MARK: - Bounded Header

    private var headerView: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Reading Plans")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(AIBTheme.ink)

                Spacer(minLength: 8)

                Text("\(viewModel.plans.count) offline plans")
                    .font(.caption.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(AIBTheme.inkMuted)
            }

            if let active = viewModel.activePlan {
                activePlanStrip(active)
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

    @ViewBuilder
    private func activePlanStrip(_ active: AIBPlanProgressSummary) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(active.plan.title)
                        .font(.headline)
                        .foregroundStyle(AIBTheme.ink)

                    HStack(spacing: 10) {
                        Text(viewModel.progressText(for: active))
                            .font(.subheadline.weight(.medium))
                            .monospacedDigit()
                            .foregroundStyle(AIBTheme.inkSecondary)

                        if active.currentStreakDays > 0 {
                            Label(viewModel.streakText(for: active), systemImage: "flame.fill")
                                .font(.caption.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(AIBTheme.accentGold)
                        }
                    }
                }

                Spacer(minLength: 8)

                Button {
                    viewModel.openPlanDetail(planId: active.plan.id)
                } label: {
                    Image(systemName: "checklist")
                        .font(.body.weight(.medium))
                        .foregroundStyle(AIBTheme.inkSecondary)
                        .frame(minWidth: 44, minHeight: 44)
                        .background(AIBTheme.paperElevated)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(AIBTheme.rule, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Open \(active.plan.title) checklist")
                .accessibilityIdentifier("plans.active.detailButton")
            }

            ProgressView(value: active.completionRatio)
                .tint(AIBTheme.primary)

            Button {
                if let target = viewModel.nextReadingTargetForActivePlan() {
                    onOpenPlanReading(
                        target.planId,
                        target.dayNumber,
                        target.bookCode,
                        target.chapter
                    )
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "book.fill")
                    Text("Read Day \(active.nextIncompleteDayNumber)")
                        .monospacedDigit()
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(AIBTheme.primary)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("plans.active.readNextButton")
        }
        .padding(12)
        .background(AIBTheme.paperSunken)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(AIBTheme.rule, lineWidth: 1)
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("plans.active.strip")
    }

    // MARK: - Catalog List

    private var catalogList: some View {
        List {
            ForEach(viewModel.plans) { summary in
                catalogRow(summary)
                    .listRowBackground(AIBTheme.paper)
                    .listRowSeparatorTint(AIBTheme.rule)
                    .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16))
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }

    @ViewBuilder
    private func catalogRow(_ summary: AIBPlanProgressSummary) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Button {
                viewModel.openPlanDetail(planId: summary.plan.id)
            } label: {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Text(summary.plan.title)
                            .font(.headline)
                            .foregroundStyle(AIBTheme.ink)
                            .multilineTextAlignment(.leading)

                        if summary.isActive {
                            Text("Active")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(AIBTheme.primary)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(AIBTheme.paperSunken)
                                .clipShape(Capsule())
                                .overlay(
                                    Capsule()
                                        .stroke(AIBTheme.primary.opacity(0.4), lineWidth: 1)
                                )
                        }
                    }

                    Text(summary.plan.subtitle)
                        .font(.subheadline)
                        .foregroundStyle(AIBTheme.inkSecondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)

                    HStack(spacing: 12) {
                        Text("\(summary.totalDays) days")
                            .font(.caption.weight(.medium))
                            .monospacedDigit()
                            .foregroundStyle(AIBTheme.inkMuted)

                        Text("\(summary.completedDaysCount)/\(summary.totalDays) days complete")
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(AIBTheme.inkMuted)

                        Spacer(minLength: 4)

                        Text("\(PlansViewModel.completionPercentage(for: summary))%")
                            .font(.caption.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(AIBTheme.inkSecondary)
                    }

                    ProgressView(value: summary.completionRatio)
                        .tint(AIBTheme.primary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            rowActionButton(for: summary)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("plans.row.\(summary.plan.id)")
    }

    @ViewBuilder
    private func rowActionButton(for summary: AIBPlanProgressSummary) -> some View {
        if summary.isActive {
            Button {
                viewModel.openPlanDetail(planId: summary.plan.id)
            } label: {
                Image(systemName: "chevron.right")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AIBTheme.inkSecondary)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open \(summary.plan.title) checklist")
            .accessibilityIdentifier("plans.row.\(summary.plan.id).action")
        } else {
            let labelText = summary.isEnrolled ? "Resume" : "Start"
            Button {
                viewModel.enrollAndActivate(planId: summary.plan.id)
            } label: {
                Text(labelText)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(summary.isEnrolled ? AIBTheme.primary : .white)
                    .padding(.horizontal, 14)
                    .frame(minWidth: 68, minHeight: 44)
                    .background(summary.isEnrolled ? AIBTheme.paperSunken : AIBTheme.primary)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(summary.isEnrolled ? AIBTheme.primary : Color.clear, lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(labelText) \(summary.plan.title)")
            .accessibilityIdentifier("plans.row.\(summary.plan.id).action")
        }
    }
}
