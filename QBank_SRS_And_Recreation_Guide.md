# QBank — Software Requirements Specification & Agent Recreation Guide

**Version:** 1.2  
**Target:** Recreate QBank as a **pure macOS Swift/SwiftUI** application — single-process, no backend server.  
**Purpose:** Single authoritative document for an agent (or team) to recreate the application from scratch with the same behavior and scope.  
**Source:** Inferred from `QBank-macOS` reference implementation (Swift 5.9, GRDB 7, macOS 14, Xcode 15; v1.0.0, bundle `com.sahmed.qbank`).

---

## Quick Reference for Agents

- **App:** Flashcard/question-bank; Study (SRS/FSRS), Cram (theory/practice by **kind**), Add Card, Edit Card, Library, Import, Settings.
- **SRS algorithm:** **FSRS** (not SM-2); card model includes `stability`, `difficulty`, `elapsedDays`, `scheduledDays`, `learningSteps`, `reps`, `lapses`; states: `new → learning → review ⇄ relearning`; ratings: `again | hard | good | easy`.
- **Cram filter:** Use `questions.kind` only — Theory = `memory`, Practice = `practice`; do **not** filter by tag names.
- **Question display:** Native SwiftUI `Text` only; strip HTML via `plainTextFromHTML`; **no WKWebView** for body (sandbox crash). KaTeX JS/CSS is bundled but only used inside `LaTeXRenderer`; question body still goes through native text.
- **DB:** SQLite via **GRDB** (in-process); path under Application Support; GRDB `DatabaseMigrator` for schema migrations; `CURRENT_TIMESTAMP` defaults; no null timestamps on insert.
- **Import:** JSON array or `{ "questions": [...] }`; upsert via `QuestionRepository`; create deck/card/tags; use `db.lastInsertedRowID` (no force-unwrap).
- **Persistence layer:** Swift repository classes (`DeckRepository`, `QuestionRepository`, `StudyRepository`, `CramRepository`, `SettingsRepository`, `AnalyticsRepository`) wrapping an `AppDatabase` GRDB instance.
- **Seeded decks (reference):** 5 decks on first run; first deck name = `"CH E 243"`.
- **Recreation order:** AppDatabase + migrations → Repository layer → FSRSService → AppState → DesignTokens → Home → RichContentView → Study/Cram → Add Card → Edit Card → Import → Library (DeckManager) → Settings.

---

## Table of Contents

1. [Product Overview & Scope](#1-product-overview--scope)
2. [Actors & Use Cases](#2-actors--use-cases)
3. [Functional Requirements](#3-functional-requirements)
4. [Non-Functional Requirements](#4-non-functional-requirements)
5. [Data Model & Schemas](#5-data-model--schemas)
6. [Architecture: Pure Swift Monolith](#6-architecture-pure-swift-monolith)
7. [Swift macOS Application Specification](#7-swift-macos-application-specification)
8. [Swift Persistence Layer (GRDB)](#8-swift-persistence-layer-grdb)
9. [Import/Export Format](#9-importexport-format)
10. [Key Algorithms & Business Logic](#10-key-algorithms--business-logic)
11. [Agent Recreation Guide (Step-by-Step)](#11-agent-recreation-guide-step-by-step)
12. [Known Issues & Resolutions](#12-known-issues--resolutions)
13. [Appendix: Question Types, Kinds & Sample Data](#13-appendix-question-types-kinds--sample-data)
14. [Reference Implementation Architecture Map](#14-reference-implementation-architecture-map)

---

## 1. Product Overview & Scope

### 1.1 What QBank Is

- **Product name:** QBank  
- **Product type:** Flashcard / question-bank application for learning and practice.  
- **Core value:** Users manage **decks** of **questions** (multiple types and kinds), create **cards** for spaced repetition, run **Study** sessions (SRS) and **Cram** sessions (practice without SRS), and optionally **import** bulk question sets (e.g. JSON).

### 1.2 In-Scope for This Specification

- **Study:** SRS-based review; due cards; scheduling (e.g. SM-2 or equivalent); review logging.  
- **Cram:** Practice mode filtered by **question kind** (e.g. `memory` vs `practice`), not by tag names; no SRS scheduling; practice logging.  
- **Decks:** CRUD; deck–question association.  
- **Questions:** Multiple **types** (e.g. multiple choice, short answer, cloze, numeric, multi-step) and **kinds** (e.g. `memory`, `practice`); optional LaTeX/HTML content; `extra`, `source`, tags, `estimated_minutes`.  
- **Cards:** One card per question (or per deck–question); due date and state; created when question is added (or on import).  
- **Library:** Browse/filter questions and decks.  
- **Add Card:** Single-question creation with same fields as import (type, kind, options, correct_answer, explanation, tags, etc.).  
- **Import:** Bulk import from JSON (and optionally CSV); upsert by business key; create decks if needed; create cards and tags; support `kind`, `extra`, `source`, `tags`, `estimated_minutes`.  
- **Settings:** App preferences (e.g. defaults, paths).  
- **Review logs & practice logs:** Persist for analytics and history.

### 1.3 Out of Scope (Unless Explicitly Added Later)

- Mobile (iOS) or web frontends (only macOS Swift is specified).  
- Real-time sync or multi-device (single-machine, local-first is assumed).  
- User accounts / authentication (local app only).  
- In-app payment or subscriptions.

### 1.4 Stack

| Aspect | Value |
|--------|-------|
| Language | Swift 5.9 |
| UI framework | SwiftUI (macOS 14+) |
| Persistence | SQLite via **GRDB 7** (in-process, same app process) |
| SRS algorithm | **FSRS** (implemented in `FSRSService.swift`) |
| Architecture | Single-process macOS app; repository pattern over GRDB |
| Xcode | 15; bundle `com.sahmed.qbank`; App Sandbox enabled |
| Resources | KaTeX JS/CSS bundled (for future `LaTeXRenderer`); plain-text rendering used today |

---

## 2. Actors & Use Cases

### 2.1 Actors

- **End User:** Person who studies, crams, adds/edits questions, imports data, and changes settings.

### 2.2 Use Cases (Summary)

| ID | Use Case | Brief Description |
|----|----------|--------------------|
| UC-1 | Study (SRS) | Start a study session; see due cards; answer; log review; schedule next due. |
| UC-2 | Cram (Theory) | Start a cram session filtered by kind = `memory` (theory); answer; log practice; no scheduling. |
| UC-3 | Cram (Practice) | Same as UC-2 but filtered by kind = `practice`. |
| UC-4 | Add Card | Create one question (and associated card/deck/tags) from the UI. |
| UC-5 | Import | Upload JSON (or CSV); upsert questions; create decks/cards/tags as needed. |
| UC-6 | Library | View/filter decks and questions. |
| UC-7 | Settings | Change application settings. |
| UC-8 | View explanation | After answering (Study or Cram), view question explanation if present. |

---

## 3. Functional Requirements

### 3.1 Study (SRS)

| ID | Requirement | Priority |
|----|-------------|----------|
| FR-Study-1 | Show count of due cards (e.g. badge on Study entry). | Must |
| FR-Study-2 | Present one question at a time; question text and options (or input) must be visible (no blank question area). | Must |
| FR-Study-3 | Record answer and log to `review_logs` with `reviewed_at`. | Must |
| FR-Study-4 | Update card’s next due date and state based on SRS algorithm. | Must |
| FR-Study-5 | After answer, optionally show explanation. | Should |
| FR-Study-6 | Session ends when no more due cards; show summary. | Must |

### 3.2 Cram

| ID | Requirement | Priority |
|----|-------------|----------|
| FR-Cram-1 | Two modes (or tabs): **Theory** and **Practice**. | Must |
| FR-Cram-2 | **Theory** = questions where `questions.kind = 'memory'` (or equivalent enum). | Must |
| FR-Cram-3 | **Practice** = questions where `questions.kind = 'practice'`. | Must |
| FR-Cram-4 | Do **not** filter Cram by tag names (e.g. "theory" / "practice"); filter only by `questions.kind`. | Must |
| FR-Cram-5 | Show question count (e.g. 1/14); question text and options must be visible. | Must |
| FR-Cram-6 | Log each answer to `practice_logs` with `practiced_at`. | Must |
| FR-Cram-7 | No SRS scheduling; Cram does not change card due dates. | Must |

### 3.3 Decks & Questions

| ID | Requirement | Priority |
|----|-------------|----------|
| FR-DQ-1 | Create/read/update/delete decks. | Must |
| FR-DQ-2 | Each question belongs to one deck. | Must |
| FR-DQ-3 | Support question types: multiple_choice, short_answer, cloze, numeric, multi_step (and any others defined in appendix). | Must |
| FR-DQ-4 | Support question kinds: e.g. `memory`, `practice`. | Must |
| FR-DQ-5 | Store optional fields: `extra`, `source`, `estimated_minutes`, tags. | Must |
| FR-DQ-6 | Display and edit question text; support plain text; optional future: HTML/LaTeX with sandbox-safe rendering. | Must (plain text); Should (rich) |

### 3.4 Cards

| ID | Requirement | Priority |
|----|-------------|----------|
| FR-Card-1 | One card per question (or per deck–question) with due date and state. | Must |
| FR-Card-2 | Create card when question is created (Add Card or Import). | Must |
| FR-Card-3 | Study only presents cards that are due. | Must |

### 3.5 Add Card

| ID | Requirement | Priority |
|----|-------------|----------|
| FR-Add-1 | Form: question_text, type, kind, options, correct_answer, explanation, deck, tags, optional extra/source/estimated_minutes. | Must |
| FR-Add-2 | On submit: insert question; create/link deck; create card; create/link tags. | Must |
| FR-Add-3 | Use same validation and persistence semantics as import (e.g. no force-unwrap on IDs; use lastInsertedRowID or equivalent). | Must |

### 3.6 Import

| ID | Requirement | Priority |
|----|-------------|----------|
| FR-Imp-1 | Accept JSON file (and optionally CSV). | Must (JSON); Should (CSV) |
| FR-Imp-2 | Support top-level array of questions or wrapper `{ "questions": [ ... ] }`. | Must |
| FR-Imp-3 | Per-question upsert: match by stable key if defined; else insert. Include: question_text, type, options, correct_answer, explanation, deck_name, kind, extra, source, tags, estimated_minutes. | Must |
| FR-Imp-4 | Create deck by name if not exists; assign question to deck. | Must |
| FR-Imp-5 | Create card for each (new) question. | Must |
| FR-Imp-6 | Create/link tags; use lastInsertedRowID (or equivalent) for new IDs—no force-unwrap. | Must |
| FR-Imp-7 | If `AppDatabase` is not yet initialised, show clear message: "Database not ready. Please restart the app and try again." | Must |
| FR-Imp-8 | Return or display count of imported/updated questions. | Must |

### 3.7 Library

| ID | Requirement | Priority |
|----|-------------|----------|
| FR-Lib-1 | List decks and questions; filter by deck/tag/type/kind as needed. | Must |
| FR-Lib-2 | Navigate to question/card detail or edit. | Should |

### 3.8 Settings

| ID | Requirement | Priority |
|----|-------------|----------|
| FR-Set-1 | Persist and load app preferences (e.g. default deck, paths). | Should |
| FR-Set-2 | Option to reset or export data (optional). | Could |

### 3.9 Logs

| ID | Requirement | Priority |
|----|-------------|----------|
| FR-Log-1 | `review_logs`: card/user, timestamp (`reviewed_at`), outcome/rating if applicable. | Must |
| FR-Log-2 | `practice_logs`: question/card, timestamp (`practiced_at`). | Must |
| FR-Log-3 | Timestamps stored with server/default time (e.g. `CURRENT_TIMESTAMP`), not null on insert. | Must |

---

## 4. Non-Functional Requirements

| ID | NFR | Description |
|----|-----|-------------|
| NFR-1 | Platform | macOS (Swift native). |
| NFR-2 | UI | Beautiful, modern, consistent (design tokens for colors, typography, spacing). |
| NFR-3 | Security | Run under App Sandbox; no WKWebView loading file URLs that require sandbox extensions for app Resources (avoid WebContent crashes). Prefer native text rendering for question body until a sandbox-safe rich renderer exists. |
| NFR-4 | Performance | Import of ~100+ questions completes in reasonable time; UI remains responsive. |
| NFR-5 | Data | Local-first; DB file at `~/Library/Application Support/QBank/qbank.sqlite`; created on first launch. |
| NFR-6 | Persistence | GRDB 7 (Swift Package); `DatabaseMigrator` for versioned schema migrations; opened as `DatabaseQueue` or `DatabasePool`. |

---

## 5. Data Model & Schemas

### 5.1 Entity Relationship (Conceptual)

- **Deck** 1 — * N **Question**  
- **Question** 1 — 1 **Card** (one card per question for SRS)  
- **Question** N — N **Tag** (via **QuestionTag** junction)  
- **Card** 1 — * **ReviewLog**  
- **Question** or **Card** 1 — * **PracticeLog** (for Cram)

### 5.2 SQL Schema (GRDB Migrations)

Implement via `AppDatabase.swift` using `DatabaseMigrator`. All timestamps NOT NULL with default `CURRENT_TIMESTAMP` unless otherwise specified.

```sql
-- Decks
CREATE TABLE decks (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL UNIQUE,
  created_at TEXT NOT NULL DEFAULT (CURRENT_TIMESTAMP)
);

-- Questions
CREATE TABLE questions (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  deck_id INTEGER NOT NULL REFERENCES decks(id),
  question_text TEXT NOT NULL,
  question_type TEXT NOT NULL,  -- e.g. 'multiple_choice', 'short_answer', 'cloze', 'numeric', 'multi_step'
  options TEXT,                 -- JSON or newline-separated for MC
  correct_answer TEXT NOT NULL,
  explanation TEXT,
  created_at TEXT NOT NULL DEFAULT (CURRENT_TIMESTAMP),
  extra TEXT,
  source TEXT,
  kind TEXT NOT NULL,           -- e.g. 'memory', 'practice'
  estimated_minutes INTEGER
);

-- Cards (one per question for SRS)
CREATE TABLE cards (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  question_id INTEGER NOT NULL UNIQUE REFERENCES questions(id),
  due_at TEXT NOT NULL,
  state TEXT NOT NULL,          -- e.g. 'new', 'learning', 'review'
  created_at TEXT NOT NULL DEFAULT (CURRENT_TIMESTAMP),
  updated_at TEXT NOT NULL DEFAULT (CURRENT_TIMESTAMP)
);

-- Tags
CREATE TABLE tags (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL UNIQUE,
  created_at TEXT NOT NULL DEFAULT (CURRENT_TIMESTAMP)
);

-- Question–Tag junction
CREATE TABLE question_tags (
  question_id INTEGER NOT NULL REFERENCES questions(id),
  tag_id INTEGER NOT NULL REFERENCES tags(id),
  PRIMARY KEY (question_id, tag_id)
);

-- Review logs (SRS)
CREATE TABLE review_logs (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  card_id INTEGER NOT NULL REFERENCES cards(id),
  reviewed_at TEXT NOT NULL DEFAULT (CURRENT_TIMESTAMP),
  outcome TEXT,                 -- e.g. 'again', 'hard', 'good', 'easy'
  next_due_at TEXT
);

-- Practice logs (Cram)
CREATE TABLE practice_logs (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  question_id INTEGER NOT NULL REFERENCES questions(id),
  practiced_at TEXT NOT NULL DEFAULT (CURRENT_TIMESTAMP)
);

-- Indexes for common queries
CREATE INDEX idx_questions_deck_id ON questions(deck_id);
CREATE INDEX idx_questions_kind ON questions(kind);
CREATE INDEX idx_cards_due_at ON cards(due_at);
CREATE INDEX idx_question_tags_question_id ON question_tags(question_id);
CREATE INDEX idx_question_tags_tag_id ON question_tags(tag_id);
```

### 5.3 FSRS Card Fields

The `cards` table must include FSRS-specific columns in addition to `due_at`/`state`:

```sql
CREATE TABLE cards (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  question_id INTEGER NOT NULL UNIQUE REFERENCES questions(id),
  due_at TEXT NOT NULL DEFAULT (CURRENT_TIMESTAMP),
  state TEXT NOT NULL DEFAULT 'new',        -- new | learning | review | relearning
  stability REAL NOT NULL DEFAULT 0,
  difficulty REAL NOT NULL DEFAULT 0,
  elapsed_days INTEGER NOT NULL DEFAULT 0,
  scheduled_days INTEGER NOT NULL DEFAULT 0,
  learning_steps INTEGER NOT NULL DEFAULT 0,
  reps INTEGER NOT NULL DEFAULT 0,
  lapses INTEGER NOT NULL DEFAULT 0,
  last_review TEXT,                          -- nullable; NULL until first review
  created_at TEXT NOT NULL DEFAULT (CURRENT_TIMESTAMP),
  updated_at TEXT NOT NULL DEFAULT (CURRENT_TIMESTAMP)
);
```

### 5.4 Timestamp and Insert Rules

- On INSERT, do **not** pass `created_at`/`reviewed_at`/`practiced_at` as nil/null; either omit or let GRDB use DB default.  
- Use `db.lastInsertedRowID` after insert to get `question.id` and `tag.id`; never force-unwrap optional IDs.  
- Swift models conforming to `FetchableRecord` + `MutablePersistableRecord` should omit nil timestamp fields so DB defaults apply.

### 5.5 Database Seeding

- On first launch (migration v1), seed **5 decks**; first deck = `"CH E 243"`.  
- Seeding happens inside `AppDatabase`'s migration block, not in a view's `onAppear`.

---

## 6. Architecture: Pure Swift Monolith

### 6.1 High-Level

```
┌───────────────────────────────────────────────────────────────┐
│  QBank.app  (single macOS process)                             │
│                                                               │
│  ┌─────────────────────────────────────────────────────────┐  │
│  │  SwiftUI Views                                          │  │
│  │  Home · Study · Cram · AddQuestion · EditQuestion       │  │
│  │  DeckManager · Import · Settings · Sidebar              │  │
│  └────────────────────────┬────────────────────────────────┘  │
│                           │ @StateObject / @EnvironmentObject  │
│  ┌────────────────────────▼────────────────────────────────┐  │
│  │  AppState  (ObservableObject)                           │  │
│  │  Owns all repositories; initialised at app launch       │  │
│  └──┬──────────┬──────────┬──────────┬──────────┬──────────┘  │
│     │          │          │          │          │              │
│  ┌──▼──┐  ┌───▼───┐ ┌────▼────┐ ┌──▼──┐  ┌───▼────────────┐  │
│  │Deck │  │Quest- │ │ Study   │ │Cram │  │Settings/       │  │
│  │Repo │  │ion    │ │ Repo    │ │Repo │  │Analytics Repo  │  │
│  └──┬──┘  │Repo   │ └────┬────┘ └──┬──┘  └───┬────────────┘  │
│     │     └───┬───┘      │         │          │               │
│  ┌──▼─────────▼──────────▼─────────▼──────────▼────────────┐  │
│  │  AppDatabase  (GRDB DatabaseQueue / DatabasePool)        │  │
│  │  ~/Library/Application Support/QBank/qbank.sqlite        │  │
│  │  DatabaseMigrator — versioned schema migrations          │  │
│  └─────────────────────────────────────────────────────────┘  │
│                                                               │
│  ┌─────────────────────────────────────────────────────────┐  │
│  │  Services (pure Swift, no I/O)                          │  │
│  │  FSRSService · ImageStorageService · NotificationService│  │
│  └─────────────────────────────────────────────────────────┘  │
└───────────────────────────────────────────────────────────────┘
```

### 6.2 Layer Responsibilities

| Layer | Files | Responsibility |
|-------|-------|----------------|
| **App entry** | `QBankApp.swift` | Create `AppState`; inject into environment |
| **App state** | `AppState.swift` | Holds `AppDatabase` + all repositories; observable |
| **Database** | `AppDatabase.swift` | Opens/creates SQLite; runs `DatabaseMigrator`; seeds decks |
| **Repositories** | `*Repository.swift` | Typed read/write over GRDB; no SwiftUI imports |
| **Services** | `FSRSService.swift`, `ImageStorageService.swift`, `NotificationService.swift` | Business logic (SRS scheduling, file I/O, notifications) |
| **Models** | `Deck`, `Question`, `Card`, `Tag`, `ReviewLog`, `PracticeLog`, `AppSettings` | `FetchableRecord` + `MutablePersistableRecord` |
| **Views** | `*View.swift` | SwiftUI only; call repositories via `AppState` |
| **Components** | `Components/` | Reusable views: `QuestionCardView`, `RichContentView`, `RichTextEditor`, `DesignTokens`, `QBCard`, `QBButton`, `RatingButton`, `TagChip`, `HealthBar`, `SkeletonView`, `EmptyStateView`, `ConfirmSheet` |
| **Resources** | `Assets.xcassets`, `katex.min.js/css`, `auto-render.min.js`, `fonts/` | Static assets |

### 6.3 Data Flow Examples

- **Study:** `AppState.studyRepo.fetchDueCards()` → `StudySessionView` shows one `QuestionCardView` → user rates → `FSRSService.schedule(card, rating:)` → `studyRepo.saveReview(card, log:)` → repeat until empty → summary.
- **Cram:** `AppState.cramRepo.fetchQuestions(kind: .memory)` → `CramSessionView` shows one → user answers → `cramRepo.logPractice(questionId:)` → repeat.
- **Import:** `ImportView` parses JSON file → calls `QuestionRepository.upsert(...)` for each item in a transaction → shows count.
- **Add Card:** `AddQuestionView` form → `QuestionRepository.upsert(...)` → card auto-created inside same transaction.

---

## 7. Swift macOS Application Specification

### 7.1 Screens and Navigation

| Screen | Purpose | Entry |
|--------|---------|--------|
| **Home** | Dashboard; links to Study, Cram, Add Card, Library, Import, Settings; show due count badge. | App launch |
| **Study** | SRS session; one question at a time; answer → (optional) explanation → next or end. | Home / Sidebar |
| **Cram** | Theory (kind=memory) / Practice (kind=practice) tabs; same card UX as Study but no SRS. | Home / Sidebar |
| **Add Question** | Form to create one question (all fields matching import schema). | Home / Sidebar |
| **Edit Question** | Edit existing question fields and tags. | Library / DeckManager |
| **Deck Manager** | List and manage decks. | Sidebar |
| **Import** | File picker for JSON (and optionally CSV); show result count or error. | Sidebar |
| **Settings** | App preferences persisted via `SettingsRepository`. | Sidebar |
| **Sidebar** | macOS NavigationSplitView sidebar linking all sections; primary navigation. | Always visible |

### 7.2 Key UI Components

- **RichContentView (question/explanation body):**  
  - **Must:** Use **native SwiftUI `Text`** only.  
  - **Must:** Implement a `plainTextFromHTML(_:)` (or equivalent) that: strips HTML tags, converts block elements to newlines, decodes `&amp;`, `&lt;`, `&quot;`, etc.  
  - **Must not:** Use WKWebView for the main question body under App Sandbox (causes WebContent crash when loading KaTeX from app Resources).  
  - LaTeX can be shown as raw text until a sandbox-safe renderer is added.

- **QuestionCardView:** Displays one question (title/body + options or input). Uses RichContentView for body.

- **StudySessionView:** Orchestrates Study flow; calls `StudyRepository.fetchDueCards()`; shows `QuestionCardView`; on answer calls `FSRSService.schedule(card, rating:)` then `StudyRepository.saveReview(...)`; shows explanation; repeats until empty; shows summary.

- **CramSessionView:** Same UX as Study; calls `CramRepository.fetchQuestions(kind:)`; on answer calls `CramRepository.logPractice(questionId:)`; no FSRS; no due-date updates.

- **Design tokens:** Central file (e.g. `DesignTokens.swift`) for colors, font sizes, spacing, corner radius. Use consistently across all screens.

- **RichTextEditor:** For editing question/explanation text in Add Card (and future edit); can support plain text first.

### 7.3 Design Tokens (Minimum Set)

Define in one place and use everywhere:

- **Colors:** background (primary, secondary), text (primary, secondary), accent, border, error.  
- **Typography:** title, headline, body, caption; font names and sizes.  
- **Spacing:** 4, 8, 12, 16, 24, 32.  
- **Radii:** card radius, button radius.

### 7.4 Error and Edge Cases

- **Database not ready:** Show: "Database not ready. Please restart the app and try again." (e.g. when `AppDatabase` init throws during `AppState` setup).  
- **Import 0 questions:** Distinguish "file parsed but 0 items" vs "DB write error"; show appropriate message.  
- **Empty Study:** Show "No cards due" with next-due date if available.  
- **Empty Cram:** Show "No questions" (`EmptyStateView`) when `kind` filter returns empty results.

### 7.5 App Lifecycle

- `QBankApp.swift` creates `AppState` (a `@StateObject`) before any view appears; `AppState.init()` opens `AppDatabase` and runs all migrations synchronously.
- Do **not** defer `AppDatabase` init to a view's `onAppear`; it must be ready before the first view renders.
- `AppState` is injected into the environment via `.environmentObject(appState)` on the root view.
- `NotificationService` is initialised at startup to schedule daily study reminders.

---

## 8. Rust Backend Specification

### 8.1 Responsibilities

- Run migrations on startup; provide SQLite path (e.g. under Application Support or configurable).  
- Expose REST (or IPC) API for: decks, questions, cards, study (due cards, submit review), cram (by kind, submit practice), import (bulk upsert), add card.  
- Enforce schema and constraints; use parameterized queries; return stable JSON shapes.

### 8.2 Suggested API Endpoints (REST)

| Method | Path | Description |
|--------|------|-------------|
| GET | /decks | List decks |
| POST | /decks | Create deck |
| GET | /decks/:id/questions | Questions in deck |
| GET | /questions | List/filter questions (optional query params) |
| POST | /questions | Add single question (same as Add Card); create card and tags |
| GET | /cards/due | Cards due for study (optional limit) |
| POST | /cards/:id/review | Submit review outcome; update card; insert review_log |
| GET | /cram | Query params: `kind=memory` or `kind=practice`; return questions |
| POST | /cram/log | Log practice (question_id, practiced_at) |
| POST | /import | Body: JSON array or { "questions": [...] }; upsert; return { "imported": N } |
| GET | /tags | List tags |
| POST | /tags | Create tag by name |

### 8.2.1 API Request/Response Examples

**GET /cards/due**  
- Response: `{ "cards": [ { "id": 1, "question_id": 10, "due_at": "2025-02-23T12:00:00Z", "state": "review", "question": { "id": 10, "question_text": "...", "question_type": "multiple_choice", "options": "A\nB\nC", "correct_answer": "A", "explanation": "...", "kind": "memory" } } ] }`  
- Used by: Study session; badge count = `cards.length`.

**POST /cards/:id/review**  
- Body: `{ "outcome": "good" }` — values: `again`, `hard`, `good`, `easy`.  
- Response: `{ "ok": true, "next_due_at": "2025-02-26T12:00:00Z" }`.

**GET /cram?kind=memory**  
- Response: `{ "questions": [ { "id": 5, "question_text": "...", "question_type": "short_answer", "correct_answer": "...", "explanation": "...", "kind": "memory" } ] }`.  
- Used by: Cram Theory tab. Use `kind=practice` for Practice tab.

**POST /cram/log**  
- Body: `{ "question_id": 5 }`.  
- Response: `{ "ok": true }`.

**POST /questions** (Add Card)  
- Body: Same as one element of import array (§9.1): `question_text`, `correct_answer`, optional `options`, `question_type`, `kind`, `explanation`, `deck_name`, `tags`, `extra`, `source`, `estimated_minutes`.  
- Response: `{ "id": 42, "card_id": 43 }`.

**POST /import**  
- Body: JSON array or `{ "questions": [ ... ] }` per §9.1.  
- Response: `{ "imported": 22 }` (number of questions inserted or updated).

### 8.3 Import Upsert Logic (Backend)

1. Parse body: array or `questions` array.  
2. For each item: resolve deck by name (create if missing); upsert question (match by id or by deck_id + question_text hash, as chosen); get question_id (last insert or existing).  
3. Ensure card exists for question (create if not).  
4. Resolve tags by name; create if missing; link in question_tags.  
5. Return total count of inserted/updated questions.

### 8.4 SRS Scheduling (Backend)

- Implement a simple SM-2 or similar: given outcome (again/hard/good/easy), compute next_due_at and update card state.  
- Persist in `cards` and append row to `review_logs` with next_due_at.

### 8.5 Technology Suggestions

- **Language:** Rust (edition 2021).  
- **HTTP:** axum or actix-web.  
- **DB:** rusqlite or sqlx (SQLite).  
- **Migrations:** refinery or sqlx migrate.  
- **Config:** DB path from env or config file; default under Application Support.

---

## 9. Import/Export Format

### 9.1 Canonical JSON (Import)

**Top level:** Either an array of question objects, or an object with key `"questions"` whose value is an array.

**Per-question object:**

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| question_text | string | Yes | Body of the question (may contain HTML; backend/frontend will strip for display if needed). |
| correct_answer | string | Yes | Correct answer (or first correct for MC). |
| options | array of string or string | No | Multiple choice options; if string, newline-separated. |
| question_type | string | No | Default e.g. "multiple_choice"; see appendix for allowed values. |
| kind | string | No | "memory" or "practice"; default e.g. "memory". |
| explanation | string | No | Shown after answer. |
| deck_name | string | No | Create/find deck by this name. |
| extra | string | No | Optional metadata. |
| source | string | No | Optional source. |
| tags | array of string | No | Tag names; create/link as needed. |
| estimated_minutes | number | No | Integer. |

**Example (minimal):**

```json
[
  {
    "question_text": "What is 2+2?",
    "correct_answer": "4",
    "question_type": "short_answer",
    "kind": "memory"
  }
]
```

**Example (with wrapper and full fields):**

```json
{
  "questions": [
    {
      "question_text": "Which algorithm is used for X?",
      "correct_answer": "A",
      "options": ["A", "B", "C", "D"],
      "question_type": "multiple_choice",
      "kind": "practice",
      "explanation": "Because...",
      "deck_name": "ECE 422",
      "tags": ["theory"],
      "estimated_minutes": 2
    }
  ]
}
```

### 9.2 CSV (Optional)

- Columns: at least `question`, `correct_answer`; optional `options` (e.g. pipe-separated), `type`, `kind`, `deck_name`, etc.  
- On import, normalise to the same per-question Swift struct before calling `QuestionRepository.upsert(...)`.

---

## 10. Key Algorithms & Business Logic

### 10.1 Cram Filter (Critical)

- **Theory** tab: `WHERE questions.kind = 'memory'` (or enum equivalent).  
- **Practice** tab: `WHERE questions.kind = 'practice'`.  
- **Do not** filter by tag names (e.g. "theory" or "practice"); only by `questions.kind`.  
- Order can be arbitrary or by id; optionally randomize for variety.

### 10.2 FSRS Scheduling (Study Session)

1. `StudyRepository.fetchDueCards()` → SQL: `SELECT ... FROM cards JOIN questions WHERE due_at <= datetime('now') ORDER BY due_at`.
2. `StudySessionView` shows the first card via `QuestionCardView`.
3. User selects rating (`again | hard | good | easy`) via `RatingButton`.
4. `FSRSService.schedule(card, rating:)` → returns updated `FSRSCard` (pure, no I/O).
5. `StudyRepository.saveReview(updatedCard, log:)` writes card update + inserts `ReviewLog` in one transaction.
6. Advance to next card; when list exhausted show session summary.

### 10.3 Import Upsert (QuestionRepository)

- All work inside a single `db.write { }` transaction in Swift:
  - Get or create deck by `deck_name` (`INSERT OR IGNORE INTO decks (name)`).
  - Insert or update question; use `db.lastInsertedRowID` for new `question_id`.
  - `INSERT OR IGNORE INTO cards (question_id, due_at, state)` — card created only once.
  - For each tag name: `INSERT OR IGNORE INTO tags (name)`; then `INSERT OR IGNORE INTO question_tags`.
- Roll back full transaction on any error.
- Return count of questions processed.

### 10.4 Question Display (Frontend)

- Always show question text in a **native** control (SwiftUI `Text`).  
- If content is HTML: strip tags and decode entities via `plainTextFromHTML(_:)` so that no WKWebView is required for the main body (avoids sandbox crash).  
- **plainTextFromHTML behavior:** (1) Decode entities: `&amp;` → `&`, `&lt;` → `<`, `&gt;` → `>`, `&quot;` → `"`, `&#39;` or `&apos;` → `'`, `&nbsp;` → space. (2) Replace block-level tags (e.g. `div`, `p`, `br`, `tr`, `li`) with newline before stripping. (3) Remove all remaining HTML tags. (4) Collapse multiple newlines/spaces if desired.  
- Options: render as native list of `Text` (no WebView).

---

## 11. Agent Recreation Guide (Step-by-Step)

### 11.1 Prerequisites

- **macOS:** 14 (Sonoma) or later.  
- **Xcode:** 15 (Swift 5.9).  
- **Swift Package:** GRDB 7 (`https://github.com/groue/GRDB.swift.git`, `.upToNextMajorVersion(from: "7.0.0")`).

### 11.2 Xcode Project / Folder Layout

```
QBank/
├── Package.swift               # or QBank.xcodeproj
├── QBank/
│   ├── QBankApp.swift          # @main; creates AppState
│   ├── AppState.swift          # ObservableObject; owns db + all repos
│   ├── Models/
│   │   ├── Deck.swift
│   │   ├── Question.swift
│   │   ├── Card.swift          # FSRSCard fields here or separate FSRSCard struct
│   │   ├── Tag.swift
│   │   ├── ReviewLog.swift
│   │   ├── PracticeLog.swift
│   │   └── AppSettings.swift
│   ├── Database/
│   │   ├── AppDatabase.swift
│   │   ├── DeckRepository.swift
│   │   ├── QuestionRepository.swift
│   │   ├── StudyRepository.swift
│   │   ├── CramRepository.swift
│   │   ├── SettingsRepository.swift
│   │   └── AnalyticsRepository.swift
│   ├── Services/
│   │   ├── FSRSService.swift
│   │   ├── ImageStorageService.swift
│   │   └── NotificationService.swift
│   ├── Design/
│   │   └── DesignTokens.swift
│   ├── Components/
│   │   ├── QuestionCardView.swift
│   │   ├── RichContentView.swift
│   │   ├── RichTextEditor.swift
│   │   ├── QBCard.swift
│   │   ├── QBButton.swift
│   │   ├── RatingButton.swift
│   │   ├── TagChip.swift
│   │   ├── HealthBar.swift
│   │   ├── SkeletonView.swift
│   │   ├── EmptyStateView.swift
│   │   └── ConfirmSheet.swift
│   ├── Views/
│   │   ├── ContentView.swift       # NavigationSplitView root
│   │   ├── Sidebar/
│   │   │   └── SidebarView.swift
│   │   ├── Home/
│   │   │   ├── HomeView.swift
│   │   │   ├── ClassHealthView.swift
│   │   │   └── StudyHeatmapView.swift
│   │   ├── Study/
│   │   │   ├── StudyView.swift
│   │   │   └── StudySessionView.swift
│   │   ├── Cram/
│   │   │   ├── CramView.swift
│   │   │   └── CramSessionView.swift
│   │   ├── AddQuestion/
│   │   │   └── AddQuestionView.swift
│   │   ├── EditQuestion/
│   │   │   └── EditQuestionView.swift
│   │   ├── DeckManager/
│   │   │   └── DeckManagerView.swift
│   │   ├── Import/
│   │   │   └── ImportView.swift
│   │   └── Settings/
│   │       └── SettingsView.swift
│   ├── Resources/
│   │   ├── katex.min.js
│   │   ├── katex.min.css
│   │   ├── auto-render.min.js
│   │   └── fonts/
│   ├── Assets.xcassets
│   ├── Info.plist
│   └── QBank.entitlements
└── QBankTests/
    ├── FSRSServiceTests.swift
    └── RepositoryTests.swift
```

### 11.3 Implementation Order

1. **Package / project setup:** Create macOS app target; add GRDB via SPM; enable App Sandbox in entitlements (`com.apple.security.app-sandbox = true`, `com.apple.security.files.user-selected.read-write = true`).
2. **Models:** Define `Deck`, `Question`, `Card`, `Tag`, `ReviewLog`, `PracticeLog`, `AppSettings` as `Codable` + GRDB `FetchableRecord` + `MutablePersistableRecord`.
3. **AppDatabase:** Implement `DatabaseMigrator` with SQL from §5.2 + §5.3; seed 5 decks on v1.
4. **Repositories:** Implement each repository in the order: `DeckRepository` → `QuestionRepository` (with upsert) → `StudyRepository` → `CramRepository` → `SettingsRepository` → `AnalyticsRepository`.
5. **FSRSService:** Implement pure scheduling logic; verify with `FSRSServiceTests`.
6. **AppState:** Wire `AppDatabase` + all repositories + services; expose as `@EnvironmentObject`.
7. **DesignTokens:** Define all colours, fonts, spacing constants.
8. **ContentView + SidebarView:** `NavigationSplitView` skeleton; sidebar items linking all screens.
9. **HomeView:** Due-card badge (from `studyRepo.fetchDueCards().count`); `ClassHealthView`; `StudyHeatmapView`.
10. **RichContentView:** `plainTextFromHTML(_:)`; SwiftUI `Text` only — no WKWebView.
11. **QuestionCardView:** Generic card renderer; type-aware options display.
12. **StudyView + StudySessionView:** Full FSRS study loop.
13. **CramView + CramSessionView:** Kind-filtered cram loop; practice logging.
14. **AddQuestionView:** Full form → `QuestionRepository.upsert(...)`.
15. **EditQuestionView:** Pre-filled form → update via `QuestionRepository`.
16. **DeckManagerView:** List/delete/rename decks via `DeckRepository`.
17. **ImportView:** `fileImporter` modifier; parse JSON; call `QuestionRepository.upsert` in transaction; show count.
18. **SettingsView:** Read/write via `SettingsRepository`.
19. **Tests:** Ensure `RepositoryTests` and `FSRSServiceTests` pass with in-memory / temp-file `AppDatabase`.

### 11.4 Testing

- **`FSRSServiceTests`:** Pure unit tests; no DB; verify all four rating outcomes for `new`, `review`, and `relearning` states.
- **`RepositoryTests`:** Create `AppDatabase` with a temp SQLite path per test; verify seeded decks (`count == 5`, first name `"CH E 243"`); test upsert, delete, settings get/set.
- **Manual E2E:** Import reference JSON → confirm Library count; run Study session → confirm card state changes; run Cram Theory → confirm only `kind = 'memory'` questions appear.

### 11.5 Sample Data

- Create a small JSON (5–10 questions) with mixed types and kinds (memory/practice) and one deck; use for import and Cram tests.  
- Reference sample: ECE 422 deck (22 questions: MC, short answer, cloze, numeric, multi-step) if available as `ece422_lecture18_asymmetric_encryption.json`.

---

## 12. Known Issues & Resolutions

| Issue | Cause | Resolution |
|-------|--------|------------|
| Blank question text in Study/Cram | WKWebView loading KaTeX from app Resources; App Sandbox blocks WebContent from creating sandbox extension for Resources. | Do not use WKWebView for question body. Use native SwiftUI `Text`; strip HTML to plain text via `plainTextFromHTML`. |
| Cram shows "No questions" or wrong set | Filtering by tag names ("theory"/"practice") instead of question kind. | Filter Cram by `questions.kind` only: Theory = `memory`, Practice = `practice`. |
| Import reports "0 questions" or fails | `AppDatabase` not ready, or `QuestionRepository` nil. | Ensure `AppDatabase` is initialised in `AppState.init()` before any view renders; guard in `ImportView`: if not ready, show "Database not ready. Please restart the app and try again." |
| NOT NULL created_at / reviewed_at error | Client sends null for timestamp columns. | Omit timestamp fields on insert so DB default (CURRENT_TIMESTAMP) applies; or ensure backend never inserts null. |
| Crash or bad state after insert | Force-unwrap on question.id or tag.id after insert. | Use `db.lastInsertedRowID` and optional binding in GRDB write block; never force-unwrap. |
| WebContent crash | WKWebView + sandbox + file URL to Resources. | Avoid WKWebView for main content; use native text only until sandbox-safe rich renderer is available. |

---

## 13. Appendix: Question Types, Kinds & Sample Data

### 13.1 Question Types (question_type)

- `multiple_choice` — options array or newline-separated; correct_answer is selected option.  
- `short_answer` — user types; correct_answer is string (exact or normalized).  
- `cloze` — fill-in-blank; options/correct_answer per blank if needed.  
- `numeric` — numeric answer; correct_answer is number or range.  
- `multi_step` — multiple parts; can be stored as structured extra or multiple rows; for MVP, single question_text with parts and one correct_answer or JSON in extra.

### 13.2 Question Kinds (kind)

- `memory` — theory; used for Cram "Theory" tab.  
- `practice` — practice; used for Cram "Practice" tab.

### 13.3 Sample JSON (Minimal and Full)

**Minimal (one question):**

```json
[
  {
    "question_text": "What is the time complexity of binary search?",
    "correct_answer": "O(log n)",
    "question_type": "short_answer",
    "kind": "memory",
    "deck_name": "Algorithms"
  }
]
```

**Full (one question, all optional fields):**

```json
{
  "questions": [
    {
      "question_text": "Which of these is a symmetric cipher?",
      "correct_answer": "AES",
      "options": ["AES", "RSA", "ECC", "DH"],
      "question_type": "multiple_choice",
      "kind": "practice",
      "explanation": "AES is symmetric; RSA/ECC/DH are asymmetric or key exchange.",
      "deck_name": "ECE 422",
      "extra": "{\"topic\":\"crypto\"}",
      "source": "Lecture 18",
      "tags": ["crypto", "theory"],
      "estimated_minutes": 2
    }
  ]
}
```

### 13.4 Reference to Existing Docs

- If the project contains **QUESTION_CREATION_GUIDE.md**, the agent should align question types, kinds, and JSON format with that guide.  
- If present, **ece422_lecture18_asymmetric_encryption.json** (or similar) is the reference 22-question deck for ECE 422 (MC, short answer, cloze, numeric, multi-step).

---

## 14. Reference Implementation Architecture Map

Full module map inferred from `QBank-macOS` (Xcode 15 project, Swift 5.9, GRDB 7, macOS 14).

### 14.1 File Inventory

#### App
| File | Role |
|------|------|
| `QBankApp.swift` | `@main`; creates `AppState`; injects `.environmentObject` |
| `AppState.swift` | `ObservableObject`; owns `AppDatabase` + all repos + services |
| `ContentView.swift` | Root `NavigationSplitView`; contains `SidebarView` + detail router |

#### Models
| File | GRDB Protocols | Notes |
|------|---------------|-------|
| `Deck.swift` | `FetchableRecord`, `MutablePersistableRecord` | |
| `Question.swift` | `FetchableRecord`, `MutablePersistableRecord` | Holds `kind`, `extra`, `source`, `estimatedMinutes` |
| `Card.swift` | `FetchableRecord`, `MutablePersistableRecord` | Includes all FSRS fields (§5.3) |
| `Tag.swift` | `FetchableRecord`, `MutablePersistableRecord` | |
| `ReviewLog.swift` | `FetchableRecord`, `MutablePersistableRecord` | Outcome string: `again\|hard\|good\|easy` |
| `PracticeLog.swift` | `FetchableRecord`, `MutablePersistableRecord` | |
| `AppSettings.swift` | Plain `Codable` | Loaded/saved via `SettingsRepository` |

#### Database
| File | Role |
|------|------|
| `AppDatabase.swift` | Opens `DatabaseQueue`; runs `DatabaseMigrator`; seeds decks |
| `DeckRepository.swift` | CRUD for `decks` |
| `QuestionRepository.swift` | CRUD + upsert (creates card + tags in same tx) |
| `StudyRepository.swift` | `fetchDueCards()` + `saveReview()` (writes card + review_log) |
| `CramRepository.swift` | `fetchQuestions(kind:)` + `logPractice(questionId:)` |
| `SettingsRepository.swift` | Key-value store in a `settings` table |
| `AnalyticsRepository.swift` | Aggregate queries for Home dashboard |

#### Services
| File | Role |
|------|------|
| `FSRSService.swift` | Pure FSRS scheduling; `schedule(FSRSCard, FSRSRating) -> FSRSCard` |
| `ImageStorageService.swift` | Save/load question images under Application Support |
| `NotificationService.swift` | Daily local study-reminder notifications |

#### Design
| File | Role |
|------|------|
| `DesignTokens.swift` | Centralised colours, fonts, spacing, radii |

#### Components
| File | Role |
|------|------|
| `QuestionCardView.swift` | Generic question display (body + type-specific input) |
| `RichContentView.swift` | Native `Text` with `plainTextFromHTML(_:)` |
| `RichTextEditor.swift` | Plain-text editor for question/explanation fields |
| `LaTeXRenderer.swift` | WKWebView-based LaTeX renderer (not used for body; future use) |
| `QBCard.swift` | Reusable card container component |
| `QBButton.swift` | Styled button using design tokens |
| `RatingButton.swift` | FSRS rating button (again / hard / good / easy) |
| `TagChip.swift` | Pill tag display |
| `HealthBar.swift` | Progress bar for deck health in `ClassHealthView` |
| `SkeletonView.swift` | Loading placeholder |
| `EmptyStateView.swift` | "No items" placeholder with icon + message |
| `ConfirmSheet.swift` | Reusable delete-confirmation sheet |

#### Views
| File | Screen |
|------|--------|
| `SidebarView.swift` | macOS sidebar; links all sections |
| `HomeView.swift` | Dashboard: due-count badge, heatmap, class health |
| `ClassHealthView.swift` | Per-deck progress bars |
| `StudyHeatmapView.swift` | GitHub-style activity heatmap from `review_logs` / `practice_logs` |
| `StudyView.swift` | Study entry; shows due count; launches `StudySessionView` |
| `StudySessionView.swift` | Card-by-card FSRS study loop |
| `CramView.swift` | Cram entry; Theory / Practice tab picker |
| `CramSessionView.swift` | Card-by-card cram loop (no SRS) |
| `AddQuestionView.swift` | Create-question form |
| `EditQuestionView.swift` | Edit-question form |
| `DeckManagerView.swift` | List / create / delete decks |
| `ImportView.swift` | File picker + JSON import + result banner |
| `SettingsView.swift` | App preferences |

#### Resources
| File | Purpose |
|------|---------|
| `katex.min.js` | KaTeX renderer (bundled for `LaTeXRenderer`) |
| `katex.min.css` | KaTeX styles |
| `auto-render.min.js` | KaTeX auto-render extension |
| `fonts/` | KaTeX fonts (`.gitkeep` placeholder in reference impl) |
| `Assets.xcassets` | App icon and image assets |

#### Tests
| File | What It Tests |
|------|---------------|
| `FSRSServiceTests.swift` | `FSRSService.schedule` — all four ratings × new/review/relearning states |
| `RepositoryTests.swift` | `AppDatabase` seeding (5 decks, first = "CH E 243"); `QuestionRepository` upsert/fetch/delete; `SettingsRepository` get/set |

### 14.2 Dependency Graph (Simplified)

```
QBankApp
  └── AppState
        ├── AppDatabase  (GRDB DatabaseQueue)
        ├── DeckRepository        → AppDatabase
        ├── QuestionRepository    → AppDatabase
        ├── StudyRepository       → AppDatabase + FSRSService
        ├── CramRepository        → AppDatabase
        ├── SettingsRepository    → AppDatabase
        ├── AnalyticsRepository   → AppDatabase
        ├── FSRSService           (pure, no deps)
        ├── ImageStorageService   (file system)
        └── NotificationService   (UNUserNotifications)

Views consume AppState via @EnvironmentObject
Components receive data as arguments (no direct DB access)
```

### 14.3 Entitlements

```xml
<key>com.apple.security.app-sandbox</key><true/>
<key>com.apple.security.files.user-selected.read-write</key><true/>
```

- App Sandbox is **enabled**. Do not add WebContent file-access entitlements (causes crash with WKWebView + local Resources). All question body rendering uses native SwiftUI `Text` via `RichContentView`.

---

**End of SRS and Recreation Guide.**  
This document is the single source of truth for recreating QBank as a pure macOS Swift/SwiftUI application with GRDB in-process persistence.
