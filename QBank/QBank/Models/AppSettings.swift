import Foundation

struct AppSettings: Codable, Equatable {
    var defaultDeckId: Int64?
    var dailyReminderEnabled: Bool = true
    var reminderHour: Int = 9
    var reminderMinute: Int = 0
    var autoSuggestRatingEnabled: Bool = true
}
