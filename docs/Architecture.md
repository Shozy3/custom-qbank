# QBank — Application Architecture

## Overview

QBank is a native **macOS 14.0+** study-tool application written in **Swift 5.9** with **SwiftUI**. It implements spaced-repetition study (FSRS-4.5), cram sessions, timed exams, deck/class management, and per-class formula sheets. The project is scaffolded with **XcodeGen** (`project.yml`) and uses two Swift Package dependencies:

| Dependency | Purpose |
|---|---|
| [GRDB.swift](https://github.com/groue/GRDB.swift) v7 | SQLite persistence via `DatabaseQueue` |
| [LaTeXSwiftUI](https://github.com/colinc86/LaTeXSwiftUI) | LaTeX rendering in formula sheets and question cards |

The app is sandboxed (`com.apple.security.app-sandbox`), persisting its database and images inside `~/Library/Application Support/QBank/`.

---

## High-Level Layer Diagram

```
┌──────────────────────────────────────────────────────┐
│                    SwiftUI Views                     │
│  ContentView → SidebarView + [Route Detail Views]   │
│         Reusable Components / Design System          │
└────────────────────┬─────────────────────────────────┘
                     │  @EnvironmentObject
┌────────────────────▼─────────────────────────────────┐
│                    AppState                          │
│   (@MainActor ObservableObject — single source of   │
│    truth; owns all repos, services, @Published UI)  │
└──────┬──────────────────────────┬────────────────────┘
       │                          │
┌──────▼──────────┐    ┌──────────▼──────────────────┐
│   Repositories  │    │         Services             │
│  (struct, GRDB) │    │  FSRSService (pure)          │
│                 │    │  ImageStorageService         │
│  9 repos        │    │  NotificationService         │
└──────┬──────────┘    └─────────────────────────────-┘
       │
┌──────▼──────────┐
│   AppDatabase   │
│   (GRDB SQLite) │
│  4 migrations   │
└─────────────────┘
```

---

## Entry Point

### `QBankApp.swift`
The `@main` app struct. Creates a single `AppState` instance as a `@StateObject`, injects it via `.environmentObject`, and configures the `WindowGroup` minimum size (960×640, default 1100×750).

---

## AppState

**File:** `QBank/AppState.swift`  
**Type:** `@MainActor final class AppState: ObservableObject`

The central hub. Instantiated once at app startup; accessed everywhere as `@EnvironmentObject var appState: AppState`.

| Property | Type | Description |
|---|---|---|
| `database` | `AppDatabase?` | Underlying GRDB database instance |
| `isDatabaseReady` | `Bool` | Guards the UI if DB init fails |
| `deckRepo` | `DeckRepository?` | Chapter deck CRUD |
| `questionRepo` | `QuestionRepository?` | Question CRUD + card creation |
| `studyRepo` | `StudyRepository?` | SRS due-card fetching & review saving |
| `cramRepo` | `CramRepository?` | Cram session (unscheduled practice) |
| `examRepo` | `ExamRepository?` | Exam session creation & scoring |
| `analyticsRepo` | `AnalyticsRepository?` | Dashboard aggregations |
| `classRepo` | `ClassRepository?` | Course-class CRUD |
| `formulaSheetRepo` | `FormulaSheetRepository?` | Per-class LaTeX formula sheets |
| `settingsRepo` | `SettingsRepository?` | Key-value settings store |
| `fsrsService` | `FSRSService` | Pure FSRS-4.5 scheduling |
| `imageStorageService` | `ImageStorageService` | Disk-based question images |
| `notificationService` | `NotificationService` | Daily reminder |
| `dueCardCount` | `@Published Int` | Badge count on Study route |
| `errorMessage` | `@Published String?` | Surface DB errors to UI |

All repositories are optional because database initialization can fail (disk full, permission denied, etc.). A secondary `init(database:)` is available for unit tests.

---

## Database Layer

### `AppDatabase.swift`

Wraps a GRDB `DatabaseWriter` (a `DatabaseQueue` on disk). Runs a `DatabaseMigrator` with four sequential migrations.

**Storage path:** `~/Library/Application Support/QBank/qbank.sqlite`  
**Test mode:** `makeEmpty()` returns an in-memory `DatabaseQueue`.

#### Schema Migrations

| Migration | Tables Added / Changed |
|---|---|
| **v1** | `decks`, `questions`, `cards`, `tags`, `question_tags`, `review_logs`, `practice_logs`, `settings` |
| **v2** | `classes`; `decks` refactored to `(class_id FK, name, UNIQUE(class_id, name))`; existing decks migrated |
| **v3** | `is_flagged`, `is_omitted`, `notes`, `image_id` columns on `questions`; `exam_sessions`, `exam_answers`, `formula_sheets` |
| **v4** | Unique index `exam_answers(exam_session_id, question_id)` to prevent duplicate submissions |

> In `DEBUG` builds `eraseDatabaseOnSchemaChange = true` allows schema iteration without manual migration.

#### Full Schema

```
classes          id, name, created_at
decks            id, class_id→classes, name, created_at  UNIQUE(class_id, name)
questions        id, deck_id→decks, question_text, question_type, options, correct_answer,
                 explanation, created_at, extra, source, kind, estimated_minutes,
                 is_flagged, is_omitted, notes, image_id
cards            id, question_id→questions UNIQUE, due_at, state, stability, difficulty,
                 elapsed_days, scheduled_days, learning_steps, reps, lapses,
                 last_review, created_at, updated_at
tags             id, name UNIQUE, created_at
question_tags    question_id→questions, tag_id→tags  PK(question_id, tag_id)
review_logs      id, card_id→cards, reviewed_at, outcome, next_due_at
practice_logs    id, question_id→questions, practiced_at
exam_sessions    id, title, created_at, time_limit_seconds, time_used_seconds,
                 total_questions, correct_count, class_id→classes, filter_config
exam_answers     id, exam_session_id→exam_sessions, question_id→questions,
                 selected_answer, is_correct, is_flagged, time_spent_seconds
formula_sheets   id, class_id→classes UNIQUE, content, updated_at
settings         key PK, value
```

---

## Models

All models conform to `Codable`, `Identifiable`, `Equatable`, and GRDB's `FetchableRecord + MutablePersistableRecord`. Column mapping is done via explicit `CodingKeys` matching snake_case DB columns.

| Model | Key Fields | Notes |
|---|---|---|
| `CourseClass` | `id`, `name` | Top-level container (e.g. "ECE 422") |
| `Deck` | `id`, `classId`, `name` | Chapter within a class |
| `Question` | `id`, `deckId`, `questionText`, `questionType`, `options`, `correctAnswer`, `kind`, … | `QuestionType`: multipleChoice, shortAnswer, cloze, numeric, multiStep. `QuestionKind`: memory (Theory) or practice |
| `Card` | `id`, `questionId`, `dueAt`, `state`, `stability`, `difficulty`, `reps`, `lapses`, … | One-to-one with `Question`; holds all FSRS-4.5 scheduling state. `CardState`: new → learning → review ↔ relearning |
| `Tag` | `id`, `name` | Many-to-many with `Question` via `question_tags` |
| `ReviewLog` | `id`, `cardId`, `reviewedAt`, `outcome`, `nextDueAt` | Immutable audit trail for every SRS review |
| `PracticeLog` | `id`, `questionId`, `practicedAt` | Cram session activity log |
| `ExamSession` | `id`, `title`, `timeLimitSeconds`, `correctCount`, `filterConfig` | Computed: `scorePercent`, `isPassed` (≥60%) |
| `ExamAnswer` | `id`, `examSessionId`, `questionId`, `selectedAnswer`, `isCorrect`, `timeSpentSeconds` | One per question per exam |
| `FormulaSheet` | `id`, `classId`, `content` | LaTeX/Markdown content, one per class |
| `AppSettings` | `defaultDeckId`, `dailyReminderEnabled`, `reminderHour/Minute` | Stored as JSON in `settings` key-value table |

---

## Repositories

All repositories are **value types** (`struct`) that hold a reference to `AppDatabase` and execute raw SQL or GRDB query builders. They perform no UI work.

| Repository | Responsibilities |
|---|---|
| `ClassRepository` | CRUD for `CourseClass` |
| `DeckRepository` | CRUD for `Deck`; list decks by class |
| `QuestionRepository` | CRUD for `Question`; auto-creates companion `Card` on insert; tag management |
| `StudyRepository` | Fetch due `StudyCard` (card + question join); save review + `ReviewLog`; `dueCount()` scoped globally or by deck |
| `CramRepository` | Fetch questions for cram (by class/deck/tag filters); log `PracticeLog` entries |
| `ExamRepository` | Create/finish `ExamSession`; save `ExamAnswer` rows; fetch history with filter |
| `AnalyticsRepository` | Aggregation queries: `DeckHealth`, `TagPerformance`, `ClassPerformance`, `DailyScore`, `DailyReviewCount`, `TagAvgTime` |
| `FormulaSheetRepository` | Upsert and fetch `FormulaSheet` by class |
| `SettingsRepository` | Load/save `AppSettings` as JSON in the key-value `settings` table |

**`StudyCard`** — a lightweight join struct `{ card: Card, question: Question }` used as the unit of work in study sessions.

---

## Services

### `FSRSService`
**Type:** `struct` (stateless, pure)

Implements the **FSRS-4.5** spaced-repetition algorithm. Given a `Card` and a `FSRSRating` (Again / Hard / Good / Easy), returns a new `Card` with updated scheduling fields. No database access — all I/O is the caller's responsibility.

- Parameters: 17 default weights (`w[0]..w[16]`), `requestedRetention = 0.9`
- Learning steps: [1 min, 10 min]; re-learning steps: [10 min]
- State machine: `new → learning → review ↔ relearning`
- `previewAll(card:)` returns all four outcomes for UI scheduling previews

### `ImageStorageService`
**Type:** `struct`

Saves, loads, and deletes question images as flat files under `~/Library/Application Support/QBank/images/`. Returns a UUID-based filename that is stored in `questions.image_id`.

### `NotificationService`
**Type:** `final class` (singleton `shared`)

Uses `UNUserNotificationCenter` to schedule a repeating daily calendar-trigger notification ("Time to Study!"). Configured from `AppSettings.reminderHour/Minute`.

---

## Navigation & Views

Navigation is a SwiftUI **`NavigationSplitView`** with a fixed sidebar and a detail pane. The currently selected `AppRoute` drives which detail view is shown.

### `AppRoute` (enum)

```
home · study · cram · exam · examHistory · addQuestion · library · importData · settings
```

### View Hierarchy

```
QBankApp
└── ContentView  (NavigationSplitView)
    ├── SidebarView  (lists AppRoute items + due count badge)
    └── Detail Pane
        ├── HomeView
        │    ├── ClassHealthView  (per-deck health bars)
        │    └── StudyHeatmapView (review activity calendar)
        ├── StudyView → StudySessionView  (FSRS card flip + rating)
        ├── CramView  → CramSessionView   (rapid unscheduled practice)
        ├── ExamBuilderView → ExamSessionView → ExamResultsView
        ├── ExamHistoryView
        ├── AddQuestionView
        ├── EditQuestionView   (presented as sheet from library/study)
        ├── DeckManagerView    (class + chapter CRUD)
        ├── ImportView         (JSON bulk import)
        └── SettingsView
```

---

## Reusable Components

Located in `QBank/Components/`:

| Component | Description |
|---|---|
| `QBCard` | Styled rounded-rect surface container |
| `QBButton` | Design-system button (primary / secondary / ghost) |
| `TagChip` | Pill tag label with accent colours |
| `HealthBar` | Horizontal progress bar with colour thresholds |
| `RatingButton` | FSRS rating pill (Again / Hard / Good / Easy) |
| `QuestionCardView` | Full question card: stem, options, explanation reveal |
| `RichContentView` | Renders mixed Markdown + LaTeX question text |
| `RichTextEditor` | Multi-line text editor with LaTeX preview toggle |
| `FormulaSheetPanel` | Slide-in overlay showing a class's formula sheet |
| `ConfirmSheet` | Generic destructive-action confirmation sheet |
| `EmptyStateView` | Centred icon + message for zero-data states |
| `SkeletonView` | Loading placeholder shimmer |

---

## Design System

**File:** `QBank/Design/DesignTokens.swift`  
**Namespace:** `QB`

Centralises all visual constants so no hard-coded values appear in view code.

| Token Group | Contents |
|---|---|
| `QB.Colors` | Adaptive light/dark semantic colours: `background`, `surface`, `surfaceElevated`, `sidebar`, `textPrimary/Secondary/Tertiary`, `accent` (amber), `accentHover`, `accentSubtle`, `success`, `error`, `warning`, `divider`, … |
| `QB.Typography` | SwiftUI `Font` presets: `largeTitle`, `title`, `headline`, `body`, `caption`, `mono`, … |
| `QB.Spacing` | Spacing scale: `xs` (4), `sm` (8), `md` (16), `lg` (24), `xl` (32), `xxl` (48) |
| `QB.Radius` | Corner radii: `sm`, `md`, `lg`, `xl` |
| `QB.Shadow` | `ViewModifier` shadow presets: `card`, `elevated` |

Adaptive colours are implemented with `NSColor(dynamicProvider:)` bridged back to `SwiftUI.Color`, enabling full system dark-mode support.

---

## Data Flow

```
User action (e.g. rate a card)
    │
    ▼
View calls appState.studyRepo?.saveReview(card:rating:)
    │
    ├─ FSRSService.schedule(card:rating:)  →  new Card (pure)
    │
    ├─ GRDB write: UPDATE cards SET ...
    │
    └─ GRDB write: INSERT INTO review_logs ...
                             │
                             ▼
                    appState.refreshDueCount()
                             │
                             ▼
                    @Published dueCardCount updated
                             │
                             ▼
                    SidebarView badge re-renders
```

---

## Testing

**Target:** `QBankTests`

Tests use `AppDatabase.makeEmpty()` to get an in-memory SQLite database and construct an `AppState(database:)` directly, bypassing disk I/O and notifications.

- `FSRSServiceTests.swift` — unit tests for FSRS scheduling algorithm
- `RepositoryTests.swift` — integration tests for repository CRUD and query correctness

---

## Build & Tooling

| Tool | Role |
|---|---|
| XcodeGen | Generates `QBank.xcodeproj` from `project.yml`; run `xcodegen generate` after changing project structure |
| Swift Package Manager | GRDB and LaTeXSwiftUI resolved in `QBank.xcworkspace` |
| App Sandbox | Enabled; `com.apple.security.files.user-selected.read-write` for JSON import |

**Minimum deployment target:** macOS 14.0 (Sonoma)  
**Swift version:** 5.9
