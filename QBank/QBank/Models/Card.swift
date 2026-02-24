import Foundation
import GRDB

// MARK: - Card State
enum CardState: String, Codable, CaseIterable, DatabaseValueConvertible {
    case new = "new"
    case learning = "learning"
    case review = "review"
    case relearning = "relearning"
}

// MARK: - Card Model (includes FSRS fields)
struct Card: Codable, Identifiable, Equatable {
    var id: Int64?
    var questionId: Int64
    var dueAt: String
    var state: CardState
    var stability: Double
    var difficulty: Double
    var elapsedDays: Int
    var scheduledDays: Int
    var learningSteps: Int
    var reps: Int
    var lapses: Int
    var lastReview: String?
    var createdAt: String = Card.dateString(from: Date())
    var updatedAt: String = Card.dateString(from: Date())

    enum Columns: String, ColumnExpression {
        case id
        case questionId = "question_id"
        case dueAt = "due_at"
        case state
        case stability
        case difficulty
        case elapsedDays = "elapsed_days"
        case scheduledDays = "scheduled_days"
        case learningSteps = "learning_steps"
        case reps
        case lapses
        case lastReview = "last_review"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    /// Parse dueAt string to Date
    var dueDate: Date? {
        Card.dateFormatter.date(from: dueAt)
    }

    /// Parse lastReview string to Date
    var lastReviewDate: Date? {
        guard let lastReview = lastReview else { return nil }
        return Card.dateFormatter.date(from: lastReview)
    }

    static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        f.timeZone = TimeZone(identifier: "UTC")
        return f
    }()

    static func dateString(from date: Date) -> String {
        dateFormatter.string(from: date)
    }
}

extension Card: FetchableRecord, MutablePersistableRecord {
    static let databaseTableName = "cards"

    enum CodingKeys: String, CodingKey {
        case id
        case questionId = "question_id"
        case dueAt = "due_at"
        case state
        case stability
        case difficulty
        case elapsedDays = "elapsed_days"
        case scheduledDays = "scheduled_days"
        case learningSteps = "learning_steps"
        case reps
        case lapses
        case lastReview = "last_review"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    mutating func didInsert(_ inserted: InsertionSuccess) {
        id = inserted.rowID
    }
}
