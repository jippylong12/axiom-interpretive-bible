import SwiftUI

/// Day-by-day checklist sheet for an offline Reading Plan, allowing direct
/// check/uncheck per reading or day, surfacing local progress metadata
/// (Started, Last Read, Est. Finish / Completed), opening a reading in the Reader,
/// and gating destructive progress reset behind an explicit confirmation dialog.
public struct PlanDetailSheet: View {
    private let summary: AIBPlanProgressSummary
    @Bindable private var viewModel: PlansViewModel
    private let onOpenPlanReading: (String, Int, String, Int) -> Void

    public init(
        summary: AIBPlanProgressSummary,
        viewModel: PlansViewModel,
        onOpenPlanReading: @escaping (String, Int, String, Int) -> Void = { _, _, _, _ in }
    ) {
        self.summary = summary
        self.viewModel = viewModel
        self.onOpenPlanReading = onOpenPlanReading
    }

    public var body: some View {
        VStack(spacing: 0) {
            sheetHeader

            Divider()
                .overlay(AIBTheme.rule)

            dayChecklist
        }
        .background(AIBTheme.paper.ignoresSafeArea())
        .accessibilityIdentifier("plans.detail.sheet")
        .confirmationDialog(
            "Reset Reading Plan?",
            isPresented: $viewModel.isResetConfirmationPresented,
            titleVisibility: .visible
        ) {
            Button("Reset Progress", role: .destructive) {
                viewModel.confirmReset()
            }
            Button("Cancel", role: .cancel) {
                viewModel.cancelReset()
            }
        } message: {
            Text("This clears all completed days and readings for \(summary.plan.title) back to 0%.")
        }
    }

    // MARK: - Bounded Sheet Header

    private var sheetHeader: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(summary.plan.categoryLabel)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(AIBTheme.primary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(AIBTheme.paperSunken)
                            .clipShape(Capsule())

                        Text("\(summary.totalDays) days · \(summary.totalReadingsCount) chapters")
                            .font(.caption.weight(.medium))
                            .monospacedDigit()
                            .foregroundStyle(AIBTheme.inkMuted)
                    }

                    Text(summary.plan.title)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(AIBTheme.ink)

                    Text(summary.plan.subtitle)
                        .font(.subheadline)
                        .foregroundStyle(AIBTheme.inkSecondary)
                }

                Spacer(minLength: 8)

                Button {
                    viewModel.closePlanDetail()
                } label: {
                    Image(systemName: "xmark")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AIBTheme.inkSecondary)
                        .frame(minWidth: 44, minHeight: 44)
                        .background(AIBTheme.paperSunken)
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close plan checklist")
            }

            if let metadataLine = viewModel.metadataLineText(for: summary) {
                HStack(spacing: 8) {
                    Image(systemName: summary.isCompleted ? "checkmark.seal.fill" : "calendar.badge.clock")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(summary.isCompleted ? AIBTheme.accentGold : AIBTheme.primary)

                    Text(metadataLine)
                        .font(.caption.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(AIBTheme.inkSecondary)

                    Spacer(minLength: 4)

                    if summary.currentStreakDays > 0 {
                        Label(viewModel.streakText(for: summary), systemImage: "flame.fill")
                            .font(.caption.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(AIBTheme.accentGold)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(AIBTheme.paperSunken)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }

            HStack(spacing: 12) {
                Text("\(summary.completedDaysCount)/\(summary.totalDays) days · \(summary.completedReadingsCount)/\(summary.totalReadingsCount) chapters · \(PlansViewModel.completionPercentage(for: summary))%")
                    .font(.caption.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(AIBTheme.inkSecondary)

                Spacer(minLength: 8)

                if !summary.isActive && !summary.isCompleted && summary.isEnrolled {
                    Button {
                        viewModel.enrollAndActivate(planId: summary.plan.id)
                    } label: {
                        Text("Make Active")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AIBTheme.primary)
                            .padding(.horizontal, 10)
                            .frame(minHeight: 44)
                            .background(AIBTheme.paperSunken)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .stroke(AIBTheme.primary, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                }

                if summary.isEnrolled || summary.completedReadingsCount > 0 {
                    Button(role: .destructive) {
                        viewModel.requestReset(planId: summary.plan.id)
                    } label: {
                        Label("Reset Plan", systemImage: "arrow.counterclockwise")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.red)
                            .frame(minHeight: 44)
                            .padding(.horizontal, 8)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("plans.detail.resetButton")
                } else {
                    Button {
                        viewModel.enrollAndActivate(planId: summary.plan.id)
                    } label: {
                        Text("Start Plan")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 44)
                            .background(AIBTheme.primary)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }

            ProgressView(value: summary.completionRatio)
                .tint(AIBTheme.primary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(AIBTheme.paperElevated)
    }

    // MARK: - Day-by-Day Checklist

    private var dayChecklist: some View {
        List {
            ForEach(viewModel.selectedPlanDays) { day in
                Section {
                    ForEach(day.readings) { reading in
                        readingRow(day: day, reading: reading)
                            .listRowBackground(AIBTheme.paper)
                            .listRowSeparatorTint(AIBTheme.rule)
                            .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                    }
                } header: {
                    dayHeader(day)
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }

    @ViewBuilder
    private func dayHeader(_ day: AIBReadingPlanDay) -> some View {
        HStack(spacing: 10) {
            Button {
                viewModel.toggleDayCompleted(
                    planId: summary.plan.id,
                    dayNumber: day.dayNumber,
                    completed: !day.isDayComplete
                )
            } label: {
                Image(systemName: day.isDayComplete ? "checkmark.circle.fill" : "circle")
                    .font(.body.weight(.medium))
                    .foregroundStyle(day.isDayComplete ? AIBTheme.primary : AIBTheme.inkMuted)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(day.isDayComplete ? "Unmark Day \(day.dayNumber)" : "Mark Day \(day.dayNumber) complete")
            .accessibilityIdentifier("plans.detail.day.\(day.dayNumber).toggle")

            Text("Day \(day.dayNumber)")
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(AIBTheme.ink)

            Text(day.label)
                .font(.subheadline)
                .foregroundStyle(AIBTheme.inkSecondary)

            Spacer(minLength: 4)
        }
        .padding(.vertical, 2)
    }

    @ViewBuilder
    private func readingRow(day: AIBReadingPlanDay, reading: AIBPlanReadingRef) -> some View {
        HStack(spacing: 10) {
            Button {
                viewModel.toggleReadingCompleted(
                    planId: summary.plan.id,
                    dayNumber: day.dayNumber,
                    bookCode: reading.bookCode,
                    chapter: reading.chapter,
                    completed: !reading.isCompleted
                )
            } label: {
                Image(systemName: reading.isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.body)
                    .foregroundStyle(reading.isCompleted ? AIBTheme.primary : AIBTheme.inkMuted)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(
                reading.isCompleted
                    ? "Mark \(reading.bookName) \(reading.chapter) unread"
                    : "Mark \(reading.bookName) \(reading.chapter) read"
            )
            .accessibilityIdentifier("plans.detail.reading.\(reading.bookCode).\(reading.chapter).toggle")

            Button {
                viewModel.closePlanDetail()
                onOpenPlanReading(
                    summary.plan.id,
                    day.dayNumber,
                    reading.bookCode,
                    reading.chapter
                )
            } label: {
                HStack(spacing: 8) {
                    Text("\(reading.bookName) \(reading.chapter)")
                        .font(.body)
                        .monospacedDigit()
                        .foregroundStyle(reading.isCompleted ? AIBTheme.inkMuted : AIBTheme.ink)
                        .strikethrough(reading.isCompleted, color: AIBTheme.inkMuted)

                    Text("\(reading.bookCode) \(reading.chapter)")
                        .font(.caption.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(AIBTheme.inkMuted)

                    Spacer(minLength: 8)

                    Image(systemName: "arrow.up.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AIBTheme.inkMuted)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open \(reading.bookName) \(reading.chapter) in Reader")
            .accessibilityIdentifier("plans.detail.reading.\(reading.bookCode).\(reading.chapter).open")
        }
    }
}
