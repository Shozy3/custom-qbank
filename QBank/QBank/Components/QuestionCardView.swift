import SwiftUI

// MARK: - QuestionCardView

/// Full question display with type-specific input and animated answer reveal.
struct QuestionCardView: View {
    let question: Question
    let questionNumber: Int?
    let totalQuestions: Int?
    let showAnswer: Bool
    var selectedAnswer: String?
    var onAnswer: ((String) -> Void)?
    var onFlag: (() -> Void)? = nil
    var onOmit: (() -> Void)? = nil
    var onNotesChanged: ((String) -> Void)? = nil

    @State private var textAnswer: String = ""
    @State private var feedbackVisible = false
    @State private var notesText: String = ""
    @State private var showNotes = false

    init(
        question: Question,
        questionNumber: Int? = nil,
        totalQuestions: Int? = nil,
        showAnswer: Bool = false,
        selectedAnswer: String? = nil,
        onAnswer: ((String) -> Void)? = nil,
        onFlag: (() -> Void)? = nil,
        onOmit: (() -> Void)? = nil,
        onNotesChanged: ((String) -> Void)? = nil
    ) {
        self.question = question
        self.questionNumber = questionNumber
        self.totalQuestions = totalQuestions
        self.showAnswer = showAnswer
        self.selectedAnswer = selectedAnswer
        self.onAnswer = onAnswer
        self.onFlag = onFlag
        self.onOmit = onOmit
        self.onNotesChanged = onNotesChanged
    }

    var body: some View {
        VStack(alignment: .leading, spacing: QB.Spacing.xl) {
            headerRow
            questionBody
            Divider().background(QB.Colors.border)
            inputSection
            if showAnswer {
                answerFeedbackView
                    .transition(.asymmetric(
                        insertion: .move(edge: .bottom).combined(with: .opacity),
                        removal: .opacity
                    ))
            }
            actionBar
            notesSection
        }
        .padding(QB.Spacing.xxl)
        .onChange(of: showAnswer) { shown in
            if shown {
                withAnimation(QB.Motion.spring.delay(0.05)) { feedbackVisible = true }
            } else {
                feedbackVisible = false
            }
        }
    }

    // MARK: - Header

    private var headerRow: some View {
        HStack(alignment: .center, spacing: QB.Spacing.sm) {
            if let num = questionNumber, let total = totalQuestions {
                Text("Question \(num) of \(total)")
                    .font(QB.Typography.smallCap)
                    .foregroundColor(QB.Colors.textTertiary)
                    .tracking(0.5)
            }
            Spacer()
            kindBadge
            typeBadge
        }
    }

    private var typeBadge: some View {
        Text(question.questionType.displayName)
            .font(.system(size: 11, weight: .semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Capsule().fill(QB.Colors.accentSubtle))
            .foregroundColor(QB.Colors.accentDark)
    }

    private var kindBadge: some View {
        let isMemory = question.kind == .memory
        return Text(question.kind.displayName)
            .font(.system(size: 11, weight: .semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Capsule().fill(isMemory ? QB.Colors.successSubtle : QB.Colors.warningSubtle))
            .foregroundColor(isMemory ? QB.Colors.success : QB.Colors.warning)
    }

    // MARK: - Question body

    private var questionBody: some View {
        VStack(alignment: .leading, spacing: QB.Spacing.md) {
            RichContentView(content: question.questionText)
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(QB.Colors.textPrimary)
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)

            // Image (if attached)
            if let imageId = question.imageId, !imageId.isEmpty {
                questionImage(imageId)
            }
        }
    }

    private func questionImage(_ imageId: String) -> some View {
        Group {
            let imageService = ImageStorageService()
            if let data = imageService.load(filename: imageId),
               let nsImage = NSImage(data: data) {
                Image(nsImage: nsImage)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(maxHeight: 300)
                    .clipShape(RoundedRectangle(cornerRadius: QB.Radius.small, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: QB.Radius.small, style: .continuous)
                            .strokeBorder(QB.Colors.border, lineWidth: 1)
                    )
            }
        }
    }

    // MARK: - Input section

    @ViewBuilder
    private var inputSection: some View {
        switch question.questionType {
        case .multipleChoice:
            multipleChoiceView
        default:
            textInputView
        }
    }

    // MARK: - Multiple Choice

    private var multipleChoiceView: some View {
        VStack(spacing: QB.Spacing.sm) {
            ForEach(Array(question.optionsArray.enumerated()), id: \.offset) { index, option in
                let letter = String(UnicodeScalar(65 + index)!)
                let isSelected = selectedAnswer == option
                let isCorrect  = option == question.correctAnswer
                MCOptionRow(
                    letter: letter,
                    text: option,
                    isSelected: isSelected,
                    isCorrect: isCorrect,
                    showResult: showAnswer,
                    disabled: showAnswer
                ) {
                    if !showAnswer { onAnswer?(option) }
                }
            }
        }
    }

    // MARK: - Text Input

    private var textInputView: some View {
        VStack(alignment: .leading, spacing: QB.Spacing.sm) {
            ZStack(alignment: .topLeading) {
                if textAnswer.isEmpty {
                    Text("Type your answer…")
                        .font(QB.Typography.body)
                        .foregroundColor(QB.Colors.textTertiary)
                        .padding(.top, 9)
                        .padding(.leading, 6)
                        .allowsHitTesting(false)
                }
                TextEditor(text: $textAnswer)
                    .font(QB.Typography.body)
                    .foregroundColor(QB.Colors.textPrimary)
                    .frame(minHeight: 70)
                    .scrollContentBackground(.hidden)
                    .disabled(showAnswer)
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

            if !showAnswer {
                HStack {
                    Spacer()
                    QBButton(title: "Submit Answer", icon: "return", style: .primary) {
                        guard !textAnswer.isEmpty else { return }
                        onAnswer?(textAnswer)
                    }
                    .disabled(textAnswer.isEmpty)
                    .opacity(textAnswer.isEmpty ? 0.5 : 1)
                }
            }
        }
    }

    // MARK: - Answer Feedback

    @ViewBuilder
    private var answerFeedbackView: some View {
        let correct = isAnswerCorrect
        VStack(alignment: .leading, spacing: QB.Spacing.md) {
            // Result banner
            HStack(spacing: QB.Spacing.sm) {
                Image(systemName: correct ? "checkmark.seal.fill" : "xmark.circle.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(correct ? QB.Colors.success : QB.Colors.error)
                Text(correct ? "Correct!" : "Incorrect")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(correct ? QB.Colors.success : QB.Colors.error)
                Spacer()
            }
            .padding(QB.Spacing.md)
            .background(
                RoundedRectangle(cornerRadius: QB.Radius.small, style: .continuous)
                    .fill(correct ? QB.Colors.successSubtle : QB.Colors.errorSubtle)
            )

            // Correct answer (shown on wrong)
            if !correct {
                HStack(spacing: QB.Spacing.sm) {
                    Image(systemName: "lightbulb.fill")
                        .foregroundColor(QB.Colors.accent)
                        .font(.system(size: 13))
                    Text("Correct answer: ")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(QB.Colors.textSecondary)
                    + Text(question.correctAnswer)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(QB.Colors.textPrimary)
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
        }
    }

    // MARK: - Action Bar (Flag, Omit, Notes toggle)

    private var actionBar: some View {
        HStack(spacing: QB.Spacing.md) {
            if onFlag != nil {
                Button {
                    onFlag?()
                } label: {
                    Label(question.isFlagged ? "Unflag" : "Flag",
                          systemImage: question.isFlagged ? "flag.fill" : "flag")
                        .font(QB.Typography.caption.weight(.medium))
                        .foregroundColor(question.isFlagged ? QB.Colors.accent : QB.Colors.textSecondary)
                }
                .buttonStyle(.plain)
            }

            if onOmit != nil {
                Button {
                    onOmit?()
                } label: {
                    Label(question.isOmitted ? "Restore" : "Omit",
                          systemImage: question.isOmitted ? "eye" : "eye.slash")
                        .font(QB.Typography.caption.weight(.medium))
                        .foregroundColor(question.isOmitted ? QB.Colors.success : QB.Colors.textSecondary)
                }
                .buttonStyle(.plain)
            }

            if onNotesChanged != nil {
                Button {
                    withAnimation(QB.Motion.snappy) { showNotes.toggle() }
                } label: {
                    Label("Notes", systemImage: showNotes ? "pencil.circle.fill" : "pencil.circle")
                        .font(QB.Typography.caption.weight(.medium))
                        .foregroundColor(showNotes ? QB.Colors.accent : QB.Colors.textSecondary)
                }
                .buttonStyle(.plain)
            }

            Spacer()
        }
    }

    // MARK: - Notes Section

    @ViewBuilder
    private var notesSection: some View {
        if showNotes, onNotesChanged != nil {
            VStack(alignment: .leading, spacing: QB.Spacing.xs) {
                Text("My Notes")
                    .font(QB.Typography.smallCap)
                    .foregroundColor(QB.Colors.textTertiary)

                TextEditor(text: $notesText)
                    .font(QB.Typography.body)
                    .foregroundColor(QB.Colors.textPrimary)
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 60, maxHeight: 120)
                    .padding(QB.Spacing.sm)
                    .background(
                        RoundedRectangle(cornerRadius: QB.Radius.small, style: .continuous)
                            .fill(QB.Colors.background)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: QB.Radius.small, style: .continuous)
                            .strokeBorder(QB.Colors.border, lineWidth: 1)
                    )
                    .onChange(of: notesText) { newValue in
                        onNotesChanged?(newValue)
                    }
            }
            .onAppear { notesText = question.notes ?? "" }
            .transition(.opacity.combined(with: .move(edge: .top)))
        }
    }

    // MARK: - Helpers

    private var isAnswerCorrect: Bool {
        guard let answer = selectedAnswer else { return false }
        return answer.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            == question.correctAnswer.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}

// MARK: - MCOptionRow

/// Individual multiple-choice option with animated selection state.
private struct MCOptionRow: View {
    let letter: String
    let text: String
    let isSelected: Bool
    let isCorrect: Bool
    let showResult: Bool
    let disabled: Bool
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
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
                    .frame(maxWidth: .infinity, alignment: .leading)

                // Result icon
                if showResult && isCorrect {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(QB.Colors.success)
                        .font(.system(size: 16))
                        .transition(.scale.combined(with: .opacity))
                } else if showResult && isSelected && !isCorrect {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(QB.Colors.error)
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
                    .strokeBorder(rowBorder, lineWidth: rowBorderWidth)
            )
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .onHover { over in withAnimation(QB.Motion.snappy) { isHovered = over } }
        .animation(QB.Motion.spring, value: showResult)
    }

    private var circleFill: Color {
        if showResult && isCorrect  { return QB.Colors.success }
        if showResult && isSelected { return QB.Colors.error }
        if isSelected               { return QB.Colors.accent }
        return isHovered ? QB.Colors.accentSubtle : QB.Colors.border.opacity(0.5)
    }

    private var circleTextColor: Color {
        if showResult && (isCorrect || isSelected) { return .white }
        if isSelected { return .white }
        return QB.Colors.textSecondary
    }

    private var rowFill: Color {
        if showResult && isCorrect  { return QB.Colors.successSubtle }
        if showResult && isSelected { return QB.Colors.errorSubtle }
        if isSelected               { return QB.Colors.accentSubtle }
        return isHovered ? QB.Colors.surface : QB.Colors.background
    }

    private var rowBorder: Color {
        if showResult && isCorrect  { return QB.Colors.success.opacity(0.4) }
        if showResult && isSelected { return QB.Colors.error.opacity(0.4) }
        if isSelected               { return QB.Colors.accent.opacity(0.5) }
        return isHovered ? QB.Colors.borderStrong : QB.Colors.border
    }

    private var rowBorderWidth: CGFloat {
        (isSelected || (showResult && (isCorrect || isSelected))) ? 1.5 : 1
    }
}
