import SwiftUI

// MARK: - TagChip

/// Amber-tinted pill tag with optional animated remove button.
struct TagChip: View {
    let name: String
    var onRemove: (() -> Void)? = nil

    @State private var isHovered = false

    var body: some View {
        HStack(spacing: QB.Spacing.xs) {
            Text(name)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(QB.Colors.accentDark)

            if let onRemove {
                Button(action: onRemove) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundColor(QB.Colors.accent.opacity(isHovered ? 0.9 : 0.55))
                }
                .buttonStyle(.plain)
                .onHover { isHovered = $0 }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            Capsule(style: .continuous)
                .fill(QB.Colors.accentSubtle)
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(QB.Colors.accent.opacity(0.28), lineWidth: 1)
        )
    }
}
