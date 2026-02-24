import Foundation
import SwiftUI

/// Central app state: owns the database, all repositories, and services.
/// Injected into the SwiftUI environment as an @EnvironmentObject.
@MainActor
final class AppState: ObservableObject {

    // MARK: - Database
    let database: AppDatabase?
    let isDatabaseReady: Bool

    // MARK: - Repositories
    let deckRepo: DeckRepository?
    let questionRepo: QuestionRepository?
    let studyRepo: StudyRepository?
    let cramRepo: CramRepository?
    let settingsRepo: SettingsRepository?
    let analyticsRepo: AnalyticsRepository?
    let classRepo: ClassRepository?
    let examRepo: ExamRepository?
    let formulaSheetRepo: FormulaSheetRepository?

    // MARK: - Services
    let fsrsService = FSRSService()
    let imageStorageService = ImageStorageService()
    let notificationService = NotificationService.shared

    // MARK: - Published State
    @Published var dueCardCount: Int = 0
    @Published var errorMessage: String?

    // MARK: - Init

    init() {
        do {
            let db = try AppDatabase.makeDefault()
            self.database = db
            self.isDatabaseReady = true
            self.deckRepo = DeckRepository(database: db)
            self.questionRepo = QuestionRepository(database: db)
            self.studyRepo = StudyRepository(database: db)
            self.cramRepo = CramRepository(database: db)
            self.settingsRepo = SettingsRepository(database: db)
            self.analyticsRepo = AnalyticsRepository(database: db)
            self.classRepo = ClassRepository(database: db)
            self.examRepo = ExamRepository(database: db)
            self.formulaSheetRepo = FormulaSheetRepository(database: db)
        } catch {
            print("Failed to initialize database: \(error)")
            self.database = nil
            self.isDatabaseReady = false
            self.deckRepo = nil
            self.questionRepo = nil
            self.studyRepo = nil
            self.cramRepo = nil
            self.settingsRepo = nil
            self.analyticsRepo = nil
            self.classRepo = nil
            self.examRepo = nil
            self.formulaSheetRepo = nil
            self.errorMessage = "Database not ready. Please restart the app and try again."
        }

        // Set up notifications
        notificationService.requestPermission()
        let settings = settingsRepo?.loadSettings() ?? AppSettings()
        if settings.dailyReminderEnabled {
            notificationService.scheduleDailyReminder(
                hour: settings.reminderHour,
                minute: settings.reminderMinute
            )
        }
    }

    /// For testing: init with a custom database
    init(database: AppDatabase) {
        self.database = database
        self.isDatabaseReady = true
        self.deckRepo = DeckRepository(database: database)
        self.questionRepo = QuestionRepository(database: database)
        self.studyRepo = StudyRepository(database: database)
        self.cramRepo = CramRepository(database: database)
        self.settingsRepo = SettingsRepository(database: database)
        self.analyticsRepo = AnalyticsRepository(database: database)
        self.classRepo = ClassRepository(database: database)
        self.examRepo = ExamRepository(database: database)
        self.formulaSheetRepo = FormulaSheetRepository(database: database)
    }

    // MARK: - Refresh

    func refreshDueCount() {
        do {
            dueCardCount = try studyRepo?.dueCount() ?? 0
        } catch {
            print("Failed to fetch due count: \(error)")
            dueCardCount = 0
        }
    }
}
