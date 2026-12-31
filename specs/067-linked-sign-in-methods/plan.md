# Implementation Plan: Linked Sign-in Methods

**Branch**: `feature/067-linked-sign-in-methods` | **Date**: 2026-12-31 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/067-linked-sign-in-methods/spec.md` (breakdown
`specs/autonomous/breakdown/012-sign-in-options/002-linked-sign-in-methods.md`, feature id 002).

## Summary

An account gains one or two sign-in methods (one Google, one email) and a "Sign-in methods" screen
in the account menu to list, add and remove them. Adding needs proof of the new method (Google's own
sign-in in the existing popup, or opening an "add this address" link in a browser signed in to the
account); removing is refused for the last method, is decided under a row lock, signs out every other
session of the account and erases the removed address's links. The Google-account page of 066 gains
"Connect this address to that account", which, after a Google sign-in as the address's holder,
connects the address. Every change sends a notice to the account's other known addresses. Nothing is
ever merged or matched by address alone.

Technical approach (details in [research.md](./research.md)):

- Identity moves from `users.(provider, provider_uid)` to a new table `user_sign_in_methods`
  (`kind`, `identifier`, `email`, `inserted_at`), unique per `(kind, identifier)` and per
  `(user_id, kind)`, backfilled one row per existing user (R-01). `users.provider` keeps only the
  meaning "created with"; `users.email` becomes a maintained copy of the oldest method's address, so
  reminders, export and menu readers stay unchanged (R-02).
- Google and email sign-in resolve through the new table (R-03, R-04); 066's link table gains
  `purpose` and `user_id`, so the "add" link reuses hashing, replacement, limits and delivery (R-05,
  R-06).
- Short-lived proofs (add Google, connect address) are server rows with FK cascades to the session
  and the account, the raw token only in the encrypted session cookie (R-07, R-08).
- Removal is one transaction under `FOR UPDATE` on the user row, deletes the other sessions and
  broadcasts their LiveView disconnect after commit (R-09, R-13).
- Notices are rows per recipient, delivered by a new Oban worker on the `sign_in` queue with the
  066 retry/drop rules (R-11).
- The screen is `SignInMethodsLive` at `/account/sign-in-methods` in the `:frame` live session, with
  the design system's Dialog for removal (R-12).

Assumptions recorded (spec ambiguities resolved here, alternatives in research.md):

- A Google popup attempt that carries a proof (`intent` add or connect) is checked against the
  proof's 15-minute life instead of the 10-minute `attempt_ttl`, so the add-Google step really lasts
  15 minutes (FR-009); an attempt without a proof keeps the 10-minute TTL (R-07). Rejected: raising
  `attempt_ttl` to 15 minutes for every attempt, which would change 002's attempt rule (FR-044), and
  keeping 10 minutes for add, which ends the step before FR-009's 15 minutes.
- A Google-created account keeps having its display name refreshed from Google on sign-in (current
  behaviour, FR-044); an email-created account never does (FR-010). Rejected: stopping the refresh
  for all accounts, which changes existing Google scenarios.
- The connect proof is bound to the account that held the address when the link was opened; a
  Google sign-in as any other account is "a different Google account" (FR-027). Rejected: matching
  any account whose Google email equals the address at return time, which could connect to an
  account that was never the page's subject.

## Technical Context

**Language/Version**: Elixir 1.20 / Erlang OTP 28 (pinned in `mise.toml`); TypeScript for the two
small client hooks (removal dialog, Google popup reuse); Node 24 from `mise.toml` for the build and
Playwright.

**Primary Dependencies**: Phoenix 1.8, Phoenix LiveView 1.1, Ecto SQL 3.13 / Postgrex, Oban 2.20,
Swoosh 1.19 (through `Fretmonk.Reminders.Mailer`), Gettext 1.0, Req (Google token exchange, already
used by `Fretmonk.Accounts.Google`). No new dependency.

**Storage**: PostgreSQL 18 (Docker Compose service `db`, port 5432, `pg_isready` healthcheck; `psql`
via `docker compose exec db`). New tables `user_sign_in_methods`, `sign_in_method_proofs`,
`sign_in_method_notices`; `email_sign_in_links` gains `purpose`, `user_id`; `users.provider_uid`
dropped after backfill ([data-model.md](./data-model.md)).

**Testing**: ExUnit (contexts, workers, controllers, LiveView with `Phoenix.LiveViewTest` +
`LazyHTML`, migration backfill/rollback), Vitest for the dialog hook if it holds logic, Playwright
1.65.2 (`@playwright/test` pinned to the image's version) for the browser specs in the `account`
group. Google is the simulated provider (dev/test/e2e builds only); messages come from
`FakeMailbox` / `Swoosh.Adapters.Test` (FR-040).

**Target Platform**: One Linux application node (Fly.io) + managed PostgreSQL; evergreen browsers
from 320 to 1920 points wide.

**Project Type**: Web application (Phoenix monolith with LiveView screens and controller-rendered
sign-in pages).

**Performance Goals**: Notices handed to the sending service within 1 minute in 95% of changes
(SC-006) — the `sign_in` queue already holds the 066 latency target; every screen action answers in
one LiveView round trip.

**Constraints**: At most one holder per method under concurrency (FR-034); never zero methods
(FR-020, SC-003); 15-minute single-use proofs and links (FR-009, FR-012, FR-026); no address, token,
Google id or name in logs, job args or URLs (FR-038); neutral answer identical for held and unheld
addresses (FR-011, SC-008); existing Google and 066 scenarios unchanged except "Connect" (FR-044);
the simulated Google provider can never be selected by a production build; Google credentials stay
`GOOGLE_CLIENT_ID` / `GOOGLE_CLIENT_SECRET` (docs/operations/production-config.md), no new secret.

**Scale/Scope**: Constitution target (one node, ≤ 1,000 users, ≤ 100 concurrent). One new screen,
two new/changed page states, one new LiveView route, three new tables, one new worker, ~8 Playwright
specs, ~45 new catalog strings in en and pt_BR.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

Checked against constitution 1.9.0. Result before Phase 0: **pass**. After Phase 1: **pass** (see the
re-check note at the end of this section).

- [x] **I. Practice never stalls** — notices are sent only from an Oban job, so a mail failure never
  blocks a change, a practice session or any screen (FR-031); a revoked device keeps the 065 expired
  sign-in rules for its kept week (FR-022), no new offline rule; failure texts say what to do, no codes.
- [x] **II. Durable data on the server** — methods, proofs and notices live in PostgreSQL; every
  function takes the owner from the `Scope` or a server-side proof row, never from input; nothing
  timing-related is touched.
- [x] **III. Timing and audio accuracy** — N/A: the feature touches no metronome, timer, tuner,
  recorder or video code path.
- [x] **IV. Privacy and untrusted content** — no new profile data beyond the methods (Google
  email/photo already collected; the confirmed address); addresses shown only on the owner's screen,
  menu and export (FR-003, FR-032); refusals name no other account (FR-008, FR-016); tokens stored as
  SHA-256; notice addresses kept in a row deleted after delivery and cascaded with the account, never
  in job args; logs carry user id + outcome only (FR-038); not part of usage measurement (FR-039).
- [x] **V. Accessible and bilingual** — every string in the Gettext en/pt_BR catalogs with
  interpolation; results in `role="status"` / errors in `role="alert"` without moving focus; the
  disabled "Remove" stays focusable with `aria-disabled` and a visible reason in words; modal dialog
  with focus return; 44-point targets, 320–1920 widths, reduced motion; checked by
  `sign-in-methods-layout` and the conformance audit (FR-041, FR-042).
- [x] **VI. Agnostic specs, decisions in the plan** — spec stays behavioral; every choice is here and
  in research.md within the stack table; simplest design for one node: no new service, no new
  dependency, reuse of the 066 link table, limiter and queue.
- [x] **VII. Autonomous development** — the spec is self-sufficient and every scenario is
  automatable with the simulated Google and the captured mailbox (FR-040); only the picture
  comparison goes to "Pre-merge manual verification" in tasks.md.
- [x] **VIII. Design system conformance** — screens per the table below; `/account/sign-in-methods`
  gets a registry row in `06-screens.md` §2 and conformance-audit coverage; the new and changed
  `/auth/email/open` states are recorded on its row; composition recorded in `06-screens.md` §8 (no
  picture); tokens only; one accent fill per viewport (the add-email "Send link" submit when the form
  is open, otherwise none; the Google button keeps its documented brand deviation); the method row
  is documented as a variant in `03-domain-components.md` if it is not an existing list row; date
  and UTC time through one formatter each in `FretmonkWeb.Format` (rule 3).
- [x] **IX. Free practice, fair Pro** — no tier logic; adding/removing methods never changes the tier
  or limits (FR-037); export and deletion stay tier-independent.
- [x] **Technology Stack** — Elixir/Phoenix context `Fretmonk.Accounts`, PostgreSQL, LiveView for the
  account screen, Oban with retry for notices, Swoosh for email, Identity row followed literally:
  methods identified by provider + identifier, link single-use and stored as a hash, connecting needs
  proof of both, no matching or merging by email alone (FR-028).
- [x] **Repository language** — plan, research, data model, contracts and quickstart in en-US; UI
  texts only in the catalogs.
- [x] **Workflow gates** — the final gate is `scripts/check.sh fast` plus `test:only` runs of the new
  and affected specs ([quickstart.md](./quickstart.md)); the full browser suite is not scheduled; new
  specs `sign-in-methods-*` match the `account` project and stay in the `account` group, verified by
  `check:groups -- --union` (split into a new group if it passes 400 tests, R-16); tasks.md must add
  the new route to the registry and the runtime conformance audit.

### Screens touched (Workflow rule: picture + sections per screen)

| Screen / state | Route | Picture | Builds from |
|---|---|---|---|
| Sign-in methods (rows, add email form + neutral answer, last-method hint, offline, refusals, results) | `/account/sign-in-methods` | none → composition recorded in `06-screens.md` §8 | `02-components.md` §1 (buttons), §3 (text field), §5 (card), §6.3 (account menu), §6.4 (back link), §7 (page header), §8 (notices); `03-domain-components.md` §19 (Google button); `04-patterns.md` forms/validation and feedback |
| Remove method confirmation | `/account/sign-in-methods` (dialog) | none → `06-screens.md` §8 | `02-components.md` §12 (Dialog), §1.4 (danger only when armed) |
| "Open this link where you asked for it" | `/auth/email/open` | none → `06-screens.md` §8 | `03-domain-components.md` §26 (system page); `02-components.md` §5, §6.5 |
| Address signs in with Google + "Connect" | `/auth/email/open` | none → `06-screens.md` §8 | `03-domain-components.md` §19, §26; `02-components.md` §1.1 (secondary button) |
| Account menu (method line, "Sign-in methods" entry) | every signed-in page | existing composition (`06-screens.md` §8 account menu) | `02-components.md` §6.3 |
| Add-address message and change notice | email | n/a (messages) | contracts/email.md; same layout as the 066 sign-in message |

**Post-design re-check**: the data model adds three tables and two columns, no service and no
dependency; the address leaves the server only in the owner's own pages and in messages to the
owner's own addresses; the only stack-adjacent choice (server-side proof rows instead of cookie-only
intent) is simpler than a cookie-erasure scheme and is justified below. Gates unchanged: **pass**.

## Project Structure

### Documentation (this feature)

```text
specs/067-linked-sign-in-methods/
├── plan.md              # This file
├── research.md          # Phase 0: decisions R-01 … R-17
├── data-model.md        # Phase 1: users change, user_sign_in_methods, links change, proofs, notices, Oban
├── quickstart.md        # Phase 1: migration check, manual walk, automated checks
├── contracts/
│   ├── http-routes.md   # new screen DOM/events, changed /auth/google, /auth/email/open, menu, export
│   ├── contexts.md      # SignInMethods and changed Accounts/EmailSignIn/AuthController functions
│   └── email.md         # add-address message, change notice, delivery rules, recipients table
├── checklists/          # from specify/clarify
└── tasks.md             # Phase 2 (/speckit-tasks; not created here)
```

### Source Code (repository root)

```text
lib/fretmonk/
├── accounts.ex                                  # sign_in_with_identity/2 via methods; deletion erases every email method's links
├── data_export.ex                               # sign_in_methods list replaces sign_in_provider
└── accounts/
    ├── user.ex                                  # provider_uid removed; provider = created with
    ├── sign_in_method.ex                        # NEW schema
    ├── sign_in_method_proof.ex                  # NEW schema
    ├── sign_in_method_notice.ex                 # NEW schema
    ├── sign_in_methods.ex                       # NEW list/add_email/add_google/connect_email/remove/proofs/prune
    ├── email_sign_in.ex                         # purpose/user_id; consume_addition/2; resolution via methods
    ├── email_sign_in_link.ex                    # + purpose, user_id
    ├── sign_in_email.ex                         # add-address message variant
    ├── method_notice_email.ex                   # NEW notice builder
    └── workers/
        ├── deliver_sign_in_link.ex              # message by purpose
        ├── deliver_method_notice.ex             # NEW Oban worker (queue :sign_in)
        └── prune_sign_in_records.ex             # + proofs and notices
lib/fretmonk_web/
├── router.ex                                    # live "/account/sign-in-methods"; test routes
├── format.ex                                    # utc_datetime/2, day/2
├── components/account_menu.ex                   # method line + "Sign-in methods" link
├── controllers/
│   ├── auth_controller.ex                       # intent add/connect
│   ├── email_link_controller.ex                 # add links, wrong-account page, connect proof
│   ├── email_link_html/wrong_account.html.heex  # NEW
│   ├── email_link_html/google_account.html.heex # + Connect
│   └── test_support_controller.ex               # age proofs, notice failure seam
└── live/sign_in_methods_live.ex                 # NEW screen
assets/js/                                       # dialog behaviour (colocated hook) and Google popup reuse
assets/css/app.css                               # method rows and dialog (tokens only)
priv/gettext/{default.pot,en/LC_MESSAGES/default.po,pt_BR/LC_MESSAGES/default.po}
priv/repo/migrations/<ts>_add_linked_sign_in_methods.exs   # via mix ecto.gen.migration
config/config.exs, config/test.exs               # SignInMethods ttl config
docs/system-design/06-screens.md, 03-domain-components.md, strings.en-US.json, strings.pt-BR.json
test/fretmonk/accounts/, test/fretmonk/accounts/workers/, test/fretmonk_web/controllers/, test/fretmonk_web/live/
e2e/tests/sign-in-methods-*.spec.ts, e2e/support/                # Playwright, project/group `account`
e2e/support/conformance.ts                       # + /account/sign-in-methods
```

**Structure Decision**: The existing Phoenix monolith layout is kept. Domain logic goes in the
`Fretmonk.Accounts` context (`lib/fretmonk/accounts/`), beside the Google and email sign-in code it
changes; the screen goes in `lib/fretmonk_web/live/` like the other `/account/*` screens; the link and
popup pages stay in `lib/fretmonk_web/controllers/`; migrations in `priv/repo/migrations/`; unit and
integration tests in `test/fretmonk/` and `test/fretmonk_web/`; browser tests in `e2e/tests/` with
helpers in `e2e/support/`; design documentation in `docs/system-design/`. All these directories exist
today. No new top-level directory, Playwright project or browser group (unless R-16's size check
forces a split).

## Complexity Tracking

No constitution violation. Choices that look heavier than the minimum, and why:

| Choice | Why Needed | Simpler Alternative Rejected Because |
|---|---|---|
| New `user_sign_in_methods` table and dropping `users.provider_uid` | Two methods per account; a removed method must be free to create or join another account while its old account lives (FR-021, FR-034) | Extra columns on `users` need nullable uniques, a non-null check and a date per column, and every future method adds columns |
| `users.email` kept as a maintained copy of the oldest method's address | Reminders, export, menu and the reminder batch query read it today (FR-006, FR-037) | A join on every read touches every reader for no behavioral gain |
| Server-side proof rows (`sign_in_method_proofs`) | FR-009 binds the step to account and session; FR-035 erases pending additions with the account | Cookie-only intent cannot be erased by deletion or revocation and could outlive its session |
| Notice rows instead of addresses in job args | The removed address exists nowhere else after removal; Oban keeps args after completion; FR-038 | Job args would persist addresses beyond delivery and in failure records |
| Advisory lock per address on email additions | "Held as another account's Google email" is not covered by a unique index (different kinds) | Unique indexes alone let a concurrent connect and add both succeed (FR-034) |
