import Foundation
import GRDB

/// A fixed course class (e.g. "ECE 422") that owns a collection of chapter decks.
struct CourseClass: Codable, Identifiable, Equatable {
    var id: Int64?
    var name: String
    var createdAt: String = Self.now()

    private static func now() -> String {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.string(from: Date())
    }

    enum Columns: String, ColumnExpression {
        case id, name, createdAt = "created_at"
    }
}

extension CourseClass: FetchableRecord, MutablePersistableRecord {
    static let databaseTableName = "classes"

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case createdAt = "created_at"
    }

    mutating func didInsert(_ inserted: InsertionSuccess) {
        id = inserted.rowID
    }
}
