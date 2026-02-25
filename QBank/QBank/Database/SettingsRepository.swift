import Foundation
import GRDB

/// Key-value settings persisted in a `settings` table.
struct SettingsRepository {
    let database: AppDatabase

    // MARK: - Generic Get/Set

    func get(key: String) throws -> String? {
        try database.dbWriter.read { db in
            try String.fetchOne(db, sql: "SELECT value FROM settings WHERE key = ?", arguments: [key])
        }
    }

    func set(key: String, value: String) throws {
        try database.dbWriter.write { db in
            try db.execute(sql: """
                INSERT INTO settings (key, value) VALUES (?, ?)
                ON CONFLICT(key) DO UPDATE SET value = excluded.value
            """, arguments: [key, value])
        }
    }

    func delete(key: String) throws {
        try database.dbWriter.write { db in
            try db.execute(sql: "DELETE FROM settings WHERE key = ?", arguments: [key])
        }
    }

    // MARK: - Typed Helpers

    var defaultDeckId: Int64? {
        get { (try? get(key: "defaultDeckId")).flatMap { Int64($0) } }
    }

    func setDefaultDeckId(_ id: Int64?) throws {
        if let id = id {
            try set(key: "defaultDeckId", value: String(id))
        } else {
            try delete(key: "defaultDeckId")
        }
    }

    var dailyReminderEnabled: Bool {
        get { (try? get(key: "dailyReminderEnabled")) == "true" }
    }

    func setDailyReminderEnabled(_ enabled: Bool) throws {
        try set(key: "dailyReminderEnabled", value: enabled ? "true" : "false")
    }

    var autoSuggestRatingEnabled: Bool {
        get { (try? get(key: "autoSuggestRatingEnabled")).map { $0 == "true" } ?? true }
    }

    func setAutoSuggestRatingEnabled(_ enabled: Bool) throws {
        try set(key: "autoSuggestRatingEnabled", value: enabled ? "true" : "false")
    }

    /// Load full AppSettings struct
    func loadSettings() -> AppSettings {
        AppSettings(
            defaultDeckId: defaultDeckId,
            dailyReminderEnabled: dailyReminderEnabled,
            reminderHour: (try? get(key: "reminderHour")).flatMap { Int($0) } ?? 9,
            reminderMinute: (try? get(key: "reminderMinute")).flatMap { Int($0) } ?? 0,
            autoSuggestRatingEnabled: autoSuggestRatingEnabled
        )
    }

    /// Save full AppSettings struct
    func saveSettings(_ settings: AppSettings) throws {
        if let deckId = settings.defaultDeckId {
            try set(key: "defaultDeckId", value: String(deckId))
        } else {
            try delete(key: "defaultDeckId")
        }
        try set(key: "dailyReminderEnabled", value: settings.dailyReminderEnabled ? "true" : "false")
        try set(key: "reminderHour", value: String(settings.reminderHour))
        try set(key: "reminderMinute", value: String(settings.reminderMinute))
        try set(key: "autoSuggestRatingEnabled", value: settings.autoSuggestRatingEnabled ? "true" : "false")
    }
}
