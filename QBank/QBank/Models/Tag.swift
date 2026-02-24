import Foundation
import GRDB

struct Tag: Codable, Identifiable, Equatable {
    var id: Int64?
    var name: String
    var createdAt: String = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.string(from: Date())
    }()

    enum Columns: String, ColumnExpression {
        case id, name, createdAt = "created_at"
    }
}

extension Tag: FetchableRecord, MutablePersistableRecord {
    static let databaseTableName = "tags"

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case createdAt = "created_at"
    }

    mutating func didInsert(_ inserted: InsertionSuccess) {
        id = inserted.rowID
    }
}
