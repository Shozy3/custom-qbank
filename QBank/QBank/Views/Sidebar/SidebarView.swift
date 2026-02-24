import SwiftUI

// MARK: - SidebarView

/// macOS sidebar with warm academic styling, amber due-card badge.
struct SidebarView: View {
    @EnvironmentObject var appState: AppState
    @Binding var selectedRoute: AppRoute?

    var body: some View {
        List(selection: $selectedRoute) {
            // App branding header
            HStack(spacing: QB.Spacing.sm) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [QB.Colors.accent, QB.Colors.accentDark],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 32, height: 32)
                    Image(systemName: "graduationcap.fill")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(.white)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text("QBank")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(QB.Colors.textPrimary)
                    Text("Study smarter")
                        .font(.system(size: 10, weight: .regular))
                        .foregroundColor(QB.Colors.textTertiary)
                }
            }
            .padding(.vertical, QB.Spacing.xs)
            .listRowInsets(EdgeInsets(top: QB.Spacing.md, leading: QB.Spacing.md, bottom: QB.Spacing.sm, trailing: QB.Spacing.md))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .disabled(true)
            .selectionDisabled()

            Section {
                sidebarItem(.home)
            } header: {
                sectionHeader("Dashboard")
            }

            Section {
                sidebarItem(.study, badge: appState.dueCardCount)
                sidebarItem(.cram)
            } header: {
                sectionHeader("Learn")
            }

            Section {
                sidebarItem(.exam)
                sidebarItem(.examHistory)
            } header: {
                sectionHeader("Exam")
            }

            Section {
                sidebarItem(.addQuestion)
                sidebarItem(.library)
                sidebarItem(.importData)
            } header: {
                sectionHeader("Manage")
            }

            Section {
                sidebarItem(.settings)
            }
        }
        .listStyle(.sidebar)
        .frame(minWidth: 210)
        .background(QB.Colors.sidebar)
        .scrollContentBackground(.hidden)
    }

    // MARK: - Section header

    private func sectionHeader(_ title: String) -> some View {
        Text(title.uppercased())
            .font(.system(size: 9.5, weight: .semibold))
            .foregroundColor(QB.Colors.textTertiary)
            .tracking(1.0)
    }

    // MARK: - Sidebar row

    private func sidebarItem(_ route: AppRoute, badge: Int = 0) -> some View {
        NavigationLink(value: route) {
            HStack(spacing: QB.Spacing.sm) {
                // Icon in a warm tinted circle
                ZStack {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(iconBackground(for: route))
                        .frame(width: 26, height: 26)
                    Image(systemName: route.icon)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(iconForeground(for: route))
                }

                Text(route.rawValue)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(QB.Colors.textPrimary)

                Spacer()

                if badge > 0 {
                    Text("\(badge)")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(QB.Colors.accent))
                }
            }
        }
    }

    // MARK: - Icon theming per route

    private func iconBackground(for route: AppRoute) -> Color {
        switch route {
        case .home:        return QB.Colors.accentSubtle
        case .study:       return QB.Colors.successSubtle
        case .cram:        return QB.Colors.warningSubtle
        case .exam:        return Color(red: 0.88, green: 0.87, blue: 0.97).opacity(0.7)
        case .examHistory: return Color(red: 0.88, green: 0.87, blue: 0.97).opacity(0.7)
        case .addQuestion: return QB.Colors.accentSubtle
        case .library:     return Color(red: 0.88, green: 0.87, blue: 0.97).opacity(0.7)
        case .importData:  return QB.Colors.surface.opacity(0.6)
        case .settings:    return QB.Colors.surface.opacity(0.6)
        }
    }

    private func iconForeground(for route: AppRoute) -> Color {
        switch route {
        case .home:        return QB.Colors.accent
        case .study:       return QB.Colors.success
        case .cram:        return QB.Colors.warning
        case .exam:        return Color(red: 0.38, green: 0.32, blue: 0.78)
        case .examHistory: return Color(red: 0.38, green: 0.32, blue: 0.78)
        case .addQuestion: return QB.Colors.accentDark
        case .library:     return Color(red: 0.38, green: 0.32, blue: 0.78)
        case .importData:  return QB.Colors.textSecondary
        case .settings:    return QB.Colors.textSecondary
        }
    }
}
