import SwiftUI

/// Library view: course classes as section headers with chapter decks nested inside.
struct DeckManagerView: View {
    @EnvironmentObject var appState: AppState

    // Data
    @State private var classes: [CourseClass] = []
    @State private var decksByClass: [Int64: [Deck]] = [:]
    @State private var questionCounts: [Int64: Int] = [:]

    // Selection
    @State private var selectedDeck: Deck?
    @State private var selectedQuestion: Question?
    @State private var questions: [Question] = []

    // Hover state for trash button visibility (macOS hover)
    @State private var hoveredDeckId: Int64?
    @State private var hoveredClassId: Int64?

    // Chapter delete (item-binding drives sheet — avoids nil-race on macOS)
    @State private var deckToDelete: Deck?

    // Class delete
    @State private var classToDelete: CourseClass?

    // Create chapter
    @State private var showCreateChapter = false
    @State private var newChapterName = ""
    @State private var createForClassId: Int64?

    // Edit question sheet
    @State private var showEditQuestion = false

    var body: some View {
        HSplitView {
            deckListView
                .frame(minWidth: 260, maxWidth: 360)
            questionListView
                .frame(minWidth: 400)
        }
        .task { loadAll() }
        .sheet(item: $deckToDelete) { deck in
            ConfirmSheet(
                title: "Delete Chapter",
                message: "Delete \"\(deck.name)\" and all its questions? This cannot be undone.",
                onConfirm: {
                    deleteChapter(deck)
                },
                onCancel: { deckToDelete = nil }
            )
        }
        .sheet(item: $classToDelete) { cls in
            ConfirmSheet(
                title: "Delete Class",
                message: "Delete \"\(cls.name)\" and ALL its chapters and questions? This cannot be undone.",
                destructiveLabel: "Delete Class",
                onConfirm: {
                    deleteClass(cls)
                },
                onCancel: { classToDelete = nil }
            )
        }
        .sheet(isPresented: $showEditQuestion) {
            if let q = selectedQuestion, let qId = q.id {
                EditQuestionView(questionId: qId)
                    .environmentObject(appState)
                    .frame(minWidth: 600, minHeight: 500)
            }
        }
        .sheet(isPresented: $showCreateChapter) {
            createChapterSheet
        }
    }

    // MARK: - Left Pane: Classes + Chapters

    private var deckListView: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("LIBRARY")
                        .font(QB.Typography.smallCap)
                        .foregroundColor(QB.Colors.textTertiary)
                        .tracking(1.2)
                    Text("\(classes.count) classes")
                        .font(QB.Typography.caption)
                        .foregroundColor(QB.Colors.textSecondary)
                        .contentTransition(.numericText())
                }
                Spacer()
            }
            .padding(.horizontal, QB.Spacing.lg)
            .padding(.vertical, QB.Spacing.md)

            Divider().opacity(0.4)

            List(selection: Binding(
                get: { selectedDeck?.id },
                set: { id in
                    selectedDeck = decksByClass.values.flatMap { $0 }.first { $0.id == id }
                    if let deckId = selectedDeck?.id { loadQuestions(deckId: deckId) }
                }
            )) {
                ForEach(classes) { cls in
                    Section {
                        ForEach(decksByClass[cls.id ?? 0] ?? []) { deck in
                            chapterRow(deck).tag(deck.id)
                        }
                        addChapterButton(for: cls)
                    } header: {
                        classHeaderRow(cls)
                    }
                }
            }
            .listStyle(.sidebar)
            .scrollContentBackground(.hidden)
            .background(QB.Colors.sidebar)
        }
        .background(QB.Colors.sidebar)
    }

    private func classHeaderRow(_ cls: CourseClass) -> some View {
        HStack(spacing: QB.Spacing.sm) {
            ZStack {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(QB.Colors.accentSubtle)
                    .frame(width: 22, height: 22)
                Text(String(cls.name.prefix(1)).uppercased())
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundColor(QB.Colors.accentDark)
            }
            Text(cls.name)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(QB.Colors.textSecondary)
            Spacer()
            let totalQ = (decksByClass[cls.id ?? 0] ?? [])
                .reduce(0) { $0 + (questionCounts[$1.id ?? 0] ?? 0) }
            if totalQ > 0 {
                Text("\(totalQ)")
                    .font(QB.Typography.smallCap)
                    .foregroundColor(QB.Colors.textTertiary)
            }
            Button {
                classToDelete = cls
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 10))
                    .foregroundColor(QB.Colors.error.opacity(0.75))
            }
            .buttonStyle(.plain)
            .opacity(hoveredClassId == cls.id ? 1 : 0)
            .onHover { over in
                withAnimation(QB.Motion.snappy) {
                    hoveredClassId = over ? cls.id : (hoveredClassId == cls.id ? nil : hoveredClassId)
                }
            }
        }
        .contextMenu {
            Button {
                createForClassId = cls.id
                showCreateChapter = true
            } label: {
                Label("Add Chapter", systemImage: "plus")
            }
            Divider()
            Button {
                resetProgressForClass(cls)
            } label: {
                Label("Reset Progress", systemImage: "arrow.counterclockwise")
            }
            Divider()
            Button("Delete Class", role: .destructive) {
                classToDelete = cls
            }
        }
    }

    private func chapterRow(_ deck: Deck) -> some View {
        HStack(spacing: QB.Spacing.sm) {
            ZStack {
                Circle()
                    .fill(QB.Colors.surface)
                    .frame(width: 28, height: 28)
                    .overlay(Circle().strokeBorder(QB.Colors.border, lineWidth: 1))
                Text(String(deck.name.prefix(1)).uppercased())
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundColor(QB.Colors.textSecondary)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(deck.name)
                    .font(QB.Typography.body)
                    .foregroundColor(QB.Colors.textPrimary)
                    .lineLimit(1)
                Text("\(questionCounts[deck.id ?? 0, default: 0]) questions")
                    .font(QB.Typography.smallCap)
                    .foregroundColor(QB.Colors.textTertiary)
            }
            Spacer()
            // Trash — visible on hover
            Button {
                deckToDelete = deck
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 12))
                    .foregroundColor(QB.Colors.error.opacity(0.75))
            }
            .buttonStyle(.plain)
            .opacity(hoveredDeckId == deck.id ? 1 : 0)
            .onHover { over in
                withAnimation(QB.Motion.snappy) {
                    hoveredDeckId = over ? deck.id : (hoveredDeckId == deck.id ? nil : hoveredDeckId)
                }
            }
        }
        .padding(.vertical, QB.Spacing.xs)
        .contextMenu {
            Button("Select Chapter") {
                selectedDeck = deck
                if let deckId = deck.id { loadQuestions(deckId: deckId) }
            }
            Divider()
            Button {
                resetProgressForDeck(deck)
            } label: {
                Label("Reset Progress", systemImage: "arrow.counterclockwise")
            }
            Divider()
            Button("Delete Chapter", role: .destructive) {
                deckToDelete = deck
            }
        }
    }

    private func addChapterButton(for cls: CourseClass) -> some View {
        Button {
            createForClassId = cls.id
            showCreateChapter = true
        } label: {
            Label("Add Chapter", systemImage: "plus.circle")
                .font(QB.Typography.caption)
                .foregroundColor(QB.Colors.accent)
        }
        .buttonStyle(.plain)
        .padding(.vertical, QB.Spacing.xs)
    }

    private var createChapterSheet: some View {
        VStack(spacing: QB.Spacing.xl) {
            Text("New Chapter")
                .font(QB.Typography.headline)
                .foregroundColor(QB.Colors.textPrimary)

            TextField("Chapter name\u{2026}", text: $newChapterName)
                .textFieldStyle(.roundedBorder)
                .onSubmit { createChapter() }
                .frame(minWidth: 240)

            HStack(spacing: QB.Spacing.md) {
                Button("Cancel") {
                    showCreateChapter = false
                    newChapterName = ""
                }
                .buttonStyle(.plain)
                .font(QB.Typography.caption)
                .foregroundColor(QB.Colors.textTertiary)

                Button("Create") { createChapter() }
                    .buttonStyle(.plain)
                    .font(QB.Typography.caption.weight(.semibold))
                    .padding(.horizontal, QB.Spacing.md)
                    .padding(.vertical, QB.Spacing.xs)
                    .background(Capsule().fill(QB.Colors.accent))
                    .foregroundColor(.white)
                    .disabled(newChapterName.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(QB.Spacing.xl)
        .frame(width: 320)
    }

    // MARK: - Right Pane: Questions

    private var questionListView: some View {
        ZStack {
            QB.Colors.background.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 0) {
                if let deck = selectedDeck {
                    HStack(spacing: QB.Spacing.md) {
                        ZStack {
                            Circle()
                                .fill(QB.Colors.accentSubtle)
                                .frame(width: 40, height: 40)
                            Text(String(deck.name.prefix(1)).uppercased())
                                .font(.system(size: 16, weight: .bold, design: .rounded))
                                .foregroundColor(QB.Colors.accentDark)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(deck.name)
                                .font(QB.Typography.headline)
                                .foregroundColor(QB.Colors.textPrimary)
                            Text("\(questions.count) questions")
                                .font(QB.Typography.caption)
                                .foregroundColor(QB.Colors.textSecondary)
                                .contentTransition(.numericText())
                        }
                        Spacer()
                    }
                    .padding(.horizontal, QB.Spacing.xl)
                    .padding(.vertical, QB.Spacing.md)

                    Divider().opacity(0.4)

                    if questions.isEmpty {
                        EmptyStateView(
                            icon: "doc.text",
                            title: "No Questions",
                            subtitle: "This chapter has no questions yet."
                        )
                    } else {
                        List {
                            ForEach(questions) { question in
                                questionRow(question)
                                    .contentShape(Rectangle())
                                    .onTapGesture {
                                        selectedQuestion = question
                                        showEditQuestion = true
                                    }
                                    .contextMenu {
                                        Button("Edit") {
                                            selectedQuestion = question
                                            showEditQuestion = true
                                        }
                                        Divider()
                                        Button {
                                            toggleFlag(question)
                                        } label: {
                                            Label(question.isFlagged ? "Unflag" : "Flag",
                                                  systemImage: question.isFlagged ? "flag.slash" : "flag")
                                        }
                                        Button {
                                            toggleOmit(question)
                                        } label: {
                                            Label(question.isOmitted ? "Restore" : "Omit",
                                                  systemImage: question.isOmitted ? "eye" : "eye.slash")
                                        }
                                        Divider()
                                        Button("Delete", role: .destructive) {
                                            deleteQuestion(question)
                                        }
                                    }
                            }
                        }
                        .scrollContentBackground(.hidden)
                    }
                } else {
                    EmptyStateView(
                        icon: "books.vertical",
                        title: "Select a Chapter",
                        subtitle: "Choose a chapter from the sidebar to view its questions."
                    )
                }
            }
        }
    }

    private func questionRow(_ question: Question) -> some View {
        HStack(alignment: .top, spacing: QB.Spacing.sm) {
            VStack(alignment: .leading, spacing: QB.Spacing.sm) {
                Text(RichContentView.plainTextFromHTML(question.questionText))
                    .font(QB.Typography.body)
                    .foregroundColor(QB.Colors.textPrimary)
                    .lineLimit(2)

                HStack(spacing: QB.Spacing.xs) {
                    pill(question.questionType.displayName,
                         bg: QB.Colors.accentSubtle,
                         fg: QB.Colors.accentDark)
                    pill(question.kind.displayName,
                         bg: question.kind == .memory ? QB.Colors.successSubtle : QB.Colors.accentSubtle,
                         fg: question.kind == .memory ? QB.Colors.success      : QB.Colors.hard)
                }
            }
            Spacer()
            // Always-visible trash button for convenient card deletion
            Button {
                deleteQuestion(question)
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 12))
                    .foregroundColor(QB.Colors.error.opacity(0.6))
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, QB.Spacing.sm)
    }

    private func pill(_ text: String, bg: Color, fg: Color) -> some View {
        Text(text)
            .font(QB.Typography.smallCap)
            .foregroundColor(fg)
            .padding(.horizontal, QB.Spacing.sm)
            .padding(.vertical, 3)
            .background(Capsule().fill(bg))
    }

    // MARK: - Data & Actions

    private func loadAll() {
        classes        = (try? appState.classRepo?.fetchAll()) ?? []
        decksByClass   = [:]
        questionCounts = [:]
        for cls in classes {
            guard let classId = cls.id else { continue }
            let decks = (try? appState.deckRepo?.fetchAll(classId: classId)) ?? []
            decksByClass[classId] = decks
            for deck in decks {
                if let deckId = deck.id {
                    questionCounts[deckId] = (try? appState.deckRepo?.questionCount(deckId: deckId)) ?? 0
                }
            }
        }
    }

    private func loadQuestions(deckId: Int64) {
        questions = (try? appState.questionRepo?.fetchAll(deckId: deckId)) ?? []
    }

    private func createChapter() {
        let name = newChapterName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, let classId = createForClassId else { return }
        _ = try? appState.deckRepo?.create(name: name, classId: classId)
        newChapterName    = ""
        showCreateChapter = false
        loadAll()
    }

    private func deleteChapter(_ deck: Deck) {
        guard let id = deck.id else { return }
        try? appState.deckRepo?.delete(id: id)
        if selectedDeck?.id == id { selectedDeck = nil; questions = [] }
        deckToDelete = nil
        loadAll()
        appState.refreshDueCount()
    }

    private func deleteClass(_ cls: CourseClass) {
        guard let id = cls.id else { return }
        let classHasSelected = (decksByClass[id] ?? []).contains { $0.id == selectedDeck?.id }
        try? appState.classRepo?.delete(id: id)
        if classHasSelected { selectedDeck = nil; questions = [] }
        classToDelete = nil
        loadAll()
        appState.refreshDueCount()
    }

    private func deleteQuestion(_ question: Question) {
        guard let id = question.id else { return }
        try? appState.questionRepo?.delete(id: id)
        if let deckId = selectedDeck?.id { loadQuestions(deckId: deckId) }
        loadAll()
        appState.refreshDueCount()
    }

    // MARK: - Reset Progress

    private func resetProgressForDeck(_ deck: Deck) {
        guard let deckId = deck.id else { return }
        let qs = (try? appState.questionRepo?.fetchAll(deckId: deckId)) ?? []
        let ids = qs.compactMap(\.id)
        try? appState.questionRepo?.resetProgress(for: ids)
        appState.refreshDueCount()
    }

    private func resetProgressForClass(_ cls: CourseClass) {
        guard let classId = cls.id else { return }
        let decks = decksByClass[classId] ?? []
        var allIds: [Int64] = []
        for deck in decks {
            guard let deckId = deck.id else { continue }
            let qs = (try? appState.questionRepo?.fetchAll(deckId: deckId)) ?? []
            allIds.append(contentsOf: qs.compactMap(\.id))
        }
        try? appState.questionRepo?.resetProgress(for: allIds)
        appState.refreshDueCount()
    }

    // MARK: - Flag / Omit

    private func toggleFlag(_ question: Question) {
        guard let id = question.id else { return }
        if question.isFlagged {
            try? appState.questionRepo?.unflagQuestion(id: id)
        } else {
            try? appState.questionRepo?.flagQuestion(id: id)
        }
        if let deckId = selectedDeck?.id { loadQuestions(deckId: deckId) }
    }

    private func toggleOmit(_ question: Question) {
        guard let id = question.id else { return }
        if question.isOmitted {
            try? appState.questionRepo?.restoreQuestion(id: id)
        } else {
            try? appState.questionRepo?.omitQuestion(id: id)
        }
        if let deckId = selectedDeck?.id { loadQuestions(deckId: deckId) }
    }
}
