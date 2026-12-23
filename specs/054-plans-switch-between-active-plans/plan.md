# Implementation Plan: Switch Between Active Plans and Choose Their Order

**Branch**: `feature/054-plans-switch-between-active-plans` | **Date**: 2026-12-23 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/054-plans-switch-between-active-plans/spec.md` (feature 109, GitHub issue #127)

## Summary

Two additions on top of 053 (up to three active plans):

1. A **plan switcher** in the Plan screen header: a `<nav>` of real links, one per active plan in
   plan order, the shown plan marked with `aria-current="page"` and a visible "Current" mark. Each
   link is a LiveView `navigate` to `/plan/:id`, so address, reload and Back work, and the existing
   leave guard (`assets/js/leave_guard.ts`) shows the unsaved-changes dialog before leaving.
2. A **saved order of the active plans**: Move up / Move down buttons on each active row of
   `/plans`, backed by a new idempotent `Plans.move_plan/4` that runs in the existing per-user
   ledger transaction. The order is stored as `plans.order_position` plus a
   `users.custom_plan_order` flag; until the first move, order stays by name. One effective-order
   function feeds every consumer: `/plans`, the default plan, the switcher, Practice groups,
   Progress target ties and the data export (`order_position`).

Assumptions recorded here (spec left them to the plan; no human available):

- Edge buttons (first row's Move up, last row's Move down) render with `aria-disabled="true"` and
  an "Already first/last" description instead of being removed, so focus can stay on the pressed
  control (US2-4 allows this; R-06). Rejected: removing them, which drops focus.
- The switcher is a row of links (one action to switch), not a menu button (R-05). Rejected: a
  menu popup (two actions, new component) and a navigating `<select>` (WCAG 3.2.2).
- A move at an edge or on a no-longer-active plan returns a "list changed" refusal that writes
  nothing (R-03).

## Technical Context

**Language/Version**: Elixir 1.20 / Erlang OTP 28, TypeScript (colocated LiveView hook); versions pinned in `mise.toml`, Node 24

**Primary Dependencies**: Phoenix + Phoenix LiveView, Ecto, Gettext; Oban unchanged (not touched); no new dependency

**Storage**: PostgreSQL 18 (Docker Compose service `db`); one migration adds `plans.order_position`, `users.custom_plan_order`, two check constraints and `'move'` to `plan_changes_action_valid`

**Testing**: ExUnit (context, property-style invariant test, LiveView tests), Playwright 1.65.2 targeted specs via `npm --prefix e2e run test:only`, `scripts/check.sh fast`

**Target Platform**: Single Phoenix node, evergreen desktop and mobile browsers, 320 to 1920 points wide

**Project Type**: Web application (Phoenix monolith with LiveView screens)

**Performance Goals**: a move answers in one round trip with one locked transaction touching at most 3 rows; Plan, Plans and Practice reads add no extra query beyond reading the user's flag with the plans

**Constraints**: WCAG 2.x AA, PT and EN catalogs, design system tokens only, idempotent writes, no live re-sort of an open Practice (Decision 5)

**Scale/Scope**: up to 1,000 users / 100 concurrent; at most 3 active plans per user; 3 screens touched (`/plan`, `/plans`, `/practice`), 1 migration, 3 new browser specs

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

- [x] **I. Practice never stalls**: Practice reads the order only on load; an open session is never re-sorted and its offline queue is untouched; the new link is a plain navigation (R-07).
- [x] **II. Server owns durable data**: the order is stored on the server under the owner's scope; every new function takes `%Scope{}` and filters by `user_id`; foreign ids answer `:gone` (contracts/plans-order.md).
- [x] **III. Timing and audio accuracy**: N/A — the feature touches no timer, metronome, tuner, recorder or video code path.
- [x] **IV. Privacy and untrusted content**: plan names in the switcher and announcements are rendered as escaped HEEx text; Repo calls keep `log: false`; the export only gains a position number of the user's own plans.
- [x] **V. Accessible and bilingual**: switcher is native links with `aria-current` and text mark; moves are buttons with accessible names, live-region announcement, focus kept by a hook, 44-point targets; all strings in `contracts/ui-text.md` exist in PT and EN.
- [x] **VI. Agnostic spec, simplest solution**: spec stays agnostic; technical choices live here; storage is two columns, no new table, no PubSub, no new dependency (R-01).
- [x] **VII. Autonomous development**: all work is automatable and traceable in spec/plan/tasks; the visual comparison at 1440/320 goes to "Pre-merge manual verification" in tasks.md.
- [x] **VIII. Design system conformance**: screens and sections named below; switcher reuses toggle chip (02 §2.1) with the selected-state rule (02 §2); Move buttons are secondary text buttons (02 §1.1) in the plan list row (03 §23); the Practice link is a text link (02 §6.5). The switcher composition and the move controls are recorded in `06-screens.md` (rows for `/plan` and `/plans`, section 8) in the same PR. Routes are unchanged, so registry rows stay; the existing audit covers `/plan` and `/plans`.
- [x] **Technology Stack**: Elixir/Phoenix context `Fretmonk.Plans`, PostgreSQL, LiveView CRUD screens, Gettext; no stack deviation.
- [x] **Repository language**: every artifact of this feature is in en-US; UI texts in PT live only in the catalog.
- [x] **Browser test rules**: only targeted `test:only` runs and `scripts/check.sh fast` are scheduled; new specs fall in the `plans` and `practice` projects by name; `check:groups -- --union` guards the 400-test limit; the full suite is left to CI.

### Screens touched (Principle VIII, workflow rule)

| Screen | Picture | Sections built from |
|---|---|---|
| Plan (`/plan`, `/plan/:id`) | `docs/system-design/screens/plan.png` | 02 §2 (selection rule), §2.1 (toggle chip), §7 (page header), §6.5; 03 §1 (plan week, unchanged); 04 patterns for focus and live regions |
| My plans (`/plans`) | `docs/system-design/screens/my-plans.png` | 03 §23 (plan list row), 02 §1.1 (secondary text button), §8 (notices), §11 (small marks) |
| Session (`/practice`) | `docs/system-design/screens/session.png` | 02 §6.5 (text link), 02 §7 (page header) |

**Post-design re-check (after Phase 1)**: all gates still pass. The design adds no route, no
dependency and no client-side state beyond a focus-restoring hook; no violation to justify.

## Project Structure

### Documentation (this feature)

```text
specs/054-plans-switch-between-active-plans/
├── plan.md              # This file
├── research.md          # Phase 0: R-01 … R-09
├── data-model.md        # Phase 1: columns, invariant, transitions
├── quickstart.md        # Phase 1: validation guide
├── contracts/
│   ├── plans-order.md   # Fretmonk.Plans move/ranks API and changed functions
│   ├── ui-plans-order.md# DOM ids and behaviour of switcher, moves, Practice link
│   └── ui-text.md       # catalog keys, PT and EN
└── tasks.md             # Phase 2 (/speckit-tasks, not created here)
```

### Source Code (repository root)

```text
lib/fretmonk/
├── plans.ex                     # move_plan/4, plan_ranks/1, custom_plan_order?/1; effective order in
│                                #   list_active_plans, default_plan, list_plans, list_plan_rows,
│                                #   active_day_blocks; activate/create/deactivate keep positions
├── plans/plan.ex                # field :order_position
├── accounts/user.ex             # field :custom_plan_order (not cast)
├── progress.ex                  # plan_targets tie-break by plan_ranks
└── data_export.ex               # "order_position" per plan

lib/fretmonk_web/
├── live/plan_live.ex            # switcher in the header (active plans list already loaded)
├── live/plans_live.ex           # move_plan event, Move up/down buttons, .KeepOrderFocus hook
├── live/practice_live.ex        # "Change plan order" link when 2+ plans active
└── components/plan_components.ex# switcher and move-control function components

priv/repo/migrations/            # <timestamp>_add_plan_order.exs
priv/gettext/                    # new keys in default.pot, en and pt_BR

test/fretmonk/plans_test.exs, test/fretmonk/plans/concurrency_test.exs, test/fretmonk/plans/migration_test.exs,
test/fretmonk/progress_test.exs, test/fretmonk/data_export_test.exs
test/fretmonk_web/live/{plan_live,plans_live,practice_live}_test.exs

e2e/tests/plan-switcher.spec.ts, e2e/tests/plans-order.spec.ts, e2e/tests/practice-plan-order.spec.ts

docs/system-design/06-screens.md # /plan and /plans rows + section 8 composition notes
```

**Structure Decision**: the existing Phoenix monolith layout. Domain logic stays in the
`Fretmonk.Plans` context (`lib/fretmonk/`), screens in `lib/fretmonk_web/live/` and
`lib/fretmonk_web/components/`, server tests in `test/fretmonk/` and `test/fretmonk_web/live/`,
browser specs in `e2e/tests/` (picked up by the `plans` and `practice` projects of
`e2e/playwright.config.ts`, no change to `e2e/groups.json`), and design-system records in
`docs/system-design/`. All these directories exist today.

## Phase 0 / Phase 1 outputs

- [research.md](./research.md): storage (R-01), single effective-order function (R-02), move
  concurrency and idempotency via `Plans.Ledger` (R-03), invariant upkeep on other writes (R-04),
  switcher shape (R-05), move controls and focus (R-06), Practice (R-07), Progress/export (R-08),
  browser test placement (R-09).
- [data-model.md](./data-model.md), [contracts/](./contracts/), [quickstart.md](./quickstart.md).

## Superseded 053 behaviour (implementation view)

`Plans.plan_order_key/1` stops being the plan-order rule for active plans; it remains the
name-order key (default order and inactive plans). Existing tests of 053 that assert name order
keep passing because users start with `custom_plan_order = false` (FR-017, SC-007).

## Complexity Tracking

No Constitution Check violations; nothing to justify.

| Violation | Why Needed | Simpler Alternative Rejected Because |
|-----------|------------|-------------------------------------|
| None | — | — |
