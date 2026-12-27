import Foundation
import Observation

/// Target coordinates opened in the Reader when launching a Reading Plan chapter.
public struct PlanReadingNavigationTarget: Sendable, Equatable, Hashable {
    public let planId: String
    public let dayNumber: Int
    public let bookCode: String
    public let chapter: Int

    public init(planId: String, dayNumber: Int, bookCode: String, chapter: Int) {
        self.planId = planId
        self.dayNumber = dayNumber
        self.bookCode = bookCode
        self.chapter = chapter
    }
}

/// Manages the 60-plan offline Reading Plans catalog, instant search/filter/sort,
/// active plan dashboard strip, local progress metadata, day-by-day checklist state,
/// and explicit confirmation-gated plan resets.
@MainActor
@Observable
public final class PlansViewModel {
    private let readingPlanRepository: any ReadingPlanRepositoryProtocol
    private let nowProvider: @Sendable () -> Date

    public private(set) var plans: [AIBPlanProgressSummary] = []
    public private(set) var selectedPlanID: String?
    public private(set) var selectedPlanDays: [AIBReadingPlanDay] = []
    public private(set) var activePlanDays: [AIBReadingPlanDay] = []
    public private(set) var pendingResetPlanID: String?
    public var isResetConfirmationPresented: Bool = false
    public private(set) var errorMessage: String?

    // Search, Filter & Sort State
    public var searchQuery: String = ""
    public var statusFilter: AIBPlanStatusFilter = .all
    public var categoryFilter: AIBPlanCategoryFilter = .all
    public var durationFilter: AIBPlanDurationFilter = .any
    public var sortOrder: AIBPlanSortOrder = .recommended

    public init(
        readingPlanRepository: any ReadingPlanRepositoryProtocol,
        nowProvider: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.readingPlanRepository = readingPlanRepository
        self.nowProvider = nowProvider
    }

    public var activePlan: AIBPlanProgressSummary? {
        plans.first(where: \.isActive)
            ?? plans.first(where: \.isInProgress)
            ?? plans.first(where: \.isEnrolled)
    }

    public var selectedPlan: AIBPlanProgressSummary? {
        guard let selectedPlanID else { return nil }
        return plans.first(where: { $0.plan.id == selectedPlanID })
    }

    public var presentedPlan: AIBPlanProgressSummary? {
        get { selectedPlan }
        set {
            if let newValue {
                openPlanDetail(planId: newValue.plan.id)
            } else {
                closePlanDetail()
            }
        }
    }

    public var hasActiveFilters: Bool {
        let trimmed = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty
            || statusFilter != .all
            || categoryFilter != .all
            || durationFilter != .any
    }

    public var inProgressCount: Int {
        plans.filter(\.isInProgress).count
    }

    public var completedCount: Int {
        plans.filter(\.isCompleted).count
    }

    public var filteredPlans: [AIBPlanProgressSummary] {
        let tokens = searchQuery
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .split(whereSeparator: \.isWhitespace)
            .map(String.init)

        let matched = plans.filter { summary in
            guard statusFilter.matches(summary) else { return false }
            guard categoryFilter.matches(summary.plan) else { return false }
            guard durationFilter.matches(summary.plan) else { return false }
            guard !tokens.isEmpty else { return true }

            let haystack = "\(summary.plan.title) \(summary.plan.subtitle) \(summary.plan.categoryLabel) \(summary.plan.category) \(summary.plan.tags) \(summary.plan.totalDays) days \(summary.plan.totalDays)d \(summary.plan.dailyPaceLabel)"
                .lowercased()
            return tokens.allSatisfy { haystack.contains($0) }
        }

        return sortSummaries(matched, by: sortOrder)
    }

    public func updateSearchQuery(_ query: String) {
        searchQuery = query
    }

    public func clearFilters() {
        searchQuery = ""
        statusFilter = .all
        categoryFilter = .all
        durationFilter = .any
    }

    public func load() {
        refreshPlans()
    }

    public func refreshPlans() {
        do {
            plans = try readingPlanRepository.listPlans(now: nowProvider())
            if let active = activePlan {
                activePlanDays = try readingPlanRepository.loadPlanDays(planId: active.plan.id)
            } else {
                activePlanDays = []
            }
            if let selectedPlanID {
                selectedPlanDays = try readingPlanRepository.loadPlanDays(planId: selectedPlanID)
            }
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func enrollAndActivate(planId: String) {
        do {
            try readingPlanRepository.setActivePlan(planId: planId, now: nowProvider())
            refreshPlans()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func openPlanDetail(planId: String) {
        selectedPlanID = planId
        do {
            selectedPlanDays = try readingPlanRepository.loadPlanDays(planId: planId)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func closePlanDetail() {
        selectedPlanID = nil
        selectedPlanDays = []
    }

    public func toggleReadingCompleted(
        planId: String,
        dayNumber: Int,
        bookCode: String,
        chapter: Int,
        completed: Bool
    ) {
        do {
            try readingPlanRepository.setReadingCompleted(
                planId: planId,
                dayNumber: dayNumber,
                bookCode: bookCode,
                chapter: chapter,
                completed: completed,
                now: nowProvider()
            )
            refreshPlans()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func toggleDayCompleted(
        planId: String,
        dayNumber: Int,
        completed: Bool
    ) {
        do {
            try readingPlanRepository.setDayCompleted(
                planId: planId,
                dayNumber: dayNumber,
                completed: completed,
                now: nowProvider()
            )
            refreshPlans()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func requestReset(planId: String) {
        pendingResetPlanID = planId
        isResetConfirmationPresented = true
    }

    public func cancelReset() {
        pendingResetPlanID = nil
        isResetConfirmationPresented = false
    }

    public func confirmReset() {
        guard let planId = pendingResetPlanID ?? selectedPlanID else {
            cancelReset()
            return
        }
        do {
            try readingPlanRepository.resetPlanProgress(planId: planId)
            pendingResetPlanID = nil
            isResetConfirmationPresented = false
            refreshPlans()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func nextReadingTargetForActivePlan() -> PlanReadingNavigationTarget? {
        guard let active = activePlan else { return nil }
        let targetDay = active.nextIncompleteDayNumber
        guard let day = activePlanDays.first(where: { $0.dayNumber == targetDay }) ?? activePlanDays.first,
              let reading = day.readings.first(where: { !$0.isCompleted }) ?? day.readings.first else {
            return nil
        }
        return PlanReadingNavigationTarget(
            planId: active.plan.id,
            dayNumber: day.dayNumber,
            bookCode: reading.bookCode,
            chapter: reading.chapter
        )
    }

    public static func completionPercentage(for summary: AIBPlanProgressSummary) -> Int {
        let raw = Int((summary.completionRatio * 100.0).rounded())
        return min(max(raw, 0), 100)
    }

    public func progressText(for summary: AIBPlanProgressSummary) -> String {
        if summary.isCompleted {
            return "Completed · \(summary.totalDays) of \(summary.totalDays) days · 100%"
        }
        let pct = Self.completionPercentage(for: summary)
        return "Day \(summary.nextIncompleteDayNumber) of \(summary.totalDays) · \(pct)%"
    }

    public func streakText(for summary: AIBPlanProgressSummary) -> String {
        summary.currentStreakDays == 1
            ? "1 day streak"
            : "\(summary.currentStreakDays) days streak"
    }

    public func startedDateText(for summary: AIBPlanProgressSummary) -> String? {
        guard let startedAt = summary.startedAt else { return nil }
        return "Started \(Self.formatShortDate(startedAt))"
    }

    public func lastReadDateText(for summary: AIBPlanProgressSummary, calendar: Calendar = .current) -> String? {
        guard let lastReadAt = summary.lastReadAt else { return nil }
        let now = nowProvider()
        if calendar.isDate(lastReadAt, inSameDayAs: now) {
            return "Last read Today"
        }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now),
           calendar.isDate(lastReadAt, inSameDayAs: yesterday) {
            return "Last read Yesterday"
        }
        return "Last read \(Self.formatShortDate(lastReadAt))"
    }

    public func finishStatusText(for summary: AIBPlanProgressSummary, calendar: Calendar = .current) -> String? {
        if summary.isCompleted, let completedAt = summary.completedAt {
            return "Completed \(Self.formatShortDate(completedAt))"
        }
        if let projected = summary.projectedFinishDate(now: nowProvider(), calendar: calendar) {
            return "Est. finish \(Self.formatShortDate(projected))"
        }
        return nil
    }

    public func metadataLineText(for summary: AIBPlanProgressSummary, calendar: Calendar = .current) -> String? {
        var parts: [String] = []
        if let started = startedDateText(for: summary) {
            parts.append(started)
        }
        if let lastRead = lastReadDateText(for: summary, calendar: calendar) {
            parts.append(lastRead)
        }
        if let finish = finishStatusText(for: summary, calendar: calendar) {
            parts.append(finish)
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private static func formatShortDate(_ date: Date) -> String {
        date.formatted(.dateTime.month(.abbreviated).day().year())
    }

    private func sortSummaries(
        _ items: [AIBPlanProgressSummary],
        by order: AIBPlanSortOrder
    ) -> [AIBPlanProgressSummary] {
        switch order {
        case .recommended:
            return items.sorted { lhs, rhs in
                if lhs.isActive != rhs.isActive {
                    return lhs.isActive && !rhs.isActive
                }
                if lhs.isInProgress != rhs.isInProgress {
                    return lhs.isInProgress && !rhs.isInProgress
                }
                if lhs.isInProgress && rhs.isInProgress {
                    let lDate = lhs.lastReadAt ?? lhs.startedAt ?? .distantPast
                    let rDate = rhs.lastReadAt ?? rhs.startedAt ?? .distantPast
                    if lDate != rDate {
                        return lDate > rDate
                    }
                }
                return lhs.plan.sortOrder < rhs.plan.sortOrder
            }

        case .shortestFirst:
            return items.sorted { lhs, rhs in
                if lhs.totalDays != rhs.totalDays {
                    return lhs.totalDays < rhs.totalDays
                }
                return lhs.plan.sortOrder < rhs.plan.sortOrder
            }

        case .longestFirst:
            return items.sorted { lhs, rhs in
                if lhs.totalDays != rhs.totalDays {
                    return lhs.totalDays > rhs.totalDays
                }
                return lhs.plan.sortOrder < rhs.plan.sortOrder
            }

        case .recentlyRead:
            return items.sorted { lhs, rhs in
                let lDate = lhs.lastReadAt ?? lhs.startedAt
                let rDate = rhs.lastReadAt ?? rhs.startedAt
                switch (lDate, rDate) {
                case let (l?, r?):
                    if l != r { return l > r }
                case (_?, nil):
                    return true
                case (nil, _?):
                    return false
                case (nil, nil):
                    break
                }
                if lhs.isActive != rhs.isActive {
                    return lhs.isActive && !rhs.isActive
                }
                return lhs.plan.sortOrder < rhs.plan.sortOrder
            }

        case .titleAZ:
            return items.sorted { lhs, rhs in
                let cmp = lhs.plan.title.localizedCaseInsensitiveCompare(rhs.plan.title)
                if cmp != .orderedSame {
                    return cmp == .orderedAscending
                }
                return lhs.plan.sortOrder < rhs.plan.sortOrder
            }
        }
    }
}
