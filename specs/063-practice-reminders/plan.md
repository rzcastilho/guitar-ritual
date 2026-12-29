# Implementation Plan: Practice reminders

**Branch**: `feature/063-practice-reminders` | **Date**: 2026-12-28 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/063-practice-reminders/spec.md` (breakdown
`011-practice-habit/002-practice-reminders.md`, feature 002 of wave 011).

## Summary

Opt-in daily practice reminder by email. A signed-in guitarist opens **Reminders** from the account
menu, turns reminders on, picks a time (15-minute steps, 19:00 preselected) and saves; the device's
zone is saved with the setting and never changes silently. On each day whose weekday has blocks in any
active plan, and whose blocks are not all completed in the server's day state, one email is handed to
the sending service between the chosen time and 10 minutes after it, in the account's language, naming
the plans, the total blocks and minutes, with one button to today's practice and a one-step turn-off
link (plus the mail program's one-click unsubscribe). Retries never duplicate; a reminder later than
2 hours is dropped; three consecutive permanent rejections stop reminders and the screen says why.

Technical approach (research.md):

- **Sending** (R-01, R-02): Swoosh (new dependency) with the Postmark adapter over Swoosh's Req API
  client, credentials from runtime environment variables; a project fake adapter
  (`Fretmonk.Reminders.FakeMailbox`) with fault seams in dev and e2e, `Swoosh.Adapters.Test` in ExUnit,
  and a `NotConfigured` adapter in production without credentials (never the fake).
- **Zones** (R-03, R-05): `tz` (new dependency) as the Elixir time zone database; a pure
  `Fretmonk.Reminders.Schedule` computes the due instant with the gap/ambiguous rule of FR-012.
- **Scheduling** (R-04, R-06, R-07): an Oban cron dispatcher every minute enqueues one `Deliver` job per
  account and local date when due; the job re-reads everything at sending time. A `reminder_days` row
  with a unique `(user_id, date)` index makes "one per day" hold across retries, time changes and zone
  changes; `armed_at` on the settings stops a just-saved setting from sending for a time already past.
- **Eligibility** (R-08): a narrow `Plans.reminder_day_blocks/2` (blocks of active plans for the
  weekday, plan order) plus the `practice_day_states` row of `(user, date, weekday)`; completed means
  `completed: true` per block.
- **Rejections** (R-09): synchronous Postmark errors 406/300 and a basic-auth bounce/delivery webhook
  `POST /webhooks/email/postmark` drive a consecutive-rejection counter; delivery resets it.
- **Turn-off** (R-10): a 32-byte random token per settings row, never rotated; `GET /reminders/off/:token`
  turns off on open and renders a confirmation or a neutral page; `POST` is the RFC 8058 one-click.
- **UI** (R-12): `FretmonkWeb.RemindersLive` at `/account/reminders` in the `:frame` live session; the
  device zone comes from the existing `time_zone` connect param; the account menu gains a link before
  "Export my data".
- **Privacy** (R-13): two new tables cascade from `users`; export gains `account.reminders`; no tier
  check and no measurement event.

Assumptions recorded (no human could answer in this headless session):

- **Sending service = Postmark** (constitution asks this plan to choose). Rejected: Amazon SES (SNS
  bounce plumbing), SMTP (no structured bounces). The adapter is one config line if the operator picks
  another Swoosh-supported service; R-09's webhook mapping would then be redone.
- **"Accepted message" (FR-033) = the service's delivery report**, not API acceptance, because hard
  bounces arrive after acceptance. Rejected: resetting on API acceptance (the count could never reach 3).
- **Crash window**: at most one email per day wins over delivery (FR-016, SC-003). `Day.handover_at` is
  committed just before the hand-over and cleared only when the call returns a temporary error; a retry
  that finds it still set (the node crashed mid-call, outcome unknown) records the day `dropped` and
  sends nothing. Rejected: re-sending on retry (may send a second email, FR-016); marking `sent` before
  the call (loses the reminder on a returned temporary error, FR-023).
- **Token stored in clear**: its only power is turning reminders off and it must be embedded in each
  email. Rejected: hashed (email cannot be built), `Phoenix.Token` (breaks on secret rotation).

## Technical Context

**Language/Version**: Elixir 1.20 / Erlang OTP 28 (pinned in `mise.toml`); TypeScript for the client
(no new client module needed; the zone already travels in LiveView connect params); Node 24 for the
e2e tooling.

**Primary Dependencies**: Phoenix 1.8, Phoenix LiveView, Ecto/Postgrex, Oban 2.20 (existing), Req
(existing), Gettext (existing); new: `swoosh ~> 1.19` (Postmark adapter, Req API client) and
`tz ~> 0.28` (time zone database).

**Storage**: PostgreSQL 18 (Docker Compose service `db`); new tables `reminder_settings` and
`reminder_days` (data-model.md), both `on_delete: :delete_all` from `users`.

**Testing**: ExUnit (`Swoosh.TestAssertions`, `Oban.Testing` with `testing: :manual`, fixed
`Fretmonk.Clock`), LiveViewTest + LazyHTML, Playwright 1.65.2 specs in the `account` project/group
run with `npm --prefix e2e run test:only -- <pattern>`; final gate `scripts/check.sh fast`.

**Target Platform**: one Linux application node (Fly.io) + managed PostgreSQL; evergreen browsers
from 320 to 1920 points wide; email clients for the message.

**Project Type**: web application (Phoenix monolith: `lib/fretmonk` contexts + `lib/fretmonk_web`).

**Performance Goals**: hand-over within 10 minutes of the chosen time for 95% of reminders (SC-002;
the dispatcher runs every minute); turn-off link answers in under 2 seconds (SC-004; one indexed
lookup and one update).

**Constraints**: at most one email per account and local date (unique index); drop past 2 hours;
practice never affected by email failure (separate Oban queue `reminders`, no call from practice code
paths); no tracking, no account data on the turn-off pages; bilingual catalog strings only.

**Scale/Scope**: ≤ 1,000 accounts, ≤ 1,000 emails a day, ≤ 100 concurrent users; 2 tables, 1 context,
3 workers, 2 new screens (Reminders, turn-off page with two states), 1 webhook, ~20 browser tests.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

Initial check and post-design re-check (after data-model.md and contracts/) give the same result: no
violation.

- [x] **I. Practice never stalls** — sending runs only in the `reminders` Oban queue; no practice code
  path calls the context; a down service only delays or drops the email (FR-039, SC-009). The Reminders
  screen shows the offline notice and keeps the last state (FR-008).
- [x] **II. Server as source of truth, timing on the device** — settings and day records live on the
  server; eligibility reads the server's day state; every function takes the user id from the `Scope`
  or from the settings row it owns; the turn-off token reaches only its own row. No timing-critical
  code is touched.
- [x] **III. Timing and audio accuracy** — N/A: no metronome, timer, tuner, recorder or video code
  changes; the 10-minute email window is not a Principle III limit and is tested in ExUnit with a fixed
  clock.
- [x] **IV. Privacy and untrusted content** — opt-in (no row = off), stop link and one-click in every
  message; stored data limited to the setting, zone, stopped state/count and handled days (pruned at 30
  days); email only to the account's address; plan names escaped and truncated; turn-off pages show no
  account data and never sign in; no tracking pixels or link tracking; no usage measurement.
- [x] **V. Accessible and bilingual** — both screens: one `h1`, labelled controls, Off / On segmented
  control with `aria-pressed` state, status region announcing results, 44-point targets, 320–1920 layout spec; every string in
  Gettext with plurals (`ngettext`) for blocks/minutes; email in the account's language at sending.
- [x] **VI. Agnostic specs, technical decisions in the plan** — spec.md names no vendor; Postmark,
  Swoosh, `tz` and Oban live only here. Simplest design for one node: one per-minute scan, no external
  scheduler, no extra service.
- [x] **VII. Autonomous development** — artifacts produced headlessly; assumptions recorded in Summary
  and research.md; nothing requires a human during implementation (real-service checks go to
  "Pre-merge manual verification").
- [x] **VIII. Design system conformance** — screens below name their sources; both new routes get
  registry rows in `06-screens.md` section 2 and are added to the runtime conformance audit; the
  Off / On setting reuses the documented segmented control (02 §2.3); the time select is drawn as the
  text field (02 §3) and documented there as its select variant before merge if 02 lacks one; the email's inline styles take values from `tokens.json` and are recorded as an email
  deviation in `06-screens.md`.
- [x] **IX. Free practice, fair Pro** — reminders are the same for every tier; no `Entitlements` call,
  limit, price or upgrade prompt in the screen or email; a tier change does not touch the settings
  (FR-036, US6-6).
- [x] **Technology Stack** — Elixir/Phoenix context `Fretmonk.Reminders`; PostgreSQL; LiveView for the
  account-menu screen; Oban for jobs with retry; Swoosh sent from Oban jobs as the Email row requires,
  with the service chosen here (Postmark) and its credentials as deployment secrets; Req as HTTP client;
  Gettext for languages. New libraries `swoosh` and `tz` are pinned in `mix.lock`.
- [x] **Repository language** — every artifact in en-US; Portuguese only in `priv/gettext/pt_BR` and
  `docs/system-design/strings.pt-BR.json`.
- [x] **Browser test rules** — new specs are `account-reminders*.spec.ts` in the existing `account`
  project/group (well under 400 tests); quickstart lists only `test:only` runs and
  `scripts/check.sh fast` as the final row; no full-suite run scheduled.
- [x] **Screen registry / conformance tasks** — tasks.md must include adding `/account/reminders` and
  `/reminders/off/:token` to the registry and to `gallery-conformance-audit.spec.ts`.

### Screens touched (pictures and design-system sections)

| Screen | Picture | Builds from |
|---|---|---|
| Reminders (`/account/reminders`, new) | none — composition recorded in `06-screens.md` section 8, modelled on "Export my data" | `02-components.md` §1.1 (primary and secondary buttons), §2.3 (segmented control Off / On), §3 (text field, for the time select), §5 (card), §6.4 (back link), §7 (page header), §8 (notices); `04-patterns.md` §1 (layout), §3.1 (saving), §3.2 (offline), §4 (accessibility), §5.3 (formats) |
| Reminders off (`/reminders/off/:token`, new; states confirmed and link no longer valid) | none — system page layout, recorded in `06-screens.md` section 8 | `03-domain-components.md` §26 (tool and system states, system page layout); `02-components.md` §6.5 (text link), §8 (notices); `04-patterns.md` §1, §4 |
| Account menu panel (changed: one link) | none (top-bar menu, `contracts/ui-shell.md` of the shell feature) | `02-components.md` §6.3 (account menu), §1.1 outline button as used by "Export my data" |
| Reminder email (new, not a page) | none — recorded as an "Email" entry in `06-screens.md` section 8 with its token-derived inline styles | `01-foundations.md` colours/type, `05-brand.md` logo use |

## Project Structure

### Documentation (this feature)

```text
specs/063-practice-reminders/
├── plan.md              # This file
├── research.md          # Phase 0 output (R-01 … R-14)
├── data-model.md        # Phase 1 output
├── quickstart.md        # Phase 1 output
├── contracts/
│   ├── http-routes.md   # pages, one-click, webhook, test seams
│   ├── ui-reminders.md  # Reminders screen, turn-off pages, account menu, catalog keys
│   ├── email.md         # message headers, body, result mapping
│   └── contexts.md      # Fretmonk.Reminders API, workers, configuration
└── tasks.md             # Phase 2 output (/speckit-tasks, not created here)
```

### Source Code (repository root)

```text
mix.exs                                   # + swoosh, tz
config/config.exs                         # tz database, mailer, reminders queue, crontab
config/test.exs                           # Swoosh.Adapters.Test
config/runtime.exs                        # Postmark env vars (prod/e2e)
priv/repo/migrations/*_create_reminders.exs
priv/gettext/{en,pt_BR}/LC_MESSAGES/default.po

lib/fretmonk/
├── reminders.ex                          # context (contracts/contexts.md § 1)
├── reminders/
│   ├── settings.ex  day.ex               # schemas
│   ├── schedule.ex  eligibility.ex       # pure due-time math, eligibility queries
│   ├── email.ex  mailer.ex               # message builder, Swoosh mailer
│   ├── fake_mailbox.ex  not_configured.ex
│   └── workers/{dispatch,deliver,prune_days}.ex
├── plans.ex                              # + reminder_day_blocks/2
└── data_export.ex                        # + account.reminders

lib/fretmonk_web/
├── router.ex                             # routes + pipelines (contracts/http-routes.md)
├── components/account_menu.ex            # + #account-reminders-link
├── live/reminders_live.ex
└── controllers/
    ├── reminder_off_controller.ex  reminder_off_html.ex  reminder_off_html/
    ├── email_webhook_controller.ex
    └── test_support_controller.ex        # + reminders seams

docs/system-design/06-screens.md, 02-components.md (select variant of the text field if needed),
docs/system-design/strings.{en-US,pt-BR}.json
docs/operations/production-config.md      # Postmark variables, DNS records note

test/fretmonk/reminders_test.exs
test/fretmonk/reminders/{schedule,eligibility,email}_test.exs, workers/
test/fretmonk_web/live/reminders_live_test.exs
test/fretmonk_web/controllers/{reminder_off,email_webhook}_controller_test.exs
e2e/tests/account-reminders{,-email,-off,-layout}.spec.ts
e2e/tests/gallery-conformance-audit.spec.ts   # + new routes
```

**Structure Decision**: the existing Phoenix monolith. Domain code goes in a new context directory
`lib/fretmonk/reminders/` beside the existing `lib/fretmonk/practice/` and `lib/fretmonk/plans/`;
web code in the existing `lib/fretmonk_web/live/` and `lib/fretmonk_web/controllers/`; tests in the
existing `test/fretmonk/`, `test/fretmonk_web/` and `e2e/tests/`; documentation in the existing
`docs/system-design/` and `docs/operations/`. No new top-level directory.

## Complexity Tracking

No constitution violation to justify. Choices that go beyond the most obvious design, with the simpler
alternative rejected:

| Choice | Why needed | Simpler alternative rejected because |
|---|---|---|
| New dependency `tz` | due time in a saved IANA zone with the clock-change rule (FR-012) | fixed UTC offset is wrong across clock changes; client-side computation impossible while the product is closed |
| New dependency `swoosh` | mandated by the constitution's Email row | — |
| `reminder_days` table instead of Oban uniqueness only | one email per local date must survive job completion, time changes and zone changes (FR-016) | Oban uniqueness ends when the job completes |
| Bounce/delivery webhook route | "3 permanent rejections in a row" needs the asynchronous reports (FR-032/FR-033) | synchronous errors alone miss most hard bounces |
