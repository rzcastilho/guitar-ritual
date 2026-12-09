# Implementation Plan: Exercise List and Editor Screens

**Branch**: `feature/014-exercise-screens` (feature id `014-exercise-screens`; breakdown `008-design-system/005-exercise-screens`) | **Date**: 2026-12-09 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/014-exercise-screens/spec.md`

## Summary

Rebuild the exercise list and the exercise editor to the design system (03 § 14–16, 02 § 1–5,
§ 11, 04 § 1–3, § 5–6). Presentation and interaction only: the stored data, validation rules and
ownership checks of 003/004/005/009 are unchanged, with no migration.

- **List** (US1, US2): each exercise is a page list row with four wrapping flex columns (identity
  with 12-pt dot and "{categoria} · {origem}", defaults "15 min · 96→120 bpm", material in words,
  actions). Own rows offer outline "Edit" + two-press "Delete"; template rows only "Customize".
  The category `<select>` becomes single-select toggle chips with `aria-pressed`; the no-result
  state shows the catalog sentence and an outline "Clear"; "New exercise" is the only primary
  button in every state.
- **Two-press delete** (US2, US3-6): one client module (`two_press_delete.ts`) drives the same
  button in the list and the editor — first press arms ("Confirm deletion", danger, named,
  announced, block impact fetched from the server), second press deletes; Escape, focus leaving,
  pressing elsewhere or arming another reverts; no timeout; failures stay in the row and are never
  queued. The editor's delete `<dialog>` is removed.
- **Editor** (US3): flex columns form (600, grows) + summary card (300) that stack form-first;
  prominent name, category chips (radio semantics), instructions, and steppers (−/+ 44-pt, display
  value that also accepts typing and arrow keys, disabled at limits). The summary keeps the plan
  preview and lists material as an inline definition list or "Só instruções". "Salvo. Ver
  exercícios" stays inline until the next change.
- **Clips** (US4): clip rows with thumbnail (CSS placeholder on failure), name, "2:15 – 3:40 ·
  1:25 de duração", canonical address link, "Loop clip" toggle chip (draft), named 44-pt remove;
  inline add-clip form (3/1/1/2) with fix-it errors under each field, announced assertively. The
  preview gains a clip selector, loads the platform player only on first play or pick, and uses
  the design layout of the 007 player (position bar spanning only the clip, restart, playback-only
  loop chip, 0,5×/0,75×/1× pill speeds with 44-pt hit areas, Open on YouTube).
- **Copy**: design-catalog copy in pt_BR, `en` msgstrs for every id the two screens render, new
  strings in both languages ([contracts/catalog-keys.md](./contracts/catalog-keys.md)).

**Approach** (decisions in [research.md](./research.md)): R-01 row layout; R-02 links; R-03/R-04/
R-05 two-press delete (client binder + `delete_impact`/`delete_exercise` replies, `stream_delete`,
focus rules); R-06 chips; R-07 empty states; R-08 stepper; R-09 summary; R-10 sticky saved
indicator; R-11 clip row; R-12 add-clip errors; R-13 preview selector + lazy cue + design layout;
R-14 editor layout; R-15 catalog; R-16 fault seam; R-17 tests.

**Headless assumptions** (no human to ask; each records the rejected alternative):

- *Second press before the block count arrives*: ignored until the `delete_impact` reply lands, so
  the "used in N blocks" warning can never be skipped by a fast double click. Rejected: allowing
  it (could delete plan blocks the user was never told about).
- *Revert on "pressing another control"*: implemented as `focusout` **plus** any `pointerdown`
  outside the button, because Safari does not move focus to clicked buttons. Rejected: `focusout`
  only (mouse users on Safari would keep a stale armed button).
- *Row "Loop clip" chip*: a server event (`toggle_clip_loop`) flipping the draft in `@clips`.
  Rejected: client-only toggle of the hidden input (two writers of one draft value) and a checkbox
  styled as a chip (reports "checked", not the "pressed" state 02 § 1.4 asks for).
- *Thumbnail fallback*: always render `<img alt="">` over a placeholder background; a broken
  empty-alt image paints nothing. Rejected: `onerror` handler (inline script is forbidden) and
  keeping the 004 "only when available" rule (the spec asks for the standard thumbnail on every
  row).
- *Player layout scope*: the design layout is an option of `createClipPlayerView` used only by the
  editor preview; the practice screen keeps its layout until `008-design-system/007-practice-screen`.
  Rejected: restyling the session player here (outside this breakdown's scope).
- *Gettext ids*: existing ids are reused with design copy as their values; only missing strings
  get new ids (snake-cased design keys). Rejected: renaming every id to the design key (churn
  across 003/004/009 code and tests with no visible change).
- *Template origin word*: pt "modelo" / en "template", added to both design catalogs as
  `exercises.origin.template`. Rejected: "modelo da equipe" (longer than the design's one-word
  origin; the team context is already given by the Customize action and the invitation hint).
- *Stepper off-step input*: −/+ from an off-step or out-of-range typed value moves to the next
  valid grid value in that direction (clamped); the typed value itself is never silently changed.
  Rejected: snapping on blur (spec: not silently corrected).

## Technical Context

**Language/Version**: Elixir 1.20.5 on Erlang/OTP 28.5.0.9; HEEx; TypeScript ~5.9 bundled by esbuild (LiveView hooks in `assets/js/`); CSS via the Tailwind v4 CLI with `@import "tailwindcss" source(none)` kept; Node 24.23.0 for Vitest and Playwright. All versions pinned in `mise.toml`, `mix.lock`, `assets/package-lock.json`, `e2e/package-lock.json` (unchanged).

**Primary Dependencies**: Existing only — Phoenix ~> 1.8, Phoenix LiveView ~> 1.1 (streams, `JS.ignore_attributes`, hook replies), Ecto/Postgrex, Gettext, Heroicons via `<.icon>`; the 007 clip player (`assets/js/clip_player/*`, YouTube IFrame Player API); 012 state components (`LoadState`, `SaveIndicator`). Oban and Req untouched. Client tests: Vitest + happy-dom. Browser: `@playwright/test` 1.65.2 + `@axe-core/playwright`. No new Hex or npm package.

**Storage**: PostgreSQL 18 as the Docker Compose service `db` (`compose.yaml`, `localhost:5432`, `pg_isready` healthcheck so `docker compose up --wait` returns only when it accepts connections; `psql`/`pg_dump`/`pg_restore` via `docker compose exec db`). No schema change and no migration: exercises, video clips, plan blocks and templates are read and deleted through the existing `Exercises` and `Plans` contexts ([data-model.md](./data-model.md)).

**Testing**: ExUnit against compose `db` — `exercises_live_test.exs`, `exercise_editor_live_test.exs`, an exercise-components test, `catalog_test.exs` (en coverage for the listed ids), `catalog_coverage_test.exs`, `stylesheet_tokens_test.exs` (new `@tokens-only exercise-screens` block), fault-seam test; Vitest — new `two_press_delete.test.ts`, updated `exercise_editor.test.ts` (stepper, summary list, sticky saved), `exercise_list.test.ts` (chip trigger, delete binding), `clip_preview.test.ts` (selector, lazy cue, removal), `clip_view.test.ts` (design layout), `clip_controller.test.ts` (`cue`), `save_indicator.test.ts`; Playwright 1.65.2 — updates to `exercises-{list,delete,editor,a11y,leave,resilience}`, `clips-{add,errors,loop-remove,preview,summary,availability,a11y}`, `templates-{library,customize,readonly,a11y}` specs. Entry points `scripts/check.sh` and `mix precommit` ([quickstart.md](./quickstart.md)).

**Target Platform**: Same as 001–013 — Linux container (`mix release`) on one node + managed PostgreSQL; current desktop, tablet and phone browsers from 320 to 1920 wide (flex-wrap, `:has()`, `aria-pressed`, `MutationObserver` all supported).

**Project Type**: Web application — single Phoenix project at the repository root; LiveView screens in `lib/guitar_ritual_web/live/`, components in `lib/guitar_ritual_web/components/`, client hooks in `assets/js/`, styles in `assets/css/`, browser tests in `e2e/`.

**Performance Goals**: List of 50 exercises renders in one stream as today (003 performance spec keeps passing); chip filter keeps the 300 ms skeleton rule (012); −/+ and summary update without a server round trip; opening the editor with clips makes zero requests to the video platform until play or pick; preview position updates ≥ 1/s (existing 250 ms poll).

**Constraints**: No change to stored data, validation ranges (duration 5–120 step 5, tempos 40–240 step 1, ≤ 20 clips, ≤ 720:00, names ≤ 100), ownership checks or 009 template rules (templates never deletable); deletes not queued offline; one primary button per visible area; WCAG 2.x AA, 44-pt targets, visible focus, announced toggle states, reduced motion, 320–1920 without sideways scroll (Principle V); no inline `<script>`, only `app.js`/`app.css`; every string from Gettext/client catalog in pt_BR and en, no concatenated fragments; user text rendered escaped; existing 001–013 suites keep passing (updated where they assert replaced ids/copy: dialog delete, select filter, per-row Preview, primary empty-state buttons).

**Scale/Scope**: Constitution target (1 node, ≤ 1,000 users, 100 concurrent) — unaffected. This feature: 2 LiveViews reworked (`ExercisesLive`, `ExerciseEditorLive`), `ExerciseComponents` gains `exercise_row/1`, `category_chip/1`, `stepper/1`, `two_press_delete_button/1`, reworked `clip_row/1`, `clip_section/1`, `summary_panel/1` (and loses `confirm_dialog` use for delete); 1 new TS module (`two_press_delete.ts`), 6 TS modules changed (`exercise_list`, `exercise_editor`, `clip_preview`, `clip_player/view`, `clip_player/controller`, `states/save_indicator`); 1 new `@tokens-only` CSS block replacing ≈ 540 legacy lines; ~25 Gettext ids added, ~25 revalued, ~9 removed, ~90 `en` msgstrs added; 5 client catalog keys; 1 fault seam + 1 test route; `YouTubeLink.display_url/1`; ~4 ExUnit files updated/added, ~7 Vitest files, ~17 Playwright specs updated.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

Constitution v1.3.0. Evaluated before research and re-evaluated after Phase 1 design; result
unchanged: **PASS**, no violations (Complexity Tracking empty).

- [x] **I. Practice never stalls** — No practice code path changes; the shared clip controller only gains a `cue` method and an opt-in view layout used by the editor, so the session player behaves as in 007; editor failures (save, delete, video) say what happened and what to do without codes, and deletes are never queued (they are not practice facts).
- [x] **II. Durable data on the server, timing and audio on the device** — Exercises, clips and plan blocks stay server-owned; delete, impact count and loop draft go through LiveView events checked against `current_scope`; clip playback, steppers, summary and the two-press state run on the device with no round trip per event.
- [x] **III. Timing and audio accuracy** — The clip start/stop/loop limit (1 s) is enforced by the unchanged 007 controller; the preview's lazy load only delays when the adapter is created. The existing Vitest controller tests and `clip-player-real.spec.ts` stay in the gate, and the operator repeats the real-platform clip check once in the new layout (quickstart § 5). No metronome, timer, tuner or recorder change.
- [x] **IV. Privacy and untrusted content** — Exercise and clip names, instructions and addresses are rendered as escaped text (`data-user-data`), links use `rel="noopener noreferrer"` and thumbnails `referrerpolicy="no-referrer"`; failure logs carry the exception module only; nothing is collected or published.
- [x] **V. Accessible and bilingual by construction** — 44-pt targets (speed pills extend their hit area), visible focus, `aria-pressed`/radio states, named −/+ and remove buttons, polite/assertive regions, category name always beside its dot, reduced motion, 320–1920 without sideways scroll, axe in both themes; every string from the catalogs with `en` filled ([contracts/catalog-keys.md](./contracts/catalog-keys.md), checklists in the two UI contracts § 6).
- [x] **VI. Agnostic specs, technical decisions in the plan; simplest solution** — spec.md stays technology-free; decisions live here and in research.md; the design reuses existing contexts, streams, the 007 controller and 012 state components; no new dependency, table, route (except one test-only route) or service.
- [x] **VII. Autonomous development by default** — Built by the autonomous pipeline; every acceptance scenario maps to an ExUnit, Vitest or Playwright check ([quickstart.md](./quickstart.md) § 4); human-only checks are listed for `### Pre-merge manual verification` (quickstart § 5).
- [x] **Technology Stack** — Elixir + Phoenix LiveView for the CRUD screens, TypeScript hooks on the client, YouTube IFrame Player API for video, Gettext + client catalog PT/EN, PostgreSQL via compose; Oban not involved; no deviation, no amendment.
- [x] **Repository language** — All artifacts of this feature are en-US; Portuguese appears only as catalog values and test expectations.
- [x] **Quality gates: automated tests** — Server domain logic touched (delete reply paths, loop toggle, fault seam) has ExUnit tests; client modules (two-press delete, stepper, summary, preview, controller `cue`, saved indicator) have Vitest tests; Playwright covers each user story and SC-002/004/005/006/007.
- [x] **Quality gates: PR review of accessibility and data exposure** — Two reworked screens; review checklists are [ui-exercise-list.md § 6](./contracts/ui-exercise-list.md) and [ui-exercise-editor.md § 6](./contracts/ui-exercise-editor.md); no new data exposure (ownership unchanged, templates still read-only).
- [x] **Timing/audio features demonstrate Principle III limits** — The only timing-adjacent code is the clip preview; its limits are covered by the unchanged 007 automated checks plus the operator's one real-platform pass in the new layout (see III).
- [x] **Tooling declared in `.autonomous.toml`** — No new tool: Elixir/Erlang/Node from `mise.toml`, PostgreSQL via `compose.yaml`, Playwright 1.65.2 Chromium already declared.
- [x] **Spec Kit / constitution integrity** — `specify init --force` is not run; `.specify/` is untouched by this feature.
- [x] **Human-only verification kept out of task lists (v1.3.0)** — Visual review, screen-reader pass and the real-YouTube check are bullets for `### Pre-merge manual verification`; everything automatable is a task.
- [x] **Wave 006 gallery gate** — N/A: this feature does not touch the gallery (not built yet).

## Project Structure

### Documentation (this feature)

```text
specs/014-exercise-screens/
├── plan.md              # This file
├── research.md          # Phase 0: starting point + decisions R-01 – R-17
├── data-model.md        # Phase 1: stored entities (unchanged), view assigns, client state machines
├── quickstart.md        # Phase 1: validation guide (ExUnit, Vitest, Playwright, manual pre-merge list)
├── contracts/
│   ├── ui-exercise-list.md     # list DOM ids, row columns, chips, delete button, states, a11y checklist
│   ├── ui-exercise-editor.md   # editor layout, steppers, save feedback, clips, preview, summary, a11y checklist
│   ├── live-events.md          # new/changed LiveView events and replies, client-only behavior, test route
│   └── catalog-keys.md         # Gettext ids ↔ design keys, pt_BR/en copy, revalued and removed ids, client keys
├── checklists/          # from specify/clarify
└── tasks.md             # Phase 2 (/speckit-tasks — not created here)
```

### Source Code (repository root)

```text
lib/guitar_ritual/exercises/
├── fault_injection.ex                  # :exercise_delete seam documented (same mechanism)
├── clip_input.ex                       # error messages → design fix-it copy (ids kept)
└── youtube_link.ex                     # NEW display_url/1 ("youtube.com/watch?v={id}")
lib/guitar_ritual_web/live/
├── exercises_live.ex                   # rows, chips (filter_category), clear_filters, delete_impact, delete_exercise
└── exercise_editor_live.ex             # steppers, two-press delete events, toggle_clip_loop, clip_alert; dialog delete removed
lib/guitar_ritual_web/components/
└── exercise_components.ex              # exercise_row, category_chip, stepper, two_press_delete_button; clip_row,
                                        #   clip_section, summary_panel reworked; invitation/template_view outline buttons
lib/guitar_ritual_web/controllers/
└── test_support_controller.ex          # fail_next_delete (test routes only)
lib/guitar_ritual_web/router.ex         # POST /__test__/exercises/fail-next-delete (test routes only)

assets/js/
├── two_press_delete.ts                 # NEW state machine + bindTwoPressDelete(root, deps)
├── exercise_list.ts                    # chip-click LoadState trigger, delete binding, announcer, focus after delete
├── exercise_editor.ts                  # stepValue + stepper clicks, summary <dl>, sticky saved + clear on input, delete binding
├── clip_preview.ts                     # selector from draft rows, lazy cue, removal rules
├── clip_player/controller.ts           # cue(clip); togglePlay from a cued idle loads and plays
├── clip_player/view.ts                 # {layout: "design"}: media button, elapsed/progress/length, chip loop, pill speeds
├── states/save_indicator.ts            # saved({sticky, link})
└── i18n/locales/{pt-BR,en}.json        # editor.saved, editor.view_exercises, editor.preview.*
assets/css/app.css                      # NEW @tokens-only exercise-screens block (row, chips, stepper, well, card, dl,
                                        #   clip row, inline form, danger confirm, preview layout); legacy exercise/clip
                                        #   rules (~lines 490–1030) removed

priv/gettext/default.pot, errors.pot, {pt_BR,en}/LC_MESSAGES/{default,errors}.po   # per contracts/catalog-keys.md
docs/system-design/strings.{pt-BR,en-US}.json                                       # + exercises.origin.template, exercises.deleteFailed

test/guitar_ritual_web/live/{exercises_live,exercise_editor_live}_test.exs          # updated
test/guitar_ritual_web/exercise_components_test.exs                                 # NEW (row, stepper, clip row)
test/guitar_ritual_web/{catalog,catalog_coverage,stylesheet_tokens}_test.exs        # updated
test/guitar_ritual/exercises/{youtube_link,fault_injection}_test.exs               # updated
assets/test/two_press_delete.test.ts                                                # NEW
assets/test/{exercise_list,exercise_editor,clip_preview,clip_view,clip_controller,save_indicator}.test.ts  # updated
e2e/tests/exercises-*.spec.ts, clips-*.spec.ts, templates-*.spec.ts                 # updated selectors + new scenarios
e2e/support/{exercises,clips}.ts                                                    # helpers: armDelete, failNextDelete, stepper
```

**Structure Decision**: Single Phoenix project at the repository root, unchanged. Server
rendering lives in the existing `lib/guitar_ritual_web/live/` (`exercises_live.ex`,
`exercise_editor_live.ex`) and `lib/guitar_ritual_web/components/exercise_components.ex`; the only
domain-side edits are in `lib/guitar_ritual/exercises/` (`youtube_link.ex`, `clip_input.ex`,
`fault_injection.ex`). Client code stays in `assets/js/` (one new module `two_press_delete.ts`)
with tests in `assets/test/`; styles in `assets/css/app.css`; catalogs in `priv/gettext/`,
`assets/js/i18n/locales/` and `docs/system-design/`; server tests in `test/`; browser tests in
`e2e/tests/` + `e2e/support/`. No migration, no new context, live session or dependency.

## Complexity Tracking

No Constitution Check violations; nothing to justify.

| Violation | Why Needed | Simpler Alternative Rejected Because |
|-----------|------------|-------------------------------------|
| — | — | — |

Recorded design choices beyond the minimum (not constitution violations): the two-press delete is
a client state machine with server replies rather than server-held state (R-03), because its
revert rules are focus events that must not wait for a round trip; the clip controller gains a
`cue` state so the preview can show a selected clip without contacting the video platform (R-13);
`SaveIndicator` gains a sticky mode because the success line now holds a link (R-10); one
test-only route and fault seam exist solely to make the failed-delete scenario automatable (R-16).
