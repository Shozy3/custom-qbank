import SwiftUI
import UniformTypeIdentifiers

/// File picker for JSON import; shows result count or error.
struct ImportView: View {
    @EnvironmentObject var appState: AppState
    @State private var showFilePicker = false
    @State private var importResult: ImportResult?
    @State private var isImporting = false

    enum ImportResult {
        case success(count: Int)
        case error(message: String)
    }

    var body: some View {
        ZStack {
            QB.Colors.background.ignoresSafeArea()

            VStack(spacing: QB.Spacing.xxxl) {
                Spacer()

                // Hero icon
                ZStack {
                    Circle()
                        .fill(RadialGradient(
                            colors: [QB.Colors.accent.opacity(0.16), QB.Colors.accent.opacity(0.03)],
                            center: .center, startRadius: 0, endRadius: 56))
                        .frame(width: 112, height: 112)
                    Image(systemName: "square.and.arrow.down.fill")
                        .font(.system(size: 42, weight: .medium))
                        .foregroundStyle(LinearGradient(
                            colors: [QB.Colors.accent, QB.Colors.accentDark],
                            startPoint: .topLeading, endPoint: .bottomTrailing))
                }

                VStack(spacing: QB.Spacing.sm) {
                    Text("Import Questions")
                        .font(QB.Typography.display)
                        .foregroundColor(QB.Colors.textPrimary)
                    Text("Import questions from a JSON file")
                        .font(QB.Typography.body)
                        .foregroundColor(QB.Colors.textSecondary)
                        .multilineTextAlignment(.center)
                }

                // Result banner
                if let result = importResult {
                    resultBanner(result)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }

                // Import button / database not ready
                if !appState.isDatabaseReady {
                    Text("Database not ready. Please restart the app.")
                        .font(QB.Typography.body)
                        .foregroundColor(QB.Colors.error)
                        .padding(QB.Spacing.md)
                        .background(
                            RoundedRectangle(cornerRadius: QB.Radius.small, style: .continuous)
                                .fill(QB.Colors.errorSubtle)
                                .overlay(RoundedRectangle(cornerRadius: QB.Radius.small, style: .continuous)
                                    .strokeBorder(QB.Colors.error.opacity(0.25), lineWidth: 1))
                        )
                } else {
                    // Amber dashed drop-zone card
                    Button { showFilePicker = true } label: {
                        VStack(spacing: QB.Spacing.md) {
                            Image(systemName: isImporting ? "hourglass" : "doc.fill.badge.plus")
                                .font(.system(size: 28, weight: .medium))
                                .foregroundColor(QB.Colors.accent)
                                .symbolEffect(.pulse, isActive: isImporting)

                            Text(isImporting ? "Importing…" : "Choose JSON File")
                                .font(QB.Typography.headline)
                                .foregroundColor(QB.Colors.accent)

                            Text("Click to open file picker")
                                .font(QB.Typography.caption)
                                .foregroundColor(QB.Colors.textTertiary)
                        }
                        .frame(maxWidth: 400)
                        .padding(.vertical, QB.Spacing.xxxl)
                        .background(
                            RoundedRectangle(cornerRadius: QB.Radius.cardLarge, style: .continuous)
                                .fill(QB.Colors.accentSubtle.opacity(0.5))
                                .overlay(
                                    RoundedRectangle(cornerRadius: QB.Radius.cardLarge, style: .continuous)
                                        .strokeBorder(
                                            style: StrokeStyle(lineWidth: 2, dash: [8, 6]))
                                        .foregroundColor(QB.Colors.accent.opacity(0.4))
                                )
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(isImporting)
                }

                // Sample format card
                QBCard(style: .inset) {
                    VStack(alignment: .leading, spacing: QB.Spacing.sm) {
                        HStack(spacing: QB.Spacing.sm) {
                            Image(systemName: "doc.text.fill")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(QB.Colors.accent)
                            Text("Example JSON Format")
                                .font(QB.Typography.headline)
                                .foregroundColor(QB.Colors.textPrimary)
                        }

                        Text("""
                        {
                          "questions": [
                            {
                              "question_text": "What is 2+2?",
                              "correct_answer": "4",
                              "question_type": "short_answer",
                              "kind": "memory",
                              "class_name": "ECE 422",
                              "chapter": "Intro"
                            }
                          ]
                        }
                        """)
                        .font(QB.Typography.mono)
                        .foregroundColor(QB.Colors.textSecondary)
                        .textSelection(.enabled)
                    }
                }
                .frame(maxWidth: 500)

                Spacer()
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, QB.Spacing.xl)
            .animation(QB.Motion.spring, value: importResult != nil)
        }
        .fileImporter(
            isPresented: $showFilePicker,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false
        ) { result in
            handleFileSelection(result)
        }
    }

    private func resultBanner(_ result: ImportResult) -> some View {
        let (icon, text, color, bg): (String, String, Color, Color) = {
            switch result {
            case .success(let count):
                return ("checkmark.circle.fill",
                        "Successfully imported \(count) questions!",
                        QB.Colors.success, QB.Colors.successSubtle)
            case .error(let message):
                return ("exclamationmark.circle.fill",
                        message,
                        QB.Colors.error, QB.Colors.errorSubtle)
            }
        }()

        return HStack(spacing: QB.Spacing.sm) {
            Image(systemName: icon).foregroundColor(color)
            Text(text).font(QB.Typography.body).foregroundColor(color)
        }
        .padding(QB.Spacing.md)
        .background(
            RoundedRectangle(cornerRadius: QB.Radius.small, style: .continuous)
                .fill(bg)
                .overlay(RoundedRectangle(cornerRadius: QB.Radius.small, style: .continuous)
                    .strokeBorder(color.opacity(0.25), lineWidth: 1))
        )
        .frame(maxWidth: 500)
    }

    private func handleFileSelection(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else {
                importResult = .error(message: "No file selected.")
                return
            }
            importFile(url)
        case .failure(let error):
            importResult = .error(message: "File selection failed: \(error.localizedDescription)")
        }
    }

    private func importFile(_ url: URL) {
        isImporting = true
        importResult = nil

        guard url.startAccessingSecurityScopedResource() else {
            importResult = .error(message: "Cannot access file. Permission denied.")
            isImporting = false
            return
        }
        defer { url.stopAccessingSecurityScopedResource() }

        do {
            let data = try Data(contentsOf: url)
            let items = try parseJSON(data)

            if items.isEmpty {
                importResult = .error(message: "File parsed but contains 0 questions.")
                isImporting = false
                return
            }

            guard let questionRepo = appState.questionRepo else {
                importResult = .error(message: "Database not ready. Please restart the app and try again.")
                isImporting = false
                return
            }

            let count = try questionRepo.importQuestions(items)
            importResult = .success(count: count)
            appState.refreshDueCount()
        } catch {
            importResult = .error(message: "Import failed: \(error.localizedDescription)")
        }

        isImporting = false
    }

    private func parseJSON(_ data: Data) throws -> [QuestionImport] {
        let decoder = JSONDecoder()

        // Try as array first
        if let items = try? decoder.decode([QuestionImport].self, from: data) {
            return items
        }

        // Try as wrapper { "questions": [...] }
        if let wrapper = try? decoder.decode(QuestionImportWrapper.self, from: data) {
            return wrapper.questions
        }

        throw NSError(domain: "ImportView", code: 1,
                      userInfo: [NSLocalizedDescriptionKey: "Invalid JSON format. Expected array or { \"questions\": [...] }."])
    }
}
