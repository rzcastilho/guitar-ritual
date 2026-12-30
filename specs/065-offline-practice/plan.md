# Implementation Plan: Start practice without a connection

**Branch**: `feature/065-offline-practice` | **Date**: 2026-12-30 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/065-offline-practice/spec.md` (backlog item
`011-practice-habit/004-offline-practice`, id 004).

## Summary

Today's practice must open on a device with no connection (or a server that does not answer within
5 s) for a signed-in account that used the product on that device this week, run every device-side
tool as online, keep its facts as pending and send them exactly once on reconnect, and keep the
account's data private on sign-out and on shared devices.

Technical approach (research.md):

- **Kept week** — a new JSON read `GET /practice/week` (`Fretmonk.Practice.open_week/3`, built from
  the same per-day builders as the `load` reply) is fetched in the background on every connected visit
  to practice, plan and exercises and after saves, and stored per account in a new IndexedDB store
  `kept_weeks` (database `guitar-ritual` v3) (R-01, R-02, R-07).
- **Offline app shell** — the existing `/offline` document becomes an account-free shell that loads
  `app.css`/`app.js`; the 064 service worker precaches it with its assets and answers `/practice`
  navigations with it on network error or after 5 s, and every other navigation on network error
  (R-03, R-04). No new page route.
- **Engine host** — the practice engine is mounted through a small host interface: the LiveView hook
  online, a kept-week host on the shell; fact production, the outbox and timing code are unchanged, so
  the same facts are queued and resent as delivered by spec 012 (R-05, R-06).
- **Privacy** — kept data bound to the device owner, removed on sign-out and when another account
  signs in; a two-press in-place sign-out warning when facts are pending; an offline sign-out is
  finished by the worker through `POST /sign-out/device` before any page is served (R-08, R-09).

Assumptions recorded (spec was non-interactive): the week is Monday to Sunday as in spec 005; the
5 000 ms race lives in the service worker; video and audio are never cached. Rejected alternatives
are in research.md and in Complexity Tracking.

## Technical Context

**Language/Version**: Elixir 1.20.5 on Erlang/OTP 28.5 (pinned in `mise.toml`); TypeScript for the
client, built with Node 24.23 (`mise.toml`).

**Primary Dependencies**: Phoenix and Phoenix LiveView (versions in `mix.lock`), Ecto/Postgrex, Oban
(unchanged; no new job), Gettext; client: the existing practice engine (`assets/js/practice/`),
IndexedDB, Service Worker and Cache APIs, Web Locks (outbox, delivered). No new library.

**Storage**: PostgreSQL 18 via Docker Compose service `db` (port 5432, `pg_isready` healthcheck;
`docker compose up --wait`) — no migration. Device: IndexedDB `guitar-ritual` upgraded 2 → 3 with
stores `kept_weeks` and `device`; Cache API `fm-offline-v3` for the shell and static assets only.

**Testing**: ExUnit (context, controllers, idempotency per fact kind), Vitest (`npm --prefix assets
test`) for client modules and the worker's routing as pure functions, Playwright 1.65.2
(`@playwright/test` pinned to the image) with `context.setOffline` and service workers allowed,
targeted with `npm --prefix e2e run test:only -- <pattern>`; final gate `scripts/check.sh fast`.

**Target Platform**: the browsers the product already supports, in a tab and as the installed app
(spec 064); server on one Linux node.

**Project Type**: Phoenix web application (server-rendered LiveView + TypeScript client engine).

**Performance Goals**: offline open shows today's blocks within 3 s on a mid-range phone and a block's
timer starts without any network request (FR-029, SC-001); metronome within 5 ms per click, no drift
of a click in 10 min (Principle III, SC-002); newer plan shown within 5 s of reconnecting with no
block running (SC-005).

**Constraints**: kept week refresh never delays or interrupts practice; no reload or plan replacement
under a running timer, metronome, tuner or recorder (FR-013); no account data in the shared cache;
facts removed only after server confirmation; no new data sent to the server.

**Scale/Scope**: one node, up to 1 000 users / 100 concurrent (Principle VI). Kept week ≈ 7 day
payloads per account (tens to a few hundred KB with tablatures). Changes: 1 context function,
2 controller actions, 1 worker, ~6 client modules, 3 screens touched, 5 new browser specs.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.* Constitution 1.9.0.

Initial gate (before Phase 0):

- [x] **I. Practice never stalls** — this feature implements the wave-011 rule "today's practice MUST
  also open without a connection"; the delivered outbox (queue, pending form, resend, no duplicate or
  loss) is reused unchanged; failure texts say what happened and what to do, no codes (R-06, R-11).
- [x] **II. Durable data on the server, timing on the device** — server stays the source of truth;
  the kept week is a read-only copy replaced on every refresh; only the existing durable facts are
  sent; `open_week/3` and the week endpoint scope every read to `current_scope` (R-01).
- [x] **III. Timing and audio accuracy** — engine timing code is untouched; the offline path runs the
  same metronome/tuner/recorder; Playwright timing probe run offline plus the documented phone
  measurement before merge (R-14, quickstart).
- [x] **IV. Privacy and untrusted content** — kept week holds only the account's own plan content (no
  email, photo, audio), is per account, removed on sign-out and when another account signs in; the
  cached shell carries no account data; user text rendered as plain text; recordings untouched;
  usage measurement unchanged; the CSRF-free owed sign-out endpoint is guarded by a custom header and
  `Sec-Fetch-Site` (R-08, R-09).
- [x] **V. Accessible and bilingual** — new line, notice link and warning: keyboard, visible focus,
  polite announcements, 44 px targets, 320–1920 px, texts in client catalog and Gettext PT/EN with
  plurals (contracts/ui-offline-practice.md).
- [x] **VI. Agnostic specs, technical decisions in the plan** — spec has no technology; every choice
  is here and in research.md and follows the stack table; simplest design at target scale (no push
  infrastructure, no new job, no migration).
- [x] **VII. Autonomous development** — built by the autonomous tool; plan, research, data model,
  contracts and quickstart are self-sufficient; phone measurements go to pre-merge manual
  verification, not tasks.
- [x] **VIII. Design system conformance** — no new route; changed screens named with pictures and
  sections (below and in the UI contract); new states documented in `06-screens.md` and
  `03-domain-components.md` §26 in the same change; tokens only; "Plan from" uses one client
  formatter in `assets/js/i18n/format.ts` (rule 3); the notice's link is the page's single accent fill;
  danger only on the armed "Sign out anyway"; conformance audit re-run for `/practice` and `/offline`.
- [x] **IX. Free practice, fair Pro** — offline start identical for Free and Pro, no limit or prompt;
  device tools follow the entitlements in the kept opening (the tier the server last gave); no tier
  value is copied into the client or the new modules.
- [x] **Technology Stack** — Elixir/Phoenix, PostgreSQL, practice engine in TypeScript as a LiveView
  hook online, IndexedDB offline queue, "web app manifest and service worker; the kept week in
  IndexedDB, separated by account and removed on sign-out" — exactly the stack row for this feature.
- [x] **Repository language** — all artifacts in en-US; PT strings only in the catalogs.
- [x] **Workflow gates** — no full browser suite scheduled; targeted `test:only` commands and
  `scripts/check.sh fast` as final row of the quickstart table; no new route, so no registry row task
  is required, but the audit is re-run for the changed routes.

Screens touched (Principle VIII, Workflow "plan names each screen"):

| Screen | Picture | Sections |
|---|---|---|
| Practice session `/practice` (kept-plan mode, media offline notice) | `docs/system-design/screens/session.png`, `states.png` | 02 §8; 03 §5–15, §26, §31; 04 §3.1–3.2, §5.3 |
| Offline `/offline` (shell, back-to-practice link) | none — composition in `06-screens.md` section 8 | 02 §2.1, §8; 03 §26; 04 §3.1 |
| Account menu (sign-out warning) | `states.png`; menu composition in `06-screens.md` (063) | 02 §8 and the two-press armed pattern; 03 §26 |

Post-design re-check (after Phase 1): all gates above still pass. The design adds one CSRF-exempt
POST endpoint (justified in Complexity Tracking and guarded per contracts/http-sign-out-owed.md) and
one IndexedDB version bump (additive). No violation of a principle.

## Project Structure

### Documentation (this feature)

```text
specs/065-offline-practice/
├── plan.md              # This file
├── research.md          # Phase 0: R-01..R-14
├── data-model.md        # Phase 1: kept week, device bookkeeping, reused stores
├── quickstart.md        # Phase 1: walkthrough, automated checks, pre-merge manual verification
├── contracts/
│   ├── http-practice-week.md
│   ├── http-sign-out-owed.md
│   ├── service-worker-offline.md
│   └── ui-offline-practice.md
├── checklists/          # from specify/clarify
└── tasks.md             # Phase 2 (/speckit-tasks, not created here)
```

### Source Code (repository root)

```text
lib/fretmonk/
├── practice.ex                         # + open_week/3 (reuses open/3, open_day/3 builders)
└── accounts.ex                         # reused: session token deletion
lib/fretmonk_web/
├── router.ex                           # + GET /practice/week (:auth_json + no-store),
│                                       #   + POST /sign-out/device (own pipeline, no CSRF)
├── controllers/
│   ├── practice_week_controller.ex     # new
│   ├── session_controller.ex           # + owed_sign_out/2
│   ├── page_controller.ex              # offline/2 renders the app shell
│   └── page_html/offline.html.heex     # shell: app.css/app.js, notice, practice mount, data-precache
├── components/account_menu.ex          # sign-out form gets phx-hook="SignOutGuard" + warning slot
└── live/
    ├── practice_live.ex                # unchanged protocol; hook adapter only
    ├── plan_live.ex, plans_live.ex,
    │   exercise_editor_live.ex         # push "kept-week-stale" after successful saves
assets/js/
├── sw.ts                               # cache v3, precache list, 5 s race for /practice, owed sign-out
├── app.ts                              # refresh triggers, refresh-shell message, shell boot
├── offline_shell.ts                    # new: boot decision on the cached shell
├── sign_out_guard.ts                   # new: two-press warning, device clean-up, offline sign-out
├── session_owner.ts                    # clear owner on confirmed sign-out
├── i18n/format.ts, i18n/locales/       # + formatConfirmedAt, new texts PT/EN
└── practice/
    ├── kept_week.ts                    # new: fetch, store, removeOthers, usable-for-today
    ├── host.ts                         # new: liveViewHost / keptWeekHost
    ├── engine.ts                       # mount through host; media offline notice; plan-from line
    ├── store.ts                        # DB v3: kept_weeks, device; removeOwner covers both
    └── outbox.ts                       # csrfToken option fed from the kept week on the shell
assets/test/                            # Vitest: kept_week, host, offline_shell, sign_out_guard,
                                        #   format, sw_route
test/fretmonk/, test/fretmonk_web/controllers/   # ExUnit: open_week, week controller,
                                        #   owed sign-out, fact idempotency per kind
e2e/tests/                              # practice-offline-start, practice-offline-sync,
                                        #   practice-offline-plan-change, account-sign-out-offline,
                                        #   offline-notice-back-to-practice
priv/gettext/                           # new server texts PT/EN
docs/system-design/                     # 06-screens.md rows, 03-domain-components.md §26, strings.*.json
```

**Structure Decision**: the existing single Phoenix application layout is kept — server code in
`lib/fretmonk/` (context `Fretmonk.Practice`) and `lib/fretmonk_web/` (router, controllers, account
menu component), client code in `assets/js/` (service worker, practice engine under
`assets/js/practice/`, catalog under `assets/js/i18n/`), tests in `test/`, `assets/test/` and
`e2e/tests/`, design documentation in `docs/system-design/`. All these directories exist; no new
top-level directory or project is added. New browser specs land by file-name prefix in the existing
`practice`, `account` and `shell` Playwright projects (`e2e/groups.json` unchanged unless
`check:groups -- --union` reports a group over 400 tests, in which case it is split by feature area).

## Complexity Tracking

No principle is violated. Three design points need a recorded justification:

| Decision | Why Needed | Simpler Alternative Rejected Because |
|---|---|---|
| `POST /sign-out/device` without Phoenix CSRF token (custom header + `Sec-Fetch-Site: same-origin` instead) | FR-019: the service worker must end the server session before serving any account page after an offline sign-out; the cached shell has no session-bound CSRF token | Running the owed sign-out from page JS shows the account page first; reusing `DELETE /sign-out` with CSRF needs a token the worker cannot get without first loading an account page |
| Engine host abstraction (`host.ts`) | The engine must run on the cached shell, where there is no LiveView, with the same code online | A separate offline renderer would duplicate the session UI and its timing paths (Principle III risk); faking a LiveSocket relies on private internals |
| `/offline` shell loads `app.js`/`app.css` instead of inline CSS | The practice screen needs the full engine and stylesheet offline; spec forbids a new route | A second cached document would be a new page route with its own registry row and a duplicate notice |
