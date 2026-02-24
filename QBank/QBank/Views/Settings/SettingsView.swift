import SwiftUI

/// App preferences — warm academic redesign.
struct SettingsView: View {
    @EnvironmentObject var appState: AppState
    @State private var settings = AppSettings()
    @State private var decks: [Deck] = []
    @State private var classes: [CourseClass] = []
    @State private var showSaved = false
    @State private var formulaSheets: [Int64: FormulaSheet] = [:]
    @State private var editingFormulaClassId: Int64? = nil
    @State private var formulaDraft: String = ""

    var body: some View {
        ZStack {
            QB.Colors.background.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: QB.Spacing.xl) {
                    // Page header
                    HStack(spacing: QB.Spacing.md) {
                        ZStack {
                            RoundedRectangle(cornerRadius: QB.Radius.button, style: .continuous)
                                .fill(QB.Colors.accentSubtle)
                                .frame(width: 40, height: 40)
                            Image(systemName: "gearshape.fill")
                                .font(.system(size: 17, weight: .medium))
                                .foregroundColor(QB.Colors.accent)
                        }
                        Text("Settings")
                            .font(QB.Typography.title)
                            .foregroundColor(QB.Colors.textPrimary)
                    }

                    // Saved banner
                    if showSaved {
                        HStack(spacing: QB.Spacing.sm) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundColor(QB.Colors.success)
                            Text("Settings saved!")
                                .font(QB.Typography.body)
                                .foregroundColor(QB.Colors.success)
                        }
                        .padding(QB.Spacing.md)
                        .background(
                            RoundedRectangle(cornerRadius: QB.Radius.small, style: .continuous)
                                .fill(QB.Colors.successSubtle)
                                .overlay(RoundedRectangle(cornerRadius: QB.Radius.small, style: .continuous)
                                    .strokeBorder(QB.Colors.success.opacity(0.3), lineWidth: 1))
                        )
                        .transition(.move(edge: .top).combined(with: .opacity))
                    }

                    // Default Deck
                    QBCard(style: .elevated) {
                        VStack(alignment: .leading, spacing: QB.Spacing.md) {
                            sectionHeader(icon: "tray.fill", title: "Default Deck")
                            Text("New questions will be added to this deck by default.")
                                .font(QB.Typography.caption)
                                .foregroundColor(QB.Colors.textSecondary)

                            Picker("Default Deck", selection: $settings.defaultDeckId) {
                                Text("None").tag(nil as Int64?)
                                ForEach(decks) { deck in
                                    Text(deck.name).tag(deck.id as Int64?)
                                }
                            }
                            .frame(maxWidth: 300)
                        }
                    }

                    // Notifications
                    QBCard(style: .elevated) {
                        VStack(alignment: .leading, spacing: QB.Spacing.md) {
                            sectionHeader(icon: "bell.badge.fill", title: "Study Reminders")

                            Toggle("Daily study reminder", isOn: $settings.dailyReminderEnabled)
                                .tint(QB.Colors.accent)

                            if settings.dailyReminderEnabled {
                                HStack(spacing: QB.Spacing.sm) {
                                    Text("Reminder time:")
                                        .font(QB.Typography.body)
                                        .foregroundColor(QB.Colors.textSecondary)
                                    Picker("Hour", selection: $settings.reminderHour) {
                                        ForEach(0..<24, id: \.self) { h in
                                            Text(String(format: "%02d", h)).tag(h)
                                        }
                                    }
                                    .frame(width: 70)
                                    Text(":").foregroundColor(QB.Colors.textSecondary)
                                    Picker("Minute", selection: $settings.reminderMinute) {
                                        ForEach([0, 15, 30, 45], id: \.self) { m in
                                            Text(String(format: "%02d", m)).tag(m)
                                        }
                                    }
                                    .frame(width: 70)
                                }
                                .transition(.opacity.combined(with: .move(edge: .top)))
                            }
                        }
                        .animation(QB.Motion.spring, value: settings.dailyReminderEnabled)
                    }

                    // Formula Sheets
                    QBCard(style: .elevated) {
                        VStack(alignment: .leading, spacing: QB.Spacing.md) {
                            sectionHeader(icon: "function", title: "Formula Sheets")
                            Text("Create per-class reference sheets. Supports LaTeX and Markdown.")
                                .font(QB.Typography.caption)
                                .foregroundColor(QB.Colors.textSecondary)

                            if classes.isEmpty {
                                Text("No classes yet — import questions to create classes.")
                                    .font(QB.Typography.caption)
                                    .foregroundColor(QB.Colors.textTertiary)
                            } else {
                                ForEach(classes) { cls in
                                    VStack(alignment: .leading, spacing: QB.Spacing.sm) {
                                        HStack {
                                            Text(cls.name)
                                                .font(QB.Typography.caption.weight(.medium))
                                                .foregroundColor(QB.Colors.textPrimary)
                                            Spacer()
                                            let hasSheet = cls.id.map { formulaSheets[$0] != nil && !(formulaSheets[$0]?.content.isEmpty ?? true) } ?? false
                                            Circle()
                                                .fill(hasSheet ? QB.Colors.success : QB.Colors.border.opacity(0.3))
                                                .frame(width: 6, height: 6)
                                            Button(editingFormulaClassId == cls.id ? "Done" : "Edit") {
                                                if editingFormulaClassId == cls.id {
                                                    if let clsId = cls.id { saveFormula(classId: clsId) }
                                                    withAnimation(QB.Motion.snappy) { editingFormulaClassId = nil }
                                                } else {
                                                    formulaDraft = cls.id.flatMap { formulaSheets[$0]?.content } ?? ""
                                                    withAnimation(QB.Motion.snappy) { editingFormulaClassId = cls.id }
                                                }
                                            }
                                            .font(QB.Typography.caption.weight(.medium))
                                            .foregroundColor(QB.Colors.accent)
                                            .buttonStyle(.plain)
                                        }

                                        if editingFormulaClassId == cls.id {
                                            TextEditor(text: $formulaDraft)
                                                .font(.system(size: 13, design: .monospaced))
                                                .foregroundColor(QB.Colors.textPrimary)
                                                .scrollContentBackground(.hidden)
                                                .frame(minHeight: 120, maxHeight: 200)
                                                .padding(QB.Spacing.sm)
                                                .background(
                                                    RoundedRectangle(cornerRadius: QB.Radius.small, style: .continuous)
                                                        .fill(QB.Colors.background)
                                                )
                                                .overlay(
                                                    RoundedRectangle(cornerRadius: QB.Radius.small, style: .continuous)
                                                        .strokeBorder(QB.Colors.border, lineWidth: 1)
                                                )
                                                .transition(.opacity.combined(with: .move(edge: .top)))
                                        }

                                        if cls.id != classes.last?.id {
                                            Divider().background(QB.Colors.border.opacity(0.3))
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // About (amber-tinted)
                    QBCard(style: .elevated) {
                        VStack(alignment: .leading, spacing: QB.Spacing.md) {
                            sectionHeader(icon: "info.circle.fill", title: "About")

                            HStack(spacing: QB.Spacing.md) {
                                // App icon disc
                                ZStack {
                                    RoundedRectangle(cornerRadius: QB.Radius.button, style: .continuous)
                                        .fill(LinearGradient(
                                            colors: [QB.Colors.accent, QB.Colors.accentDark],
                                            startPoint: .topLeading, endPoint: .bottomTrailing))
                                        .frame(width: 44, height: 44)
                                    Text("Q")
                                        .font(.system(size: 22, weight: .bold, design: .rounded))
                                        .foregroundColor(.white)
                                }
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("QBank")
                                        .font(QB.Typography.headline)
                                        .foregroundColor(QB.Colors.textPrimary)
                                    Text("Version 1.0.0")
                                        .font(QB.Typography.caption)
                                        .foregroundColor(QB.Colors.textSecondary)
                                }
                                Spacer()
                            }

                            Text("A flashcard and question-bank application for spaced repetition learning.")
                                .font(QB.Typography.body)
                                .foregroundColor(QB.Colors.textSecondary)

                            Divider().opacity(0.5)

                            HStack(spacing: QB.Spacing.xl) {
                                techBadge(label: "Algorithm", value: "FSRS v4.5")
                                techBadge(label: "Database", value: "GRDB 7")
                                techBadge(label: "Platform", value: "macOS 14+")
                            }
                        }
                    }

                    // Save button
                    HStack {
                        Spacer()
                        QBButton(title: "Save Settings", icon: "checkmark.circle.fill") {
                            withAnimation(QB.Motion.spring) { saveSettings() }
                        }
                        Spacer()
                    }
                    .padding(.bottom, QB.Spacing.xl)
                }
                .padding(QB.Spacing.xl)
                .animation(QB.Motion.spring, value: showSaved)
            }
        }
        .task {
            decks = (try? appState.deckRepo?.fetchAll()) ?? []
            classes = (try? appState.classRepo?.fetchAll()) ?? []
            settings = appState.settingsRepo?.loadSettings() ?? AppSettings()
            loadFormulaSheets()
        }
    }

    // MARK: - Helper views

    private func sectionHeader(icon: String, title: String) -> some View {
        HStack(spacing: QB.Spacing.sm) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(QB.Colors.accent)
            Text(title)
                .font(QB.Typography.headline)
                .foregroundColor(QB.Colors.textPrimary)
        }
    }

    private func techBadge(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(QB.Typography.smallCap)
                .foregroundColor(QB.Colors.textTertiary)
            Text(value)
                .font(QB.Typography.caption.weight(.semibold))
                .foregroundColor(QB.Colors.textSecondary)
        }
    }

    private func saveSettings() {
        do {
            try appState.settingsRepo?.saveSettings(settings)

            if settings.dailyReminderEnabled {
                appState.notificationService.scheduleDailyReminder(
                    hour: settings.reminderHour,
                    minute: settings.reminderMinute
                )
            } else {
                appState.notificationService.cancelDailyReminder()
            }

            showSaved = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                showSaved = false
            }
        } catch {
            print("Failed to save settings: \(error)")
        }
    }

    private func loadFormulaSheets() {
        for cls in classes {
            guard let id = cls.id else { continue }
            if let sheet = try? appState.formulaSheetRepo?.fetch(classId: id) {
                formulaSheets[id] = sheet
            }
        }
    }

    private func saveFormula(classId: Int64) {
        if var sheet = formulaSheets[classId] {
            guard let sheetId = sheet.id else { return }
            sheet.content = formulaDraft
            try? appState.formulaSheetRepo?.update(id: sheetId, content: formulaDraft)
            formulaSheets[classId] = sheet
        } else {
            guard var newSheet = try? appState.formulaSheetRepo?.fetchOrCreate(classId: classId),
                  let sheetId = newSheet.id else { return }
            newSheet.content = formulaDraft
            try? appState.formulaSheetRepo?.update(id: sheetId, content: formulaDraft)
            formulaSheets[classId] = newSheet
        }
    }
}
