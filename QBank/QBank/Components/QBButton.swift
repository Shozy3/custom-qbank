import SwiftUI

// MARK: - QBButton

/// Polished warm-academic button with hover + press animation.
struct QBButton: View {
    let title: String
    var icon: String? = nil
    var style: QBButtonStyle = .primary
    var isFullWidth: Bool = false
    let action: () -> Void

    enum QBButtonStyle {
        case primary, secondary, ghost, destructive
    }

    @State private var isHovered  = false
    @State private var isPressed  = false

    var body: some View {
        Button(action: {
            withAnimation(QB.Motion.bouncy) { isPressed = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                withAnimation(QB.Motion.bouncy) { isPressed = false }
            }
            action()
        }) {
            HStack(spacing: QB.Spacing.sm) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 13, weight: .semibold))
                }
                Text(title)
                    .font(.system(size: 14, weight: .semibold, design: .default))
            }
            .padding(.horizontal, QB.Spacing.lg)
            .padding(.vertical, 9)
            .frame(maxWidth: isFullWidth ? .infinity : nil)
            .foregroundColor(fgColor)
            .background(
                RoundedRectangle(cornerRadius: QB.Radius.button, style: .continuous)
                    .fill(bgColor)
            )
            .overlay(
                RoundedRectangle(cornerRadius: QB.Radius.button, style: .continuous)
                    .strokeBorder(borderColor, lineWidth: style == .ghost ? 1.5 : 0)
            )
        }
        .buttonStyle(.plain)
        .scaleEffect(isPressed ? 0.96 : (isHovered && style == .primary ? 1.02 : 1.0))
        .animation(QB.Motion.bouncy, value: isPressed)
        .animation(QB.Motion.snappy, value: isHovered)
        .onHover { over in isHovered = over }
    }

    private var fgColor: Color {
        switch style {
        case .primary:     return .white
        case .secondary:   return QB.Colors.accent
        case .ghost:       return QB.Colors.textPrimary
        case .destructive: return .white
        }
    }

    private var bgColor: Color {
        let hover = isHovered
        switch style {
        case .primary:     return hover ? QB.Colors.accentHover : QB.Colors.accent
        case .secondary:   return hover ? QB.Colors.accentSubtle : QB.Colors.accentSubtle.opacity(0.6)
        case .ghost:       return hover ? QB.Colors.surface : .clear
        case .destructive: return hover ? QB.Colors.error.opacity(0.85) : QB.Colors.error
        }
    }

    private var borderColor: Color {
        switch style {
        case .ghost: return QB.Colors.border
        default:     return .clear
        }
    }
}
