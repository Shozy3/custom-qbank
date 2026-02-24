# QBank

A native macOS spaced-repetition flashcard and exam-simulation app built with **SwiftUI**, **GRDB** (SQLite), and the **FSRS v4.5** scheduling algorithm. QBank lets you build a personal question bank, study with adaptive flashcards, run timed mock exams, and track long-term retention via rich analytics — all stored locally on your Mac with no backend required.

---

## Table of Contents

- [Features](#features)
- [Requirements](#requirements)
- [Installation & Setup](#installation--setup)
- [Architecture Overview](#architecture-overview)
- [Project Structure](#project-structure)
- [Database Schema](#database-schema)
- [FSRS Scheduling Algorithm](#fsrs-scheduling-algorithm)
- [Dependencies](#dependencies)
- [Running Tests](#running-tests)
- [Key Design Decisions](#key-design-decisions)
- [Known Limitations](#known-limitations)
- [Contributing](#contributing)
- [Changelog](#changelog)

---

## Features

### Question Bank Management
- Create, edit, and delete questions with rich text, LaTeX math, and image support
- Organise questions into **Decks** (topic groupings) and tag them with multiple **Tags**
- Bulk **JSON import** for rapid question ingestion (supports LaTeX, HTML entities, multiple-choice, true/false, and short-answer types)
- Full-text search and tag-based filtering across the entire question bank
- Attach **Formula Sheets** to individual classes for quick in-session reference

### Spaced-Repetition Study (FSRS)
- **Free Spaced Repetition Scheduler v4.5** drives all card scheduling
- Five rating buttons: *Again / Hard / Good / Easy / Perfect* map to the FSRS `Rating` enum
- Due cards surfaced per class; cards auto-advance through *New → Learning → Review* states
- Visual **Health Bar** showing class-level retention health
- Study **Heatmap** (GitHub-style) showing daily activity over a rolling calendar
- Local notifications for daily due-card reminders

### Cram Mode
- On-demand cram sessions that ignore scheduling and loop through all selected cards
- Separate `cram_sessions` tracking — does not pollute FSRS review history

### Timed Mock Exams
- Build exams from any combination of decks and tags
- Configurable time limit; countdown timer with visual urgency
- **Double-submit protection** — timer expiry and manual submit cannot both fire
- Post-exam results: score ring, per-tag breakdown, question-by-question review with correct-answer reveal
- Full **Exam History** with replayable results

### Analytics
- Per-class card health dashboard
- Study heatmap with daily activity counts
- Tag-level accuracy breakdown on exam results

### Settings
- Default deck and daily study card limit
- Per-class formula sheet management
- Notification scheduling

---

## Requirements

| Requirement | Version |
|---|---|
| macOS | 14.0 Sonoma or later |
| Xcode | 15.0 or later |
| Swift | 5.9 |
| [XcodeGen](https://github.com/yonaskolb/XcodeGen) | 2.x (for `.xcodeproj` regeneration) |

> **Note:** QBank is a macOS-only application. iOS/iPadOS targets are not currently supported.

---

## Installation & Setup

### 1. Clone the repository

```bash
git clone git@github.com:Shozy3/custom-bank.git
cd custom-bank
```

### 2. Generate the Xcode project (if needed)

The repository tracks `QBank.xcodeproj` directly, so you can skip this step unless you modify `project.yml`.

```bash
# Install XcodeGen if you don't have it
brew install xcodegen

# Regenerate the project from project.yml
cd QBank
xcodegen generate
```

### 3. Resolve Swift Package dependencies

Open `QBank/QBank.xcodeproj` in Xcode. Xcode will automatically resolve the Swift Package dependencies (`GRDB`, `LaTeXSwiftUI`) on first open.

Alternatively, from the command line:

```bash
cd QBank
xcodebuild -resolvePackageDependencies -project QBank.xcodeproj -scheme QBank
```

### 4. Build and run

- Open `QBank/QBank.xcodeproj` in Xcode
- Select the **QBank** scheme and **My Mac** as destination
- Press **⌘R** to build and run

The first launch creates the SQLite database at:
```
~/Library/Containers/com.sahmed.qbank/Data/Library/Application Support/QBank/qbank.sqlite
```

---

## Architecture Overview

QBank follows a **unidirectional data-flow** pattern with a centralised `AppState` observable object:

```
Views  ──────►  AppState (@MainActor ObservableObject)
  ▲                     │
  │                     ▼
  └──────── Repositories (value-type structs)
                         │
                         ▼
                 AppDatabase (GRDB DatabaseWriter)
                         │
                         ▼
                   SQLite (on-disk / in-memory for tests)
```

### AppState
- Annotated `@MainActor` — all mutations on the main thread
- Owns all repository instances (`StudyRepository`, `ExamRepository`, `QuestionRepository`, etc.)
- Injected into the SwiftUI environment as `@EnvironmentObject`

### Repositories
- Plain Swift `struct`s; each owns a `DatabaseWriter` reference
- All database access is `throws` — errors propagate to the call site and are surfaced as alerts
- No singletons; repositories are created once inside `AppState.init`

### Views
- SwiftUI `View`s with `@EnvironmentObject var appState: AppState`
- Heavy computation (e.g., tag stats after an exam) is cached in `@State` and computed once inside `.onAppear`, never inside `body`

### Services
- `FSRSService` — pure stateless struct; no I/O
- `ImageStorageService` — saves/loads question images to `Application Support/QBank/images/`
- `NotificationService` — schedules/cancels `UNUserNotificationCenter` local alerts

---

## Project Structure

```
custom-qbank/
├── README.md
├── CHANGELOG.md                          # Version history and bug-fix log
├── .gitignore
├── docs/
│   ├── AI_Question_JSON_Generation_Spec.md   # JSON import format specification
│   └── QBank_SRS_And_Recreation_Guide.md     # Original SRS design document
├── samples/
│   ├── qbank_cards_generated.json        # Example generated card import
│   ├── qbank_import_latex.json           # Example LaTeX-heavy import
│   └── qbank_lec18_asymmetric.json       # Example lecture-based import
├── QBank/
│   ├── project.yml                       # XcodeGen project definition
│   ├── QBank/                            # Application source
│   │   ├── QBankApp.swift                # App entry point (@main)
│   │   ├── AppState.swift                # Central observable state
│   │   ├── Models/                       # Plain Swift value types (GRDB Records)
│   │   │   ├── Question.swift
│   │   │   ├── Card.swift                # FSRS card state
│   │   │   ├── Deck.swift
│   │   │   ├── Tag.swift
│   │   │   ├── CourseClass.swift
│   │   │   ├── ExamSession.swift
│   │   │   ├── ExamAnswer.swift
│   │   │   ├── FormulaSheet.swift
│   │   │   ├── ReviewLog.swift
│   │   │   ├── PracticeLog.swift
│   │   │   └── AppSettings.swift
│   │   ├── Database/                     # GRDB repositories + migrations
│   │   │   ├── AppDatabase.swift         # Migration runner (v1–v4)
│   │   │   ├── QuestionRepository.swift
│   │   │   ├── StudyRepository.swift     # FSRS review saving
│   │   │   ├── ExamRepository.swift
│   │   │   ├── DeckRepository.swift
│   │   │   ├── ClassRepository.swift
│   │   │   ├── CramRepository.swift
│   │   │   ├── FormulaSheetRepository.swift
│   │   │   ├── AnalyticsRepository.swift
│   │   │   └── SettingsRepository.swift
│   │   ├── Services/
│   │   │   ├── FSRSService.swift         # FSRS v4.5 scheduling algorithm
│   │   │   ├── ImageStorageService.swift
│   │   │   └── NotificationService.swift
│   │   ├── Views/
│   │   │   ├── ContentView.swift         # Root NavigationSplitView
│   │   │   ├── Home/                     # Dashboard, heatmap, health bar
│   │   │   ├── Study/                    # Flashcard study session
│   │   │   ├── Cram/                     # Cram mode
│   │   │   ├── Exam/                     # Exam builder, session, history, results
│   │   │   ├── AddQuestion/
│   │   │   ├── EditQuestion/
│   │   │   ├── DeckManager/
│   │   │   ├── Import/                   # JSON bulk import
│   │   │   ├── Settings/
│   │   │   └── Sidebar/
│   │   ├── Components/                   # Reusable SwiftUI components
│   │   │   ├── QBCard.swift              # Flip-card component
│   │   │   ├── RichContentView.swift     # LaTeX + HTML rendering
│   │   │   ├── RichTextEditor.swift
│   │   │   ├── HealthBar.swift
│   │   │   ├── FormulaSheetPanel.swift
│   │   │   ├── SkeletonView.swift
│   │   │   └── ...
│   │   ├── Design/
│   │   │   └── DesignTokens.swift        # Colours, spacing, typography
│   │   └── Assets.xcassets/
│   ├── QBank.xcodeproj/
│   └── QBankTests/
│       ├── FSRSServiceTests.swift        # 45 unit tests for scheduling algorithm
│       └── RepositoryTests.swift         # 137 integration tests (in-memory DB)
```

---

## Database Schema

QBank uses SQLite via GRDB with a versioned migration system (`AppDatabase.swift`). Migrations run forward-only; in DEBUG builds `eraseDatabaseOnSchemaChange = true` so schema drift never causes a stale test DB.

### Migrations

| Version | Description |
|---|---|
| v1 | Base tables: `decks`, `questions`, `cards`, `tags`, `question_tags`, `review_logs`, `practice_logs`, `settings` |
| v2 | Adds `classes` table; links decks and formula sheets to classes; seeds default class |
| v3 | Adds `exam_sessions`, `exam_answers`, `formula_sheets`; adds `is_flagged` column to questions |
| v4 | Adds `UNIQUE INDEX idx_exam_answers_session_question` on `exam_answers(exam_session_id, question_id)` to prevent duplicate answer rows |

### Core Tables

```sql
-- Question content
questions (id, deck_id, question_text, answer_text, explanation,
           question_type, option_a..d, correct_option, is_flagged, created_at)

-- FSRS card state (one per question)
cards (id, question_id, due, stability, difficulty, elapsed_days,
       scheduled_days, reps, lapses, state, last_review)

-- Spaced-repetition history
review_logs (id, card_id, rating, state, due, stability, difficulty,
             elapsed_days, last_elapsed_days, scheduled_days, review, reviewed_at)

-- Exam sessions and per-question answers
exam_sessions (id, class_id, title, total_questions, score,
               time_limit_seconds, started_at, finished_at)
exam_answers  (id, exam_session_id, question_id, selected_option,
               is_correct, time_taken_seconds)
-- UNIQUE (exam_session_id, question_id) enforced by migration v4

-- Per-class formula sheet (LaTeX content)
formula_sheets (id, class_id, title, content, created_at, updated_at)
```

---

## FSRS Scheduling Algorithm

QBank implements the **Free Spaced Repetition Scheduler (FSRS) v4.5**, a state-of-the-art open algorithm that models human memory using two key psychological parameters:

| Parameter | Meaning |
|---|---|
| **Stability** (*S*) | How long (in days) it takes for retrievability to drop to 90% |
| **Difficulty** (*D*) | Intrinsic difficulty of the card (1 = easy, 10 = hard) |

### Retrievability Formula

$$R(t, S) = \left(1 + \frac{t}{9S}\right)^{-1}$$

Where *t* is elapsed days since last review.

### Rating Map

| Button | FSRS Rating | Effect |
|---|---|---|
| Again | 1 | Resets stability; card returns to *Learning* |
| Hard | 2 | Small stability increase; difficulty penalty |
| Good | 3 | Normal stability increase |
| Easy | 4 | Large stability multiplier; difficulty bonus |
| Perfect | 5 | Maximum stability multiplier |

### Card States

```
New ──(first review)──► Learning ──(passes threshold)──► Review
                 ▲                                           │
                 └───────────── Again (lapse) ──────────────┘
```

All scheduling logic lives in `FSRSService.swift` as a pure, stateless struct — 45 unit tests cover edge cases including first reviews, lapses, and stability decay.

---

## Dependencies

| Package | Version | Purpose |
|---|---|---|
| [GRDB.swift](https://github.com/groue/GRDB.swift) | ^7.0.0 | SQLite ORM, migrations, type-safe query builder |
| [LaTeXSwiftUI](https://github.com/colinc86/LaTeXSwiftUI) | ^1.3.0 | Renders LaTeX math expressions in SwiftUI views |

> Both packages are resolved via Swift Package Manager and declared in `project.yml`.

---

## Running Tests

QBank has a comprehensive test suite with **182 tests** split across two test classes:

| Test Class | Count | Coverage |
|---|---|---|
| `FSRSServiceTests` | 45 | FSRS scheduling math, rating transitions, stability/difficulty calculations |
| `RepositoryTests` | 137 | All database repositories using an in-memory SQLite database |

### Run via Xcode

- Open `QBank/QBank.xcodeproj`
- Press **⌘U** to run all tests

### Run via command line

```bash
cd QBank
xcodebuild \
  -project QBank.xcodeproj \
  -scheme QBank \
  -destination 'platform=macOS,arch=arm64' \
  test
```

Expected output:
```
** TEST SUCCEEDED **
Executed 182 tests, with 0 failures (0 unexpected)
```

### Test Design

- Repository tests use `AppDatabase.makeEmpty()` which creates an **in-memory** `DatabaseQueue` — no on-disk state, fully isolated
- `eraseDatabaseOnSchemaChange = true` in DEBUG ensures migration changes never leave a stale schema
- FSRS tests are pure unit tests with no I/O

---

## Key Design Decisions

### Why GRDB instead of Core Data or SwiftData?
GRDB gives full control over the SQL schema, enables raw migrations, and has excellent Swift concurrency support. SwiftData (introduced in macOS 14) was evaluated but lacks FSRS-friendly custom query building and stable migration tooling as of the v1 development window.

### Why value-type repositories?
Repositories are `struct`s with a single `DatabaseWriter` dependency. This makes them trivially injectable, mockable in tests, and avoids reference-type lifecycle issues. AppState is the only class in the data layer.

### Why no CloudKit / iCloud sync?
All data is local-first by design. The app sandbox entitlement `com.apple.security.files.user-selected.read-write` is the only file permission requested, keeping the security surface minimal.

### Why separate Cram and Study modes?
Cram sessions do not affect FSRS scheduling. This lets you "drill" a topic before an exam without corrupting the long-term memory model for those cards.

### Import Format
Questions can be bulk-imported via a JSON file. See [`docs/AI_Question_JSON_Generation_Spec.md`](docs/AI_Question_JSON_Generation_Spec.md) for the full schema — it is designed to be LLM-friendly so you can generate question banks with GPT/Claude and import them directly. Ready-to-use example imports live in the [`samples/`](samples/) directory.

---

## Known Limitations

- **macOS only** — no iOS/iPadOS companion app
- **No export** — questions cannot currently be exported back to JSON
- **Single user** — no multi-user or shared deck support
- **No audio/video** — rich content is limited to text, LaTeX math, and static images
- **Formula sheets are per-class only** — cannot yet be attached at the deck or question level

---

## Contributing

1. Fork the repository and create a feature branch off `main`
2. Run the full test suite before opening a PR:
   ```bash
   xcodebuild -project QBank/QBank.xcodeproj -scheme QBank -destination 'platform=macOS,arch=arm64' test
   ```
3. All new database behaviour must be covered by a `RepositoryTests` test using the in-memory database
4. Keep FSRS logic isolated in `FSRSService.swift` — it must remain a pure function with no I/O
5. Follow the existing naming conventions: repositories are `struct`s ending in `Repository`, views are `struct`s ending in `View`
6. No `try!`, `as!`, or `!` force-unwraps in production code — use `guard let` or `throws`
7. Use the [pull request template](.github/PULL_REQUEST_TEMPLATE.md) when opening a PR
8. Document notable changes in [CHANGELOG.md](CHANGELOG.md) under `[Unreleased]`

---

## License

This project is private. All rights reserved.

---

## Changelog

See [CHANGELOG.md](CHANGELOG.md) for a full history of changes, bug fixes, and new features.
