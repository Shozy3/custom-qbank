import SwiftUI

// MARK: - ExamHistoryView

/// Lists all past exam sessions with score, date, and drill-in to results.
struct ExamHistoryView: View {
    @EnvironmentObject var appState: AppState
    @State private var sessions: [ExamSession] = []
    @State private var selectedSession: ExamSession? = nil
    @State private var reviewQuestions: [Question] = []
    @State private var reviewAnswers: [ExamAnswer] = []
    @State private var showingResults = false
    @State private var appeared = false
    @State private var deleteCandidate: ExamSession? = nil
    @State private var showDeleteConfirm = false

    var body: some View {
        Group {
            if sessions.isEmpty {
                EmptyStateView(
                    icon: "clock.badge.questionmark",
                    title: "No Exams Yet",
                    subtitle: "Complete an exam to see your history here."
                )
            } else {
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: QB.Spacing.lg) {
                        header
                        sessionsList
                    }
                    .padding(QB.Spacing.xxl)
                }
            }
        }
        .background(QB.Colors.background)
        .onAppear { loadSessions() }
        .sheet(isPresented: $showingResults) {
            if let s = selectedSession {
                ExamResultsView(
                    session: s,
                    questions: reviewQuestions,
                    answers: reviewAnswers
                )
                .environmentObject(appState)
                .frame(minWidth: 700, minHeight: 500)
            }
        }
        .alert("Delete Exam?", isPresented: $showDeleteConfirm) {
            Button("Delete", role: .destructive) {
                if let s = deleteCandidate, let id = s.id {
                    try? appState.examRepo?.deleteSession(id: id)
                    loadSessions()
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This will permanently remove this exam and all its answers.")
        }
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: QB.Spacing.sm) {
            HStack {
                VStack(alignment: .leading, spacing: QB.Spacing.xs) {
                    Text("Exam History")
                        .font(QB.Typography.display)
                        .foregroundColor(QB.Colors.textPrimary)
                    Text("\(sessions.count) exam\(sessions.count == 1 ? "" : "s") completed")
                        .font(QB.Typography.body)
                        .foregroundColor(QB.Colors.textSecondary)
                }
                Spacer()
                // Summary stats
                if !sessions.isEmpty {
                    HStack(spacing: QB.Spacing.lg) {
                        miniStat("Avg Score", value: avgScore)
                        miniStat("Best", value: bestScore)
                    }
                }
            }
        }
        .opacity(appeared ? 1 : 0)
        .offset(y: appeared ? 0 : 8)
        .animation(QB.Motion.spring, value: appeared)
    }

    private func miniStat(_ label: String, value: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(QB.Typography.headline)
                .foregroundColor(QB.Colors.accent)
            Text(label)
                .font(QB.Typography.smallCap)
                .foregroundColor(QB.Colors.textTertiary)
        }
    }

    // MARK: - Sessions List

    private var sessionsList: some View {
        LazyVStack(spacing: QB.Spacing.md) {
            ForEach(Array(sessions.enumerated()), id: \.element.id) { idx, session in
                sessionRow(session, delay: Double(idx) * 0.04)
            }
        }
    }

    private func sessionRow(_ session: ExamSession, delay: Double) -> some View {
        QBCard(style: .elevated) {
            HStack(spacing: QB.Spacing.lg) {
                // Score ring mini
                ZStack {
                    Circle()
                        .stroke(QB.Colors.border.opacity(0.2), lineWidth: 4)
                        .frame(width: 44, height: 44)
                    Circle()
                        .trim(from: 0, to: appeared ? session.scorePercent : 0)
                        .stroke(
                            session.isPassed ? QB.Colors.success : QB.Colors.error,
                            style: StrokeStyle(lineWidth: 4, lineCap: .round)
                        )
                        .frame(width: 44, height: 44)
                        .rotationEffect(.degrees(-90))
                        .animation(.spring(response: 0.8).delay(delay + 0.2), value: appeared)
                    Text("\(Int(session.scorePercent * 100))")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundColor(session.isPassed ? QB.Colors.success : QB.Colors.error)
                }

                // Info
                VStack(alignment: .leading, spacing: QB.Spacing.xs) {
                    Text(session.title)
                        .font(QB.Typography.headline)
                        .foregroundColor(QB.Colors.textPrimary)
                        .lineLimit(1)

                    HStack(spacing: QB.Spacing.md) {
                        Label("\(session.correctCount)/\(session.totalQuestions)", systemImage: "checkmark.circle")
                            .font(QB.Typography.caption)
                            .foregroundColor(QB.Colors.textSecondary)

                        Label(session.formattedTimeUsed, systemImage: "clock")
                            .font(QB.Typography.caption)
                            .foregroundColor(QB.Colors.textSecondary)

                        if let date = session.createdDate {
                            Text(date, style: .date)
                                .font(QB.Typography.caption)
                                .foregroundColor(QB.Colors.textTertiary)
                        }
                    }
                }

                Spacer()

                // Actions
                HStack(spacing: QB.Spacing.sm) {
                    Button {
                        openResult(session)
                    } label: {
                        Image(systemName: "eye.fill")
                            .font(.system(size: 13))
                            .foregroundColor(QB.Colors.accent)
                    }
                    .buttonStyle(.plain)
                    .help("View Results")

                    Button {
                        deleteCandidate = session
                        showDeleteConfirm = true
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 13))
                            .foregroundColor(QB.Colors.textTertiary)
                    }
                    .buttonStyle(.plain)
                    .help("Delete Exam")
                }
            }
        }
        .opacity(appeared ? 1 : 0)
        .offset(y: appeared ? 0 : 12)
        .animation(QB.Motion.spring.delay(delay), value: appeared)
        .contentShape(Rectangle())
        .onTapGesture { openResult(session) }
    }

    // MARK: - Helpers

    private func loadSessions() {
        sessions = (try? appState.examRepo?.fetchSessionHistory()) ?? []
        withAnimation(QB.Motion.bouncy) { appeared = true }
    }

    private func openResult(_ session: ExamSession) {
        guard let repo = appState.examRepo, let qRepo = appState.questionRepo, let sessionId = session.id else { return }
        let answers = (try? repo.fetchAnswers(for: sessionId)) ?? []
        let questionIds = answers.map(\.questionId)
        let allQuestions = (try? qRepo.fetchAll()) ?? []
        let qMap = Dictionary(uniqueKeysWithValues: allQuestions.compactMap { q in q.id.map { ($0, q) } })
        var ordered: [Question] = []
        for qid in questionIds {
            if let q = qMap[qid] { ordered.append(q) }
        }
        reviewQuestions = ordered
        reviewAnswers = answers
        selectedSession = session
        showingResults = true
    }

    private var avgScore: String {
        guard !sessions.isEmpty else { return "—" }
        let avg = sessions.map(\.scorePercent).reduce(0, +) / Double(sessions.count)
        return "\(Int(avg * 100))%"
    }

    private var bestScore: String {
        guard let best = sessions.map(\.scorePercent).max() else { return "—" }
        return "\(Int(best * 100))%"
    }
}
