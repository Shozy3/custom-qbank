import SwiftUI

// MARK: - ClassHealthView

/// Per-deck health cards with animated progress bars.
struct ClassHealthView: View {
    @EnvironmentObject var appState: AppState
    @State private var deckHealthData: [DeckHealth] = []
    @State private var appeared = false

    var body: some View {
        VStack(alignment: .leading, spacing: QB.Spacing.md) {
            sectionHeader

            if deckHealthData.isEmpty {
                QBCard {
                    HStack {
                        Image(systemName: "tray.fill")
                            .foregroundColor(QB.Colors.textTertiary)
                        Text("No decks yet — import questions or create a deck to get started.")
                            .font(QB.Typography.body)
                            .foregroundColor(QB.Colors.textSecondary)
                    }
                    .padding(.vertical, QB.Spacing.sm)
                }
            } else {
                ForEach(Array(deckHealthData.enumerated()), id: \.offset) { idx, deck in
                    deckCard(deck, index: idx)
                }
            }
        }
        .task {
            deckHealthData = (try? appState.analyticsRepo?.deckHealth()) ?? []
            withAnimation(QB.Motion.spring.delay(0.05)) { appeared = true }
        }
    }

    // MARK: - Section header

    private var sectionHeader: some View {
        HStack(spacing: QB.Spacing.sm) {
            Image(systemName: "chart.bar.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(QB.Colors.accent)
            Text("Deck Health")
                .font(QB.Typography.headline)
                .foregroundColor(QB.Colors.textPrimary)
        }
    }

    // MARK: - Deck card

    private func deckCard(_ deck: DeckHealth, index: Int) -> some View {
        QBCard {
            VStack(alignment: .leading, spacing: QB.Spacing.md) {
                // Name + count
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(deck.name)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(QB.Colors.textPrimary)
                        Text("\(deck.masteredCards) mastered of \(deck.totalCards) total")
                            .font(QB.Typography.caption)
                            .foregroundColor(QB.Colors.textSecondary)
                    }
                    Spacer()
                    // Health percentage pill
                    let pct = Int(deck.healthRatio * 100)
                    Text("\(pct)%")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(healthPillColor(deck.healthRatio)))
                        .foregroundColor(.white)
                }

                // Animated health bar
                HealthBar(value: deck.healthRatio)

                // Mini stats
                HStack(spacing: QB.Spacing.xl) {
                    miniStat("Due",      value: deck.dueCards,      color: QB.Colors.warning)
                    miniStat("Mastered", value: deck.masteredCards, color: QB.Colors.success)
                    miniStat("Total",    value: deck.totalCards,    color: QB.Colors.textTertiary)
                }
            }
        }
        .opacity(appeared ? 1 : 0)
        .offset(y: appeared ? 0 : 12)
        .animation(QB.Motion.spring.delay(Double(index) * 0.06 + 0.1), value: appeared)
    }

    private func healthPillColor(_ ratio: Double) -> Color {
        if ratio >= 0.7 { return QB.Colors.success }
        if ratio >= 0.4 { return QB.Colors.warning }
        return QB.Colors.error
    }

    private func miniStat(_ label: String, value: Int, color: Color) -> some View {
        HStack(spacing: QB.Spacing.xs) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text("\(label): \(value)")
                .font(QB.Typography.smallCap)
                .foregroundColor(QB.Colors.textSecondary)
        }
    }
}
