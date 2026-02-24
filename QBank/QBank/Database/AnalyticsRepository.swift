import Foundation
import GRDB

/// Tag performance data for analytics
struct TagPerformance: Identifiable {
    let id: String // tag name
    let tagName: String
    let pct: Double
    let total: Int
}

/// Class performance data for analytics
struct ClassPerformance: Identifiable {
    let id: Int64
    let className: String
    let pct: Double
    let total: Int
}

/// Daily score data point for trend charts
struct DailyScore: Identifiable {
    let id: String  // date string
    let date: String
    let pct: Double
}

/// Daily review count for heatmap
struct DailyReviewCount: Identifiable {
    let id: String // date string yyyy-MM-dd
    let date: String
    let count: Int
}

/// Deck health info for dashboard
struct DeckHealth: Identifiable {
    let id: Int64
    let name: String
    let totalCards: Int
    let dueCards: Int
    let masteredCards: Int

    /// Ratio of mastered to total (0.0 to 1.0)
    var healthRatio: Double {
        guard totalCards > 0 else { return 1.0 }
        return Double(masteredCards) / Double(totalCards)
    }
}

/// Tag average time data
struct TagAvgTime: Identifiable {
    let id: String
    let tagName: String
    let avgSeconds: Double
}

/// Analytics repository for Home dashboard widgets.
struct AnalyticsRepository {
    let database: AppDatabase

    /// Per-deck health: total cards, due cards, mastered cards (state = 'review' with reps > 0).
    func deckHealth() throws -> [DeckHealth] {
        try database.dbWriter.read { db in
            try Row.fetchAll(db, sql: """
                SELECT
                    d.id,
                    d.name,
                    COUNT(c.id) AS total_cards,
                    SUM(CASE WHEN c.due_at <= datetime('now') THEN 1 ELSE 0 END) AS due_cards,
                    SUM(CASE WHEN c.state = 'review' AND c.reps > 0 THEN 1 ELSE 0 END) AS mastered_cards
                FROM decks d
                LEFT JOIN questions q ON q.deck_id = d.id
                LEFT JOIN cards c ON c.question_id = q.id
                GROUP BY d.id, d.name
                ORDER BY d.name
            """).map { row in
                DeckHealth(
                    id: row["id"],
                    name: row["name"],
                    totalCards: row["total_cards"],
                    dueCards: row["due_cards"],
                    masteredCards: row["mastered_cards"]
                )
            }
        }
    }

    /// Review counts per day for the last N days (for heatmap). Returns date string -> count.
    func reviewCountsPerDay(days: Int = 365) throws -> [DailyReviewCount] {
        try database.dbWriter.read { db in
            try Row.fetchAll(db, sql: """
                SELECT DATE(reviewed_at) AS review_date, COUNT(*) AS cnt
                FROM review_logs
                WHERE reviewed_at >= datetime('now', ?)
                GROUP BY DATE(reviewed_at)
                ORDER BY review_date
            """, arguments: ["-\(days) days"]).map { row in
                let dateStr: String = row["review_date"]
                let count: Int = row["cnt"]
                return DailyReviewCount(id: dateStr, date: dateStr, count: count)
            }
        }
    }

    /// Total reviews today
    func reviewsToday() throws -> Int {
        try database.dbWriter.read { db in
            try Int.fetchOne(db, sql: """
                SELECT COUNT(*) FROM review_logs
                WHERE DATE(reviewed_at) = DATE('now')
            """) ?? 0
        }
    }

    /// Total practice sessions today
    func practiceToday() throws -> Int {
        try database.dbWriter.read { db in
            try Int.fetchOne(db, sql: """
                SELECT COUNT(*) FROM practice_logs
                WHERE DATE(practiced_at) = DATE('now')
            """) ?? 0
        }
    }

    /// Total questions in the database
    func totalQuestions() throws -> Int {
        try database.dbWriter.read { db in
            try Question.fetchCount(db)
        }
    }

    /// Total decks
    func totalDecks() throws -> Int {
        try database.dbWriter.read { db in
            try Deck.fetchCount(db)
        }
    }

    // MARK: - Exam Analytics

    /// Percent correct per tag across all exam answers.
    func percentCorrectByTag() throws -> [TagPerformance] {
        try database.dbWriter.read { db in
            try Row.fetchAll(db, sql: """
                SELECT t.name AS tag_name,
                       COUNT(*) AS total,
                       SUM(CASE WHEN ea.is_correct = 1 THEN 1 ELSE 0 END) AS correct
                FROM exam_answers ea
                JOIN question_tags qt ON qt.question_id = ea.question_id
                JOIN tags t ON t.id = qt.tag_id
                WHERE ea.selected_answer IS NOT NULL
                GROUP BY t.name
                ORDER BY tag_name
            """).map { row in
                let name: String = row["tag_name"]
                let total: Int = row["total"]
                let correct: Int = row["correct"]
                return TagPerformance(
                    id: name,
                    tagName: name,
                    pct: total > 0 ? Double(correct) / Double(total) : 0,
                    total: total
                )
            }
        }
    }

    /// Percent correct per class across all exam answers.
    func percentCorrectByClass() throws -> [ClassPerformance] {
        try database.dbWriter.read { db in
            try Row.fetchAll(db, sql: """
                SELECT c.id AS class_id, c.name AS class_name,
                       COUNT(*) AS total,
                       SUM(CASE WHEN ea.is_correct = 1 THEN 1 ELSE 0 END) AS correct
                FROM exam_answers ea
                JOIN questions q ON q.id = ea.question_id
                JOIN decks d ON d.id = q.deck_id
                JOIN classes c ON c.id = d.class_id
                WHERE ea.selected_answer IS NOT NULL
                GROUP BY c.id, c.name
                ORDER BY class_name
            """).map { row in
                let classId: Int64 = row["class_id"]
                let name: String = row["class_name"]
                let total: Int = row["total"]
                let correct: Int = row["correct"]
                return ClassPerformance(
                    id: classId,
                    className: name,
                    pct: total > 0 ? Double(correct) / Double(total) : 0,
                    total: total
                )
            }
        }
    }

    /// Tags where the user scores below the given threshold (weak areas).
    func weakAreas(threshold: Double = 0.60) throws -> [TagPerformance] {
        let all = try percentCorrectByTag()
        return all.filter { $0.pct < threshold && $0.total >= 3 }
            .sorted { $0.pct < $1.pct }
    }

    /// Overall percent correct across all exam answers.
    func overallPercentCorrect() throws -> Double {
        try database.dbWriter.read { db in
            let row = try Row.fetchOne(db, sql: """
                SELECT COUNT(*) AS total,
                       SUM(CASE WHEN is_correct = 1 THEN 1 ELSE 0 END) AS correct
                FROM exam_answers
                WHERE selected_answer IS NOT NULL
            """)
            let total = row?["total"] as? Int ?? 0
            let correct = row?["correct"] as? Int ?? 0
            guard total > 0 else { return 0 }
            return Double(correct) / Double(total)
        }
    }

    /// Rolling score trend: per-exam-day % correct over the last N days.
    func rollingScoreTrend(days: Int = 30) throws -> [DailyScore] {
        try database.dbWriter.read { db in
            try Row.fetchAll(db, sql: """
                SELECT DATE(es.created_at) AS exam_date,
                       SUM(es.correct_count) AS correct,
                       SUM(es.total_questions) AS total
                FROM exam_sessions es
                WHERE es.created_at >= datetime('now', ?)
                GROUP BY DATE(es.created_at)
                ORDER BY exam_date
            """, arguments: ["-\(days) days"]).map { row in
                let date: String = row["exam_date"]
                let total: Int = row["total"]
                let correct: Int = row["correct"]
                return DailyScore(
                    id: date,
                    date: date,
                    pct: total > 0 ? Double(correct) / Double(total) : 0
                )
            }
        }
    }

    /// Average time per question by tag (for "slowest topics").
    func averageTimeByTag() throws -> [TagAvgTime] {
        try database.dbWriter.read { db in
            try Row.fetchAll(db, sql: """
                SELECT t.name AS tag_name,
                       AVG(ea.time_spent_seconds) AS avg_time
                FROM exam_answers ea
                JOIN question_tags qt ON qt.question_id = ea.question_id
                JOIN tags t ON t.id = qt.tag_id
                WHERE ea.time_spent_seconds > 0
                GROUP BY t.name
                ORDER BY avg_time DESC
            """).map { row in
                let name: String = row["tag_name"]
                let avg: Double = row["avg_time"]
                return TagAvgTime(id: name, tagName: name, avgSeconds: avg)
            }
        }
    }

    /// Fetch all exam sessions (most recent first).
    func examHistory() throws -> [ExamSession] {
        try database.dbWriter.read { db in
            try ExamSession
                .order(ExamSession.Columns.createdAt.desc)
                .fetchAll(db)
        }
    }
}
