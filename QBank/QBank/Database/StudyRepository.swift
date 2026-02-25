import Foundation
import GRDB

/// A card joined with its question, used for study sessions.
struct StudyCard: Equatable {
    var card: Card
    var question: Question
}

/// Repository for SRS study sessions: fetching due cards and saving reviews.
struct StudyRepository {
    let database: AppDatabase

    /// Fetch all cards that are due for review (due_at <= now), joined with their questions.
    func fetchDueCards() throws -> [StudyCard] {
        try database.dbWriter.read { db in
            let rows = try Row.fetchAll(db, sql: """
                SELECT cards.*, questions.*
                FROM cards
                JOIN questions ON questions.id = cards.question_id
                WHERE cards.due_at <= datetime('now')
                AND questions.is_omitted = 0
                ORDER BY cards.due_at ASC
            """)

            return try rows.map { row in
                let card = try Card(row: row.scopes["cards"] ?? row)
                let question = try Question(row: row.scopes["questions"] ?? row)
                return StudyCard(card: card, question: question)
            }
        }
    }

    /// Alternative: fetch due cards using standard GRDB decoding
    func fetchDueCardsList() throws -> [Card] {
        try database.dbWriter.read { db in
            try Card.fetchAll(db, sql: """
                SELECT cards.* FROM cards
                JOIN questions ON questions.id = cards.question_id
                WHERE cards.due_at <= datetime('now')
                AND questions.is_omitted = 0
                ORDER BY cards.due_at ASC
            """)
        }
    }

    /// Fetch due cards for a specific deck only.
    func fetchDueCardsList(deckId: Int64) throws -> [Card] {
        try database.dbWriter.read { db in
            try Card.fetchAll(db, sql: """
                SELECT cards.* FROM cards
                JOIN questions ON questions.id = cards.question_id
                WHERE cards.due_at <= datetime('now')
                AND questions.deck_id = ?
                AND questions.is_omitted = 0
                ORDER BY cards.due_at ASC
            """, arguments: [deckId])
        }
    }

    /// Due count for a specific deck.
    func dueCount(deckId: Int64) throws -> Int {
        try database.dbWriter.read { db in
            try Int.fetchOne(db, sql: """
                SELECT COUNT(*) FROM cards
                JOIN questions ON questions.id = cards.question_id
                WHERE cards.due_at <= datetime('now')
                AND questions.deck_id = ?
                AND questions.is_omitted = 0
            """, arguments: [deckId]) ?? 0
        }
    }

    /// Fetch the question for a given card
    func fetchQuestion(for card: Card) throws -> Question? {
        try database.dbWriter.read { db in
            try Question.fetchOne(db, id: card.questionId)
        }
    }

    /// Count of cards currently due
    func dueCount() throws -> Int {
        try database.dbWriter.read { db in
            try Int.fetchOne(db, sql: """
                SELECT COUNT(*) FROM cards
                JOIN questions ON questions.id = cards.question_id
                WHERE cards.due_at <= datetime('now')
                AND questions.is_omitted = 0
            """) ?? 0
        }
    }

    /// Get the next due date (for display when no cards are currently due)
    func nextDueDate() throws -> String? {
        try database.dbWriter.read { db in
            try String.fetchOne(db, sql: """
                SELECT due_at FROM cards
                WHERE due_at > datetime('now')
                ORDER BY due_at ASC
                LIMIT 1
            """)
        }
    }

    /// Fetch due cards for all chapters (decks) within a specific class.
    func fetchDueCardsList(classId: Int64) throws -> [Card] {
        try database.dbWriter.read { db in
            try Card.fetchAll(db, sql: """
                SELECT cards.* FROM cards
                JOIN questions ON questions.id = cards.question_id
                JOIN decks ON decks.id = questions.deck_id
                WHERE cards.due_at <= datetime('now')
                AND decks.class_id = ?
                AND questions.is_omitted = 0
                ORDER BY cards.due_at ASC
            """, arguments: [classId])
        }
    }

    /// Due count for all chapters within a specific class.
    func dueCount(classId: Int64) throws -> Int {
        try database.dbWriter.read { db in
            try Int.fetchOne(db, sql: """
                SELECT COUNT(*) FROM cards
                JOIN questions ON questions.id = cards.question_id
                JOIN decks ON decks.id = questions.deck_id
                WHERE cards.due_at <= datetime('now')
                AND decks.class_id = ?
                AND questions.is_omitted = 0
            """, arguments: [classId]) ?? 0
        }
    }

    /// Fetch due cards for a specific deck, joined with their questions.
    func fetchDueCards(deckId: Int64) throws -> [StudyCard] {
        try database.dbWriter.read { db in
            let rows = try Row.fetchAll(db, sql: """
                SELECT cards.*, questions.*
                FROM cards
                JOIN questions ON questions.id = cards.question_id
                WHERE cards.due_at <= datetime('now')
                AND questions.deck_id = ?
                AND questions.is_omitted = 0
                ORDER BY cards.due_at ASC
            """, arguments: [deckId])
            return try rows.map { row in
                let card = try Card(row: row.scopes["cards"] ?? row)
                let question = try Question(row: row.scopes["questions"] ?? row)
                return StudyCard(card: card, question: question)
            }
        }
    }

    /// Fetch due cards for all chapters within a specific class, joined with their questions.
    func fetchDueCards(classId: Int64) throws -> [StudyCard] {
        try database.dbWriter.read { db in
            let rows = try Row.fetchAll(db, sql: """
                SELECT cards.*, questions.*
                FROM cards
                JOIN questions ON questions.id = cards.question_id
                JOIN decks ON decks.id = questions.deck_id
                WHERE cards.due_at <= datetime('now')
                AND decks.class_id = ?
                AND questions.is_omitted = 0
                ORDER BY cards.due_at ASC
            """, arguments: [classId])
            return try rows.map { row in
                let card = try Card(row: row.scopes["cards"] ?? row)
                let question = try Question(row: row.scopes["questions"] ?? row)
                return StudyCard(card: card, question: question)
            }
        }
    }

    /// Save a review: update the card and insert a review log, in one transaction.
    func saveReview(card: Card, outcome: String) throws {
        guard let cardId = card.id else {
            throw DatabaseError(message: "Card has no ID — cannot save review.")
        }
        try database.dbWriter.write { db in
            var updatedCard = card
            updatedCard.updatedAt = Card.dateString(from: Date())
            try updatedCard.update(db)

            var log = ReviewLog(
                cardId: cardId,
                outcome: outcome,
                nextDueAt: card.dueAt
            )
            try log.insert(db)
        }
    }
}
