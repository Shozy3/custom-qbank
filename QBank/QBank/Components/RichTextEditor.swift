import SwiftUI

// MARK: - RichTextEditor

/// Warm-styled plain-text editor with focus ring and animated border.
struct RichTextEditor: View {
    let title: String
    @Binding var text: String
    var minHeight: CGFloat = 100
    var placeholder: String = ""

    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: QB.Spacing.xs) {
            // Label
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(isFocused ? QB.Colors.accent : QB.Colors.textSecondary)
                .animation(QB.Motion.fade, value: isFocused)

            // Editor area
            ZStack(alignment: .topLeading) {
                if text.isEmpty && !placeholder.isEmpty {
                    Text(placeholder)
                        .font(QB.Typography.body)
                        .foregroundColor(QB.Colors.textTertiary)
                        .padding(.top, 8)
                        .padding(.leading, 5)
                        .allowsHitTesting(false)
                }

                TextEditor(text: $text)
                    .font(QB.Typography.body)
                    .foregroundColor(QB.Colors.textPrimary)
                    .frame(minHeight: minHeight)
                    .scrollContentBackground(.hidden)
                    .focused($isFocused)
            }
            .padding(QB.Spacing.sm)
            .background(
                RoundedRectangle(cornerRadius: QB.Radius.small, style: .continuous)
                    .fill(QB.Colors.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: QB.Radius.small, style: .continuous)
                    .strokeBorder(
                        isFocused ? QB.Colors.accent : QB.Colors.border,
                        lineWidth: isFocused ? 1.5 : 1
                    )
                    .animation(QB.Motion.fade, value: isFocused)
            )
            .shadow(
                color: isFocused ? QB.Colors.accent.opacity(0.12) : .clear,
                radius: 6, x: 0, y: 0
            )
            .animation(QB.Motion.fade, value: isFocused)
        }
    }
}
