import SwiftUI

// MARK: - ExamBuilderView

/// UWorld-style exam configuration: pick filters, question count, time limit, then launch.
struct ExamBuilderView: View {
    @EnvironmentObject var appState: AppState
    @State private var appeared = false

    // Configuration
    @State private var examTitle = ""
    @State private var questionCount = 40
    @State private var timeLimitMinutes = 0  // 0 = untimed
    @State private var customTimeLimit = 60

    // Filters
    @State private var classes: [CourseClass] = []
    @State private var selectedClassId: Int64? = nil
    @State private var chaptersForClass: [Deck] = []
    @State private var selectedDeckId: Int64? = nil
    @State private var allTags: [Tag] = []
    @State private var selectedTags: Set<String> = []
    @State private var onlyUnused = false
    @State private var onlyIncorrect = false
    @State private var onlyFlagged = false

    // Available pool
    @State private var availableQuestions: [Question] = []
    @State private var showSession = false

    // Created session + questions
    @State private var pendingSession: ExamSession? = nil
    @State private var pendingQuestions: [Question] = []

    private let timeLimitOptions: [(String, Int)] = [
        ("Untimed", 0),
        ("30 min", 30),
        ("60 min", 60),
        ("90 min", 90),
        ("Custom", -1)
    ]

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: QB.Spacing.xxl) {
                heroHeader
                configSection
                filterSection
                presetSection
                availableCountBadge
                startButton
            }
            .padding(QB.Spacing.xxl)
        }
        .background(QB.Colors.background)
        .sheet(isPresented: $showSession) {
            if let session = pendingSession {
                ExamSessionView(session: session, questions: pendingQuestions)
                    .environmentObject(appState)
                    .frame(minWidth: 700, minHeight: 500)
            }
        }
        .task { await loadData() }
        .onChange(of: selectedClassId) { _, _ in reloadChapters(); reloadPool() }
        .onChange(of: selectedDeckId) { _, _ in reloadPool() }
        .onChange(of: selectedTags) { _, _ in reloadPool() }
        .onChange(of: onlyUnused) { _, _ in reloadPool() }
        .onChange(of: onlyIncorrect) { _, _ in reloadPool() }
        .onChange(of: onlyFlagged) { _, _ in reloadPool() }
        .onChange(of: showSession) { _, isShowing in
            if !isShowing { reloadPool() }
        }
    }

    // MARK: - Hero Header

    private var heroHeader: some View {
        VStack(alignment: .leading, spacing: QB.Spacing.sm) {
            HStack(spacing: QB.Spacing.sm) {
                ZStack {
                    Circle()
                        .fill(RadialGradient(
                            colors: [Color(red: 0.88, green: 0.87, blue: 0.97).opacity(0.7), QB.Colors.background],
                            center: .center, startRadius: 5, endRadius: 30))
                        .frame(width: 48, height: 48)
                    Image(systemName: "doc.text.fill")
                        .font(.system(size: 22, weight: .medium))
                        .foregroundColor(Color(red: 0.38, green: 0.32, blue: 0.78))
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("New Exam")
                        .font(QB.Typography.title)
                        .foregroundColor(QB.Colors.textPrimary)
                    Text("Configure your practice exam block")
                        .font(QB.Typography.body)
                        .foregroundColor(QB.Colors.textSecondary)
                }
            }
        }
        .opacity(appeared ? 1 : 0)
        .offset(y: appeared ? 0 : 10)
        .animation(QB.Motion.spring, value: appeared)
    }

    // MARK: - Config Section

    private var configSection: some View {
        QBCard(style: .elevated) {
            VStack(alignment: .leading, spacing: QB.Spacing.lg) {
                sectionLabel("Configuration")

                // Title
                VStack(alignment: .leading, spacing: QB.Spacing.xs) {
                    Text("Exam Title")
                        .font(QB.Typography.caption)
                        .foregroundColor(QB.Colors.textSecondary)
                    TextField("e.g. ECE 422 Midterm Practice", text: $examTitle)
                        .textFieldStyle(.plain)
                        .font(QB.Typography.body)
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

                // Question count
                HStack {
                    Text("Questions")
                        .font(QB.Typography.body)
                        .foregroundColor(QB.Colors.textPrimary)
                    Spacer()
                    HStack(spacing: QB.Spacing.sm) {
                        Button(action: { if questionCount > 5 { questionCount -= 5 } }) {
                            Image(systemName: "minus.circle.fill")
                                .foregroundColor(QB.Colors.textTertiary)
                        }
                        .buttonStyle(.plain)
                        Text("\(min(questionCount, availableQuestions.count))")
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .foregroundColor(QB.Colors.textPrimary)
                            .frame(minWidth: 36)
                            .contentTransition(.numericText())
                        Button(action: { questionCount += 5 }) {
                            Image(systemName: "plus.circle.fill")
                                .foregroundColor(QB.Colors.accent)
                        }
                        .buttonStyle(.plain)
                    }
                }

                // Time limit
                VStack(alignment: .leading, spacing: QB.Spacing.sm) {
                    Text("Time Limit")
                        .font(QB.Typography.body)
                        .foregroundColor(QB.Colors.textPrimary)
                    FlowLayout(spacing: QB.Spacing.sm) {
                        ForEach(timeLimitOptions, id: \.1) { option in
                            let isSelected = timeLimitMinutes == option.1
                            Button {
                                withAnimation(QB.Motion.snappy) { timeLimitMinutes = option.1 }
                            } label: {
                                Text(option.0)
                                    .font(QB.Typography.caption.weight(.semibold))
                                    .padding(.horizontal, QB.Spacing.md)
                                    .padding(.vertical, QB.Spacing.sm)
                                    .background(
                                        Capsule()
                                            .fill(isSelected ? QB.Colors.accent : QB.Colors.surface)
                                            .overlay(Capsule().strokeBorder(isSelected ? Color.clear : QB.Colors.border, lineWidth: 1))
                                    )
                                    .foregroundColor(isSelected ? .white : QB.Colors.textSecondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    if timeLimitMinutes == -1 {
                        HStack {
                            Text("Minutes:")
                                .font(QB.Typography.caption)
                                .foregroundColor(QB.Colors.textSecondary)
                            TextField("60", value: $customTimeLimit, format: .number)
                                .textFieldStyle(.plain)
                                .font(QB.Typography.body)
                                .frame(width: 60)
                                .padding(QB.Spacing.xs)
                                .background(
                                    RoundedRectangle(cornerRadius: QB.Radius.small, style: .continuous)
                                        .fill(QB.Colors.background)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: QB.Radius.small, style: .continuous)
                                        .strokeBorder(QB.Colors.border, lineWidth: 1)
                                )
                        }
                        .transition(.opacity)
                    }
                }
            }
        }
        .opacity(appeared ? 1 : 0)
        .animation(QB.Motion.spring.delay(0.06), value: appeared)
    }

    // MARK: - Filter Section

    private var filterSection: some View {
        QBCard(style: .elevated) {
            VStack(alignment: .leading, spacing: QB.Spacing.lg) {
                sectionLabel("Source Filters")

                // Class chips
                VStack(alignment: .leading, spacing: QB.Spacing.xs) {
                    Text("Class")
                        .font(QB.Typography.caption)
                        .foregroundColor(QB.Colors.textSecondary)
                    FlowLayout(spacing: QB.Spacing.sm) {
                        filterChip(label: "All Classes", isSelected: selectedClassId == nil) {
                            withAnimation(QB.Motion.snappy) {
                                selectedClassId = nil
                                selectedDeckId = nil
                            }
                        }
                        ForEach(classes) { cls in
                            if let id = cls.id {
                                filterChip(label: cls.name, isSelected: selectedClassId == id) {
                                    withAnimation(QB.Motion.snappy) {
                                        selectedClassId = id
                                        selectedDeckId = nil
                                    }
                                }
                            }
                        }
                    }
                }

                // Chapter chips
                if selectedClassId != nil, !chaptersForClass.isEmpty {
                    VStack(alignment: .leading, spacing: QB.Spacing.xs) {
                        Text("Chapter")
                            .font(QB.Typography.caption)
                            .foregroundColor(QB.Colors.textSecondary)
                        FlowLayout(spacing: QB.Spacing.sm) {
                            filterChip(label: "All Chapters", isSelected: selectedDeckId == nil) {
                                withAnimation(QB.Motion.snappy) { selectedDeckId = nil }
                            }
                            ForEach(chaptersForClass) { deck in
                                if let id = deck.id {
                                    filterChip(label: deck.name, isSelected: selectedDeckId == id) {
                                        withAnimation(QB.Motion.snappy) { selectedDeckId = id }
                                    }
                                }
                            }
                        }
                    }
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }

                // Tag chips
                if !allTags.isEmpty {
                    VStack(alignment: .leading, spacing: QB.Spacing.xs) {
                        Text("Tags")
                            .font(QB.Typography.caption)
                            .foregroundColor(QB.Colors.textSecondary)
                        FlowLayout(spacing: QB.Spacing.sm) {
                            ForEach(allTags) { tag in
                                filterChip(label: tag.name, isSelected: selectedTags.contains(tag.name)) {
                                    withAnimation(QB.Motion.snappy) {
                                        if selectedTags.contains(tag.name) {
                                            selectedTags.remove(tag.name)
                                        } else {
                                            selectedTags.insert(tag.name)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        .opacity(appeared ? 1 : 0)
        .animation(QB.Motion.spring.delay(0.10), value: appeared)
    }

    // MARK: - Preset Section

    private var presetSection: some View {
        QBCard(style: .elevated) {
            VStack(alignment: .leading, spacing: QB.Spacing.lg) {
                sectionLabel("Question Presets")

                HStack(spacing: QB.Spacing.xl) {
                    presetToggle("Unused Only", isOn: $onlyUnused, icon: "sparkles")
                    presetToggle("Incorrect Only", isOn: $onlyIncorrect, icon: "xmark.circle")
                    presetToggle("Flagged Only", isOn: $onlyFlagged, icon: "flag.fill")
                }
            }
        }
        .opacity(appeared ? 1 : 0)
        .animation(QB.Motion.spring.delay(0.14), value: appeared)
    }

    private func presetToggle(_ label: String, isOn: Binding<Bool>, icon: String) -> some View {
        Button {
            withAnimation(QB.Motion.snappy) { isOn.wrappedValue.toggle() }
        } label: {
            HStack(spacing: QB.Spacing.sm) {
                Image(systemName: icon)
                    .font(.system(size: 12))
                Text(label)
                    .font(QB.Typography.caption.weight(.medium))
            }
            .padding(.horizontal, QB.Spacing.md)
            .padding(.vertical, QB.Spacing.sm)
            .background(
                Capsule()
                    .fill(isOn.wrappedValue ? QB.Colors.accent : QB.Colors.surface)
                    .overlay(Capsule().strokeBorder(isOn.wrappedValue ? Color.clear : QB.Colors.border, lineWidth: 1))
            )
            .foregroundColor(isOn.wrappedValue ? .white : QB.Colors.textSecondary)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Available Count

    private var availableCountBadge: some View {
        HStack(spacing: QB.Spacing.sm) {
            Image(systemName: "doc.on.doc.fill")
                .font(.system(size: 13))
                .foregroundColor(QB.Colors.accent)
            Text("\(availableQuestions.count) questions available")
                .font(QB.Typography.body.weight(.medium))
                .foregroundColor(QB.Colors.textPrimary)
                .contentTransition(.numericText())
        }
        .padding(.horizontal, QB.Spacing.lg)
        .padding(.vertical, QB.Spacing.md)
        .background(
            RoundedRectangle(cornerRadius: QB.Radius.button, style: .continuous)
                .fill(QB.Colors.accentSubtle)
        )
        .opacity(appeared ? 1 : 0)
        .animation(QB.Motion.spring.delay(0.18), value: appeared)
    }

    // MARK: - Start Button

    private var startButton: some View {
        HStack {
            Spacer()
            QBButton(
                title: "Start Exam",
                icon: "play.fill",
                style: .primary,
                isFullWidth: false
            ) {
                startExam()
            }
            .disabled(availableQuestions.isEmpty)
            .opacity(availableQuestions.isEmpty ? 0.5 : 1)
            Spacer()
        }
        .opacity(appeared ? 1 : 0)
        .animation(QB.Motion.spring.delay(0.22), value: appeared)
    }

    // MARK: - Helpers

    private func filterChip(label: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(QB.Typography.caption.weight(.semibold))
                .padding(.horizontal, QB.Spacing.md)
                .padding(.vertical, QB.Spacing.sm)
                .background(
                    Capsule()
                        .fill(isSelected ? QB.Colors.accent : QB.Colors.surface)
                        .overlay(Capsule().strokeBorder(isSelected ? Color.clear : QB.Colors.border, lineWidth: 1))
                )
                .foregroundColor(isSelected ? .white : QB.Colors.textSecondary)
        }
        .buttonStyle(.plain)
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 13, weight: .semibold))
            .foregroundColor(QB.Colors.textSecondary)
            .tracking(0.3)
    }

    // MARK: - Data

    private func loadData() async {
        classes = (try? appState.classRepo?.fetchAll()) ?? []
        loadAllTags()
        reloadPool()
        withAnimation(QB.Motion.spring.delay(0.05)) { appeared = true }
    }

    private func loadAllTags() {
        allTags = (try? appState.database?.dbWriter.read { db in
            try Tag.order(Tag.Columns.name).fetchAll(db)
        }) ?? []
    }

    private func reloadChapters() {
        guard let classId = selectedClassId else {
            chaptersForClass = []
            return
        }
        chaptersForClass = (try? appState.deckRepo?.fetchAll(classId: classId)) ?? []
    }

    private func reloadPool() {
        availableQuestions = (try? appState.questionRepo?.fetchAllFiltered(
            classId: selectedClassId,
            deckId: selectedDeckId,
            tagNames: Array(selectedTags),
            onlyFlagged: onlyFlagged,
            onlyUnused: onlyUnused,
            onlyIncorrect: onlyIncorrect
        )) ?? []
    }

    private func startExam() {
        let actualCount = min(questionCount, availableQuestions.count)
        guard actualCount > 0 else { return }

        let shuffled = Array(availableQuestions.shuffled().prefix(actualCount))
        let timeSec = resolvedTimeLimitSeconds

        // Auto-title
        let title: String
        if !examTitle.trimmingCharacters(in: .whitespaces).isEmpty {
            title = examTitle
        } else {
            let n = (try? appState.examRepo?.sessionCount()) ?? 0
            if let classId = selectedClassId,
               let cls = classes.first(where: { $0.id == classId }) {
                title = "\(cls.name) Exam \(n + 1)"
            } else {
                title = "Practice Exam \(n + 1)"
            }
        }

        do {
            let session = try appState.examRepo?.createSession(
                title: title,
                timeLimitSeconds: timeSec,
                totalQuestions: shuffled.count,
                classId: selectedClassId,
                filterConfig: nil
            )
            if let session = session {
                pendingSession = session
                pendingQuestions = shuffled
                showSession = true
            }
        } catch {
            print("Failed to create exam session: \(error)")
        }
    }

    private var resolvedTimeLimitSeconds: Int {
        switch timeLimitMinutes {
        case 0:  return 0
        case -1: return max(1, customTimeLimit) * 60
        default: return timeLimitMinutes * 60
        }
    }
}
