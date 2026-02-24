import Foundation
import GRDB

/// CRUD operations for fixed course classes.
struct ClassRepository {
    let database: AppDatabase

    // MARK: - Read

    func fetchAll() throws -> [CourseClass] {
        try database.dbWriter.read { db in
            try CourseClass.order(CourseClass.Columns.name).fetchAll(db)
        }
    }

    func fetch(id: Int64) throws -> CourseClass? {
        try database.dbWriter.read { db in
            try CourseClass.fetchOne(db, id: id)
        }
    }

    func fetchByName(_ name: String) throws -> CourseClass? {
        try database.dbWriter.read { db in
            try CourseClass.filter(CourseClass.Columns.name == name).fetchOne(db)
        }
    }

    // MARK: - Write

    /// Get existing class by name, or insert a new one.
    @discardableResult
    func getOrCreate(name: String) throws -> CourseClass {
        try database.dbWriter.write { db in
            if let existing = try CourseClass.filter(CourseClass.Columns.name == name).fetchOne(db) {
                return existing
            }
            var cls = CourseClass(name: name)
            try cls.insert(db)
            return cls
        }
    }

    @discardableResult
    func create(name: String) throws -> CourseClass {
        try database.dbWriter.write { db in
            var cls = CourseClass(name: name)
            try cls.insert(db)
            return cls
        }
    }

    /// Delete a class and cascade-delete all its chapters, questions, cards, and logs.
    func delete(id: Int64) throws {
        try database.dbWriter.write { db in
            let deckIds = try Int64.fetchAll(db,
                sql: "SELECT id FROM decks WHERE class_id = ?",
                arguments: [id]
            )
            for deckId in deckIds {
                let questionIds = try Int64.fetchAll(db,
                    sql: "SELECT id FROM questions WHERE deck_id = ?",
                    arguments: [deckId]
                )
                for qId in questionIds {
                    try db.execute(sql: "DELETE FROM question_tags WHERE question_id = ?", arguments: [qId])
                    try db.execute(sql: "DELETE FROM practice_logs WHERE question_id = ?", arguments: [qId])
                    let cardIds = try Int64.fetchAll(db,
                        sql: "SELECT id FROM cards WHERE question_id = ?",
                        arguments: [qId]
                    )
                    for cId in cardIds {
                        try db.execute(sql: "DELETE FROM review_logs WHERE card_id = ?", arguments: [cId])
                    }
                    try db.execute(sql: "DELETE FROM cards WHERE question_id = ?", arguments: [qId])
                }
                try db.execute(sql: "DELETE FROM questions WHERE deck_id = ?", arguments: [deckId])
            }
            try db.execute(sql: "DELETE FROM decks WHERE class_id = ?", arguments: [id])
            _ = try CourseClass.deleteOne(db, id: id)
        }
    }
}
