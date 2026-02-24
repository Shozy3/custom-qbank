import Foundation
import GRDB

// MARK: - ExamAnswer

/// A single answer within an exam session.
struct ExamAnswer: Codable, Identifiable, Equatable {
    var id: Int64?
    var examSessionId: Int64
    var questionId: Int64
    var selectedAnswer: String?
    var isCorrect: Bool
    var isFlagged: Bool
    var timeSpentSeconds: Int

    enum Columns: String, ColumnExpression {
        case id
        case examSessionId = "exam_session_id"
        case questionId = "question_id"
        case selectedAnswer = "selected_answer"
        case isCorrect = "is_correct"
        case isFlagged = "is_flagged"
        case timeSpentSeconds = "time_spent_seconds"
    }
}

extension ExamAnswer: FetchableRecord, MutablePersistableRecord {
    static let databaseTableName = "exam_answers"

    enum CodingKeys: String, CodingKey {
        case id
        case examSessionId = "exam_session_id"
        case questionId = "question_id"
        case selectedAnswer = "selected_answer"
        case isCorrect = "is_correct"
        case isFlagged = "is_flagged"
        case timeSpentSeconds = "time_spent_seconds"
    }

    mutating func didInsert(_ inserted: InsertionSuccess) {
        id = inserted.rowID
    }
}
