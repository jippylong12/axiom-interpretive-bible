import Foundation
import GRDB

public enum AIBDatabaseError: Error, Sendable, Equatable {
    case bundledSeedDatabaseNotFound
    case failedToCreateUserDatabaseDirectory(String)
}

/// Manages the two strictly separated offline SQLite databases:
/// 1. `seedReader`: read-only bundled `aib_seed.sqlite` (rebuilt cleanly on app updates).
/// 2. `userWriter`: writable `aib_user.sqlite` (bookmarks, highlights, reading plan progress).
public final class AIBDatabaseManager: Sendable {
    public let seedReader: any DatabaseReader
    public let userWriter: any DatabaseWriter
    public let seedPath: String
    public let userPath: String

    public init(seedPath: String? = nil, userPath: String? = nil) throws {
        let resolvedSeedPath: String
        if let seedPath {
            resolvedSeedPath = seedPath
        } else if let bundledURL = Bundle.module.url(forResource: "aib_seed", withExtension: "sqlite") {
            resolvedSeedPath = bundledURL.path
        } else {
            throw AIBDatabaseError.bundledSeedDatabaseNotFound
        }

        let resolvedUserPath: String
        if let userPath {
            resolvedUserPath = userPath
        } else {
            resolvedUserPath = try Self.defaultUserDatabasePath()
        }

        let userParentDir = URL(fileURLWithPath: resolvedUserPath).deletingLastPathComponent()
        do {
            try FileManager.default.createDirectory(at: userParentDir, withIntermediateDirectories: true)
        } catch {
            throw AIBDatabaseError.failedToCreateUserDatabaseDirectory(error.localizedDescription)
        }

        var seedConfig = Configuration()
        seedConfig.readonly = true
        seedConfig.label = "AIBSeedReadOnly"
        let seedQueue = try DatabaseQueue(path: resolvedSeedPath, configuration: seedConfig)

        var userConfig = Configuration()
        userConfig.label = "AIBUserWritable"
        userConfig.prepareDatabase { db in
            try db.execute(sql: "PRAGMA foreign_keys = ON")
            try db.execute(sql: "PRAGMA journal_mode = WAL")
        }
        let userQueue = try DatabaseQueue(path: resolvedUserPath, configuration: userConfig)

        try Self.makeMigrator().migrate(userQueue)

        self.seedPath = resolvedSeedPath
        self.userPath = resolvedUserPath
        self.seedReader = seedQueue
        self.userWriter = userQueue
    }

    public static func defaultUserDatabasePath() throws -> String {
        let appSupport = try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        return appSupport
            .appendingPathComponent("org.aibproject.ios", isDirectory: true)
            .appendingPathComponent("aib_user.sqlite", isDirectory: false)
            .path
    }

    public static func makeMigrator() -> DatabaseMigrator {
        var migrator = DatabaseMigrator()

        migrator.registerMigration("v1_initial_user_tables") { db in
            try db.execute(
                sql: """
                CREATE TABLE bookmarks (
                    id TEXT PRIMARY KEY,
                    edition_slug TEXT NOT NULL,
                    book_code TEXT NOT NULL,
                    chapter INTEGER NOT NULL,
                    verse INTEGER NOT NULL,
                    note TEXT NOT NULL DEFAULT '',
                    created_at INTEGER NOT NULL,
                    UNIQUE(edition_slug, book_code, chapter, verse)
                );

                CREATE INDEX idx_bookmarks_chapter
                    ON bookmarks(edition_slug, book_code, chapter);

                CREATE TABLE highlights (
                    id TEXT PRIMARY KEY,
                    edition_slug TEXT NOT NULL,
                    book_code TEXT NOT NULL,
                    chapter INTEGER NOT NULL,
                    verse INTEGER NOT NULL,
                    color_key TEXT NOT NULL,
                    updated_at INTEGER NOT NULL,
                    UNIQUE(edition_slug, book_code, chapter, verse)
                );

                CREATE INDEX idx_highlights_chapter
                    ON highlights(edition_slug, book_code, chapter);

                CREATE TABLE plan_enrollments (
                    plan_id TEXT PRIMARY KEY,
                    started_at INTEGER NOT NULL,
                    is_active INTEGER NOT NULL
                );

                CREATE TABLE plan_completed_readings (
                    plan_id TEXT NOT NULL,
                    day_number INTEGER NOT NULL,
                    book_code TEXT NOT NULL,
                    chapter INTEGER NOT NULL,
                    completed_at INTEGER NOT NULL,
                    PRIMARY KEY(plan_id, day_number, book_code, chapter)
                );
                """
            )
        }

        migrator.registerMigration("v2_span_highlights") { db in
            try db.execute(
                sql: """
                CREATE TABLE highlights_v2 (
                    id TEXT PRIMARY KEY,
                    edition_slug TEXT NOT NULL,
                    book_code TEXT NOT NULL,
                    chapter INTEGER NOT NULL,
                    verse INTEGER NOT NULL,
                    color_key TEXT NOT NULL,
                    start_char INTEGER,
                    end_char INTEGER,
                    snippet TEXT NOT NULL DEFAULT '',
                    updated_at INTEGER NOT NULL
                );

                INSERT INTO highlights_v2 (
                    id, edition_slug, book_code, chapter, verse,
                    color_key, start_char, end_char, snippet, updated_at
                )
                SELECT
                    id, edition_slug, book_code, chapter, verse,
                    color_key, NULL, NULL, '', updated_at
                FROM highlights;

                DROP TABLE highlights;
                ALTER TABLE highlights_v2 RENAME TO highlights;

                CREATE INDEX idx_highlights_chapter
                    ON highlights(edition_slug, book_code, chapter);
                """
            )
        }

        return migrator
    }
}
