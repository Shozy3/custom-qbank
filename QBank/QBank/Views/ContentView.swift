import SwiftUI

// MARK: - AppRoute

/// Sidebar navigation routes.
enum AppRoute: String, Hashable, CaseIterable {
    case home        = "Home"
    case study       = "Study"
    case cram        = "Cram"
    case exam        = "New Exam"
    case examHistory = "Exam History"
    case addQuestion = "Add Question"
    case library     = "Library"
    case importData  = "Import"
    case settings    = "Settings"

    var icon: String {
        switch self {
        case .home:        return "house.fill"
        case .study:       return "brain.head.profile"
        case .cram:        return "bolt.fill"
        case .exam:        return "doc.text.fill"
        case .examHistory: return "clock.fill"
        case .addQuestion: return "plus.circle.fill"
        case .library:     return "books.vertical.fill"
        case .importData:  return "square.and.arrow.down.fill"
        case .settings:    return "gearshape.fill"
        }
    }
}

// MARK: - ContentView

/// Root view: warm NavigationSplitView.
struct ContentView: View {
    @EnvironmentObject var appState: AppState
    @State private var selectedRoute: AppRoute? = .home

    var body: some View {
        if !appState.isDatabaseReady {
            databaseErrorView
        } else {
            NavigationSplitView {
                SidebarView(selectedRoute: $selectedRoute)
            } detail: {
                detailView
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(QB.Colors.background)
            }
            .task { appState.refreshDueCount() }
        }
    }

    @ViewBuilder
    private var detailView: some View {
        switch selectedRoute {
        case .home, nil:    HomeView()
        case .study:        StudyView()
        case .cram:         CramView()
        case .exam:         ExamBuilderView()
        case .examHistory:  ExamHistoryView()
        case .addQuestion:  AddQuestionView()
        case .library:      DeckManagerView()
        case .importData:   ImportView()
        case .settings:     SettingsView()
        }
    }

    private var databaseErrorView: some View {
        VStack(spacing: QB.Spacing.xl) {
            ZStack {
                Circle().fill(QB.Colors.errorSubtle).frame(width: 88, height: 88)
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 36))
                    .foregroundColor(QB.Colors.error)
            }
            VStack(spacing: QB.Spacing.sm) {
                Text("Database not ready")
                    .font(QB.Typography.title)
                    .foregroundColor(QB.Colors.textPrimary)
                Text("Please restart the app and try again.")
                    .font(QB.Typography.body)
                    .foregroundColor(QB.Colors.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(QB.Colors.background)
    }
}
