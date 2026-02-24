import Foundation
import GRDB

// MARK: - Question Kind
enum QuestionKind: String, Codable, CaseIterable, DatabaseValueConvertible {
    case memory = "memory"
    case practice = "practice"

    var displayName: String {
        switch self {
        case .memory: return "Theory"
        case .practice: return "Practice"
        }
    }
}

// MARK: - Question Type
enum QuestionType: String, Codable, CaseIterable, DatabaseValueConvertible {
    case multipleChoice = "multiple_choice"
    case shortAnswer = "short_answer"
    case cloze = "cloze"
    case numeric = "numeric"
    case multiStep = "multi_step"

    var displayName: String {
        switch self {
        case .multipleChoice: return "Multiple Choice"
        case .shortAnswer: return "Short Answer"
        case .cloze: return "Cloze"
        case .numeric: return "Numeric"
        case .multiStep: return "Multi-Step"
        }
    }
}

// MARK: - Question Model
struct Question: Codable, Identifiable, Equatable {
    var id: Int64?
    var deckId: Int64
    var questionText: String
    var questionType: QuestionType
    var options: String?
    var correctAnswer: String
    var explanation: String?
    var createdAt: String = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.string(from: Date())
    }()
    var extra: String?
    var source: String?
    var kind: QuestionKind
    var estimatedMinutes: Int?
    var isFlagged: Bool = false
    var isOmitted: Bool = false
    var notes: String?
    var imageId: String?

    enum Columns: String, ColumnExpression {
        case id
        case deckId = "deck_id"
        case questionText = "question_text"
        case questionType = "question_type"
        case options
        case correctAnswer = "correct_answer"
        case explanation
        case createdAt = "created_at"
        case extra
        case source
        case kind
        case estimatedMinutes = "estimated_minutes"
        case isFlagged = "is_flagged"
        case isOmitted = "is_omitted"
        case notes
        case imageId = "image_id"
    }

    /// Parse options string into array (supports JSON array or newline-separated)
    var optionsArray: [String] {
        guard let options = options, !options.isEmpty else { return [] }
        // Try JSON array first
        if let data = options.data(using: .utf8),
           let array = try? JSONDecoder().decode([String].self, from: data) {
            return array
        }
        // Fall back to newline-separated
        return options.components(separatedBy: "\n").filter { !$0.isEmpty }
    }
}

extension Question: FetchableRecord, MutablePersistableRecord {
    static let databaseTableName = "questions"

    enum CodingKeys: String, CodingKey {
        case id
        case deckId = "deck_id"
        case questionText = "question_text"
        case questionType = "question_type"
        case options
        case correctAnswer = "correct_answer"
        case explanation
        case createdAt = "created_at"
        case extra
        case source
        case kind
        case estimatedMinutes = "estimated_minutes"
        case isFlagged = "is_flagged"
        case isOmitted = "is_omitted"
        case notes
        case imageId = "image_id"
    }

    mutating func didInsert(_ inserted: InsertionSuccess) {
        id = inserted.rowID
    }
}
