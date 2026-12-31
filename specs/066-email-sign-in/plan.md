# Implementation Plan: Sign in with Email

**Branch**: `feature/066-email-sign-in` | **Date**: 2026-12-30 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/066-email-sign-in/spec.md` (breakdown
`specs/autonomous/breakdown/012-sign-in-options/001-email-sign-in.md`).

## Summary

Add a second way in beside Google: a person types an address on `/sign-in`, receives a single-use
link valid for 15 minutes, and opening it signs them in (same browser) or shows a "Sign in on this
device" confirmation (any other browser, so scanners never use it up). A new address creates an email
account that must choose a display name before reaching any signed-in screen; an address already held
by a Google account (and by no email account) gets a "Continue with Google" page and no duplicate.
Requests get one neutral answer for every address and are limited to 5 per address and 20 per place
per rolling hour, with a 60-second wait between links for one address.

Technical approach (details in [research.md](./research.md)): email accounts are `users` rows with
`provider = :email` and the normalized address as `provider_uid`, so the existing unique
`(provider, provider_uid)` index gives one account per address and nothing downstream changes. Links
live in `email_sign_in_links` (one row per address, only the SHA-256 of the token stored, the row
deleted on use in one `DELETE … RETURNING`). The token is generated inside the Oban delivery job, so
neither the token nor the address ever sits in `oban_jobs.args`; the message goes through the existing
063 mailer (`Fretmonk.Reminders.Mailer`: Postmark / NotConfigured / FakeMailbox / Swoosh test
adapter) on a new `sign_in` queue. Limits count accepted requests in `email_sign_in_requests` keyed by
an HMAC of the address or client address, checked and written in one advisory-locked transaction. The
sign-in screen stays a controller-rendered page (the Google popup flow is untouched); the name step is
a small LiveView behind a single gate in `FretmonkWeb.UserAuth`.

Assumptions recorded (spec was clear; these are technical choices with a rejected alternative):

- **One `users` row per account, no identities table yet.** Rejected: a `user_identities` table now
  (it is what 012/002 "connect methods" needs, but it means migrating every Google account and
  touching the Google upsert, which FR-037 freezes). 002 introduces it; `(provider, provider_uid)`
  moves over unchanged.
- **Reuse `Fretmonk.Reminders.Mailer`** (one adapter configuration, one capture mailbox) instead of a
  second Swoosh mailer or a rename to `Fretmonk.Mailer`; sign-in mail uses Postmark's transactional
  `outbound` stream, not the `reminders` stream.
- **Token minted per job attempt.** A retry after a lost answer could in theory hand over a second
  message, but only the newest token matches, so at most one working link exists (the property
  FR-009/FR-012 protect; FR-012 states this second-message case explicitly). Rejected: an encrypted token in job args (rebuildable, violates FR-013).
- **"Same device" = a nonce in the existing encrypted session cookie**, valid 15 minutes (spec
  assumption). Rejected: fingerprinting, or a separate long-lived cookie.
- **Limits in PostgreSQL, not ETS**, so a deploy within the hour does not reset the per-address count.

## Technical Context

**Language/Version**: Elixir 1.20.5 / Erlang OTP 28.5 (pinned in `mise.toml`); TypeScript for the small
client addition in `assets/js/sign_in.ts`; Node 24.23 (`mise.toml`) for assets and Playwright.

**Primary Dependencies**: Phoenix 1.8 + Phoenix LiveView (existing), Ecto/Postgrex, Oban (new queue
`sign_in`, new cron entry), Swoosh with the Postmark adapter and `Swoosh.ApiClient.Req` (existing from
063), Gettext (PT/EN catalogs), `Plug.Crypto` (HMAC key derivation). No new dependency.

**Storage**: PostgreSQL 18 via Docker Compose (`compose.yaml` service `db`, port 5432, `pg_isready`
healthcheck, `docker compose up --wait`); `psql`/`pg_dump`/`pg_restore` through
`docker compose exec db`. New tables `email_sign_in_links`, `email_sign_in_requests`; new partial
functional index on `users`; `users.provider` enum gains `email` (see [data-model.md](./data-model.md)).
Session values in the existing encrypted cookie.

**Testing**: ExUnit (contexts, workers with `Oban.Testing`, controllers, LiveView with
`Phoenix.LiveViewTest`/`LazyHTML`, `Swoosh.TestAssertions`, `ExUnit.CaptureLog` for FR-031);
Playwright 1.65.2 (`@playwright/test` pinned to the image's version) with new specs
`e2e/tests/sign-in-email-*.spec.ts`, which match the `account` project's `sign-in.*` pattern in
`e2e/playwright.config.ts` (group `account`: ~260 tests today, ~300 after; under the 400 limit, no
split). Messages are read from `FakeMailbox` through `/__test__/reminders/mailbox`; a second device
is a second browser context. Google stays the simulated provider in tests (`identity_provider:
Fretmonk.Accounts.SimulatedGoogle`), never trusted in prod (compile-time selection, unchanged).

**Target Platform**: One Linux application node (Fly.io) + managed PostgreSQL; evergreen browsers,
320–1920 points wide.

**Project Type**: Web application (Phoenix monolith: server-rendered pages + LiveView + TypeScript
hooks).

**Performance Goals**: Message handed to the sending service within 1 minute in 95% of requests
(SC-002): dedicated `sign_in` queue (5 workers), first attempt immediately, backoff 5 s → 60 s. Request
handling is one transaction with two indexed counts.

**Constraints**: Link single-use, 15 minutes, newest only, stored as a hash (FR-009, FR-013, FR-014);
identical answers for known and unknown addresses (FR-006, FR-026, SC-004); no address, token, name or
place in logs, URLs paths, job args or limit records (FR-027, FR-031); Google flow byte-for-byte
unchanged (FR-037); prod boots without mail credentials (FR-032); `/__test__` capture compiled out of
prod.

**Scale/Scope**: Target scale of the constitution (one node, ≤ 1,000 users, ≤ 100 concurrent). Seven
new or changed screens/states, 4 new routes, 2 tables, 2 workers, ~8 Playwright specs.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

Checked against constitution 1.9.0. Result before Phase 0: **pass**. After Phase 1: **pass** (no
change; see the re-check note at the end of this section).

- [x] **I. Practice never stalls** — the sending service is called only from an Oban job; a mail
  failure or `NotConfigured` adapter never touches practice, the offline queue or any other screen
  (FR-030); messages say what to do without codes (FR-035).
- [x] **II. Durable data on the server** — accounts, links and limit records live in PostgreSQL;
  every signed-in action still goes through `Scope`-based ownership checks; nothing timing-related is
  touched.
- [x] **III. Timing and audio accuracy** — N/A: the feature touches no metronome, timer, tuner,
  recorder or video code path.
- [x] **IV. Privacy and untrusted content** — an email account stores only address, display name,
  language and timestamps (FR-019, the constitution's "display name for accounts created by email");
  the address is shown only in the owner's menu and export (FR-024); the name is plain text and
  refused when shaped like an address; tokens stored as SHA-256, limit keys as server-keyed HMAC;
  logs carry only user id + outcome; account creation is measured like Google's, link activity not
  (FR-033).
- [x] **V. Accessible and bilingual** — every new string in the Gettext PT/EN catalogs with plurals
  for minutes/seconds; announcements through the card's existing `role="status"`/`role="alert"`
  regions without moving focus; labelled fields, 44-point targets, 320–1920 widths, reduced motion;
  checked by `sign-in-email-layout` and the conformance audit.
- [x] **VI. Agnostic specs, decisions in the plan** — spec stays behavioral; all choices are here and
  in research.md, within the stack table; simplest design for one node (no new service, no new
  dependency).
- [x] **VII. Autonomous development** — the spec is self-sufficient; every verification below is
  automatable except the picture comparison, which goes to "Pre-merge manual verification" in
  tasks.md.
- [x] **VIII. Design system conformance** — screens per the table below; new states documented in
  `docs/system-design/06-screens.md` with routes and states; registry rows for `/sign-in/email/sent`,
  `/auth/email/open` and `/account/name` plus conformance-audit coverage; tokens only; one accent fill
  per viewport ("Send me a link" is the card's primary, the Google button keeps its documented brand
  deviation); no new component variant expected — if the "or" divider is not in `02-components.md` it
  is documented there.
- [x] **IX. Free practice, fair Pro** — no tier logic; email accounts get the struct-default tier and
  the same `Fretmonk.Entitlements` checks as Google accounts (FR-030); export and deletion stay
  tier-independent.
- [x] **Technology Stack** — Elixir/Phoenix contexts (`Fretmonk.Accounts`), PostgreSQL, LiveView for the
  name step, Oban with retry for sending, Swoosh for email, Identity row followed literally
  (single-use expiring link stored as a hash; account identified by method + identifier; no matching
  or merging by email alone — the Google-held address gets a page, not a merge).
- [x] **Repository language** — plan, research, data model, contracts and quickstart in en-US; UI
  texts only in the catalogs.
- [x] **Workflow gates** — the final gate is `scripts/check.sh fast` plus `test:only` runs of the new
  and affected specs (quickstart.md); the full browser suite is not scheduled; new specs land in the
  `account` group, which stays under ~400 tests.

### Screens touched (Workflow rule: picture + sections per screen)

| Screen / state | Route | Picture | Builds from |
|---|---|---|---|
| Sign-in card + email option (divider, field, send, offline, refusal, `link=expired` notice) | `/sign-in` | `docs/system-design/screens/sign-in.png` (Google part); email part has no picture → composition recorded in `06-screens.md` | `03-domain-components.md` §19 (sign-in card); `02-components.md` §1 (buttons), §3 (text field), §8 (notices); `04-patterns.md` forms/validation and feedback |
| "Check your email" (neutral answer, Send again countdown, refusal) | `/sign-in/email/sent` | none → composition in `06-screens.md` | 03 §19; 02 §1, §8 |
| Confirmation "Sign in on this device?" | `/auth/email/open` | none → `06-screens.md` | 02 §5 (panel), §1; same layout as the reminders-off result pages |
| Expired or already used | `/auth/email/open` | none → `06-screens.md` | 02 §5, §6.5 (link), §8 |
| Address signs in with Google | `/auth/email/open` (POST result) | none → `06-screens.md` | 02 §5; 03 §19 (Google button) |
| Choose your display name | `/account/name` | none → `06-screens.md` | 02 §3 (field + inline error), §1; 04 forms |
| Account menu (method "Email") | existing menu | existing (`account_menu.ex`) | 03 account menu section (unchanged composition) |

**Post-design re-check**: the data model and contracts add no new service, no new dependency and no
place where the address or token leaves the server unhashed except the message itself and the
owner's own menu/export. Gates unchanged: pass.

## Project Structure

### Documentation (this feature)

```text
specs/066-email-sign-in/
├── plan.md              # This file
├── research.md          # Phase 0: decisions R-01 … R-16
├── data-model.md        # Phase 1: users change, email_sign_in_links, email_sign_in_requests, session keys, Oban
├── quickstart.md        # Phase 1: run guide and automated checks
├── contracts/
│   ├── http-routes.md   # routes, states, name gate, test routes
│   ├── email.md         # the sign-in message and delivery rules
│   └── contexts.md      # server module functions and configuration
├── checklists/          # from specify/clarify
└── tasks.md             # Phase 2 (/speckit-tasks; not created here)
```

### Source Code (repository root)

```text
lib/fretmonk/
├── accounts.ex                              # + display_name_pending?/1, save_display_name/2; delete_account/1 erases links/requests
└── accounts/
    ├── user.ex                              # provider enum + :email; email_account_changeset/2, display_name_changeset/2
    ├── email_address.ex                     # NEW normalize/1
    ├── email_sign_in.ex                     # NEW request_link/2, peek/1, consume/2, erase_for_address/1, prune/1
    ├── email_sign_in_link.ex                # NEW schema
    ├── email_sign_in_request.ex             # NEW schema
    ├── sign_in_email.ex                     # NEW Swoosh message builder
    └── workers/
        ├── deliver_sign_in_link.ex          # NEW Oban worker (queue :sign_in)
        └── prune_sign_in_records.ex         # NEW cron worker
lib/fretmonk_web/
├── router.ex                                # new routes + test route
├── user_auth.ex                             # name gate; pending account = visitor on public pages
├── return_to.ex                             # exclude /sign-in/…, /account/name
├── components/account_menu.ex               # "Email" method label
├── components/layouts.ex                    # minimal name-step frame
├── controllers/
│   ├── page_controller.ex, page_html/sign_in.html.heex   # email option on the card
│   ├── email_sign_in_controller.ex, email_sign_in_html.ex, email_sign_in_html/   # NEW request + sent
│   ├── email_link_controller.ex, email_link_html.ex, email_link_html/            # NEW open/confirm/expired/google
│   └── test_support_controller.ex           # + age links
└── live/display_name_live.ex                # NEW
assets/js/sign_in.ts                         # offline notice, Send again countdown
assets/css/app.css                           # styles for the new card parts (tokens only)
priv/gettext/{en,pt_BR}/LC_MESSAGES/default.po      # new strings (+ default.pot)
priv/repo/migrations/<ts>_add_email_sign_in.exs     # via mix ecto.gen.migration
config/config.exs, config/runtime.exs, config/test.exs   # EmailSignIn config, sign_in queue, cron, filter_parameters, sender/stream
docs/system-design/06-screens.md, 02-components.md      # registry rows, compositions, divider
docs/operations/production-config.md                     # SIGN_IN_FROM_EMAIL, SIGN_IN_MESSAGE_STREAM
test/fretmonk/accounts/…, test/fretmonk_web/…            # ExUnit (see quickstart)
e2e/tests/sign-in-email-*.spec.ts                        # Playwright, project/group `account`
```

**Structure Decision**: The existing Phoenix monolith layout is kept. Domain logic goes in the
`Fretmonk.Accounts` context (`lib/fretmonk/accounts/`), next to the Google sign-in and session code it
shares; web entry points go in `lib/fretmonk_web/controllers/` (controller-rendered sign-in pages, like
`AuthController` and `ReminderOffController`) and `lib/fretmonk_web/live/` (the name step); browser
tests in `e2e/tests/`, unit and integration tests in `test/fretmonk/` and `test/fretmonk_web/`. All
these directories exist today. No new top-level directory, Playwright project or browser group.

## Complexity Tracking

No constitution violation. Choices that look heavier than the minimum, and why:

| Choice | Why Needed | Simpler Alternative Rejected Because |
|---|---|---|
| Token generated inside the Oban job (row first, hash later) | FR-013: the link must not be rebuildable from anything stored; Oban keeps `args` after completion | Token in job args (plain or encrypted) is stored in a rebuildable form |
| HMAC (server key) for limit records instead of SHA-256 | FR-027: an address or IP must not be readable back; a bare hash of an email is reversible by guessing | Plain SHA-256 is dictionary-reversible; storing the address is forbidden |
| Limit counters in PostgreSQL with an advisory lock | Per-address hour must survive a deploy; check + insert must be atomic under concurrent requests | ETS limiter (as `PublicPlanLimiter`) resets on restart, letting a mailbox be flooded after each deploy |
| Separate `sign_in` Oban queue | SC-002 (handed over within 1 minute) must not wait behind a reminder burst on `reminders` | Sharing the `reminders` queue couples link latency to the evening reminder peak |
