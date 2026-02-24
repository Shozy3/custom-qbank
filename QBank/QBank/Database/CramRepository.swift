import Foundation
import GRDB

/// Repository for Cram sessions: fetch questions by kind and log practice.
struct CramRepository {
    let database: AppDatabase

    /// Fetch all questions of a given kind (memory = Theory, practice = Practice).
    func fetchQuestions(kind: QuestionKind) throws -> [Question] {
        try database.dbWriter.read { db in
            try Question
                .filter(Question.Columns.kind == kind.rawValue)
                .filter(Question.Columns.isOmitted == false)
                .order(Question.Columns.id)
                .fetchAll(db)
        }
    }

    /// Fetch questions of a given kind for a specific deck.
    func fetchQuestions(kind: QuestionKind, deckId: Int64) throws -> [Question] {
        try database.dbWriter.read { db in
            try Question
                .filter(Question.Columns.kind == kind.rawValue)
                .filter(Question.Columns.deckId == deckId)
                .filter(Question.Columns.isOmitted == false)
                .order(Question.Columns.id)
                .fetchAll(db)
        }
    }

    /// Count of questions for a given kind.
    func questionCount(kind: QuestionKind) throws -> Int {
        try database.dbWriter.read { db in
            try Question
                .filter(Question.Columns.kind == kind.rawValue)
                .filter(Question.Columns.isOmitted == false)
                .fetchCount(db)
        }
    }

    /// Count of questions for a given kind restricted to a deck.
    func questionCount(kind: QuestionKind, deckId: Int64) throws -> Int {
        try database.dbWriter.read { db in
            try Question
                .filter(Question.Columns.kind == kind.rawValue)
                .filter(Question.Columns.deckId == deckId)
                .filter(Question.Columns.isOmitted == false)
                .fetchCount(db)
        }
    }

    /// Fetch questions of a given kind for all chapters in a class.
    func fetchQuestions(kind: QuestionKind, classId: Int64) throws -> [Question] {
        try database.dbWriter.read { db in
            try Question.fetchAll(db, sql: """
                SELECT questions.* FROM questions
                JOIN decks ON decks.id = questions.deck_id
                WHERE questions.kind = ? AND decks.class_id = ?
                AND questions.is_omitted = 0
                ORDER BY questions.id
            """, arguments: [kind.rawValue, classId])
        }
    }

    /// Count of questions of a given kind for all chapters in a class.
    func questionCount(kind: QuestionKind, classId: Int64) throws -> Int {
        try database.dbWriter.read { db in
            try Int.fetchOne(db, sql: """
                SELECT COUNT(*) FROM questions
                JOIN decks ON decks.id = questions.deck_id
                WHERE questions.kind = ? AND decks.class_id = ?
                AND questions.is_omitted = 0
            """, arguments: [kind.rawValue, classId]) ?? 0
        }
    }

    /// Log a practice attempt for a question.
    func logPractice(questionId: Int64) throws {
        try database.dbWriter.write { db in
            var log = PracticeLog(questionId: questionId)
            try log.insert(db)
        }
    }
}
