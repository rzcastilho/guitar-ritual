# Implementation Plan: Chord Editor and Box Root

**Branch**: `feature/042-chord-editor-and-box-root` | **Date**: 2026-12-13 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `specs/042-chord-editor-and-box-root/spec.md` (GitHub issue
#87; design source `docs/system-design/03-domain-components.md` §28, merged in PR #86; builds on
041 / PR #85, already merged on `main`)

## Summary

Chords gain a **root** and a **variation**, the box shows **notes or intervals** with the fingers
in a row below and the starting fret as a number at the left, and the editor replaces the
common-chord chips with **Root/Variation selects, computed suggested shapes, an automatic name and
a recognition status line**.

Technical approach:

- **Data.** Two optional keys `root` (`"C"…"B"`, ASCII sharps) and `variation` (the sixteen
  reference ids `maj m 7 … aug 5`) on each element of the existing `exercises.chords` jsonb list,
  plus `"T"` as a finger value. One new column `exercises.chord_label_mode text NOT NULL DEFAULT
  'notes'` with a check `IN ('notes','intervals')`, mapped by a custom Ecto type
  `ChordLabelMode` that rejects other submitted values and loads anything unknown (e.g. the earlier
  "fingers") as `notes`. Server validation extends `Fretmonk.Exercises.Chords` (FR-028).
- **Theory.** A new `assets/js/music/chords.ts`, re-exported from the music-theory entry point
  `music/theory.ts`, ports the reference `chordTheory`, `chordPcs`, `chordVoicings` and `chordGuess`
  as-is (variations table, interval labels, suggested shapes with ranking and bucket spread,
  recognition with slash chords). FR-025 is its Vitest acceptance table.
- **Box.** `assets/js/chords/view.ts` keeps one SVG renderer, adds the mini size, labels in
  circles and open markers, root accent, a fixed-height fingers row, the left fret number, and
  drops the caption. Every caller passes the label mode.
- **Editor.** The `ChordEditor` hook (`assets/js/chords/editor.ts` + `model.ts`) gains the label
  control (writing a new hidden `exercise[chord_label_mode]` input), the selects, shapes, auto
  name, status line and the T finger. It persists only through the exercise's explicit Save, as
  in 041.
- **Session and read-only views.** The session's chords head gains a view-only segmented control
  that starts on the exercise's mode and is never persisted; the template view and gallery
  publication views render in the stored mode (FR-030).
- **Copies.** `chord_label_mode` is added beside `chords` on every copy/serialization path; the
  publication snapshot writes it only when `intervals`, so existing publications stay "unchanged".

**Assumptions taken where the spec leaves a technical choice** (rejected alternatives in
[research.md](research.md)):

- Root stored as ASCII `C#` rather than `C♯` (R-02) — display converts.
- Variation ids are the reference ids, not the fretboard's `formulas.json` ids (R-02, R-11).
- The label mode is a column, not a jsonb wrapper around the chord list (R-03).
- An unknown submitted label mode is a changeset error `chords.error.label_mode` (spec
  clarification, *assumed default*), while unknown stored values read as `notes` (R-03, R-04).
- The power chord's name key is the app key `fretboard.chord.power` (design `chord.power`), next to
  the existing variation names (R-11).
- The session control's state lives in the `Material` instance and resets whenever a block's
  material is shown (R-13).

## Technical Context

**Language/Version**: Elixir 1.20 on Erlang/OTP 28 (`mise.toml`); TypeScript (LiveView hooks in
`assets/js/`, checked by `npm run typecheck`), built with Node 24 (`mise.toml`).

**Primary Dependencies**: Phoenix 1.8 + Phoenix LiveView (versions in `mix.lock`), Ecto/Postgrex,
Jason, Gettext. Oban is present but unused here (no background job). No new Elixir or npm
dependency: the theory port and the box are plain TypeScript, SVG and DOM.

**Storage**: PostgreSQL 18 via Docker Compose (`compose.yaml`, service `db`, `localhost:5432`,
`pg_isready` healthcheck; `docker compose up --wait db`; `psql`/`pg_dump`/`pg_restore` through
`docker compose exec db`). One migration `add_chord_label_mode_to_exercises` (generated with
`mix ecto.gen.migration add_chord_label_mode_to_exercises`) adds `exercises.chord_label_mode` and
the check `exercises_chord_label_mode_valid`. `exercises.chords` rows are not rewritten.

**Testing**: ExUnit (`Fretmonk.DataCase`, `FretmonkWeb.ConnCase`, `Phoenix.LiveViewTest`,
`LazyHTML`); Vitest + happy-dom (`assets/test/`); Playwright 1.65.2 (`e2e/`, `@playwright/test`
pinned to the image's 1.65.2) against the real app and the Compose database, including the shared
conformance audit (`e2e/support/conformance.ts`). `mix precommit` is the final gate.

**Target Platform**: one Linux application node + managed PostgreSQL; evergreen browsers 320–1920
points wide, both themes.

**Project Type**: Phoenix web application, single Mix project (`lib/`, `assets/`, `priv/`,
`config/`, `test/`, `e2e/`).

**Performance Goals**: every editor interaction (select change, shape pick, cell press) re-renders
on the client in one frame; `suggestShapes` explores ≤ 10 windows × 3 bass strings × ≤ 3 ends with
≤ 5 options per string (worst case a few thousand leaves) and is memoized per (root, variation),
so it stays well under 16 ms. Session material adds no request and works offline after load
(Principle I). SC-001: a named chord from a suggested shape in under 30 s with no typing.

**Constraints**: chords and the label mode are saved only by the exercise's all-or-nothing Save
under the existing stale-tab check; existing chords (no root, numeric fingers) stay valid and
display unchanged except for the new box layout; no false "unpublished changes" on existing
publications; export format version unchanged; standard tuning only for boxes; every new string
in pt-BR and en-US; 44-point targets, no horizontal scroll at 320, `--fm-*` tokens only.

**Scale/Scope**: ≤ 1,000 users / ≤ 100 concurrent; ≤ 12 chords per exercise. 1 new column, 1 new
Ecto type, 1 changed validator; 1 new client theory file; 4 changed client chord files (and
`presets.ts` deleted); 3 changed screens (exercise editor, practice session, read-only
template/gallery material); ~8 copy/read paths gain one field. No new route.

All Technical Context items are resolved; research.md R-01 … R-19 records each decision.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

Constitution v1.5.0. Result before Phase 0: **PASS**. Result after Phase 1: **PASS** (no change).

- [x] **I. Practice never stalls**: the session control and boxes render from the already-loaded
  payload; blocks cached before this feature (no `chord_label_mode`, no `root`) read as notes; the
  chords block keeps 041's `try/catch` isolation, so a rendering error never reaches the timer. No
  new network dependency.
- [x] **II. Durable data on the server; owner checks**: root, variation and the label mode are
  stored on the exercise row and written only through `create_exercise`/`update_exercise` with the
  existing scope, ownership and `lock_version` checks; the session toggle is device-only view
  state and is deliberately never sent (FR-021). Timing/audio untouched.
- [x] **III. Timing and audio accuracy**: N/A — no metronome, timer, tuner, recorder, clip or audio
  code changes; chord playback is out of scope.
- [x] **IV. Privacy and untrusted content**: chord names stay user text rendered with
  `textContent`/`aria-label` only; root, variation and mode are closed enumerations validated on
  the server (FR-028). No new personal data; chords were already publishable/exportable exercise
  content.
- [x] **V. Accessible and bilingual**: native labelled selects; shape buttons with names and
  `aria-pressed`; label controls as named groups of pressed buttons; status line `role="status"`
  polite; T chip named "Thumb"; text alternative per string with note/interval and finger/thumb;
  root accent never the only cue (the circle text says it); 44-point targets, 320 reflow; every
  string in pt-BR and en-US (R-12, R-17, contracts/ui.md § 5).
- [x] **VI. Agnostic specs; simplest solution**: technical choices live only in this plan and
  research.md; one column + one Ecto type + an extended validator; theory ported as-is rather than
  redesigned; no service, cache table, job or dependency.
- [x] **VII. Autonomous development**: every acceptance scenario is automatable (Vitest for FR-025
  and model rules, ExUnit for validation/copies, Playwright for the issue's acceptance list); the
  picture comparison and screen-reader pass go to "Pre-merge manual verification" in `tasks.md`.
- [x] **VIII. Design system conformance**: built from 03 §28.2–28.5 and 02 components (native
  select, segmented control in pressed-button form, toggle chip, stepper, card/well, link
  button); pressed shape uses the constitution's selected state, `color.bg.selected` fill + `color.accent.default` border (replaces the `bg.sunken` fill in 03 §28.5, which is updated in the same pull request); the mini size is
  the documented variant (03 §28.2); new geometry values go to `tokens.json` → `tokens.css` first
  (R-08); `06-screens.md` already lists the 042 editor and session states (§3), and the registry
  rows for `/exercises/new`, `/exercises/:id`, `/practice`, `/gallery/plans/:key`,
  `/gallery/publications/:id`, `/gallery/plans/:key/exercises/:template_key`,
  `/gallery/publications/:id/exercises/:ref` get 03 §28.7 added; the conformance audit visits the new states. No
  §5.3 data format is introduced (fret numbers and intervals are not formatted values).
- [x] **Technology Stack**: Elixir + Phoenix contexts (`Exercises`, `Plans`, `Gallery`,
  `Publications`, `Templates`, `DataExport`); LiveView screens; the editor remains a client
  component persisting through the explicit exercise Save; chord theory lives in the single
  TypeScript music-theory module (`assets/js/music/`, entry `theory.ts`) shared by editor and
  session (R-05); Gettext + client catalog PT/EN; PostgreSQL. No deviation.
- [x] **Repository language**: all artifacts in en-US; Portuguese only in
  `priv/gettext/pt_BR`, `assets/js/i18n/locales/pt-BR.json` and the design strings file.
- [x] **Workflow gates**: tooling already declared (`.autonomous.toml`, `mise.toml`,
  `compose.yaml`); server domain logic covered by ExUnit, theory and model by Vitest (including
  FR-025); `tasks.md` must carry the registry + conformance-audit task for the touched routes and
  list manual checks under "Pre-merge manual verification"; no Principle III demonstration needed.

### Screens touched (Principle VIII, workflow rule)

| Screen | Route | Picture | Builds from |
|---|---|---|---|
| Exercise editor — chord section (label control, selects, suggested shapes, auto name, box with fingers row and fret number, status line, T chip; chips removed) | `/exercises/new`, `/exercises/:id` | `docs/system-design/screens/exercise-editor.png` (source `screens/source/Exercicio.dc.html`) | 03 §28.1–28.3 (data, box, text alternative), §28.5 (editor), §28.7 (theory); 02 select, segmented control (pressed-button form), toggle chip, stepper, card/well, text field + link button; 04 unsaved state, pressed state |
| Practice session — chords head with label control; new box | `/practice` | `docs/system-design/screens/session.png` (source `Sessao.dc.html`) | 03 §28.2, §28.4, §29; 02 segmented control, well |
| Read-only material — template view and published plan (stored mode; new box) | `/exercises/:id` (template), `/gallery/plans/:key`, `/gallery/publications/:id` | `docs/system-design/screens/published-plan.png` (source `Publicacao.dc.html`) | 03 §21–22, §28.2, §28.6 |
| Gallery exercise — read-only material (stored mode; new box) | `/gallery/plans/:key/exercises/:template_key`, `/gallery/publications/:id/exercises/:ref` | none; composition recorded in `docs/system-design/06-screens.md` §8 | 03 §21, §28.2, §28.6; 06 §8 |

## Project Structure

### Documentation (this feature)

```text
specs/042-chord-editor-and-box-root/
├── plan.md              # This file
├── research.md          # Phase 0: decisions R-01 … R-19
├── data-model.md        # Phase 1: chord keys, chord_label_mode column/type, theory types, editor transitions
├── quickstart.md        # Phase 1: run and validation guide
├── contracts/
│   ├── contexts.md      # Chords, ChordLabelMode, Exercise, Plans, Gallery, Snapshot, DataExport, Templates, editor LiveView/components
│   ├── chord-theory.md  # assets/js/music/chords.ts API + FR-025 acceptance table
│   └── ui.md            # DOM ids, hook events, box sizes, design → app string keys
├── checklists/          # from specify/clarify (existing)
└── tasks.md             # Phase 2 (/speckit-tasks, not created here)
```

### Source Code (repository root)

```text
lib/fretmonk/
├── exercises/chords.ex                  # CHANGED: root/variation/"T" validation + normalize (R-16)
├── exercises/chord_label_mode.ex        # NEW: Ecto type, cast strict / load lenient, read/1 (R-03)
├── exercises/exercise.ex                # CHANGED: field :chord_label_mode, cast, check_constraint
├── exercises.ex                         # CHANGED: material_payloads chord_label_mode
├── plans.ex                             # CHANGED: day_blocks select; insert_copy
├── gallery.ex                           # CHANGED: locked templates/detail selects
├── publications/snapshot.ex             # CHANGED: emit only when intervals; read via ChordLabelMode.read/1
├── data_export.ex                       # CHANGED: exercise "chord_label_mode"
├── templates.ex                         # CHANGED: display_attrs / prefill
└── templates/{input.ex,material_input.ex,material.ex}   # CHANGED: optional chord_label_mode

lib/fretmonk_web/
├── live/exercise_editor_live.ex         # CHANGED: params, baseline, recover, template_values, chords:stored label_mode
├── components/exercise_components.ex    # CHANGED: chord_section label mode + hidden input; material_view data-chord-label-mode
├── components/gallery_components.ex     # CHANGED: pass chord_label_mode to material_view
├── fretboard_catalog.ex                 # CHANGED: declare fretboard.chord.power (not a fretboard CHORDS id)
└── controllers/test_support_controller.ex   # CHANGED: seed chord_label_mode and legacy chords

assets/js/
├── music/chords.ts                      # NEW: variations, intervals, suggestShapes, recognize (R-05 – R-07)
├── music/theory.ts                      # CHANGED: re-export ./chords
├── chords/model.ts                      # CHANGED: root, variation, nameAuto, labelMode, T, new transitions (R-10)
├── chords/view.ts                       # CHANGED: mini size, labels, root accent, fingers row, fret number, no caption (R-08)
├── chords/alt.ts                        # CHANGED: {label}, thumb (R-09)
├── chords/editor.ts                     # CHANGED: label control, selects, shapes, auto name, status line, T chip
├── chords/presets.ts                    # DELETED (FR-012)
├── exercise_editor.ts                   # CHANGED: chord_label_mode in dirty comparison
├── material_view.ts                     # CHANGED: data-chord-label-mode
├── practice/{session.ts,material.ts}    # CHANGED: chordLabelMode in block; session control (R-13)
└── i18n/locales/{pt-BR,en-US}.json      # CHANGED: add/remove/reword keys (R-17)
assets/css/app.css                       # CHANGED: mini box, labels, root accent, fingers row, fret number, shapes, status line

priv/repo/migrations/<ts>_add_chord_label_mode_to_exercises.exs   # NEW
priv/gettext/{default.pot,errors.pot,en/LC_MESSAGES/*.po,pt_BR/LC_MESSAGES/*.po}   # CHANGED
docs/system-design/{tokens.json,tokens.css}   # CHANGED: mini/fingers-row geometry tokens if missing
docs/system-design/06-screens.md              # CHANGED: registry rows cite 03 §28.7

test/fretmonk/exercises/chords_test.exs, test/fretmonk/exercises_test.exs        # CHANGED
test/fretmonk/{templates_test,plans_test,publications_test,data_export_test}.exs  # CHANGED
test/fretmonk/plans/copy_ready_plan_test.exs, test/fretmonk/publications/snapshot_test.exs   # CHANGED
test/fretmonk_web/live/{exercise_editor_live_test,practice_live_test}.exs        # CHANGED
test/fretmonk_web/{exercise_components_test,catalog_test,catalog_coverage_test}.exs   # CHANGED
test/support/exercises_fixtures.ex                                               # CHANGED
assets/test/music_chords.test.ts                                                 # NEW
assets/test/{chords_model,chords_view,chords_alt,chords_editor,practice_material,material_view}.test.ts   # CHANGED
e2e/tests/{chords-editor,chords-practice,chords-a11y,chords-layout,templates-chords-copy}.spec.ts   # CHANGED
e2e/support/{chords.ts,conformance.ts}                                           # CHANGED: addShape helper; audit states
```

**Structure Decision**: a single Phoenix project, as in every prior feature. Server domain code
goes in the existing `lib/fretmonk/exercises/`, `lib/fretmonk/publications/`,
`lib/fretmonk/templates/` and the context files in `lib/fretmonk/`; web code in
`lib/fretmonk_web/live/`, `lib/fretmonk_web/components/` and `lib/fretmonk_web/controllers/`;
client code in `assets/js/music/` (theory) and `assets/js/chords/` (box and editor), plus
`assets/js/practice/` and `assets/css/`; the migration in `priv/repo/migrations/`; catalogs in
`priv/gettext/` and `assets/js/i18n/locales/`; tests in `test/`, `assets/test/` and
`e2e/tests/` + `e2e/support/`; design records in `docs/system-design/`. All of these directories
exist today; no new directory is created.

## Phase 0 and Phase 1 outputs

- [research.md](research.md): R-01 root/variation storage; R-02 encodings; R-03 label mode column
  and type; R-04 legacy "fingers"; R-05 theory module placement; R-06 suggestion port; R-07
  recognition port; R-08 box rendering and tokens; R-09 text alternative; R-10 editor model; R-11
  variation names; R-12 accessibility; R-13 session control; R-14 read-only displays; R-15 copy
  paths; R-16 server validation; R-17 strings; R-18 tests; R-19 out of scope.
- [data-model.md](data-model.md), [contracts/contexts.md](contracts/contexts.md),
  [contracts/chord-theory.md](contracts/chord-theory.md), [contracts/ui.md](contracts/ui.md),
  [quickstart.md](quickstart.md).

### Requirement traceability

| Requirement | Where |
|---|---|
| FR-001, FR-002, FR-028 | R-01, R-02, R-16; data-model § 1.1; contexts.md § 1 |
| FR-003 | R-03, R-04; data-model § 1.2; contexts.md § 2–3 |
| FR-004 | R-15; data-model § 1.3; contexts.md § 5–9 |
| FR-005, FR-008, FR-009, FR-029 | R-08; chord-theory.md (`intervalLabel`, `effectiveMode`, `stringLabel`); ui.md § 2 |
| FR-006, FR-007, FR-010 | R-08; ui.md § 2 |
| FR-011 | R-09; ui.md § 2 |
| FR-012, FR-014, FR-015, FR-016, FR-019, FR-020 | R-10; data-model § 3; ui.md § 1.3 |
| FR-013 | R-10; ui.md § 1.2, § 1.5 |
| FR-017, FR-024 | R-07; chord-theory.md (`recognize`, `heardNotes`); ui.md § 1.3 |
| FR-018 | R-10, R-12; ui.md § 1.3 |
| FR-021 | R-13; data-model § 4; ui.md § 4 |
| FR-022, FR-023, FR-025 | R-06; chord-theory.md acceptance table |
| FR-026 | R-17; ui.md § 5 |
| FR-027 | R-12 |
| FR-030 | R-14; ui.md § 3; contexts.md § 6, § 11 |

### Notes for `tasks`

- **Order of work.** 1) migration + `ChordLabelMode` + `Chords` validation with ExUnit;
  2) copy/serialization paths (US5); 3) `music/chords.ts` with the FR-025 Vitest table;
  4) box view + alt text (US2); 5) model + editor hook + LiveView/components (US1, US3 editor,
  US4); 6) session control (US3 session); 7) strings; 8) Playwright and conformance audit;
  9) docs/tokens.
- **Existing e2e specs** use `addPreset` (`#chord-preset-*`, 22 references): replace with an
  `addShape(page, root, variation, index)` helper; specs that read the caption text are updated to
  the fret number.
- **Registry and audit**: a task updates `06-screens.md` §2 rows and `e2e/support/conformance.ts`
  for `/exercises/new`, `/exercises/:id`, `/practice`, `/gallery/plans/:key`,
  `/gallery/publications/:id`, `/gallery/plans/:key/exercises/:template_key`,
  `/gallery/publications/:id/exercises/:ref` with the new chord states, both themes, 1440 and 320.
- **Design doc deviation**: a task updates `docs/system-design/03-domain-components.md` §28.5 so
  the pressed suggested-shape button reads `color.bg.selected` fill + `color.accent.default`
  border (replacing `bg.sunken`), in the same pull request (Principle VIII).
- **Manual checks**: the 1440-point picture comparison, the 320 visual check and the screen-reader
  pass go under `### Pre-merge manual verification`, never as checkbox tasks.

## Complexity Tracking

There is no constitution violation to justify. Recorded design choices a reviewer could question:

| Choice | Why Needed | Simpler Alternative Rejected Because |
|---|---|---|
| Custom Ecto type for `chord_label_mode` (strict cast, lenient load) | FR-003 reads unknown/legacy values as notes, while the clarification rejects unknown submitted values | `Ecto.Enum` raises on unknown stored values; a plain string scatters normalization across ~10 read paths |
| Snapshot writes `chord_label_mode` only when `intervals` | Keeps every existing publication byte-identical, so none turns "unpublished changes" on release (as 041 R-12) | Always writing `"notes"` would flag every published exercise as changed |
| Suggestion algorithm ported verbatim (scores, buckets, constants) | The clarification fixes "port as-is"; FR-025 checks are its acceptance test | A redesigned ranking would need its own validation and could diverge from the design pictures |
| Chord theory in `assets/js/music/chords.ts` re-exported by `theory.ts`, not folded into `theory.ts` | Stack row requires one music-theory module; the chord-box variation set differs from the fretboard's `formulas.json` chords | A separate theory module under `chords/` would violate the stack row; merging tables would add a power chord to the fretboard catalog |
| Session segmented control with 36-point visual options | 03 §28.4 specifies 36-point options in a track; to keep Principle V's 44-point targets, each option's hit area is extended to 44 points (transparent pseudo-element / padding around the 36-point visual), verified by `chords-layout.spec.ts` | Full 44-point visual options would deviate from the session picture; leaving 36-point targets would break Principle V |
| ASCII `#` in stored roots, `♯` on screen | Stable JSON comparisons and hand-typed team content | Storing `♯` invites visually identical but different strings |
