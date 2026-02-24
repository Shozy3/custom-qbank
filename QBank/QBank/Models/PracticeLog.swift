import Foundation
import GRDB

struct PracticeLog: Codable, Identifiable, Equatable {
    var id: Int64?
    var questionId: Int64
    var practicedAt: String = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.string(from: Date())
    }()

    enum Columns: String, ColumnExpression {
        case id
        case questionId = "question_id"
        case practicedAt = "practiced_at"
    }
}

extension PracticeLog: FetchableRecord, MutablePersistableRecord {
    static let databaseTableName = "practice_logs"

    enum CodingKeys: String, CodingKey {
        case id
        case questionId = "question_id"
        case practicedAt = "practiced_at"
    }

    mutating func didInsert(_ inserted: InsertionSuccess) {
        id = inserted.rowID
    }
}
