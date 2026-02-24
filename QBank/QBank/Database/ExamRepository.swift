import Foundation
import GRDB

/// Repository for exam sessions and answers.
struct ExamRepository {
    let database: AppDatabase

    // MARK: - Sessions

    /// Create a new exam session and return it with the assigned ID.
    @discardableResult
    func createSession(
        title: String,
        timeLimitSeconds: Int,
        totalQuestions: Int,
        classId: Int64? = nil,
        filterConfig: String? = nil
    ) throws -> ExamSession {
        try database.dbWriter.write { db in
            var session = ExamSession(
                title: title,
                timeLimitSeconds: timeLimitSeconds,
                timeUsedSeconds: 0,
                totalQuestions: totalQuestions,
                correctCount: 0,
                classId: classId,
                filterConfig: filterConfig
            )
            try session.insert(db)
            return session
        }
    }

    /// Finalize an exam session with the actual time used and correct count.
    func finalizeSession(id: Int64, timeUsedSeconds: Int, correctCount: Int) throws {
        try database.dbWriter.write { db in
            try db.execute(sql: """
                UPDATE exam_sessions
                SET time_used_seconds = ?, correct_count = ?
                WHERE id = ?
            """, arguments: [timeUsedSeconds, correctCount, id])
        }
    }

    /// Fetch a session by ID.
    func fetchSession(id: Int64) throws -> ExamSession? {
        try database.dbWriter.read { db in
            try ExamSession.fetchOne(db, id: id)
        }
    }

    /// Fetch all exam sessions, most recent first.
    func fetchSessionHistory() throws -> [ExamSession] {
        try database.dbWriter.read { db in
            try ExamSession
                .order(ExamSession.Columns.createdAt.desc)
                .fetchAll(db)
        }
    }

    /// Count of all exam sessions — used for auto-naming.
    func sessionCount(classId: Int64? = nil) throws -> Int {
        try database.dbWriter.read { db in
            if let classId = classId {
                return try ExamSession
                    .filter(ExamSession.Columns.classId == classId)
                    .fetchCount(db)
            }
            return try ExamSession.fetchCount(db)
        }
    }

    /// Delete an exam session and its answers (CASCADE handles answers).
    func deleteSession(id: Int64) throws {
        try database.dbWriter.write { db in
            _ = try ExamSession.deleteOne(db, id: id)
        }
    }

    // MARK: - Answers

    /// Save a single exam answer.
    @discardableResult
    func saveAnswer(_ answer: ExamAnswer) throws -> ExamAnswer {
        try database.dbWriter.write { db in
            var a = answer
            try a.insert(db)
            return a
        }
    }

    /// Batch-save all answers for a session.
    func saveAnswers(_ answers: [ExamAnswer]) throws {
        try database.dbWriter.write { db in
            for var answer in answers {
                try answer.insert(db)
            }
        }
    }

    /// Fetch all answers for a session, ordered by insertion id for deterministic replay.
    func fetchAnswers(for sessionId: Int64) throws -> [ExamAnswer] {
        try database.dbWriter.read { db in
            try ExamAnswer
                .filter(ExamAnswer.Columns.examSessionId == sessionId)
                .order(ExamAnswer.Columns.id)
                .fetchAll(db)
        }
    }

    // MARK: - Question Filters

    /// IDs of questions the user has answered incorrectly in any exam.
    func fetchIncorrectQuestionIds() throws -> Set<Int64> {
        try database.dbWriter.read { db in
            let ids = try Int64.fetchAll(db, sql: """
                SELECT DISTINCT question_id FROM exam_answers
                WHERE is_correct = 0 AND selected_answer IS NOT NULL
            """)
            return Set(ids)
        }
    }

    /// IDs of questions never seen in any exam or cram practice session.
    func fetchUnusedQuestionIds() throws -> Set<Int64> {
        try database.dbWriter.read { db in
            let ids = try Int64.fetchAll(db, sql: """
                SELECT q.id FROM questions q
                WHERE q.is_omitted = 0
                AND q.id NOT IN (SELECT DISTINCT question_id FROM exam_answers)
                AND q.id NOT IN (SELECT DISTINCT question_id FROM practice_logs)
            """)
            return Set(ids)
        }
    }

    // MARK: - Flagging (persistent, on questions table)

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

    func toggleFlag(questionId: Int64) throws -> Bool {
        try database.dbWriter.write { db in
            let current = try Bool.fetchOne(db,
                sql: "SELECT is_flagged FROM questions WHERE id = ?",
                arguments: [questionId]
            ) ?? false
            let newValue = !current
            try db.execute(sql: "UPDATE questions SET is_flagged = ? WHERE id = ?",
                           arguments: [newValue, questionId])
            return newValue
        }
    }
}
