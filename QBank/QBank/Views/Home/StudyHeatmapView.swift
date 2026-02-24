import SwiftUI

// MARK: - StudyHeatmapView

/// Amber-tinted GitHub-style activity heatmap showing 52 weeks of review data.
struct StudyHeatmapView: View {
    @EnvironmentObject var appState: AppState
    @State private var reviewData: [String: Int] = [:]
    @State private var appeared = false

    private let columns    = 52
    private let rows       = 7
    private let cellSize: CGFloat  = 11
    private let cellGap: CGFloat   = 3
    private let dayLabels  = ["", "Mon", "", "Wed", "", "Fri", ""]

    var body: some View {
        VStack(alignment: .leading, spacing: QB.Spacing.md) {
            sectionHeader

            QBCard {
                VStack(alignment: .leading, spacing: QB.Spacing.md) {
                    monthLabels

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .top, spacing: cellGap) {
                            // Day labels
                            VStack(spacing: cellGap) {
                                ForEach(0..<rows, id: \.self) { row in
                                    Text(dayLabels[row])
                                        .font(.system(size: 9))
                                        .foregroundColor(QB.Colors.textTertiary)
                                        .frame(width: 22, height: cellSize)
                                }
                            }

                            // Columns
                            ForEach(0..<columns, id: \.self) { col in
                                VStack(spacing: cellGap) {
                                    ForEach(0..<rows, id: \.self) { row in
                                        let date  = dateFor(column: col, row: row)
                                        let count = reviewData[date] ?? 0
                                        RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                                            .fill(heatmapColor(for: count))
                                            .frame(width: cellSize, height: cellSize)
                                            .help(count > 0 ? "\(date): \(count) review\(count == 1 ? "" : "s")" : date)
                                            .opacity(appeared ? 1 : 0)
                                            .animation(
                                                QB.Motion.fade.delay(Double(col) * 0.003),
                                                value: appeared
                                            )
                                    }
                                }
                            }
                        }
                        .padding(.vertical, QB.Spacing.xs)
                    }

                    legendRow
                }
            }
        }
        .task { loadData() }
    }

    // MARK: - Subviews

    private var sectionHeader: some View {
        HStack(spacing: QB.Spacing.sm) {
            Image(systemName: "calendar.badge.clock")
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(QB.Colors.accent)
            Text("Study Activity")
                .font(QB.Typography.headline)
                .foregroundColor(QB.Colors.textPrimary)
        }
    }

    private var monthLabels: some View {
        let monthNames = buildMonthLabels()
        return HStack(spacing: 0) {
            Spacer().frame(width: 22 + cellGap)  // offset for day labels
            ForEach(monthNames, id: \.offset) { item in
                Text(item.label)
                    .font(.system(size: 9, weight: .medium))
                    .foregroundColor(QB.Colors.textTertiary)
                    .frame(width: item.width, alignment: .leading)
            }
        }
    }

    private var legendRow: some View {
        HStack(spacing: QB.Spacing.sm) {
            Spacer()
            Text("Less")
                .font(QB.Typography.smallCap)
                .foregroundColor(QB.Colors.textTertiary)
            ForEach([0, 1, 3, 5, 10], id: \.self) { level in
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(heatmapColor(for: level))
                    .frame(width: cellSize, height: cellSize)
            }
            Text("More")
                .font(QB.Typography.smallCap)
                .foregroundColor(QB.Colors.textTertiary)
        }
    }

    // MARK: - Data + helpers

    private func loadData() {
        let counts = (try? appState.analyticsRepo?.reviewCountsPerDay(days: 365)) ?? []
        var data: [String: Int] = [:]
        for item in counts { data[item.date] = item.count }
        reviewData = data
        withAnimation(QB.Motion.fade.delay(0.1)) { appeared = true }
    }

    private func dateFor(column: Int, row: Int) -> String {
        let cal     = Calendar.current
        let today   = Date()
        let weekday = cal.component(.weekday, from: today)
        let daysFromEnd  = (columns - 1 - column) * 7 + (6 - row)
        let adjustedDays = daysFromEnd + (weekday - 1)
        guard let date = cal.date(byAdding: .day, value: -adjustedDays, to: today) else { return "" }
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyy-MM-dd"
        return fmt.string(from: date)
    }

    private func heatmapColor(for count: Int) -> Color {
        switch count {
        case 0:       return QB.Colors.heatmap0
        case 1...2:   return QB.Colors.heatmap1
        case 3...4:   return QB.Colors.heatmap2
        case 5...9:   return QB.Colors.heatmap3
        default:      return QB.Colors.heatmap4
        }
    }

    // Build abbreviated month labels with proportional widths
    private func buildMonthLabels() -> [(label: String, offset: Int, width: CGFloat)] {
        var results: [(label: String, offset: Int, width: CGFloat)] = []
        let cal = Calendar.current
        let today = Date()
        var currentMonth = -1
        var startCol     = 0

        for col in 0..<columns {
            let firstDayDate = dateFor(column: col, row: 0)
            let fmt = DateFormatter(); fmt.dateFormat = "yyyy-MM-dd"
            guard let d = fmt.date(from: firstDayDate) else { continue }
            let month = cal.component(.month, from: d)
            if month != currentMonth {
                if currentMonth >= 0 {
                    let w = CGFloat(col - startCol) * (cellSize + cellGap)
                    results.append((label: monthAbbr(currentMonth), offset: startCol, width: w))
                }
                currentMonth = month
                startCol = col
            }
        }
        if currentMonth >= 0 {
            let w = CGFloat(columns - startCol) * (cellSize + cellGap)
            results.append((label: monthAbbr(currentMonth), offset: startCol, width: w))
        }
        return results
    }

    private func monthAbbr(_ month: Int) -> String {
        ["Jan","Feb","Mar","Apr","May","Jun",
         "Jul","Aug","Sep","Oct","Nov","Dec"][safe: month - 1] ?? ""
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
