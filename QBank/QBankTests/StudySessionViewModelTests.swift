import XCTest
import GRDB
@testable import QBank

// MARK: - StudySessionViewModel Tests

@MainActor
final class StudySessionViewModelTests: XCTestCase {

    // MARK: - Helpers

    /// Create an in-memory database for testing.
    private func makeTestDatabase() throws -> AppDatabase {
        try AppDatabase.makeEmpty()
    }

    /// Create an AppState backed by an in-memory database.
    private func makeAppState() throws -> AppState {
        let db = try makeTestDatabase()
        return AppState(database: db)
    }

    /// Insert a due question + card into the database and return a StudyCard.
    /// By default creates a practice MCQ with options ["A", "B", "C", "D"] and correct answer "A".
    @discardableResult
    private func insertDueCard(
        appState: AppState,
        kind: QuestionKind = .practice,
        questionType: QuestionType = .multipleChoice,
        correctAnswer: String = "A",
        options: String? = nil,
        estimatedMinutes: Int? = nil
    ) throws -> (questionId: Int64, classId: Int64) {
        let db = appState.database!
        let classRepo = ClassRepository(database: db)
        let cls = try classRepo.fetchAll().first!
        let cid = cls.id!

        let opts: String?
        if let options = options {
            opts = options
        } else if questionType == .multipleChoice {
            opts = String(data: try JSONEncoder().encode(["A", "B", "C", "D"]), encoding: .utf8)!
        } else {
            opts = nil
        }

        let qId = try QuestionRepository(database: db).upsert(
            questionText: "Test Q \(arc4random())",
            correctAnswer: correctAnswer,
            options: opts,
            questionType: questionType,
            kind: kind,
            explanation: "Test explanation",
            classId: cid,
            estimatedMinutes: estimatedMinutes
        )

        // Set card due_at to the past so it's overdue
        try db.dbWriter.write { db in
            try db.execute(sql: """
                UPDATE cards SET due_at = datetime('now', '-1 day')
                WHERE question_id = ?
            """, arguments: [qId])
        }

        return (qId, cid)
    }

    /// Create a VM with database-backed data. Inserts `count` due cards.
    private func makeVMWithCards(
        count: Int = 1,
        kind: QuestionKind = .practice,
        questionType: QuestionType = .multipleChoice,
        correctAnswer: String = "A"
    ) throws -> (vm: StudySessionViewModel, appState: AppState) {
        let appState = try makeAppState()
        for _ in 0..<count {
            try insertDueCard(
                appState: appState,
                kind: kind,
                questionType: questionType,
                correctAnswer: correctAnswer
            )
        }
        let vm = StudySessionViewModel(appState: appState)
        return (vm, appState)
    }

    /// Create a VM with a manually-populated queue (no database needed for pure state tests).
    private func makeVMWithManualQueue(
        cards: [StudyCard],
        appState: AppState? = nil
    ) throws -> StudySessionViewModel {
        let state = try appState ?? makeAppState()
        let vm = StudySessionViewModel(appState: state)
        vm.queue = cards
        vm.currentIndex = 0
        return vm
    }

    /// Factory for a minimal StudyCard (in-memory, no DB persistence).
    private func makeStudyCard(
        kind: QuestionKind = .practice,
        questionType: QuestionType = .multipleChoice,
        correctAnswer: String = "A",
        options: String? = nil,
        estimatedMinutes: Int? = nil,
        cardState: CardState = .new
    ) -> StudyCard {
        let opts = options ?? (questionType == .multipleChoice
            ? "[\"A\",\"B\",\"C\",\"D\"]"
            : nil)
        let question = Question(
            id: Int64.random(in: 1...99999),
            deckId: 1,
            questionText: "Test Question",
            questionType: questionType,
            options: opts,
            correctAnswer: correctAnswer,
            explanation: "Test explanation",
            kind: kind,
            estimatedMinutes: estimatedMinutes
        )
        let card = Card(
            id: Int64.random(in: 1...99999),
            questionId: question.id!,
            dueAt: Card.dateString(from: Date()),
            state: cardState,
            stability: cardState == .new ? 0 : 2.4,
            difficulty: cardState == .new ? 0 : 4.93,
            elapsedDays: 0,
            scheduledDays: 0,
            learningSteps: 0,
            reps: 0,
            lapses: 0
        )
        return StudyCard(card: card, question: question)
    }

    // ─────────────────────────────────────────────────────────────────────────
    // MARK: 1  State Transitions (SF-003)
    // ─────────────────────────────────────────────────────────────────────────

    func testInitialStateIsIdle() throws {
        let appState = try makeAppState()
        let vm = StudySessionViewModel(appState: appState)
        XCTAssertEqual(vm.sessionState, .idle)
        XCTAssertTrue(vm.queue.isEmpty)
        XCTAssertEqual(vm.currentIndex, 0)
        XCTAssertNil(vm.selectedAnswer)
        XCTAssertFalse(vm.showExplanation)
    }

    func testStartSessionLoadsCardsAndTransitionsToPresenting() async throws {
        let (vm, _) = try makeVMWithCards(count: 3)

        await vm.startSession()

        XCTAssertEqual(vm.sessionState, .presenting)
        XCTAssertEqual(vm.queue.count, 3)
        XCTAssertEqual(vm.currentIndex, 0)
        XCTAssertNil(vm.selectedAnswer)
        XCTAssertFalse(vm.showExplanation)
    }

    func testStartSessionWithNoCardsBecomesCompleted() async throws {
        // No cards inserted — empty queue.
        let appState = try makeAppState()
        let vm = StudySessionViewModel(appState: appState)

        await vm.startSession()

        XCTAssertEqual(vm.sessionState, .completed)
        XCTAssertTrue(vm.queue.isEmpty)
    }

    func testStartSessionGuardsAgainstDoubleStart() async throws {
        let (vm, _) = try makeVMWithCards(count: 1)
        await vm.startSession()
        XCTAssertEqual(vm.sessionState, .presenting)

        // Attempt a second start — should be a no-op (still presenting, not idle).
        await vm.startSession()
        XCTAssertEqual(vm.sessionState, .presenting)
        XCTAssertEqual(vm.queue.count, 1, "Queue should not be re-loaded")
    }

    func testSelectAnswerTransitionsToAnswered() throws {
        let sc = makeStudyCard()
        let vm = try makeVMWithManualQueue(cards: [sc])
        vm.sessionState = .presenting

        vm.selectAnswer("B")

        XCTAssertEqual(vm.sessionState, .answered(selectedAnswer: "B"))
        XCTAssertEqual(vm.selectedAnswer, "B")
    }

    func testSelectAnswerOnlyFromPresenting() throws {
        let sc = makeStudyCard()
        let vm = try makeVMWithManualQueue(cards: [sc])

        // From idle — should be ignored.
        vm.sessionState = .idle
        vm.selectAnswer("A")
        XCTAssertEqual(vm.sessionState, .idle)

        // From revealed — should be ignored.
        vm.sessionState = .revealed
        vm.selectAnswer("A")
        XCTAssertEqual(vm.sessionState, .revealed)

        // From completed — should be ignored.
        vm.sessionState = .completed
        vm.selectAnswer("A")
        XCTAssertEqual(vm.sessionState, .completed)

        // From answered — should be ignored (already answered).
        vm.sessionState = .answered(selectedAnswer: "X")
        vm.selectAnswer("A")
        XCTAssertEqual(vm.sessionState, .answered(selectedAnswer: "X"),
                       "selectAnswer should not override an existing answer")
    }

    func testToggleRevealForMemoryCard() throws {
        let sc = makeStudyCard(kind: .memory)
        let vm = try makeVMWithManualQueue(cards: [sc])
        vm.sessionState = .presenting

        // Memory cards can reveal without answering.
        vm.toggleReveal()

        XCTAssertEqual(vm.sessionState, .revealed)
        XCTAssertTrue(vm.showExplanation)
    }

    func testToggleRevealForPracticeCard() throws {
        let sc = makeStudyCard(kind: .practice)
        let vm = try makeVMWithManualQueue(cards: [sc])
        vm.sessionState = .presenting

        // Practice cards require an answer first — toggleReveal from presenting should be no-op.
        vm.toggleReveal()

        XCTAssertEqual(vm.sessionState, .presenting,
                       "Practice cards should not reveal from presenting without an answer")
        XCTAssertFalse(vm.showExplanation)
    }

    func testToggleRevealFromAnswered() throws {
        let sc = makeStudyCard()
        let vm = try makeVMWithManualQueue(cards: [sc])
        vm.sessionState = .answered(selectedAnswer: "A")

        vm.toggleReveal()

        XCTAssertEqual(vm.sessionState, .revealed)
        XCTAssertTrue(vm.showExplanation)
    }

    func testToggleRevealTogglesExplanationWhenAlreadyRevealed() throws {
        let sc = makeStudyCard()
        let vm = try makeVMWithManualQueue(cards: [sc])
        vm.sessionState = .revealed
        vm.showExplanation = true

        vm.toggleReveal()

        // Should stay in .revealed but toggle showExplanation off.
        XCTAssertEqual(vm.sessionState, .revealed)
        XCTAssertFalse(vm.showExplanation)

        vm.toggleReveal()
        XCTAssertTrue(vm.showExplanation)
    }

    func testRateCardOnlyFromRevealed() async throws {
        let sc = makeStudyCard()
        let appState = try makeAppState()
        let vm = try makeVMWithManualQueue(cards: [sc], appState: appState)

        // From presenting — should be ignored.
        vm.sessionState = .presenting
        await vm.rateCard(.good)
        XCTAssertEqual(vm.sessionState, .presenting)

        // From idle — should be ignored.
        vm.sessionState = .idle
        await vm.rateCard(.good)
        XCTAssertEqual(vm.sessionState, .idle)

        // From completed — should be ignored.
        vm.sessionState = .completed
        await vm.rateCard(.good)
        XCTAssertEqual(vm.sessionState, .completed)
    }

    func testRateCardAdvancesToNextCard() async throws {
        let (vm, _) = try makeVMWithCards(count: 3)
        await vm.startSession()
        XCTAssertEqual(vm.currentIndex, 0)

        // Select → Reveal → Rate
        vm.selectAnswer("A")
        vm.toggleReveal()
        XCTAssertEqual(vm.sessionState, .revealed)

        await vm.rateCard(.good)

        // Should advance to the next card (presenting).
        XCTAssertEqual(vm.currentIndex, 1)
        XCTAssertEqual(vm.sessionState, .presenting)
        XCTAssertNil(vm.selectedAnswer)
        XCTAssertFalse(vm.showExplanation)
    }

    func testRateAllCardsTransitionsToCompleted() async throws {
        let (vm, _) = try makeVMWithCards(count: 2)
        await vm.startSession()

        // Rate card 1
        vm.selectAnswer("A")
        vm.toggleReveal()
        await vm.rateCard(.good)
        XCTAssertEqual(vm.sessionState, .presenting)
        XCTAssertEqual(vm.currentIndex, 1)

        // Rate card 2 — last card
        vm.selectAnswer("A")
        vm.toggleReveal()
        await vm.rateCard(.easy)

        XCTAssertEqual(vm.sessionState, .completed)
    }

    func testEndSessionTransitionsToCompleted() async throws {
        let (vm, _) = try makeVMWithCards(count: 3)
        await vm.startSession()
        XCTAssertEqual(vm.sessionState, .presenting)

        vm.endSession()

        XCTAssertEqual(vm.sessionState, .completed)
    }

    func testSelectOptionForMCQ() throws {
        let sc = makeStudyCard(
            kind: .practice,
            questionType: .multipleChoice,
            options: "[\"Alpha\",\"Beta\",\"Gamma\",\"Delta\"]"
        )
        let vm = try makeVMWithManualQueue(cards: [sc])
        vm.sessionState = .presenting

        vm.selectOption(index: 2)

        XCTAssertEqual(vm.sessionState, .answered(selectedAnswer: "Gamma"))
        XCTAssertEqual(vm.selectedAnswer, "Gamma")
    }

    func testSelectOptionIgnoredForNonMCQ() throws {
        let sc = makeStudyCard(
            kind: .practice,
            questionType: .shortAnswer,
            correctAnswer: "42"
        )
        let vm = try makeVMWithManualQueue(cards: [sc])
        vm.sessionState = .presenting

        vm.selectOption(index: 0)

        XCTAssertEqual(vm.sessionState, .presenting,
                       "selectOption should be a no-op for non-MCQ questions")
        XCTAssertNil(vm.selectedAnswer)
    }

    func testSelectOptionOutOfBoundsIgnored() throws {
        let sc = makeStudyCard(
            kind: .practice,
            questionType: .multipleChoice,
            options: "[\"A\",\"B\"]"
        )
        let vm = try makeVMWithManualQueue(cards: [sc])
        vm.sessionState = .presenting

        vm.selectOption(index: 5)

        XCTAssertEqual(vm.sessionState, .presenting)
        XCTAssertNil(vm.selectedAnswer)
    }

    func testRatingsTallyAccumulates() async throws {
        let (vm, _) = try makeVMWithCards(count: 3)
        await vm.startSession()

        // Card 1: good
        vm.selectAnswer("A")
        vm.toggleReveal()
        await vm.rateCard(.good)

        // Card 2: again
        vm.selectAnswer("A")
        vm.toggleReveal()
        await vm.rateCard(.again)

        // Card 3: good
        vm.selectAnswer("A")
        vm.toggleReveal()
        await vm.rateCard(.good)

        XCTAssertEqual(vm.ratings[.good], 2)
        XCTAssertEqual(vm.ratings[.again], 1)
        XCTAssertNil(vm.ratings[.hard])
        XCTAssertNil(vm.ratings[.easy])
    }

    func testLockAnswerOnlyFromAnswered() throws {
        let sc = makeStudyCard()
        let vm = try makeVMWithManualQueue(cards: [sc])

        // From presenting — should be no-op.
        vm.sessionState = .presenting
        vm.lockAnswer()
        XCTAssertEqual(vm.sessionState, .presenting)

        // From answered — stays in answered (answer now immutable).
        vm.sessionState = .answered(selectedAnswer: "X")
        vm.lockAnswer()
        XCTAssertEqual(vm.sessionState, .answered(selectedAnswer: "X"))
    }

    // ─────────────────────────────────────────────────────────────────────────
    // MARK: 2  Interval Formatting (SF-004)
    // ─────────────────────────────────────────────────────────────────────────

    func testFormatIntervalMinutes() throws {
        let appState = try makeAppState()
        let vm = StudySessionViewModel(appState: appState)

        // Learning card with scheduled minutes via dueAt/lastReview
        let now = Date()
        let tenMinLater = Calendar.current.date(byAdding: .minute, value: 10, to: now)!
        var card = Card(
            questionId: 1,
            dueAt: Card.dateString(from: tenMinLater),
            state: .learning,
            stability: 2.4,
            difficulty: 4.93,
            elapsedDays: 0,
            scheduledDays: 0,
            learningSteps: 0,
            reps: 0,
            lapses: 0,
            lastReview: Card.dateString(from: now)
        )
        let result = vm.formatInterval(card: card)
        XCTAssertEqual(result, "10m")

        // Sub-minute learning card
        let thirtySecLater = now.addingTimeInterval(30)
        card.dueAt = Card.dateString(from: thirtySecLater)
        card.lastReview = Card.dateString(from: now)
        XCTAssertEqual(vm.formatInterval(card: card), "<1m")
    }

    func testFormatIntervalDays() throws {
        let appState = try makeAppState()
        let vm = StudySessionViewModel(appState: appState)

        var card = Card(
            questionId: 1,
            dueAt: Card.dateString(from: Date()),
            state: .review,
            stability: 5.0,
            difficulty: 5.0,
            elapsedDays: 0,
            scheduledDays: 3,
            learningSteps: 0,
            reps: 1,
            lapses: 0
        )
        XCTAssertEqual(vm.formatInterval(card: card), "3d")

        card.scheduledDays = 1
        XCTAssertEqual(vm.formatInterval(card: card), "1d")

        card.scheduledDays = 0
        XCTAssertEqual(vm.formatInterval(card: card), "<1d")
    }

    func testFormatIntervalWeeks() throws {
        let appState = try makeAppState()
        let vm = StudySessionViewModel(appState: appState)

        var card = Card(
            questionId: 1,
            dueAt: Card.dateString(from: Date()),
            state: .review,
            stability: 5.0,
            difficulty: 5.0,
            elapsedDays: 0,
            scheduledDays: 7,
            learningSteps: 0,
            reps: 1,
            lapses: 0
        )
        XCTAssertEqual(vm.formatInterval(card: card), "1w")

        card.scheduledDays = 14
        XCTAssertEqual(vm.formatInterval(card: card), "2w")

        // 10 days — not exact weeks, shows days
        card.scheduledDays = 10
        XCTAssertEqual(vm.formatInterval(card: card), "10d")
    }

    func testFormatIntervalMonths() throws {
        let appState = try makeAppState()
        let vm = StudySessionViewModel(appState: appState)

        var card = Card(
            questionId: 1,
            dueAt: Card.dateString(from: Date()),
            state: .review,
            stability: 5.0,
            difficulty: 5.0,
            elapsedDays: 0,
            scheduledDays: 30,
            learningSteps: 0,
            reps: 1,
            lapses: 0
        )
        XCTAssertEqual(vm.formatInterval(card: card), "1mo")

        card.scheduledDays = 60
        XCTAssertEqual(vm.formatInterval(card: card), "2mo")

        card.scheduledDays = 90
        XCTAssertEqual(vm.formatInterval(card: card), "3mo")

        card.scheduledDays = 180
        XCTAssertEqual(vm.formatInterval(card: card), "6mo")

        card.scheduledDays = 365
        XCTAssertEqual(vm.formatInterval(card: card), "1y")

        card.scheduledDays = 730
        XCTAssertEqual(vm.formatInterval(card: card), "2.0y")
    }

    // ─────────────────────────────────────────────────────────────────────────
    // MARK: 3  Auto-Suggest Rating (SF-006)
    // ─────────────────────────────────────────────────────────────────────────

    func testSuggestAgainForWrongAnswer() throws {
        let sc = makeStudyCard(
            kind: .practice,
            questionType: .multipleChoice,
            correctAnswer: "A"
        )
        let vm = try makeVMWithManualQueue(cards: [sc])
        vm.sessionState = .presenting

        // Select wrong answer
        vm.selectAnswer("B")
        vm.toggleReveal()

        // computeSuggestedRating is called internally by toggleReveal
        XCTAssertEqual(vm.suggestedRating, .again,
                       "Wrong answer should suggest 'Again'")
    }

    func testSuggestGoodForCorrectNormalTime() throws {
        let sc = makeStudyCard(
            kind: .practice,
            questionType: .multipleChoice,
            correctAnswer: "A",
            estimatedMinutes: 2,
            cardState: .review
        )
        let vm = try makeVMWithManualQueue(cards: [sc])
        vm.sessionState = .presenting

        // Simulate normal time spent (between 0.5x and 2x of estimated)
        vm.cardStartTime = Date().addingTimeInterval(-120) // 2 minutes ago, est = 2 min → factor ~1.0

        // Select correct answer
        vm.selectAnswer("A")
        vm.toggleReveal()

        XCTAssertEqual(vm.suggestedRating, .good,
                       "Correct answer with normal time should suggest 'Good'")
    }

    func testSuggestEasyForFastCorrect() throws {
        let sc = makeStudyCard(
            kind: .practice,
            questionType: .multipleChoice,
            correctAnswer: "A",
            estimatedMinutes: 10,
            cardState: .review
        )
        let vm = try makeVMWithManualQueue(cards: [sc])
        vm.sessionState = .presenting

        // Simulate very fast answer (< 0.5x of estimated time)
        vm.cardStartTime = Date().addingTimeInterval(-60) // 1 minute ago, est = 10 min → factor 0.1

        vm.selectAnswer("A")
        vm.toggleReveal()

        XCTAssertEqual(vm.suggestedRating, .easy,
                       "Correct answer answered very quickly should suggest 'Easy'")
    }

    func testSuggestHardForSlowCorrect() throws {
        let sc = makeStudyCard(
            kind: .practice,
            questionType: .multipleChoice,
            correctAnswer: "A",
            estimatedMinutes: 1,
            cardState: .review
        )
        let vm = try makeVMWithManualQueue(cards: [sc])
        vm.sessionState = .presenting

        // Simulate slow answer (> 2x estimated)
        vm.cardStartTime = Date().addingTimeInterval(-180) // 3 minutes ago, est = 1 min → factor 3.0

        vm.selectAnswer("A")
        vm.toggleReveal()

        XCTAssertEqual(vm.suggestedRating, .hard,
                       "Correct answer but took very long should suggest 'Hard'")
    }

    func testSuggestNilForMemoryCardWithNoAnswer() throws {
        let sc = makeStudyCard(kind: .memory)
        let vm = try makeVMWithManualQueue(cards: [sc])
        vm.sessionState = .presenting

        // Memory card revealed without selecting an answer.
        vm.toggleReveal()

        XCTAssertNil(vm.suggestedRating,
                     "Memory card with no explicit answer should have nil suggested rating")
    }

    // ─────────────────────────────────────────────────────────────────────────
    // MARK: 4  Flag / Omit (SF-008)
    // ─────────────────────────────────────────────────────────────────────────

    func testToggleFlagUpdatesQuestion() async throws {
        let (vm, _) = try makeVMWithCards(count: 1)
        await vm.startSession()
        XCTAssertEqual(vm.sessionState, .presenting)

        let initialFlag = vm.currentQuestion!.isFlagged
        XCTAssertFalse(initialFlag)

        vm.toggleFlag()
        XCTAssertTrue(vm.currentQuestion!.isFlagged)

        // Toggle back
        vm.toggleFlag()
        XCTAssertFalse(vm.currentQuestion!.isFlagged)
    }

    func testToggleOmitUpdatesQuestion() async throws {
        let (vm, _) = try makeVMWithCards(count: 1)
        await vm.startSession()
        XCTAssertEqual(vm.sessionState, .presenting)

        let initialOmit = vm.currentQuestion!.isOmitted
        XCTAssertFalse(initialOmit)

        vm.toggleOmit()
        XCTAssertTrue(vm.currentQuestion!.isOmitted)

        // Toggle back
        vm.toggleOmit()
        XCTAssertFalse(vm.currentQuestion!.isOmitted)
    }

    func testToggleFlagIgnoredInIdleAndCompleted() throws {
        let sc = makeStudyCard()
        let vm = try makeVMWithManualQueue(cards: [sc])

        vm.sessionState = .idle
        vm.toggleFlag()
        // No crash, flag unchanged
        XCTAssertEqual(vm.sessionState, .idle)

        vm.sessionState = .completed
        vm.toggleFlag()
        XCTAssertEqual(vm.sessionState, .completed)
    }

    func testToggleOmitIgnoredInIdleAndCompleted() throws {
        let sc = makeStudyCard()
        let vm = try makeVMWithManualQueue(cards: [sc])

        vm.sessionState = .idle
        vm.toggleOmit()
        XCTAssertEqual(vm.sessionState, .idle)

        vm.sessionState = .completed
        vm.toggleOmit()
        XCTAssertEqual(vm.sessionState, .completed)
    }

    // ─────────────────────────────────────────────────────────────────────────
    // MARK: 5  Computed Properties
    // ─────────────────────────────────────────────────────────────────────────

    func testProgressComputation() throws {
        let cards = (0..<4).map { _ in makeStudyCard() }
        let vm = try makeVMWithManualQueue(cards: cards)

        vm.currentIndex = 0
        XCTAssertEqual(vm.progress, 0.0, accuracy: 0.001)

        vm.currentIndex = 2
        XCTAssertEqual(vm.progress, 0.5, accuracy: 0.001)

        vm.currentIndex = 4
        XCTAssertEqual(vm.progress, 1.0, accuracy: 0.001)
    }

    func testProgressEmptyQueue() throws {
        let vm = try makeVMWithManualQueue(cards: [])
        XCTAssertEqual(vm.progress, 0.0)
    }

    func testCurrentStudyCardReturnsCorrectCard() throws {
        let sc1 = makeStudyCard(correctAnswer: "X")
        let sc2 = makeStudyCard(correctAnswer: "Y")
        let vm = try makeVMWithManualQueue(cards: [sc1, sc2])

        vm.currentIndex = 0
        XCTAssertEqual(vm.currentStudyCard?.question.correctAnswer, "X")

        vm.currentIndex = 1
        XCTAssertEqual(vm.currentStudyCard?.question.correctAnswer, "Y")
    }

    func testCurrentStudyCardNilWhenOutOfBounds() throws {
        let vm = try makeVMWithManualQueue(cards: [])
        XCTAssertNil(vm.currentStudyCard)
        XCTAssertNil(vm.currentCard)
        XCTAssertNil(vm.currentQuestion)
    }

    func testIsSessionComplete() throws {
        let vm = try makeVMWithManualQueue(cards: [])
        vm.sessionState = .presenting
        XCTAssertFalse(vm.isSessionComplete)

        vm.sessionState = .completed
        XCTAssertTrue(vm.isSessionComplete)
    }

    // ─────────────────────────────────────────────────────────────────────────
    // MARK: 6  StudySessionState Equatable
    // ─────────────────────────────────────────────────────────────────────────

    func testStateEquality() {
        XCTAssertEqual(StudySessionState.idle, .idle)
        XCTAssertEqual(StudySessionState.presenting, .presenting)
        XCTAssertEqual(StudySessionState.answered(selectedAnswer: "A"),
                       .answered(selectedAnswer: "A"))
        XCTAssertNotEqual(StudySessionState.answered(selectedAnswer: "A"),
                          .answered(selectedAnswer: "B"))
        XCTAssertEqual(StudySessionState.revealed, .revealed)
        XCTAssertEqual(StudySessionState.rated(rating: .good), .rated(rating: .good))
        XCTAssertNotEqual(StudySessionState.rated(rating: .good), .rated(rating: .easy))
        XCTAssertEqual(StudySessionState.completed, .completed)
        XCTAssertNotEqual(StudySessionState.idle, .presenting)
        XCTAssertNotEqual(StudySessionState.idle, .completed)
    }

    // ─────────────────────────────────────────────────────────────────────────
    // MARK: 7  Undo State
    // ─────────────────────────────────────────────────────────────────────────

    func testUndoStateIsCapturedOnRate() async throws {
        let (vm, _) = try makeVMWithCards(count: 2)
        await vm.startSession()

        vm.selectAnswer("A")
        vm.toggleReveal()
        XCTAssertNil(vm.undoState)

        await vm.rateCard(.good)

        // After rating, undo state should be captured.
        XCTAssertNotNil(vm.undoState)
        XCTAssertEqual(vm.undoState?.previousIndex, 0)
    }

    func testClearUndoClearsState() async throws {
        let (vm, _) = try makeVMWithCards(count: 2)
        await vm.startSession()

        vm.selectAnswer("A")
        vm.toggleReveal()
        await vm.rateCard(.good)
        XCTAssertNotNil(vm.undoState)

        vm.clearUndo()
        XCTAssertNil(vm.undoState)
    }

    // ─────────────────────────────────────────────────────────────────────────
    // MARK: 8  Edit Sheet State Preservation
    // ─────────────────────────────────────────────────────────────────────────

    func testEditSheetPreservesState() throws {
        let sc = makeStudyCard()
        let vm = try makeVMWithManualQueue(cards: [sc])
        vm.sessionState = .presenting

        vm.openEditSheet()
        XCTAssertTrue(vm.isEditSheetPresented)

        vm.closeEditSheet()
        XCTAssertFalse(vm.isEditSheetPresented)
        XCTAssertEqual(vm.sessionState, .presenting,
                       "State should be restored after closing edit sheet")
    }

    func testRateBlockedWhileEditSheetOpen() async throws {
        let sc = makeStudyCard()
        let appState = try makeAppState()
        let vm = try makeVMWithManualQueue(cards: [sc], appState: appState)
        vm.sessionState = .revealed
        vm.isEditSheetPresented = true

        await vm.rateCard(.good)

        XCTAssertEqual(vm.sessionState, .revealed,
                       "Rating should be blocked while edit sheet is open")
    }

    // ─────────────────────────────────────────────────────────────────────────
    // MARK: 9  Full Session Flow (Integration)
    // ─────────────────────────────────────────────────────────────────────────

    func testFullSessionFlowSingleCard() async throws {
        let (vm, _) = try makeVMWithCards(count: 1)

        // Start
        await vm.startSession()
        XCTAssertEqual(vm.sessionState, .presenting)
        XCTAssertEqual(vm.queue.count, 1)

        // Answer
        vm.selectAnswer("A")
        XCTAssertEqual(vm.sessionState, .answered(selectedAnswer: "A"))

        // Lock (optional confirmation)
        vm.lockAnswer()
        XCTAssertEqual(vm.sessionState, .answered(selectedAnswer: "A"))

        // Reveal
        vm.toggleReveal()
        XCTAssertEqual(vm.sessionState, .revealed)
        XCTAssertTrue(vm.showExplanation)

        // Rate
        await vm.rateCard(.good)

        // With only 1 card, session should complete.
        XCTAssertEqual(vm.sessionState, .completed)
        XCTAssertEqual(vm.ratings[.good], 1)
    }

    func testMemoryCardDirectRevealAndRate() async throws {
        let (vm, _) = try makeVMWithCards(count: 1, kind: .memory)
        await vm.startSession()

        // Memory card: can reveal directly without answering.
        vm.toggleReveal()
        XCTAssertEqual(vm.sessionState, .revealed)

        await vm.rateCard(.easy)
        XCTAssertEqual(vm.sessionState, .completed)
        XCTAssertEqual(vm.ratings[.easy], 1)
    }
}
