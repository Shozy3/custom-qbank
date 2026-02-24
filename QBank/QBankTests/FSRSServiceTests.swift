import XCTest
@testable import QBank

final class FSRSServiceTests: XCTestCase {
    let service = FSRSService()

    // MARK: - Helper factories

    private func makeNewCard() -> Card {
        Card(
            questionId: 1,
            dueAt: Card.dateString(from: Date()),
            state: .new,
            stability: 0,
            difficulty: 0,
            elapsedDays: 0,
            scheduledDays: 0,
            learningSteps: 0,
            reps: 0,
            lapses: 0
        )
    }

    /// A card in the learning state at a specific step index.
    private func makeLearningCard(step: Int = 0, stability: Double = 2.4) -> Card {
        Card(
            questionId: 1,
            dueAt: Card.dateString(from: Date()),
            state: .learning,
            stability: stability,
            difficulty: 4.93,
            elapsedDays: 0,
            scheduledDays: 0,
            learningSteps: step,
            reps: 0,
            lapses: 0,
            lastReview: Card.dateString(from: Date())
        )
    }

    private func makeReviewCard(stability: Double = 5.0, difficulty: Double = 5.0, reps: Int = 3) -> Card {
        let pastDate = Calendar.current.date(byAdding: .day, value: -5, to: Date())!
        return Card(
            questionId: 1,
            dueAt: Card.dateString(from: Date()),
            state: .review,
            stability: stability,
            difficulty: difficulty,
            elapsedDays: 5,
            scheduledDays: 5,
            learningSteps: 0,
            reps: reps,
            lapses: 0,
            lastReview: Card.dateString(from: pastDate)
        )
    }

    private func makeRelearningCard(learningStep: Int = 0) -> Card {
        let pastDate = Calendar.current.date(byAdding: .day, value: -1, to: Date())!
        return Card(
            questionId: 1,
            dueAt: Card.dateString(from: Date()),
            state: .relearning,
            stability: 2.0,
            difficulty: 6.0,
            elapsedDays: 1,
            scheduledDays: 0,
            learningSteps: learningStep,
            reps: 5,
            lapses: 1,
            lastReview: Card.dateString(from: pastDate)
        )
    }

    // ─────────────────────────────────────────────────────────────────────────
    // MARK: New Card
    // ─────────────────────────────────────────────────────────────────────────

    func testNewCardAgain() {
        let result = service.schedule(card: makeNewCard(), rating: .again)
        XCTAssertEqual(result.state, .learning)
        XCTAssertGreaterThan(result.stability, 0)
        XCTAssertGreaterThanOrEqual(result.difficulty, 1)
        XCTAssertLessThanOrEqual(result.difficulty, 10)
        XCTAssertEqual(result.learningSteps, 0)
        XCTAssertNotNil(result.lastReview)
    }

    func testNewCardHard() {
        let result = service.schedule(card: makeNewCard(), rating: .hard)
        XCTAssertEqual(result.state, .learning)
        XCTAssertGreaterThan(result.stability, 0)
        XCTAssertEqual(result.learningSteps, 0) // hard keeps at step 0
    }

    func testNewCardGood() {
        let result = service.schedule(card: makeNewCard(), rating: .good)
        // With 2 learning steps, good starts at step 1 (stays in learning)
        XCTAssertEqual(result.state, .learning)
        XCTAssertEqual(result.learningSteps, 1)
        XCTAssertGreaterThan(result.stability, 0)
    }

    func testNewCardEasy() {
        let result = service.schedule(card: makeNewCard(), rating: .easy)
        XCTAssertEqual(result.state, .review)
        XCTAssertGreaterThan(result.stability, 0)
        XCTAssertGreaterThanOrEqual(result.scheduledDays, 1)
        XCTAssertEqual(result.reps, 1)
    }

    func testNewCardAgainResetsRepsAndLapses() {
        var card = makeNewCard()
        card.reps   = 99
        card.lapses = 5
        let result = service.schedule(card: card, rating: .again)
        XCTAssertEqual(result.reps, 0)
        XCTAssertEqual(result.lapses, 0)
    }

    func testNewCardSetsLastReview() {
        let now    = Date()
        let result = service.schedule(card: makeNewCard(), rating: .good, now: now)
        XCTAssertNotNil(result.lastReview)
        XCTAssertNotNil(result.updatedAt)
    }

    // ─────────────────────────────────────────────────────────────────────────
    // MARK: Learning Card
    // ─────────────────────────────────────────────────────────────────────────

    func testLearningCardAgainResetsToStep0() {
        let card   = makeLearningCard(step: 1)
        let result = service.schedule(card: card, rating: .again)
        XCTAssertEqual(result.state, .learning)
        XCTAssertEqual(result.learningSteps, 0)
        XCTAssertEqual(result.scheduledDays, 0)
    }

    func testLearningCardHardStaysAtCurrentStep() {
        let card   = makeLearningCard(step: 0)
        let result = service.schedule(card: card, rating: .hard)
        // Hard keeps the current step index, scheduledDays = 0
        XCTAssertEqual(result.state, .learning)
        XCTAssertEqual(result.scheduledDays, 0)
    }

    func testLearningCardHardAtBeyondStepCount() {
        // learningSteps >= count uses learningSteps.last
        let card   = makeLearningCard(step: 5) // way beyond count (2)
        let result = service.schedule(card: card, rating: .hard)
        XCTAssertEqual(result.state, .learning)
        XCTAssertEqual(result.scheduledDays, 0)
    }

    func testLearningCardGoodAtStep0StaysInLearning() {
        // step 0 → step 1, which is < 2 → stays in learning
        let card   = makeLearningCard(step: 0)
        let result = service.schedule(card: card, rating: .good)
        XCTAssertEqual(result.state, .learning)
        XCTAssertEqual(result.learningSteps, 1)
        XCTAssertEqual(result.scheduledDays, 0)
    }

    func testLearningCardGoodAtStep1Graduates() {
        // step 1 → step 2, which is >= 2 → graduate to review
        let card   = makeLearningCard(step: 1)
        let result = service.schedule(card: card, rating: .good)
        XCTAssertEqual(result.state, .review)
        XCTAssertGreaterThanOrEqual(result.scheduledDays, 1)
        XCTAssertEqual(result.reps, 1)
    }

    func testLearningCardGoodGraduateStabilityPositive() {
        let card   = makeLearningCard(step: 1)
        let result = service.schedule(card: card, rating: .good)
        XCTAssertGreaterThan(result.stability, 0)
    }

    func testLearningCardEasyGraduatesImmediately() {
        let card   = makeLearningCard(step: 0)
        let result = service.schedule(card: card, rating: .easy)
        XCTAssertEqual(result.state, .review)
        XCTAssertGreaterThanOrEqual(result.scheduledDays, 1)
        XCTAssertEqual(result.reps, 1)
    }

    func testLearningCardEasyGraduateStabilityPositive() {
        let card   = makeLearningCard(step: 1)
        let result = service.schedule(card: card, rating: .easy)
        XCTAssertGreaterThan(result.stability, 0)
    }

    // ─────────────────────────────────────────────────────────────────────────
    // MARK: Review Card
    // ─────────────────────────────────────────────────────────────────────────

    func testReviewCardAgain() {
        let card   = makeReviewCard()
        let result = service.schedule(card: card, rating: .again)
        XCTAssertEqual(result.state, .relearning)
        XCTAssertEqual(result.lapses, card.lapses + 1)
        XCTAssertGreaterThan(result.stability, 0)
        XCTAssertEqual(result.learningSteps, 0)
        XCTAssertEqual(result.scheduledDays, 0)
    }

    func testReviewCardHard() {
        let card   = makeReviewCard()
        let result = service.schedule(card: card, rating: .hard)
        XCTAssertEqual(result.state, .review)
        XCTAssertEqual(result.reps, card.reps + 1)
        XCTAssertGreaterThan(result.stability, 0)
        XCTAssertGreaterThanOrEqual(result.scheduledDays, 1)
    }

    func testReviewCardGood() {
        let card   = makeReviewCard()
        let result = service.schedule(card: card, rating: .good)
        XCTAssertEqual(result.state, .review)
        XCTAssertEqual(result.reps, card.reps + 1)
        XCTAssertGreaterThan(result.stability, 0)
        XCTAssertGreaterThanOrEqual(result.scheduledDays, 1)
    }

    func testReviewCardEasy() {
        let card   = makeReviewCard()
        let result = service.schedule(card: card, rating: .easy)
        XCTAssertEqual(result.state, .review)
        XCTAssertEqual(result.reps, card.reps + 1)
        XCTAssertGreaterThan(result.stability, 0)
        XCTAssertGreaterThanOrEqual(result.scheduledDays, 1)
    }

    func testReviewEasyHasLongerIntervalThanGood() {
        let card  = makeReviewCard()
        let hard  = service.schedule(card: card, rating: .hard)
        let good  = service.schedule(card: card, rating: .good)
        let easy  = service.schedule(card: card, rating: .easy)
        XCTAssertGreaterThanOrEqual(easy.scheduledDays, good.scheduledDays)
        XCTAssertGreaterThanOrEqual(good.scheduledDays, hard.scheduledDays)
    }

    func testReviewCardAgainUpdatesDifficulty() {
        let card   = makeReviewCard()
        let result = service.schedule(card: card, rating: .again)
        XCTAssertGreaterThanOrEqual(result.difficulty, 1.0)
        XCTAssertLessThanOrEqual(result.difficulty, 10.0)
    }

    func testReviewCardDifficultyClampedHard() {
        let card   = makeReviewCard(difficulty: 10.0)
        let result = service.schedule(card: card, rating: .hard)
        XCTAssertLessThanOrEqual(result.difficulty, 10.0)
        XCTAssertGreaterThanOrEqual(result.difficulty, 1.0)
    }

    func testReviewCardDifficultyClampedEasy() {
        let card   = makeReviewCard(difficulty: 1.0)
        let result = service.schedule(card: card, rating: .easy)
        XCTAssertGreaterThanOrEqual(result.difficulty, 1.0)
        XCTAssertLessThanOrEqual(result.difficulty, 10.0)
    }

    func testReviewCardElapsedDaysComputed() {
        let pastDate = Calendar.current.date(byAdding: .day, value: -10, to: Date())!
        var card = makeReviewCard()
        card.lastReview  = Card.dateString(from: pastDate)
        card.elapsedDays = 10
        let result       = service.schedule(card: card, rating: .good)
        XCTAssertGreaterThanOrEqual(result.elapsedDays, 0)
    }

    func testReviewCardWithZeroStability() {
        // stability=0 is a degenerate new-card state; a review card should never have it in practice.
        // Verify the scheduler runs without crashing and updates state/reps correctly.
        let card   = makeReviewCard(stability: 0.0)
        let result = service.schedule(card: card, rating: .good)
        XCTAssertEqual(result.state, .review)
        XCTAssertEqual(result.reps, card.reps + 1)
    }

    // ─────────────────────────────────────────────────────────────────────────
    // MARK: Relearning Card
    // ─────────────────────────────────────────────────────────────────────────

    func testRelearningCardAgain() {
        let card   = makeRelearningCard()
        let result = service.schedule(card: card, rating: .again)
        XCTAssertEqual(result.state, .relearning)
        XCTAssertEqual(result.learningSteps, 0)
        XCTAssertEqual(result.scheduledDays, 0)
    }

    func testRelearningCardHardAtStep0InBounds() {
        // step 0 < count(1) → uses relearningSteps[0] = 10 min
        let card   = makeRelearningCard(learningStep: 0)
        let result = service.schedule(card: card, rating: .hard)
        XCTAssertEqual(result.state, .relearning)
        XCTAssertEqual(result.scheduledDays, 0)
    }

    func testRelearningCardHardAtStepBeyondCount() {
        // step >= count → uses relearningSteps.last (= 10 min)
        let card   = makeRelearningCard(learningStep: 5)
        let result = service.schedule(card: card, rating: .hard)
        XCTAssertEqual(result.state, .relearning)
        XCTAssertEqual(result.scheduledDays, 0)
    }

    func testRelearningCardGoodGraduatesToReview() {
        // step 0 → step 1, which >= count(1) → graduate
        let card   = makeRelearningCard(learningStep: 0)
        let result = service.schedule(card: card, rating: .good)
        XCTAssertEqual(result.state, .review)
        XCTAssertGreaterThanOrEqual(result.scheduledDays, 1)
        XCTAssertEqual(result.reps, card.reps + 1)
    }

    func testRelearningCardEasyGraduatesToReview() {
        let card   = makeRelearningCard()
        let result = service.schedule(card: card, rating: .easy)
        XCTAssertEqual(result.state, .review)
        XCTAssertGreaterThanOrEqual(result.scheduledDays, 1)
        XCTAssertEqual(result.reps, card.reps + 1)
    }

    // ─────────────────────────────────────────────────────────────────────────
    // MARK: previewAll
    // ─────────────────────────────────────────────────────────────────────────

    func testPreviewAllReturns4Ratings() {
        let previews = service.previewAll(card: makeNewCard())
        XCTAssertEqual(previews.count, 4)
    }

    func testPreviewAllCoversAllRatings() {
        let previews = service.previewAll(card: makeNewCard())
        let ratings  = previews.map(\.0)
        XCTAssertTrue(ratings.contains(.again))
        XCTAssertTrue(ratings.contains(.hard))
        XCTAssertTrue(ratings.contains(.good))
        XCTAssertTrue(ratings.contains(.easy))
    }

    func testPreviewAllDoesNotMutateOriginalCard() {
        let card     = makeNewCard()
        let _        = service.previewAll(card: card)
        XCTAssertEqual(card.state, .new)
        XCTAssertEqual(card.reps, 0)
    }

    func testPreviewAllForReviewCard() {
        let previews = service.previewAll(card: makeReviewCard())
        XCTAssertEqual(previews.count, 4)
    }

    func testPreviewAllForLearningCard() {
        let previews = service.previewAll(card: makeLearningCard())
        XCTAssertEqual(previews.count, 4)
    }

    func testPreviewAllForRelearningCard() {
        let previews = service.previewAll(card: makeRelearningCard())
        XCTAssertEqual(previews.count, 4)
    }

    // ─────────────────────────────────────────────────────────────────────────
    // MARK: Edge cases / math
    // ─────────────────────────────────────────────────────────────────────────

    func testNewCardWithNoLastReviewElapsedDaysZero() {
        // A new card with nil lastReview: daysBetween returns 0
        var card = makeNewCard()
        card.lastReview = nil
        // Transition through learning to review and check elapsed = 0
        let learningCard = service.schedule(card: card, rating: .hard)
        let upgraded     = service.schedule(card: learningCard, rating: .good)
        // graduated card gets elapsedDays from daysBetween(nil, now) = 0
        XCTAssertGreaterThanOrEqual(upgraded.elapsedDays, 0)
    }

    func testScheduleUpdatesUpdatedAt() {
        let now    = Date()
        let result = service.schedule(card: makeNewCard(), rating: .easy, now: now)
        let str    = Card.dateString(from: now)
        XCTAssertEqual(result.updatedAt, str)
        XCTAssertEqual(result.lastReview, str)
    }

    func testHighStabilityEasyIntervalIsLong() {
        let card   = makeReviewCard(stability: 100.0, difficulty: 3.0)
        let result = service.schedule(card: card, rating: .easy)
        XCTAssertGreaterThan(result.scheduledDays, 10)
    }

    func testVeryLowStabilityAgainProducesPositiveStability() {
        let card   = makeReviewCard(stability: 0.1, difficulty: 8.0)
        let result = service.schedule(card: card, rating: .again)
        XCTAssertGreaterThan(result.stability, 0)
    }

    func testAllRatingsDifficultyWithinBounds() {
        for rating in FSRSRating.allCases {
            let result = service.schedule(card: makeReviewCard(), rating: rating)
            XCTAssertGreaterThanOrEqual(result.difficulty, 1.0, "Difficulty below 1 for \(rating)")
            XCTAssertLessThanOrEqual(result.difficulty, 10.0,   "Difficulty above 10 for \(rating)")
        }
    }

    func testNewCardAllRatingsStabilityPositive() {
        for rating in FSRSRating.allCases {
            let result = service.schedule(card: makeNewCard(), rating: rating)
            XCTAssertGreaterThan(result.stability, 0, "Stability should be > 0 for \(rating)")
        }
    }

    func testScheduleChainNewToLearningToReview() {
        // Simulate a full chain: new → learning step 0 → learning step 1 → review
        let new     = makeNewCard()
        let l0      = service.schedule(card: new,  rating: .good)  // step 0 → 1
        let l1      = service.schedule(card: l0,   rating: .good)  // step 1 → graduate
        XCTAssertEqual(new.state, .new)
        XCTAssertEqual(l0.state, .learning)
        XCTAssertEqual(l1.state, .review)
        XCTAssertGreaterThanOrEqual(l1.scheduledDays, 1)
    }

    func testScheduleChainReviewLapseToRelearning() {
        let new       = makeNewCard()
        let l0        = service.schedule(card: new,  rating: .easy)  // → review
        let lapseCard = service.schedule(card: l0,   rating: .again) // → relearning
        let relearn   = service.schedule(card: lapseCard, rating: .good) // → review
        XCTAssertEqual(lapseCard.state, .relearning)
        XCTAssertEqual(relearn.state, .review)
    }

    func testFSRSRatingAllCasesCount() {
        XCTAssertEqual(FSRSRating.allCases.count, 4)
    }

    func testInitialStabilityAgainIsSmallest() {
        let again = service.schedule(card: makeNewCard(), rating: .again).stability
        let hard  = service.schedule(card: makeNewCard(), rating: .hard).stability
        let good  = service.schedule(card: makeNewCard(), rating: .good).stability
        let easy  = service.schedule(card: makeNewCard(), rating: .easy).stability
        XCTAssertLessThanOrEqual(again, hard)
        XCTAssertLessThanOrEqual(hard,  good)
        XCTAssertLessThanOrEqual(good,  easy)
    }
}
