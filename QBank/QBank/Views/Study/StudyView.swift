import SwiftUI

// MARK: - StudyView

/// Study entry hero: shows due count and launches a session.
struct StudyView: View {
    @EnvironmentObject var appState: AppState
    @State private var showSession   = false
    @State private var nextDueDate: String?
    @State private var appeared      = false

    @State private var classes: [CourseClass]       = []
    @State private var classDueCounts: [Int64: Int] = [:]
    @State private var selectedClassId: Int64?      = nil

    @State private var chaptersForClass: [Deck]      = []
    @State private var chapterDueCounts: [Int64: Int] = [:]
    @State private var selectedDeckId: Int64?         = nil

    private var filteredDueCount: Int {
        if let id = selectedDeckId  { return chapterDueCounts[id]   ?? 0 }
        if let id = selectedClassId { return classDueCounts[id]     ?? 0 }
        return appState.dueCardCount
    }

    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            heroContent
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(QB.Colors.background)
        .sheet(isPresented: $showSession) {
            StudySessionView(deckId: selectedDeckId, classId: selectedClassId)
                .environmentObject(appState)
                .frame(minWidth: 760, minHeight: 540)
        }
        .task { await loadData() }
        .onChange(of: showSession) { _, isShowing in
            if !isShowing { Task { await loadData() } }
        }
    }

    // MARK: - Hero Content

    private var heroContent: some View {
        VStack(spacing: QB.Spacing.xxl) {
            // Icon
            ZStack {
                Circle()
                    .fill(RadialGradient(
                        colors: [QB.Colors.accentSubtle, QB.Colors.background],
                        center: .center, startRadius: 10, endRadius: 60))
                    .frame(width: 120, height: 120)
                Image(systemName: "brain.head.profile")
                    .font(.system(size: 52, weight: .light))
                    .foregroundStyle(LinearGradient(
                        colors: [QB.Colors.accent, QB.Colors.accentDark],
                        startPoint: .topLeading, endPoint: .bottomTrailing))
            }
            .scaleEffect(appeared ? 1 : 0.6)
            .opacity(appeared ? 1 : 0)
            .animation(QB.Motion.bouncy.delay(0.05), value: appeared)

            // Title + count
            VStack(spacing: QB.Spacing.sm) {
                Text("Study Session")
                    .font(QB.Typography.title)
                    .foregroundColor(QB.Colors.textPrimary)

                if filteredDueCount > 0 {
                    Text("\(filteredDueCount) card\(filteredDueCount == 1 ? "" : "s") waiting for review")
                        .font(QB.Typography.body)
                        .foregroundColor(QB.Colors.textSecondary)
                        .contentTransition(.numericText())
                } else {
                    Text("All caught up!")
                        .font(QB.Typography.body)
                        .foregroundColor(QB.Colors.success)
                    if let next = nextDueDate, selectedDeckId == nil {
                        Text("Next review: \(next)")
                            .font(QB.Typography.caption)
                            .foregroundColor(QB.Colors.textTertiary)
                    }
                }
            }
            .opacity(appeared ? 1 : 0)
            .offset(y: appeared ? 0 : 10)
            .animation(QB.Motion.spring.delay(0.12), value: appeared)

            // Class/Chapter filter chips
            if !classes.isEmpty {
                deckChipRow
                    .opacity(appeared ? 1 : 0)
                    .offset(y: appeared ? 0 : 8)
                    .animation(QB.Motion.spring.delay(0.16), value: appeared)
            }

            // CTA
            ctaSection
                .opacity(appeared ? 1 : 0)
                .offset(y: appeared ? 0 : 10)
                .animation(QB.Motion.spring.delay(0.20), value: appeared)
        }
        .padding(QB.Spacing.xxl)
        .frame(maxWidth: 480)
    }

    // MARK: - Class + Chapter chips

    @ViewBuilder
    private var deckChipRow: some View {
        VStack(alignment: .leading, spacing: QB.Spacing.sm) {
            // Row 1: class chips
            FlowLayout(spacing: QB.Spacing.sm) {
                classChip(id: nil, name: "All Classes", count: appState.dueCardCount)
                ForEach(classes) { cls in
                    if let id = cls.id {
                        classChip(id: id, name: cls.name, count: classDueCounts[id] ?? 0)
                    }
                }
            }
            // Row 2: chapter chips for the selected class
            if let _ = selectedClassId, !chaptersForClass.isEmpty {
                FlowLayout(spacing: QB.Spacing.sm) {
                    chapterChip(id: nil, name: "All Chapters")
                    ForEach(chaptersForClass) { deck in
                        if let id = deck.id {
                            chapterChip(id: id, name: deck.name, count: chapterDueCounts[id] ?? 0)
                        }
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    private func classChip(id: Int64?, name: String, count: Int) -> some View {
        let isSelected = selectedClassId == id
        return Button {
            withAnimation(QB.Motion.snappy) {
                selectedClassId = id
                selectedDeckId  = nil          // reset chapter when class changes
                loadChapters(classId: id)
            }
        } label: {
            HStack(spacing: QB.Spacing.xs) {
                Text(name).font(QB.Typography.caption.weight(.semibold))
                if count > 0 {
                    Text("\(count)")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .padding(.horizontal, 5).padding(.vertical, 2)
                        .background(Capsule().fill(isSelected ? Color.white.opacity(0.25) : QB.Colors.accentSubtle))
                        .foregroundColor(isSelected ? .white : QB.Colors.accentDark)
                }
            }
            .padding(.horizontal, QB.Spacing.md).padding(.vertical, QB.Spacing.sm)
            .background(
                Capsule()
                    .fill(isSelected ? QB.Colors.accent : QB.Colors.surface)
                    .overlay(Capsule().strokeBorder(isSelected ? Color.clear : QB.Colors.border, lineWidth: 1))
            )
            .foregroundColor(isSelected ? .white : QB.Colors.textSecondary)
        }
        .buttonStyle(.plain)
    }

    private func chapterChip(id: Int64?, name: String, count: Int = 0) -> some View {
        let isSelected = selectedDeckId == id
        return Button {
            withAnimation(QB.Motion.snappy) { selectedDeckId = id }
        } label: {
            HStack(spacing: QB.Spacing.xs) {
                Text(name).font(QB.Typography.caption)
                if count > 0 {
                    Text("\(count)")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .padding(.horizontal, 5).padding(.vertical, 2)
                        .background(Capsule().fill(isSelected ? Color.white.opacity(0.25) : QB.Colors.accentSubtle))
                        .foregroundColor(isSelected ? .white : QB.Colors.accentDark)
                }
            }
            .padding(.horizontal, QB.Spacing.md).padding(.vertical, QB.Spacing.sm)
            .background(
                Capsule()
                    .fill(isSelected ? QB.Colors.accentDark : QB.Colors.background)
                    .overlay(Capsule().strokeBorder(isSelected ? Color.clear : QB.Colors.border.opacity(0.7), lineWidth: 1))
            )
            .foregroundColor(isSelected ? .white : QB.Colors.textTertiary)
        }
        .buttonStyle(.plain)
    }

    // MARK: - CTA

    @ViewBuilder
    private var ctaSection: some View {
        if filteredDueCount > 0 {
            QBButton(title: "Start Session", icon: "play.fill", style: .primary, isFullWidth: false) {
                showSession = true
            }
        } else {
            Text(selectedDeckId != nil || selectedClassId != nil
                 ? "No cards due for the selected class/chapter."
                 : "All caught up!")
                .font(QB.Typography.caption)
                .foregroundColor(QB.Colors.textTertiary)
                .multilineTextAlignment(.center)
        }
    }

    // MARK: - Data

    private func loadData() async {
        appState.refreshDueCount()
        nextDueDate = try? appState.studyRepo?.nextDueDate()
        classes = (try? appState.classRepo?.fetchAll()) ?? []
        for cls in classes {
            if let id = cls.id {
                classDueCounts[id] = (try? appState.studyRepo?.dueCount(classId: id)) ?? 0
            }
        }
        // Reload chapter counts if a class is already selected
        if let classId = selectedClassId {
            loadChapters(classId: classId)
        }
        withAnimation(QB.Motion.spring.delay(0.05)) { appeared = true }
    }

    private func loadChapters(classId: Int64?) {
        guard let classId = classId else {
            chaptersForClass  = []
            chapterDueCounts  = [:]
            return
        }
        chaptersForClass = (try? appState.deckRepo?.fetchAll(classId: classId)) ?? []
        chapterDueCounts = [:]
        for deck in chaptersForClass {
            if let id = deck.id {
                chapterDueCounts[id] = (try? appState.studyRepo?.dueCount(deckId: id)) ?? 0
            }
        }
    }
}
