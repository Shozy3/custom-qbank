import SwiftUI

// MARK: - EmptyStateView

/// "No items" placeholder — large amber icon, warm title, soft subtitle.
struct EmptyStateView: View {
    let icon: String
    let title: String
    var subtitle: String? = nil

    @State private var appeared = false

    var body: some View {
        VStack(spacing: QB.Spacing.lg) {
            ZStack {
                // Soft amber glow disc
                Circle()
                    .fill(QB.Colors.accentSubtle)
                    .frame(width: 96, height: 96)

                Image(systemName: icon)
                    .font(.system(size: 40, weight: .light))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [QB.Colors.accent, QB.Colors.accentDark],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            }
            .scaleEffect(appeared ? 1 : 0.7)
            .opacity(appeared ? 1 : 0)

            VStack(spacing: QB.Spacing.sm) {
                Text(title)
                    .font(QB.Typography.headline)
                    .foregroundColor(QB.Colors.textPrimary)

                if let subtitle {
                    Text(subtitle)
                        .font(QB.Typography.body)
                        .foregroundColor(QB.Colors.textSecondary)
                        .multilineTextAlignment(.center)
                        .lineSpacing(3)
                }
            }
            .opacity(appeared ? 1 : 0)
            .offset(y: appeared ? 0 : 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(QB.Spacing.xxl)
        .onAppear {
            withAnimation(QB.Motion.spring.delay(0.08)) { appeared = true }
        }
    }
}
