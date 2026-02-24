import SwiftUI

// MARK: - FormulaSheetPanel

/// Slide-over panel displaying the formula sheet for a given class.
struct FormulaSheetPanel: View {
    @EnvironmentObject var appState: AppState
    @Binding var isPresented: Bool
    let classId: Int64?

    @State private var content: String = ""
    @State private var appeared = false

    var body: some View {
        HStack(spacing: 0) {
            Spacer()
            panelContent
                .frame(width: 340)
                .background(QB.Colors.surface)
                .clipShape(RoundedRectangle(cornerRadius: QB.Radius.card, style: .continuous))
                .shadow(color: .black.opacity(0.15), radius: 16, x: -4, y: 0)
                .offset(x: appeared ? 0 : 360)
                .animation(QB.Motion.spring, value: appeared)
                .padding(QB.Spacing.md)
        }
        .background(
            Color.black.opacity(appeared ? 0.2 : 0)
                .ignoresSafeArea()
                .onTapGesture { close() }
                .animation(QB.Motion.fade, value: appeared)
        )
        .onAppear {
            loadSheet()
            withAnimation(QB.Motion.spring) { appeared = true }
        }
    }

    private var panelContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header
            HStack {
                Image(systemName: "function")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(QB.Colors.accent)
                Text("Formula Sheet")
                    .font(QB.Typography.headline)
                    .foregroundColor(QB.Colors.textPrimary)
                Spacer()
                Button { close() } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 16))
                        .foregroundColor(QB.Colors.textTertiary)
                }
                .buttonStyle(.plain)
            }
            .padding(QB.Spacing.lg)

            Divider().background(QB.Colors.border)

            // Content
            ScrollView(showsIndicators: false) {
                if content.isEmpty {
                    VStack(spacing: QB.Spacing.md) {
                        Image(systemName: "doc.text.magnifyingglass")
                            .font(.system(size: 28))
                            .foregroundColor(QB.Colors.textTertiary)
                        Text("No formula sheet for this class.")
                            .font(QB.Typography.body)
                            .foregroundColor(QB.Colors.textSecondary)
                        Text("Add one in Settings → Formula Sheets.")
                            .font(QB.Typography.caption)
                            .foregroundColor(QB.Colors.textTertiary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, QB.Spacing.xxxl)
                } else {
                    RichContentView(content: content)
                        .font(QB.Typography.body)
                        .foregroundColor(QB.Colors.textPrimary)
                        .lineSpacing(3)
                        .padding(QB.Spacing.lg)
                }
            }
        }
    }

    private func loadSheet() {
        guard let classId = classId else { return }
        if let sheet = try? appState.formulaSheetRepo?.fetch(classId: classId) {
            content = sheet.content
        }
    }

    private func close() {
        withAnimation(QB.Motion.spring) { appeared = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { isPresented = false }
    }
}
