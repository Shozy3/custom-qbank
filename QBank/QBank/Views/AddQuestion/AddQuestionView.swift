import SwiftUI

/// Form for creating a new question with all fields matching import schema.
struct AddQuestionView: View {
    @EnvironmentObject var appState: AppState

    // Form fields
    @State private var questionText = ""
    @State private var questionType: QuestionType = .multipleChoice
    @State private var kind: QuestionKind = .memory
    @State private var options: [String] = ["", "", "", ""]
    @State private var correctAnswer = ""
    @State private var explanation = ""
    @State private var tagInput = ""
    @State private var tags: [String] = []
    @State private var extra = ""
    @State private var source = ""
    @State private var estimatedMinutes = ""

    // State
    @State private var classes: [CourseClass] = []
    @State private var chaptersForClass: [Deck] = []
    @State private var selectedClassId: Int64? = nil
    @State private var chapterName = ""
    @State private var showSuccess = false
    @State private var showError = false
    @State private var errorMessage = ""

    var body: some View {
        ZStack {
            QB.Colors.background.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: QB.Spacing.xl) {
                    // Header
                    HStack(spacing: QB.Spacing.md) {
                        ZStack {
                            RoundedRectangle(cornerRadius: QB.Radius.button, style: .continuous)
                                .fill(QB.Colors.accentSubtle)
                                .frame(width: 40, height: 40)
                            Image(systemName: "plus.square.fill")
                                .font(.system(size: 18, weight: .medium))
                                .foregroundColor(QB.Colors.accent)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Add Question")
                                .font(QB.Typography.title)
                                .foregroundColor(QB.Colors.textPrimary)
                            Text("Fill in the details below")
                                .font(QB.Typography.caption)
                                .foregroundColor(QB.Colors.textSecondary)
                        }
                    }

                    // Banners
                    if showSuccess {
                        bannerView(
                            icon: "checkmark.circle.fill",
                            text: "Question added successfully!",
                            color: QB.Colors.success,
                            bg: QB.Colors.successSubtle
                        ) { showSuccess = false }
                        .transition(.move(edge: .top).combined(with: .opacity))
                    }
                    if showError {
                        bannerView(
                            icon: "exclamationmark.circle.fill",
                            text: errorMessage,
                            color: QB.Colors.error,
                            bg: QB.Colors.errorSubtle
                        ) { showError = false }
                        .transition(.move(edge: .top).combined(with: .opacity))
                    }

                    // Class & Chapter selection
                    QBCard(style: .elevated) {
                        VStack(alignment: .leading, spacing: QB.Spacing.md) {
                            cardSectionHeader(icon: "tray.fill", title: "Class & Chapter")

                            Picker("Class", selection: $selectedClassId) {
                                Text("Select a class\u{2026}").tag(nil as Int64?)
                                ForEach(classes) { cls in
                                    Text(cls.name).tag(cls.id as Int64?)
                                }
                            }
                            .frame(maxWidth: 280)
                            .onChange(of: selectedClassId) { _, id in
                                loadChapters(classId: id)
                            }

                            HStack(alignment: .center, spacing: QB.Spacing.md) {
                                if !chaptersForClass.isEmpty {
                                    Picker("Chapter", selection: $chapterName) {
                                        Text("New chapter\u{2026}").tag("")
                                        ForEach(chaptersForClass) { ch in
                                            Text(ch.name).tag(ch.name)
                                        }
                                    }
                                    .frame(maxWidth: 200)

                                    Text("or")
                                        .font(QB.Typography.caption)
                                        .foregroundColor(QB.Colors.textSecondary)
                                }
                                TextField("Chapter name", text: $chapterName)
                                    .textFieldStyle(.roundedBorder)
                                    .frame(maxWidth: 220)
                            }
                        }
                    }

                    // Question content
                    QBCard(style: .elevated) {
                        VStack(alignment: .leading, spacing: QB.Spacing.md) {
                            cardSectionHeader(icon: "questionmark.square.fill", title: "Question")

                        RichTextEditor(title: "Question Text", text: $questionText, minHeight: 100)

                        HStack(spacing: QB.Spacing.lg) {
                            VStack(alignment: .leading) {
                                Text("Type")
                                    .font(QB.Typography.caption.bold())
                                    .foregroundColor(QB.Colors.textSecondary)
                                Picker("Type", selection: $questionType) {
                                    ForEach(QuestionType.allCases, id: \.self) { type in
                                        Text(type.displayName).tag(type)
                                    }
                                }
                                .frame(width: 180)
                            }

                            VStack(alignment: .leading) {
                                Text("Kind")
                                    .font(QB.Typography.caption.bold())
                                    .foregroundColor(QB.Colors.textSecondary)
                                Picker("Kind", selection: $kind) {
                                    ForEach(QuestionKind.allCases, id: \.self) { k in
                                        Text(k.displayName).tag(k)
                                    }
                                }
                                .frame(width: 150)
                            }
                        }
                    }
                }

                    // Options (for multiple choice)
                    if questionType == .multipleChoice {
                        QBCard(style: .elevated) {
                            VStack(alignment: .leading, spacing: QB.Spacing.md) {
                                HStack {
                                    cardSectionHeader(icon: "list.bullet.rectangle.fill", title: "Options")
                                    Spacer()
                                    Button {
                                        withAnimation(QB.Motion.spring) { options.append("") }
                                    } label: {
                                        Label("Add", systemImage: "plus.circle.fill")
                                            .font(QB.Typography.caption)
                                            .foregroundColor(QB.Colors.accent)
                                    }
                                    .buttonStyle(.plain)
                                }

                                ForEach(Array(options.enumerated()), id: \.offset) { index, _ in
                                    addOptionRow(index: index)
                                }
                            }
                        }
                    }

                    // Answer
                    QBCard(style: .elevated) {
                        VStack(alignment: .leading, spacing: QB.Spacing.md) {
                            cardSectionHeader(icon: "checkmark.seal.fill", title: "Answer")

                        if questionType == .multipleChoice {
                            Picker("Correct Answer", selection: $correctAnswer) {
                                Text("Select...").tag("")
                                ForEach(Array(options.enumerated()), id: \.offset) { index, option in
                                    if !option.isEmpty {
                                        Text("\(letter(at: index)): \(option)").tag(option)
                                    }
                                }
                            }
                        } else {
                            TextField("Correct answer", text: $correctAnswer)
                                .textFieldStyle(.roundedBorder)
                        }

                        RichTextEditor(title: "Explanation (optional)", text: $explanation, minHeight: 60)
                    }
                }

                    // Metadata
                    QBCard(style: .elevated) {
                        VStack(alignment: .leading, spacing: QB.Spacing.md) {
                            cardSectionHeader(icon: "tag.fill", title: "Metadata")

                        // Tags
                        VStack(alignment: .leading, spacing: QB.Spacing.sm) {
                            Text("Tags")
                                .font(QB.Typography.caption.bold())
                                .foregroundColor(QB.Colors.textSecondary)

                            HStack {
                                TextField("Add tag...", text: $tagInput)
                                    .textFieldStyle(.roundedBorder)
                                    .onSubmit { addTag() }

                                Button("Add") { addTag() }
                                    .disabled(tagInput.trimmingCharacters(in: .whitespaces).isEmpty)
                            }

                            if !tags.isEmpty {
                                FlowLayout(spacing: QB.Spacing.xs) {
                                    ForEach(tags, id: \.self) { tag in
                                        TagChip(name: tag) {
                                            tags.removeAll { $0 == tag }
                                        }
                                    }
                                }
                            }
                        }

                        HStack(spacing: QB.Spacing.lg) {
                            VStack(alignment: .leading) {
                                Text("Source")
                                    .font(QB.Typography.caption.bold())
                                    .foregroundColor(QB.Colors.textSecondary)
                                TextField("e.g. Lecture 18", text: $source)
                                    .textFieldStyle(.roundedBorder)
                            }

                            VStack(alignment: .leading) {
                                Text("Estimated Minutes")
                                    .font(QB.Typography.caption.bold())
                                    .foregroundColor(QB.Colors.textSecondary)
                                TextField("e.g. 2", text: $estimatedMinutes)
                                    .textFieldStyle(.roundedBorder)
                                    .frame(width: 80)
                            }
                        }

                        VStack(alignment: .leading) {
                            Text("Extra")
                                .font(QB.Typography.caption.bold())
                                .foregroundColor(QB.Colors.textSecondary)
                            TextField("Optional metadata", text: $extra)
                                .textFieldStyle(.roundedBorder)
                        }
                    }
                }

                    // Submit button
                    HStack {
                        Spacer()
                        QBButton(title: "Add Question", icon: "plus.circle.fill") {
                            withAnimation(QB.Motion.snappy) { submitQuestion() }
                        }
                        Spacer()
                    }
                    .padding(.bottom, QB.Spacing.xl)
                }
                .padding(QB.Spacing.xl)
                .animation(QB.Motion.spring, value: showSuccess)
                .animation(QB.Motion.spring, value: showError)
            }
        }
        .task {
            classes = (try? appState.classRepo?.fetchAll()) ?? []
        }
    }

    // MARK: - Extracted subviews

    private func addOptionRow(index: Int) -> some View {
        let canRemove = options.count > 2
        return HStack(spacing: QB.Spacing.sm) {
            ZStack {
                Circle()
                    .fill(QB.Colors.accentSubtle)
                    .frame(width: 26, height: 26)
                Text(letter(at: index))
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundColor(QB.Colors.accentDark)
            }
            TextField("Option \(letter(at: index))", text: $options[index])
                .textFieldStyle(.roundedBorder)
            if canRemove {
                Button {
                    withAnimation(QB.Motion.spring) { let _ = options.remove(at: index) }
                } label: {
                    Image(systemName: "minus.circle.fill")
                        .foregroundColor(QB.Colors.error.opacity(0.7))
                }
                .buttonStyle(.plain)
            }
        }
        .transition(.asymmetric(
            insertion: .move(edge: .trailing).combined(with: .opacity),
            removal:   .move(edge: .leading).combined(with: .opacity)
        ))
    }

    private func letter(at index: Int) -> String {
        index < 26 ? String(UnicodeScalar(UInt32(65 + index))!) : "?"
    }

    // MARK: - Helper views

    private func cardSectionHeader(icon: String, title: String) -> some View {
        HStack(spacing: QB.Spacing.sm) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(QB.Colors.accent)
            Text(title)
                .font(QB.Typography.headline)
                .foregroundColor(QB.Colors.textPrimary)
        }
    }

    private func bannerView(icon: String, text: String, color: Color, bg: Color, onClose: @escaping () -> Void) -> some View {
        HStack(spacing: QB.Spacing.sm) {
            Image(systemName: icon)
                .foregroundColor(color)
            Text(text)
                .font(QB.Typography.body)
                .foregroundColor(color)
            Spacer()
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .foregroundColor(QB.Colors.textTertiary)
            }
            .buttonStyle(.plain)
        }
        .padding(QB.Spacing.md)
        .background(
            RoundedRectangle(cornerRadius: QB.Radius.small, style: .continuous)
                .fill(bg)
                .overlay(
                    RoundedRectangle(cornerRadius: QB.Radius.small, style: .continuous)
                        .strokeBorder(color.opacity(0.25), lineWidth: 1)
                )
        )
    }

    // MARK: - Actions

    private func addTag() {
        let trimmed = tagInput.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, !tags.contains(trimmed) else { return }
        tags.append(trimmed)
        tagInput = ""
    }

    private func submitQuestion() {
        // Validate
        guard !questionText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            showErrorBanner("Question text is required.")
            return
        }
        guard !correctAnswer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            showErrorBanner("Correct answer is required.")
            return
        }

        // Determine class and chapter
        guard let classId = selectedClassId else {
            showErrorBanner("Please select a class.")
            return
        }
        let resolvedChapter = chapterName.trimmingCharacters(in: .whitespaces)
        guard !resolvedChapter.isEmpty else {
            showErrorBanner("Please enter a chapter name.")
            return
        }

        // Build options string
        let optionsStr: String?
        if questionType == .multipleChoice {
            let validOptions = options.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            if validOptions.count < 2 {
                showErrorBanner("Multiple choice requires at least 2 options.")
                return
            }
            optionsStr = (try? JSONEncoder().encode(validOptions)).flatMap { String(data: $0, encoding: .utf8) }
        } else {
            optionsStr = nil
        }

        do {
            try appState.questionRepo?.upsert(
                questionText: questionText,
                correctAnswer: correctAnswer,
                options: optionsStr,
                questionType: questionType,
                kind: kind,
                explanation: explanation.isEmpty ? nil : explanation,
                classId: classId,
                chapterName: resolvedChapter,
                extra: extra.isEmpty ? nil : extra,
                source: source.isEmpty ? nil : source,
                tags: tags,
                estimatedMinutes: Int(estimatedMinutes)
            )

            showSuccess = true
            showError = false
            resetForm()
            appState.refreshDueCount()
            if let id = selectedClassId { loadChapters(classId: id) }
        } catch {
            showErrorBanner("Failed to add question: \(error.localizedDescription)")
        }
    }

    private func showErrorBanner(_ message: String) {
        errorMessage = message
        showError = true
        showSuccess = false
    }

    private func resetForm() {
        questionText = ""
        correctAnswer = ""
        explanation = ""
        options = ["", "", "", ""]
        tagInput = ""
        tags = []
        extra = ""
        source = ""
        estimatedMinutes = ""
        chapterName = ""
    }

    private func loadChapters(classId: Int64?) {
        guard let classId = classId else {
            chaptersForClass = []
            return
        }
        chaptersForClass = (try? appState.deckRepo?.fetchAll(classId: classId)) ?? []
    }
}

// MARK: - FlowLayout for Tags

struct FlowLayout: Layout {
    var spacing: CGFloat = 4

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let result = layout(proposal: proposal, subviews: subviews)
        return result.size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = layout(proposal: proposal, subviews: subviews)
        for (index, subview) in subviews.enumerated() {
            guard index < result.positions.count else { break }
            let position = result.positions[index]
            subview.place(at: CGPoint(x: bounds.minX + position.x, y: bounds.minY + position.y),
                         proposal: .unspecified)
        }
    }

    private func layout(proposal: ProposedViewSize, subviews: Subviews) -> (size: CGSize, positions: [CGPoint]) {
        let maxWidth = proposal.width ?? .infinity
        var positions: [CGPoint] = []
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var rowHeight: CGFloat = 0
        var maxX: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX + size.width > maxWidth && currentX > 0 {
                currentX = 0
                currentY += rowHeight + spacing
                rowHeight = 0
            }
            positions.append(CGPoint(x: currentX, y: currentY))
            rowHeight = max(rowHeight, size.height)
            currentX += size.width + spacing
            maxX = max(maxX, currentX)
        }

        return (CGSize(width: maxX, height: currentY + rowHeight), positions)
    }
}
