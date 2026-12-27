import SwiftUI

/// Offline Reading Plans screen featuring the top Active Plan Summary Strip,
/// instant search, status/category/duration filtering, sort menu, and the
/// structured catalog of all 60 offline reading plans.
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

            contentArea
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
            .frame(minWidth: 480, minHeight: 580)
            #endif
        }
        .onAppear {
            viewModel.load()
        }
    }

    // MARK: - Bounded Header

    private var headerView: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 8) {
                Text("Reading Plans")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(AIBTheme.ink)

                Spacer(minLength: 8)

                Text(planCountLabel)
                    .font(.caption.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(AIBTheme.inkMuted)

                sortMenuButton
            }

            if let active = viewModel.activePlan {
                activePlanStrip(active)
            }

            Picker("Status", selection: $viewModel.statusFilter) {
                ForEach(AIBPlanStatusFilter.allCases) { filter in
                    Text(statusSegmentTitle(for: filter)).tag(filter)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("plans.status.picker")

            searchField

            filterMenusRow

            if let errorMessage = viewModel.errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(AIBTheme.paperElevated)
    }

    private var sortMenuButton: some View {
        Menu {
            Picker("Sort Plans", selection: $viewModel.sortOrder) {
                ForEach(AIBPlanSortOrder.allCases) { order in
                    Text(order.displayName).tag(order)
                }
            }
        } label: {
            Image(systemName: "arrow.up.arrow.down")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(viewModel.sortOrder == .recommended ? AIBTheme.inkSecondary : AIBTheme.primary)
                .frame(minWidth: 44, minHeight: 44)
                .background(AIBTheme.paperSunken)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(
                            viewModel.sortOrder == .recommended ? AIBTheme.rule : AIBTheme.primary,
                            lineWidth: viewModel.sortOrder == .recommended ? 1 : 1.5
                        )
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Sort reading plans: \(viewModel.sortOrder.displayName)")
        .accessibilityIdentifier("plans.sort.menu")
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(AIBTheme.inkMuted)
                .accessibilityHidden(true)

            TextField("Search 60 plans, books, topics, or days", text: $viewModel.searchQuery)
                .font(.subheadline)
                .foregroundStyle(AIBTheme.ink)
                #if os(iOS)
                .textInputAutocapitalization(.never)
                #endif
                .autocorrectionDisabled()
                .accessibilityIdentifier("plans.search.field")

            if !viewModel.searchQuery.isEmpty {
                Button {
                    viewModel.updateSearchQuery("")
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(AIBTheme.inkMuted)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.leading, 12)
        .padding(.trailing, viewModel.searchQuery.isEmpty ? 12 : 4)
        .frame(minHeight: 44)
        .background(AIBTheme.paperSunken)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(AIBTheme.rule, lineWidth: 1)
        )
    }

    private var filterMenusRow: some View {
        HStack(spacing: 8) {
            Menu {
                Picker("Category", selection: $viewModel.categoryFilter) {
                    ForEach(AIBPlanCategoryFilter.allCases) { category in
                        Text(category.displayName).tag(category)
                    }
                }
            } label: {
                filterMenuChipLabel(
                    icon: "square.grid.2x2",
                    title: viewModel.categoryFilter.displayName,
                    isActive: viewModel.categoryFilter != .all
                )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Filter by category: \(viewModel.categoryFilter.displayName)")
            .accessibilityIdentifier("plans.filter.category")

            Menu {
                Picker("Length", selection: $viewModel.durationFilter) {
                    ForEach(AIBPlanDurationFilter.allCases) { duration in
                        Text(duration.displayName).tag(duration)
                    }
                }
            } label: {
                filterMenuChipLabel(
                    icon: "calendar",
                    title: viewModel.durationFilter.displayName,
                    isActive: viewModel.durationFilter != .any
                )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Filter by length: \(viewModel.durationFilter.displayName)")
            .accessibilityIdentifier("plans.filter.duration")

            Spacer(minLength: 0)

            if viewModel.hasActiveFilters {
                Button {
                    viewModel.clearFilters()
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AIBTheme.primary)
                        .frame(minWidth: 44, minHeight: 44)
                        .background(AIBTheme.paperSunken)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(AIBTheme.primary.opacity(0.5), lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear plan filters")
                .accessibilityIdentifier("plans.filter.clear")
            }
        }
    }

    @ViewBuilder
    private func filterMenuChipLabel(
        icon: String,
        title: String,
        isActive: Bool
    ) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.caption.weight(.semibold))
                .foregroundStyle(isActive ? AIBTheme.primary : AIBTheme.inkMuted)
            Text(title)
                .font(.caption.weight(isActive ? .semibold : .medium))
                .foregroundStyle(isActive ? AIBTheme.ink : AIBTheme.inkSecondary)
                .lineLimit(1)
            Image(systemName: "chevron.down")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(AIBTheme.inkMuted)
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 44)
        .background(isActive ? AIBTheme.paper : AIBTheme.paperSunken)
        .clipShape(Capsule())
        .overlay(
            Capsule()
                .stroke(isActive ? AIBTheme.primary : AIBTheme.rule, lineWidth: isActive ? 1.5 : 1)
        )
    }

    @ViewBuilder
    private func activePlanStrip(_ active: AIBPlanProgressSummary) -> some View {
        VStack(alignment: .leading, spacing: 8) {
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

                    if let metaLine = viewModel.metadataLineText(for: active) {
                        Text(metaLine)
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(AIBTheme.inkMuted)
                            .lineLimit(1)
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
                if active.isCompleted {
                    viewModel.openPlanDetail(planId: active.plan.id)
                } else if let target = viewModel.nextReadingTargetForActivePlan() {
                    onOpenPlanReading(
                        target.planId,
                        target.dayNumber,
                        target.bookCode,
                        target.chapter
                    )
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: active.isCompleted ? "checkmark.seal.fill" : "book.fill")
                    Text(active.isCompleted ? "Review Completed Plan" : "Read Day \(active.nextIncompleteDayNumber)")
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

    // MARK: - Content Area & Catalog List

    @ViewBuilder
    private var contentArea: some View {
        if viewModel.filteredPlans.isEmpty {
            emptyStateView
        } else {
            List {
                ForEach(viewModel.filteredPlans) { summary in
                    catalogRow(summary)
                        .listRowBackground(AIBTheme.paper)
                        .listRowSeparatorTint(AIBTheme.rule)
                        .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16))
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .scrollDismissesKeyboard(.interactively)
        }
    }

    private var emptyStateView: some View {
        VStack(spacing: 12) {
            Spacer()

            Image(systemName: emptyStateIcon)
                .font(.system(size: 32, weight: .regular))
                .foregroundStyle(AIBTheme.inkMuted)
                .accessibilityHidden(true)

            Text(emptyStateTitle)
                .font(.headline)
                .foregroundStyle(AIBTheme.ink)

            Text(emptyStateMessage)
                .font(.subheadline)
                .foregroundStyle(AIBTheme.inkSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 320)

            if viewModel.hasActiveFilters {
                Button("Show All Plans") {
                    viewModel.clearFilters()
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AIBTheme.primary)
                .frame(minHeight: 44)
                .padding(.horizontal, 16)
            }

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 24)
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
                            statusBadge(text: "Active", tint: AIBTheme.primary)
                        } else if summary.isCompleted {
                            statusBadge(text: "Completed", tint: AIBTheme.accentGold)
                        }
                    }

                    Text(planScopeCaption(for: summary))
                        .font(.caption.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(AIBTheme.inkMuted)

                    Text(summary.plan.subtitle)
                        .font(.subheadline)
                        .foregroundStyle(AIBTheme.inkSecondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)

                    if summary.isEnrolled || summary.completedReadingsCount > 0 {
                        HStack(spacing: 10) {
                            Text("\(summary.completedDaysCount)/\(summary.totalDays) days")
                                .font(.caption.weight(.medium))
                                .monospacedDigit()
                                .foregroundStyle(AIBTheme.inkSecondary)

                            if let meta = viewModel.finishStatusText(for: summary) ?? viewModel.startedDateText(for: summary) {
                                Text(meta)
                                    .font(.caption)
                                    .monospacedDigit()
                                    .foregroundStyle(AIBTheme.inkMuted)
                                    .lineLimit(1)
                            }

                            Spacer(minLength: 4)

                            Text("\(PlansViewModel.completionPercentage(for: summary))%")
                                .font(.caption.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(AIBTheme.inkSecondary)
                        }

                        ProgressView(value: summary.completionRatio)
                            .tint(AIBTheme.primary)
                    }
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
    private func statusBadge(text: String, tint: Color) -> some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(AIBTheme.paperSunken)
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .stroke(tint.opacity(0.45), lineWidth: 1)
            )
    }

    @ViewBuilder
    private func rowActionButton(for summary: AIBPlanProgressSummary) -> some View {
        if summary.isActive || summary.isCompleted {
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

    // MARK: - Helpers

    private var planCountLabel: String {
        if viewModel.hasActiveFilters {
            return "\(viewModel.filteredPlans.count) of \(viewModel.plans.count)"
        }
        return "\(viewModel.plans.count) offline plans"
    }

    private func statusSegmentTitle(for filter: AIBPlanStatusFilter) -> String {
        switch filter {
        case .all:
            return "All (\(viewModel.plans.count))"
        case .inProgress:
            let count = viewModel.inProgressCount
            return count > 0 ? "In Progress (\(count))" : "In Progress"
        case .completed:
            let count = viewModel.completedCount
            return count > 0 ? "Completed (\(count))" : "Completed"
        }
    }

    private func planScopeCaption(for summary: AIBPlanProgressSummary) -> String {
        var parts = [
            summary.plan.categoryLabel,
            "\(summary.totalDays) days",
            "\(summary.totalReadingsCount) ch",
        ]
        if !summary.plan.dailyPaceLabel.isEmpty {
            parts.append(summary.plan.dailyPaceLabel)
        } else if summary.plan.estimatedDailyMinutes > 0 {
            parts.append("~\(summary.plan.estimatedDailyMinutes) min/day")
        }
        return parts.joined(separator: " · ")
    }

    private var emptyStateIcon: String {
        switch viewModel.statusFilter {
        case .completed: "checkmark.seal"
        case .inProgress: "book.closed"
        case .all: "magnifyingglass"
        }
    }

    private var emptyStateTitle: String {
        switch viewModel.statusFilter {
        case .inProgress where viewModel.searchQuery.isEmpty && viewModel.categoryFilter == .all && viewModel.durationFilter == .any:
            return "No Plans in Progress"
        case .completed where viewModel.searchQuery.isEmpty && viewModel.categoryFilter == .all && viewModel.durationFilter == .any:
            return "No Completed Plans Yet"
        default:
            return "No Matching Plans"
        }
    }

    private var emptyStateMessage: String {
        switch viewModel.statusFilter {
        case .inProgress where viewModel.searchQuery.isEmpty && viewModel.categoryFilter == .all && viewModel.durationFilter == .any:
            return "Tap Start on any reading plan to track your daily chapters and progress offline."
        case .completed where viewModel.searchQuery.isEmpty && viewModel.categoryFilter == .all && viewModel.durationFilter == .any:
            return "Plans you finish 100% will appear here with your completion date."
        default:
            return "Try adjusting your search, category, or duration filter."
        }
    }
}
