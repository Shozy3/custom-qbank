import SwiftUI

/// Edit an existing question — warm academic redesign.
struct EditQuestionView: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.dismiss) private var dismiss

    let questionId: Int64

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

    @State private var decks_unused: [Deck] = []  // kept for layout stability
    @State private var classes: [CourseClass] = []
    @State private var chaptersForClass: [Deck] = []
    @State private var selectedClassId: Int64? = nil
    @State private var chapterName = ""
    @State private var showSuccess = false
    @State private var showError = false
    @State private var errorMessage = ""
    @State private var loaded = false

    var body: some View {
        ZStack {
            QB.Colors.background.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: QB.Spacing.xl) {

                    // Page header
                    HStack(spacing: QB.Spacing.md) {
                        ZStack {
                            RoundedRectangle(cornerRadius: QB.Radius.button, style: .continuous)
                                .fill(QB.Colors.accentSubtle)
                                .frame(width: 40, height: 40)
                            Image(systemName: "pencil.and.scribble")
                                .font(.system(size: 17, weight: .medium))
                                .foregroundColor(QB.Colors.accent)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Edit Question")
                                .font(QB.Typography.title)
                                .foregroundColor(QB.Colors.textPrimary)
                            Text("Update question details")
                                .font(QB.Typography.caption)
                                .foregroundColor(QB.Colors.textSecondary)
                        }
                        Spacer()
                        Button("Cancel") { dismiss() }
                            .buttonStyle(.plain)
                            .font(QB.Typography.body)
                            .foregroundColor(QB.Colors.textTertiary)
                    }

                    // Success banner
                    if showSuccess {
                        bannerView(
                            icon: "checkmark.circle.fill",
                            text: "Question updated!",
                            color: QB.Colors.success,
                            bg: QB.Colors.successSubtle
                        ) { showSuccess = false }
                        .transition(.move(edge: .top).combined(with: .opacity))
                    }

                    // Error banner
                    if showError {
                        bannerView(
                            icon: "exclamationmark.circle.fill",
                            text: errorMessage,
                            color: QB.Colors.error,
                            bg: QB.Colors.errorSubtle
                        ) { showError = false }
                        .transition(.move(edge: .top).combined(with: .opacity))
                    }

                    // Class & Chapter
                    QBCard(style: .elevated) {
                        VStack(alignment: .leading, spacing: QB.Spacing.md) {
                            cardSectionHeader(icon: "tray.fill", title: "Class & Chapter")
                            Picker("Class", selection: $selectedClassId) {
                                Text("Select a class\u{2026}").tag(nil as Int64?)
                                ForEach(classes) { cls in
                                    Text(cls.name).tag(cls.id as Int64?)
                                }
                            }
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
                                        ForEach(QuestionType.allCases, id: \.self) { t in
                                            Text(t.displayName).tag(t)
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

                    // Options (multiple choice only)
                    if questionType == .multipleChoice {
                        optionsCard
                    }

                    // Answer
                    QBCard(style: .elevated) {
                        VStack(alignment: .leading, spacing: QB.Spacing.md) {
                            cardSectionHeader(icon: "checkmark.seal.fill", title: "Answer")
                            if questionType == .multipleChoice {
                                Picker("Correct Answer", selection: $correctAnswer) {
                                    Text("Select...").tag("")
                                    ForEach(Array(options.enumerated()), id: \.offset) { i, opt in
                                        if !opt.isEmpty {
                                            Text("\(letter(at: i)): \(opt)").tag(opt)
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

                    // Tags & metadata
                    QBCard(style: .elevated) {
                        VStack(alignment: .leading, spacing: QB.Spacing.md) {
                            cardSectionHeader(icon: "tag.fill", title: "Metadata")
                            metadataContent
                        }
                    }

                    // Save button
                    HStack {
                        Spacer()
                        QBButton(title: "Save Changes", icon: "checkmark.circle.fill") {
                            withAnimation(QB.Motion.snappy) { saveQuestion() }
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
            if !loaded { loadQuestion() }
        }
    }

    // MARK: - Extracted subviews

    @ViewBuilder
    private var optionsCard: some View {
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
                    optionRow(index: index)
                }
            }
        }
    }

    private func optionRow(index: Int) -> some View {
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
            TextField("Option", text: $options[index])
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

    @ViewBuilder
    private var metadataContent: some View {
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
                        TagChip(name: tag) { tags.removeAll { $0 == tag } }
                    }
                }
            }
        }
        HStack(spacing: QB.Spacing.lg) {
            VStack(alignment: .leading) {
                Text("Source")
                    .font(QB.Typography.caption.bold())
                    .foregroundColor(QB.Colors.textSecondary)
                TextField("Source", text: $source)
                    .textFieldStyle(.roundedBorder)
            }
            VStack(alignment: .leading) {
                Text("Est. Minutes")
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
            TextField("Extra", text: $extra)
                .textFieldStyle(.roundedBorder)
        }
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

    private func bannerView(icon: String, text: String, color: Color, bg: Color,
                            onClose: @escaping () -> Void) -> some View {
        HStack(spacing: QB.Spacing.sm) {
            Image(systemName: icon).foregroundColor(color)
            Text(text).font(QB.Typography.body).foregroundColor(color)
            Spacer()
            Button(action: onClose) {
                Image(systemName: "xmark").foregroundColor(QB.Colors.textTertiary)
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

    // MARK: - Logic

    private func addTag() {
        let trimmed = tagInput.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, !tags.contains(trimmed) else { return }
        tags.append(trimmed)
        tagInput = ""
    }

    private func loadChapters(classId: Int64?) {
        guard let classId = classId else { chaptersForClass = []; return }
        chaptersForClass = (try? appState.deckRepo?.fetchAll(classId: classId)) ?? []
    }

    private func loadQuestion() {
        classes = (try? appState.classRepo?.fetchAll()) ?? []
        guard let question = try? appState.questionRepo?.fetch(id: questionId) else { return }
        questionText = question.questionText
        questionType = question.questionType
        kind = question.kind
        correctAnswer = question.correctAnswer
        explanation = question.explanation ?? ""
        extra = question.extra ?? ""
        source = question.source ?? ""
        estimatedMinutes = question.estimatedMinutes.map(String.init) ?? ""

        // Resolve class + chapter from deck
        if let deck = try? appState.deckRepo?.fetch(id: question.deckId) {
            selectedClassId = deck.classId
            chapterName = deck.name
            loadChapters(classId: deck.classId)
        }

        if questionType == .multipleChoice {
            let opts = question.optionsArray
            options = opts.isEmpty ? ["", "", "", ""] : opts
        }

        tags = ((try? appState.questionRepo?.fetchTags(questionId: questionId)) ?? []).map(\.name)
        loaded = true
    }

    private func saveQuestion() {
        guard !questionText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            errorMessage = "Question text is required."
            showError = true
            return
        }
        guard !correctAnswer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            errorMessage = "Correct answer is required."
            showError = true
            return
        }

        let resolvedChapter = chapterName.trimmingCharacters(in: .whitespaces)
        guard let classId = selectedClassId, !resolvedChapter.isEmpty else {
            errorMessage = "Please select a class and enter a chapter name."
            showError = true
            return
        }

        let optionsStr: String?
        if questionType == .multipleChoice {
            let valid = options.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            optionsStr = (try? JSONEncoder().encode(valid)).flatMap { String(data: $0, encoding: .utf8) }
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
                estimatedMinutes: Int(estimatedMinutes),
                existingId: questionId
            )
            showSuccess = true
            showError = false
        } catch {
            errorMessage = "Failed to save: \(error.localizedDescription)"
            showError = true
        }
    }
}
