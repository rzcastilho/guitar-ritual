# Implementation Plan: Account tiers and one source for limits

**Branch**: `feature/057-account-tiers` | **Date**: 2026-12-27 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/057-account-tiers/spec.md` (feature 002 of the
`009-pro-groundwork` wave, `account-tiers`).

## Summary

Every account gets a stored tier (`free` | `pro`), and every account is `pro`. A new context module,
`Fretmonk.Entitlements`, becomes the one place that records both tiers' limits and capabilities and
the tier-independent safety limits, and answers "what may this account do?". Every existing
tier-dependent check (plans, active plans, clips, audio links, tablature variations, test-support
seeding, team-content validation) and the one device-side cut-off (tablature editor) stop carrying
their own numbers and read it; the active-plan message binds its number to the tier value. The data
export's account section gains `"tier": "pro"`. Pro equals today's values, so nobody sees any change
(FR-015, SC-008).

Technical approach (see [research.md](./research.md)):
- `users.tier` column, `NOT NULL DEFAULT 'pro'` + check constraint; `Ecto.Enum` field never cast
  and never in the sign-in upsert's replace list (R-04).
- `Fretmonk.Entitlements` as compile-time module data with `:unlimited` as an explicit value and a
  single `within?/2` comparison (R-02, R-03); unknown tier → Pro with a warning (R-05).
- Writes re-read the stored tier inside the transaction that counts; screens use the user loaded
  for the request/mount; nothing from the client is read (R-06).
- Changesets and decoders receive limits as arguments, no hidden defaults (R-07).
- The tablature editor gets `data-max-tablatures`; its message becomes a plural catalog entry
  whose text for 8 is word for word today's (R-08).
- A source-scanning ExUnit test guards against tier numbers reappearing elsewhere (R-11).

Assumptions recorded (headless session, no question asked):
- **Values live in code, not a table or config.** Rejected: a `tiers` table or `config/*.exs`
  (runtime edits are out of scope; config overrides break async tests). Changing a value is a one-line
  edit in `lib/fretmonk/entitlements.ex`.
- **Writes re-read the tier with one extra `SELECT`.** Rejected: trusting the LiveView's mount-time
  user for refusals (stale once 013 lets tiers change while a screen is open).
- **The tablature limit message becomes plural.** Its rendered text for 8 is identical; the singular
  form exists only so a future Free value of 1 reads correctly. Rejected: keeping the singular entry
  with `{count}` (would read "1 tablatures" under Free).
- **Free audio links = 0** as the spec records; `within?(0, 0)` refuses the first add when Free is
  applied in 013.

## Technical Context

**Language/Version**: Elixir 1.20.5 / Erlang OTP 28.5 (pinned in `mise.toml`); TypeScript on Node 24.23
(`mise.toml`) for the device-side tablature editor.

**Primary Dependencies**: Phoenix 1.8, Phoenix LiveView, Ecto/Postgrex, Gettext (server catalog),
the client text catalog (`assets/js/i18n/`); Oban unaffected; no new dependency.

**Storage**: PostgreSQL 18 (Docker Compose service `db`, localhost:5432, `pg_isready` healthcheck;
`docker compose up --wait`); one migration adding `users.tier`. psql via `docker compose exec db`.

**Testing**: ExUnit (contexts, LiveView tests with `Phoenix.LiveViewTest` + `LazyHTML`), Vitest
(`npm --prefix assets test`) for the tablature variations state, Playwright 1.65.2 targeted runs with
`npm --prefix e2e run test:only -- <pattern>`; final gate `scripts/check.sh fast`.

**Target Platform**: one Phoenix node on Linux + managed PostgreSQL (Fly deployment); evergreen
browsers on the device.

**Project Type**: web application (Phoenix monolith with LiveView screens and TypeScript hooks).

**Performance Goals**: entitlement reads are in-memory map lookups (< 1 µs); write paths add one
indexed primary-key `SELECT tier` inside an existing transaction; no practice-time path reads the tier
(FR-014).

**Constraints**: zero visible change (FR-015, SC-008); messages word for word in PT and EN (FR-010,
SC-003); no client-supplied value may influence a limit (FR-012); practice never stalls (Principle I).

**Scale/Scope**: up to 1,000 users / 100 concurrent (constitution target); ~15 source files touched
(inventory in research R-01), one migration, one new module, no new route or screen.

Google sign-in: touched only in that `Accounts.upsert_user/5` (called after the OpenID Connect popup
flow, callback `/auth/google/callback`, credentials from `GOOGLE_CLIENT_ID`/`GOOGLE_CLIENT_SECRET`)
must keep `tier` out of its replace list; the flow, its configurable provider endpoints and the local
fake provider used by tests are unchanged, and no production setting trusts the fake provider.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

Constitution 1.8.0. Result: **PASS** before Phase 0 and after Phase 1; no violation.

- [x] **I. Practice never stalls** — no practice-time path (timer, metronome, tuner, recorder, offline
  queue) reads the tier; safety limits used on the device stay device constants; an unreadable tier
  resolves to Pro, never to a refusal (R-05, FR-014).
- [x] **II. Durable data on the server, timing on the device** — the tier is stored with the account on
  the server and read from the stored row; the device receives the one value it needs with the
  screen (`data-max-tablatures`) and makes no round trip; ownership checks are unchanged.
- [x] **III. Timing and audio accuracy** — N/A: the feature changes no timing or audio code; the 2-minute
  take limit keeps its device constant (only a test compares it with the one place).
- [x] **IV. Privacy and untrusted content** — the export adds only the account's own tier name; no
  new personal data is collected, published or logged (the unknown-tier warning logs only the user id);
  no user text is involved.
- [x] **V. Accessible and bilingual** — no new interface text; the one catalog change
  (`tablature.variations.limit` → plural with `{count}`) is made in both pt-BR and en-US and renders
  today's text; no control, focus or contrast change.
- [x] **VI. Agnostic specs, technical decisions in the plan** — spec stays behavioral; all choices are
  here; simplest design: one module of data + one column, no table, cache or service (R-02).
- [x] **VII. Autonomous development** — built by the autonomous tool; every rule is testable from
  spec/plan/tasks (single-source guard test R-11, one-place value test R-12).
- [x] **VIII. Design system conformance** — no new or changed screen layout: the only markup change is
  a data attribute on the existing `#tablature-editor` element (exercise editor, picture
  `docs/system-design/screens/exercise-editor.png`, unchanged); no route added, so no registry or
  conformance-audit row is added; no new token or component.
- [x] **Technology Stack** — Elixir/Phoenix contexts (`Fretmonk.Entitlements`), PostgreSQL, LiveView
  screens, TypeScript hook, Gettext + client catalog; no deviation.
- [x] **Repository language** — all artifacts in en-US; UI strings stay in the PT/EN catalogs.
- [x] **Quality gates** — server domain logic gets ExUnit tests; the device change gets Vitest tests;
  browser checks are targeted `test:only` runs; the final gate is `scripts/check.sh fast`; the full
  browser suite is not scheduled (CI merge gate). New specs: none planned; if one is added it lands
  in an existing group's project per `e2e/groups.json` without pushing a group past ~400 tests.
- [x] **Manual verification placement** — the before/after comparison of screens (SC-008) is listed
  for `tasks.md` under "Pre-merge manual verification", not as a task.

## Project Structure

### Documentation (this feature)

```text
specs/057-account-tiers/
├── plan.md              # This file
├── research.md          # Phase 0: decisions R-01..R-12
├── data-model.md        # Phase 1: users.tier, entitlements table, safety limits
├── quickstart.md        # Phase 1: validation guide and automated checks
├── contracts/
│   ├── entitlements-api.md     # Fretmonk.Entitlements functions and callers
│   ├── export-account.md       # export account section gains "tier"
│   └── client-entitlements.md  # data-max-tablatures and the device cut-off
├── checklists/          # from specify/clarify
└── tasks.md             # Phase 2 (/speckit-tasks, not created here)
```

### Source Code (repository root)

```text
lib/fretmonk/
├── entitlements.ex                 # NEW: the one place (tiers, capabilities, safety limits)
├── accounts/user.ex                # + field :tier (never cast)
├── accounts.ex                     # upsert_user keeps :tier out of on_conflict replace
├── plans.ex                        # @max_plans/@max_active_plans/@max_blocks_per_day → Entitlements
├── gallery/plan_input.ex           # duplicate @max_blocks_per_day → Entitlements.safety
├── exercises.ex                    # pass account entitlements to Exercise.changeset/3
├── exercises/exercise.ex           # changeset/3 with limits; template_changeset uses team_content
├── exercises/tablature.ex          # decode_list_at/2; @max_variations removed; measures → safety
├── templates/material_input.ex     # @max_entries and texts → Entitlements.team_content
├── publications.ex                 # publish rate → Entitlements.safety
└── data_export.ex                  # account section + "tier"

lib/fretmonk_web/
├── live/plans_live.ex, live/plan_live.ex, live/gallery_plan_live.ex   # message count from tier
├── live/exercise_editor_live.ex    # @max_clips/@max_audio → Entitlements.for_scope
├── components/exercise_components.ex  # data-max-tablatures on #tablature-editor
└── controllers/test_support_controller.ex  # seeding reads Entitlements

priv/repo/migrations/<timestamp>_add_tier_to_users.exs   # NEW
priv/gettext/                         # unchanged keys/texts (counts already bound)

assets/js/
├── tablature/variations.ts         # MAX_TABLATURES removed; state.max
├── tablature/editor.ts             # read data-max-tablatures; tn() message
└── i18n/locales/{en-US,pt-BR}.json # tablature.variations.limit → plural {count}

test/fretmonk/
├── entitlements_test.exs                 # NEW: values, unknown→Pro, within?, safety, device constants
├── entitlements_single_source_test.exs   # NEW: no tier number outside the one place
├── accounts_test.exs, plans_test.exs, plans/, exercises_test.exs, exercises/,
│   templates_test.exs, templates/, data_export_test.exs   # extended
test/fretmonk_web/live/               # plans_live, plan_live, gallery_plan_live, exercise_editor_live tests
assets/test/                          # tablature variations Vitest
e2e/tests/                            # existing limit/export specs, run targeted (no new spec planned)
```

**Structure Decision**: the existing Phoenix monolith layout — domain contexts in `lib/fretmonk/`,
web layer in `lib/fretmonk_web/`, migrations in `priv/repo/migrations/`, device code in `assets/js/`,
tests in `test/`, `assets/test/` and `e2e/tests/`. The one new module, `lib/fretmonk/entitlements.ex`,
is a top-level context because it is read by Plans, Exercises, Templates, Publications and the web
layer and depends only on `Accounts`.

## Phase 0 / Phase 1 outputs

- [research.md](./research.md): limit inventory (R-01) and decisions R-02..R-12; no NEEDS
  CLARIFICATION remains.
- [data-model.md](./data-model.md), [contracts/](./contracts/), [quickstart.md](./quickstart.md).

Notes for `tasks`:
- One task per site in research R-01; existing tests that call `Plans.max_plans/0` /
  `Plans.max_active_plans/0` move to `Entitlements` reads in the same task as the site.
- Tamper tests (US 4): each tier-affecting action called with extra `tier`/`limit` params, and a
  preference/profile update and a returning sign-in that try to set `tier`; assert results and stored
  tier unchanged.
- Concurrency (edge case): keep the existing concurrent-activation test passing; the tier read happens
  inside `with_request/4`.
- Pre-merge manual verification (not a task): compare the plan list, plan page, gallery plan and
  exercise editor before/after at 1440 and 320 points for no visible change.

## Complexity Tracking

No constitution violation; nothing to justify.

| Violation | Why Needed | Simpler Alternative Rejected Because |
|-----------|------------|-------------------------------------|
| None | — | — |
