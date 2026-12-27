import Foundation
import GRDB

public final class GRDBReadingPlanRepository: ReadingPlanRepositoryProtocol, @unchecked Sendable {
    private struct DecodedPlanDay: Sendable {
        let planId: String
        let dayNumber: Int
        let label: String
        let entries: [SeedReadingEntry]
    }

    private struct SeedReadingEntry: Decodable, Sendable {
        let bookCode: String
        let chapter: Int

        enum CodingKeys: String, CodingKey {
            case bookCode = "book_code"
            case chapter
        }
    }

    private struct CachedSeedCatalog: Sendable {
        let plans: [AIBReadingPlan]
        let daysByPlan: [String: [DecodedPlanDay]]
        let bookNames: [String: String]
    }

    private struct CompletionKey: Hashable, Sendable {
        let planId: String
        let dayNumber: Int
        let bookCode: String
        let chapter: Int
    }

    private let seedReader: any DatabaseReader
    private let userWriter: any DatabaseWriter
    private let cacheLock = NSLock()
    private var cachedCatalog: CachedSeedCatalog?

    public init(seedReader: any DatabaseReader, userWriter: any DatabaseWriter) {
        self.seedReader = seedReader
        self.userWriter = userWriter
    }

    public convenience init(databaseManager: AIBDatabaseManager) {
        self.init(seedReader: databaseManager.seedReader, userWriter: databaseManager.userWriter)
    }

    private func loadSeedCatalog() throws -> CachedSeedCatalog {
        cacheLock.lock()
        if let cachedCatalog {
            cacheLock.unlock()
            return cachedCatalog
        }
        cacheLock.unlock()

        let loaded = try seedReader.read { db in
            let columnNames = Set(try db.columns(in: "reading_plans").map(\.name))
            let hasEnrichedColumns = columnNames.contains("category")
                && columnNames.contains("category_label")
                && columnNames.contains("tags")
                && columnNames.contains("total_chapters")
                && columnNames.contains("estimated_daily_minutes")
                && columnNames.contains("daily_pace_label")

            let planSQL = hasEnrichedColumns
                ? """
                  SELECT id, title, subtitle, category, category_label, tags,
                         total_days, total_chapters, estimated_daily_minutes,
                         daily_pace_label, sort_order
                  FROM reading_plans
                  ORDER BY sort_order ASC
                  """
                : """
                  SELECT id, title, subtitle, total_days, sort_order
                  FROM reading_plans
                  ORDER BY sort_order ASC
                  """

            let planRows = try Row.fetchAll(db, sql: planSQL)
            let plans: [AIBReadingPlan] = planRows.map { row in
                if hasEnrichedColumns {
                    return AIBReadingPlan(
                        id: row["id"],
                        title: row["title"],
                        subtitle: row["subtitle"],
                        category: row["category"],
                        categoryLabel: row["category_label"],
                        tags: row["tags"],
                        totalDays: row["total_days"],
                        totalChapters: row["total_chapters"],
                        estimatedDailyMinutes: row["estimated_daily_minutes"],
                        dailyPaceLabel: row["daily_pace_label"],
                        sortOrder: row["sort_order"]
                    )
                } else {
                    return AIBReadingPlan(
                        id: row["id"],
                        title: row["title"],
                        subtitle: row["subtitle"],
                        totalDays: row["total_days"],
                        sortOrder: row["sort_order"]
                    )
                }
            }

            let dayRows = try Row.fetchAll(
                db,
                sql: """
                SELECT plan_id, day_number, label, readings_json
                FROM reading_plan_days
                ORDER BY plan_id ASC, day_number ASC
                """
            )
            let decoder = JSONDecoder()
            var daysByPlan: [String: [DecodedPlanDay]] = [:]
            daysByPlan.reserveCapacity(plans.count)
            for row in dayRows {
                let planId: String = row["plan_id"]
                let dayNumber: Int = row["day_number"]
                let label: String = row["label"]
                let readingsJSON: String = row["readings_json"]
                let entries = try decoder.decode([SeedReadingEntry].self, from: Data(readingsJSON.utf8))
                daysByPlan[planId, default: []].append(
                    DecodedPlanDay(
                        planId: planId,
                        dayNumber: dayNumber,
                        label: label,
                        entries: entries
                    )
                )
            }

            let bookNames = try Self.fetchBookNames(db)
            return CachedSeedCatalog(plans: plans, daysByPlan: daysByPlan, bookNames: bookNames)
        }

        cacheLock.lock()
        cachedCatalog = loaded
        cacheLock.unlock()
        return loaded
    }

    public func listPlans(now: Date) throws -> [AIBPlanProgressSummary] {
        let catalog = try loadSeedCatalog()

        let (enrolledPlans, startedDatesByPlan, activePlanId, completedKeys, completionTimeByKey, completionDatesByPlan) = try userWriter.read { db in
            let enrollmentRows = try Row.fetchAll(
                db,
                sql: "SELECT plan_id, started_at, is_active FROM plan_enrollments"
            )
            var enrolled = Set<String>()
            var startedByPlan: [String: Date] = [:]
            var activeId: String?
            for row in enrollmentRows {
                let planId: String = row["plan_id"]
                let startedAtEpoch: Int64 = row["started_at"]
                let isActive: Int = row["is_active"]
                enrolled.insert(planId)
                startedByPlan[planId] = Date(timeIntervalSince1970: TimeInterval(startedAtEpoch))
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
            var timeByKey: [CompletionKey: Date] = [:]
            var datesByPlan: [String: [Date]] = [:]
            for row in completionRows {
                let planId: String = row["plan_id"]
                let dayNumber: Int = row["day_number"]
                let bookCode: String = row["book_code"]
                let chapter: Int = row["chapter"]
                let completedAt: Int64 = row["completed_at"]

                let key = CompletionKey(
                    planId: planId,
                    dayNumber: dayNumber,
                    bookCode: bookCode,
                    chapter: chapter
                )
                let completionDate = Date(timeIntervalSince1970: TimeInterval(completedAt))
                keys.insert(key)
                timeByKey[key] = completionDate
                datesByPlan[planId, default: []].append(completionDate)
            }

            return (enrolled, startedByPlan, activeId, keys, timeByKey, datesByPlan)
        }

        return catalog.plans.map { plan in
            let decodedDays = catalog.daysByPlan[plan.id] ?? []
            let days = Self.buildDays(
                decodedDays: decodedDays,
                bookNames: catalog.bookNames,
                completedKeys: completedKeys
            )
            let totalReadings = days.reduce(0) { $0 + $1.readings.count }
            let completedReadings = days.reduce(0) { $0 + $1.readings.filter(\.isCompleted).count }
            let completedDays = days.filter(\.isDayComplete).count
            let completionRatio = totalReadings > 0 ? Double(completedReadings) / Double(totalReadings) : 0.0
            let nextIncomplete = days.first(where: { !$0.isDayComplete })?.dayNumber ?? max(1, plan.totalDays)
            let completionDates = completionDatesByPlan[plan.id] ?? []
            let streak = Self.computeStreakDays(
                completionDates: completionDates,
                now: now
            )
            let lastReadAt = completionDates.max()
            let startedAt = [startedDatesByPlan[plan.id], completionDates.min()].compactMap { $0 }.min()
            let lastCompletedDayAt: Date? = decodedDays.compactMap { rawDay -> Date? in
                guard !rawDay.entries.isEmpty else { return nil }
                var maxDayDate: Date?
                for entry in rawDay.entries {
                    let key = CompletionKey(
                        planId: rawDay.planId,
                        dayNumber: rawDay.dayNumber,
                        bookCode: entry.bookCode,
                        chapter: entry.chapter
                    )
                    guard let date = completionTimeByKey[key] else { return nil }
                    if let cur = maxDayDate {
                        if date > cur { maxDayDate = date }
                    } else {
                        maxDayDate = date
                    }
                }
                return maxDayDate
            }.max()
            let isCompleted = totalReadings > 0 && completedReadings >= totalReadings && completedDays >= plan.totalDays
            let completedAt = isCompleted ? (lastReadAt ?? startedAt) : nil

            return AIBPlanProgressSummary(
                plan: plan,
                isEnrolled: enrolledPlans.contains(plan.id) || completedReadings > 0,
                isActive: activePlanId == plan.id,
                completedReadingsCount: completedReadings,
                totalReadingsCount: totalReadings,
                completedDaysCount: completedDays,
                totalDays: plan.totalDays,
                completionRatio: completionRatio,
                nextIncompleteDayNumber: nextIncomplete,
                currentStreakDays: streak,
                startedAt: startedAt,
                lastReadAt: lastReadAt,
                completedAt: completedAt,
                lastCompletedDayAt: lastCompletedDayAt
            )
        }
    }

    public func loadPlanDays(planId: String) throws -> [AIBReadingPlanDay] {
        let catalog = try loadSeedCatalog()
        let decodedDays = catalog.daysByPlan[planId] ?? []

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

        return Self.buildDays(
            decodedDays: decodedDays,
            bookNames: catalog.bookNames,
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
        let catalog = try loadSeedCatalog()
        guard let day = catalog.daysByPlan[planId]?.first(where: { $0.dayNumber == dayNumber }) else {
            return
        }
        let timestamp = Int64(now.timeIntervalSince1970)

        try userWriter.write { db in
            if completed {
                try Self.ensureEnrolled(db, planId: planId, startedAt: timestamp)
                for entry in day.entries {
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
        let hasActive = (try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM plan_enrollments WHERE is_active != 0") ?? 0) > 0
        try db.execute(
            sql: """
            INSERT OR IGNORE INTO plan_enrollments (plan_id, started_at, is_active)
            VALUES (?, ?, ?)
            """,
            arguments: [planId, startedAt, hasActive ? 0 : 1]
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
        decodedDays: [DecodedPlanDay],
        bookNames: [String: String],
        completedKeys: Set<CompletionKey>
    ) -> [AIBReadingPlanDay] {
        decodedDays.map { raw in
            let readings = raw.entries.map { entry in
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
