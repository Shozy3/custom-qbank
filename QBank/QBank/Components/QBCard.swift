import SwiftUI

// MARK: - QBCard

/// Reusable warm card container. Supports normal, elevated, and inset variants.
struct QBCard<Content: View>: View {
    enum CardStyle { case normal, elevated, inset }

    let style: CardStyle
    let padding: CGFloat
    let content: Content

    init(
        style: CardStyle = .normal,
        padding: CGFloat = QB.Spacing.lg,
        @ViewBuilder content: () -> Content
    ) {
        self.style = style
        self.padding = padding
        self.content = content()
    }

    private var bg: Color {
        switch style {
        case .normal:   return QB.Colors.surface
        case .elevated: return QB.Colors.surfaceElevated
        case .inset:    return QB.Colors.background
        }
    }

    private var shadowRadius: CGFloat { style == .elevated ? 14 : 7 }
    private var shadowY: CGFloat      { style == .elevated ? 5  : 2 }
    private var shadowColor: Color    { QB.Colors.shadow.opacity(style == .elevated ? 1.0 : 0.75) }

    var body: some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: QB.Radius.card, style: .continuous)
                    .fill(bg)
            )
            .overlay(
                RoundedRectangle(cornerRadius: QB.Radius.card, style: .continuous)
                    .strokeBorder(QB.Colors.border, lineWidth: 1)
            )
            .shadow(color: shadowColor, radius: shadowRadius, x: 0, y: shadowY)
    }
}
