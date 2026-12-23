# Implementation Plan: Allow More Than One Active Plan

**Branch**: `feature/053-allow-more-than-one-active` | **Date**: 2026-12-23 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/053-allow-more-than-one-active/spec.md` (feature 108,
GitHub issue #124).

## Summary

Let a user keep up to 3 plans active at once and practice them as one combined daily session,
grouped by plan name. Technically:

- **Activation**: the partial unique index `plans_user_id_active_index` (one active plan per user)
  becomes a plain partial index. The limit of 3 is enforced in `Plans.activate_plan/3` inside the
  existing `Plans.Ledger` transaction, which already locks the user row, so concurrent tabs cannot
  exceed it (R-01). A new ledger action `deactivate` (R-02). A refused activation rolls back and is
  not recorded.
- **Practice**: `Plans.active_day_blocks/2` returns the day's blocks of every active plan, grouped
  in plan order (`NameKey` order, R-03). The load reply gains `plans` and a per-block `plan_id`; the
  reply's `plan_id` is the single contributing plan or `null` (R-04). Block identity stays the
  `plan_blocks` UUID, already unique across plans.
- **Saved progress**: the day-state upsert merges per block (`stored || sent`, jsonb), so a plan
  deactivated mid-day keeps its progress and gets it back on reactivation. The device's restore
  overlays the newer snapshot on the older instead of picking one (R-05).
- **Limits**: 90 blocks per snapshot and per completed session, 10,800 minutes, in `Fact` and in
  the SQL checks (R-06).
- **History**: one entry per session, linked to a plan only when every block came from it (R-07).
- **Progress**: targets span all active plans, ties by plan order (R-08).
- **Text**: header, delete note and copy dialog become count-aware in PT and EN (R-09, R-10,
  [contracts/ui-text.md](./contracts/ui-text.md)).

**Assumptions recorded here** (spec left them to the plan):

- The Plans row control is an "Activate"/"Deactivate" button with the plan name in its accessible
  name, the state given by the text tag "Active" and announced on change. Rejected: a toggle chip
  with `aria-pressed` (R-09).
- With one contributing plan the Practice list shows no group heading, so single-plan users see no
  change (SC-007). Block numbers run across the whole session (R-11).
- The device names the plan of each fact; the server only checks ownership, as today. Rejected:
  deriving the link from block ids on the server, which breaks when blocks are deleted mid-session
  (R-07).
- The issue text contained no instruction-like content (spec Assumptions); nothing was ignored at
  plan time either.

## Technical Context

**Language/Version**: Elixir 1.20 / Erlang OTP 28; TypeScript (practice engine hook); Node 24 for
assets and Playwright. All pinned in `mise.toml`.

**Primary Dependencies**: Phoenix and Phoenix LiveView (pinned in `mix.lock`), Ecto/Postgrex,
Gettext, Oban (existing day-state and ledger prune workers; no new job), Vitest, Playwright 1.65.2
(`@playwright/test` pinned to the image's version). No new dependency.

**Storage**: PostgreSQL 18 as the Docker Compose service `db` (`compose.yaml`, port 5432, `pg_isready`
healthcheck). One migration changes an index and three check constraints
([data-model.md](./data-model.md)). The device keeps its IndexedDB database, version 1, unchanged.

**Testing**: ExUnit (context, migration, LiveView, controller), Vitest (`assets/test/`), Playwright
(`e2e/tests/`, targeted runs with `npm --prefix e2e run test:only -- <pattern>`; the full browser suite is left to CI,
the final local gate is `scripts/check.sh fast`), `mix precommit`.

**Target Platform**: one Phoenix node plus PostgreSQL; evergreen browsers from 320 to 1920 points
wide.

**Project Type**: web application (Phoenix monolith with LiveView screens and a TypeScript practice
engine).

**Performance Goals**: no new targets. Building the combined session is one query over at most
3 plans × 30 blocks. The 3 × 30 session (90 blocks) must load, save and complete within the existing
practice performance specs (`practice-performance.spec.ts`).

**Constraints**:

- Principle I: offline practice and the queue keep working for combined sessions.
- Principle II: ownership is checked on every call.
- Concurrency: no more than 3 active plans under parallel requests.
- Single-plan users see no change.
- Google sign-in is not touched.

**Scale/Scope**:

- Up to 1,000 users, 100 concurrent; 3 active plans per user; ≤ 90 blocks per session.
- 4 screens change: `/plans`, `/plan`, `/practice`, and the gallery/community published plan's copy
  dialog. No new route.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

- [x] **I. Practice never stalls**:
  - The combined session loads once, then runs on the device as today.
  - Facts keep the same outbox, idempotency (`session_id`, ledger) and resend path.
  - Per-block merge means no save loses progress.
  - The 90-block limit is raised everywhere it is checked, so a 3 × 30 day cannot be rejected
    mid-practice.
- [x] **II. Server owns durable data; timing on the device**:
  - Activation state, day state and history stay on the server.
  - The timer, metronome and the other tools are untouched.
  - `activate_plan`/`deactivate_plan` are owner-scoped (`:gone` otherwise).
  - Facts' `plan_id` stays ownership-checked (`own_plan_id/2`).
- [x] **III. Timing and audio accuracy**: N/A. No change to the metronome, timer, tuner, recorder or
  video code paths. Grouping only changes the block list markup; `practice-metronome-timing`
  (group `quiet`) still guards it in the final suite.
- [x] **IV. Privacy and untrusted content**:
  - No new data leaves the device.
  - Plan names in group headings and texts are rendered as plain text: HEEx escaping on the server,
    `textContent` in the TS renderer.
  - The export adds no field.
  - Publications are unaffected.
- [x] **V. Accessible and bilingual**:
  - Every new or changed string is in PT and EN catalogs, with `ngettext` for counts
    ([ui-text](./contracts/ui-text.md)).
  - Activation buttons have named accessible labels; state is shown as text ("Active" tag, header
    state) and announced through the status region (R-09).
  - Group sections are labelled; targets stay ≥ 44 points; layout holds from 320 to 1920.
- [x] **VI. Agnostic spec, decisions in plan, simplest solution**:
  - spec.md stays technology-free; all technical choices are here and in research.md.
  - The simplest mechanisms were chosen: the existing user-row lock instead of a trigger or slot
    column (R-01), and a jsonb merge instead of per-plan day-state rows (R-05).
- [x] **VII. Autonomous development**: this plan is produced by the autonomous tool. All checks are
  automatable (ExUnit, Vitest, Playwright). Visual comparison at 1440/320 goes to "Pre-merge manual
  verification" in tasks.md.
- [x] **VIII. Design system conformance**: per touched screen, picture and sections (all existing
  registry rows; no new route, so no new registry row or audit route):
  - **My plans** `/plans`: `docs/system-design/screens/my-plans.png`; 03 §23 (plan list row: accent
    border and "Active" tag on every active row, "Activate"/"Deactivate" replace "Make active");
    02 §1 (buttons), §8 (notices); 04 §4.4–4.5 (announcements, not by color).
  - **Plan** `/plan`, `/plan/:id`: `docs/system-design/screens/plan.png`; 03 §1; 02 §1, §7 (page
    header), §11 (small marks for the state text).
  - **Practice session** `/practice`: `docs/system-design/screens/session.png`; 03 §5 (session block
    list, gains plan group headings); 04 §4.3 (semantics).
  - **Published plan** (copy dialog) `/gallery/plans/:key`, `/gallery/publications/:id`:
    `docs/system-design/screens/published-plan.png`; 02 §12 (dialog); 03 §21.
  - Doc updates in the same PR: 03 §23 (multiple active rows; Activate/Deactivate) and §5 (groups),
    plus the deviations of `06-screens.md` rows for My plans and Practice session.
  - Styles use `--fm-*` tokens only; no new component variant. The group heading uses the existing
    heading and type tokens.
- [x] **Technology Stack**: Elixir/Phoenix context changes in `Fretmonk.Plans`, `Fretmonk.Practice`
  and `Fretmonk.Progress`; PostgreSQL; LiveView CRUD screens; TS engine hook with
  `phx-update="ignore"`; IndexedDB queue; Gettext plus the client catalog. No deviation.
- [x] **Repository language**: all artifacts are in en-US; PT strings live only in catalogs.
- [x] **Browser test rules**:
  - quickstart lists only `test:only` targeted runs, plus one final `scripts/check.sh fast`; the full browser suite is left to CI (operator decision).
  - New specs land in groups `plans` (~143 tests) and `practice` (well under 400), so no group
    exceeds ~400 tests or ~8 minutes and `e2e/groups.json` is unchanged (R-14).
- [x] **Tests for domain logic**: ExUnit covers activation, the limit under concurrency,
  idempotency, the merge, the limits, the plan link and Progress. Vitest covers grouping, restore
  overlay and the plan id on facts. FR-027 scenarios (concurrency limit, deactivate/reactivate,
  3 × 30) each get an ExUnit and a Playwright test.

**Post-design re-check (after Phase 1)**: all gates still pass. The design adds:

- no new table, route, dependency or background job;
- one migration and two new context functions (`deactivate_plan/3`, `list_active_plans/1`);
- one new reply field (`plans`).

Complexity Tracking stays empty.

## Project Structure

### Documentation (this feature)

```text
specs/053-allow-more-than-one-active/
├── plan.md              # This file
├── research.md          # Phase 0: decisions R-01..R-14
├── data-model.md        # Phase 1: migration, entities, transitions
├── quickstart.md        # Phase 1: run and validation guide
├── contracts/
│   ├── plans-activation.md   # context API, LiveView events, DOM ids
│   ├── practice-protocol.md  # load reply and facts delta
│   └── ui-text.md            # catalog msgids PT/EN
├── checklists/          # from specify/clarify
└── tasks.md             # Phase 2 (/speckit-tasks; not created here)
```

### Source Code (repository root)

```text
priv/repo/migrations/
└── <ts>_allow_multiple_active_plans.exs        # new: index, action list, session checks

lib/fretmonk/
├── plans.ex                                    # activate (limit 3), deactivate_plan, list_active_plans,
│                                               # active_day_blocks, day_counts, default_plan, delete
├── plans/plan.ex                               # moduledoc only
├── practice.ex                                 # open/open_day combined; upsert_state jsonb merge
├── practice/fact.ex                            # @max_state_blocks 90, @max_session_blocks 90
├── progress.ex                                 # plan_targets across active plans
└── data_export.ex                              # unchanged code; covered by tests

lib/fretmonk_web/
├── live/plans_live.ex                          # activate/deactivate events, limit notice, delete notes
├── live/plan_live.ex                           # default plan, header state, practice-today text
├── live/practice_live.ex                       # reply shape (plans, per-block plan_id)
├── live/gallery_plan_live.ex                   # activate_copy limit handling
├── components/plan_components.ex               # header state + activate/deactivate + practice-today
├── components/gallery_components.ex            # copy dialog text/button
└── controllers/test_support_controller.ex      # seed: no auto-deactivation, refuse 4th active

assets/js/practice/
├── engine.ts                                   # reply types, restore overlay, summary-mark key
├── session.ts                                  # Session.plans, PracticeBlock.planId, completion plan_id
├── render.ts                                   # grouped block list (2+ plans)
└── variation_memory.ts                         # key by block plan
assets/js/i18n/locales/{en-US,pt-BR}.json       # practice.group_label

priv/gettext/{default.pot, en/LC_MESSAGES/default.po, pt_BR/LC_MESSAGES/default.po}

docs/system-design/{03-domain-components.md, 06-screens.md}

test/fretmonk/{plans_test.exs, plans/concurrency_test.exs, plans/management_test.exs,
               plans/migration_test.exs, practice_test.exs, practice/constraints_test.exs,
               progress_test.exs, data_export_test.exs}
test/fretmonk_web/live/{plans_live,plan_live,practice_live,gallery_plan_live}_test.exs
test/fretmonk_web/controllers/practice_fact_controller_test.exs
test/support/{plans,practice}_fixtures.ex
assets/test/{practice_engine,practice_session}.test.ts
e2e/tests/plans-multi-active.spec.ts            # new (group plans)
e2e/tests/practice-multi-plan.spec.ts           # new (group practice)
e2e/tests/{plans-two-tabs,plan-today,plans-delete,practice-plan-change,
           gallery-copy-flow,gallery-community-copy,data-export}.spec.ts   # updated expectations
```

**Structure Decision**: this is the existing Phoenix monolith. The changes are:

- domain logic in the `lib/fretmonk/` contexts (`Plans`, `Practice`, `Progress`);
- screens in `lib/fretmonk_web/live/` and `lib/fretmonk_web/components/`;
- the practice engine in `assets/js/practice/`;
- one migration in `priv/repo/migrations/`;
- tests in `test/`, `assets/test/` and `e2e/tests/`.

No new top-level directory, context or route.

## Complexity Tracking

No constitution violations. The table is empty on purpose.

| Violation | Why Needed | Simpler Alternative Rejected Because |
|-----------|------------|-------------------------------------|
| None | — | — |
