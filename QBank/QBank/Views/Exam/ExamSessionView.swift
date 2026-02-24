import SwiftUI
import Combine

// MARK: - ExamSessionView

/// Full-screen timed exam: test mode (no answer reveal until submit).
struct ExamSessionView: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.dismiss) private var dismiss

    let session: ExamSession
    let questions: [Question]

    @State private var currentIndex = 0
    @State private var answers: [Int: String] = [:]           // index → selected answer
    @State private var flaggedDuringExam: Set<Int> = []       // question indices flagged during exam
    @State private var eliminatedOptions: [Int: Set<String>] = [:] // per-question elimination
    @State private var questionStartTimes: [Int: Date] = [:]  // when user arrived at each question
    @State private var timePerQuestion: [Int: Double] = [:]   // seconds spent per question
    @State private var secondsRemaining: Int = 0
    @State private var totalSecondsElapsed: Int = 0
    @State private var timerCancellable: AnyCancellable? = nil
    @State private var showEndConfirm = false
    @State private var showResults = false
    @State private var finalizedSession: ExamSession? = nil
    @State private var examAnswers: [ExamAnswer] = []
    @State private var hasSubmitted = false

    private var isTimed: Bool { session.timeLimitSeconds > 0 }

    var body: some View {
        ZStack {
            QB.Colors.background.ignoresSafeArea()

            if showResults, let s = finalizedSession {
                ExamResultsView(session: s, questions: questions, answers: examAnswers)
                    .environmentObject(appState)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            } else {
                VStack(spacing: 0) {
                    topBar
                    Divider().opacity(0.4)
                    questionArea
                    Divider().opacity(0.4)
                    bottomBar
                }
            }
        }
        .animation(QB.Motion.spring, value: showResults)
        .onAppear { startSession() }
        .onDisappear { timerCancellable?.cancel() }
        .sheet(isPresented: $showEndConfirm) {
            endExamConfirmSheet
        }
    }

    // MARK: - Top Bar

    private var topBar: some View {
        HStack(spacing: QB.Spacing.lg) {
            // Question counter
            Text("Q \(currentIndex + 1) / \(questions.count)")
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundColor(QB.Colors.textPrimary)

            Spacer()

            // Timer (if timed)
            if isTimed {
                timerPill
            } else {
                elapsedTimePill
            }

            Spacer()

            // Flag toggle
            Button {
                withAnimation(QB.Motion.snappy) {
                    if flaggedDuringExam.contains(currentIndex) {
                        flaggedDuringExam.remove(currentIndex)
                    } else {
                        flaggedDuringExam.insert(currentIndex)
                    }
                }
            } label: {
                Image(systemName: flaggedDuringExam.contains(currentIndex) ? "flag.fill" : "flag")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(flaggedDuringExam.contains(currentIndex) ? QB.Colors.accent : QB.Colors.textTertiary)
            }
            .buttonStyle(.plain)

            // End exam
            Button("End Exam") {
                showEndConfirm = true
            }
            .font(.system(size: 13, weight: .medium))
            .foregroundColor(QB.Colors.error)
            .buttonStyle(.plain)
        }
        .padding(.horizontal, QB.Spacing.xl)
        .padding(.vertical, QB.Spacing.md)
        .background(QB.Colors.surface)
    }

    private var timerPill: some View {
        let pct = Double(secondsRemaining) / Double(max(session.timeLimitSeconds, 1))
        let color: Color = pct < 0.1 ? QB.Colors.error : (pct < 0.2 ? QB.Colors.warning : QB.Colors.textSecondary)

        return HStack(spacing: QB.Spacing.xs) {
            Image(systemName: "clock.fill")
                .font(.system(size: 11))
            Text(formatTime(secondsRemaining))
                .font(.system(size: 13, weight: .bold, design: .monospaced))
                .contentTransition(.numericText())
        }
        .foregroundColor(color)
        .padding(.horizontal, QB.Spacing.md)
        .padding(.vertical, QB.Spacing.xs)
        .background(
            Capsule().fill(color.opacity(0.12))
        )
    }

    private var elapsedTimePill: some View {
        HStack(spacing: QB.Spacing.xs) {
            Image(systemName: "clock")
                .font(.system(size: 11))
            Text(formatTime(totalSecondsElapsed))
                .font(.system(size: 13, weight: .medium, design: .monospaced))
                .contentTransition(.numericText())
        }
        .foregroundColor(QB.Colors.textTertiary)
        .padding(.horizontal, QB.Spacing.md)
        .padding(.vertical, QB.Spacing.xs)
        .background(Capsule().fill(QB.Colors.border.opacity(0.2)))
    }

    // MARK: - Question Area

    private var questionArea: some View {
        ScrollView(showsIndicators: false) {
            if currentIndex < questions.count {
                let question = questions[currentIndex]
                VStack(alignment: .leading, spacing: QB.Spacing.xl) {
                    examQuestionHeader(question)
                    examQuestionBody(question)
                    Divider().background(QB.Colors.border)
                    examInputSection(question)
                }
                .padding(QB.Spacing.xxl)
                .id(currentIndex)
                .transition(.asymmetric(
                    insertion: .move(edge: .trailing).combined(with: .opacity),
                    removal: .move(edge: .leading).combined(with: .opacity)
                ))
            }
        }
        .animation(QB.Motion.spring, value: currentIndex)
    }

    private func examQuestionHeader(_ question: Question) -> some View {
        HStack(alignment: .center, spacing: QB.Spacing.sm) {
            Text("Question \(currentIndex + 1) of \(questions.count)")
                .font(QB.Typography.smallCap)
                .foregroundColor(QB.Colors.textTertiary)
                .tracking(0.5)
            Spacer()
            Text(question.questionType.displayName)
                .font(.system(size: 11, weight: .semibold))
                .padding(.horizontal, 8).padding(.vertical, 4)
                .background(Capsule().fill(QB.Colors.accentSubtle))
                .foregroundColor(QB.Colors.accentDark)
        }
    }

    private func examQuestionBody(_ question: Question) -> some View {
        RichContentView(content: question.questionText)
            .font(.system(size: 18, weight: .semibold))
            .foregroundColor(QB.Colors.textPrimary)
            .lineSpacing(4)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private func examInputSection(_ question: Question) -> some View {
        switch question.questionType {
        case .multipleChoice:
            examMCView(question)
        default:
            examTextView(question)
        }
    }

    // MARK: - MC View (Exam Mode — no reveal)

    private func examMCView(_ question: Question) -> some View {
        let eliminated = eliminatedOptions[currentIndex] ?? []
        return VStack(spacing: QB.Spacing.sm) {
            ForEach(Array(question.optionsArray.enumerated()), id: \.offset) { index, option in
                let letter = String(UnicodeScalar(65 + index)!)
                let isSelected = answers[currentIndex] == option
                let isEliminated = eliminated.contains(option)

                ExamMCOptionRow(
                    letter: letter,
                    text: option,
                    isSelected: isSelected,
                    isEliminated: isEliminated,
                    onSelect: {
                        if !isEliminated {
                            withAnimation(QB.Motion.snappy) { answers[currentIndex] = option }
                        }
                    },
                    onEliminate: {
                        withAnimation(QB.Motion.snappy) {
                            var set = eliminatedOptions[currentIndex] ?? []
                            if set.contains(option) {
                                set.remove(option)
                            } else {
                                set.insert(option)
                                // Deselect if currently selected and now eliminated
                                if answers[currentIndex] == option {
                                    answers[currentIndex] = nil
                                }
                            }
                            eliminatedOptions[currentIndex] = set
                        }
                    }
                )
            }
        }
    }

    // MARK: - Text Answer View (Exam Mode)

    private func examTextView(_ question: Question) -> some View {
        let binding = Binding<String>(
            get: { answers[currentIndex] ?? "" },
            set: { answers[currentIndex] = $0 }
        )
        return VStack(alignment: .leading, spacing: QB.Spacing.sm) {
            ZStack(alignment: .topLeading) {
                if (answers[currentIndex] ?? "").isEmpty {
                    Text("Type your answer…")
                        .font(QB.Typography.body)
                        .foregroundColor(QB.Colors.textTertiary)
                        .padding(.top, 9).padding(.leading, 6)
                        .allowsHitTesting(false)
                }
                TextEditor(text: binding)
                    .font(QB.Typography.body)
                    .foregroundColor(QB.Colors.textPrimary)
                    .frame(minHeight: 70)
                    .scrollContentBackground(.hidden)
            }
            .padding(QB.Spacing.sm)
            .background(
                RoundedRectangle(cornerRadius: QB.Radius.small, style: .continuous)
                    .fill(QB.Colors.background)
            )
            .overlay(
                RoundedRectangle(cornerRadius: QB.Radius.small, style: .continuous)
                    .strokeBorder(QB.Colors.border, lineWidth: 1)
            )
        }
    }

    // MARK: - Bottom Bar

    private var bottomBar: some View {
        VStack(spacing: QB.Spacing.sm) {
            // Question grid strip
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: QB.Spacing.xs) {
                    ForEach(0..<questions.count, id: \.self) { idx in
                        questionDot(idx)
                    }
                }
                .padding(.horizontal, QB.Spacing.md)
            }
            .padding(.vertical, QB.Spacing.sm)

            // Nav buttons
            HStack {
                Button {
                    recordTimeAndNavigate(to: currentIndex - 1)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                        Text("Previous")
                    }
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(currentIndex > 0 ? QB.Colors.textPrimary : QB.Colors.textTertiary)
                }
                .buttonStyle(.plain)
                .disabled(currentIndex == 0)

                Spacer()

                if currentIndex < questions.count - 1 {
                    Button {
                        recordTimeAndNavigate(to: currentIndex + 1)
                    } label: {
                        HStack(spacing: 4) {
                            Text("Next")
                            Image(systemName: "chevron.right")
                        }
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(QB.Colors.textPrimary)
                    }
                    .buttonStyle(.plain)
                } else {
                    QBButton(title: "Submit Exam", icon: "checkmark.circle.fill", style: .primary, isFullWidth: false) {
                        submitExam()
                    }
                }
            }
            .padding(.horizontal, QB.Spacing.xl)
            .padding(.bottom, QB.Spacing.md)
        }
        .background(QB.Colors.surface)
    }

    private func questionDot(_ idx: Int) -> some View {
        let isAnswered = answers[idx] != nil && !(answers[idx]?.isEmpty ?? true)
        let isFlagged = flaggedDuringExam.contains(idx)
        let isCurrent = idx == currentIndex

        return Button {
            recordTimeAndNavigate(to: idx)
        } label: {
            ZStack {
                Circle()
                    .fill(dotFill(isAnswered: isAnswered, isCurrent: isCurrent))
                    .frame(width: 28, height: 28)
                if isFlagged {
                    Circle()
                        .strokeBorder(QB.Colors.accent, lineWidth: 2)
                        .frame(width: 28, height: 28)
                }
                Text("\(idx + 1)")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundColor(dotTextColor(isAnswered: isAnswered, isCurrent: isCurrent))
            }
        }
        .buttonStyle(.plain)
    }

    private func dotFill(isAnswered: Bool, isCurrent: Bool) -> Color {
        if isCurrent { return QB.Colors.accent }
        if isAnswered { return QB.Colors.accentSubtle }
        return QB.Colors.border.opacity(0.3)
    }

    private func dotTextColor(isAnswered: Bool, isCurrent: Bool) -> Color {
        if isCurrent { return .white }
        if isAnswered { return QB.Colors.accentDark }
        return QB.Colors.textTertiary
    }

    // MARK: - End Confirm

    private var endExamConfirmSheet: some View {
        VStack(spacing: QB.Spacing.xl) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 32))
                .foregroundColor(QB.Colors.warning)

            Text("End Exam?")
                .font(QB.Typography.title)
                .foregroundColor(QB.Colors.textPrimary)

            let unanswered = questions.count - answers.filter { !$0.value.isEmpty }.count
            Text("You have \(unanswered) unanswered question\(unanswered == 1 ? "" : "s"). Submitting now will grade your answers as-is.")
                .font(QB.Typography.body)
                .foregroundColor(QB.Colors.textSecondary)
                .multilineTextAlignment(.center)

            HStack(spacing: QB.Spacing.md) {
                QBButton(title: "Cancel", style: .secondary) {
                    showEndConfirm = false
                }
                QBButton(title: "Submit", icon: "checkmark", style: .primary) {
                    showEndConfirm = false
                    submitExam()
                }
            }
        }
        .padding(QB.Spacing.xxl)
        .frame(minWidth: 360)
    }

    // MARK: - Timer Logic

    private func startSession() {
        secondsRemaining = session.timeLimitSeconds
        questionStartTimes[0] = Date()

        timerCancellable = Timer.publish(every: 1, on: .main, in: .common)
            .autoconnect()
            .sink { _ in
                totalSecondsElapsed += 1
                if isTimed {
                    secondsRemaining = max(0, secondsRemaining - 1)
                    if secondsRemaining == 0 {
                        submitExam()
                    }
                }
            }
    }

    private func recordTimeAndNavigate(to newIndex: Int) {
        guard newIndex >= 0, newIndex < questions.count else { return }
        // Record time on current question
        if let start = questionStartTimes[currentIndex] {
            let elapsed = Date().timeIntervalSince(start)
            timePerQuestion[currentIndex, default: 0] += elapsed
        }
        // Set start time on target
        questionStartTimes[newIndex] = Date()

        withAnimation(QB.Motion.spring) {
            currentIndex = newIndex
        }
    }

    // MARK: - Submit

    private func submitExam() {
        guard !hasSubmitted else { return }
        hasSubmitted = true
        timerCancellable?.cancel()

        // Record time on current question
        if let start = questionStartTimes[currentIndex] {
            let elapsed = Date().timeIntervalSince(start)
            timePerQuestion[currentIndex, default: 0] += elapsed
        }

        guard let sessionId = session.id else {
            print("Exam session has no ID; cannot save answers.")
            return
        }

        // Build answers and compute score
        var correctCount = 0
        var builtAnswers: [ExamAnswer] = []

        for (idx, question) in questions.enumerated() {
            guard let questionId = question.id else { continue }
            let selected = answers[idx]
            let isCorrect: Bool
            if let sel = selected, !sel.isEmpty {
                isCorrect = sel.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                    == question.correctAnswer.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            } else {
                isCorrect = false
            }
            if isCorrect { correctCount += 1 }

            let answer = ExamAnswer(
                examSessionId: sessionId,
                questionId: questionId,
                selectedAnswer: selected,
                isCorrect: isCorrect,
                isFlagged: flaggedDuringExam.contains(idx),
                timeSpentSeconds: Int(timePerQuestion[idx, default: 0])
            )
            builtAnswers.append(answer)
        }

        // Persist
        do {
            try appState.examRepo?.saveAnswers(builtAnswers)
            try appState.examRepo?.finalizeSession(
                id: sessionId,
                timeUsedSeconds: totalSecondsElapsed,
                correctCount: correctCount
            )

            // Also persist global flag state for questions flagged during exam
            for idx in flaggedDuringExam {
                if let qId = questions[idx].id {
                    try? appState.examRepo?.flagQuestion(id: qId)
                }
            }
        } catch {
            print("Failed to save exam results: \(error)")
        }

        // Transition to results
        var finalized = session
        finalized.correctCount = correctCount
        finalized.timeUsedSeconds = totalSecondsElapsed
        examAnswers = builtAnswers
        finalizedSession = finalized

        withAnimation(QB.Motion.spring) { showResults = true }
    }

    private func formatTime(_ seconds: Int) -> String {
        let m = seconds / 60
        let s = seconds % 60
        return String(format: "%d:%02d", m, s)
    }
}

// MARK: - ExamMCOptionRow

/// Exam-mode MC row: blue selection (no correctness reveal), right-click to eliminate.
private struct ExamMCOptionRow: View {
    let letter: String
    let text: String
    let isSelected: Bool
    let isEliminated: Bool
    let onSelect: () -> Void
    let onEliminate: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: QB.Spacing.md) {
                // Letter badge
                ZStack {
                    Circle()
                        .fill(circleFill)
                        .frame(width: 30, height: 30)
                    Text(letter)
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundColor(circleTextColor)
                }

                // Option text
                RichContentView(content: text)
                    .strikethrough(isEliminated)
                    .opacity(isEliminated ? 0.4 : 1)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(QB.Colors.easy)
                        .font(.system(size: 16))
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .padding(.horizontal, QB.Spacing.md)
            .padding(.vertical, QB.Spacing.sm + 2)
            .background(
                RoundedRectangle(cornerRadius: QB.Radius.button + 2, style: .continuous)
                    .fill(rowFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: QB.Radius.button + 2, style: .continuous)
                    .strokeBorder(rowBorder, lineWidth: isSelected ? 1.5 : 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(isEliminated)
        .onHover { over in withAnimation(QB.Motion.snappy) { isHovered = over } }
        .contextMenu {
            Button(isEliminated ? "Un-eliminate" : "Eliminate") {
                onEliminate()
            }
        }
    }

    private var circleFill: Color {
        if isEliminated { return QB.Colors.border.opacity(0.3) }
        if isSelected { return QB.Colors.easy }
        return isHovered ? QB.Colors.accentSubtle : QB.Colors.border.opacity(0.5)
    }

    private var circleTextColor: Color {
        if isEliminated { return QB.Colors.textTertiary }
        if isSelected { return .white }
        return QB.Colors.textSecondary
    }

    private var rowFill: Color {
        if isEliminated { return QB.Colors.background.opacity(0.5) }
        if isSelected { return Color(red: 0.88, green: 0.92, blue: 0.99) }
        return isHovered ? QB.Colors.surface : QB.Colors.background
    }

    private var rowBorder: Color {
        if isEliminated { return QB.Colors.border.opacity(0.3) }
        if isSelected { return QB.Colors.easy.opacity(0.5) }
        return isHovered ? QB.Colors.borderStrong : QB.Colors.border
    }
}
