# Implementation Plan: Manual fretboard drawing

**Branch**: `feature/024-manual-drawing` (feature id `024-manual-drawing`, backlog `003-exercise-material/004-manual-drawing`) | **Date**: 2026-12-10 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/024-manual-drawing/spec.md`

## Summary

The 022/023 fretboard diagram gains a fourth mode, **Manual**: the user picks one of six mark
types (note, root, third, fifth, seventh, highlight) and places, replaces or removes marks on
string × fret positions (1–6 × 0–17) by click or keyboard, names the drawing (≤ 60 user-perceived
characters), can **Start from current scale/chord** (convert the most recently shown automatic
diagram into marks) and **Clear** the board. Strings on/off, note text, mirroring, the legend, the
status line, the explicit Save, the unsaved-changes guard, the tuning warning, plan copies and the
practice "Fretboard & scales" tool all work as in 022. The app is Phoenix 1.8 / LiveView on
Elixir 1.20.5, OTP 28.5 and Node 24.23 from `mise.toml`, PostgreSQL 18 as compose service `db`.

**Storage (R-01, R-02).** `mode` gains `"manual"`, and the existing `exercises.fretboard` jsonb
object gains `marks` (sorted list of `{string, fret, type}`) and `name` (trimmed string). A data
migration backfills `[]`/`""` into existing diagrams; decoder and client default them when absent.

**Validation (R-03).** `Fretmonk.Exercises.Fretboard` refuses an unknown type, out-of-range string
or fret, two marks on one position, a non-list `marks`, a non-string name or one over 60 graphemes,
with the existing single error; it sorts marks, trims the name, and keeps automatic fields as given
in Manual (and marks/name as given in automatic modes). The 022 refusal of these keys is lifted.

**Geometry and text (R-04, R-11).** `assets/js/music/theory.ts` `positions()` gains a Manual
branch (one position per mark on a string that is on; region ignored; Interval text = plain 022
label from the drawing's root, with `♯5`/`♭♭7` kept for fifth/seventh marks), so the editor board,
legend, status line, session crop (022 rule) and Start share one computation and the session stays
offline. `diagramName()` returns the trimmed name or "Manual drawing".

**Editor (R-05 – R-10, R-12, R-13).** Pure transitions in `assets/js/fretboard/model.ts`
(`toggleMark`, `setMarkType`, `clearMarks`, `setName`, `startFromAuto`, `affectsTuning`) plus
editor-only `mark` and `autoSource` state. The `FretboardEditor` hook renders the Manual toolbar of
the design picture (name field, Start, Clear, "Mark as" group), handles click/Enter/Space on the
board, announces every action in a `role="status"` element, and asks for confirmation before Start
replaces marks. Mark types differ by shape as well as color (CSS on `data-mark`, one new token).
The tablature editor's tuning warning uses `affectsTuning` so a manual drawing with no visible
marks triggers no fretboard warning. The practice panel adds a visible name caption.

No new Hex or npm dependency, no new table or column, no Oban job, no new server event.

**Headless assumptions** (details in Complexity Tracking): Manual is a single-root mode for the 022
root/chord-root transition; Start's source is "what the editor would show if switched to the last
automatic mode now"; family spellings `♯5`/`♭♭7` are kept on fifth/seventh marks; activation on a
string turned off does nothing and is announced; the six shapes are a plan choice documented in the
design system; the session panel gains a visible name caption in every mode.

## Technical Context

**Language/Version**: Elixir 1.20.5 on Erlang/OTP 28.5.0.9; TypeScript ~5.9 bundled by esbuild on Node 24.23.0. All versions come from `mise.toml` and are unchanged.

**Primary Dependencies**: Existing only — Phoenix 1.8, Phoenix LiveView 1.2 (the 022 `FretboardEditor` hook with `phx-update="ignore"`, `push_event("fretboard:stored")`), Ecto SQL 3.15 (jsonb `:map` field, data migration with `execute/2`), Jason, Gettext and the client catalog `assets/js/i18n`; `Intl.Segmenter` (built into supported browsers) for the 60-grapheme name cut; Vitest 3 with happy-dom; Playwright 1.65.2 (`@playwright/test` pinned to the image's version) with `@axe-core/playwright`. Oban is present and unused here: nothing needs retry-until-confirmed.

**Storage**: PostgreSQL 18 as compose service `db` on `localhost:5432`, `pg_isready` healthcheck so `docker compose up --wait` returns only when it accepts connections; `psql`/`pg_dump`/`pg_restore` via `docker compose exec db`. One data migration `add_marks_to_exercise_fretboards` adds `"marks": []` and `"name": ""` to non-NULL `exercises.fretboard` values and removes them on rollback ([data-model.md](./data-model.md) § 1). No schema change.

**Testing**: ExUnit (DataCase, ConnCase, LiveViewTest) against compose `db`; Vitest for `music_theory`, `fretboard_model` (including the SC-004 Start sweep over every scale and chord × 12 roots × 3 tunings), `fretboard_view`, `fretboard_editor`, `tablature_editor`, `practice_engine`, `catalog`; Playwright 1.65.2 + axe against the `e2e` build: new `fretboard-manual.spec.ts` and additions to the fretboard a11y, layout, save and practice specs. Entry point `scripts/check.sh`; `mix precommit` before handover ([quickstart.md](./quickstart.md)).

**Target Platform**: Linux container (`mix release`) on one node with managed PostgreSQL; desktop, tablet and phone browsers 320–1920 points wide.

**Project Type**: Web application — the single Phoenix/LiveView project at the repository root, client TypeScript in `assets/`, browser tests in `e2e/`.

**Performance Goals**: Every placement, removal, replacement, Clear and Start repainted within 0.2 s with no server round trip (SC-002): one pure transition plus a re-render of ≤ 108 positions; Start runs one `positions()` pass (≤ 108 positions). Practice payload grows by ≤ ~3 KB for a full 108-mark drawing; zero extra requests.

**Constraints**: No round trip per edit (FR-020); explicit all-or-nothing Save (FR-013); server refusals of FR-014 refuse the whole diagram; old diagrams open unchanged and place-then-remove is not dirty (FR-021); session works offline after load (Principle I); name is untrusted text rendered via `textContent`/HEEx escaping and never logged (`fretboard` already in `filter_parameters`); nothing conveyed by color alone, 44-pt targets except board cells, live announcements (Principle V); only `--fm-*` tokens (Principle VIII); no inline scripts; no audio playback or image export (FR-020).

**Scale/Scope**: Constitution target of 1 node, ≤ 1,000 users, ≤ 100 concurrent. Domain: 6 mark types, ≤ 108 marks per drawing, 12 roots, 3 tunings. Change set: 1 data migration; 1 changed Elixir module (`Fretboard`); 6 changed TS modules (`music/theory.ts`, `fretboard/model.ts`, `fretboard/view.ts`, `fretboard/editor.ts`, `tablature/editor.ts`, `practice/engine.ts` only if the caption needs a guard — the caption itself lives in `fretboard/view.ts` `renderSession`); `exercise_editor.ts` unchanged (it already calls `diagramName`); ~35 catalog keys per locale; 1 border-width token; CSS for the toolbar and six mark shapes; 1 new and 4 extended Playwright specs; design docs 03 § 11 and 06-screens rows.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

Checked against constitution v1.4.2. Pre-research and post-design results are the same:
**PASS**, with no unjustified violations. Headless interpretations are recorded in Complexity
Tracking.

**Principles**

- [x] **I. Practice never stalls.** The session draws the manual diagram from the `load` reply already in memory (`fromPayload` + manual `positions` + 022 `crop`); no request on block focus; a count of 0 shows the existing no-diagram notice; drawing errors stay caught in `fretboardView` (R-11).
- [x] **II. Durable data on the server, timing on the device.** Marks and name are durable exercise data in PostgreSQL, written only through the scope-checked exercise Save and validated server side (R-03); editing runs on the device with no per-event round trip. No timing or audio.
- [x] **III. Timing and audio accuracy.** N/A — the feature draws a static diagram; it adds no audio playback (FR-020) and touches no metronome, timer, tuner, clip or recorder.
- [x] **IV. Privacy and untrusted content.** The drawing name is user text: trimmed, length-checked on the server, rendered only via `textContent`/HEEx escaping (markup and addresses shown literally), never logged (`filter_parameters` covers `fretboard`), not sent in measurement events; marks are enumerated values and bounded integers. No publication path changes.
- [x] **V. Accessible and bilingual by construction.** Mark types are a named button group with `aria-pressed`; every type differs by shape and text, not only color, in board and legend (R-07); the board stays one tab stop with Enter/Space activation and full position names (R-08); every action announced in a `role="status"`; unavailable Start is `aria-disabled` with the reason in its name and a visible hint; 44-pt toolbar targets (board cells exempt with the keyboard alternative); toolbar wraps and board scrolls in its box at 320; every string in `en.json`/`pt-BR.json` with plurals (contracts/ui-manual.md § 6).
- [x] **VI. Agnostic specs, technical decisions in the plan.** `spec.md` stays technology-free; choices are here and in research.md. Simplest fit: two keys in an existing jsonb column, no table, dependency or job (R-01).
- [x] **VII. Autonomous development by default.** Built by the autonomous tool; every FR and scenario maps to an ExUnit, Vitest or Playwright check (traceability below); picture comparison, grayscale judgment, SC-001 timing with a person and the screen-reader spot check are operator steps (quickstart § 4), not tasks.
- [x] **VIII. Design system conformance.** Follows the manual block of `Exercicio.dc.html` (name field, Start, Clear, "Mark as" chips with swatch) with the documented components (chip, segmented control, field, dialog); selection is `bg.selected` + `accent.default` border; colors reuse the `degree.*` tokens; the new `border-width.mark-ring` goes to `tokens.json` first, then both `tokens.css` copies (same recorded hand-copy as 022/023); 03 § 11 (clickable frets, six mark shapes, Manual a11y) and 06-screens rows are updated in the same PR; Playwright layout specs check overflow, 44-pt targets and container alignment.

**Technology Stack**

- [x] **Backend.** Elixir + Phoenix; validation stays in the `Fretmonk.Exercises` context (`Fretboard` module).
- [x] **Database.** PostgreSQL 18 jsonb; one data migration. Full-text search N/A (gallery only).
- [x] **CRUD screens.** The exercise editor stays a LiveView; Manual controls live in the existing client hook (the stack's "client component" for fretboard editors).
- [x] **Practice engine.** The fretboard panel stays in the TypeScript `PracticeEngine` hook (`phx-update="ignore"`, `disconnected`/`reconnected` unchanged), no round trip.
- [x] **Metronome, Tuner, Recorder, Video.** N/A — untouched by this feature.
- [x] **Offline queue (IndexedDB).** N/A — viewing a drawing produces no practice facts; editing is library data saved with the exercise.
- [x] **Tablature and fretboard editors.** Immediate client response on every mark; persistence through the explicit exercise Save, as the stack row allows (constitution 1.4.2).
- [x] **Music theory.** Manual positions, labels, crop input and the Start conversion live in the single shared `assets/js/music/theory.ts` used by editor and session (R-04, R-06, R-11); the server validates bounds only.
- [x] **Background jobs.** N/A — Oban unchanged; nothing needs retry-until-confirmed.
- [x] **Identity.** The 002 `Scope` is reused; ownership comes from the exercise.
- [x] **Languages.** Client catalog keys in EN and PT with plurals; server error text unchanged (Gettext).
- [x] **Deployment.** One node + managed PostgreSQL; the data migration is additive and reversible and runs in the release's migrate step.
- [x] **Library versions pinned in lockfiles.** `mix.lock`, `assets/package-lock.json`, `e2e/package-lock.json` unchanged.

**Development workflow and gates**

- [x] **Repository language en-US.** All artifacts in en-US; Portuguese only in `pt-BR.json`.
- [x] **Tooling declared in `.autonomous.toml`.** Needs only the mise toolchains, Docker for `db` and the Playwright 1.65.2 browsers, all already declared.
- [x] **Spec Kit version, no `specify init --force`.** Untouched.
- [x] **Server domain logic has automated tests.** Marks/name refusal table, absent-key defaults, sort/trim, as-given storage per mode, migration backfill/rollback, save/reopen, forged values, copy independence, payload.
- [x] **Music-theory module and practice engine have client tests.** Manual positions and labels, Start mapping with the SC-004 sweep, session crop, name caption and empty notice.
- [x] **Timing and audio limits demonstrated.** N/A — no timing or audio.
- [x] **Manual verification outside tasks.** Picture comparison at 1440/320, grayscale/light-theme shape judgment, SC-001 with a person and a screen-reader spot check go under "Pre-merge manual verification" (quickstart § 4).
- [x] **PR review of accessibility, data exposure and design conformance.** Covered by axe and keyboard Playwright walks, server validation and plain-text tests, and the token/layout specs.

## Requirement traceability

| Requirement | Design | Verification |
|---|---|---|
| FR-001, edge "Manual → Scale → Manual" | R-05 | Vitest mode round trip keeps marks, name and automatic choices; Playwright switch and back |
| FR-002, FR-003, US1-1/2/3, edge same/different mark | R-08, data-model § 5 | Vitest `toggleMark` table; editor click test; Playwright US1 |
| FR-004, US1-4, US6-6, SC-007 | R-07 | Vitest view `data-mark` per type, legend only present types; CSS shapes; grayscale judgment manual |
| FR-005, US1-5 | R-04 | Vitest `manualLabel`, note-name and interval cases, root change |
| FR-006, US2-2/8, edges blank/markup name | R-03, R-09 | ExUnit trim/length/grapheme; Vitest name cut at 60 graphemes; Playwright paste 70 chars; markup shown literally |
| FR-007, US2-1 | R-10 | Vitest `statusText` manual variants and plural |
| FR-008, US1-6/7, edge all strings off | R-11 | Vitest positions skip off strings, marks kept; Playwright fade and return; mirror arrows |
| FR-009, US3-1…4/7/8, SC-004 | R-06 | Vitest Start mapping cases and the full sweep; Playwright A minor pentatonic + highlight |
| FR-010, US3-5/6 | R-06 | Vitest `canStart`/`autoSource`; editor confirmation + cancel; Playwright disabled hint |
| FR-011, US4 | R-08, R-13 | Vitest `clearMarks`; editor announcement, Clear disabled; Playwright US4 |
| FR-012, US5, SC-005 | R-12 | Vitest `affectsTuning` table; tablature_editor warning; Playwright tuning change/cancel |
| FR-013, US2-3/5, SC-003, edge Save failure | R-01, R-13 | LiveViewTest save → reopen; forged → error keeps editor; Playwright leave guard |
| FR-014, FR-021 | R-02, R-03 | ExUnit refusal table, defaults, sort; migration test; Vitest place-then-remove not dirty |
| FR-015 | R-01 | ExUnit list text "fretboard" for a manual drawing with no marks |
| FR-016, US2-4/6, SC-006 | R-10, R-11 | Vitest `renderSession` crop, name caption, empty → `null`; practice_engine notice; Playwright offline |
| FR-017, US2-7 | R-01 | ExUnit copy carries marks/name, independent edits |
| FR-018, FR-019, US6-1…5 | R-08 | Vitest Enter/Space, names, announcements; Playwright keyboard-only walk, axe, 320 pt overflow, 44-pt targets |
| FR-020, SC-002 | R-08, R-13 | No server event in the hook (Vitest asserts none pushed); Playwright click → repaint < 200 ms; no audio/export controls |
| SC-001 | R-09 | Playwright scripted flow; first-use timing with a person is manual (quickstart § 4) |

## Project Structure

### Documentation (this feature)

```text
specs/024-manual-drawing/
├── spec.md              # Feature spec (specify + clarify)
├── plan.md              # This file
├── research.md          # Phase 0 output (R-01 … R-14)
├── data-model.md        # Phase 1 output
├── quickstart.md        # Phase 1 output
├── contracts/           # Phase 1 output
│   ├── stored-config.md
│   ├── theory-and-model.md
│   └── ui-manual.md
├── checklists/          # From specify/clarify
└── tasks.md             # Phase 2 output (/speckit-tasks, not created here)
```

### Source Code (repository root)

All directories already exist. *(new)* marks files this feature creates and *(changed)* files it
modifies.

```text
lib/fretmonk/exercises/
└── fretboard.ex                           # (changed) "manual" mode, marks/name keys, defaults, marks?/name?, sort/trim, NPS rule in Manual
priv/repo/migrations/                      # (new) <timestamp>_add_marks_to_exercise_fretboards.exs
assets/
├── css/app.css                            # (changed) manual toolbar, mark chips, six .fb-cell[data-mark] shapes, legend swatches
├── css/tokens.css                         # (changed) --fm-border-width-mark-ring
├── js/music/theory.ts                     # (changed) MarkType, MARK_TYPES, manualLabel, positions manual branch, region bypass, diagramName
├── js/fretboard/model.ts                  # (changed) Mode "manual", Mark, marks/name, mark/autoSource state, toggleMark, clearMarks, setName, startFromAuto, markCount, affectsTuning
├── js/fretboard/view.ts                   # (changed) renderManual toolbar, data-mark cells, manual legend, position names, session name caption
├── js/fretboard/editor.ts                 # (changed) Manual mode button, toolbar wiring, click/Enter/Space, announcer, Start dialog, name input cut
├── js/tablature/editor.ts                 # (changed) fretboardIsActive → affectsTuning
├── js/i18n/locales/en.json, pt-BR.json    # (changed) fretboard.mode.manual, fretboard.manual.*, fretboard.session_name
└── test/                                  # (changed) music_theory, fretboard_model, fretboard_view,
                                           #           fretboard_editor, tablature_editor, practice_engine, catalog
docs/system-design/
├── 03-domain-components.md                # (changed) § 11 clickable frets, § 11.2 manual shapes, § 11.4 Manual a11y
├── 06-screens.md                          # (changed) exercise editor (Manual states) + session caption rows
├── tokens.json                            # (changed) border-width.mark-ring
└── tokens.css                             # (changed) same line as assets/css/tokens.css
test/
├── fretmonk/exercises/fretboard_test.exs  # (changed) marks/name table; old "manual fields refused" case replaced
├── fretmonk/migrations_test.exs           # (changed) backfill and rollback
├── fretmonk/plans_test.exs                # (changed) copy and payload carry marks/name
├── fretmonk_web/live/exercise_editor_live_test.exs  # (changed) save/reopen manual, forged marks
├── fretmonk_web/live/exercises_live_test.exs        # (changed) manual with no marks lists as "fretboard"
└── support/exercises_fixtures.ex          # (changed) marks/name in the fretboard attrs helper
e2e/
├── support/fretboard.ts                   # (changed) manual helpers (pick mark, activate position)
└── tests/
    ├── fretboard-manual.spec.ts           # (new) US1–US5
    └── fretboard-{a11y,layout,save,practice}.spec.ts  # (changed)
```

**Structure Decision**: Keep the single Phoenix project at the repository root. Server validation
stays in the existing `Fretmonk.Exercises` context (`lib/fretmonk/exercises/fretboard.ex`) with a
data migration in `priv/repo/migrations/`. All Manual logic goes into the existing client folders
`assets/js/music/` (theory) and `assets/js/fretboard/` (model, view, editor hook) created by
021–023; `assets/js/tablature/editor.ts` only swaps its fretboard-active test; the practice engine
in `assets/js/practice/` reuses `renderSession`. Tests go into `test/`, `assets/test/` and
`e2e/tests/`; design documentation into `docs/system-design/`. No new top-level project or service.

## Complexity Tracking

No constitution violation needs justification. The one recurring departure (Principle VIII,
`tokens.css` lines copied by hand because no generator exists) is the same as 022's and 023's and is
listed first. This plan ran headless, so its interpretations, assumptions and rejected alternatives
are recorded here:

| Decision / assumption | Why | Simpler or alternative option rejected because |
|---|---|---|
| `border-width.mark-ring` added to `tokens.json`, then written by hand into both `tokens.css` copies | No token generator exists; `design_tokens_test.exs` keeps the two copies identical | A raw 4 px in `app.css` breaks Principle VIII |
| Six mark shapes (hollow circle, filled square, filled circle, ringed circle, dashed-ring circle, double-border circle) chosen by the plan (R-07) | Spec requires a distinct shape per type; the design picture only varies color; documented in 03 § 11.2 in the PR | Color-only brushes of the picture break Principle V; SVG glyphs add a rendering path for one feature |
| Marks stored as a sorted list with a uniqueness check, not a position-keyed map (R-01) | FR-014 names "two marks on the same position" and "sorted by string, then fret" as rules; a list reads naturally in payloads | A map makes duplicates impossible but needs key parsing on both sides |
| Backfill migration **and** decode/client tolerance of absent `marks`/`name` (R-02) | Uniform stored shape; pre-deploy tabs still save | Tolerance only leaves mixed shapes; backfill only breaks pre-deploy tabs |
| Manual is a single-root mode for the 022 `both ↔` root/chord-root transition (R-05) | Spec: root is shared and "carried over from the previous mode"; reuses one transition table | A separate `manual_root` key is a stored field the spec does not list |
| Start's source = `setMode(state, autoSource)` at the moment of pressing (R-06) | Spec: "its current, possibly unsaved, choices"; shared fields (strings, root) changed in Manual are part of them; guarantees SC-004 by reusing `positions` | A snapshot taken when leaving the automatic mode ignores later shared-field changes |
| `autoSource` is set from the stored mode when the editor opens on an automatic diagram | Spec counts a mode "shown since the editor was opened"; an automatic diagram opened is shown | Requiring a fresh click would disable Start for a diagram the user is looking at |
| Fifth marks on 8 semitones read `♯5` and seventh marks on 9 read `♭♭7`; all else plain labels (R-04) | Reconciles "plain label per semitone" with US3-3 "same Interval text" for augmented and dim7 | Plain labels only break US3-3; storing labels per mark adds a stored field and goes stale on root changes |
| Lydian `♯4` and add9/dom9 `9` become plain `♭5`/`2` after Start (R-04) | Those marks map to note/highlight, which carry no family spelling; US3-3 only covers third/fifth/seventh | A per-mark spelling field is not in the spec's stored data |
| Region values stored as given in Manual but not applied; the NPS cross-field rule checks the scale, not the mode, when `mode = "manual"` (R-03) | Spec: region does not apply in Manual and automatic fields stay as given; entering Manual from a Notes-per-string Scale must not be refused | Resetting the region on entering Manual loses the user's choice, contradicting FR-001 |
| Activating a position on a string turned off does nothing and announces it (R-08) | The mark would be invisible and uncounted; spec silent | Placing invisible marks would surprise the user and change the save without visible effect |
| Start confirmation counts every mark, including those on strings turned off (R-06) | All of them are replaced | Counting only visible marks would understate what is lost |
| Clear disabled only when there are no marks at all, including hidden ones | Clear removes hidden marks too | Disabling on a visible count of 0 would make hidden marks unremovable without turning strings on |
| Name cut to 60 graphemes with `Intl.Segmenter`, no `maxlength` (R-09) | Server counts graphemes; `maxlength` counts UTF-16 units | `maxlength="60"` refuses valid emoji names |
| Session panel gains a visible `#practice-fretboard-name` caption in every mode (R-10) | FR-016 "identified by its name" visibly, not only in the image's accessible name; one layout for all modes | A Manual-only caption creates two session layouts |
| Spec overrides the design picture: strings on/off apply in Manual; button reads "Start from current scale/chord" (contracts/ui-manual.md § 7) | Spec clarifications are derived from FR-7.21–7.23; picture deviations recorded in 06-screens | Following the picture fails FR-008 and the spec's control name |
| No undo history; Clear without confirmation | Spec defaults; unsaved-changes guard covers abandonment | Undo is out of scope for the slice |
