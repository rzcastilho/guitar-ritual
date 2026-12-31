# Implementation Plan: Free limits that never delete anything

**Branch**: `feature/068-free-tier-limits` | **Date**: 2026-12-31 | **Spec**: [spec.md](./spec.md)

**Note**: This plan is the output of the `/speckit-plan` command for feature 068 (wave 013, item 001,
free-tier-limits).

## Summary

Put the Free values that feature 057 recorded in `Fretmonk.Entitlements` into effect, without
deleting or altering anything: 30 own exercises, 3 plans with 1 active, 3 clips and 1 tablature per
exercise, 1 kept take per exercise on the device, 4 weeks of Progress. Every number is read from
`Entitlements`; no migration is added, and nothing runs at a change of tier.

Technical approach (details in [research.md](./research.md)):

- **Own exercises** are `source_key IS NULL` rows of the user (copied-plan exercises always carry
  `source_key`, R-02). `create_exercise/3` counts them under the user-row lock that the plan ledger
  already uses (R-03).
- **Per-exercise lists** follow one growth-only rule, `Entitlements.growth_allowed?/3`. A save may
  keep or shrink a list above the limit but never grow it past the limit, so extras stay editable,
  playable and removable (R-04).
- **Effective activation**: stored `plans.active` is read through the tier. On Free,
  `list_active_plans/1` keeps the first stored-active plan in practice order. The first
  activate/deactivate on Free stores what is seen; return to Pro restores the stored set (operator
  option B, R-05).
- **Editable set**: derived per request as the newest `limit` items by
  `updated_at DESC, inserted_at DESC, id DESC`. `updated_at` is already touched only by content
  edits, and a test pins that (R-06). Read-only is enforced inside the content writes of `Plans`,
  `Exercises` and `Templates` (R-07).
- **Kept takes**: `data-max-kept-takes` on the practice engine element, also stored in the 065 kept
  week. The recorder checks the IndexedDB list before starting (R-08).
- **Progress**: a history floor (current Monday minus 21 days). Older weeks render the limit notice
  and the server never queries them. Streak and tempo progress stay all-time (R-09).
- **Messages**: one `<.limit_notice>` component and the Gettext domain `limits`, in both locales,
  with plurals. No price (R-10).
- **Test seam**: `POST /__test__/tier` plus seeders (R-13).

Assumptions recorded (spec ambiguity resolved here, rejected alternative in parentheses):

- "Changed most recently" uses `updated_at` (a new `content_changed_at` column with a backfill).
- "Own exercise" is derived from `source_key` (a new `origin` column).
- Audio links follow the growth-only rule only so that kept audio never blocks a save. Free's audio
  rule itself is feature 002 (leaving `validate_length(max: 0)`, which would refuse every save of an
  exercise with audio on Free).
- The kept-takes check runs on the device only (a server count, impossible because takes never leave
  the device).

## Technical Context

**Language/Version**: Elixir 1.20 / Erlang OTP 28, versions pinned in `mise.toml`; TypeScript for
the practice engine and recorder (Node 24 from `mise.toml` for the build and Vitest).

**Primary Dependencies**: Phoenix and Phoenix LiveView (CRUD screens), Ecto/Postgrex, Gettext, Oban
(present, not used by this feature), the existing `Fretmonk.Entitlements` (057). No new dependency.

**Storage**: PostgreSQL 18 via Docker Compose (`compose.yaml`, service `db`, port 5432, `pg_isready`
healthcheck, `docker compose up --wait`; psql/pg_dump through `docker compose exec db`). No
migration ([data-model.md](./data-model.md)). Device: the existing IndexedDB `fretmonk-recordings`
and the 065 kept week.

**Testing**: ExUnit (contexts, LiveViews with `Phoenix.LiveViewTest` + LazyHTML), Vitest
(`npm --prefix assets test`) for the recorder rule, Playwright 1.65.2 (`@playwright/test` pinned to
the image's version) with targeted `test:only` runs ([quickstart.md](./quickstart.md)).

**Target Platform**: one Phoenix node on Linux; evergreen desktop and mobile browsers (320–1920
points).

**Project Type**: web application (Phoenix monolith with a LiveView-mounted TypeScript client).

**Performance Goals**: the editable set and the effective active plans are derived in one indexed
query each per mount or write, and render as fast as today (tens of items per account, spec
assumption). A refused write takes no longer than an accepted one.

**Constraints**: no tier value outside `Entitlements` (FR-004, extended single-source test); the
server enforces every limit on every write (FR-022); nothing is deleted or rewritten at a tier change
(FR-009, FR-013); practice is never refused and a session in progress is unaffected (FR-017,
Principle I); offline uses the last server-given value (R-08).

**Scale/Scope**: one node, up to 1,000 users and 100 concurrent (constitution VI). No new route.
Screens touched: exercise list, exercise editor, my plans, plan, gallery plan/publication, practice
session (recorder), progress.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

Checked against constitution 1.9.0. Result before Phase 0: **pass**. After Phase 1: **pass** (see the
re-check note at the end of this section).

- [x] **I. Practice never stalls**: practice facts, tempo log, block completion and sessions are
  never refused, on read-only items included (FR-010). The device reads the kept-takes limit once at
  mount and a started take is always kept, so a tier change mid-session changes nothing (FR-017,
  R-08). Offline starts use the value saved in the kept week. Refusals say what happened and what to
  do.
- [x] **II. Durable data on the server, timing on the device**: every limit except kept takes is
  enforced in the contexts, inside the transaction, with the tier from `users.tier`. Takes are
  counted on the device because they exist only there (PR-4). No round trip per practice event.
- [x] **III. Timing and audio accuracy**: N/A for the measured limits. The recorder only gains a
  check before `start()`; the metronome, timer, tuner and clip timing code paths are untouched, so
  no Principle III limit can change.
- [x] **IV. Privacy and untrusted content**: no new data is collected or exposed. Takes stay on the
  device and only their count is read locally. Export stays complete and tier-independent (FR-018).
  Limit notices interpolate only numbers.
- [x] **V. Accessible and bilingual**: every new text is in the Gettext domain `limits` (en,
  pt_BR) and the client catalog, with plurals. The notice uses `role="alert"`, receives focus, and
  carries an icon and text, so meaning never depends on color alone. Read-only is a text Tag.
  Disabled controls keep a visible reason. Checked by LiveView tests and the conformance audit.
- [x] **VI. Agnostic specs, decisions in the plan**: the spec stays behavioral and every technical
  choice is here and in research.md. This is the simplest design: no migration, no new service, no
  new dependency, and derived sets instead of stored flags.
- [x] **VII. Autonomous development**: every scenario can be automated with the tier test seam
  (R-13), the IndexedDB seam and seeded history. Only the picture comparison goes to "Pre-merge
  manual verification".
- [x] **VIII. Design system conformance**: no new route, so no new registry row. The notice is the
  documented Neutral notice and the marking is the documented Tag (`02-components.md` §8). The
  "Limit" use is recorded in §8 in the same PR. Touched rows in `06-screens.md` §2 get their
  deviation note. Tokens only. Counts go through the existing formatters. See the table below.
- [x] **IX. Free practice, fair Pro**: this feature applies Principle IX directly. Values come only
  from `Entitlements`, and the server enforces on every write. Moving to Free deletes and alters
  nothing (derived read-only set, activation read through the tier). Copied plans arrive whole and
  stay fully practicable. Export and deletion do not depend on the tier. Every account stays on Pro,
  so nothing is visible to the public (FR-019, PR-6).
- [x] **Technology Stack**: Elixir/Phoenix contexts (`Exercises`, `Plans`, `Progress`,
  `Templates`), PostgreSQL, LiveView for CRUD screens, TypeScript recorder in the `PracticeEngine`
  hook, MediaRecorder + IndexedDB unchanged, Gettext plus the client catalog. Nothing outside the
  table.
- [x] **Repository language**: plan, research, data model, contracts and quickstart are in en-US.
  UI texts exist only in the PT and EN catalogs.
- [x] **Workflow gates**: the final gate is `scripts/check.sh fast` plus `test:only` runs of the new
  and affected specs. The full suite is not scheduled. The new spec names match existing projects
  (`plans-*`, `progress*`, `exercises-*`, `practice-*`), so `e2e/groups.json` is unchanged and
  `check:groups -- --union` verifies the 400-test bound (R-14). No new route, so there is no registry
  or audit route task, but tasks.md must extend the conformance audit with the read-only and limit
  states of the touched screens.

Re-check after Phase 1: the contracts add one public Entitlements function with no number, one
component, one Gettext domain, one test-only endpoint and one data attribute. No gate changes.
**Pass.**

### Screens touched (Workflow rule: picture + sections per screen)

| Screen / state | Route | Picture | Builds from |
|---|---|---|---|
| Exercise list: read-only Tag | `/exercises` | `exercise-list.png` | `02-components.md` §8 (Tag), §5 (card); `04-patterns.md` feedback |
| Exercise editor: limit notice on Save, read-only state, add clip/tablature at the limit | `/exercises/new`, `/exercises/:id` | `exercise-editor.png` | `02-components.md` §1.4 (disabled with reason), §3, §8 (Neutral notice, "Limit" use); `03-domain-components.md` §29 (material and tools); `04-patterns.md` forms/validation |
| My plans: plan/active limit notices, read-only Tag, effective active mark | `/plans` | `my-plans.png` | `02-components.md` §8, §5; `04-patterns.md` feedback |
| Plan: read-only state | `/plan`, `/plan/:id` | `plan.png` | `02-components.md` §8, §7 (page header) |
| Gallery copy refused for the plan limit | `/gallery/plans/:key`, `/gallery/publications/:id` | `published-plan.png` | `02-components.md` §8 |
| Practice session: kept-takes notice before recording | `/practice` | `session.png` | `02-components.md` §8; `03-domain-components.md` §27 (session tools row) |
| Progress: older week beyond the limit | `/progress?week=` | `progress.png` | `02-components.md` §8, §10 (stat, absent); `04-patterns.md` empty/limited states |

### Pre-merge manual verification

- Compare each touched screen state above with its picture at 1440 points and check it at 320
  points, in both themes.

## Project Structure

### Documentation (this feature)

```text
specs/068-free-tier-limits/
├── plan.md              # This file
├── research.md          # Phase 0: R-01 … R-15
├── data-model.md        # Phase 1: derived entities, no migration
├── quickstart.md        # Phase 1: validation walk and automated checks
├── contracts/
│   ├── contexts.md               # server context API changes
│   ├── ui-limits.md              # limit notice, texts, screens
│   └── device-and-test-support.md # data-max-kept-takes, /__test__/tier and seeders
├── checklists/          # from specify/clarify
└── tasks.md             # Phase 2 (/speckit-tasks, not created here)
```

### Source Code (repository root)

```text
lib/fretmonk/
├── entitlements.ex                 # + growth_allowed?/3 (no new number)
├── exercises.ex                    # own-exercise count under user lock, editable set, read-only refusal
├── exercises/exercise.ex           # growth-only rule for clips, audio, tablatures
├── plans.ex                        # effective active plans, editable set, read-only refusal in content ops
├── plans/ledger.ex                 # (reused: user-row lock)
├── templates.ex                    # read-only check on own-version refresh
├── progress.ex                     # history_floor/2, normalize_week/4
└── data_export.ex                  # unchanged behavior; test pins stored values

lib/fretmonk_web/
├── components/limit_components.ex  # new: <.limit_notice>, read-only Tag
├── components/exercise_components.ex, plan_components.ex, progress_components.ex
├── live/exercise_editor_live.ex, exercises_live.ex, plans_live.ex, plan_live.ex,
│   gallery_plan_live.ex, practice_live.ex, progress_live.ex
├── controllers/test_support_controller.ex  # /__test__/tier and seeders
└── router.ex                       # test-only routes under the existing /__test__ scope

priv/gettext/{en,pt_BR}/LC_MESSAGES/limits.po (+ limits.pot)

assets/js/
├── practice/recorder.ts, recorder_store.ts, kept_week.ts   # kept-takes check
└── i18n/locales/{en-US,pt-BR}.json                         # recorder limit texts

docs/system-design/02-components.md, 06-screens.md          # "Limit" notice use, row notes

test/fretmonk/, test/fretmonk_web/live/, test/fretmonk_web/components/
assets/js/practice/*.test.ts
e2e/tests/{exercises-free-limits,plans-free-limits,plans-free-read-only,
           progress-free-history,practice-free-takes}.spec.ts
```

**Structure Decision**: the existing Phoenix monolith. Server rules go in the existing contexts under
`lib/fretmonk/` (`exercises.ex`, `plans.ex`, `progress.ex`, `templates.ex`, `entitlements.ex`). UI goes
in `lib/fretmonk_web/live/` and `lib/fretmonk_web/components/`, with one new component module. Device
changes go in `assets/js/practice/`. Texts go in `priv/gettext/` and `assets/js/i18n/locales/`. Tests
go in `test/fretmonk/`, `test/fretmonk_web/` and `e2e/tests/`. All of these directories exist today. No
new project, app or directory is introduced.

## Complexity Tracking

No constitution violation. Recorded decisions with the rejected alternatives:

| Decision | Why Needed | Simpler / Other Alternative Rejected Because |
|---|---|---|
| Effective activation read through the tier, written only on the user's first activate/deactivate on Free | operator answer (option B, FR-013); no tier-change hook | writing inactive at the move (A) or write-and-restore (C) need a hook that 003–005 must call |
| Growth-only list rule instead of `validate_length(max:)` | a Free exercise above the limit must still save and shrink (FR-014) | keeping `validate_length` would refuse every save of an exercise with extras |
| User-row lock in `create_exercise/3` | concurrent 30th exercise (FR-021) | the optimistic lock on exercises guards updates, not counts |
