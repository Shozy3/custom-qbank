import SwiftUI

/// Card-by-card cram loop — warm academic redesign.
struct CramSessionView: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.dismiss) private var dismiss

    let kind: QuestionKind
    var deckId: Int64?  = nil
    var classId: Int64? = nil

    @State private var questions: [Question] = []
    @State private var currentIndex    = 0
    @State private var selectedAnswer: String?
    @State private var showAnswer      = false
    @State private var sessionComplete = false
    @State private var correctCount    = 0
    @State private var summaryAppeared = false

    // MARK: - Body

    var body: some View {
        ZStack {
            QB.Colors.background.ignoresSafeArea()
            VStack(spacing: 0) {
                if sessionComplete {
                    sessionSummary
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                } else if questions.isEmpty {
                    EmptyStateView(
                        icon: "doc.text.magnifyingglass",
                        title: "No Questions",
                        subtitle: "No \(kind.displayName.lowercased()) questions available."
                    )
                } else {
                    sessionContent
                }
            }
        }
        .task { await loadQuestions() }
    }

    // MARK: - Session content

    private var sessionContent: some View {
        VStack(spacing: 0) {
            progressHeader

            ScrollView {
                VStack(spacing: QB.Spacing.lg) {
                    if let question = currentQuestion {
                        QBCard(style: .elevated) {
                            QuestionCardView(
                                question: question,
                                questionNumber: currentIndex + 1,
                                totalQuestions: questions.count,
                                showAnswer: showAnswer,
                                selectedAnswer: selectedAnswer,
                                onAnswer: { answer in
                                    selectedAnswer = answer
                                    showAnswer = true
                                    checkAnswer(question: question, answer: answer)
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
                        .id(currentIndex)
                        .transition(.asymmetric(
                            insertion: .move(edge: .trailing).combined(with: .opacity),
                            removal:   .move(edge: .leading).combined(with: .opacity)
                        ))

                        if showAnswer {
                            QBButton(title: "Next", icon: "arrow.right") {
                                withAnimation(QB.Motion.spring) { advanceToNext() }
                            }
                            .padding(.horizontal, QB.Spacing.xl)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                        }
                    }
                }
                .padding(QB.Spacing.xl)
                .animation(QB.Motion.spring, value: showAnswer)
            }
        }
    }

    // MARK: - Progress header

    private var progressHeader: some View {
        let kindColor: Color = kind == .memory ? QB.Colors.success : QB.Colors.hard

        return VStack(spacing: QB.Spacing.xs) {
            HStack {
                // Kind badge
                HStack(spacing: 4) {
                    Circle()
                        .fill(kindColor)
                        .frame(width: 6, height: 6)
                    Text(kind.displayName)
                        .font(QB.Typography.smallCap)
                        .foregroundColor(kindColor)
                }
                .padding(.horizontal, QB.Spacing.sm)
                .padding(.vertical, 3)
                .background(Capsule().fill(kindColor.opacity(0.12)))

                Spacer()

                Text("\(currentIndex + 1) of \(questions.count)")
                    .font(QB.Typography.caption)
                    .foregroundColor(QB.Colors.textSecondary)
                    .contentTransition(.numericText())

                Spacer()

                Button("End") {
                    withAnimation(QB.Motion.fade) { sessionComplete = true }
                }
                .font(QB.Typography.caption)
                .foregroundColor(QB.Colors.textTertiary)
                .buttonStyle(.plain)
            }
            .padding(.horizontal, QB.Spacing.lg)
            .padding(.top, QB.Spacing.md)

            // Amber gradient progress bar
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(QB.Colors.border.opacity(0.2))
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(LinearGradient(
                            colors: [kindColor.opacity(0.7), kindColor],
                            startPoint: .leading, endPoint: .trailing))
                        .frame(width: geo.size.width * progress)
                        .animation(QB.Motion.snappy, value: progress)
                }
            }
            .frame(height: 3)

            Divider().opacity(0.4)
        }
    }

    // MARK: - Summary

    private var sessionSummary: some View {
        let answered = min(currentIndex + (showAnswer ? 1 : 0), questions.count)
        let incorrectCount = answered - correctCount
        let pct = answered > 0 ? Double(correctCount) / Double(answered) : 0

        return VStack(spacing: QB.Spacing.xxxl) {
            Spacer()

            // Circular progress ring
            ZStack {
                Circle()
                    .stroke(QB.Colors.border.opacity(0.3), lineWidth: 10)
                    .frame(width: 130, height: 130)
                Circle()
                    .trim(from: 0, to: summaryAppeared ? pct : 0)
                    .stroke(
                        LinearGradient(colors: [QB.Colors.success, QB.Colors.accent],
                                       startPoint: .topLeading, endPoint: .bottomTrailing),
                        style: StrokeStyle(lineWidth: 10, lineCap: .round)
                    )
                    .frame(width: 130, height: 130)
                    .rotationEffect(.degrees(-90))
                    .animation(.spring(response: 1.0, dampingFraction: 0.7).delay(0.2), value: summaryAppeared)

                VStack(spacing: 2) {
                    Text("\(Int(pct * 100))%")
                        .font(QB.Typography.title)
                        .foregroundColor(QB.Colors.textPrimary)
                    Text("correct")
                        .font(QB.Typography.smallCap)
                        .foregroundColor(QB.Colors.textTertiary)
                }
            }
            .scaleEffect(summaryAppeared ? 1 : 0.7)
            .opacity(summaryAppeared ? 1 : 0)

            // Title
            VStack(spacing: QB.Spacing.sm) {
                Text("Cram Complete!")
                    .font(QB.Typography.display)
                    .foregroundColor(QB.Colors.textPrimary)
                Text("\(answered) of \(questions.count) questions answered")
                    .font(QB.Typography.body)
                    .foregroundColor(QB.Colors.textSecondary)
            }
            .opacity(summaryAppeared ? 1 : 0)
            .offset(y: summaryAppeared ? 0 : 10)

            // Stats card
            QBCard(style: .elevated) {
                HStack(spacing: QB.Spacing.xxxl) {
                    statCell(label: "Correct",   value: correctCount,    color: QB.Colors.success)
                    Divider().frame(height: 40)
                    statCell(label: "Incorrect", value: incorrectCount, color: QB.Colors.error)
                }
            }
            .frame(maxWidth: 280)
            .scaleEffect(summaryAppeared ? 1 : 0.9)
            .opacity(summaryAppeared ? 1 : 0)

            QBButton(title: "Done", icon: "checkmark") { dismiss() }
                .opacity(summaryAppeared ? 1 : 0)

            Spacer()
        }
        .frame(maxWidth: .infinity)
        .padding(QB.Spacing.xl)
        .onAppear {
            withAnimation(QB.Motion.bouncy.delay(0.1)) { summaryAppeared = true }
        }
    }

    private func statCell(label: String, value: Int, color: Color) -> some View {
        VStack(spacing: QB.Spacing.xs) {
            Text("\(value)")
                .font(QB.Typography.title)
                .foregroundColor(color)
                .contentTransition(.numericText())
            Text(label)
                .font(QB.Typography.caption)
                .foregroundColor(QB.Colors.textSecondary)
        }
    }

    // MARK: - Logic

    private var currentQuestion: Question? {
        guard currentIndex < questions.count else { return nil }
        return questions[currentIndex]
    }

    private var progress: Double {
        guard !questions.isEmpty else { return 0 }
        return Double(currentIndex) / Double(questions.count)
    }

    private func loadQuestions() async {
        guard let cramRepo = appState.cramRepo else { return }
        do {
            if let deckId = deckId {
                questions = try cramRepo.fetchQuestions(kind: kind, deckId: deckId)
            } else if let classId = classId {
                questions = try cramRepo.fetchQuestions(kind: kind, classId: classId)
            } else {
                questions = try cramRepo.fetchQuestions(kind: kind)
            }
        } catch {
            print("Failed to load cram questions: \(error)")
        }
    }

    private func checkAnswer(question: Question, answer: String) {
        let isCorrect = answer.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            == question.correctAnswer.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if isCorrect { correctCount += 1 }
        if let qId = question.id {
            try? appState.cramRepo?.logPractice(questionId: qId)
        }
    }

    private func advanceToNext() {
        selectedAnswer = nil
        showAnswer = false
        currentIndex += 1
        if currentIndex >= questions.count {
            sessionComplete = true
        }
    }

    // MARK: - Flag / Omit / Notes

    private func toggleFlag(_ question: Question) {
        guard let id = question.id, currentIndex < questions.count else { return }
        if question.isFlagged {
            try? appState.questionRepo?.unflagQuestion(id: id)
        } else {
            try? appState.questionRepo?.flagQuestion(id: id)
        }
        questions[currentIndex].isFlagged.toggle()
    }

    private func toggleOmit(_ question: Question) {
        guard let id = question.id, currentIndex < questions.count else { return }
        if question.isOmitted {
            try? appState.questionRepo?.restoreQuestion(id: id)
        } else {
            try? appState.questionRepo?.omitQuestion(id: id)
        }
        questions[currentIndex].isOmitted.toggle()
    }

    private func saveNotes(_ question: Question, text: String) {
        guard let id = question.id else { return }
        try? appState.questionRepo?.updateNote(id: id, text: text)
    }
}

