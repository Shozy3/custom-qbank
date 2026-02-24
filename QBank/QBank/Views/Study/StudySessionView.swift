import SwiftUI

// MARK: - StudySessionView

/// Full FSRS study session: animated card-by-card review.
struct StudySessionView: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.dismiss) private var dismiss

    var deckId: Int64?  = nil
    var classId: Int64? = nil

    @State private var dueCards:      [Card] = []
    @State private var questions:     [Int64: Question] = [:]
    @State private var currentIndex   = 0
    @State private var selectedAnswer: String?
    @State private var showAnswer     = false
    @State private var showRating     = false
    @State private var sessionComplete = false
    @State private var ratings:       [FSRSRating: Int] = [:]
    @State private var summaryAppeared = false

    var body: some View {
        VStack(spacing: 0) {
            if sessionComplete {
                sessionSummary
                    .transition(.asymmetric(
                        insertion: .opacity.combined(with: .scale(scale: 0.94)),
                        removal: .opacity
                    ))
            } else if dueCards.isEmpty {
                EmptyStateView(
                    icon: "checkmark.circle.fill",
                    title: "No Cards Due",
                    subtitle: "You're all caught up!"
                )
            } else {
                sessionContent
            }
        }
        .background(QB.Colors.background)
        .animation(QB.Motion.spring, value: sessionComplete)
        .task { await loadCards() }
    }

    // MARK: - Progress bar

    private var progressBar: some View {
        VStack(spacing: 0) {
            HStack {
                Text("\(currentIndex) of \(dueCards.count) reviewed")
                    .font(QB.Typography.caption)
                    .foregroundColor(QB.Colors.textSecondary)
                Spacer()
                Button("End Session") { withAnimation(QB.Motion.spring) { sessionComplete = true } }
                    .font(QB.Typography.caption)
                    .foregroundColor(QB.Colors.textTertiary)
                    .buttonStyle(.plain)
            }
            .padding(.horizontal, QB.Spacing.xl)
            .padding(.vertical, QB.Spacing.sm)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Rectangle().fill(QB.Colors.border.opacity(0.3))
                    Rectangle()
                        .fill(
                            LinearGradient(
                                colors: [QB.Colors.accent, QB.Colors.accentHover],
                                startPoint: .leading, endPoint: .trailing
                            )
                        )
                        .frame(width: geo.size.width * progress)
                        .animation(QB.Motion.spring, value: progress)
                }
            }
            .frame(height: 3)
        }
    }

    // MARK: - Session content

    private var sessionContent: some View {
        VStack(spacing: 0) {
            progressBar

            ScrollView(showsIndicators: false) {
                VStack(spacing: QB.Spacing.lg) {
                    if let card = currentCard, let question = currentQuestion {
                        QBCard(style: .elevated, padding: 0) {
                            QuestionCardView(
                                question: question,
                                questionNumber: currentIndex + 1,
                                totalQuestions: dueCards.count,
                                showAnswer: showAnswer,
                                selectedAnswer: selectedAnswer,
                                onAnswer: { answer in
                                    withAnimation(QB.Motion.spring) {
                                        selectedAnswer = answer
                                        showAnswer = true
                                        showRating = true
                                    }
                                },
                                onFlag: {
                                    toggleFlag(question)
                                },
                                onOmit: {
                                    toggleOmit(question)
                                },
                                onNotesChanged: { text in
                                    saveNotes(question, text: text)
                                }
                            )
                        }
                        .transition(.asymmetric(
                            insertion: .move(edge: .trailing).combined(with: .opacity),
                            removal: .move(edge: .leading).combined(with: .opacity)
                        ))
                        .id(currentIndex)

                        if showRating {
                            VStack(spacing: QB.Spacing.md) {
                                Text("How well did you know this?")
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundColor(QB.Colors.textSecondary)
                                RatingButtonRow { rating in
                                    rateCard(card: card, rating: rating)
                                }
                            }
                            .padding(.horizontal, QB.Spacing.sm)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                        }
                    }
                }
                .padding(QB.Spacing.xl)
                .animation(QB.Motion.spring, value: showRating)
            }
        }
    }

    // MARK: - Summary

    private var sessionSummary: some View {
        VStack(spacing: QB.Spacing.xxl) {
            Spacer()

            // Animated seal
            ZStack {
                Circle()
                    .fill(QB.Colors.successSubtle)
                    .frame(width: 120, height: 120)
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 52))
                    .foregroundColor(QB.Colors.success)
            }
            .scaleEffect(summaryAppeared ? 1 : 0.5)
            .opacity(summaryAppeared ? 1 : 0)
            .animation(QB.Motion.bouncy.delay(0.05), value: summaryAppeared)

            VStack(spacing: QB.Spacing.sm) {
                Text("Session Complete!")
                    .font(QB.Typography.display)
                    .foregroundColor(QB.Colors.textPrimary)
                Text("\(currentIndex) card\(currentIndex == 1 ? "" : "s") reviewed")
                    .font(QB.Typography.body)
                    .foregroundColor(QB.Colors.textSecondary)
            }
            .opacity(summaryAppeared ? 1 : 0)
            .offset(y: summaryAppeared ? 0 : 12)
            .animation(QB.Motion.spring.delay(0.12), value: summaryAppeared)

            // Rating breakdown
            QBCard(style: .elevated) {
                VStack(alignment: .leading, spacing: QB.Spacing.md) {
                    Text("Rating Breakdown")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(QB.Colors.textSecondary)
                        .tracking(0.3)

                    ForEach(Array(FSRSRating.allCases.enumerated()), id: \.offset) { idx, rating in
                        HStack(spacing: QB.Spacing.sm) {
                            Circle().fill(ratingColor(rating)).frame(width: 8, height: 8)
                            Text(rating.name)
                                .font(QB.Typography.body)
                                .foregroundColor(QB.Colors.textPrimary)
                            Spacer()
                            Text("\(ratings[rating, default: 0])")
                                .font(.system(size: 14, weight: .bold, design: .rounded))
                                .foregroundColor(ratingColor(rating))
                        }
                        .opacity(summaryAppeared ? 1 : 0)
                        .offset(x: summaryAppeared ? 0 : -16)
                        .animation(QB.Motion.spring.delay(Double(idx) * 0.06 + 0.22), value: summaryAppeared)
                    }
                }
            }
            .frame(maxWidth: 300)
            .opacity(summaryAppeared ? 1 : 0)
            .animation(QB.Motion.spring.delay(0.18), value: summaryAppeared)

            QBButton(title: "Done", icon: "checkmark", style: .primary) { dismiss() }
                .opacity(summaryAppeared ? 1 : 0)
                .animation(QB.Motion.spring.delay(0.32), value: summaryAppeared)

            Spacer()
        }
        .frame(maxWidth: .infinity)
        .padding(QB.Spacing.xl)
        .onAppear {
            withAnimation(QB.Motion.spring.delay(0.08)) { summaryAppeared = true }
        }
    }

    // MARK: - Logic

    private var currentCard: Card? {
        guard currentIndex < dueCards.count else { return nil }
        return dueCards[currentIndex]
    }

    private var currentQuestion: Question? {
        guard let card = currentCard else { return nil }
        return questions[card.questionId]
    }

    private var progress: Double {
        guard !dueCards.isEmpty else { return 0 }
        return Double(currentIndex) / Double(dueCards.count)
    }

    private func loadCards() async {
        guard let studyRepo = appState.studyRepo else { return }
        do {
            if let deckId = deckId {
                dueCards = try studyRepo.fetchDueCardsList(deckId: deckId)
            } else if let classId = classId {
                dueCards = try studyRepo.fetchDueCardsList(classId: classId)
            } else {
                dueCards = try studyRepo.fetchDueCardsList()
            }
            for card in dueCards {
                if let q = try studyRepo.fetchQuestion(for: card) {
                    questions[card.questionId] = q
                }
            }
        } catch {
            print("Failed to load due cards: \(error)")
        }
    }

    private func rateCard(card: Card, rating: FSRSRating) {
        let updatedCard = appState.fsrsService.schedule(card: card, rating: rating, now: Date())
        do {
            try appState.studyRepo?.saveReview(card: updatedCard, outcome: rating.name.lowercased())
        } catch {
            print("Failed to save review: \(error)")
        }
        ratings[rating, default: 0] += 1
        withAnimation(QB.Motion.spring) {
            selectedAnswer = nil
            showAnswer     = false
            showRating     = false
            currentIndex  += 1
            if currentIndex >= dueCards.count { sessionComplete = true }
        }
    }

    private func ratingColor(_ rating: FSRSRating) -> Color {
        switch rating {
        case .again: return QB.Colors.again
        case .hard:  return QB.Colors.hard
        case .good:  return QB.Colors.good
        case .easy:  return QB.Colors.easy
        }
    }

    // MARK: - Flag / Omit / Notes

    private func toggleFlag(_ question: Question) {
        guard let id = question.id else { return }
        if question.isFlagged {
            try? appState.questionRepo?.unflagQuestion(id: id)
        } else {
            try? appState.questionRepo?.flagQuestion(id: id)
        }
        if var q = questions[id] { q.isFlagged.toggle(); questions[id] = q }
    }

    private func toggleOmit(_ question: Question) {
        guard let id = question.id else { return }
        if question.isOmitted {
            try? appState.questionRepo?.restoreQuestion(id: id)
        } else {
            try? appState.questionRepo?.omitQuestion(id: id)
        }
        if var q = questions[id] { q.isOmitted.toggle(); questions[id] = q }
    }

    private func saveNotes(_ question: Question, text: String) {
        guard let id = question.id else { return }
        try? appState.questionRepo?.updateNote(id: id, text: text)
    }
}
