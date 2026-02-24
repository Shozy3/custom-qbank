import SwiftUI

// MARK: - HomeView

/// Dashboard with greeting, performance overview, weak areas, deck health, and study heatmap.
struct HomeView: View {
    @EnvironmentObject var appState: AppState
    @State private var appeared = false

    // Analytics state
    @State private var overallPct: Double? = nil
    @State private var weakAreas: [TagPerformance] = []
    @State private var scoreTrend: [DailyScore] = []
    @State private var recentExams: [ExamSession] = []
    @State private var slowestTags: [TagAvgTime] = []

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: QB.Spacing.xxl) {
                greetingHeader
                performanceOverview
                if !weakAreas.isEmpty { weakAreasSection }
                ClassHealthView()
                StudyHeatmapView()
                if !recentExams.isEmpty { recentExamsSection }
                if !slowestTags.isEmpty { slowestTagsSection }
            }
            .padding(QB.Spacing.xxl)
        }
        .background(QB.Colors.background)
        .task {
            appState.refreshDueCount()
            loadAnalytics()
            withAnimation(QB.Motion.spring.delay(0.05)) { appeared = true }
        }
    }

    // MARK: - Greeting

    private var greetingHeader: some View {
        VStack(alignment: .leading, spacing: QB.Spacing.sm) {
            Text(greetingText)
                .font(.system(size: 26, weight: .bold, design: .default))
                .foregroundColor(QB.Colors.textPrimary)

            Text(appState.dueCardCount > 0
                 ? "\(appState.dueCardCount) cards waiting"
                 : "All caught up!")
                .font(QB.Typography.body)
                .foregroundColor(appState.dueCardCount > 0 ? QB.Colors.accent : QB.Colors.success)
        }
        .opacity(appeared ? 1 : 0)
        .offset(y: appeared ? 0 : 10)
        .animation(QB.Motion.spring, value: appeared)
    }

    private var greetingText: String {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case 0..<12:  return "Good morning"
        case 12..<17: return "Good afternoon"
        default:      return "Good evening"
        }
    }

    // MARK: - Performance Overview

    private var performanceOverview: some View {
        VStack(alignment: .leading, spacing: QB.Spacing.md) {
            HStack(spacing: QB.Spacing.sm) {
                Image(systemName: "gauge.with.needle.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(QB.Colors.accent)
                Text("Performance")
                    .font(QB.Typography.headline)
                    .foregroundColor(QB.Colors.textPrimary)
            }

            HStack(spacing: QB.Spacing.lg) {
                // Overall accuracy card
                QBCard(style: .elevated) {
                    VStack(spacing: QB.Spacing.sm) {
                        ZStack {
                            Circle()
                                .stroke(QB.Colors.border.opacity(0.2), lineWidth: 6)
                                .frame(width: 70, height: 70)
                            let pct = overallPct ?? 0
                            Circle()
                                .trim(from: 0, to: appeared ? pct : 0)
                                .stroke(
                                    pct >= 0.6 ? QB.Colors.success : QB.Colors.error,
                                    style: StrokeStyle(lineWidth: 6, lineCap: .round)
                                )
                                .frame(width: 70, height: 70)
                                .rotationEffect(.degrees(-90))
                                .animation(.spring(response: 0.9).delay(0.2), value: appeared)
                            Text(overallPct != nil ? "\(Int(pct * 100))%" : "—")
                                .font(.system(size: 16, weight: .bold, design: .rounded))
                                .foregroundColor(QB.Colors.textPrimary)
                        }
                        Text("Overall Accuracy")
                            .font(QB.Typography.smallCap)
                            .foregroundColor(QB.Colors.textSecondary)
                    }
                    .frame(maxWidth: .infinity)
                }

                // 30-day trend sparkline
                QBCard(style: .elevated) {
                    VStack(alignment: .leading, spacing: QB.Spacing.sm) {
                        Text("30-Day Trend")
                            .font(QB.Typography.smallCap)
                            .foregroundColor(QB.Colors.textSecondary)

                        if scoreTrend.count >= 2 {
                            sparkline
                        } else {
                            Text("Not enough data")
                                .font(QB.Typography.caption)
                                .foregroundColor(QB.Colors.textTertiary)
                                .frame(height: 50)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .opacity(appeared ? 1 : 0)
        .offset(y: appeared ? 0 : 8)
        .animation(QB.Motion.spring.delay(0.08), value: appeared)
    }

    private var sparkline: some View {
        GeometryReader { geo in
            let values = scoreTrend.map(\.pct)
            let minV = max((values.min() ?? 0) - 0.05, 0)
            let maxV = min((values.max() ?? 1) + 0.05, 1)
            let range = max(maxV - minV, 0.01)
            let w = geo.size.width
            let h = geo.size.height

            Path { path in
                for (i, v) in values.enumerated() {
                    let x = w * CGFloat(i) / CGFloat(max(values.count - 1, 1))
                    let y = h * (1 - CGFloat((v - minV) / range))
                    if i == 0 { path.move(to: CGPoint(x: x, y: y)) }
                    else { path.addLine(to: CGPoint(x: x, y: y)) }
                }
            }
            .stroke(
                LinearGradient(
                    colors: [QB.Colors.accent, QB.Colors.success],
                    startPoint: .leading, endPoint: .trailing
                ),
                style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)
            )
        }
        .frame(height: 50)
    }

    // MARK: - Weak Areas

    private var weakAreasSection: some View {
        VStack(alignment: .leading, spacing: QB.Spacing.md) {
            HStack(spacing: QB.Spacing.sm) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(QB.Colors.warning)
                Text("Weak Areas")
                    .font(QB.Typography.headline)
                    .foregroundColor(QB.Colors.textPrimary)
                Spacer()
                Text("< 60% accuracy")
                    .font(QB.Typography.smallCap)
                    .foregroundColor(QB.Colors.textTertiary)
            }

            QBCard(style: .elevated) {
                VStack(spacing: QB.Spacing.sm) {
                    ForEach(weakAreas, id: \.tagName) { item in
                        HStack {
                            Text(item.tagName)
                                .font(QB.Typography.caption.weight(.medium))
                                .foregroundColor(QB.Colors.textPrimary)
                            Spacer()
                            Text("\(Int(item.pct * 100))% (\(item.total))")
                                .font(QB.Typography.smallCap)
                                .foregroundColor(QB.Colors.error)
                        }
                        if item.tagName != weakAreas.last?.tagName {
                            Divider().background(QB.Colors.border.opacity(0.3))
                        }
                    }
                }
            }
        }
        .opacity(appeared ? 1 : 0)
        .animation(QB.Motion.spring.delay(0.16), value: appeared)
    }

    // MARK: - Slowest Tags

    private var slowestTagsSection: some View {
        VStack(alignment: .leading, spacing: QB.Spacing.md) {
            HStack(spacing: QB.Spacing.sm) {
                Image(systemName: "tortoise.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(QB.Colors.warning)
                Text("Slowest Topics")
                    .font(QB.Typography.headline)
                    .foregroundColor(QB.Colors.textPrimary)
            }

            QBCard(style: .elevated) {
                VStack(spacing: QB.Spacing.sm) {
                    ForEach(slowestTags, id: \.tagName) { item in
                        HStack {
                            Text(item.tagName)
                                .font(QB.Typography.caption.weight(.medium))
                                .foregroundColor(QB.Colors.textPrimary)
                            Spacer()
                            Text(String(format: "%.0fs avg", item.avgSeconds))
                                .font(.system(size: 11, weight: .medium, design: .monospaced))
                                .foregroundColor(QB.Colors.textSecondary)
                        }
                    }
                }
            }
        }
        .opacity(appeared ? 1 : 0)
        .animation(QB.Motion.spring.delay(0.24), value: appeared)
    }

    // MARK: - Recent Exams

    private var recentExamsSection: some View {
        VStack(alignment: .leading, spacing: QB.Spacing.md) {
            HStack(spacing: QB.Spacing.sm) {
                Image(systemName: "doc.text.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(QB.Colors.accent)
                Text("Recent Exams")
                    .font(QB.Typography.headline)
                    .foregroundColor(QB.Colors.textPrimary)
            }

            ForEach(recentExams.prefix(3), id: \.id) { exam in
                QBCard {
                    HStack(spacing: QB.Spacing.md) {
                        Text("\(Int(exam.scorePercent * 100))%")
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .foregroundColor(exam.isPassed ? QB.Colors.success : QB.Colors.error)
                            .frame(width: 44)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(exam.title)
                                .font(QB.Typography.caption.weight(.medium))
                                .foregroundColor(QB.Colors.textPrimary)
                                .lineLimit(1)
                            if let date = exam.createdDate {
                                Text(date, style: .relative)
                                    .font(QB.Typography.smallCap)
                                    .foregroundColor(QB.Colors.textTertiary)
                            }
                        }
                        Spacer()
                        Text("\(exam.correctCount)/\(exam.totalQuestions)")
                            .font(QB.Typography.caption)
                            .foregroundColor(QB.Colors.textSecondary)
                    }
                }
            }
        }
        .opacity(appeared ? 1 : 0)
        .animation(QB.Motion.spring.delay(0.20), value: appeared)
    }

    // MARK: - Data Loading

    private func loadAnalytics() {
        overallPct = try? appState.analyticsRepo?.overallPercentCorrect()
        weakAreas = (try? appState.analyticsRepo?.weakAreas()) ?? []
        scoreTrend = (try? appState.analyticsRepo?.rollingScoreTrend()) ?? []
        recentExams = (try? appState.examRepo?.fetchSessionHistory())?.prefix(3).map { $0 } ?? []
        slowestTags = (try? appState.analyticsRepo?.averageTimeByTag())?.prefix(5).map { $0 } ?? []
    }
}
