import Foundation
import GRDB

/// A chapter within a CourseClass. Decks group questions by topic.
struct Deck: Codable, Identifiable, Equatable {
    var id: Int64?
    var classId: Int64
    var name: String
    var createdAt: String = Self.now()

    private static func now() -> String {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.string(from: Date())
    }

    enum Columns: String, ColumnExpression {
        case id, classId = "class_id", name, createdAt = "created_at"
    }
}

extension Deck: FetchableRecord, MutablePersistableRecord {
    static let databaseTableName = "decks"

    enum CodingKeys: String, CodingKey {
        case id
        case classId = "class_id"
        case name
        case createdAt = "created_at"
    }

    mutating func didInsert(_ inserted: InsertionSuccess) {
        id = inserted.rowID
    }
}
