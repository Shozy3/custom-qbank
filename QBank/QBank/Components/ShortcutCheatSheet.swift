import SwiftUI

// MARK: - ShortcutCheatSheet

/// A modal overlay that displays all keyboard shortcuts grouped by category.
/// Present it by binding `isPresented` – dismisses on background tap, Escape, or `?`.
struct ShortcutCheatSheet: View {
    @Binding var isPresented: Bool

    var body: some View {
        ZStack {
            // Semi-transparent scrim
            Color.black.opacity(0.35)
                .ignoresSafeArea()
                .onTapGesture { dismiss() }

            panel
                .transition(.opacity.combined(with: .scale(scale: 0.94)))
        }
        .onKeyPress(.escape) { dismiss(); return .handled }
        .onKeyPress(characters: CharacterSet(charactersIn: "?")) { _ in dismiss(); return .handled }
        .animation(QB.Motion.snappy, value: isPresented)
    }

    // MARK: - Panel

    private var panel: some View {
        VStack(alignment: .leading, spacing: QB.Spacing.xl) {
            header
            scrollableContent
        }
        .padding(QB.Spacing.xxl)
        .frame(width: 520)
        .background(QB.Colors.surface)
        .clipShape(RoundedRectangle(cornerRadius: QB.Radius.cardLarge, style: .continuous))
        .shadow(color: QB.Colors.shadowDeep, radius: 24, x: 0, y: 8)
        .shadow(color: QB.Colors.shadow, radius: 6, x: 0, y: 2)
    }

    // MARK: - Header

    private var header: some View {
        HStack {
            Image(systemName: "keyboard")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(QB.Colors.accent)

            Text("Keyboard Shortcuts")
                .font(QB.Typography.title)
                .foregroundStyle(QB.Colors.textPrimary)

            Spacer()

            Button { dismiss() } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 18))
                    .foregroundStyle(QB.Colors.textTertiary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close shortcuts")
        }
    }

    // MARK: - Scrollable Content

    private var scrollableContent: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: QB.Spacing.xl) {
                shortcutSection("Navigation", shortcuts: Self.navigationShortcuts)
                shortcutSection("Answer", shortcuts: Self.answerShortcuts)
                shortcutSection("Rating", shortcuts: Self.ratingShortcuts)
                shortcutSection("Actions", shortcuts: Self.actionShortcuts)
            }
        }
        .frame(maxHeight: 420)
    }

    // MARK: - Section

    private func shortcutSection(_ title: String, shortcuts: [(key: String, action: String)]) -> some View {
        VStack(alignment: .leading, spacing: QB.Spacing.sm) {
            Text(title.uppercased())
                .font(QB.Typography.smallCap)
                .foregroundStyle(QB.Colors.textTertiary)
                .tracking(1.2)

            VStack(spacing: QB.Spacing.xs) {
                ForEach(Array(shortcuts.enumerated()), id: \.offset) { _, shortcut in
                    shortcutRow(key: shortcut.key, action: shortcut.action)
                }
            }
        }
    }

    // MARK: - Row

    private func shortcutRow(key: String, action: String) -> some View {
        HStack(spacing: QB.Spacing.md) {
            keyCap(key)
            Text(action)
                .font(QB.Typography.body)
                .foregroundStyle(QB.Colors.textSecondary)
            Spacer()
        }
        .padding(.vertical, QB.Spacing.xs)
        .padding(.horizontal, QB.Spacing.sm)
        .background(QB.Colors.surfaceElevated.opacity(0.5))
        .clipShape(RoundedRectangle(cornerRadius: QB.Radius.small, style: .continuous))
    }

    // MARK: - Key Cap

    private func keyCap(_ label: String) -> some View {
        Text(label)
            .font(.system(size: 12, weight: .semibold, design: .rounded))
            .foregroundStyle(QB.Colors.textPrimary)
            .frame(minWidth: 32, minHeight: 24)
            .padding(.horizontal, QB.Spacing.sm)
            .background(
                RoundedRectangle(cornerRadius: QB.Radius.small, style: .continuous)
                    .fill(QB.Colors.background)
            )
            .overlay(
                RoundedRectangle(cornerRadius: QB.Radius.small, style: .continuous)
                    .strokeBorder(QB.Colors.border, lineWidth: 1)
            )
            .shadow(color: QB.Colors.shadow, radius: 1, x: 0, y: 1)
    }

    // MARK: - Dismiss

    private func dismiss() {
        isPresented = false
    }

    // MARK: - Shortcut Data

    private static let navigationShortcuts: [(key: String, action: String)] = [
        ("Space", "Reveal / Hide answer"),
        ("Esc", "End session"),
        ("?", "Show / hide shortcuts"),
    ]

    private static let answerShortcuts: [(key: String, action: String)] = [
        ("A – E", "Select MCQ option"),
        ("Enter", "Confirm selection"),
    ]

    private static let ratingShortcuts: [(key: String, action: String)] = [
        ("1", "Rate: Again"),
        ("2", "Rate: Hard"),
        ("3", "Rate: Good"),
        ("4", "Rate: Easy"),
    ]

    private static let actionShortcuts: [(key: String, action: String)] = [
        ("F", "Toggle flag"),
        ("O", "Toggle omit"),
        ("E", "Edit question"),
        ("Z", "Undo last rating"),
    ]
}

// MARK: - Preview

#Preview("Shortcut Cheat Sheet") {
    ZStack {
        Color(QB.Colors.background).ignoresSafeArea()
        ShortcutCheatSheet(isPresented: .constant(true))
    }
    .frame(width: 700, height: 600)
}
