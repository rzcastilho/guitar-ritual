# Implementation Plan: Plan Screen

**Branch**: `feature/015-plan-screen` (feature id `015-plan-screen`; breakdown `008-design-system/006-plan-screen`) | **Date**: 2026-12-09 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/015-plan-screen/spec.md`

## Summary

Rebuild the Plan screen (`/plan`) on the design system (03 § 1–4, 02 § 2, § 4, § 7, § 10,
04 § 1, § 3, § 5.3). Presentation and interaction only: the stored plan, the 005 sync protocol
(`load`/`change`), validation, the 30-block limit, autosave, last-write-wins, the leave guard and
ownership checks are unchanged; there is no migration.

- **Header** (US1): plan name `h1`, subtitle `plan.intro`, inline stats "Total na semana"
  ("4h 05") and "Dias de estudo" ("5 de 7") as a `dl`, the 012 save indicator, and "Praticar hoje"
  as the primary button inside the header aside. No "Meus planos".
- **Layout** (US1): flex-wrap columns, library (260) first, main column (560, grows) with the week
  card and the editor card; stacks library-first with no breakpoint; the week grid keeps a 920-pt
  minimum and scrolls inside its card (a named, focusable region), never the page.
- **Week** (US1): seven equal day columns; the day header is one button with name and total
  ("40 min · hoje" on today); selection is a frame plus `aria-pressed`, today is a word plus
  `aria-current`; empty days read "Descanso" / "0 min"; blocks are three-line buttons
  (category, name clamped to two lines by CSS, "15 min · 96→120 bpm") with a reserved 2-pt border.
- **Library** (US2): card with "Toque para adicionar em **Sexta**", "Criar novo exercício"
  outline button, search with placeholder, compact single-choice category chips ("Todas" first),
  and items with dot, name, "{categoria} · {n} min" and a plus icon, named
  "Adicionar {exercício} a {dia}".
- **Editor** (US3): card below the week with "{categoria} · {dia}", the name, the action group
  (Mover para cima, Mover para baixo, Dia anterior, Dia seguinte, Duplicar as secondary; Remover
  bloco outline, last), the tempo rule, three steppers sharing 014's markup and stepping rule
  (disabled at limits), the Metrônomo chip and the notes text area; empty prompt otherwise.
- **Copy**: design copy in pt-BR with en kept in step; new and revalued ids in
  [contracts/catalog-keys.md](./contracts/catalog-keys.md).

**Approach** (decisions in [research.md](./research.md)): R-01 keep the server/hook split and
extract a pure renderer; R-02 layout; R-03 week scroll region; R-04 day header; R-05 block and
CSS clamp; R-06 duration formats; R-07 zero-shift framing; R-08 editor; R-09 shared stepper;
R-10 metronome chip; R-11 library; R-12 add-to line; R-13 header; R-14 states; R-15 day names;
R-16 catalog; R-17 styles; R-18 tests.

**Headless assumptions** (no human to ask; each records the rejected alternative):

- *Block metadata format*: always whole minutes ("120 min · …"), hours only on day and week
  totals. The clarification's "block and day totals" is read as day totals (a block has a
  duration, not a total); 03 § 2 and FR-007 fix "{duration} min". Rejected: "2h 00" on a block.
- *Day header `aria-pressed`*: true for the selected day even while a block is selected (the spec
  says a day is always selected and announced). Rejected: 005's "pressed only with no block".
- *Unavailable moves*: keep 005's `aria-disabled` + spoken reason (focusable, "disabled and
  announced"); only steppers use native `disabled`. Rejected: native `disabled` on moves (removes
  the reason from the tab order and breaks the 005 test).
- *Origin label*: not shown on library items (spec) nor on blocks (03 § 2 three lines); this
  supersedes 009 FR-001 for the Plan screen only — the Exercises list keeps "modelo";
  `data-origin` stays for tests. Rejected: a fourth line on blocks.
- *pt-BR day names*: revalued to the design catalog ("Segunda" … "Domingo") app-wide. Rejected:
  plan-only day keys (two names for one day) and three-letter names (spec uses full names).
- *Category chips*: a separate `library_category` event, not part of the search form. Rejected:
  radio inputs in the form (radio semantics belong to the editor's field, per 014).
- *Picture vs catalog for an empty day's total*: "0 min" (spec Default), not the picture's
  "Livre" (no catalog key).

## Technical Context

**Language/Version**: Elixir 1.20.5 on Erlang/OTP 28.5.0.9; HEEx; TypeScript ~5.9 bundled by esbuild (LiveView hooks in `assets/js/`); CSS via the Tailwind v4 CLI with `@import "tailwindcss" source(none)` kept; Node 24.23.0 for Vitest and Playwright. All versions pinned in `mise.toml`, `mix.lock`, `assets/package-lock.json`, `e2e/package-lock.json` (unchanged).

**Primary Dependencies**: Existing only — Phoenix ~> 1.8, Phoenix LiveView ~> 1.1 (streams, hook `pushEvent` replies, `disconnected`/`reconnected`), Ecto/Postgrex, Gettext, Heroicons (`<.icon>` server-side; `hero-*` mask classes on the client); 012 state modules (`LoadState`, `SaveIndicator`, `cardSkeleton`, `loadFailed`, connection banner); 014 pieces (`category_chip/1`, stepper markup, `stepValue`/`syncSteppers`). Oban and Req untouched. Client tests: Vitest + happy-dom. Browser: `@playwright/test` 1.65.2 + `@axe-core/playwright`. No new Hex or npm package.

**Storage**: PostgreSQL 18 as the Docker Compose service `db` (`compose.yaml`, `localhost:5432`, `pg_isready` healthcheck so `docker compose up --wait` returns only when it accepts connections; `psql`/`pg_dump`/`pg_restore` via `docker compose exec db`). No schema change and no migration: plans, blocks and exercises are read and changed through the existing `Plans` and `Exercises` contexts ([data-model.md](./data-model.md)).

**Testing**: ExUnit against compose `db` — `plan_live_test.exs` (header, library chips, `library_category`, item meta, no-results, empty state), `catalog_test.exs` (en for plan ids), `catalog_coverage_test.exs`, `stylesheet_tokens_test.exs`/`design_tokens_test.exs` (new `@tokens-only plan-screen` block); Vitest — `plan_model.test.ts` (`formatDuration`), new `plan_render.test.ts`, `plan_board.test.ts` (steppers, selection, focus), new `stepper.test.ts`, new `plan_library.test.ts`, `exercise_editor.test.ts` (imports moved), `catalog.test.ts`; Playwright 1.65.2 — new `plan-screen.spec.ts` (US1–US3, SC-002/003/004/006/007), updated `plan-{a11y,block,create,leave,library,limits,practice-delete,reorder,resilience,today}.spec.ts`, `templates-plan.spec.ts`, `system-states-load.spec.ts`, and practice specs reading pt day names. Entry points `scripts/check.sh` and `mix precommit` ([quickstart.md](./quickstart.md)).

**Target Platform**: Same as 001–014 — Linux container (`mix release`) on one node + managed PostgreSQL; current desktop, tablet and phone browsers from 320 to 1920 wide (flex-wrap, CSS grid, `-webkit-line-clamp`/`line-clamp`, `aria-pressed` all supported).

**Project Type**: Web application — single Phoenix project at the repository root; LiveView in `lib/guitar_ritual_web/live/`, components in `lib/guitar_ritual_web/components/`, client hooks in `assets/js/`, styles in `assets/css/`, browser tests in `e2e/`.

**Performance Goals**: Selection, stepper presses and adds redraw locally with no server round trip (one queued `change` per edit, coalesced per field); "Salvo" within 1 s on a normal connection (SC-002); a 30 × 7 = 210-block week redraws in one frame budget (the renderer rebuilds only `#plan-week` and patches the editor in place, as today); 300 ms skeleton rule (012).

**Constraints**: No change to stored data, validation ranges (duration 5–120 step 5, tempos 40–240 step 1, independent; notes ≤ 2,000; ≤ 30 blocks/day), sync protocol or ownership checks; WCAG 2.x AA, 44-pt targets (36-pt chips with 44 hit areas), visible focus, announced toggle/selection/today state, reduced motion, 320–1920 without page-level sideways scroll (Principle V); no inline `<script>`, only `app.js`/`app.css`; every string from Gettext/client catalog in pt-BR and en, no concatenated fragments; user text via `textContent`/escaped HEEx; existing 005/009/012 suites keep passing (updated only where they assert replaced copy or markup).

**Scale/Scope**: Constitution target (1 node, ≤ 1,000 users, 100 concurrent) — unaffected. This feature: 1 LiveView reworked (`PlanLive`: header, layout, `library_category`), `PlanComponents` reworked (`library_panel/1`, `empty_state/1`); client: `plan/board.ts` slimmed to a controller, new `plan/render.ts`, `plan/model.ts` (`formatDuration`), `plan/library.ts` (add-to line, labels), new shared `stepper.ts` (moved from `exercise_editor.ts`); 1 new `@tokens-only plan-screen` CSS block replacing ≈ 450 legacy plan lines; 7 new + ~10 revalued Gettext ids, ~16 client keys added, ~11 revalued, ~7 removed; 4 design-catalog keys added; ~4 ExUnit files, ~7 Vitest files, ~14 Playwright specs touched.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

Constitution v1.3.0. Evaluated before research and re-evaluated after Phase 1 design; result
unchanged: **PASS**, no violations (Complexity Tracking empty).

- [x] **I. Practice never stalls** — No practice code path changes; the plan editor keeps 005's offline queue (edits stay on screen, pending markers, resent on reconnect), and failure messages ("Não salvo. Suas alterações continuam na tela.", day full, gone) say what happened and what to do without codes.
- [x] **II. Durable data on the server, timing and audio on the device** — The plan stays server-owned through the unchanged `load`/`change` events, every call checked against `current_scope`; the new `library_category` event only reads the user's own library and visible templates; selection, steppers and redraws run on the device with no round trip per event.
- [x] **III. Timing and audio accuracy** — N/A: the screen has no metronome, timer, tuner, recorder or video playback; the metronome chip only stores a block's tool flag.
- [x] **IV. Privacy and untrusted content** — Plan names, exercise names and block notes are rendered with `textContent` on the client and escaped HEEx on the server (no `innerHTML`, no `raw`); the add-to line inserts the day name as a text node; no new data is collected, logged or published (`load`/`change` payloads stay unlogged).
- [x] **V. Accessible and bilingual by construction** — Named controls (−/+ "Diminuir/Aumentar {rótulo}", items "Adicionar {exercício} a {dia}", full names on clamped blocks), `aria-pressed`/`aria-current`/`aria-disabled` states, 44-pt targets, visible focus, focusable named week scroll region, reduced motion, 320–1920 without page scroll, axe AA in both themes; every string from the catalogs in pt-BR and en ([contracts/catalog-keys.md](./contracts/catalog-keys.md), checklist in [contracts/ui-plan-screen.md § 6](./contracts/ui-plan-screen.md)).
- [x] **VI. Agnostic specs, technical decisions in the plan; simplest solution** — spec.md stays technology-free; decisions live here and in research.md; the design reuses the existing hook, model, sync queue, 012 states and 014 stepper/chip; no new dependency, table, route, context or service.
- [x] **VII. Autonomous development by default** — Built by the autonomous pipeline; every acceptance scenario maps to an ExUnit, Vitest or Playwright check ([quickstart.md § 4](./quickstart.md)); human-only checks are listed for `### Pre-merge manual verification` (quickstart § 5).
- [x] **Technology Stack** — Elixir + Phoenix LiveView for the Plan CRUD screen, TypeScript LiveView hook (`phx-update="ignore"`, `disconnected`/`reconnected`) for the board, Gettext + client catalog PT/EN, PostgreSQL via compose; Oban not involved; no deviation, no amendment.
- [x] **Repository language** — All artifacts of this feature are en-US; Portuguese appears only as catalog values and test expectations.
- [x] **Quality gates: automated tests** — Server logic touched (`library_category`, filter parsing) has ExUnit tests; client modules (model formats, renderer, board stepper/selection, shared stepper, library hook) have Vitest tests; Playwright covers each user story and SC-002 to SC-007.
- [x] **Quality gates: PR review of accessibility and data exposure** — One reworked screen; the review checklist is [contracts/ui-plan-screen.md § 6](./contracts/ui-plan-screen.md); no new data exposure (ownership unchanged, templates read-only).
- [x] **Timing/audio features demonstrate Principle III limits** — N/A: this feature touches no timing or audio code (see III).
- [x] **Tooling declared in `.autonomous.toml`** — No new tool: Elixir/Erlang/Node from `mise.toml`, PostgreSQL via `compose.yaml`, Playwright 1.65.2 Chromium already declared.
- [x] **Spec Kit / constitution integrity** — `specify init --force` is not run; `.specify/` is untouched by this feature.
- [x] **Human-only verification kept out of task lists (v1.3.0)** — Visual comparison with `plan.png`, the screen-reader pass and the real-window resize are bullets for `### Pre-merge manual verification`; everything automatable is a task.
- [x] **Wave 006 gallery gate** — N/A: this feature does not touch the gallery (not built yet).

## Project Structure

### Documentation (this feature)

```text
specs/015-plan-screen/
├── plan.md              # This file
├── research.md          # Phase 0: starting point + decisions R-01 – R-18
├── data-model.md        # Phase 1: stored entities (unchanged), view state, selection table, formats, steppers
├── quickstart.md        # Phase 1: validation guide (ExUnit, Vitest, Playwright, manual pre-merge list)
├── contracts/
│   ├── ui-plan-screen.md   # DOM structure and ids: header, layout, week, block, editor, library, states, a11y checklist
│   ├── live-events.md      # server events (new library_category), client DOM events, client-only interactions
│   └── catalog-keys.md     # Gettext and client keys: new, revalued, removed; design-catalog additions
├── checklists/          # from specify/clarify
└── tasks.md             # Phase 2 (/speckit-tasks — not created here)
```

### Source Code (repository root)

```text
lib/guitar_ritual_web/live/
└── plan_live.ex                        # header (subtitle, dl stats, practice-today in aside), layout order
                                        #   library-first + #plan-main, library_category event, library_filter q-only
lib/guitar_ritual_web/components/
├── plan_components.ex                  # library_panel/1 rebuilt (card, add-to line, create button, chips,
                                        #   item meta + plus icon), empty_state/1 restyled
└── exercise_components.ex              # category_chip/1 reused (no change, or an optional `compact` attr)

assets/js/
├── stepper.ts                          # NEW: stepValue, syncSteppers (moved), renderStepper
├── exercise_editor.ts                  # imports/re-exports stepper.ts
├── plan/render.ts                      # NEW: pure renderers (week card, day, block, editor card, steppers)
├── plan/board.ts                       # controller only: events, stepper presses, sync, focus, summary values
├── plan/model.ts                       # formatDuration replaces formatMinutes
├── plan/library.ts                     # #library-add-to line, item labels without visible-text suffix
└── i18n/locales/{pt-BR,en}.json        # per contracts/catalog-keys.md § 3
assets/css/app.css                      # NEW @tokens-only plan-screen block; legacy .plan-* rules and plan
                                        #   selectors in interaction-states removed; pending rules moved

priv/gettext/default.pot, {pt_BR,en}/LC_MESSAGES/default.po     # per contracts/catalog-keys.md §§ 1–2
docs/system-design/strings.{pt-BR,en-US}.json                    # + plan.library.itemMeta, plan.block.meta,
                                                                 #   plan.block.unitMinutes, plan.block.unitBpm

test/guitar_ritual_web/live/plan_live_test.exs                   # updated
test/guitar_ritual_web/{catalog,catalog_coverage}_test.exs       # updated
assets/test/{plan_render,stepper,plan_library}.test.ts           # NEW
assets/test/{plan_model,plan_board,exercise_editor,catalog}.test.ts   # updated
e2e/tests/plan-screen.spec.ts                                    # NEW
e2e/tests/plan-*.spec.ts, templates-plan.spec.ts,
  system-states-load.spec.ts, practice-*.spec.ts (day names)     # updated selectors/copy
e2e/support/plans.ts                                             # helpers: stepper(page, field, dir), weekCard, chip
```

**Structure Decision**: Single Phoenix project at the repository root, unchanged. Server
rendering stays in the existing `lib/guitar_ritual_web/live/plan_live.ex` and
`lib/guitar_ritual_web/components/plan_components.ex`; no domain code in `lib/guitar_ritual/`
changes. Client code stays in `assets/js/` and `assets/js/plan/` (new `assets/js/stepper.ts` and
`assets/js/plan/render.ts`), tests in `assets/test/`; styles in `assets/css/app.css`; catalogs in
`priv/gettext/`, `assets/js/i18n/locales/` and `docs/system-design/`; server tests in
`test/guitar_ritual_web/`; browser tests in `e2e/tests/` + `e2e/support/`. No migration, no new
context, route, live session or dependency.

## Complexity Tracking

No Constitution Check violations; nothing to justify.

| Violation | Why Needed | Simpler Alternative Rejected Because |
|-----------|------------|-------------------------------------|
| — | — | — |

Recorded design choices beyond the minimum (not constitution violations): the board's renderer is
split into `plan/render.ts` (R-01) so the markup can be tested without a socket and `board.ts`
stays a controller; the stepper helpers move to a shared `stepper.ts` (R-09) instead of being
copied, so 014 and 015 share one stepping rule; the add-to line is filled by the client (R-12)
because the selected day exists only in the client model.
