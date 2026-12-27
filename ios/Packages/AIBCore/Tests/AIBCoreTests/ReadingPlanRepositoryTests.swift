import Foundation
import Testing
@testable import AIBCore

@Suite("ReadingPlanRepositoryTests")
struct ReadingPlanRepositoryTests {
    private func makeTempUserDBPath() -> String {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("aib_reading_plan_test_\(UUID().uuidString).sqlite")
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

    @Test("Fresh database lists all 60 seeded plans at 0% progress with valid daily readings")
    func listPlansAndLoadDaysFromBundledSeed() throws {
        let userPath = makeTempUserDBPath()
        defer { try? FileManager.default.removeItem(atPath: userPath) }

        let dbManager = try AIBDatabaseManager(userPath: userPath)
        let repository = GRDBReadingPlanRepository(databaseManager: dbManager)
        let now = makeLocalDate(year: 2026, month: 12, day: 25)

        let summaries = try repository.listPlans(now: now)
        #expect(summaries.count == 60)
        let legacyIds: Set<String> = [
            "gospels-30",
            "nt-90",
            "wisdom-prophecy-14",
            "letters-grace-7",
        ]
        #expect(legacyIds.isSubset(of: Set(summaries.map(\.plan.id))))
        let allowedDurations: Set<Int> = [3, 5, 7, 10, 14, 21, 30, 40, 60, 90, 120, 180, 365]

        for summary in summaries {
            #expect(allowedDurations.contains(summary.plan.totalDays))
            #expect(!summary.plan.category.isEmpty)
            #expect(!summary.plan.categoryLabel.isEmpty)
            #expect(summary.isEnrolled == false)
            #expect(summary.isActive == false)
            #expect(summary.startedAt == nil)
            #expect(summary.lastReadAt == nil)
            #expect(summary.completedAt == nil)
            #expect(summary.completedReadingsCount == 0)
            #expect(summary.totalReadingsCount > 0)
            #expect(summary.completedDaysCount == 0)
            #expect(summary.totalDays == summary.plan.totalDays)
            #expect(summary.completionRatio == 0.0)
            #expect(summary.nextIncompleteDayNumber == 1)
            #expect(summary.currentStreakDays == 0)

            let days = try repository.loadPlanDays(planId: summary.plan.id)
            #expect(days.count == summary.plan.totalDays)
            for day in days {
                #expect(!day.readings.isEmpty)
                #expect(day.isDayComplete == false)
                for reading in day.readings {
                    #expect(!reading.bookCode.isEmpty)
                    #expect(!reading.bookName.isEmpty)
                    #expect(reading.bookName != reading.bookCode)
                    #expect(reading.chapter >= 1)
                    #expect(reading.isCompleted == false)
                }
            }
        }

        let gospelsDays = try repository.loadPlanDays(planId: "gospels-30")
        let day1 = try #require(gospelsDays.first)
        #expect(day1.dayNumber == 1)
        #expect(day1.readings.map { "\($0.bookCode):\($0.chapter)" } == ["MAT:1", "MAT:2", "MAT:3"])
        #expect(day1.readings.allSatisfy { $0.bookName == "Matthew" })
    }

    @Test("Switching active plan from gospels-30 to letters-grace-7 updates active flag while keeping prior enrollment")
    func switchActivePlan() throws {
        let userPath = makeTempUserDBPath()
        defer { try? FileManager.default.removeItem(atPath: userPath) }

        let dbManager = try AIBDatabaseManager(userPath: userPath)
        let repository = GRDBReadingPlanRepository(databaseManager: dbManager)
        let day1Date = makeLocalDate(year: 2026, month: 12, day: 25)
        let day2Date = makeLocalDate(year: 2026, month: 12, day: 26)

        try repository.setActivePlan(planId: "gospels-30", now: day1Date)
        let afterFirst = try repository.listPlans(now: day1Date)
        let gospelsFirst = try #require(afterFirst.first(where: { $0.plan.id == "gospels-30" }))
        let lettersFirst = try #require(afterFirst.first(where: { $0.plan.id == "letters-grace-7" }))
        #expect(gospelsFirst.isEnrolled == true)
        #expect(gospelsFirst.isActive == true)
        #expect(lettersFirst.isEnrolled == false)
        #expect(lettersFirst.isActive == false)

        try repository.setActivePlan(planId: "letters-grace-7", now: day2Date)
        let afterSwitch = try repository.listPlans(now: day2Date)
        let gospelsSecond = try #require(afterSwitch.first(where: { $0.plan.id == "gospels-30" }))
        let lettersSecond = try #require(afterSwitch.first(where: { $0.plan.id == "letters-grace-7" }))
        #expect(gospelsSecond.isEnrolled == true)
        #expect(gospelsSecond.isActive == false)
        #expect(lettersSecond.isEnrolled == true)
        #expect(lettersSecond.isActive == true)
        #expect(afterSwitch.filter(\.isActive).count == 1)
    }

    @Test("Daily completion, partial-day math, streak across dates, unchecking, and reset in letters-grace-7")
    func completionMathStreakUncheckAndReset() throws {
        let userPath = makeTempUserDBPath()
        defer { try? FileManager.default.removeItem(atPath: userPath) }

        let dbManager = try AIBDatabaseManager(userPath: userPath)
        let repository = GRDBReadingPlanRepository(databaseManager: dbManager)

        let dec25 = makeLocalDate(year: 2026, month: 12, day: 25)
        let dec26 = makeLocalDate(year: 2026, month: 12, day: 26)
        let dec27 = makeLocalDate(year: 2026, month: 12, day: 27)
        let dec28 = makeLocalDate(year: 2026, month: 12, day: 28)

        try repository.setActivePlan(planId: "letters-grace-7", now: dec25)
        try repository.setDayCompleted(planId: "letters-grace-7", dayNumber: 1, completed: true, now: dec25)
        try repository.setDayCompleted(planId: "letters-grace-7", dayNumber: 2, completed: true, now: dec26)

        let twoDaySummaries = try repository.listPlans(now: dec26)
        let twoDay = try #require(twoDaySummaries.first(where: { $0.plan.id == "letters-grace-7" }))
        #expect(twoDay.isEnrolled == true)
        #expect(twoDay.isActive == true)
        #expect(twoDay.completedDaysCount == 2)
        #expect(twoDay.completedReadingsCount == 6)
        #expect(twoDay.totalReadingsCount == 21)
        #expect(abs(twoDay.completionRatio - (6.0 / 21.0)) < 0.0001)
        #expect(twoDay.nextIncompleteDayNumber == 3)
        #expect(twoDay.currentStreakDays == 2)
        #expect(twoDay.startedAt == dec25)
        #expect(twoDay.lastReadAt == dec26)
        #expect(twoDay.completedAt == nil)
        #expect(twoDay.projectedFinishDate(now: dec26) == makeLocalDate(year: 2026, month: 12, day: 31, hour: 0))

        // Streak remains 2 on the following day before today's reading, and drops to 0 after a missed day
        let nextDaySummary = try #require(
            try repository.listPlans(now: dec27).first(where: { $0.plan.id == "letters-grace-7" })
        )
        #expect(nextDaySummary.currentStreakDays == 2)

        let missedDaySummary = try #require(
            try repository.listPlans(now: dec28).first(where: { $0.plan.id == "letters-grace-7" })
        )
        #expect(missedDaySummary.currentStreakDays == 0)

        // Partial-day completion on Day 3 increments completedReadingsCount without completing Day 3
        try repository.setReadingCompleted(
            planId: "letters-grace-7",
            dayNumber: 3,
            bookCode: "EPH",
            chapter: 1,
            completed: true,
            now: dec26
        )
        let partialSummary = try #require(
            try repository.listPlans(now: dec26).first(where: { $0.plan.id == "letters-grace-7" })
        )
        #expect(partialSummary.completedReadingsCount == 7)
        #expect(partialSummary.completedDaysCount == 2)
        #expect(partialSummary.nextIncompleteDayNumber == 3)

        let daysAfterPartial = try repository.loadPlanDays(planId: "letters-grace-7")
        #expect(daysAfterPartial[0].isDayComplete == true)
        #expect(daysAfterPartial[1].isDayComplete == true)
        #expect(daysAfterPartial[2].isDayComplete == false)
        #expect(daysAfterPartial[2].readings.map(\.isCompleted) == [true, false, false])

        // Unchecking a reading in Day 1 drops completedDaysCount to 1 and nextIncompleteDayNumber to 1
        try repository.setReadingCompleted(
            planId: "letters-grace-7",
            dayNumber: 1,
            bookCode: "GAL",
            chapter: 2,
            completed: false,
            now: dec26
        )
        let afterUncheck = try #require(
            try repository.listPlans(now: dec26).first(where: { $0.plan.id == "letters-grace-7" })
        )
        #expect(afterUncheck.completedDaysCount == 1)
        #expect(afterUncheck.completedReadingsCount == 6)
        #expect(afterUncheck.nextIncompleteDayNumber == 1)

        let daysAfterUncheck = try repository.loadPlanDays(planId: "letters-grace-7")
        #expect(daysAfterUncheck[0].isDayComplete == false)
        #expect(daysAfterUncheck[0].readings.map(\.isCompleted) == [true, false, true])

        // Reset restores 0% cleanly
        try repository.resetPlanProgress(planId: "letters-grace-7")
        let afterReset = try #require(
            try repository.listPlans(now: dec26).first(where: { $0.plan.id == "letters-grace-7" })
        )
        #expect(afterReset.isEnrolled == false)
        #expect(afterReset.isActive == false)
        #expect(afterReset.completedReadingsCount == 0)
        #expect(afterReset.completedDaysCount == 0)
        #expect(afterReset.completionRatio == 0.0)
        #expect(afterReset.nextIncompleteDayNumber == 1)
        #expect(afterReset.currentStreakDays == 0)

        let daysAfterReset = try repository.loadPlanDays(planId: "letters-grace-7")
        #expect(daysAfterReset.allSatisfy { !$0.isDayComplete && $0.readings.allSatisfy { !$0.isCompleted } })
    }
}
