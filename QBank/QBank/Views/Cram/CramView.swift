import SwiftUI

/// Cram entry view — warm academic redesign.
struct CramView: View {
    @EnvironmentObject var appState: AppState
    @State private var selectedKind: QuestionKind = .memory
    @State private var theoryCount   = 0
    @State private var practiceCount = 0
    @State private var showSession   = false
    @State private var appeared      = false

    @State private var decks_unused: [Deck]  = []  // kept so layout doesn't shift
    @State private var classes: [CourseClass]       = []
    @State private var selectedClassId: Int64?      = nil
    @State private var chaptersForClass: [Deck]     = []
    @State private var selectedDeckId: Int64?       = nil  // nil = All chapters

    private var activeCount: Int { selectedKind == .memory ? theoryCount : practiceCount }

    var body: some View {
        ZStack {
            QB.Colors.background.ignoresSafeArea()
            VStack(spacing: QB.Spacing.xxxl) {
                Spacer()
                heroIcon
                titleBlock
                deckChipRow
                kindPicker
                ctaBlock
                Spacer()
            }
            .frame(maxWidth: 520)
            .padding(.horizontal, QB.Spacing.xxxl)
        }
        .sheet(isPresented: $showSession) {
            CramSessionView(kind: selectedKind, deckId: selectedDeckId, classId: selectedClassId)
                .environmentObject(appState)
                .frame(minWidth: 700, minHeight: 520)
        }
        .task { await loadAll() }
        .onChange(of: showSession) { _, isShowing in
            if !isShowing { Task { await loadAll() } }
        }
        .onChange(of: selectedDeckId)  { _, _ in Task { await loadCounts() } }
        .onChange(of: selectedClassId) { _, _ in Task { await loadCounts() } }
        .onAppear {
            withAnimation(QB.Motion.spring.delay(0.05)) { appeared = true }
        }
    }

    // MARK: - Sub-views

    private var heroIcon: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(
                    colors: [QB.Colors.accent.opacity(0.18), QB.Colors.accent.opacity(0.04)],
                    center: .center, startRadius: 0, endRadius: 56))
                .frame(width: 112, height: 112)
            Image(systemName: "bolt.fill")
                .font(.system(size: 44, weight: .medium))
                .foregroundStyle(LinearGradient(
                    colors: [QB.Colors.accent, QB.Colors.accentDark],
                    startPoint: .topLeading, endPoint: .bottomTrailing))
        }
        .scaleEffect(appeared ? 1 : 0.7)
        .opacity(appeared ? 1 : 0)
    }

    private var titleBlock: some View {
        VStack(spacing: QB.Spacing.sm) {
            Text("Cram Mode")
                .font(QB.Typography.display)
                .foregroundColor(QB.Colors.textPrimary)
            Text("Practice without affecting your SRS schedule")
                .font(QB.Typography.body)
                .foregroundColor(QB.Colors.textSecondary)
                .multilineTextAlignment(.center)
        }
        .opacity(appeared ? 1 : 0)
        .offset(y: appeared ? 0 : 12)
    }

    // MARK: - Class + Chapter chips

    @ViewBuilder
    private var deckChipRow: some View {
        if !classes.isEmpty {
            VStack(alignment: .leading, spacing: QB.Spacing.sm) {
                // Row 1: class chips
                FlowLayout(spacing: QB.Spacing.sm) {
                    deckChip(id: nil, name: "All Classes")
                    ForEach(classes) { cls in
                        if let id = cls.id { classChip(id: id, name: cls.name) }
                    }
                }
                // Row 2: chapters within selected class
                if selectedClassId != nil, !chaptersForClass.isEmpty {
                    FlowLayout(spacing: QB.Spacing.sm) {
                        chapterChip(id: nil, name: "All Chapters")
                        ForEach(chaptersForClass) { deck in
                            if let id = deck.id { chapterChip(id: id, name: deck.name) }
                        }
                    }
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .opacity(appeared ? 1 : 0)
            .offset(y: appeared ? 0 : 8)
        }
    }

    private func deckChip(id: Int64?, name: String) -> some View {
        let isSelected = selectedClassId == id
        return Button {
            withAnimation(QB.Motion.snappy) {
                selectedClassId = id
                selectedDeckId  = nil
                if let id = id {
                    chaptersForClass = (try? appState.deckRepo?.fetchAll(classId: id)) ?? []
                } else {
                    chaptersForClass = []
                }
            }
        } label: {
            Text(name)
                .font(QB.Typography.caption.weight(.semibold))
                .padding(.horizontal, QB.Spacing.md)
                .padding(.vertical, QB.Spacing.sm)
                .background(
                    Capsule()
                        .fill(isSelected ? QB.Colors.accent : QB.Colors.surface)
                        .overlay(Capsule().strokeBorder(
                            isSelected ? Color.clear : QB.Colors.border, lineWidth: 1))
                )
                .foregroundColor(isSelected ? .white : QB.Colors.textSecondary)
        }
        .buttonStyle(.plain)
    }

    private func classChip(id: Int64, name: String) -> some View {
        deckChip(id: id, name: name)
    }

    private func chapterChip(id: Int64?, name: String) -> some View {
        let isSelected = selectedDeckId == id
        return Button {
            withAnimation(QB.Motion.snappy) { selectedDeckId = id }
        } label: {
            Text(name)
                .font(QB.Typography.caption)
                .padding(.horizontal, QB.Spacing.md)
                .padding(.vertical, QB.Spacing.sm)
                .background(
                    Capsule()
                        .fill(isSelected ? QB.Colors.accentDark : QB.Colors.background)
                        .overlay(Capsule().strokeBorder(
                            isSelected ? Color.clear : QB.Colors.border.opacity(0.7), lineWidth: 1))
                )
                .foregroundColor(isSelected ? .white : QB.Colors.textTertiary)
        }
        .buttonStyle(.plain)
    }

    private var kindPicker: some View {
        HStack(spacing: QB.Spacing.sm) {
            kindPill(kind: .memory,   label: "Theory",   icon: "brain.head.profile", count: theoryCount)
            kindPill(kind: .practice, label: "Practice", icon: "pencil.and.ruler",   count: practiceCount)
        }
        .padding(QB.Spacing.xs)
        .background(
            RoundedRectangle(cornerRadius: QB.Radius.card, style: .continuous)
                .fill(QB.Colors.surface)
                .overlay(RoundedRectangle(cornerRadius: QB.Radius.card, style: .continuous)
                    .strokeBorder(QB.Colors.border, lineWidth: 1))
        )
        .opacity(appeared ? 1 : 0)
        .offset(y: appeared ? 0 : 10)
    }

    @ViewBuilder
    private var ctaBlock: some View {
        if activeCount > 0 {
            VStack(spacing: QB.Spacing.md) {
                Text("\(activeCount) questions ready")
                    .font(QB.Typography.caption)
                    .foregroundColor(QB.Colors.textSecondary)
                    .contentTransition(.numericText())
                QBButton(title: "Start Cram", icon: "bolt.fill") {
                    showSession = true
                }
            }
            .transition(.opacity.combined(with: .move(edge: .bottom)))
        } else {
            EmptyStateView(
                icon: "doc.text.magnifyingglass",
                title: "No Questions",
                subtitle: "No \(selectedKind.displayName.lowercased()) questions available."
            )
            .frame(height: 120)
            .transition(.opacity)
        }
    }

    // MARK: - Kind pill

    @ViewBuilder
    private func kindPill(kind: QuestionKind, label: String, icon: String, count: Int) -> some View {
        let isSelected = selectedKind == kind
        Button {
            withAnimation(QB.Motion.snappy) { selectedKind = kind }
        } label: {
            HStack(spacing: QB.Spacing.sm) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .medium))
                VStack(alignment: .leading, spacing: 1) {
                    Text(label)
                        .font(QB.Typography.caption.weight(.semibold))
                    Text("\(count) questions")
                        .font(QB.Typography.smallCap)
                        .opacity(0.75)
                }
            }
            .padding(.horizontal, QB.Spacing.lg)
            .padding(.vertical, QB.Spacing.md)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: QB.Radius.button + 2, style: .continuous)
                    .fill(isSelected ? QB.Colors.accent : Color.clear)
                    .animation(QB.Motion.snappy, value: isSelected)
            )
            .foregroundColor(isSelected ? .white : QB.Colors.textSecondary)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Data

    private func loadAll() async {
        classes = (try? appState.classRepo?.fetchAll()) ?? []
        await loadCounts()
    }

    private func loadCounts() async {
        if let deckId = selectedDeckId {
            theoryCount   = (try? appState.cramRepo?.questionCount(kind: .memory,   deckId: deckId)) ?? 0
            practiceCount = (try? appState.cramRepo?.questionCount(kind: .practice, deckId: deckId)) ?? 0
        } else if let classId = selectedClassId {
            theoryCount   = (try? appState.cramRepo?.questionCount(kind: .memory,   classId: classId)) ?? 0
            practiceCount = (try? appState.cramRepo?.questionCount(kind: .practice, classId: classId)) ?? 0
        } else {
            theoryCount   = (try? appState.cramRepo?.questionCount(kind: .memory))   ?? 0
            practiceCount = (try? appState.cramRepo?.questionCount(kind: .practice)) ?? 0
        }
    }
}
