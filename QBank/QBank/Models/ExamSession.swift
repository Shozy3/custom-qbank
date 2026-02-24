import Foundation
import GRDB

// MARK: - ExamSession

/// A timed exam block: tracks score, timing, and filter configuration.
struct ExamSession: Codable, Identifiable, Equatable {
    var id: Int64?
    var title: String
    var createdAt: String = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.string(from: Date())
    }()
    var timeLimitSeconds: Int
    var timeUsedSeconds: Int
    var totalQuestions: Int
    var correctCount: Int
    var classId: Int64?
    var filterConfig: String?

    // MARK: - Computed

    var scorePercent: Double {
        guard totalQuestions > 0 else { return 0 }
        return Double(correctCount) / Double(totalQuestions)
    }

    var isPassed: Bool { scorePercent >= 0.6 }

    var formattedTimeUsed: String {
        Self.formatSeconds(timeUsedSeconds)
    }

    var formattedTimeLimit: String {
        timeLimitSeconds > 0 ? Self.formatSeconds(timeLimitSeconds) : "Untimed"
    }

    var createdDate: Date? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.date(from: createdAt)
    }

    private static func formatSeconds(_ s: Int) -> String {
        let m = s / 60
        let sec = s % 60
        return String(format: "%d:%02d", m, sec)
    }

    enum Columns: String, ColumnExpression {
        case id
        case title
        case createdAt = "created_at"
        case timeLimitSeconds = "time_limit_seconds"
        case timeUsedSeconds = "time_used_seconds"
        case totalQuestions = "total_questions"
        case correctCount = "correct_count"
        case classId = "class_id"
        case filterConfig = "filter_config"
    }
}

extension ExamSession: FetchableRecord, MutablePersistableRecord {
    static let databaseTableName = "exam_sessions"

    enum CodingKeys: String, CodingKey {
        case id
        case title
        case createdAt = "created_at"
        case timeLimitSeconds = "time_limit_seconds"
        case timeUsedSeconds = "time_used_seconds"
        case totalQuestions = "total_questions"
        case correctCount = "correct_count"
        case classId = "class_id"
        case filterConfig = "filter_config"
    }

    mutating func didInsert(_ inserted: InsertionSuccess) {
        id = inserted.rowID
    }
}
