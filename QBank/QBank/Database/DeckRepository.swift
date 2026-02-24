import Foundation
import GRDB

/// CRUD operations for chapter decks, grouped under CourseClass.
struct DeckRepository {
    let database: AppDatabase

    // MARK: - Read

    /// All chapters across all classes, ordered by name.
    func fetchAll() throws -> [Deck] {
        try database.dbWriter.read { db in
            try Deck.order(Deck.Columns.name).fetchAll(db)
        }
    }

    /// All chapters that belong to a specific class.
    func fetchAll(classId: Int64) throws -> [Deck] {
        try database.dbWriter.read { db in
            try Deck.filter(Deck.Columns.classId == classId)
                .order(Deck.Columns.name)
                .fetchAll(db)
        }
    }

    func fetch(id: Int64) throws -> Deck? {
        try database.dbWriter.read { db in
            try Deck.fetchOne(db, id: id)
        }
    }

    func fetchByName(_ name: String, classId: Int64) throws -> Deck? {
        try database.dbWriter.read { db in
            try Deck.filter(Deck.Columns.name == name)
                .filter(Deck.Columns.classId == classId)
                .fetchOne(db)
        }
    }

    func questionCount(deckId: Int64) throws -> Int {
        try database.dbWriter.read { db in
            try Question.filter(Question.Columns.deckId == deckId).fetchCount(db)
        }
    }

    // MARK: - Write

    @discardableResult
    func create(name: String, classId: Int64) throws -> Deck {
        try database.dbWriter.write { db in
            var deck = Deck(classId: classId, name: name)
            try deck.insert(db)
            return deck
        }
    }

    func update(_ deck: Deck) throws {
        try database.dbWriter.write { db in
            var d = deck
            try d.update(db)
        }
    }

    func delete(id: Int64) throws {
        try database.dbWriter.write { db in
            let questionIds = try Int64.fetchAll(db,
                sql: "SELECT id FROM questions WHERE deck_id = ?",
                arguments: [id]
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
            try db.execute(sql: "DELETE FROM questions WHERE deck_id = ?", arguments: [id])
            _ = try Deck.deleteOne(db, id: id)
        }
    }

    /// Get or create a chapter by (name, classId). Returns the deck with id.
    @discardableResult
    func getOrCreate(name: String, classId: Int64) throws -> Deck {
        try database.dbWriter.write { db in
            if let existing = try Deck.filter(Deck.Columns.name == name)
                .filter(Deck.Columns.classId == classId)
                .fetchOne(db) {
                return existing
            }
            var deck = Deck(classId: classId, name: name)
            try deck.insert(db)
            return deck
        }
    }
}
