# Implementation Plan: Fretboard regions

**Branch**: `feature/023-fretboard-regions` (feature id `023-fretboard-regions`, backlog `003-exercise-material/003-fretboard-regions`) | **Date**: 2026-12-10 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/023-fretboard-regions/spec.md`

## Summary

The 022 fretboard diagram gains a **region**: Whole neck (default, frets 0–17), Fret range (first
and last fret), CAGED (shape C/A/G/E/D, five frets from `shift = (root − shape + tuning offset) mod
12`) and Notes per string (positions 1–7 with three notes per string for seven-note scales, 1–5
with two for pentatonics; not offered for chords, layers or the blues scale). Only marked notes
inside the region are shown, counted and legended; the editor keeps the whole neck with
out-of-region frets dimmed and the region's frets stated; the practice session crops to the
region with the existing 022 crop rule. The app is Phoenix 1.8 / LiveView on Elixir 1.20.5,
OTP 28.5 and Node 24.23 from `mise.toml`, PostgreSQL 18 as compose service `db`.

**Storage (R-01, R-02).** One new key `region` = `{kind, from, to, shape, position}` inside the
existing `exercises.fretboard` jsonb; all sub-keys always present so switching back restores them.
A data-only migration backfills the Whole neck default into every existing diagram (FR-011); the
decoder and client also default an absent `region` so pre-deploy tabs and pages keep working.

**Validation (R-03).** `Fretmonk.Exercises.Fretboard` checks every region value whether or not it
applies (kind, 0–17, from ≤ to, shape, position 1–7), and for Notes per string also the mode, the
blues scale and the pentatonic limit of 5. Any failure refuses the whole diagram with the existing
single error. The server computes no geometry.

**Geometry (R-04 – R-07).** All region math lives in the single music-theory module
`assets/js/music/theory.ts` (`cagedShift`, `npsPattern`, `regionFrets`, `inRegion`), and
`positions()` filters by region, so the editor, status line, legend and session share one
computation and the session stays offline-capable. Notes per string walks absolute pitches (new
`OPEN_MIDI` per tuning) and moves the whole pattern up 12 frets when it would leave 0–17; an
exhaustive check during planning (2,628 patterns) confirmed one of the two always fits.

**Editor (R-08 – R-10).** New pure transitions in `assets/js/fretboard/model.ts` (kind, fret bounds
that push each other, shape, position stepper, and `reconcileRegion` after mode/scale changes that
falls back to Whole neck with a notice or resets the position to 1). The `FretboardEditor` hook
renders the region controls per the design picture (segmented control, steppers with a typeable
number input, CAGED chips), a live region hint and a status-role notice. Region changes flow
through the existing hidden input, dirty-by-value check, explicit Save, stale-tab check and leave
guard unchanged.

No new Hex or npm dependency, no new table or column, no job, no new server event.

**Headless assumptions** (details in Complexity Tracking): the spec's CAGED and notes-per-string
rules override the design picture's script; extras are not shown under Notes per string (exact
2/3-per-string count); default CAGED shape is E; the fret stepper also accepts typing; NPS when
unavailable is `aria-disabled` (focusable, reason in its name) rather than `disabled`.

## Technical Context

**Language/Version**: Elixir 1.20.5 on Erlang/OTP 28.5.0.9; TypeScript ~5.9 bundled by esbuild on Node 24.23.0. All versions come from `mise.toml` and are unchanged.

**Primary Dependencies**: Existing only — Phoenix 1.8, Phoenix LiveView 1.2 (the 022 `FretboardEditor` hook with `phx-update="ignore"`, `push_event`), Ecto SQL 3.15 (jsonb `:map` field, data migration with `execute/2`), Jason, Gettext and the client catalog `assets/js/i18n`; Vitest 3 with happy-dom; Playwright 1.65.2 (`@playwright/test` pinned to the image's version) with `@axe-core/playwright`. Oban is present and unused here: nothing needs retry-until-confirmed.

**Storage**: PostgreSQL 18 as compose service `db` on `localhost:5432`, `pg_isready` healthcheck so `docker compose up --wait` returns only when it accepts connections; `psql`/`pg_dump`/`pg_restore` via `docker compose exec db`. One data migration `add_region_to_exercise_fretboards` adds the default `region` key to non-NULL `exercises.fretboard` values and removes it on rollback ([data-model.md](./data-model.md) § 1). No schema change.

**Testing**: ExUnit (DataCase, ConnCase, LiveViewTest) against compose `db`; Vitest for `music_theory` (fixed cases + CAGED and notes-per-string SC-001 sweeps), `fretboard_model` (transition and fallback tables), `fretboard_view`, `fretboard_editor`, `practice_engine`, `catalog`; Playwright 1.65.2 + axe against the `e2e` build (`scripts/e2e/start_prod.sh`): new `fretboard-region.spec.ts` and additions to the fretboard a11y, layout, save and practice specs. Entry point `scripts/check.sh`; `mix precommit` before handover ([quickstart.md](./quickstart.md)).

**Target Platform**: Linux container (`mix release`) on one node with managed PostgreSQL; desktop, tablet and phone browsers 320–1920 points wide.

**Project Type**: Web application — the single Phoenix/LiveView project at the repository root, client TypeScript in `assets/`, browser tests in `e2e/`.

**Performance Goals**: Every region change repainted within 0.2 s with no server round trip (SC-003): one pure transition plus a re-render of ≤ 108 positions; `npsPattern` is ≤ 18 notes and `inRegion` is O(1) per position. Practice payload grows by ~70 bytes per block; zero extra requests.

**Constraints**: No round trip per edit; explicit all-or-nothing Save; server refuses invalid region values (FR-010) and the whole diagram with them; old diagrams unchanged (FR-011); session works offline after load (Principle I); nothing conveyed by color alone, 44-pt targets, live announcements (Principle V); only `--fm-*` tokens (Principle VIII); no inline scripts; configuration never logged (022 `filter_parameters` already covers `fretboard`).

**Scale/Scope**: Constitution target of 1 node, ≤ 1,000 users, ≤ 100 concurrent. Domain: 4 region kinds, 5 shapes, 12 roots, 11 scales with notes-per-string positions (2,628 patterns across 3 tunings), 18 frets. Change set: 1 data migration; 1 changed Elixir module (`Fretboard`); 5 changed TS modules (`music/theory.ts`, `fretboard/model.ts`, `fretboard/view.ts`, `fretboard/editor.ts`, possibly `practice/engine.ts` for the empty case only); ~30 catalog keys per locale; 1 opacity token; CSS for the region block; 1 new and 4 extended Playwright specs; design docs 03 § 11 and 06-screens rows.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

Checked against constitution v1.4.2. Pre-research and post-design results are the same:
**PASS**, with no unjustified violations. Headless interpretations are recorded in Complexity
Tracking.

**Principles**

- [x] **I. Practice never stalls.** The session computes the region from the `load` reply already in memory (`fromPayload` + filtered `positions` + 022 `crop`); no request on block focus; an empty region shows the 022 notice instead of failing (R-11).
- [x] **II. Durable data on the server, timing on the device.** The region is durable exercise data in PostgreSQL, written only through the scope-checked exercise Save and validated server side (R-03); editing runs on the device with no per-event round trip. No timing or audio.
- [x] **III. Timing and audio accuracy.** N/A — the feature draws a static diagram and touches no metronome, timer, tuner, clip or recorder.
- [x] **IV. Privacy and untrusted content.** Region values are enumerated strings and bounded integers validated on the server and rendered via `textContent`/HEEx escaping; `fretboard` is already in `filter_parameters`; no measurement events; no publication path changes.
- [x] **V. Accessible and bilingual by construction.** Region segmented and CAGED chips are named buttons with `aria-pressed`; unavailable NPS is `aria-disabled` with the reason in its name; steppers are 44-pt buttons with a labelled numeric input; out-of-region frets are dimmed *and* named "outside the region" with the frets stated in text; hint `aria-live="polite"` and fallback notice `role="status"`; controls wrap/scroll inside their box at 320; every string in `en.json`/`pt-BR.json` with plurals (R-09, R-10, R-12).
- [x] **VI. Agnostic specs, technical decisions in the plan.** `spec.md` stays technology-free; choices are here and in research.md. Simplest fit: one key in an existing jsonb column, no table, dependency or job (R-01).
- [x] **VII. Autonomous development by default.** Built by the autonomous tool; every FR and scenario maps to an ExUnit, Vitest or Playwright check (traceability below); picture comparison, grayscale judgment, SC-002 timing with a person and the screen-reader spot check are operator steps (quickstart § 4), not tasks.
- [x] **VIII. Design system conformance.** Follows 02 § 2.3 (segmented control), the chip rule (CAGED shapes) and the region block of `Exercicio.dc.html`; selection is `bg.selected` + `accent.default` border; the new `opacity.fret-outside` value is added to `tokens.json` first and then to both `tokens.css` copies (same recorded hand-copy as 022, no generator exists); 03 § 11 (region variations, the spec's CAGED/NPS rules, typeable stepper) and 06-screens rows are updated in the same PR; Playwright layout specs check overflow, 44-pt targets and container alignment.

**Technology Stack**

- [x] **Backend.** Elixir + Phoenix; validation stays in the `Fretmonk.Exercises` context (`Fretboard` module).
- [x] **Database.** PostgreSQL 18 jsonb; one data migration. Full-text search N/A (gallery only).
- [x] **CRUD screens.** The exercise editor stays a LiveView; region controls live in the existing client hook (the stack's "client component" for fretboard editors).
- [x] **Practice engine.** The fretboard panel stays in the TypeScript `PracticeEngine` hook (`phx-update="ignore"`, `disconnected`/`reconnected` unchanged), no round trip.
- [x] **Metronome, Tuner, Recorder, Video.** N/A — untouched by this feature.
- [x] **Offline queue (IndexedDB).** N/A — viewing a region produces no practice facts; editing is library data saved with the exercise.
- [x] **Tablature and fretboard editors.** Immediate client response; persistence through the explicit exercise Save, as the stack row allows (constitution 1.4.2).
- [x] **Music theory.** CAGED and notes-per-string join scales, chords, degrees and tunings in the single shared `assets/js/music/theory.ts`, used by editor and session (R-04); the server validates bounds only.
- [x] **Background jobs.** N/A — Oban unchanged; nothing needs retry-until-confirmed.
- [x] **Identity.** The 002 `Scope` is reused; ownership comes from the exercise.
- [x] **Languages.** Client catalog keys in EN and PT with plurals; server error text unchanged (Gettext).
- [x] **Deployment.** One node + managed PostgreSQL; the data migration is additive and reversible and runs in the release's migrate step.
- [x] **Library versions pinned in lockfiles.** `mix.lock`, `assets/package-lock.json`, `e2e/package-lock.json` unchanged.

**Development workflow and gates**

- [x] **Repository language en-US.** All artifacts in en-US; Portuguese only in `pt-BR.json`.
- [x] **Tooling declared in `.autonomous.toml`.** Needs only the mise toolchains, Docker for `db` and the Playwright 1.65.2 browsers, all already declared.
- [x] **Spec Kit version, no `specify init --force`.** Untouched.
- [x] **Server domain logic has automated tests.** Region validation table, absent-region default, migration backfill/rollback, save/reopen, forged value, copy independence, payload.
- [x] **Music-theory module and practice engine have client tests.** CAGED and NPS fixed cases plus exhaustive SC-001 sweeps; model fallback tables; session crop of a region and the empty notice.
- [x] **Timing and audio limits demonstrated.** N/A — no timing or audio.
- [x] **Manual verification outside tasks.** Picture comparison at 1440/320, grayscale/light-theme judgment, SC-002 with a person and a screen-reader spot check go under "Pre-merge manual verification" (quickstart § 4).
- [x] **PR review of accessibility, data exposure and design conformance.** Covered by axe and keyboard Playwright walks, server validation tests and the token/layout specs.

## Requirement traceability

| Requirement | Design | Verification |
|---|---|---|
| FR-001, FR-002 | R-01, R-10 | Vitest `defaultConfig` region whole; view renders four options; Playwright segmented control |
| FR-003, US1-1/4/5 | R-08, R-09 | Vitest `setFretFrom`/`setFretTo` table (clamp, push other bound, single fret); editor test typed 25 / −1 / 3.5; Playwright US1 |
| US1-2/3/6, FR-007 | R-04 | Vitest frets 5–8 positions, legend only in-region, status "no notes marked · Frets 5–8" |
| FR-004, US2-1…5, SC-001 | R-05 | Vitest fixed CAGED cases, layers uses chord root, 12×5×3 sweep; Playwright G/E → 3–7, root change |
| FR-005, US3-1/2/7, SC-001 | R-06, R-07 | Vitest NPS fixed cases (F melodic minor pos 7 → 11–17) and 11-scale sweep; Playwright A minor position 1 |
| FR-006, US3-3, US5-3 | R-08, R-10 | Vitest `npsAvailable`; view `aria-disabled` + reason name; Playwright chord mode/axe |
| FR-008, US3-4/5/6, SC-007 | R-08 | Vitest fallback table (blues, chord, both, pentatonic reset, notice clear); Playwright notice visible and announced |
| FR-009 | R-10 | Vitest `statusText` whole / other / empty variants; strings off keep frets |
| FR-010, US4-1/3 | R-02, R-03 | ExUnit refusal table and as-given storage; LiveViewTest save → reopen, forged region error; Vitest dirty after fallback; Playwright leave guard |
| FR-011, US4-4 | R-02 | ExUnit migration backfill/rollback and absent-region decode; Vitest `fromPayload` without region |
| FR-012, US4-2, SC-005 | R-04, R-11 | Vitest `crop` of region positions (5–8 → 5–9, 15–16 → 13–17, 0–0 → 0–4); practice_engine empty notice; Playwright practice crop + offline |
| FR-013, US4-5 | R-11 | ExUnit copy carries region and edits stay independent |
| FR-014, US5-1/2/4, SC-006 | R-09, R-10 | Playwright keyboard walk, axe, live-region text, 320 pt no page overflow and 44-pt targets |
| FR-015, SC-003 | R-04, R-08 | Vitest recompute on root/scale/chord/tuning; Playwright click → repaint < 200 ms |
| FR-016 | R-05 | No fingering data or controls; Vitest CAGED marks every in-window scale note |
| SC-002 | R-09 | Playwright scripted flow; first-use timing with a person is manual (quickstart § 4) |
| SC-004 | R-01, R-02 | ExUnit + Playwright reopen restores kind, frets, shape, position |

## Project Structure

### Documentation (this feature)

```text
specs/023-fretboard-regions/
├── spec.md              # Feature spec (specify + clarify)
├── plan.md              # This file
├── research.md          # Phase 0 output (R-01 … R-13)
├── data-model.md        # Phase 1 output
├── quickstart.md        # Phase 1 output
├── contracts/           # Phase 1 output
│   ├── stored-config.md
│   ├── theory-and-model.md
│   └── ui-region.md
├── checklists/          # From specify/clarify
└── tasks.md             # Phase 2 output (/speckit-tasks, not created here)
```

### Source Code (repository root)

All directories already exist. *(new)* marks files this feature creates and *(changed)* files it
modifies.

```text
lib/fretmonk/exercises/
└── fretboard.ex                           # (changed) region keys, default, region?/2 validation
priv/repo/migrations/                      # (new) <timestamp>_add_region_to_exercise_fretboards.exs
assets/
├── css/app.css                            # (changed) region block, steppers, .fb-cell[data-outside]
├── css/tokens.css                         # (changed) --fm-opacity-fret-outside
├── js/music/theory.ts                     # (changed) OPEN_MIDI, SHAPES, cagedShift, nps*, regionFrets, inRegion, positions filter
├── js/fretboard/model.ts                  # (changed) Region type, DEFAULT_REGION, region transitions, reconcileRegion, notice
├── js/fretboard/view.ts                   # (changed) renderRegion, data-outside, status suffix
├── js/fretboard/editor.ts                 # (changed) region controls wiring, typed input handling, notice lifecycle
├── js/practice/engine.ts                  # (unchanged unless the empty-region path needs a guard)
├── js/i18n/locales/en.json, pt-BR.json    # (changed) fretboard.region.*, preview_frets, position_outside
└── test/                                  # (changed) music_theory, fretboard_model, fretboard_view,
                                           #           fretboard_editor, practice_engine, catalog
docs/system-design/
├── 03-domain-components.md                # (changed) § 11.3 region variations, rules, stepper input
├── 06-screens.md                          # (changed) exercise editor + session rows
├── tokens.json                            # (changed) opacity.fret-outside
└── tokens.css                             # (changed) same line as assets/css/tokens.css
test/
├── fretmonk/exercises/fretboard_test.exs  # (changed) region table; old "region key refused" case replaced
├── fretmonk/migrations_test.exs           # (changed) backfill and rollback
├── fretmonk/plans_test.exs                # (changed) copy and payload carry region
├── fretmonk_web/live/exercise_editor_live_test.exs  # (changed) save/reopen, forged region
└── support/exercises_fixtures.ex          # (changed) region in the fretboard attrs helper
e2e/
├── support/fretboard.ts                   # (changed) region helpers
└── tests/
    ├── fretboard-region.spec.ts           # (new) US1–US4
    └── fretboard-{a11y,layout,save,practice}.spec.ts  # (changed)
```

**Structure Decision**: Keep the single Phoenix project at the repository root. Server validation
stays in the existing `Fretmonk.Exercises` context (`lib/fretmonk/exercises/fretboard.ex`) with a
data migration in `priv/repo/migrations/`. All region logic goes into the existing client folders
`assets/js/music/` (theory) and `assets/js/fretboard/` (model, view, editor hook) created by 021–022;
the practice engine in `assets/js/practice/` reuses it. Tests go into `test/`, `assets/test/` and
`e2e/tests/`; design documentation into `docs/system-design/`. No new top-level project or service.

## Complexity Tracking

No constitution violation needs justification. The one recurring departure (Principle VIII,
`tokens.css` lines copied by hand because no generator exists) is the same as 022's and is listed
first. This plan ran headless, so its interpretations, assumptions and rejected alternatives are
recorded here:

| Decision / assumption | Why | Simpler or alternative option rejected because |
|---|---|---|
| `opacity.fret-outside` added to `tokens.json`, then written by hand into both `tokens.css` copies | No token generator exists; `design_tokens_test.exs` keeps the two copies identical | Reusing `opacity.string-off` mixes two meanings; a raw opacity in `app.css` breaks Principle VIII |
| Spec CAGED rule (`shift … shift+4`) over the design picture's per-shape windows (R-05) | The spec rule is derived and its examples (G/E → 3–7) contradict the picture's script; 03 § 11 is updated in the PR | Following the picture fails US2-1 and SC-001 |
| Notes-per-string moves the whole pattern up 12 frets instead of dropping out-of-range notes (R-06) | Spec clarify-review; verified for all 2,628 patterns during planning | The picture's script drops notes, breaking "exactly 2 or 3 per string" |
| Extras are not shown under Notes per string (R-07) | FR-005/SC-001 require exactly 2 or 3 notes per enabled string | Showing extras inside the pattern's span breaks the count; disabling NPS when extras exist adds an unlisted unavailability reason |
| Default CAGED shape `E` when none was chosen (R-02) | Spec sets no default; `E` is the picture's initial shape and the most common starting form | Any other letter is equally valid but undocumented anywhere |
| Region stored as nested `region` object, all sub-keys always present (R-01) | One concept, "stored as given" so switching back restores values; no schema change | Flat keys scatter the concept; a child table is excessive for 1:1 data |
| Backfill migration **and** decode/client tolerance of an absent `region` (R-02) | Uniform stored form for copies/payload; pre-deploy tabs still save | Tolerance only leaves mixed shapes forever; backfill only makes pre-deploy tabs fail with "invalid" |
| Backfill does not bump `lock_version` | The diagram's meaning is unchanged (FR-011); a bump would show a spurious stale-tab warning | Bumping is harmless to data but confuses users with open tabs |
| Fret stepper also has a typeable number input (R-09) | US1-5 requires typed values to be clamped and non-integers rejected; the picture shows a static value | A static value cannot be typed; a select is heavier and not in the picture |
| Unavailable NPS is `aria-disabled` (focusable) rather than `disabled` (R-10) | Spec: the reason must be in its accessible name and perceivable by keyboard; `disabled` buttons are skipped by Tab | The picture's `disabled` hides the reason from keyboard users |
| Stated region frets for Notes per string are the full six-string pattern span, also used for dimming (R-10) | Spec clarify-review: strings off do not change the stated frets | Per-enabled-string spans would make the stated frets jump when toggling strings |
| Fallback notice is editor-only state, not stored; cleared on any region change or unmount (R-08) | Spec: "stays until the user changes the region or leaves the editor" | Storing it would add a non-configuration field to the saved diagram |
