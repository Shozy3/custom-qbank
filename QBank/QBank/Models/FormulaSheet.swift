import Foundation
import GRDB

// MARK: - FormulaSheet

/// Per-class reference / formula sheet content (LaTeX/Markdown).
struct FormulaSheet: Codable, Identifiable, Equatable {
    var id: Int64?
    var classId: Int64
    var content: String
    var updatedAt: String = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.string(from: Date())
    }()

    enum Columns: String, ColumnExpression {
        case id
        case classId = "class_id"
        case content
        case updatedAt = "updated_at"
    }
}

extension FormulaSheet: FetchableRecord, MutablePersistableRecord {
    static let databaseTableName = "formula_sheets"

    enum CodingKeys: String, CodingKey {
        case id
        case classId = "class_id"
        case content
        case updatedAt = "updated_at"
    }

    mutating func didInsert(_ inserted: InsertionSuccess) {
        id = inserted.rowID
    }
}
