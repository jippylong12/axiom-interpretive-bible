import Foundation
import GRDB

public final class GRDBReadingPlanRepository: ReadingPlanRepositoryProtocol, Sendable {
    private struct RawPlanDay: Sendable {
        let planId: String
        let dayNumber: Int
        let label: String
        let readingsJSON: String
    }

    private struct SeedReadingEntry: Decodable {
        let bookCode: String
        let chapter: Int

        enum CodingKeys: String, CodingKey {
            case bookCode = "book_code"
            case chapter
        }
    }

    private struct CompletionKey: Hashable, Sendable {
        let planId: String
        let dayNumber: Int
        let bookCode: String
        let chapter: Int
    }

    private let seedReader: any DatabaseReader
    private let userWriter: any DatabaseWriter

    public init(seedReader: any DatabaseReader, userWriter: any DatabaseWriter) {
        self.seedReader = seedReader
        self.userWriter = userWriter
    }

    public convenience init(databaseManager: AIBDatabaseManager) {
        self.init(seedReader: databaseManager.seedReader, userWriter: databaseManager.userWriter)
    }

    public func listPlans(now: Date) throws -> [AIBPlanProgressSummary] {
        let (plans, rawDaysByPlan, bookNames) = try seedReader.read { db in
            let planRows = try Row.fetchAll(
                db,
                sql: """
                SELECT id, title, subtitle, total_days, sort_order
                FROM reading_plans
                ORDER BY sort_order ASC
                """
            )
            let plans = planRows.map { row in
                AIBReadingPlan(
                    id: row["id"],
                    title: row["title"],
                    subtitle: row["subtitle"],
                    totalDays: row["total_days"],
                    sortOrder: row["sort_order"]
                )
            }

            let dayRows = try Row.fetchAll(
                db,
                sql: """
                SELECT plan_id, day_number, label, readings_json
                FROM reading_plan_days
                ORDER BY plan_id ASC, day_number ASC
                """
            )
            var daysByPlan: [String: [RawPlanDay]] = [:]
            for row in dayRows {
                let raw = RawPlanDay(
                    planId: row["plan_id"],
                    dayNumber: row["day_number"],
                    label: row["label"],
                    readingsJSON: row["readings_json"]
                )
                daysByPlan[raw.planId, default: []].append(raw)
            }

            let bookNames = try Self.fetchBookNames(db)
            return (plans, daysByPlan, bookNames)
        }

        let (enrolledPlans, activePlanId, completedKeys, completionDatesByPlan) = try userWriter.read { db in
            let enrollmentRows = try Row.fetchAll(
                db,
                sql: "SELECT plan_id, is_active FROM plan_enrollments"
            )
            var enrolled = Set<String>()
            var activeId: String?
            for row in enrollmentRows {
                let planId: String = row["plan_id"]
                let isActive: Int = row["is_active"]
                enrolled.insert(planId)
                if isActive != 0 {
                    activeId = planId
                }
            }

            let completionRows = try Row.fetchAll(
                db,
                sql: """
                SELECT plan_id, day_number, book_code, chapter, completed_at
                FROM plan_completed_readings
                """
            )
            var keys = Set<CompletionKey>()
            var datesByPlan: [String: [Date]] = [:]
            for row in completionRows {
                let planId: String = row["plan_id"]
                let dayNumber: Int = row["day_number"]
                let bookCode: String = row["book_code"]
                let chapter: Int = row["chapter"]
                let completedAt: Int64 = row["completed_at"]

                keys.insert(CompletionKey(
                    planId: planId,
                    dayNumber: dayNumber,
                    bookCode: bookCode,
                    chapter: chapter
                ))
                datesByPlan[planId, default: []].append(
                    Date(timeIntervalSince1970: TimeInterval(completedAt))
                )
            }

            return (enrolled, activeId, keys, datesByPlan)
        }

        return try plans.map { plan in
            let days = try Self.buildDays(
                rawDays: rawDaysByPlan[plan.id] ?? [],
                bookNames: bookNames,
                completedKeys: completedKeys
            )
            let totalReadings = days.reduce(0) { $0 + $1.readings.count }
            let completedReadings = days.reduce(0) { $0 + $1.readings.filter(\.isCompleted).count }
            let completedDays = days.filter(\.isDayComplete).count
            let completionRatio = totalReadings > 0 ? Double(completedReadings) / Double(totalReadings) : 0.0
            let nextIncomplete = days.first(where: { !$0.isDayComplete })?.dayNumber ?? max(1, plan.totalDays)
            let streak = Self.computeStreakDays(
                completionDates: completionDatesByPlan[plan.id] ?? [],
                now: now
            )

            return AIBPlanProgressSummary(
                plan: plan,
                isEnrolled: enrolledPlans.contains(plan.id),
                isActive: activePlanId == plan.id,
                completedReadingsCount: completedReadings,
                totalReadingsCount: totalReadings,
                completedDaysCount: completedDays,
                totalDays: plan.totalDays,
                completionRatio: completionRatio,
                nextIncompleteDayNumber: nextIncomplete,
                currentStreakDays: streak
            )
        }
    }

    public func loadPlanDays(planId: String) throws -> [AIBReadingPlanDay] {
        let (rawDays, bookNames) = try seedReader.read { db in
            let dayRows = try Row.fetchAll(
                db,
                sql: """
                SELECT plan_id, day_number, label, readings_json
                FROM reading_plan_days
                WHERE plan_id = ?
                ORDER BY day_number ASC
                """,
                arguments: [planId]
            )
            let rawDays = dayRows.map { row in
                RawPlanDay(
                    planId: row["plan_id"],
                    dayNumber: row["day_number"],
                    label: row["label"],
                    readingsJSON: row["readings_json"]
                )
            }
            let bookNames = try Self.fetchBookNames(db)
            return (rawDays, bookNames)
        }

        let completedKeys = try userWriter.read { db in
            let completionRows = try Row.fetchAll(
                db,
                sql: """
                SELECT day_number, book_code, chapter
                FROM plan_completed_readings
                WHERE plan_id = ?
                """,
                arguments: [planId]
            )
            return Set(completionRows.map { row in
                CompletionKey(
                    planId: planId,
                    dayNumber: row["day_number"],
                    bookCode: row["book_code"],
                    chapter: row["chapter"]
                )
            })
        }

        return try Self.buildDays(
            rawDays: rawDays,
            bookNames: bookNames,
            completedKeys: completedKeys
        )
    }

    public func setActivePlan(planId: String, now: Date) throws {
        let startedAt = Int64(now.timeIntervalSince1970)
        try userWriter.write { db in
            try db.execute(sql: "UPDATE plan_enrollments SET is_active = 0 WHERE is_active != 0")
            try db.execute(
                sql: """
                INSERT INTO plan_enrollments (plan_id, started_at, is_active)
                VALUES (?, ?, 1)
                ON CONFLICT(plan_id) DO UPDATE SET is_active = 1
                """,
                arguments: [planId, startedAt]
            )
        }
    }

    public func setReadingCompleted(
        planId: String,
        dayNumber: Int,
        bookCode: String,
        chapter: Int,
        completed: Bool,
        now: Date
    ) throws {
        let timestamp = Int64(now.timeIntervalSince1970)
        try userWriter.write { db in
            if completed {
                try Self.ensureEnrolled(db, planId: planId, startedAt: timestamp)
                try Self.upsertCompletedReading(
                    db,
                    planId: planId,
                    dayNumber: dayNumber,
                    bookCode: bookCode,
                    chapter: chapter,
                    completedAt: timestamp
                )
            } else {
                try db.execute(
                    sql: """
                    DELETE FROM plan_completed_readings
                    WHERE plan_id = ? AND day_number = ? AND book_code = ? AND chapter = ?
                    """,
                    arguments: [planId, dayNumber, bookCode, chapter]
                )
            }
        }
    }

    public func setDayCompleted(
        planId: String,
        dayNumber: Int,
        completed: Bool,
        now: Date
    ) throws {
        let readingsJSON: String? = try seedReader.read { db in
            try String.fetchOne(
                db,
                sql: """
                SELECT readings_json
                FROM reading_plan_days
                WHERE plan_id = ? AND day_number = ?
                """,
                arguments: [planId, dayNumber]
            )
        }
        guard let readingsJSON else { return }

        let entries = try JSONDecoder().decode([SeedReadingEntry].self, from: Data(readingsJSON.utf8))
        let timestamp = Int64(now.timeIntervalSince1970)

        try userWriter.write { db in
            if completed {
                try Self.ensureEnrolled(db, planId: planId, startedAt: timestamp)
                for entry in entries {
                    try Self.upsertCompletedReading(
                        db,
                        planId: planId,
                        dayNumber: dayNumber,
                        bookCode: entry.bookCode,
                        chapter: entry.chapter,
                        completedAt: timestamp
                    )
                }
            } else {
                try db.execute(
                    sql: """
                    DELETE FROM plan_completed_readings
                    WHERE plan_id = ? AND day_number = ?
                    """,
                    arguments: [planId, dayNumber]
                )
            }
        }
    }

    public func resetPlanProgress(planId: String) throws {
        try userWriter.write { db in
            try db.execute(
                sql: "DELETE FROM plan_completed_readings WHERE plan_id = ?",
                arguments: [planId]
            )
            try db.execute(
                sql: "DELETE FROM plan_enrollments WHERE plan_id = ?",
                arguments: [planId]
            )
        }
    }

    private static func ensureEnrolled(_ db: Database, planId: String, startedAt: Int64) throws {
        try db.execute(
            sql: """
            INSERT OR IGNORE INTO plan_enrollments (plan_id, started_at, is_active)
            VALUES (?, ?, 0)
            """,
            arguments: [planId, startedAt]
        )
    }

    private static func upsertCompletedReading(
        _ db: Database,
        planId: String,
        dayNumber: Int,
        bookCode: String,
        chapter: Int,
        completedAt: Int64
    ) throws {
        try db.execute(
            sql: """
            INSERT INTO plan_completed_readings (plan_id, day_number, book_code, chapter, completed_at)
            VALUES (?, ?, ?, ?, ?)
            ON CONFLICT(plan_id, day_number, book_code, chapter)
            DO UPDATE SET completed_at = excluded.completed_at
            """,
            arguments: [planId, dayNumber, bookCode, chapter, completedAt]
        )
    }

    private static func fetchBookNames(_ db: Database) throws -> [String: String] {
        let bookRows = try Row.fetchAll(db, sql: "SELECT code, name FROM books")
        var map: [String: String] = [:]
        map.reserveCapacity(bookRows.count)
        for row in bookRows {
            let code: String = row["code"]
            let name: String = row["name"]
            map[code] = name
        }
        return map
    }

    private static func buildDays(
        rawDays: [RawPlanDay],
        bookNames: [String: String],
        completedKeys: Set<CompletionKey>
    ) throws -> [AIBReadingPlanDay] {
        let decoder = JSONDecoder()
        return try rawDays.map { raw in
            let entries = try decoder.decode([SeedReadingEntry].self, from: Data(raw.readingsJSON.utf8))
            let readings = entries.map { entry in
                let key = CompletionKey(
                    planId: raw.planId,
                    dayNumber: raw.dayNumber,
                    bookCode: entry.bookCode,
                    chapter: entry.chapter
                )
                return AIBPlanReadingRef(
                    bookCode: entry.bookCode,
                    bookName: bookNames[entry.bookCode] ?? entry.bookCode,
                    chapter: entry.chapter,
                    isCompleted: completedKeys.contains(key)
                )
            }
            return AIBReadingPlanDay(
                planId: raw.planId,
                dayNumber: raw.dayNumber,
                label: raw.label,
                readings: readings
            )
        }
    }

    private static func computeStreakDays(
        completionDates: [Date],
        now: Date,
        calendar: Calendar = .current
    ) -> Int {
        let uniqueDays = Set(completionDates.map { calendar.startOfDay(for: $0) })
        guard !uniqueDays.isEmpty else { return 0 }

        var cursor = calendar.startOfDay(for: now)
        if !uniqueDays.contains(cursor),
           let yesterday = calendar.date(byAdding: .day, value: -1, to: cursor) {
            let yesterdayStart = calendar.startOfDay(for: yesterday)
            if uniqueDays.contains(yesterdayStart) {
                cursor = yesterdayStart
            }
        }

        var streak = 0
        while uniqueDays.contains(cursor) {
            streak += 1
            guard let previousDay = calendar.date(byAdding: .day, value: -1, to: cursor) else {
                break
            }
            cursor = calendar.startOfDay(for: previousDay)
        }
        return streak
    }
}
