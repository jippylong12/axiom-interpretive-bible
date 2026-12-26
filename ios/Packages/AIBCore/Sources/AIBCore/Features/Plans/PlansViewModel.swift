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

/// Manages offline Reading Plans catalog, active plan dashboard strip,
/// day-by-day checklist state, and explicit confirmation-gated plan resets.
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

    public init(
        readingPlanRepository: any ReadingPlanRepositoryProtocol,
        nowProvider: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.readingPlanRepository = readingPlanRepository
        self.nowProvider = nowProvider
    }

    public var activePlan: AIBPlanProgressSummary? {
        plans.first(where: \.isActive) ?? plans.first(where: \.isEnrolled)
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
        let pct = Self.completionPercentage(for: summary)
        return "Day \(summary.nextIncompleteDayNumber) of \(summary.totalDays) · \(pct)%"
    }

    public func streakText(for summary: AIBPlanProgressSummary) -> String {
        summary.currentStreakDays == 1
            ? "1 day streak"
            : "\(summary.currentStreakDays) days streak"
    }
}
