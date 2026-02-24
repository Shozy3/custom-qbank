import Foundation
import GRDB

/// Repository for per-class formula / reference sheets.
struct FormulaSheetRepository {
    let database: AppDatabase

    /// Fetch the formula sheet for a class, creating an empty one if none exists.
    func fetchOrCreate(classId: Int64) throws -> FormulaSheet {
        try database.dbWriter.write { db in
            if let existing = try FormulaSheet
                .filter(FormulaSheet.Columns.classId == classId)
                .fetchOne(db) {
                return existing
            }
            var sheet = FormulaSheet(classId: classId, content: "")
            try sheet.insert(db)
            return sheet
        }
    }

    /// Update the content of a formula sheet.
    func update(id: Int64, content: String) throws {
        try database.dbWriter.write { db in
            let now = ISO8601DateFormatter().string(from: Date())
            try db.execute(sql: """
                UPDATE formula_sheets SET content = ?, updated_at = ? WHERE id = ?
            """, arguments: [content, now, id])
        }
    }

    /// Fetch formula sheet for a class (read-only, returns nil if none exists).
    func fetch(classId: Int64) throws -> FormulaSheet? {
        try database.dbWriter.read { db in
            try FormulaSheet
                .filter(FormulaSheet.Columns.classId == classId)
                .fetchOne(db)
        }
    }
}
