# QBank AI Question JSON Generation Specification

Version: 2.0  
Target app: QBank macOS (SwiftUI + GRDB)  
Last updated: 2026-02-24

---

## 1) Purpose

This document is a **strict contract + operational playbook** for any AI agent that must transform course material into a `.json` file that imports cleanly into QBank.

Use this file alongside source material (slides, textbook chapters, notes, transcripts, lab docs) to produce import-ready question sets.

If the agent follows this spec exactly, generated JSON will be compatible with QBank’s importer and runtime behavior.

---

## 2) Compatibility Facts (Ground Truth from App Code)

QBank import accepts **exactly two top-level JSON shapes**:

1. A raw array:

```json
[
  { "question_text": "...", "correct_answer": "..." }
]
```

2. An object wrapper:

```json
{
  "questions": [
    { "question_text": "...", "correct_answer": "..." }
  ]
}
```

The importer decodes each item using these fields:

- Required:
  - `question_text` (string)
  - `correct_answer` (string)
- Optional:
  - `options` (string OR array of strings)
  - `question_type` (string enum; defaults to `multiple_choice` if missing/invalid)
  - `kind` (string enum; defaults to `memory` if missing/invalid)
  - `explanation` (string)
  - `class_name` (string; must be one of the 5 fixed class names — see Section 2.2)
  - `chapter` (string; free-form chapter name within the class; defaults to `General`)
  - `deck_name` (string; **legacy** — still accepted; parsed as `CLASS - CHAPTER` if it contains ` - `)
  - `extra` (string)
  - `source` (string)
  - `tags` (array of strings)
  - `estimated_minutes` (integer)

Important runtime behavior:

- `options` array is normalized and stored as a JSON string internally.
- For `multiple_choice`, correctness is checked by **exact string match** (case-insensitive + trim) between selected option text and `correct_answer`.
- For non-MC types, user-typed answer is compared to `correct_answer` with case-insensitive + trim exactness.
- Questions are organized in a two-level hierarchy: **class → chapter**. Use `class_name` + `chapter` to place cards precisely.
- HTML in text is rendered as stripped plain text; **LaTeX math delimiters are rendered natively** (`$...$`, `\(...\)`, `\[...\]`). You may include inline LaTeX math.

### 2.1 SRS-Integrated Compatibility Requirements (Single-Doc Addendum)

These points are pulled from the SRS/recreation guide and are treated as **generation-time requirements** in this spec so agents do not need to cross-reference another file.

1. **Cram mode depends on `kind` only**
  - Theory tab = `kind: "memory"`
  - Practice tab = `kind: "practice"`
  - Do not encode cram routing in tags (e.g., `"theory"`, `"practice"` tags are optional metadata only).

2. **Import contract fields to support**
  - Import pipeline expects: `question_text`, `correct_answer`, optional `options`, `question_type`, `kind`, `explanation`, `class_name`, `chapter`, `extra`, `source`, `tags`, `estimated_minutes`.
  - Always emit canonical names above (no aliases). `deck_name` is accepted but deprecated.

3. **Class/chapter hierarchy implied by importer**
  - Cards belong to a **class** (fixed list) and a **chapter** (free-form label within the class).
  - `class_name` must match one of the 5 fixed class names exactly (see Section 2.2).
  - `chapter` is a free-form label; auto-created if it does not already exist.
  - Cards are auto-created for new questions. Tags are created/linked if provided.
  - Always provide stable `class_name` and `chapter` for deterministic placement.

4. **Text rendering constraints**
  - Question body is rendered with native SwiftUI Text after HTML stripping.
  - LaTeX math ( `$...$`, `\(...\)`, `\[...\]`) is rendered natively via MathJax/LaTeXSwiftUI.
  - Do not rely on HTML layout, CSS, JS, or WebView behavior for correctness.
  - Plain-text and LaTeX math are both valid; prefer LaTeX for formulas.

5. **Importer shape policy**
  - App accepts both top-level array and wrapper object.
  - For deterministic generation and extensibility, this spec mandates wrapper object: `{ "questions": [...] }`.

6. **Recommended sample-set profile for smoke tests**
  - For quick validation datasets, generate 5–10 items with mixed `question_type` values and both `memory` and `practice` kinds.
  - For fuller lecture decks, generate larger mixed sets while preserving enum correctness and MC answer integrity.

### 2.2 Fixed Class Names (Authoritative List)

QBank uses exactly **5 fixed course classes**. Every question must belong to one of them.

| `class_name` value | Description |
|---|---|
| `ECE 422` | Computer Security |
| `CH E 243` | Chemical Engineering Thermodynamics |
| `ECE 420` | Digital Signal Processing |
| `ENG M 401` | Engineering Economics |
| `CMPUT 204` | Algorithms I |

- `class_name` must match **exactly** (case-sensitive, spacing preserved).
- If `class_name` is missing or unrecognized, questions default to `ECE 422`.
- Do **not** invent new classes; use the closest existing match.

---

## 3) Canonical Schema to Generate

### 3.1 Strongly Recommended Top-Level Shape

Prefer wrapper object for extensibility:

```json
{
  "questions": [ /* items */ ]
}
```

### 3.2 Canonical Question Item

```json
{
  "question_text": "string, required",
  "correct_answer": "string, required",
  "options": ["string", "string"],
  "question_type": "multiple_choice | short_answer | cloze | numeric | multi_step",
  "kind": "memory | practice",
  "explanation": "string",
  "class_name": "ECE 422 | CH E 243 | ECE 420 | ENG M 401 | CMPUT 204",
  "chapter": "string (free-form chapter name within the class)",
  "extra": "string",
  "source": "string",
  "tags": ["string", "string"],
  "estimated_minutes": 2
}
```

> **Legacy field:** `deck_name` (string) is still accepted. If it contains ` - ` (e.g. `"ECE 422 - Asymmetric Encryption"`), it is auto-split into `class_name` and `chapter`. Prefer the explicit two-field format for new content.

### 3.3 Field Requirements Matrix

| Field | Type | Required | Allowed Values / Constraints | App Behavior |
|---|---|---:|---|---|
| `question_text` | string | Yes | Non-empty | Import fails if absent/wrong type |
| `correct_answer` | string | Yes | Non-empty | Compared with user answer using trim+lowercase equality |
| `options` | string or string[] | No | For MC, provide at least 2 options | Array preferred; string can be newline-separated |
| `question_type` | string | No | `multiple_choice`, `short_answer`, `cloze`, `numeric`, `multi_step` | Invalid/missing => defaults to `multiple_choice` |
| `kind` | string | No | `memory`, `practice` | Invalid/missing => defaults to `memory` |
| `explanation` | string | No | Any reasonable length | Displayed after answer |
| `class_name` | string | No | One of the 5 fixed class names (Section 2.2) | Missing/unknown => defaults to `ECE 422` |
| `chapter` | string | No | Free-form chapter label | Missing => `General`; chapter auto-created if needed |
| `deck_name` | string | No | **Legacy.** `"CLASS - CHAPTER"` format or bare class name | Parsed for backward compat; prefer `class_name`+`chapter` |
| `extra` | string | No | Any JSON-serialized string or metadata text | Stored as text only |
| `source` | string | No | Human-readable provenance | Stored as text |
| `tags` | string[] | No | Clean, short labels | Whitespace-only tags are ignored |
| `estimated_minutes` | integer | No | Positive integer recommended | Stored nullable integer |

---

## 4) Strict Generation Rules for AI Agents

The generating AI must obey all rules below.

### Rule A — Always produce valid JSON

- Output must parse under RFC 8259 JSON.
- No trailing commas.
- Use double quotes for keys and string values.
- No comments.

### Rule B — Never omit required keys

Every question object must include:

- `question_text`
- `correct_answer`

### Rule C — Use app enum values exactly

- `question_type`: one of
  - `multiple_choice`
  - `short_answer`
  - `cloze`
  - `numeric`
  - `multi_step`
- `kind`: one of
  - `memory`
  - `practice`

No aliases (`mcq`, `theory`, `prac`, etc.) unless transformed to canonical values.

### Rule D — Multiple choice correctness contract

If `question_type == "multiple_choice"`:

1. `options` must exist.
2. Prefer `options` as JSON array of strings.
3. Provide at least 2 non-empty options.
4. `correct_answer` must be **exactly one of the option strings**.
5. Avoid option prefixes in value (e.g., avoid storing `"A) ..."` unless all options use same format and `correct_answer` matches exactly).

### Rule E — Non-MC question contracts

For `short_answer`, `cloze`, `numeric`, and `multi_step`:

- You may omit `options`.
- `correct_answer` must be explicit and unambiguous.
- For numeric, include canonical representation in `correct_answer` (e.g., `"9.81 m/s^2"` or `"42"`).

### Rule F — Class + Chapter assignment policy

- Always set `class_name` to one of the 5 fixed class names (see Section 2.2).
- Always set `chapter` to a descriptive topic label within that class.
- Use a stable, consistent chapter name for all items from the same lecture/topic:
  - `"chapter": "Asymmetric Encryption"`
  - `"chapter": "Dijkstra's Algorithm"`
  - `"chapter": "Heat Capacity"`
- Do not create near-duplicate chapter labels (`"Asymm Enc"`, `"Asymmetric Enc"`, `"asymmetric encryption"` should be normalized to one)
- Use `class_name` only (no `deck_name`) for new content to avoid ambiguity.

### Rule G — Tag hygiene

- Tags should be concise and lowercase kebab/snake/camel format, consistently chosen.
- No empty tags.
- Recommended 1–5 tags per item.
- Example: `["thermodynamics", "first-law", "exam2"]`

### Rule H — Explanation quality

- Explanations should be 1–4 sentences.
- Include why the answer is correct and (for MC) why key distractors are wrong when useful.
- Avoid references to unavailable context (“as shown in image above”) unless that image context is included in question text.

### Rule I — Use LaTeX for math

Since UI now renders LaTeX natively:

- Prefer LaTeX delimiters for inline math: `$E = mc^2$`
- Prefer LaTeX delimiters for display math: `$$\frac{d}{dx}f(x)$$`
- Unicode math (e.g. `α`, `β`, `∑`) is acceptable for simple symbols.
- Do not encode math as HTML (e.g. `<sup>`, `&times;`).

### Rule J — `estimated_minutes`

- Use integer values only.
- Typical values: 1–5.
- Use higher values only for genuinely multi-step reasoning.

---

## 5) Type-Specific Authoring Patterns

### 5.1 `multiple_choice`

Recommended object shape:

```json
{
  "question_text": "Which cipher is symmetric?",
  "question_type": "multiple_choice",
  "options": ["RSA", "AES", "ECC", "Diffie-Hellman"],
  "correct_answer": "AES",
  "kind": "memory",
  "explanation": "AES is a symmetric block cipher; RSA and ECC are asymmetric, and Diffie-Hellman is key exchange.",
  "class_name": "ECE 422",
  "chapter": "Cryptography Fundamentals",
  "tags": ["crypto", "symmetric"],
  "estimated_minutes": 1
}
```

### 5.2 `short_answer`

```json
{
  "question_text": "State the time complexity of binary search on a sorted array.",
  "question_type": "short_answer",
  "correct_answer": "O(log n)",
  "kind": "memory",
  "explanation": "Binary search halves the search space each step, yielding logarithmic complexity.",
  "class_name": "CMPUT 204",
  "chapter": "Searching Algorithms",
  "tags": ["complexity", "search"],
  "estimated_minutes": 1
}
```

### 5.3 `cloze`

Use explicit blank markers in `question_text` and a concise `correct_answer`.

```json
{
  "question_text": "In TCP, the ________ flag initiates a connection.",
  "question_type": "cloze",
  "correct_answer": "SYN",
  "kind": "memory",
  "explanation": "The SYN flag is used in the first step of the TCP three-way handshake.",
  "class_name": "ECE 422",
  "chapter": "Network Protocols",
  "tags": ["tcp", "transport"],
  "estimated_minutes": 1
}
```

### 5.4 `numeric`

```json
{
  "question_text": "What is 12 × 12?",
  "question_type": "numeric",
  "correct_answer": "144",
  "kind": "practice",
  "explanation": "12 multiplied by 12 equals 144.",
  "class_name": "ENG M 401",
  "chapter": "Arithmetic Review",
  "tags": ["arithmetic"],
  "estimated_minutes": 1
}
```

### 5.5 `multi_step`

```json
{
  "question_text": "Given a first-order reaction with $k = 0.20\\,\\text{s}^{-1}$, compute the half-life and then the remaining fraction after 10 s.",
  "question_type": "multi_step",
  "correct_answer": "t1/2 = 3.47 s; remaining fraction after 10 s = 0.135",
  "kind": "practice",
  "explanation": "For first-order kinetics, $t_{1/2} = \\ln(2)/k$ and remaining fraction is $e^{-kt}$.",
  "class_name": "CH E 243",
  "chapter": "Reaction Kinetics",
  "tags": ["kinetics", "first-order"],
  "estimated_minutes": 3,
  "extra": "{\"rubric\":[\"compute half-life\",\"compute fraction\"]}"
}
```

---

## 6) End-to-End Pipeline for AI-Based Generation

Use this as the operational workflow.

### Step 1 — Ingest source material

- Parse and segment by topic/module/week.
- Extract key facts, definitions, formulas, processes, edge cases.
- Build a temporary concept map.

### Step 2 — Build question plan before writing items

For each topic, define target counts by type and difficulty:

- Foundational recall (`memory`, mostly `short_answer` / `multiple_choice`)
- Applied/problem solving (`practice`, mostly `numeric` / `multi_step`)

Recommended baseline mix per 50 questions:

- 20–25 multiple_choice
- 10–15 short_answer
- 5–8 cloze
- 5–8 numeric
- 2–5 multi_step

### Step 3 — Generate candidate items

For each item ensure:

- Single clear learning objective.
- One unambiguous correct answer.
- Difficulty fit.
- No dependence on unseen visual content.

### Step 4 — Normalize to QBank schema

Apply strict transforms:

- Canonicalize enums.
- Ensure required fields exist.
- Ensure MC `correct_answer` is one option string.
- Trim whitespace.
- Remove empty tags.
- Add `deck_name` and `kind` if absent.

### Step 5 — Validate

Run schema + semantic checks (see Sections 7 and 8).

### Step 6 — Emit final JSON only

- Output should be only JSON payload (unless caller asks for commentary).
- Wrap in `{ "questions": [...] }` by default.

---

## 7) Machine-Check Validation Rules (Recommended)

Before delivering output, the agent (or validator script) should enforce:

1. Top-level is array OR object with `questions` array.
2. Every item has string `question_text`, string `correct_answer`.
3. If present, `question_type` in allowed enum set.
4. If present, `kind` in allowed enum set.
5. If `question_type == multiple_choice`:
   - `options` exists
   - options normalized to array length >= 2
   - `correct_answer` in options
6. `tags` is array of strings if present.
7. `estimated_minutes` is integer if present.
8. No null required fields.
9. No duplicate exact question strings within same deck (recommended quality rule).

---

## 8) Human QA Checklist (High Value)

Use this short manual pass after machine validation:

- Are distractors plausible but clearly incorrect?
- Is wording concise and not trick-based unless intentionally advanced?
- Is `kind` aligned with intent (`memory` recall vs `practice` application)?
- Are explanations accurate and not circular?
- Are deck names consistent and non-duplicative?
- Are there accidental answer leaks in question wording?

---

## 9) Common Failure Modes and Fixes

### Failure: Invalid enum values

Bad:

```json
{"question_type":"mcq","kind":"theory"}
```

Fix:

```json
{"question_type":"multiple_choice","kind":"memory"}
```

### Failure: MC answer not equal to an option

Bad:

```json
{
  "question_type": "multiple_choice",
  "options": ["2", "3", "4"],
  "correct_answer": "Option C"
}
```

Fix:

```json
{
  "question_type": "multiple_choice",
  "options": ["2", "3", "4"],
  "correct_answer": "4"
}
```

### Failure: Missing required keys

Bad:

```json
{ "question_type": "short_answer" }
```

Fix:

```json
{
  "question_text": "...",
  "correct_answer": "...",
  "question_type": "short_answer"
}
```

### Failure: Non-integer estimated time

Bad:

```json
{ "estimated_minutes": 1.5 }
```

Fix:

```json
{ "estimated_minutes": 2 }
```

---

## 10) Copy-Paste Prompt Template for an AI Generator

Use the following as the system/developer instruction for a generation run:

```text
You are generating JSON for QBank import.

Hard requirements:
- Output valid JSON only.
- Top-level format must be: {"questions":[...]}.
- Every question must include:
  - question_text (string, non-empty)
  - correct_answer (string, non-empty)
- Allowed question_type values only:
  - multiple_choice, short_answer, cloze, numeric, multi_step
- Allowed kind values only:
  - memory, practice
- If question_type is multiple_choice:
  - include options
  - options must contain at least 2 non-empty strings
  - correct_answer must exactly match one options entry
- Class and chapter fields:
  - class_name must be one of: "ECE 422", "CH E 243", "ECE 420", "ENG M 401", "CMPUT 204"
  - chapter is a free-form label for the topic within that class
  - Always include both class_name and chapter
- Optional fields allowed:
  - explanation (string)
  - extra (string)
  - source (string)
  - tags (array of strings)
  - estimated_minutes (integer)
- Math formatting:
  - Use LaTeX delimiters for math: $...$ for inline, $$...$$ for display.

Quality requirements:
- Avoid duplicates.
- Keep wording clear and course-faithful.
- Include concise explanations when helpful.
- Use deterministic class_name + chapter and consistent tags.

Now generate [N] questions from the provided course material.
Use class_name: "[CLASS NAME]" and chapter: "[UNIT/TOPIC]".
Use both memory and practice kinds where appropriate.
Return JSON only.
```

---

## 11) Example Fully-Compatible Output (Mixed Types)

```json
{
  "questions": [
    {
      "question_text": "Which algorithm finds shortest paths in a weighted graph with nonnegative edge weights?",
      "correct_answer": "Dijkstra's algorithm",
      "options": ["Breadth-first search", "Depth-first search", "Dijkstra's algorithm", "Topological sort"],
      "question_type": "multiple_choice",
      "kind": "memory",
      "explanation": "Dijkstra's algorithm is designed for nonnegative weighted shortest paths.",
      "class_name": "CMPUT 204",
      "chapter": "Graph Algorithms",
      "source": "Lecture 12",
      "tags": ["graphs", "shortest-path"],
      "estimated_minutes": 1
    },
    {
      "question_text": "State the recurrence for merge sort time complexity.",
      "correct_answer": "T(n) = 2T(n/2) + O(n)",
      "question_type": "short_answer",
      "kind": "memory",
      "explanation": "Merge sort recursively sorts two halves and merges in linear time.",
      "class_name": "CMPUT 204",
      "chapter": "Divide and Conquer",
      "source": "Lecture 6",
      "tags": ["merge-sort", "recurrence"],
      "estimated_minutes": 1
    },
    {
      "question_text": "The Master Theorem applies to recurrences of the form $T(n) = aT(n/b) + \\text{________}$.",
      "correct_answer": "f(n)",
      "question_type": "cloze",
      "kind": "memory",
      "explanation": "The standard form is $T(n) = aT(n/b) + f(n)$.",
      "class_name": "CMPUT 204",
      "chapter": "Asymptotic Analysis",
      "source": "Textbook Ch. 4",
      "tags": ["master-theorem"],
      "estimated_minutes": 1
    },
    {
      "question_text": "A heat exchanger operates at $\\Delta T = 30\\,^\\circ\\text{C}$ with $\\dot{Q} = 500\\,\\text{W}$. What is the thermal resistance $R$ in K/W?",
      "correct_answer": "0.06 K/W",
      "question_type": "numeric",
      "kind": "practice",
      "explanation": "$R = \\Delta T / \\dot{Q} = 30 / 500 = 0.06\\,\\text{K/W}$.",
      "class_name": "CH E 243",
      "chapter": "Heat Transfer",
      "source": "Problem Set 3",
      "tags": ["heat-transfer", "resistance"],
      "estimated_minutes": 2
    },
    {
      "question_text": "Given Amdahl's law with serial fraction $s = 0.1$ and $p = 8$ processors, compute speedup and efficiency.",
      "correct_answer": "Speedup = 4.71; Efficiency = 0.589",
      "question_type": "multi_step",
      "kind": "practice",
      "explanation": "$S = 1/(s + (1-s)/p) = 1/(0.1 + 0.9/8) = 4.71$; efficiency is $S/p$.",
      "class_name": "ECE 420",
      "chapter": "Parallel Processing",
      "source": "Lecture 3",
      "tags": ["amdahl", "parallel"],
      "estimated_minutes": 3,
      "extra": "{\"formula\":\"S=1/(s+(1-s)/p)\"}"
    }
  ]
}
```

---

## 12) Minimal JSON Schema (Draft-Style, Optional)

This is optional for external validators; QBank itself uses Swift decoding.

```json
{
  "$schema": "https://json-schema.org/draft/2020-12/schema",
  "type": "object",
  "required": ["questions"],
  "properties": {
    "questions": {
      "type": "array",
      "items": {
        "type": "object",
        "required": ["question_text", "correct_answer"],
        "properties": {
          "question_text": { "type": "string", "minLength": 1 },
          "correct_answer": { "type": "string", "minLength": 1 },
          "options": {
            "oneOf": [
              { "type": "string" },
              {
                "type": "array",
                "items": { "type": "string" },
                "minItems": 1
              }
            ]
          },
          "question_type": {
            "type": "string",
            "enum": ["multiple_choice", "short_answer", "cloze", "numeric", "multi_step"]
          },
          "kind": {
            "type": "string",
            "enum": ["memory", "practice"]
          },
          "explanation": { "type": "string" },
          "class_name": {
            "type": "string",
            "enum": ["ECE 422", "CH E 243", "ECE 420", "ENG M 401", "CMPUT 204"]
          },
          "chapter": { "type": "string" },
          "deck_name": { "type": "string", "description": "Legacy field; prefer class_name + chapter" },
          "extra": { "type": "string" },
          "source": { "type": "string" },
          "tags": {
            "type": "array",
            "items": { "type": "string" }
          },
          "estimated_minutes": { "type": "integer" }
        },
        "additionalProperties": false
      }
    }
  },
  "additionalProperties": false
}
```

---

## 13) Practical Defaults (If Source Material Is Sparse)

When uncertain, apply these defaults:

- `question_type`: `short_answer`
- `kind`: `memory`
- `class_name`: `ECE 422`
- `chapter`: `General`
- `estimated_minutes`: `1`
- `tags`: `[]`

Never default `correct_answer` to placeholder text. If answer cannot be determined from source, skip the item.

---

## 14) Deliverable Contract

When asked to produce the import file, return:

1. A single `.json` payload (no markdown wrapping unless requested).
2. UTF-8 encoded text.
3. Top-level `{ "questions": [...] }` object.
4. Questions ready for direct import via QBank Import view.

---

## 15) Final Pre-Delivery Gate (Must Pass)

- JSON parses successfully.
- All required fields present for all items.
- Enum values canonicalized.
- All MC answers are in options.
- `kind` values intentionally chosen for cram routing (`memory` vs `practice`), not inferred from tags.
- No nulls in required fields.
- `class_name` is one of the 5 fixed class names (Section 2.2); `chapter` is descriptive and consistent.
- Tags normalized.
- LaTeX math uses correct delimiters (`$...$`, `$$...$$`, `\(...\)`).
- Plain-text readability preserved alongside LaTeX.
- Question set reflects provided course material faithfully.

If all checks pass, deliver the JSON file.
