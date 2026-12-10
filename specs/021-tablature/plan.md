# Implementation Plan: Tablature

**Branch**: `feature/021-tablature` (feature id `021-tablature`, backlog `003-exercise-material/001-tablature`) | **Date**: 2026-12-10 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/021-tablature/spec.md`

## Summary

This feature lets a guitarist write a six-string tablature inside each exercise and read it
read-only during practice. The app is Phoenix 1.8 / LiveView. The toolchain is Elixir 1.20.5, OTP
28.5 and Node 24.23 from `mise.toml`, with PostgreSQL 18 running as compose service `db`.

**Storage.**

- The tablature is stored on the exercise row itself, in four new columns: `tuning`,
  `tab_signature`, `tab_measures` and `tab_notes` (`jsonb`).
- Each note is placed by string and **staff position**. A change of time signature therefore
  reflows notes without rewriting them (R-01, R-02).
- Column defaults make every existing exercise and template "Standard, 2 × 4/4, blank", so no data
  migration is needed.

**Validation.** A pure `Fretmonk.Exercises.Tablature` module checks every rule in FR-016 and
refuses the whole save on any invalid value. Database `CHECK`s back up the scalar rules (R-06).

**Editor.**

- The editor is a client component: a new `TablatureEditor` hook with `phx-update="ignore"` inside
  `#exercise-form`. It draws the staff, handles keyboard, pad, techniques, mute, measures and the
  three confirmation dialogs with no server round trip.
- It writes the visible notes and the tuning into two hidden form inputs. The existing explicit
  Save submits them, so 003/004's all-or-nothing save, stale-tab Overwrite, failure retry, form
  recovery and leave guard all work unchanged (R-03, R-04).
- Hidden notes stay in the client model until Save, and are never sent (R-05).

**Client code.**

- Edits are pure TypeScript transitions (`assets/js/tablature/model.ts`) with a full Vitest table
  (R-07, R-14).
- Tunings live in a new shared `assets/js/music/theory.ts`, the single music-theory module the
  stack requires (R-08).

**Practice, library and copy.**

- Practice receives the tablature in the existing `load` reply, `nil` when there are no notes.
  `material.ts` renders it read-only at session density, as one `role="img"` with a text
  description, and it stays visible offline because the reply is already in memory (R-09).
- The library material line and the editor summary show tablature only when notes exist (R-10).
- The plan copy carries the four fields in its existing `insert_all` (R-11).

No new Hex or npm dependency.

## Technical Context

**Language/Version**: Elixir 1.20.5 on Erlang/OTP 28.5.0.9, plus TypeScript ~5.9 bundled by esbuild, on Node 24.23.0. All of these come from `mise.toml` and are unchanged.

**Primary Dependencies**: Only existing ones:

- Phoenix 1.8.17 and Phoenix LiveView 1.2.16 (`phx-update="ignore"` hooks, `push_event`, `phx-auto-recover`);
- Ecto SQL 3.15 (`embeds_many` to `jsonb`, check constraints, `select_merge`);
- Gettext ~> 1.0 on the server, and the client catalog `assets/js/i18n` with plurals;
- Vitest 3 with happy-dom;
- Playwright 1.65.2 (`@playwright/test` pinned to `1.65.2`) and `@axe-core/playwright`.

Oban 2.24.2 is present but not used, because nothing is a retry-until-confirmed job.

**Storage**: PostgreSQL 18:

- It runs as the compose service `db` on `localhost:5432`, with a `pg_isready` healthcheck so `docker compose up --wait` returns only when the database accepts connections.
- `psql`, `pg_dump` and `pg_restore` run via `docker compose exec db`.
- One migration adds 4 columns and 4 `CHECK`s to `exercises` ([data-model.md](./data-model.md) § 1).
- The backup and restore scripts are unchanged, since the columns are ordinary data.

**Testing**:

- ExUnit (DataCase, ConnCase, LiveViewTest, CaptureLog) against compose `db`.
- Vitest with happy-dom for `tablature/model`, `staff`, `editor`, `music/theory` and the extended `exercise_editor` and `practice_material` suites.
- Playwright 1.65.2 with axe against the `e2e` build, using `scripts/e2e/start_prod.sh`.
- The single entry point is `scripts/check.sh`, and `mix precommit` runs before handover ([quickstart.md](./quickstart.md)).

**Target Platform**: Same as 001–020:

- a Linux container (`mix release`) on one node with managed PostgreSQL;
- desktop, tablet and phone browsers from 320 to 1920 points wide.

**Project Type**: Web application. It is a single Phoenix/LiveView project at the repository root, with client TypeScript in `assets/`.

**Performance Goals**:

- An edit is painted within 100 ms of the keystroke or click (SC-004): pure model transitions plus a single-cell patch, with a full re-render only on a structural change. The heaviest case is 1,536 cells.
- Opening the editor does not get slower: the tablature comes in the existing exercise row.
- The library list budget from 003 is unchanged: `jsonb_array_length` is computed on a column already in the row, with no join.
- The practice `load` reply gains at most about 20 KB for a full 16-measure staff.

**Constraints**:

- There is no server round trip per edit (stack row "client components with immediate response").
- The save is explicit and all or nothing (FR-016).
- The server validates every value regardless of the client (FR-016, SC-002).
- The owner check runs through the exercise (FR-017).
- The tablature is visible offline once the session has loaded (Principle I, FR-013).
- There is no rhythm notation and no audio (FR-018).
- WCAG AA with full keyboard operation and polite announcements (FR-015, FR-019).
- Only `--fm-*` tokens are used (Principle VIII).
- There are no inline scripts.
- The tablature never appears in logs.

**Scale/Scope**:

- Constitution target: 1 node, up to 1,000 users and 100 concurrent.
- Each exercise has at most 16 measures and 1,536 notes.
- This feature adds:
  - 1 migration;
  - 2 new Elixir modules (`Tablature`, `TabNote`);
  - 5 changed Elixir modules (`Exercise`, `Exercises`, `Plans`, `Gallery`, `ExerciseEditorLive`) plus `exercise_components.ex`;
  - 4 new TS modules (`tablature/model.ts`, `tablature/staff.ts`, `tablature/editor.ts`, `music/theory.ts`);
  - 4 changed TS modules (`exercise_editor.ts`, `practice/session.ts`, `practice/material.ts`, `app.ts`);
  - about 45 catalog keys in each locale;
  - 5 Playwright specs.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

This check is against constitution v1.4.1. The pre-research evaluation and the post-design re-check
give the same result: **PASS**, with no unjustified violations. One interpretation of the stack
row "Tablature and fretboard editors: … background saving" is recorded in Complexity Tracking. The
spec, through a derived clarification and FR-016, settles explicit all-or-nothing Save. That keeps
the stack row's intent: the editor never waits on the server.

**Principles**

- [x] **I. Practice never stalls.** The session tablature comes in the `load` reply already held in memory, and is rendered by pure DOM code with no network. It stays visible offline (R-09, Playwright offline spec). Rendering is wrapped in the Material guard, so a tablature error never reaches the timer.
- [x] **II. Durable data on the server, timing on the device.** The tablature and tuning are durable exercise data in PostgreSQL. The only writer is the scope-checked exercise save, and the owner is checked on every read and write (FR-017). Edits run on the device with no per-event round trip (R-03, R-04). No timing or audio is involved.
- [x] **III. Timing and audio accuracy.** N/A. The feature has no metronome, timer, tuner, clip or audio behaviour, and nothing plays (FR-018). No Principle III limit applies.
- [x] **IV. Privacy and untrusted content.** The tablature holds no free text. All values are enumerated or numeric, are validated on the server (R-06), and are rendered with `textContent` or HEEx escaping. `"tablature"` is added to `filter_parameters`, the log sentinel test is extended, and no measurement events are added. Publications do not exist yet.
- [x] **V. Accessible and bilingual by construction.**
  - Each staff cell is a named button with a roving tabindex, and moves are announced in a polite status line (FR-015).
  - Toggle and segmented controls use `aria-pressed`. Selection is an inner ring, not colour alone.
  - All controls are 44-pt except the exempt staff cells.
  - The session staff is `role="img"` with a description.
  - The layout works from 320 to 1920. Reduced motion is respected; the feature has no animation beyond token transitions.
  - Every string is in Gettext or the client catalog for PT and EN, with plurals (R-12, contracts/ui-tablature.md § 3).
- [x] **VI. Agnostic specs, technical decisions in the plan.** `spec.md` stays technology-free, and every choice is here and in research.md. Simplest fit: columns on an existing row, no new table, no new dependency and no job (R-01, R-15).
- [x] **VII. Autonomous development by default.** The autonomous tool builds this feature. Every FR and scenario maps to an automated ExUnit, Vitest or Playwright check (traceability below). The visual comparison is listed for the operator, not as a task (quickstart § 4).
- [x] **VIII. Design system conformance.**
  - The design follows design 13 and the `Exercicio.dc.html` and `Sessao.dc.html` sources.
  - New measurements become tokens in `tokens.json` and are regenerated into `tokens.css` (R-13). Existing instrument, diagram and radius tokens are reused.
  - The selected state is `bg.selected` with an accent ring.
  - § 13 and `06-screens.md` are updated in the same PR (R-16).
  - Playwright layout specs check overflow, 44-pt targets and the well scroll.

**Technology Stack**

- [x] **Backend.** Elixir + Phoenix. Tablature is part of the existing `Fretmonk.Exercises` context (exercise library component), and the copy stays in `Fretmonk.Plans`.
- [x] **Database.** PostgreSQL 18 `jsonb` plus `CHECK`s. Full-text search is N/A here; it belongs to the gallery.
- [x] **CRUD screens.** The exercise editor stays a LiveView, and the staff is a client hook inside it. That is the stack's "client component" for tablature editors.
- [x] **Practice engine.** The read-only staff is rendered by the existing `PracticeEngine` hook's `Material` component (TypeScript, `phx-update="ignore"`, `disconnected`/`reconnected` unchanged), with no round trip.
- [x] **Metronome, Tuner, Recorder, Video.** N/A. This feature does not touch them.
- [x] **Offline queue (IndexedDB).** N/A. Viewing a tablature produces no practice facts, and editing is library data saved through the exercise form.
- [x] **Tablature and fretboard editors.**
  - It is a client component with immediate response.
  - Saving goes through the explicit exercise Save, as the spec requires (see Complexity Tracking for "background saving").
- [x] **Music theory.** `assets/js/music/theory.ts` is created as the single shared module, holding tunings and string names for now. The editor and the session both import it (R-08).
- [x] **Background jobs.** Oban is unchanged and N/A: nothing needs retry-until-confirmed.
- [x] **Identity.** The 002 `Scope` is reused. Ownership comes from the exercise.
- [x] **Languages.** Server strings use Gettext (pt-BR `.po`). Client strings use `assets/js/i18n/locales/{en,pt-BR}.json` with plurals.
- [x] **Deployment.** One node with managed PostgreSQL, plus one additive migration. The backup and restore scripts are unchanged.
- [x] **Library versions pinned in lockfiles.** `mix.lock`, `assets/package-lock.json` and `e2e/package-lock.json` do not change.

**Development workflow and gates**

- [x] **Repository language en-US.** All artifacts are in en-US. Portuguese appears only in the catalogs.
- [x] **Tooling declared in `.autonomous.toml`.** The feature needs only the mise toolchains, Docker for `db`, and Playwright 1.65.2 browsers, all already declared.
- [x] **Spec Kit version, no `specify init --force`.** Untouched.
- [x] **Server domain logic has automated tests.**
  - the `Tablature` validation table;
  - the save, stale and ownership paths;
  - the migration defaults;
  - the copy and its independence;
  - the `day_blocks` payload;
  - the list `has_tablature` field.
- [x] **Music-theory module and practice engine have client tests.** `theory.test.ts`, the `tablature_model` table (spec scenarios), `staff` and the extended `practice_material` suite.
- [x] **Timing and audio limits demonstrated.** N/A, as there is no timing or audio.
- [x] **Manual verification outside tasks.** The 1440 and 320 picture comparison is listed under "Pre-merge manual verification" (quickstart § 4).
- [x] **PR review of accessibility, data exposure and design conformance.** Covered by axe and keyboard Playwright walks, the ownership matrix, the log sentinel, and the token and layout specs.

## Requirement traceability

| Requirement | Design | Verification |
|---|---|---|
| FR-001, US1-1 | R-01, data-model § 1 | Migration default test; LiveViewTest blank staff; context create without `tablature` |
| FR-002 | R-13, data-model § 3 `beats/1` | Vitest staff beat labels per signature; Playwright US1-1 |
| FR-003 | R-02 | Vitest per-measure capacity; ExUnit `per_measure/1` |
| FR-004 | R-08 | Vitest `theory.test.ts` names; ExUnit tuning enum; Playwright Drop D name |
| FR-005, US1-2 | R-12 | Vitest `describe`; Playwright status line |
| FR-006, US1-3/4 | R-14 | Vitest digit table; Playwright "12" + pad |
| FR-007, US1-5/6 | R-14 | Vitest moves/edges; Playwright arrows + Backspace |
| FR-008, US2 | R-07 | Vitest technique/mute table; Playwright techniques spec |
| FR-009, US1-7/8/9 | R-07 | Vitest measures/clear; Playwright limit message + dialogs |
| FR-010, SC-007, US1-10 | R-13 | Playwright 320/1440 overflow, two measures per line, 16-measure scroll |
| FR-011, SC-003, US3-1/2/3 | R-02, R-05 | Vitest hiddenAfter/reflow; Playwright warning + Cancel + save discards |
| FR-012, US3-4/5 | R-12 | Vitest `needsTuningConfirm`; Playwright warning |
| FR-013, SC-005, US4 | R-09 | ExUnit `day_blocks` nil/map; Vitest material show/hide + `role="img"`; Playwright offline |
| FR-014, SC-008, US6 | R-11 | ExUnit copy with tablature-bearing template + independence + blank default |
| FR-015, SC-006, US5 | R-12 | Vitest cell labels/roving tabindex; Playwright keyboard-only walk + axe |
| FR-016, SC-002 | R-05, R-06 | ExUnit validation table, whole-save refusal, stale on tablature-only change; LiveViewTest forged value |
| FR-017 | R-06 | ExUnit/LiveViewTest foreign exercise → not found |
| FR-018 | R-09 | Vitest read-only staff has no interactive elements or audio |
| FR-019 | R-12 | `catalog_coverage_test.exs` + `catalog.test.ts` both locales; gettext check |
| SC-001 | R-12 | Playwright: 8 notes by keyboard well under 2 minutes |
| SC-004 | R-07 | Playwright keydown → cell text latency < 100 ms |

## Project Structure

### Documentation (this feature)

```text
specs/021-tablature/
├── spec.md              # Feature spec (specify + clarify)
├── plan.md              # This file
├── research.md          # Phase 0 output (R-01 … R-16)
├── data-model.md        # Phase 1 output
├── quickstart.md        # Phase 1 output
├── contracts/           # Phase 1 output
│   ├── exercises-context.md
│   ├── editor-form.md
│   ├── practice-payload.md
│   ├── tablature-model.md
│   └── ui-tablature.md
└── tasks.md             # Phase 2 output (/speckit-tasks, not created here)
```

### Source Code (repository root)

These directories already exist from 001–020. *(new)* marks files this feature creates and
*(changed)* marks files it modifies.

```text
config/config.exs                          # (changed) filter_parameters += "tablature"
lib/fretmonk/
├── exercises.ex                           # (changed) has_tablature in list queries
├── exercises/
│   ├── exercise.ex                        # (changed) tuning, tab_* fields, Tablature.put_changes
│   ├── tablature.ex                       # (new) decode/validate/payload/beats (data-model § 3)
│   └── tab_note.ex                        # (new) embedded note schema
├── plans.ex                               # (changed) day_blocks tablature; insert_copy carries fields
└── gallery.ex                             # (changed) locked_templates selects tablature fields
lib/fretmonk_web/
├── components/exercise_components.ex      # (changed) tablature_section, summary row, material_text
└── live/exercise_editor_live.ex           # (changed) validate drops keys, recover draft, tablature:stored, error
priv/
├── gettext/                               # (changed) default.pot, errors.pot, pt_BR .po files
└── repo/migrations/                       # (new) <timestamp>_add_tablature_to_exercises.exs
assets/
├── css/app.css                            # (changed) .tab*, well, cells, pad, chips (tokens only)
├── css/tokens.css                         # (changed) regenerated with tab sizes/spacing
├── js/app.ts                              # (changed) register TablatureEditor hook
├── js/music/theory.ts                     # (new) tunings, string names
├── js/tablature/model.ts                  # (new) pure state + transitions
├── js/tablature/staff.ts                  # (new) editor + read-only renderers
├── js/tablature/editor.ts                 # (new) TablatureEditor hook
├── js/exercise_editor.ts                  # (changed) baseline/dirty by value, fm:tablature-change, summary row
├── js/practice/session.ts                 # (changed) PracticeBlock.tablature
├── js/practice/material.ts                # (changed) show tablature; hide picker without clips
├── js/i18n/locales/en.json, pt-BR.json    # (changed) tablature.* keys
└── test/                                  # (new) tablature_model, tablature_staff, tablature_editor, music_theory tests
                                           # (changed) exercise_editor, practice_material, catalog tests
docs/system-design/
├── 03-domain-components.md                # (changed) § 13 states built
├── 06-screens.md                          # (changed) editor + session material rows
├── tokens.json                            # (changed) tab sizes/spacing
└── tokens.css                             # (changed) regenerated
test/
├── fretmonk/exercises/tablature_test.exs  # (new)
├── fretmonk/exercises_test.exs            # (changed)
├── fretmonk/plans_test.exs, gallery_test.exs, migrations_test.exs   # (changed)
├── fretmonk_web/live/exercise_editor_live_test.exs, exercises_live_test.exs  # (changed)
├── fretmonk_web/exercises_logging_test.exs, catalog_coverage_test.exs        # (changed)
└── support/exercises_fixtures.ex          # (changed) tablature attrs helper
e2e/
├── support/tablature.ts                   # (new) cell/selection helpers
└── tests/tablature-{editor,techniques,warnings,practice,a11y}.spec.ts  # (new)
```

**Structure Decision**: Keep the single Phoenix project at the repository root that 001 set up.

- Domain code goes into the existing `Fretmonk.Exercises` context under `lib/fretmonk/exercises/`.
  The practice payload and the copy stay in `lib/fretmonk/plans.ex` and `lib/fretmonk/gallery.ex`.
- Web code goes into the existing `lib/fretmonk_web/live/` and `lib/fretmonk_web/components/`.
- Client code goes into `assets/js/`, with new `tablature/` and `music/` subfolders next to the
  existing `practice/`, `plan/` and `clip_player/` ones.
- Tests go into `test/`, `assets/test/` and `e2e/tests/`.

No new top-level project or service is added.

## Complexity Tracking

There are no constitution violations. This plan ran headless with no human to ask, so it records
its interpretations, assumptions and rejected alternatives here:

| Decision / assumption | Why | Simpler or alternative option rejected because |
|---|---|---|
| Stack row "client components with … background saving" is met as: immediate client response, persistence through the exercise's explicit Save | Spec FR-016 and the clarification "How is saving handled?" (derived from FR-3.8/EC-2.9/EC-2.10) require explicit all-or-nothing Save with the exercise and the unsaved-changes guard; the editor never waits on the server | Autosave would contradict the spec, split the exercise's atomic save and bypass the stale-tab check |
| Notes in a `jsonb` column on `exercises`, not a child table (R-01) | Atomic single-row save, `lock_version` covers it, copy and practice need no extra query; ≤ 1,536 anonymous notes | A `tablature_notes` table means replacing up to 1,536 rows per save and extra queries for copy and practice |
| Hidden inputs in the main form, with no `input` event dispatched (R-04) | Reuses Save, Overwrite, Save-as-new, recovery and the leave guard unchanged; no server work per edit | `pushEvent` at save time would need a second write path and transaction protocol |
| Hidden notes never sent; server refuses out-of-range notes (R-05) | Matches "discarded on Save" and FR-016's whole-save refusal | Server-side dropping would silently accept invalid input |
| Plain assigns / client DOM instead of a LiveView stream for 1,536 cells | Cells are client-rendered inside `phx-update="ignore"`; the server holds only a small draft map | A stream renders server-side per change, which breaks SC-004 and the no-round-trip rule |
| Recovered draft after a full remount loses hidden notes | Only visible notes are in the form; a remount after a crash is rare and the visible work is kept | Persisting hidden notes in the hidden input would contradict "never stored" if saved |
| A generic "tablature could not be saved" message for any server-side tablature error | Invalid values can only come from a tampered or broken client; the UI prevents every invalid state | Per-rule messages add catalog keys no real user can trigger |
| The library material line and editor summary show tablature (R-10) | Clarification: "only then does the tablature count as material in the library"; the prototype has the summary row | Leaving the library unchanged would make the clarification untestable |
| Team templates are not given tablature and the template load is not extended (R-11) | Spec scope boundary; the copy rule is verified at domain level with a template given tablature in the test | Extending `templates.push` is out of scope (spec clarification) |
| `assets/js/music/theory.ts` is created holding only tunings (R-08) | The stack requires one shared music-theory module; the fretboard features extend it | Putting the string names in the staff renderer would duplicate them later |
