import SwiftUI

// MARK: - ConfirmSheet

/// Warm delete-confirmation panel — shown as a sheet before destructive actions.
struct ConfirmSheet: View {
    let title: String
    let message: String
    var destructiveLabel: String = "Delete"
    let onConfirm: () -> Void
    let onCancel: () -> Void

    @State private var appeared = false

    var body: some View {
        VStack(spacing: QB.Spacing.xl) {
            // Warning icon
            ZStack {
                Circle()
                    .fill(QB.Colors.warningSubtle)
                    .frame(width: 68, height: 68)
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundColor(QB.Colors.warning)
            }
            .scaleEffect(appeared ? 1 : 0.6)

            VStack(spacing: QB.Spacing.sm) {
                Text(title)
                    .font(QB.Typography.headline)
                    .foregroundColor(QB.Colors.textPrimary)

                Text(message)
                    .font(QB.Typography.body)
                    .foregroundColor(QB.Colors.textSecondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)
            }

            HStack(spacing: QB.Spacing.md) {
                QBButton(title: "Cancel", style: .ghost) { onCancel() }
                QBButton(title: destructiveLabel, style: .destructive) { onConfirm() }
            }
        }
        .padding(QB.Spacing.xxl)
        .frame(width: 380)
        .background(QB.Colors.surface)
        .onAppear {
            withAnimation(QB.Motion.bouncy) { appeared = true }
        }
    }
}
