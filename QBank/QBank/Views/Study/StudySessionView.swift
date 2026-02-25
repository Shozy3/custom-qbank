import SwiftUI

// MARK: - StudySessionView

/// Full FSRS study session driven by `StudySessionViewModel`.
/// Supports keyboard shortcuts (SF-001), interval previews (SF-004),
/// MCQ answer lock (SF-005), auto-suggest (SF-006), undo toast (SF-007),
/// flag/omit chips (SF-008), and session header with timer (SF-009).
struct StudySessionView: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.dismiss) private var dismiss

    var deckId: Int64? = nil
    var classId: Int64? = nil

    @State private var viewModel: StudySessionViewModel? = nil
    @State private var showCheatSheet = false
    @State private var summaryAppeared = false
    @FocusState private var isTextFieldFocused: Bool

    var body: some View {
        Group {
            if let vm = viewModel {
                sessionBody(vm: vm)
            } else {
                ProgressView("Loading session…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(QB.Colors.background)
        .task {
            if viewModel == nil {
                let vm = StudySessionViewModel(appState: appState, deckId: deckId, classId: classId)
                viewModel = vm
                await vm.startSession()
            }
        }
    }

    // MARK: - Session Body

    @ViewBuilder
    private func sessionBody(vm: StudySessionViewModel) -> some View {
        ZStack {
            VStack(spacing: 0) {
                switch vm.sessionState {
                case .completed:
                    sessionSummary(vm: vm)
                        .transition(.asymmetric(
                            insertion: .opacity.combined(with: .scale(scale: 0.94)),
                            removal: .opacity
                        ))
                case .idle:
                    Spacer()
                    ProgressView("Preparing cards…")
                    Spacer()
                default:
                    sessionHeader(vm: vm)
                    sessionContent(vm: vm)
                }
            }
            .animation(QB.Motion.spring, value: vm.sessionState)

            // SF-007: Undo toast overlay
            undoToastOverlay(vm: vm)

            // SF-001: Cheat sheet overlay
            if showCheatSheet {
                ShortcutCheatSheet(isPresented: $showCheatSheet)
            }
        }
        .sheet(isPresented: Binding(
            get: { vm.isEditSheetPresented },
            set: { newVal in if !newVal { vm.closeEditSheet() } }
        )) {
            if let qid = vm.currentQuestion?.id {
                EditQuestionView(questionId: qid)
                    .environmentObject(appState)
            }
        }
        // SF-001: Keyboard shortcuts (disabled when text field focused)
        .onKeyPress { press in
            guard !isTextFieldFocused else { return .ignored }
            return handleKey(press, vm: vm)
        }
    }

    // MARK: - Session Header (SF-009)

    private func sessionHeader(vm: StudySessionViewModel) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: QB.Spacing.md) {
                // Remaining count chip
                Label(
                    "\(vm.queue.count - vm.currentIndex) remaining",
                    systemImage: "rectangle.stack"
                )
                .font(QB.Typography.caption)
                .foregroundColor(QB.Colors.textSecondary)
                .padding(.horizontal, QB.Spacing.sm)
                .padding(.vertical, 4)
                .background(QB.Colors.surface, in: Capsule())

                // Session timer
                Text(formattedTimer(vm.sessionTimer))
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .foregroundColor(QB.Colors.textTertiary)

                Spacer()

                // Shortcut hint
                Button { showCheatSheet = true } label: {
                    Image(systemName: "questionmark.circle")
                        .font(.system(size: 14))
                        .foregroundColor(QB.Colors.textTertiary)
                }
                .buttonStyle(.plain)
                .help("Keyboard shortcuts (?)")

                Button("End Session") { vm.endSession() }
                    .font(QB.Typography.caption)
                    .foregroundColor(QB.Colors.textTertiary)
                    .buttonStyle(.plain)
            }
            .padding(.horizontal, QB.Spacing.xl)
            .padding(.vertical, QB.Spacing.sm)

            // Thin gradient progress bar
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
                        .frame(width: geo.size.width * vm.progress)
                        .animation(QB.Motion.spring, value: vm.progress)
                }
            }
            .frame(height: 3)
        }
    }

    // MARK: - Session Content

    private func sessionContent(vm: StudySessionViewModel) -> some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: QB.Spacing.lg) {
                if let question = vm.currentQuestion {
                    // SF-008: Flag / Omit chips
                    flagOmitChips(vm: vm, question: question)

                    // Question card
                    QBCard(style: .elevated, padding: 0) {
                        QuestionCardView(
                            question: question,
                            questionNumber: vm.currentIndex + 1,
                            totalQuestions: vm.queue.count,
                            showAnswer: vm.showExplanation,
                            selectedAnswer: vm.selectedAnswer,
                            onAnswer: { answer in
                                withAnimation(QB.Motion.spring) {
                                    vm.selectAnswer(answer)
                                }
                            },
                            onFlag: { vm.toggleFlag() },
                            onOmit: { vm.toggleOmit() },
                            onNotesChanged: { text in
                                guard let qid = question.id else { return }
                                try? appState.questionRepo?.updateNote(id: qid, text: text)
                            }
                        )
                        .focused($isTextFieldFocused)
                    }
                    .transition(.asymmetric(
                        insertion: .move(edge: .trailing).combined(with: .opacity),
                        removal: .move(edge: .leading).combined(with: .opacity)
                    ))
                    .id(vm.currentIndex)

                    // Rating buttons (visible when revealed or answered for memory cards)
                    if vm.sessionState == .revealed ||
                        (isAnswered(vm.sessionState) && question.kind == .memory) {
                        VStack(spacing: QB.Spacing.md) {
                            Text("How well did you know this?")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(QB.Colors.textSecondary)

                            RatingButtonRow(
                                intervalPreviews: vm.intervalPreviews,
                                suggestedRating: vm.suggestedRating,
                                onRate: { rating in
                                    Task { await vm.rateCard(rating) }
                                }
                            )
                        }
                        .padding(.horizontal, QB.Spacing.sm)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
            }
            .padding(QB.Spacing.xl)
            .animation(QB.Motion.spring, value: vm.sessionState)
        }
    }

    // MARK: - Flag / Omit Chips (SF-008)

    @ViewBuilder
    private func flagOmitChips(vm: StudySessionViewModel, question: Question) -> some View {
        let chips: [(String, String, Color)] = {
            var items: [(String, String, Color)] = []
            if question.isFlagged {
                items.append(("flag.fill", "Flagged", QB.Colors.error))
            }
            if question.isOmitted {
                items.append(("eye.slash.fill", "Omitted", QB.Colors.textTertiary))
            }
            return items
        }()

        if !chips.isEmpty {
            HStack(spacing: QB.Spacing.sm) {
                ForEach(chips, id: \.1) { icon, label, color in
                    Label(label, systemImage: icon)
                        .font(QB.Typography.caption)
                        .foregroundColor(color)
                        .padding(.horizontal, QB.Spacing.sm)
                        .padding(.vertical, 3)
                        .background(color.opacity(0.1), in: Capsule())
                }
                Spacer()
            }
            .transition(.opacity)
            .animation(QB.Motion.snappy, value: question.isFlagged)
            .animation(QB.Motion.snappy, value: question.isOmitted)
        }
    }

    // MARK: - Undo Toast (SF-007)

    @ViewBuilder
    private func undoToastOverlay(vm: StudySessionViewModel) -> some View {
        VStack {
            Spacer()
            if let undo = vm.undoState {
                let ratingName: String = {
                    if case .rated(let r) = undo.previousState { return r.name }
                    return "Card"
                }()

                HStack(spacing: QB.Spacing.md) {
                    Image(systemName: "arrow.uturn.backward.circle.fill")
                        .foregroundColor(QB.Colors.accent)
                    Text("Rated **\(ratingName)** — ")
                        .font(QB.Typography.caption)
                        .foregroundColor(QB.Colors.textPrimary)
                    +
                    Text("Undo (5s)")
                        .font(QB.Typography.caption)
                        .foregroundColor(QB.Colors.accent)

                    Spacer()

                    Button {
                        Task { await vm.performUndo() }
                    } label: {
                        Text("Undo")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(QB.Colors.accent)
                            .padding(.horizontal, QB.Spacing.sm)
                            .padding(.vertical, 4)
                            .background(QB.Colors.accentSubtle, in: RoundedRectangle(cornerRadius: QB.Radius.tag))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, QB.Spacing.lg)
                .padding(.vertical, QB.Spacing.sm)
                .background(QB.Colors.surfaceElevated, in: RoundedRectangle(cornerRadius: QB.Radius.card))
                .shadow(color: QB.Colors.shadow, radius: 8, y: 4)
                .padding(.horizontal, QB.Spacing.xl)
                .padding(.bottom, QB.Spacing.xl)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            // Generic toast
            if let toast = vm.toastMessage {
                Text(toast)
                    .font(QB.Typography.caption)
                    .foregroundColor(QB.Colors.textPrimary)
                    .padding(.horizontal, QB.Spacing.lg)
                    .padding(.vertical, QB.Spacing.sm)
                    .background(QB.Colors.surfaceElevated, in: Capsule())
                    .shadow(color: QB.Colors.shadow, radius: 6, y: 3)
                    .padding(.bottom, QB.Spacing.lg)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .onAppear {
                        Task {
                            try? await Task.sleep(for: .seconds(3))
                            withAnimation(QB.Motion.snappy) { vm.toastMessage = nil }
                        }
                    }
            }
        }
        .animation(QB.Motion.snappy, value: vm.undoState != nil)
        .animation(QB.Motion.snappy, value: vm.toastMessage)
    }

    // MARK: - Session Summary

    private func sessionSummary(vm: StudySessionViewModel) -> some View {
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

                Text("\(vm.currentIndex) card\(vm.currentIndex == 1 ? "" : "s") reviewed")
                    .font(QB.Typography.body)
                    .foregroundColor(QB.Colors.textSecondary)

                Text("Time: \(formattedTimer(vm.sessionTimer))")
                    .font(QB.Typography.caption)
                    .foregroundColor(QB.Colors.textTertiary)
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
                            Text("\(vm.ratings[rating, default: 0])")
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

    // MARK: - Keyboard Handling (SF-001)

    private func handleKey(_ press: KeyPress, vm: StudySessionViewModel) -> KeyPress.Result {
        let chars = press.characters

        // ? → toggle cheat sheet
        if chars == "?" {
            showCheatSheet.toggle()
            return .handled
        }

        // Esc → end session
        if press.key == .escape {
            vm.endSession()
            return .handled
        }

        // Space → reveal / toggle explanation
        if press.key == .space {
            withAnimation(QB.Motion.spring) { vm.toggleReveal() }
            return .handled
        }

        // Enter/Return → lock answer then reveal
        if press.key == .return {
            withAnimation(QB.Motion.spring) {
                vm.lockAnswer()
                vm.toggleReveal()
            }
            return .handled
        }

        // 1-4 → rate (only when revealed)
        if vm.sessionState == .revealed {
            switch chars {
            case "1": Task { await vm.rateCard(.again) }; return .handled
            case "2": Task { await vm.rateCard(.hard) }; return .handled
            case "3": Task { await vm.rateCard(.good) }; return .handled
            case "4": Task { await vm.rateCard(.easy) }; return .handled
            default: break
            }
        }

        // A-E → select MCQ option (only when presenting, or answered for re-selection)
        let isMCQ = vm.currentQuestion?.questionType == .multipleChoice
        let isPresenting = vm.sessionState == .presenting

        if isMCQ && isPresenting {
            switch chars.lowercased() {
            case "a": vm.selectOption(index: 0); return .handled
            case "b": vm.selectOption(index: 1); return .handled
            case "c": vm.selectOption(index: 2); return .handled
            case "d": vm.selectOption(index: 3); return .handled
            case "e": vm.selectOption(index: 4); return .handled
            default: break
            }
        }

        // E → open edit sheet (only when revealed, or when not MCQ presenting)
        if chars.lowercased() == "e" && vm.sessionState == .revealed {
            vm.openEditSheet()
            return .handled
        }

        // F → toggle flag
        if chars.lowercased() == "f" {
            vm.toggleFlag()
            return .handled
        }

        // O → toggle omit
        if chars.lowercased() == "o" {
            vm.toggleOmit()
            return .handled
        }

        // Z → undo
        if chars.lowercased() == "z" {
            Task { await vm.performUndo() }
            return .handled
        }

        return .ignored
    }

    // MARK: - Helpers

    private func isAnswered(_ state: StudySessionState) -> Bool {
        if case .answered = state { return true }
        return false
    }

    private func ratingColor(_ rating: FSRSRating) -> Color {
        switch rating {
        case .again: return QB.Colors.again
        case .hard:  return QB.Colors.hard
        case .good:  return QB.Colors.good
        case .easy:  return QB.Colors.easy
        }
    }

    private func formattedTimer(_ interval: TimeInterval) -> String {
        let totalSeconds = Int(interval)
        let minutes = totalSeconds / 60
        let seconds = totalSeconds % 60
        return String(format: "%d:%02d", minutes, seconds)
    }
}
