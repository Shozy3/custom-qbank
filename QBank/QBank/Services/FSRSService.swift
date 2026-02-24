import Foundation

// MARK: - FSRS Rating
enum FSRSRating: Int, CaseIterable {
    case again = 1
    case hard = 2
    case good = 3
    case easy = 4

    var name: String {
        switch self {
        case .again: return "Again"
        case .hard: return "Hard"
        case .good: return "Good"
        case .easy: return "Easy"
        }
    }
}

// MARK: - FSRS Service (v4.5)
/// Pure scheduling logic — no I/O. Given a card and a rating, returns an updated card.
struct FSRSService {

    // FSRS-4.5 default parameters (w[0]..w[16])
    private let w: [Double] = [
        0.4,    // w0: initial stability for Again
        0.6,    // w1: initial stability for Hard
        2.4,    // w2: initial stability for Good
        5.8,    // w3: initial stability for Easy
        4.93,   // w4: difficulty weight
        0.94,   // w5: difficulty weight
        0.86,   // w6: difficulty weight
        0.01,   // w7: difficulty weight
        1.49,   // w8: stability after success
        0.14,   // w9: stability after success
        0.94,   // w10: stability after fail
        2.18,   // w11: stability after fail
        0.05,   // w12: stability after fail
        0.34,   // w13: stability after fail
        1.26,   // w14: stability after fail
        0.29,   // w15: hard penalty
        2.61    // w16: easy bonus
    ]

    /// Desired retention rate
    private let requestedRetention: Double = 0.9

    /// Learning step intervals in minutes
    private let learningSteps: [Double] = [1, 10]
    private let relearningSteps: [Double] = [10]

    // MARK: - Public API

    /// Schedule a card based on a user's rating. Returns a new Card with updated FSRS fields.
    func schedule(card: Card, rating: FSRSRating, now: Date = Date()) -> Card {
        var updated = card
        let state = card.state

        switch state {
        case .new:
            updated = scheduleNew(card: card, rating: rating, now: now)
        case .learning:
            updated = scheduleLearning(card: card, rating: rating, now: now)
        case .review:
            updated = scheduleReview(card: card, rating: rating, now: now)
        case .relearning:
            updated = scheduleRelearning(card: card, rating: rating, now: now)
        }

        updated.lastReview = Card.dateString(from: now)
        updated.updatedAt = Card.dateString(from: now)
        return updated
    }

    /// Preview: returns an array of (rating, scheduledCard) for all ratings.
    func previewAll(card: Card, now: Date = Date()) -> [(FSRSRating, Card)] {
        FSRSRating.allCases.map { rating in
            (rating, schedule(card: card, rating: rating, now: now))
        }
    }

    // MARK: - New Card

    private func scheduleNew(card: Card, rating: FSRSRating, now: Date) -> Card {
        var c = card
        c.reps = 0
        c.lapses = 0

        let initialStability = initialStability(for: rating)
        let initialDifficulty = initialDifficulty(for: rating)
        c.stability = initialStability
        c.difficulty = clampDifficulty(initialDifficulty)

        switch rating {
        case .again:
            c.state = .learning
            c.learningSteps = 0
            c.scheduledDays = 0
            c.dueAt = Card.dateString(from: now.addingTimeInterval(learningSteps[0] * 60))
        case .hard:
            c.state = .learning
            c.learningSteps = 0
            c.scheduledDays = 0
            c.dueAt = Card.dateString(from: now.addingTimeInterval(learningSteps[0] * 60))
        case .good:
            c.state = .learning
            c.learningSteps = 1
            c.scheduledDays = 0
            if learningSteps.count > 1 {
                c.dueAt = Card.dateString(from: now.addingTimeInterval(learningSteps[1] * 60))
            } else {
                // Graduate immediately
                c.state = .review
                let interval = nextInterval(stability: c.stability)
                c.scheduledDays = interval
                c.dueAt = Card.dateString(from: now.addingTimeInterval(Double(interval) * 86400))
            }
        case .easy:
            // Graduate immediately to review
            c.state = .review
            c.reps = 1
            let interval = max(1, nextInterval(stability: c.stability))
            c.scheduledDays = interval
            c.elapsedDays = 0
            c.dueAt = Card.dateString(from: now.addingTimeInterval(Double(interval) * 86400))
        }

        return c
    }

    // MARK: - Learning Card

    private func scheduleLearning(card: Card, rating: FSRSRating, now: Date) -> Card {
        var c = card

        switch rating {
        case .again:
            c.learningSteps = 0
            c.scheduledDays = 0
            c.dueAt = Card.dateString(from: now.addingTimeInterval(learningSteps[0] * 60))
        case .hard:
            c.scheduledDays = 0
            // Stay at current step
            let stepMinutes = c.learningSteps < learningSteps.count
                ? learningSteps[c.learningSteps]
                : learningSteps.last ?? 1
            c.dueAt = Card.dateString(from: now.addingTimeInterval(stepMinutes * 60))
        case .good:
            c.learningSteps += 1
            if c.learningSteps >= learningSteps.count {
                // Graduate to review
                c.state = .review
                c.reps += 1
                c.elapsedDays = daysBetween(card.lastReviewDate, and: now)
                c.stability = nextStabilityAfterSuccess(
                    d: c.difficulty, s: max(c.stability, 0.01),
                    r: retrievability(elapsedDays: c.elapsedDays, stability: max(c.stability, 0.01)),
                    rating: .good
                )
                let interval = max(1, nextInterval(stability: c.stability))
                c.scheduledDays = interval
                c.dueAt = Card.dateString(from: now.addingTimeInterval(Double(interval) * 86400))
            } else {
                c.scheduledDays = 0
                let stepMinutes = learningSteps[c.learningSteps]
                c.dueAt = Card.dateString(from: now.addingTimeInterval(stepMinutes * 60))
            }
        case .easy:
            // Graduate immediately
            c.state = .review
            c.reps += 1
            c.elapsedDays = daysBetween(card.lastReviewDate, and: now)
            c.stability = nextStabilityAfterSuccess(
                d: c.difficulty, s: max(c.stability, 0.01),
                r: retrievability(elapsedDays: c.elapsedDays, stability: max(c.stability, 0.01)),
                rating: .easy
            )
            let interval = max(1, nextInterval(stability: c.stability))
            c.scheduledDays = interval
            c.dueAt = Card.dateString(from: now.addingTimeInterval(Double(interval) * 86400))
        }

        return c
    }

    // MARK: - Review Card

    private func scheduleReview(card: Card, rating: FSRSRating, now: Date) -> Card {
        var c = card
        let elapsed = daysBetween(card.lastReviewDate, and: now)
        c.elapsedDays = elapsed
        let r = retrievability(elapsedDays: elapsed, stability: max(card.stability, 0.01))

        switch rating {
        case .again:
            c.lapses += 1
            c.state = .relearning
            c.learningSteps = 0

            // Update difficulty
            c.difficulty = nextDifficulty(d: card.difficulty, rating: .again)
            // Stability after failure
            c.stability = nextStabilityAfterFailure(d: c.difficulty, s: card.stability, r: r)
            c.scheduledDays = 0
            c.dueAt = Card.dateString(from: now.addingTimeInterval(relearningSteps[0] * 60))

        case .hard:
            c.reps += 1
            c.difficulty = nextDifficulty(d: card.difficulty, rating: .hard)
            c.stability = nextStabilityAfterSuccess(d: c.difficulty, s: card.stability, r: r, rating: .hard)
            let interval = max(1, nextInterval(stability: c.stability))
            c.scheduledDays = interval
            c.dueAt = Card.dateString(from: now.addingTimeInterval(Double(interval) * 86400))

        case .good:
            c.reps += 1
            c.difficulty = nextDifficulty(d: card.difficulty, rating: .good)
            c.stability = nextStabilityAfterSuccess(d: c.difficulty, s: card.stability, r: r, rating: .good)
            let interval = max(1, nextInterval(stability: c.stability))
            c.scheduledDays = interval
            c.dueAt = Card.dateString(from: now.addingTimeInterval(Double(interval) * 86400))

        case .easy:
            c.reps += 1
            c.difficulty = nextDifficulty(d: card.difficulty, rating: .easy)
            c.stability = nextStabilityAfterSuccess(d: c.difficulty, s: card.stability, r: r, rating: .easy)
            let interval = max(1, nextInterval(stability: c.stability))
            c.scheduledDays = interval
            c.dueAt = Card.dateString(from: now.addingTimeInterval(Double(interval) * 86400))
        }

        return c
    }

    // MARK: - Relearning Card

    private func scheduleRelearning(card: Card, rating: FSRSRating, now: Date) -> Card {
        var c = card

        switch rating {
        case .again:
            c.learningSteps = 0
            c.scheduledDays = 0
            c.dueAt = Card.dateString(from: now.addingTimeInterval(relearningSteps[0] * 60))

        case .hard:
            c.scheduledDays = 0
            let stepMinutes = c.learningSteps < relearningSteps.count
                ? relearningSteps[c.learningSteps]
                : relearningSteps.last ?? 10
            c.dueAt = Card.dateString(from: now.addingTimeInterval(stepMinutes * 60))

        case .good:
            c.learningSteps += 1
            if c.learningSteps >= relearningSteps.count {
                // Graduate back to review
                c.state = .review
                c.reps += 1
                let interval = max(1, nextInterval(stability: c.stability))
                c.scheduledDays = interval
                c.dueAt = Card.dateString(from: now.addingTimeInterval(Double(interval) * 86400))
            } else {
                c.scheduledDays = 0
                let stepMinutes = relearningSteps[c.learningSteps]
                c.dueAt = Card.dateString(from: now.addingTimeInterval(stepMinutes * 60))
            }

        case .easy:
            c.state = .review
            c.reps += 1
            let interval = max(1, nextInterval(stability: c.stability))
            c.scheduledDays = interval
            c.dueAt = Card.dateString(from: now.addingTimeInterval(Double(interval) * 86400))
        }

        return c
    }

    // MARK: - Core FSRS Formulas

    /// Initial stability for a new card given the first rating
    private func initialStability(for rating: FSRSRating) -> Double {
        return w[rating.rawValue - 1]
    }

    /// Initial difficulty for a new card given the first rating
    private func initialDifficulty(for rating: FSRSRating) -> Double {
        let g = Double(rating.rawValue)
        return clampDifficulty(w[4] - (g - 3.0) * w[5])
    }

    /// Update difficulty after a review
    private func nextDifficulty(d: Double, rating: FSRSRating) -> Double {
        let g = Double(rating.rawValue)
        let newD = d - w[6] * (g - 3.0)
        // Mean reversion towards initial difficulty
        let meanReverted = w[7] * initialDifficulty(for: .easy) + (1 - w[7]) * newD
        return clampDifficulty(meanReverted)
    }

    /// Retrievability (probability of recall) given elapsed days and stability
    private func retrievability(elapsedDays: Int, stability: Double) -> Double {
        guard stability > 0 else { return 0 }
        let t = Double(elapsedDays)
        return pow(1.0 + t / (9.0 * stability), -1.0)
    }

    /// Next stability after a successful review (hard/good/easy on a review card)
    private func nextStabilityAfterSuccess(d: Double, s: Double, r: Double, rating: FSRSRating) -> Double {
        let hardPenalty: Double = (rating == .hard) ? w[15] : 1.0
        let easyBonus: Double = (rating == .easy) ? w[16] : 1.0

        return s * (
            1.0 +
            exp(w[8]) *
            (11.0 - d) *
            pow(s, -w[9]) *
            (exp((1.0 - r) * w[10]) - 1.0) *
            hardPenalty *
            easyBonus
        )
    }

    /// Next stability after a lapse (Again on a review card)
    private func nextStabilityAfterFailure(d: Double, s: Double, r: Double) -> Double {
        return w[11] *
            pow(d, -w[12]) *
            (pow(s + 1.0, w[13]) - 1.0) *
            exp((1.0 - r) * w[14])
    }

    /// Calculate the interval in days for a given stability
    private func nextInterval(stability: Double) -> Int {
        guard stability > 0 else { return 1 }
        let interval = 9.0 * stability * (1.0 / requestedRetention - 1.0)
        return max(1, Int(round(interval)))
    }

    /// Clamp difficulty to [1, 10]
    private func clampDifficulty(_ d: Double) -> Double {
        min(10.0, max(1.0, d))
    }

    /// Calculate days between two dates
    private func daysBetween(_ from: Date?, and to: Date) -> Int {
        guard let from = from else { return 0 }
        let calendar = Calendar.current
        let components = calendar.dateComponents([.day], from: from, to: to)
        return max(0, components.day ?? 0)
    }
}
