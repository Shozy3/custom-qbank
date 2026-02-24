import Foundation
import GRDB

// MARK: - Import DTO

/// Import DTO: matches the JSON import format.
struct QuestionImport: Codable {
    let questionText: String
    let correctAnswer: String
    var options: QuestionImportOptions?
    var questionType: String?
    var kind: String?
    var explanation: String?
    // New: explicit class + chapter fields
    var className: String?
    var chapter: String?
    // Legacy: "CLASS - CHAPTER" or just "CLASS"
    var deckName: String?
    var extra: String?
    var source: String?
    var tags: [String]?
    var estimatedMinutes: Int?
    var imageId: String?

    enum CodingKeys: String, CodingKey {
        case questionText = "question_text"
        case correctAnswer = "correct_answer"
        case options
        case questionType = "question_type"
        case kind
        case explanation
        case className = "class_name"
        case chapter
        case deckName = "deck_name"
        case extra
        case source
        case tags
        case estimatedMinutes = "estimated_minutes"
        case imageId = "image_id"
    }

    /// Resolve the (class name, chapter name) pair from available fields.
    /// Priority: class_name + chapter > deck_name parsing > defaults.
    func resolveClassAndChapter(
        defaultClassName: String = "ECE 422",
        defaultChapter: String = "General"
    ) -> (className: String, chapter: String) {
        // Prefer explicit class_name field
        let cls = className?.trimmingCharacters(in: .whitespaces) ?? ""
        let ch  = chapter?.trimmingCharacters(in: .whitespaces)  ?? ""
        if !cls.isEmpty {
            return (cls, ch.isEmpty ? defaultChapter : ch)
        }
        // Fall back to deck_name parsing
        if let dn = deckName {
            let trimmed = dn.trimmingCharacters(in: .whitespaces)
            if !trimmed.isEmpty {
                if trimmed.contains(" - ") {
                    let parts    = trimmed.components(separatedBy: " - ")
                    let parsedCls = parts[0].trimmingCharacters(in: .whitespaces)
                    let parsedCh  = parts.dropFirst().joined(separator: " - ").trimmingCharacters(in: .whitespaces)
                    return (parsedCls.isEmpty ? defaultClassName : parsedCls,
                            parsedCh.isEmpty  ? defaultChapter   : parsedCh)
                } else {
                    // deck_name is just a class name; use default chapter
                    return (trimmed, defaultChapter)
                }
            }
        }
        return (defaultClassName, defaultChapter)
    }
}

/// Handles options being either an array of strings or a single string (newline-separated).
enum QuestionImportOptions: Codable {
    case array([String])
    case string(String)

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let array = try? container.decode([String].self) {
            self = .array(array)
        } else if let string = try? container.decode(String.self) {
            self = .string(string)
        } else {
            self = .array([])
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .array(let arr): try container.encode(arr)
        case .string(let str): try container.encode(str)
        }
    }

    /// Normalize to a JSON array string for storage
    var normalized: String? {
        switch self {
        case .array(let arr):
            guard !arr.isEmpty else { return nil }
            return (try? JSONEncoder().encode(arr)).flatMap { String(data: $0, encoding: .utf8) }
        case .string(let str):
            guard !str.isEmpty else { return nil }
            let parts = str.components(separatedBy: "\n").filter { !$0.isEmpty }
            return (try? JSONEncoder().encode(parts)).flatMap { String(data: $0, encoding: .utf8) }
        }
    }
}

/// Wrapper for JSON files with { "questions": [...] } format
struct QuestionImportWrapper: Codable {
    let questions: [QuestionImport]
}

// MARK: - Repository

/// CRUD + upsert for questions; also handles card and tag creation in transactions.
struct QuestionRepository {
    let database: AppDatabase

    // MARK: - Read

    func fetchAll(deckId: Int64? = nil) throws -> [Question] {
        try database.dbWriter.read { db in
            var request = Question.all()
            if let deckId = deckId {
                request = request.filter(Question.Columns.deckId == deckId)
            }
            return try request.order(Question.Columns.id.desc).fetchAll(db)
        }
    }

    func fetch(id: Int64) throws -> Question? {
        try database.dbWriter.read { db in
            try Question.fetchOne(db, id: id)
        }
    }

    func fetchTags(questionId: Int64) throws -> [Tag] {
        try database.dbWriter.read { db in
            try Tag.fetchAll(db, sql: """
                SELECT tags.* FROM tags
                JOIN question_tags ON question_tags.tag_id = tags.id
                WHERE question_tags.question_id = ?
            """, arguments: [questionId])
        }
    }

    func fetchCount(deckId: Int64? = nil) throws -> Int {
        try database.dbWriter.read { db in
            if let deckId = deckId {
                return try Question.filter(Question.Columns.deckId == deckId).fetchCount(db)
            }
            return try Question.fetchCount(db)
        }
    }

    // MARK: - Write

    /// Full upsert: creates/finds deck by classId+chapterName, inserts/updates question, creates card, handles tags.
    @discardableResult
    func upsert(
        questionText: String,
        correctAnswer: String,
        options: String?,
        questionType: QuestionType = .multipleChoice,
        kind: QuestionKind = .memory,
        explanation: String? = nil,
        classId: Int64,
        chapterName: String = "General",
        extra: String? = nil,
        source: String? = nil,
        tags: [String] = [],
        estimatedMinutes: Int? = nil,
        existingId: Int64? = nil
    ) throws -> Int64 {
        try database.dbWriter.write { db in
            // 1. Get or create deck (chapter) within the class
            let deck: Deck
            if let existing = try Deck.filter(Deck.Columns.name == chapterName)
                .filter(Deck.Columns.classId == classId)
                .fetchOne(db) {
                deck = existing
            } else {
                var newDeck = Deck(classId: classId, name: chapterName)
                try newDeck.insert(db)
                deck = newDeck
            }

            guard let deckId = deck.id else {
                throw DatabaseError(message: "Failed to get deck ID")
            }

            // 2. Insert or update question
            let questionId: Int64
            if let existingId = existingId,
               var existing = try Question.fetchOne(db, id: existingId) {
                existing.deckId      = deckId
                existing.questionText  = questionText
                existing.questionType  = questionType
                existing.options       = options
                existing.correctAnswer = correctAnswer
                existing.explanation   = explanation
                existing.extra         = extra
                existing.source        = source
                existing.kind          = kind
                existing.estimatedMinutes = estimatedMinutes
                try existing.update(db)
                questionId = existingId
            } else {
                var question = Question(
                    deckId: deckId,
                    questionText: questionText,
                    questionType: questionType,
                    options: options,
                    correctAnswer: correctAnswer,
                    explanation: explanation,
                    extra: extra,
                    source: source,
                    kind: kind,
                    estimatedMinutes: estimatedMinutes
                )
                try question.insert(db)
                questionId = db.lastInsertedRowID
            }

            // 3. Ensure card exists
            try db.execute(sql: """
                INSERT OR IGNORE INTO cards (question_id, due_at, state, stability, difficulty,
                    elapsed_days, scheduled_days, learning_steps, reps, lapses)
                VALUES (?, CURRENT_TIMESTAMP, 'new', 0, 0, 0, 0, 0, 0, 0)
            """, arguments: [questionId])

            // 4. Re-link tags
            try db.execute(sql: "DELETE FROM question_tags WHERE question_id = ?", arguments: [questionId])
            for tagName in tags where !tagName.trimmingCharacters(in: .whitespaces).isEmpty {
                let trimmedName = tagName.trimmingCharacters(in: .whitespaces)
                try db.execute(sql: "INSERT OR IGNORE INTO tags (name) VALUES (?)", arguments: [trimmedName])
                let tagId = try Int64.fetchOne(db,
                    sql: "SELECT id FROM tags WHERE name = ?",
                    arguments: [trimmedName]
                )!
                try db.execute(sql: """
                    INSERT OR IGNORE INTO question_tags (question_id, tag_id) VALUES (?, ?)
                """, arguments: [questionId, tagId])
            }

            return questionId
        }
    }

    /// Bulk import from parsed JSON data. Returns count of imported questions.
    func importQuestions(
        _ items: [QuestionImport],
        defaultClassName: String = "ECE 422",
        defaultChapter: String = "General"
    ) throws -> Int {
        try database.dbWriter.write { db in
            var count = 0

            for item in items {
                let (resolvedClassName, resolvedChapter) = item.resolveClassAndChapter(
                    defaultClassName: defaultClassName,
                    defaultChapter: defaultChapter
                )

                // Get or create class
                let courseClass: CourseClass
                if let existing = try CourseClass.filter(CourseClass.Columns.name == resolvedClassName).fetchOne(db) {
                    courseClass = existing
                } else {
                    var newClass = CourseClass(name: resolvedClassName)
                    try newClass.insert(db)
                    courseClass = newClass
                }
                guard let classId = courseClass.id else { continue }

                // Get or create deck (chapter) within class
                let deck: Deck
                if let existing = try Deck.filter(Deck.Columns.name == resolvedChapter)
                    .filter(Deck.Columns.classId == classId)
                    .fetchOne(db) {
                    deck = existing
                } else {
                    var newDeck = Deck(classId: classId, name: resolvedChapter)
                    try newDeck.insert(db)
                    deck = newDeck
                }
                guard let deckId = deck.id else { continue }

                let qType = QuestionType(rawValue: item.questionType ?? "multiple_choice") ?? .multipleChoice
                let qKind = QuestionKind(rawValue: item.kind ?? "memory") ?? .memory

                var question = Question(
                    deckId: deckId,
                    questionText: item.questionText,
                    questionType: qType,
                    options: item.options?.normalized,
                    correctAnswer: item.correctAnswer,
                    explanation: item.explanation,
                    extra: item.extra,
                    source: item.source,
                    kind: qKind,
                    estimatedMinutes: item.estimatedMinutes,
                    imageId: item.imageId
                )
                try question.insert(db)
                let questionId = db.lastInsertedRowID

                try db.execute(sql: """
                    INSERT OR IGNORE INTO cards (question_id, due_at, state, stability, difficulty,
                        elapsed_days, scheduled_days, learning_steps, reps, lapses)
                    VALUES (?, CURRENT_TIMESTAMP, 'new', 0, 0, 0, 0, 0, 0, 0)
                """, arguments: [questionId])

                for tagName in (item.tags ?? []) where !tagName.trimmingCharacters(in: .whitespaces).isEmpty {
                    let trimmedName = tagName.trimmingCharacters(in: .whitespaces)
                    try db.execute(sql: "INSERT OR IGNORE INTO tags (name) VALUES (?)", arguments: [trimmedName])
                    let tagId = try Int64.fetchOne(db,
                        sql: "SELECT id FROM tags WHERE name = ?",
                        arguments: [trimmedName]
                    )!
                    try db.execute(sql: """
                        INSERT OR IGNORE INTO question_tags (question_id, tag_id) VALUES (?, ?)
                    """, arguments: [questionId, tagId])
                }

                count += 1
            }

            return count
        }
    }

    func delete(id: Int64) throws {
        try database.dbWriter.write { db in
            try db.execute(sql: "DELETE FROM question_tags WHERE question_id = ?", arguments: [id])
            try db.execute(sql: "DELETE FROM practice_logs WHERE question_id = ?", arguments: [id])
            let cardIds = try Int64.fetchAll(db,
                sql: "SELECT id FROM cards WHERE question_id = ?",
                arguments: [id]
            )
            for cId in cardIds {
                try db.execute(sql: "DELETE FROM review_logs WHERE card_id = ?", arguments: [cId])
            }
            try db.execute(sql: "DELETE FROM cards WHERE question_id = ?", arguments: [id])
            _ = try Question.deleteOne(db, id: id)
        }
    }

    // MARK: - Flag / Omit / Notes

    func flagQuestion(id: Int64) throws {
        try database.dbWriter.write { db in
            try db.execute(sql: "UPDATE questions SET is_flagged = 1 WHERE id = ?", arguments: [id])
        }
    }

    func unflagQuestion(id: Int64) throws {
        try database.dbWriter.write { db in
            try db.execute(sql: "UPDATE questions SET is_flagged = 0 WHERE id = ?", arguments: [id])
        }
    }

    func omitQuestion(id: Int64) throws {
        try database.dbWriter.write { db in
            try db.execute(sql: "UPDATE questions SET is_omitted = 1 WHERE id = ?", arguments: [id])
        }
    }

    func restoreQuestion(id: Int64) throws {
        try database.dbWriter.write { db in
            try db.execute(sql: "UPDATE questions SET is_omitted = 0 WHERE id = ?", arguments: [id])
        }
    }

    func updateNote(id: Int64, text: String) throws {
        try database.dbWriter.write { db in
            let value: String? = text.isEmpty ? nil : text
            try db.execute(sql: "UPDATE questions SET notes = ? WHERE id = ?", arguments: [value, id])
        }
    }

    func updateImageId(id: Int64, imageId: String?) throws {
        try database.dbWriter.write { db in
            try db.execute(sql: "UPDATE questions SET image_id = ? WHERE id = ?", arguments: [imageId, id])
        }
    }

    func fetchFlaggedQuestionIds() throws -> Set<Int64> {
        try database.dbWriter.read { db in
            let ids = try Int64.fetchAll(db, sql: "SELECT id FROM questions WHERE is_flagged = 1 AND is_omitted = 0")
            return Set(ids)
        }
    }

    // MARK: - Reset Progress

    /// Reset FSRS progress for a set of questions, returning their cards to "new" state.
    func resetProgress(for questionIds: [Int64]) throws {
        guard !questionIds.isEmpty else { return }
        try database.dbWriter.write { db in
            let placeholders = questionIds.map { _ in "?" }.joined(separator: ", ")
            let now = Card.dateString(from: Date())
            try db.execute(sql: """
                UPDATE cards SET
                    state = 'new',
                    stability = 0,
                    difficulty = 0,
                    elapsed_days = 0,
                    scheduled_days = 0,
                    learning_steps = 0,
                    reps = 0,
                    lapses = 0,
                    due_at = ?,
                    last_review = NULL,
                    updated_at = ?
                WHERE question_id IN (\(placeholders))
            """, arguments: StatementArguments([now, now] + questionIds.map { DatabaseValue(value: $0) }))
        }
    }

    // MARK: - Filtered Fetch (Exam Builder)

    /// Fetch questions matching a combination of filters. All non-omitted by default.
    func fetchAllFiltered(
        classId: Int64? = nil,
        deckId: Int64? = nil,
        tagNames: [String] = [],
        onlyFlagged: Bool = false,
        onlyUnused: Bool = false,
        onlyIncorrect: Bool = false
    ) throws -> [Question] {
        try database.dbWriter.read { db in
            var conditions: [String] = ["q.is_omitted = 0"]
            var args: [DatabaseValueConvertible] = []

            if let classId = classId {
                conditions.append("d.class_id = ?")
                args.append(classId)
            }
            if let deckId = deckId {
                conditions.append("q.deck_id = ?")
                args.append(deckId)
            }
            if onlyFlagged {
                conditions.append("q.is_flagged = 1")
            }
            if onlyUnused {
                conditions.append("""
                    q.id NOT IN (SELECT DISTINCT question_id FROM exam_answers)
                    AND q.id NOT IN (SELECT DISTINCT question_id FROM practice_logs)
                """)
            }
            if onlyIncorrect {
                conditions.append("""
                    q.id IN (SELECT DISTINCT question_id FROM exam_answers WHERE is_correct = 0 AND selected_answer IS NOT NULL)
                """)
            }

            var tagJoin = ""
            if !tagNames.isEmpty {
                tagJoin = """
                    JOIN question_tags qt ON qt.question_id = q.id
                    JOIN tags t ON t.id = qt.tag_id
                """
                let placeholders = tagNames.map { _ in "?" }.joined(separator: ", ")
                conditions.append("t.name IN (\(placeholders))")
                args.append(contentsOf: tagNames)
            }

            let whereClause = conditions.joined(separator: " AND ")
            let sql = """
                SELECT DISTINCT q.* FROM questions q
                JOIN decks d ON d.id = q.deck_id
                \(tagJoin)
                WHERE \(whereClause)
                ORDER BY q.id
            """

            return try Question.fetchAll(db, sql: sql, arguments: StatementArguments(args))
        }
    }
}
