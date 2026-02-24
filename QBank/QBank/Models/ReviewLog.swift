import Foundation
import GRDB

struct ReviewLog: Codable, Identifiable, Equatable {
    var id: Int64?
    var cardId: Int64
    var reviewedAt: String = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.string(from: Date())
    }()
    var outcome: String?
    var nextDueAt: String?

    enum Columns: String, ColumnExpression {
        case id
        case cardId = "card_id"
        case reviewedAt = "reviewed_at"
        case outcome
        case nextDueAt = "next_due_at"
    }
}

extension ReviewLog: FetchableRecord, MutablePersistableRecord {
    static let databaseTableName = "review_logs"

    enum CodingKeys: String, CodingKey {
        case id
        case cardId = "card_id"
        case reviewedAt = "reviewed_at"
        case outcome
        case nextDueAt = "next_due_at"
    }

    mutating func didInsert(_ inserted: InsertionSuccess) {
        id = inserted.rowID
    }
}
