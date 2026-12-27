import Foundation
import Testing
@testable import AIBCore

@Suite("SavedAndPlansViewModelTests")
@MainActor
struct SavedAndPlansViewModelTests {
    private func makeTempUserDBPath() -> String {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("aib_saved_plans_test_\(UUID().uuidString).sqlite")
            .path
    }

    private func makeLocalDate(year: Int, month: Int, day: Int, hour: Int = 12) -> Date {
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        components.hour = hour
        components.minute = 0
        components.second = 0
        return Calendar.current.date(from: components)!
    }

    @Test("SavedViewModel switches segments, filters highlights by swatch color, edits bookmark note, and undoes delete identically")
    func savedViewModelSegmentsSwatchFilterEditAndUndo() throws {
        let userPath = makeTempUserDBPath()
        defer { try? FileManager.default.removeItem(atPath: userPath) }

        let dbManager = try AIBDatabaseManager(userPath: userPath)
        let annotationRepo = GRDBAnnotationRepository(databaseManager: dbManager)
        let scriptureRepo = GRDBScriptureRepository(databaseManager: dbManager)

        let createdBookmark = try annotationRepo.upsertBookmark(
            editionSlug: "clear-modern",
            bookCode: "ROM",
            chapter: 8,
            verse: 28,
            note: "Hope in all things"
        )
        try annotationRepo.setHighlight(
            editionSlug: "clear-modern",
            bookCode: "GAL",
            chapter: 5,
            verse: 22,
            color: .gold
        )
        try annotationRepo.setHighlight(
            editionSlug: "clear-modern",
            bookCode: "ECC",
            chapter: 3,
            verse: 1,
            color: .sage
        )

        let viewModel = SavedViewModel(
            annotationRepository: annotationRepo,
            scriptureRepository: scriptureRepo
        )
        viewModel.load()

        #expect(viewModel.segment == .bookmarks)
        #expect(viewModel.bookmarks.count == 1)
        #expect(viewModel.bookmarks.first?.id == createdBookmark.id)
        #expect(viewModel.bookmarks.first?.note == "Hope in all things")
        #expect(viewModel.editionShortCode(for: "clear-modern") == "AIBM")

        // Switch to Highlights segment
        viewModel.selectSegment(.highlights)
        #expect(viewModel.segment == .highlights)
        #expect(viewModel.highlights.count == 2)

        // Filter highlights by swatch color
        viewModel.selectColor(.sage)
        #expect(viewModel.selectedColor == .sage)
        #expect(viewModel.highlights.count == 1)
        #expect(viewModel.highlights.first?.bookCode == "ECC")
        #expect(viewModel.highlights.first?.color == .sage)

        // Search narrows highlights and clearFilters resets search + swatch
        viewModel.updateSearchQuery("nonexistent-query")
        #expect(viewModel.highlights.isEmpty)
        viewModel.clearFilters()
        #expect(viewModel.selectedColor == nil)
        #expect(viewModel.searchQuery.isEmpty)
        #expect(viewModel.highlights.count == 2)

        // Delete highlight and undo restores it cleanly
        let goldHighlight = try #require(viewModel.highlights.first(where: { $0.color == .gold }))
        viewModel.deleteHighlight(goldHighlight)
        #expect(viewModel.highlights.count == 1)
        #expect(viewModel.lastDeleted == .highlight(goldHighlight))

        viewModel.undoLastDelete()
        #expect(viewModel.lastDeleted == nil)
        #expect(viewModel.highlights.count == 2)

        // Switch back to Bookmarks and edit note explicitly (1,200-char study note saves intact; 4,500 chars clamp to 4,000)
        viewModel.selectSegment(.bookmarks)
        let studyNote = String(repeating: "Study note. ", count: 99) + "Study notes."
        #expect(studyNote.count == 1_200)
        viewModel.beginEditingNote(for: createdBookmark)
        viewModel.editingNoteText = studyNote
        #expect(viewModel.editingNoteText.count == 1_200)
        viewModel.saveEditedNote()
        #expect(viewModel.bookmarks.first?.note == studyNote)
        #expect(viewModel.bookmarks.first?.note.count == 1_200)

        viewModel.beginEditingNote(for: try #require(viewModel.bookmarks.first))
        viewModel.editingNoteText = String(repeating: "a", count: 4_500)
        #expect(viewModel.editingNoteText.count == 4_000)
        viewModel.saveEditedNote()
        #expect(viewModel.bookmarks.first?.note.count == AIBBookmark.maxNoteLength)
        #expect(viewModel.bookmarks.first?.note.count == 4_000)

        viewModel.beginEditingNote(for: try #require(viewModel.bookmarks.first))
        viewModel.editingNoteText = "Updated reflection"
        viewModel.saveEditedNote()
        #expect(viewModel.editingBookmarkID == nil)
        #expect(viewModel.bookmarks.count == 1)
        #expect(viewModel.bookmarks.first?.note == "Updated reflection")

        let expectedBeforeDelete = try #require(viewModel.bookmarks.first)

        // Delete bookmark and restore identically via undoLastDelete()
        viewModel.deleteBookmark(expectedBeforeDelete)
        #expect(viewModel.bookmarks.isEmpty)
        #expect(viewModel.lastDeleted != nil)

        viewModel.undoLastDelete()
        #expect(viewModel.lastDeleted == nil)
        #expect(viewModel.bookmarks.count == 1)
        let restored = try #require(viewModel.bookmarks.first)
        #expect(restored.editionSlug == expectedBeforeDelete.editionSlug)
        #expect(restored.bookCode == expectedBeforeDelete.bookCode)
        #expect(restored.chapter == expectedBeforeDelete.chapter)
        #expect(restored.verse == expectedBeforeDelete.verse)
        #expect(restored.note == expectedBeforeDelete.note)
        #expect(restored.bookName == expectedBeforeDelete.bookName)
        #expect(restored.previewText == expectedBeforeDelete.previewText)
    }

    @Test("PlansViewModel enrolls gospels-30, advances Day 1 to Day 2, supports reading uncheck, and gates reset behind confirmation")
    func plansViewModelEnrollmentProgressAndResetConfirmation() throws {
        let userPath = makeTempUserDBPath()
        defer { try? FileManager.default.removeItem(atPath: userPath) }

        let dbManager = try AIBDatabaseManager(userPath: userPath)
        let planRepo = GRDBReadingPlanRepository(databaseManager: dbManager)
        let fixedDate = makeLocalDate(year: 2026, month: 12, day: 25)

        let viewModel = PlansViewModel(
            readingPlanRepository: planRepo,
            nowProvider: { fixedDate }
        )
        viewModel.load()

        #expect(viewModel.plans.count == 60)
        #expect(Set(["gospels-30", "nt-90", "wisdom-prophecy-14", "letters-grace-7"]).isSubset(of: Set(viewModel.plans.map(\.plan.id))))
        #expect(viewModel.activePlan == nil)

        // Enroll in gospels-30 -> promotes it to active plan header
        viewModel.enrollAndActivate(planId: "gospels-30")
        let enrolledActive = try #require(viewModel.activePlan)
        #expect(enrolledActive.plan.id == "gospels-30")
        #expect(enrolledActive.isEnrolled == true)
        #expect(enrolledActive.isActive == true)
        #expect(enrolledActive.nextIncompleteDayNumber == 1)
        #expect(PlansViewModel.completionPercentage(for: enrolledActive) == 0)

        let initialTarget = try #require(viewModel.nextReadingTargetForActivePlan())
        #expect(initialTarget.planId == "gospels-30")
        #expect(initialTarget.dayNumber == 1)
        #expect(initialTarget.bookCode == "MAT")
        #expect(initialTarget.chapter == 1)

        // Open detail sheet and check off Day 1 readings
        viewModel.openPlanDetail(planId: "gospels-30")
        #expect(viewModel.selectedPlanDays.count == 30)
        let day1 = try #require(viewModel.selectedPlanDays.first)
        #expect(day1.dayNumber == 1)
        #expect(day1.readings.map { "\($0.bookCode):\($0.chapter)" } == ["MAT:1", "MAT:2", "MAT:3"])

        for reading in day1.readings {
            viewModel.toggleReadingCompleted(
                planId: "gospels-30",
                dayNumber: 1,
                bookCode: reading.bookCode,
                chapter: reading.chapter,
                completed: true
            )
        }

        let afterDay1 = try #require(viewModel.activePlan)
        #expect(afterDay1.completedDaysCount == 1)
        #expect(afterDay1.completedReadingsCount == 3)
        #expect(afterDay1.nextIncompleteDayNumber == 2)
        #expect(afterDay1.currentStreakDays == 1)
        #expect(viewModel.streakText(for: afterDay1) == "1 day streak")
        let expectedPct = Int((Double(3) / Double(afterDay1.totalReadingsCount) * 100.0).rounded())
        #expect(PlansViewModel.completionPercentage(for: afterDay1) == expectedPct)
        #expect(viewModel.progressText(for: afterDay1) == "Day 2 of 30 · \(expectedPct)%")

        let day2Target = try #require(viewModel.nextReadingTargetForActivePlan())
        #expect(day2Target.dayNumber == 2)
        #expect(day2Target.bookCode == "MAT")
        #expect(day2Target.chapter == 4)

        // Day-level toggle completes Day 2 in one action, and unchecking reverts cleanly
        viewModel.toggleDayCompleted(planId: "gospels-30", dayNumber: 2, completed: true)
        #expect(viewModel.activePlan?.completedDaysCount == 2)
        #expect(viewModel.activePlan?.nextIncompleteDayNumber == 3)
        viewModel.toggleDayCompleted(planId: "gospels-30", dayNumber: 2, completed: false)
        #expect(viewModel.activePlan?.completedDaysCount == 1)
        #expect(viewModel.activePlan?.nextIncompleteDayNumber == 2)

        // Unchecking a Day 1 reading brings nextIncompleteDayNumber back to 1
        viewModel.toggleReadingCompleted(
            planId: "gospels-30",
            dayNumber: 1,
            bookCode: "MAT",
            chapter: 2,
            completed: false
        )
        let afterUncheck = try #require(viewModel.activePlan)
        #expect(afterUncheck.completedDaysCount == 0)
        #expect(afterUncheck.completedReadingsCount == 2)
        #expect(afterUncheck.nextIncompleteDayNumber == 1)

        // Requesting reset sets confirmation dialog state without clearing progress yet
        viewModel.requestReset(planId: "gospels-30")
        #expect(viewModel.isResetConfirmationPresented == true)
        #expect(viewModel.pendingResetPlanID == "gospels-30")
        #expect(viewModel.activePlan?.completedReadingsCount == 2)

        // Canceling keeps progress intact
        viewModel.cancelReset()
        #expect(viewModel.isResetConfirmationPresented == false)
        #expect(viewModel.pendingResetPlanID == nil)
        #expect(viewModel.activePlan?.completedReadingsCount == 2)

        // Confirming reset clears progress back to 0%
        viewModel.requestReset(planId: "gospels-30")
        viewModel.confirmReset()
        #expect(viewModel.isResetConfirmationPresented == false)
        #expect(viewModel.activePlan == nil)
        let gospelsAfterReset = try #require(viewModel.plans.first(where: { $0.plan.id == "gospels-30" }))
        #expect(gospelsAfterReset.isEnrolled == false)
        #expect(gospelsAfterReset.completedReadingsCount == 0)
        #expect(PlansViewModel.completionPercentage(for: gospelsAfterReset) == 0)
        #expect(viewModel.selectedPlanDays.first?.readings.allSatisfy { !$0.isCompleted } == true)

        // Enrolling in letters-grace-7 promotes it to active with Day 1 targeting GAL 1
        viewModel.enrollAndActivate(planId: "letters-grace-7")
        let graceActive = try #require(viewModel.activePlan)
        #expect(graceActive.plan.id == "letters-grace-7")
        let graceTarget = try #require(viewModel.nextReadingTargetForActivePlan())
        #expect(graceTarget.planId == "letters-grace-7")
        #expect(graceTarget.dayNumber == 1)
        #expect(graceTarget.bookCode == "GAL")
        #expect(graceTarget.chapter == 1)
    }

    @Test("PlansViewModel filters by search query, category, duration, status, sorts, and surfaces started/lastRead/completed metadata")
    func plansViewModelSearchFilterSortAndProgressMetadata() throws {
        let userPath = makeTempUserDBPath()
        defer { try? FileManager.default.removeItem(atPath: userPath) }

        let dbManager = try AIBDatabaseManager(userPath: userPath)
        let planRepo = GRDBReadingPlanRepository(databaseManager: dbManager)
        final class MutableClock: @unchecked Sendable {
            var now: Date
            init(_ now: Date) { self.now = now }
        }
        let clock = MutableClock(makeLocalDate(year: 2026, month: 12, day: 25))

        let viewModel = PlansViewModel(
            readingPlanRepository: planRepo,
            nowProvider: { clock.now }
        )
        viewModel.load()
        #expect(viewModel.filteredPlans.count == 60)

        // Category + Duration filtering
        viewModel.categoryFilter = .wholeBible
        #expect(viewModel.filteredPlans.count == 7)
        viewModel.durationFilter = .year120To365
        #expect(viewModel.filteredPlans.allSatisfy { $0.plan.category == "whole-bible" && $0.totalDays >= 120 })

        // Search across book names and clear filters
        viewModel.clearFilters()
        #expect(viewModel.hasActiveFilters == false)
        viewModel.updateSearchQuery("Chronological 365")
        #expect(viewModel.filteredPlans.map(\.plan.id).contains("bible-chronological-365"))

        viewModel.updateSearchQuery("Revelation")
        #expect(viewModel.filteredPlans.map(\.plan.id).contains("nt-90"))

        viewModel.clearFilters()

        // Sort shortestFirst and longestFirst
        viewModel.sortOrder = .shortestFirst
        #expect(viewModel.filteredPlans.first?.totalDays == 3)
        #expect(viewModel.filteredPlans.last?.totalDays == 365)

        viewModel.sortOrder = .longestFirst
        #expect(viewModel.filteredPlans.first?.totalDays == 365)
        #expect(viewModel.filteredPlans.last?.totalDays == 3)

        viewModel.sortOrder = .recommended

        // Enroll and complete a 3-day plan across 3 dates to verify In Progress -> Completed + metadata
        viewModel.enrollAndActivate(planId: "easter-triduum-3")
        viewModel.statusFilter = .inProgress
        #expect(viewModel.filteredPlans.map(\.plan.id) == ["easter-triduum-3"])
        let startedSummary = try #require(viewModel.activePlan)
        #expect(startedSummary.startedAt == clock.now)
        #expect(viewModel.startedDateText(for: startedSummary)?.contains("2026") == true)
        #expect(startedSummary.projectedFinishDate(now: clock.now) == makeLocalDate(year: 2026, month: 12, day: 27, hour: 0))

        // Partial Day-1 completion (1 of 2 readings on Day 1) keeps projected finish steady on Dec 27
        viewModel.openPlanDetail(planId: "easter-triduum-3")
        let triduumDay1First = try #require(viewModel.selectedPlanDays.first?.readings.first)
        viewModel.toggleReadingCompleted(
            planId: "easter-triduum-3",
            dayNumber: 1,
            bookCode: triduumDay1First.bookCode,
            chapter: triduumDay1First.chapter,
            completed: true
        )
        let partialDay1 = try #require(viewModel.activePlan)
        #expect(partialDay1.completedDaysCount == 0)
        #expect(partialDay1.projectedFinishDate(now: clock.now) == makeLocalDate(year: 2026, month: 12, day: 27, hour: 0))

        viewModel.toggleDayCompleted(planId: "easter-triduum-3", dayNumber: 1, completed: true)
        clock.now = makeLocalDate(year: 2026, month: 12, day: 26)
        viewModel.toggleDayCompleted(planId: "easter-triduum-3", dayNumber: 2, completed: true)
        #expect(viewModel.lastReadDateText(for: try #require(viewModel.activePlan)) == "Last read Today")

        clock.now = makeLocalDate(year: 2026, month: 12, day: 27)
        viewModel.toggleDayCompleted(planId: "easter-triduum-3", dayNumber: 3, completed: true)

        viewModel.statusFilter = .completed
        #expect(viewModel.filteredPlans.map(\.plan.id) == ["easter-triduum-3"])
        let completedSummary = try #require(viewModel.filteredPlans.first)
        #expect(completedSummary.isCompleted == true)
        #expect(completedSummary.startedAt == makeLocalDate(year: 2026, month: 12, day: 25))
        #expect(completedSummary.completedAt == makeLocalDate(year: 2026, month: 12, day: 27))
        #expect(viewModel.finishStatusText(for: completedSummary)?.hasPrefix("Completed ") == true)

        // Activating a second plan and resetting it must not resurrect completed easter-triduum-3 into activePlan
        viewModel.enrollAndActivate(planId: "gospels-30")
        #expect(viewModel.activePlan?.plan.id == "gospels-30")
        viewModel.requestReset(planId: "gospels-30")
        viewModel.confirmReset()
        #expect(viewModel.activePlan == nil)
        viewModel.statusFilter = .completed
        #expect(viewModel.filteredPlans.map(\.plan.id) == ["easter-triduum-3"])
    }

    @Test("SavedViewModel resolves fallback short codes for all 6 AIB editions without scriptureRepository")
    func savedViewModelFallbackShortCodesAllSixEditions() {
        let viewModel = SavedViewModel(annotationRepository: InMemoryAnnotationRepository(), scriptureRepository: nil)
        #expect(viewModel.editionShortCode(for: "clear-modern") == "AIBM")
        #expect(viewModel.editionShortCode(for: "anchor-literal") == "AIBL")
        #expect(viewModel.editionShortCode(for: "patristic-byzantine") == "AIBP")
        #expect(viewModel.editionShortCode(for: "catholic-literary") == "AIBC")
        #expect(viewModel.editionShortCode(for: "messianic-hebraic") == "AIBH")
        #expect(viewModel.editionShortCode(for: "plain-global") == "AIBG")
    }

    @Test("AppContainer.syncTabState(.read) refreshes active plan completion after Plans tab unchecks or resets a chapter")
    func appContainerSyncTabStateRefreshesReaderActivePlanStatus() throws {
        let userPath = makeTempUserDBPath()
        defer { try? FileManager.default.removeItem(atPath: userPath) }

        let suiteName = "app.container.sync.test.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let fixedDate = makeLocalDate(year: 2026, month: 12, day: 25)
        let container = try AppContainer(
            userPath: userPath,
            userDefaults: defaults,
            nowProvider: { fixedDate }
        )

        container.plansViewModel.enrollAndActivate(planId: "letters-grace-7")
        container.openFromPlan(planId: "letters-grace-7", dayNumber: 1, bookCode: "GAL", chapter: 1)
        #expect(container.readerViewModel.isActivePlanChapterCompleted == false)

        // Complete from Reader, then uncheck from Plans, then return to Read tab
        container.readerViewModel.markPlanChapterComplete()
        #expect(container.readerViewModel.isActivePlanChapterCompleted == true)

        container.syncTabState(for: .plans)
        container.plansViewModel.toggleReadingCompleted(
            planId: "letters-grace-7",
            dayNumber: 1,
            bookCode: "GAL",
            chapter: 1,
            completed: false
        )
        container.syncTabState(for: .read)
        #expect(container.readerViewModel.isActivePlanChapterCompleted == false)

        // Complete from Plans, then return to Read tab
        container.plansViewModel.toggleReadingCompleted(
            planId: "letters-grace-7",
            dayNumber: 1,
            bookCode: "GAL",
            chapter: 1,
            completed: true
        )
        container.syncTabState(for: .read)
        #expect(container.readerViewModel.isActivePlanChapterCompleted == true)
    }
}
