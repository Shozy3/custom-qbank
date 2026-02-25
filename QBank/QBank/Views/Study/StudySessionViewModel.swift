import Foundation
import SwiftUI
import GRDB

// MARK: - Study Session State Machine

/// Represents each discrete phase of the study session.
enum StudySessionState: Equatable {
    /// No card loaded yet.
    case idle
    /// Question shown, timer running (no answer selected yet).
    case presenting
    /// Answer selected/entered, locked (for MCQ/text input).
    case answered(selectedAnswer: String)
    /// Explanation visible — user can now rate.
    case revealed
    /// Transition state: card rated, advancing to next card.
    case rated(rating: FSRSRating)
    /// Session complete — no more cards.
    case completed

    static func == (lhs: StudySessionState, rhs: StudySessionState) -> Bool {
        switch (lhs, rhs) {
        case (.idle, .idle): return true
        case (.presenting, .presenting): return true
        case (.answered(let a), .answered(let b)): return a == b
        case (.revealed, .revealed): return true
        case (.rated(let a), .rated(let b)): return a == b
        case (.completed, .completed): return true
        default: return false
        }
    }
}

// MARK: - Study Session ViewModel

/// Single source of truth for a study session. Owns the state machine,
/// queue management, FSRS scheduling, and keyboard routing.
@MainActor
final class StudySessionViewModel: ObservableObject {

    // MARK: - Nested Types

    /// Snapshot captured before a rating, enabling single-level undo.
    struct UndoState {
        let cardSnapshot: Card
        let reviewLogId: Int64?
        let previousIndex: Int
        let previousState: StudySessionState
    }

    // MARK: - Published Properties

    @Published var sessionState: StudySessionState = .idle
    @Published var queue: [StudyCard] = []
    @Published var currentIndex: Int = 0
    @Published var selectedAnswer: String? = nil
    @Published var showExplanation: Bool = false
    @Published var isEditSheetPresented: Bool = false
    @Published var ratings: [FSRSRating: Int] = [:]
    @Published var errorMessage: String? = nil
    @Published var toastMessage: String? = nil
    @Published var intervalPreviews: [(FSRSRating, String)] = []
    @Published var suggestedRating: FSRSRating? = nil
    @Published var undoState: UndoState? = nil
    @Published var sessionTimer: TimeInterval = 0
    @Published var isTimerRunning: Bool = false

    // MARK: - Non-Published Properties

    /// Timestamp when the current card was first presented (for time tracking).
    var cardStartTime: Date? = nil

    /// Number of remaining cards before prefetch triggers.
    let prefetchThreshold: Int = 10
    /// Batch size for prefetch.
    let prefetchBatchSize: Int = 25

    // MARK: - Computed Properties

    var currentStudyCard: StudyCard? {
        guard currentIndex >= 0, currentIndex < queue.count else { return nil }
        return queue[currentIndex]
    }

    var currentCard: Card? { currentStudyCard?.card }
    var currentQuestion: Question? { currentStudyCard?.question }

    /// Progress through the queue as a fraction in [0, 1].
    var progress: Double {
        guard !queue.isEmpty else { return 0 }
        return Double(currentIndex) / Double(queue.count)
    }

    var isSessionComplete: Bool {
        sessionState == .completed
    }

    // MARK: - Private

    private let appState: AppState
    private let deckId: Int64?
    private let classId: Int64?

    /// IDs already fetched, preventing duplicates across prefetch batches.
    private var fetchedCardIds: Set<Int64> = []
    /// Timer used to auto-clear undo availability.
    private var undoTimer: Timer? = nil
    /// State snapshot kept while the edit sheet is open, so we can restore.
    private var stateBeforeEdit: StudySessionState? = nil

    // MARK: - Init

    init(appState: AppState, deckId: Int64? = nil, classId: Int64? = nil) {
        self.appState = appState
        self.deckId = deckId
        self.classId = classId
    }

    // MARK: - Session Lifecycle

    /// Fetch the initial queue and transition to `.presenting`.
    func startSession() async {
        guard sessionState == .idle else { return }

        do {
            let cards = try fetchDueCards()
            guard !cards.isEmpty else {
                sessionState = .completed
                return
            }

            queue = cards
            recordFetchedIds(cards)
            currentIndex = 0
            ratings = [:]
            sessionTimer = 0
            presentCurrentCard()
        } catch {
            errorMessage = "Failed to load study cards: \(error.localizedDescription)"
        }
    }

    /// Immediately end the session regardless of remaining cards.
    func endSession() {
        stopTimer()
        sessionState = .completed
    }

    // MARK: - State Transitions

    /// Select an answer — only valid from `.presenting`.
    func selectAnswer(_ answer: String) {
        guard sessionState == .presenting else { return }
        selectedAnswer = answer
        sessionState = .answered(selectedAnswer: answer)
    }

    /// Lock the current answer. For MCQ this is the confirmation step;
    /// memory-kind cards may skip directly to reveal.
    func lockAnswer() {
        guard case .answered = sessionState else { return }
        // Stay in .answered — the answer is now immutable.
        // From here the user can reveal (Space) or rate directly (memory cards).
    }

    /// Space-bar handler: toggle between presenting ↔ revealed.
    /// For *memory* cards, reveal is allowed without an answer.
    /// For *practice* cards, an answer must be selected first.
    func toggleReveal() {
        switch sessionState {
        case .presenting:
            // Memory cards can reveal without answering.
            if currentQuestion?.kind == .memory {
                showExplanation = true
                sessionState = .revealed
                computeSuggestedRating()
                updateIntervalPreviews()
            }
            // Practice cards require an answer first — ignore.

        case .answered:
            showExplanation = true
            sessionState = .revealed
            computeSuggestedRating()
            updateIntervalPreviews()

        case .revealed:
            // Allow toggling explanation visibility, but remain in .revealed state
            // so the user can still rate.
            showExplanation.toggle()

        default:
            break
        }
    }

    /// Rate the current card. Valid from `.revealed`, or from `.answered`
    /// if the question is a memory kind (no strict answer checking needed).
    func rateCard(_ rating: FSRSRating) async {
        // Block rating while edit sheet is open.
        guard !isEditSheetPresented else { return }

        switch sessionState {
        case .revealed:
            break // OK
        case .answered:
            // Allow direct rating for memory cards without revealing.
            guard currentQuestion?.kind == .memory else { return }
        default:
            return
        }

        guard let card = currentCard else { return }

        // Capture undo state before modifying anything.
        captureUndoState()

        // Schedule via FSRS.
        let updatedCard = appState.fsrsService.schedule(card: card, rating: rating)

        // Transition to .rated.
        sessionState = .rated(rating: rating)

        // Tally rating for end-of-session summary.
        ratings[rating, default: 0] += 1

        // Save in background.
        saveReviewInBackground(card: updatedCard, rating: rating)

        // Update queue with the scheduled card.
        queue[currentIndex].card = updatedCard

        // Advance to next card.
        advanceToNextCard()
    }

    /// Select an option by index (0-4) — maps to the question's options array.
    func selectOption(index: Int) {
        guard let question = currentQuestion,
              question.questionType == .multipleChoice else { return }
        let opts = question.optionsArray
        guard index >= 0, index < opts.count else { return }
        selectAnswer(opts[index])
    }

    // MARK: - Flag / Omit

    /// Toggle the flagged state; works in any active (non-idle/completed) state.
    func toggleFlag() {
        guard ![.idle, .completed].contains(sessionState) else { return }
        guard let question = currentQuestion, let qid = question.id else { return }

        do {
            if question.isFlagged {
                try appState.questionRepo?.unflagQuestion(id: qid)
            } else {
                try appState.questionRepo?.flagQuestion(id: qid)
            }
            // Update local copy.
            queue[currentIndex].question.isFlagged.toggle()
        } catch {
            toastMessage = "Failed to update flag: \(error.localizedDescription)"
        }
    }

    /// Toggle omitted state; works in any active state.
    func toggleOmit() {
        guard ![.idle, .completed].contains(sessionState) else { return }
        guard let question = currentQuestion, let qid = question.id else { return }

        do {
            if question.isOmitted {
                try appState.questionRepo?.restoreQuestion(id: qid)
            } else {
                try appState.questionRepo?.omitQuestion(id: qid)
            }
            queue[currentIndex].question.isOmitted.toggle()
        } catch {
            toastMessage = "Failed to update omit state: \(error.localizedDescription)"
        }
    }

    // MARK: - Edit Sheet

    func openEditSheet() {
        stateBeforeEdit = sessionState
        isEditSheetPresented = true
    }

    func closeEditSheet() {
        isEditSheetPresented = false
        if let restored = stateBeforeEdit {
            sessionState = restored
            stateBeforeEdit = nil
        }
    }

    // MARK: - Keyboard Routing

    /// Central keyboard router — dispatches based on current state.
    func handleKeyPress(_ key: KeyEquivalent) {
        switch key {
        // Space → reveal / toggle explanation
        case " ":
            toggleReveal()

        // 1-4 → rate (when revealed)
        case "1":
            Task { await rateCard(.again) }
        case "2":
            Task { await rateCard(.hard) }
        case "3":
            Task { await rateCard(.good) }
        case "4":
            Task { await rateCard(.easy) }

        // A-E → select MCQ option (when presenting)
        case "a", "A":
            selectOption(index: 0)
        case "b", "B":
            selectOption(index: 1)
        case "c", "C":
            selectOption(index: 2)
        case "d", "D":
            selectOption(index: 3)
        case "e", "E":
            selectOption(index: 4)

        // F → toggle flag
        case "f", "F":
            toggleFlag()

        // Z → undo
        case "z", "Z":
            Task { await performUndo() }

        default:
            break
        }
    }

    // MARK: - Interval Previews (SF-004)

    /// Compute human-friendly interval strings for every possible rating.
    func updateIntervalPreviews() {
        guard let card = currentCard else {
            intervalPreviews = []
            return
        }
        let previews = appState.fsrsService.previewAll(card: card)
        intervalPreviews = previews.map { rating, scheduledCard in
            (rating, formatInterval(card: scheduledCard))
        }
    }

    /// Convert `scheduledDays` (and learning-step info) to a human-friendly string.
    func formatInterval(card: Card) -> String {
        let days = card.scheduledDays

        // Learning / relearning cards use minutes-based scheduling.
        if card.state == .learning || card.state == .relearning {
            // Compute minutes from dueAt − lastReview (or now).
            if let dueDate = card.dueDate {
                let refDate = card.lastReviewDate ?? Date()
                let minutes = dueDate.timeIntervalSince(refDate) / 60.0
                if minutes < 1 { return "<1m" }
                if minutes < 60 { return "\(Int(minutes.rounded()))m" }
                let hours = minutes / 60.0
                if hours < 24 { return "\(Int(hours.rounded()))h" }
            }
            return days == 0 ? "<1m" : "\(days)d"
        }

        // Review / graduated cards use day-based intervals.
        if days == 0 { return "<1d" }
        if days == 1 { return "1d" }
        if days < 7 { return "\(days)d" }
        if days == 7 { return "1w" }
        if days < 14 { return "\(days)d" }
        if days == 14 { return "2w" }
        if days < 30 { return "\(days)d" }
        if days < 60 {
            let months = days / 30
            return months <= 1 ? "1mo" : "\(months)mo"
        }
        if days < 365 {
            let months = days / 30
            return "\(months)mo"
        }
        let years = Double(days) / 365.0
        if years < 2 { return "1y" }
        return String(format: "%.1fy", years)
    }

    // MARK: - Auto-Suggest Rating (SF-006)

    /// Suggest a rating based on correctness and time spent vs estimated time.
    func computeSuggestedRating() {
        guard let question = currentQuestion,
              let card = currentCard else {
            suggestedRating = nil
            return
        }

        let isCorrect: Bool
        if let selected = selectedAnswer {
            isCorrect = selected.trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased() == question.correctAnswer
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()
        } else {
            // Memory card with no explicit answer — user decides via rating.
            suggestedRating = nil
            return
        }

        // Time factor: how long did the user spend vs the estimate?
        let timeFactor: Double
        if let start = cardStartTime, let est = question.estimatedMinutes, est > 0 {
            let elapsed = Date().timeIntervalSince(start) / 60.0
            timeFactor = elapsed / Double(est)
        } else {
            timeFactor = 1.0 // neutral
        }

        if !isCorrect {
            suggestedRating = .again
        } else if card.state == .new {
            // First time seeing a new card — Good is default.
            suggestedRating = timeFactor < 0.5 ? .easy : .good
        } else if timeFactor < 0.5 {
            suggestedRating = .easy
        } else if timeFactor > 2.0 {
            suggestedRating = .hard
        } else {
            suggestedRating = .good
        }
    }

    // MARK: - Undo (SF-007)

    /// Capture a snapshot of the current card before it is rated.
    func captureUndoState() {
        guard let card = currentCard else { return }
        undoState = UndoState(
            cardSnapshot: card,
            reviewLogId: nil, // will be patched after the review log is saved
            previousIndex: currentIndex,
            previousState: sessionState
        )
    }

    /// Revert the last rating: restore the card, delete the review log,
    /// and move the queue position back.
    func performUndo() async {
        guard let undo = undoState else { return }

        clearUndo()

        do {
            // Restore the card in the database.
            try await appState.database?.dbWriter.write { db in
                let card = undo.cardSnapshot
                try card.update(db)

                // Delete the review log if we captured its ID.
                if let logId = undo.reviewLogId {
                    try db.execute(sql: "DELETE FROM review_logs WHERE id = ?", arguments: [logId])
                }
            }

            // Revert local state.
            if undo.previousIndex < queue.count {
                queue[undo.previousIndex].card = undo.cardSnapshot
            }
            currentIndex = undo.previousIndex
            sessionState = undo.previousState
            showExplanation = (sessionState == .revealed)

            // Decrement the rating tally.
            if case .rated(let rating) = undo.previousState {
                ratings[rating, default: 1] -= 1
            }

            // Refresh interval previews for the restored card.
            updateIntervalPreviews()

            toastMessage = "Undo successful"
        } catch {
            toastMessage = "Undo failed: \(error.localizedDescription)"
        }
    }

    /// Start a 5-second timer that auto-clears undo availability.
    func startUndoTimer() {
        undoTimer?.invalidate()
        undoTimer = Timer.scheduledTimer(withTimeInterval: 5.0, repeats: false) { [weak self] _ in
            Task { @MainActor in
                self?.clearUndo()
            }
        }
    }

    /// Clear the undo state and cancel the timer.
    func clearUndo() {
        undoTimer?.invalidate()
        undoTimer = nil
        undoState = nil
    }

    // MARK: - Background Work

    /// Persist the review on a background queue. Shows a toast on failure.
    func saveReviewInBackground(card: Card, rating: FSRSRating) {
        let studyRepo = appState.studyRepo
        let outcome = rating.name

        Task.detached(priority: .utility) { [weak self] in
            do {
                try studyRepo?.saveReview(card: card, outcome: outcome)

                // Attempt to patch the undo state with the new review log ID.
                // The latest review_log for this card is the one we just inserted.
                if let cardId = card.id {
                    let logId = try await studyRepo?.database.dbWriter.read { db in
                        try Int64.fetchOne(db, sql: """
                            SELECT id FROM review_logs
                            WHERE card_id = ?
                            ORDER BY id DESC
                            LIMIT 1
                        """, arguments: [cardId])
                    }
                    await MainActor.run {
                        if var undo = self?.undoState {
                            undo = UndoState(
                                cardSnapshot: undo.cardSnapshot,
                                reviewLogId: logId,
                                previousIndex: undo.previousIndex,
                                previousState: undo.previousState
                            )
                            self?.undoState = undo
                        }
                    }
                }
            } catch {
                await MainActor.run {
                    self?.toastMessage = "Failed to save review: \(error.localizedDescription)"
                }
            }
        }
    }

    /// When the remaining queue is below the threshold, fetch more due cards.
    func prefetchMoreCards() async {
        let remaining = queue.count - currentIndex
        guard remaining <= prefetchThreshold else { return }

        do {
            let newCards = try fetchDueCards()
            let deduplicated = newCards.filter { sc in
                guard let cid = sc.card.id else { return true }
                return !fetchedCardIds.contains(cid)
            }

            guard !deduplicated.isEmpty else { return }

            let batch = Array(deduplicated.prefix(prefetchBatchSize))
            recordFetchedIds(batch)
            queue.append(contentsOf: batch)
        } catch {
            toastMessage = "Failed to load more cards: \(error.localizedDescription)"
        }
    }

    // MARK: - Timer

    private func startTimer() {
        cardStartTime = Date()
        isTimerRunning = true
    }

    private func stopTimer() {
        isTimerRunning = false

        // Accumulate elapsed time into session timer.
        if let start = cardStartTime {
            sessionTimer += Date().timeIntervalSince(start)
        }
        cardStartTime = nil
    }

    // MARK: - Private Helpers

    /// Present the card at `currentIndex`.
    private func presentCurrentCard() {
        guard currentIndex < queue.count else {
            sessionState = .completed
            stopTimer()
            return
        }

        selectedAnswer = nil
        showExplanation = false
        suggestedRating = nil
        intervalPreviews = []
        sessionState = .presenting
        startTimer()
    }

    /// Move to the next card in the queue, or complete the session.
    private func advanceToNextCard() {
        stopTimer()
        startUndoTimer()

        currentIndex += 1

        // Trigger prefetch check.
        Task { await prefetchMoreCards() }

        // Refresh overall due count on AppState.
        appState.refreshDueCount()

        presentCurrentCard()
    }

    /// Fetch due cards from the repository, filtered by deck or class if set.
    private func fetchDueCards() throws -> [StudyCard] {
        guard let studyRepo = appState.studyRepo else {
            throw StudySessionError.repositoryUnavailable
        }
        if let deckId = deckId {
            return try studyRepo.fetchDueCards(deckId: deckId)
        } else if let classId = classId {
            return try studyRepo.fetchDueCards(classId: classId)
        } else {
            return try studyRepo.fetchDueCards()
        }
    }

    /// Record card IDs to prevent duplicate fetches.
    private func recordFetchedIds(_ cards: [StudyCard]) {
        for sc in cards {
            if let cid = sc.card.id {
                fetchedCardIds.insert(cid)
            }
        }
    }
}

// MARK: - Errors

enum StudySessionError: LocalizedError {
    case repositoryUnavailable

    var errorDescription: String? {
        switch self {
        case .repositoryUnavailable:
            return "Study repository is not available. Please restart the app."
        }
    }
}

// MARK: - FSRSRating + Hashable

extension FSRSRating: Hashable {}
