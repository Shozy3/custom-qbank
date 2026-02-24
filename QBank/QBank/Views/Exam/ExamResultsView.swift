import SwiftUI

// MARK: - ExamResultsView

/// Post-exam results: score ring, tag breakdown, question-by-question review.
struct ExamResultsView: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.dismiss) private var dismiss

    let session: ExamSession
    let questions: [Question]
    let answers: [ExamAnswer]

    @State private var appeared = false
    @State private var expandedIndex: Int? = nil
    @State private var showFlaggedOnly = false
    @State private var loadedTagStats: [TagStat] = []

    private var correctCount: Int { answers.filter(\.isCorrect).count }
    private var incorrectCount: Int { answers.filter { !$0.isCorrect && $0.selectedAnswer != nil }.count }
    private var unansweredCount: Int { answers.filter { $0.selectedAnswer == nil || ($0.selectedAnswer?.isEmpty ?? true) }.count }
    private var pct: Double { session.totalQuestions > 0 ? Double(session.correctCount) / Double(session.totalQuestions) : 0 }

    private var displayedQuestions: [(Int, Question, ExamAnswer)] {
        let indexed = questions.enumerated().compactMap { (idx, q) -> (Int, Question, ExamAnswer)? in
            guard idx < answers.count else { return nil }
            return (idx, q, answers[idx])
        }
        if showFlaggedOnly {
            return indexed.filter { $0.2.isFlagged }
        }
        return indexed
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: QB.Spacing.xxl) {
                scoreCard
                tagBreakdown
                questionList
                doneButton
            }
            .padding(QB.Spacing.xxl)
        }
        .background(QB.Colors.background)
        .onAppear {
            withAnimation(QB.Motion.bouncy.delay(0.1)) { appeared = true }
            loadedTagStats = computeTagStats()
        }
    }

    // MARK: - Score Card

    private var scoreCard: some View {
        VStack(spacing: QB.Spacing.xl) {
            // Score ring
            ZStack {
                Circle()
                    .stroke(QB.Colors.border.opacity(0.3), lineWidth: 10)
                    .frame(width: 130, height: 130)
                Circle()
                    .trim(from: 0, to: appeared ? pct : 0)
                    .stroke(
                        LinearGradient(
                            colors: pct >= 0.6 ? [QB.Colors.success, QB.Colors.accent] : [QB.Colors.error, QB.Colors.warning],
                            startPoint: .topLeading, endPoint: .bottomTrailing
                        ),
                        style: StrokeStyle(lineWidth: 10, lineCap: .round)
                    )
                    .frame(width: 130, height: 130)
                    .rotationEffect(.degrees(-90))
                    .animation(.spring(response: 1.0, dampingFraction: 0.7).delay(0.2), value: appeared)

                VStack(spacing: 2) {
                    Text("\(Int(pct * 100))%")
                        .font(QB.Typography.title)
                        .foregroundColor(QB.Colors.textPrimary)
                    Text(session.isPassed ? "Passed" : "Failed")
                        .font(QB.Typography.smallCap)
                        .foregroundColor(session.isPassed ? QB.Colors.success : QB.Colors.error)
                }
            }
            .scaleEffect(appeared ? 1 : 0.7)
            .opacity(appeared ? 1 : 0)

            // Title
            VStack(spacing: QB.Spacing.sm) {
                Text(session.title)
                    .font(QB.Typography.display)
                    .foregroundColor(QB.Colors.textPrimary)
                Text("\(session.totalQuestions) questions • \(session.formattedTimeUsed) elapsed")
                    .font(QB.Typography.body)
                    .foregroundColor(QB.Colors.textSecondary)
            }
            .opacity(appeared ? 1 : 0)
            .offset(y: appeared ? 0 : 10)

            // Stats row
            QBCard(style: .elevated) {
                HStack(spacing: QB.Spacing.xxxl) {
                    statCell("Correct", value: correctCount, color: QB.Colors.success)
                    Divider().frame(height: 40)
                    statCell("Incorrect", value: incorrectCount, color: QB.Colors.error)
                    Divider().frame(height: 40)
                    statCell("Skipped", value: unansweredCount, color: QB.Colors.textTertiary)
                }
            }
            .frame(maxWidth: 400)
            .scaleEffect(appeared ? 1 : 0.9)
            .opacity(appeared ? 1 : 0)
        }
        .frame(maxWidth: .infinity)
    }

    private func statCell(_ label: String, value: Int, color: Color) -> some View {
        VStack(spacing: QB.Spacing.xs) {
            Text("\(value)")
                .font(QB.Typography.title)
                .foregroundColor(color)
            Text(label)
                .font(QB.Typography.caption)
                .foregroundColor(QB.Colors.textSecondary)
        }
    }

    // MARK: - Tag Breakdown

    private var tagBreakdown: some View {
        VStack(alignment: .leading, spacing: QB.Spacing.md) {
            HStack {
                Image(systemName: "chart.bar.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(QB.Colors.accent)
                Text("Performance by Tag")
                    .font(QB.Typography.headline)
                    .foregroundColor(QB.Colors.textPrimary)
            }

            if loadedTagStats.isEmpty {
                Text("No tag data available.")
                    .font(QB.Typography.caption)
                    .foregroundColor(QB.Colors.textTertiary)
            } else {
                QBCard(style: .elevated) {
                    VStack(spacing: QB.Spacing.sm) {
                        ForEach(loadedTagStats, id: \.tagName) { stat in
                            tagRow(stat)
                        }
                    }
                }
            }
        }
        .opacity(appeared ? 1 : 0)
        .animation(QB.Motion.spring.delay(0.2), value: appeared)
    }

    private func tagRow(_ stat: TagStat) -> some View {
        VStack(spacing: QB.Spacing.xs) {
            HStack {
                Text(stat.tagName)
                    .font(QB.Typography.caption.weight(.medium))
                    .foregroundColor(QB.Colors.textPrimary)
                Spacer()
                Text("\(Int(stat.pct * 100))% (\(stat.correct)/\(stat.total))")
                    .font(QB.Typography.smallCap)
                    .foregroundColor(stat.pct >= 0.6 ? QB.Colors.success : QB.Colors.error)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(QB.Colors.border.opacity(0.2))
                    RoundedRectangle(cornerRadius: 2)
                        .fill(stat.pct >= 0.6 ? QB.Colors.success : QB.Colors.error)
                        .frame(width: geo.size.width * stat.pct)
                }
            }
            .frame(height: 4)
        }
    }

    // MARK: - Question List

    private var questionList: some View {
        VStack(alignment: .leading, spacing: QB.Spacing.md) {
            HStack {
                Image(systemName: "list.bullet.rectangle.portrait.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(QB.Colors.accent)
                Text("Question Review")
                    .font(QB.Typography.headline)
                    .foregroundColor(QB.Colors.textPrimary)

                Spacer()

                Button {
                    withAnimation(QB.Motion.snappy) { showFlaggedOnly.toggle() }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "flag.fill")
                            .font(.system(size: 11))
                        Text(showFlaggedOnly ? "Show All" : "Flagged Only")
                            .font(QB.Typography.caption.weight(.medium))
                    }
                    .padding(.horizontal, QB.Spacing.sm)
                    .padding(.vertical, QB.Spacing.xs)
                    .background(
                        Capsule()
                            .fill(showFlaggedOnly ? QB.Colors.accent : QB.Colors.surface)
                            .overlay(Capsule().strokeBorder(showFlaggedOnly ? Color.clear : QB.Colors.border, lineWidth: 1))
                    )
                    .foregroundColor(showFlaggedOnly ? .white : QB.Colors.textSecondary)
                }
                .buttonStyle(.plain)
            }

            ForEach(displayedQuestions, id: \.0) { idx, question, answer in
                questionReviewRow(idx: idx, question: question, answer: answer)
            }

            if displayedQuestions.isEmpty && showFlaggedOnly {
                EmptyStateView(
                    icon: "flag.slash",
                    title: "No Flagged Questions",
                    subtitle: "You didn't flag any questions during this exam."
                )
            }
        }
        .opacity(appeared ? 1 : 0)
        .animation(QB.Motion.spring.delay(0.28), value: appeared)
    }

    private func questionReviewRow(idx: Int, question: Question, answer: ExamAnswer) -> some View {
        let isExpanded = expandedIndex == idx

        return QBCard(style: .normal) {
            VStack(alignment: .leading, spacing: isExpanded ? QB.Spacing.md : 0) {
                // Summary row
                Button {
                    withAnimation(QB.Motion.spring) {
                        expandedIndex = isExpanded ? nil : idx
                    }
                } label: {
                    HStack(spacing: QB.Spacing.md) {
                        // Result icon
                        Image(systemName: answer.isCorrect ? "checkmark.circle.fill" : (answer.selectedAnswer == nil ? "minus.circle" : "xmark.circle.fill"))
                            .font(.system(size: 16))
                            .foregroundColor(answer.isCorrect ? QB.Colors.success : (answer.selectedAnswer == nil ? QB.Colors.textTertiary : QB.Colors.error))

                        // Question snippet
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Q\(idx + 1)")
                                .font(QB.Typography.smallCap)
                                .foregroundColor(QB.Colors.textTertiary)
                            Text(question.questionText.prefix(80) + (question.questionText.count > 80 ? "…" : ""))
                                .font(QB.Typography.caption)
                                .foregroundColor(QB.Colors.textPrimary)
                                .lineLimit(1)
                        }

                        Spacer()

                        // Time spent
                        if answer.timeSpentSeconds > 0 {
                            Text(formatTime(answer.timeSpentSeconds))
                                .font(.system(size: 11, weight: .medium, design: .monospaced))
                                .foregroundColor(QB.Colors.textTertiary)
                        }

                        // Flagged pill
                        if answer.isFlagged {
                            Image(systemName: "flag.fill")
                                .font(.system(size: 11))
                                .foregroundColor(QB.Colors.accent)
                        }

                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(QB.Colors.textTertiary)
                            .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    }
                }
                .buttonStyle(.plain)

                // Expanded detail
                if isExpanded {
                    Divider().background(QB.Colors.border)
                    expandedDetail(question: question, answer: answer)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
        }
    }

    private func expandedDetail(question: Question, answer: ExamAnswer) -> some View {
        VStack(alignment: .leading, spacing: QB.Spacing.md) {
            // Full question
            RichContentView(content: question.questionText)
                .font(QB.Typography.body)
                .foregroundColor(QB.Colors.textPrimary)

            // Your answer vs correct
            HStack(spacing: QB.Spacing.xl) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Your Answer")
                        .font(QB.Typography.smallCap)
                        .foregroundColor(QB.Colors.textTertiary)
                    Text(answer.selectedAnswer ?? "—")
                        .font(QB.Typography.body.weight(.medium))
                        .foregroundColor(answer.isCorrect ? QB.Colors.success : QB.Colors.error)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Correct Answer")
                        .font(QB.Typography.smallCap)
                        .foregroundColor(QB.Colors.textTertiary)
                    Text(question.correctAnswer)
                        .font(QB.Typography.body.weight(.medium))
                        .foregroundColor(QB.Colors.success)
                }
            }

            // Explanation
            if let explanation = question.explanation, !explanation.isEmpty {
                VStack(alignment: .leading, spacing: QB.Spacing.sm) {
                    Label("Explanation", systemImage: "text.book.closed.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(QB.Colors.accentDark)
                        .tracking(0.3)
                    RichContentView(content: explanation)
                        .font(QB.Typography.body)
                        .foregroundColor(QB.Colors.textPrimary)
                        .lineSpacing(3)
                }
                .padding(QB.Spacing.md)
                .background(
                    RoundedRectangle(cornerRadius: QB.Radius.small, style: .continuous)
                        .fill(QB.Colors.accentSubtle)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: QB.Radius.small, style: .continuous)
                        .strokeBorder(QB.Colors.accent.opacity(0.18), lineWidth: 1)
                )
            }

            // Notes
            if let notes = question.notes, !notes.isEmpty {
                VStack(alignment: .leading, spacing: QB.Spacing.xs) {
                    Label("My Notes", systemImage: "pencil")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(QB.Colors.textSecondary)
                    Text(notes)
                        .font(QB.Typography.caption)
                        .foregroundColor(QB.Colors.textSecondary)
                }
                .padding(QB.Spacing.sm)
                .background(
                    RoundedRectangle(cornerRadius: QB.Radius.small, style: .continuous)
                        .fill(QB.Colors.surface)
                )
            }
        }
    }

    // MARK: - Done Button

    private var doneButton: some View {
        HStack {
            Spacer()
            QBButton(title: "Done", icon: "checkmark", style: .primary) {
                dismiss()
            }
            Spacer()
        }
        .opacity(appeared ? 1 : 0)
        .animation(QB.Motion.spring.delay(0.35), value: appeared)
    }

    // MARK: - Helpers

    private struct TagStat {
        let tagName: String
        let correct: Int
        let total: Int
        var pct: Double { total > 0 ? Double(correct) / Double(total) : 0 }
    }

    private func computeTagStats() -> [TagStat] {
        // Group answers by tag
        var tagData: [String: (correct: Int, total: Int)] = [:]
        for answer in answers {
            let tags = (try? appState.questionRepo?.fetchTags(questionId: answer.questionId)) ?? []
            if tags.isEmpty {
                // Count under "Untagged"
                var entry = tagData["Untagged", default: (correct: 0, total: 0)]
                entry.total += 1
                if answer.isCorrect { entry.correct += 1 }
                tagData["Untagged"] = entry
            } else {
                for tag in tags {
                    var entry = tagData[tag.name, default: (correct: 0, total: 0)]
                    entry.total += 1
                    if answer.isCorrect { entry.correct += 1 }
                    tagData[tag.name] = entry
                }
            }
        }
        return tagData.map { TagStat(tagName: $0.key, correct: $0.value.correct, total: $0.value.total) }
            .sorted { $0.pct < $1.pct }
    }

    private func formatTime(_ seconds: Int) -> String {
        let m = seconds / 60
        let s = seconds % 60
        return String(format: "%d:%02d", m, s)
    }
}
