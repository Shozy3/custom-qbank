# Changelog

All notable changes to QBank are documented here.

Format follows [Keep a Changelog](https://keepachangelog.com/en/1.0.0/).

---

## [Unreleased]

### Changed
- Reorganised repository layout: documentation moved to `docs/`, sample JSON imports moved to `samples/`
- Improved `.gitignore` with structured sections and clearer comments

---

## [1.0.0] — 2026-02-24

Initial release of QBank — a native macOS spaced-repetition flashcard and exam app.

### Added
- Full question bank with decks, tags, classes, and formula sheets
- FSRS v4.5 spaced-repetition scheduling engine (`FSRSService.swift`)
- Study mode with five-tier rating (Again / Hard / Good / Easy / Perfect)
- Cram mode (scheduling-neutral drill sessions)
- Timed mock exam builder with history and replayable results
- JSON bulk import with LaTeX, HTML entity, and multiple-choice support
- Activity heatmap and class-level health analytics
- Local push notifications for daily review reminders
- 4-migration SQLite schema via GRDB (`AppDatabase.swift` v1–v4)
- 182 unit and integration tests (45 FSRSService + 137 Repository)

### Fixed
- **Double-submit bug**: `submitExam()` callable simultaneously from timer expiry and manual submit button — guarded with `hasSubmitted` boolean (`ExamSessionView.swift`)
- **Force-unwrap crashes**: Removed `session.id!`, `question.id!`, `s.id!` force unwraps in `ExamSessionView`, `ExamHistoryView`, `SettingsView`, and `StudyRepository` — replaced with safe `guard let` patterns
- **Missing UNIQUE constraint**: `exam_answers(exam_session_id, question_id)` had no uniqueness enforcement — migration v4 adds `idx_exam_answers_session_question` index
- **Nondeterministic answer replay**: `fetchAnswers(for:)` had no ORDER BY — added `.order(ExamAnswer.Columns.id)` for deterministic exam replay
- **N+1 database query**: `computeTagStats()` was called on every SwiftUI `body` re-render in `ExamResultsView` — cached in `@State var loadedTagStats` populated once in `.onAppear`
