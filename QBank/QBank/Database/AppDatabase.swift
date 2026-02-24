import Foundation
import GRDB

/// Central database class. Opens the SQLite database, runs migrations, and seeds initial data.
final class AppDatabase {
    let dbWriter: DatabaseWriter

    /// Create an AppDatabase that writes to the given DatabaseWriter (DatabaseQueue or DatabasePool).
    init(_ dbWriter: DatabaseWriter) throws {
        self.dbWriter = dbWriter
        try migrator.migrate(dbWriter)
    }

    /// Default on-disk database at ~/Library/Application Support/QBank/qbank.sqlite
    static func makeDefault() throws -> AppDatabase {
        let fileManager = FileManager.default
        let appSupportURL = try fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let directoryURL = appSupportURL.appendingPathComponent("QBank", isDirectory: true)
        try fileManager.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        let dbURL = directoryURL.appendingPathComponent("qbank.sqlite")
        let dbQueue = try DatabaseQueue(path: dbURL.path)
        return try AppDatabase(dbQueue)
    }

    /// In-memory database for testing
    static func makeEmpty() throws -> AppDatabase {
        let dbQueue = try DatabaseQueue(configuration: Configuration())
        return try AppDatabase(dbQueue)
    }

    // MARK: - Migrator

    private var migrator: DatabaseMigrator {
        var migrator = DatabaseMigrator()

        #if DEBUG
        migrator.eraseDatabaseOnSchemaChange = true
        #endif

        migrator.registerMigration("v1") { db in
            // -- Decks
            try db.execute(sql: """
                CREATE TABLE decks (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    name TEXT NOT NULL UNIQUE,
                    created_at TEXT NOT NULL DEFAULT (CURRENT_TIMESTAMP)
                )
            """)

            // -- Questions
            try db.execute(sql: """
                CREATE TABLE questions (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    deck_id INTEGER NOT NULL REFERENCES decks(id),
                    question_text TEXT NOT NULL,
                    question_type TEXT NOT NULL,
                    options TEXT,
                    correct_answer TEXT NOT NULL,
                    explanation TEXT,
                    created_at TEXT NOT NULL DEFAULT (CURRENT_TIMESTAMP),
                    extra TEXT,
                    source TEXT,
                    kind TEXT NOT NULL DEFAULT 'memory',
                    estimated_minutes INTEGER
                )
            """)

            // -- Cards (FSRS fields)
            try db.execute(sql: """
                CREATE TABLE cards (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    question_id INTEGER NOT NULL UNIQUE REFERENCES questions(id),
                    due_at TEXT NOT NULL DEFAULT (CURRENT_TIMESTAMP),
                    state TEXT NOT NULL DEFAULT 'new',
                    stability REAL NOT NULL DEFAULT 0,
                    difficulty REAL NOT NULL DEFAULT 0,
                    elapsed_days INTEGER NOT NULL DEFAULT 0,
                    scheduled_days INTEGER NOT NULL DEFAULT 0,
                    learning_steps INTEGER NOT NULL DEFAULT 0,
                    reps INTEGER NOT NULL DEFAULT 0,
                    lapses INTEGER NOT NULL DEFAULT 0,
                    last_review TEXT,
                    created_at TEXT NOT NULL DEFAULT (CURRENT_TIMESTAMP),
                    updated_at TEXT NOT NULL DEFAULT (CURRENT_TIMESTAMP)
                )
            """)

            // -- Tags
            try db.execute(sql: """
                CREATE TABLE tags (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    name TEXT NOT NULL UNIQUE,
                    created_at TEXT NOT NULL DEFAULT (CURRENT_TIMESTAMP)
                )
            """)

            // -- Question-Tag junction
            try db.execute(sql: """
                CREATE TABLE question_tags (
                    question_id INTEGER NOT NULL REFERENCES questions(id),
                    tag_id INTEGER NOT NULL REFERENCES tags(id),
                    PRIMARY KEY (question_id, tag_id)
                )
            """)

            // -- Review logs (SRS)
            try db.execute(sql: """
                CREATE TABLE review_logs (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    card_id INTEGER NOT NULL REFERENCES cards(id),
                    reviewed_at TEXT NOT NULL DEFAULT (CURRENT_TIMESTAMP),
                    outcome TEXT,
                    next_due_at TEXT
                )
            """)

            // -- Practice logs (Cram)
            try db.execute(sql: """
                CREATE TABLE practice_logs (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    question_id INTEGER NOT NULL REFERENCES questions(id),
                    practiced_at TEXT NOT NULL DEFAULT (CURRENT_TIMESTAMP)
                )
            """)

            // -- Settings key-value store
            try db.execute(sql: """
                CREATE TABLE settings (
                    key TEXT PRIMARY KEY,
                    value TEXT NOT NULL
                )
            """)

            // -- Indexes
            try db.execute(sql: "CREATE INDEX idx_questions_deck_id ON questions(deck_id)")
            try db.execute(sql: "CREATE INDEX idx_questions_kind ON questions(kind)")
            try db.execute(sql: "CREATE INDEX idx_cards_due_at ON cards(due_at)")
            try db.execute(sql: "CREATE INDEX idx_question_tags_question_id ON question_tags(question_id)")
            try db.execute(sql: "CREATE INDEX idx_question_tags_tag_id ON question_tags(tag_id)")

            // -- Seed 5 placeholder decks (will be upgraded in v2)
            let deckNames = ["ECE 422", "CH E 243", "ECE 420", "ENG M 401", "CMPUT 204"]
            for name in deckNames {
                try db.execute(sql: "INSERT INTO decks (name) VALUES (?)", arguments: [name])
            }
        }

        migrator.registerMigration("v2") { db in
            // 1. Create classes table
            try db.execute(sql: """
                CREATE TABLE classes (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    name TEXT NOT NULL UNIQUE,
                    created_at TEXT NOT NULL DEFAULT (CURRENT_TIMESTAMP)
                )
            """)

            // 2. Seed 5 fixed classes
            let classNames = ["CMPUT 204", "CH E 243", "ECE 420", "ECE 422", "ENG M 401"]
            for name in classNames {
                try db.execute(sql: "INSERT INTO classes (name) VALUES (?)", arguments: [name])
            }

            // 3. Create new decks table with class_id (NOT NULL) and UNIQUE(class_id, name).
            //    We don't ALTER the old table in-place because the old table has UNIQUE(name)
            //    which would fire when multiple decks are renamed to "General".
            try db.execute(sql: """
                CREATE TABLE decks_v2 (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    class_id INTEGER NOT NULL REFERENCES classes(id),
                    name TEXT NOT NULL,
                    created_at TEXT NOT NULL DEFAULT (CURRENT_TIMESTAMP),
                    UNIQUE (class_id, name)
                )
            """)

            // 4. Read old decks and resolve each to (classId, chapterName), then insert into decks_v2.
            //    Old seeded deck names are exactly the class names like "ECE 422".
            let existingDecks = try Row.fetchAll(db, sql: "SELECT id, name, created_at FROM decks")
            for row in existingDecks {
                let deckId: Int64 = row["id"]
                let deckName: String = row["name"]
                let createdAt: String = row["created_at"]

                var resolvedClassId: Int64
                var resolvedChapter: String

                if let classRow = try Row.fetchOne(db, sql: "SELECT id FROM classes WHERE name = ?", arguments: [deckName]) {
                    // Deck name exactly matches a class → "General" chapter
                    resolvedClassId = classRow["id"]
                    resolvedChapter = "General"
                } else if deckName.contains(" - ") {
                    // Parse "CLASS - CHAPTER" format
                    let parts = deckName.components(separatedBy: " - ")
                    let className = parts[0].trimmingCharacters(in: .whitespaces)
                    let chapterName = parts.dropFirst().joined(separator: " - ").trimmingCharacters(in: .whitespaces)
                    try db.execute(sql: "INSERT OR IGNORE INTO classes (name) VALUES (?)", arguments: [className])
                    let classRow = try Row.fetchOne(db, sql: "SELECT id FROM classes WHERE name = ?", arguments: [className])!
                    resolvedClassId = classRow["id"]
                    resolvedChapter = chapterName
                } else {
                    // Default: assign to ECE 422
                    let classRow = try Row.fetchOne(db, sql: "SELECT id FROM classes WHERE name = 'ECE 422'")!
                    resolvedClassId = classRow["id"]
                    resolvedChapter = deckName
                }

                // INSERT OR IGNORE so duplicate (class_id, chapter) pairs are skipped
                try db.execute(sql: """
                    INSERT OR IGNORE INTO decks_v2 (id, class_id, name, created_at)
                    VALUES (?, ?, ?, ?)
                """, arguments: [deckId, resolvedClassId, resolvedChapter, createdAt])
            }

            // 5. Drop old table and rename new one
            try db.execute(sql: "DROP TABLE decks")
            try db.execute(sql: "ALTER TABLE decks_v2 RENAME TO decks")

            // 6. Add class_id index
            try db.execute(sql: "CREATE INDEX idx_decks_class_id ON decks(class_id)")
        }

        migrator.registerMigration("v3") { db in
            // 1. New columns on questions
            try db.execute(sql: "ALTER TABLE questions ADD COLUMN is_flagged INTEGER NOT NULL DEFAULT 0")
            try db.execute(sql: "ALTER TABLE questions ADD COLUMN is_omitted INTEGER NOT NULL DEFAULT 0")
            try db.execute(sql: "ALTER TABLE questions ADD COLUMN notes TEXT")
            try db.execute(sql: "ALTER TABLE questions ADD COLUMN image_id TEXT")

            // 2. Exam sessions
            try db.execute(sql: """
                CREATE TABLE exam_sessions (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    title TEXT NOT NULL,
                    created_at TEXT NOT NULL DEFAULT (CURRENT_TIMESTAMP),
                    time_limit_seconds INTEGER NOT NULL DEFAULT 0,
                    time_used_seconds INTEGER NOT NULL DEFAULT 0,
                    total_questions INTEGER NOT NULL,
                    correct_count INTEGER NOT NULL DEFAULT 0,
                    class_id INTEGER REFERENCES classes(id),
                    filter_config TEXT
                )
            """)

            // 3. Exam answers
            try db.execute(sql: """
                CREATE TABLE exam_answers (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    exam_session_id INTEGER NOT NULL REFERENCES exam_sessions(id) ON DELETE CASCADE,
                    question_id INTEGER NOT NULL REFERENCES questions(id) ON DELETE CASCADE,
                    selected_answer TEXT,
                    is_correct INTEGER NOT NULL DEFAULT 0,
                    is_flagged INTEGER NOT NULL DEFAULT 0,
                    time_spent_seconds INTEGER NOT NULL DEFAULT 0
                )
            """)

            // 4. Formula sheets
            try db.execute(sql: """
                CREATE TABLE formula_sheets (
                    id INTEGER PRIMARY KEY AUTOINCREMENT,
                    class_id INTEGER NOT NULL UNIQUE REFERENCES classes(id) ON DELETE CASCADE,
                    content TEXT NOT NULL DEFAULT '',
                    updated_at TEXT NOT NULL DEFAULT (CURRENT_TIMESTAMP)
                )
            """)

            // 5. Indexes
            try db.execute(sql: "CREATE INDEX idx_exam_answers_session ON exam_answers(exam_session_id)")
            try db.execute(sql: "CREATE INDEX idx_exam_answers_question ON exam_answers(question_id)")
            try db.execute(sql: "CREATE INDEX idx_questions_flagged ON questions(is_flagged)")
            try db.execute(sql: "CREATE INDEX idx_questions_omitted ON questions(is_omitted)")
        }

        migrator.registerMigration("v4") { db in
            // Prevent double-submission: each question may only appear once per exam session.
            try db.execute(sql: """
                CREATE UNIQUE INDEX IF NOT EXISTS idx_exam_answers_session_question
                ON exam_answers(exam_session_id, question_id)
            """)
        }

        return migrator
    }
}
