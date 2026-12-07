# Implementation Plan: Google Sign-In

**Branch**: `feature/002-google-sign-in` (feature id `002-google-sign-in`) | **Date**: 2026-12-07 | **Spec**: [spec.md](./spec.md)

**Input**: Feature specification from `specs/002-google-sign-in/spec.md`

## Summary

Add Google sign-in to the Phoenix 1.8 / LiveView skeleton (Elixir 1.20.5, OTP 28.5, Node 24.23 from `mise.toml`; PostgreSQL 18 as compose service `db`). The sign-in screen (still controller-rendered) gains a Google-branded button driven by a small TypeScript module that opens a popup; the popup runs a hand-rolled **OIDC authorization-code flow with PKCE, state and nonce** (`Req` for the token call — the only new dependency), and its same-origin outcome page reports `success | canceled | failed` back over `BroadcastChannel`/`postMessage`, so the sign-in screen reacts without a reload (R-01, R-03). The attempt lives in the now-**encrypted** session cookie (most recent per browser, 10-minute validity, single use, R-04). Accounts are upserted on the unique `(provider, provider_uid)` pair — never by email — and refresh name, email and photo on every sign-in (R-05, R-06). Each sign-in creates a server-side `user_sessions` row (hashed token, 14-day inactivity, ≤ 1 renewal write per hour, revocable per browser, R-07). A `UserAuth` plug + `on_mount` gate protects the frame LiveViews on request, mount, reconnect and every event, carries a sanitised `return_to`, and marks internal responses `no-store` (R-08, R-09). The frame gets a client-side disclosure account menu with photo, name, email, provider and sign-out (R-12). Counted failures feed an in-memory rolling-window monitor that emits exactly one tagged error-level log alert per spike (R-10). A **simulated Google** — compiled only in dev, test and a new production-like `e2e` Mix environment — makes every scenario verifiable by ExUnit, Vitest and Playwright 1.65.2 without credentials; production builds answer 404 for it and boot without Google credentials (R-02, R-13, R-14).

## Technical Context

**Language/Version**: Elixir 1.20.5 on Erlang/OTP 28.5.0.9; TypeScript ~5.9 bundled by esbuild; Node 24.23.0 — all from `mise.toml` (unchanged from 001).

**Primary Dependencies**: Existing — Phoenix ~> 1.8, Phoenix LiveView ~> 1.1, Ecto SQL ~> 3.13 + Postgrex, Jason, Plug.Crypto (constant-time compare, session encryption), Gettext, Oban ~> 2.20 (`Oban.Plugins.Cron` for the session prune job). **One new Hex package: `{:req, "~> 0.5"}`** (HTTP to Google's token endpoint; `Req.Test` for stubs) — the HTTP client AGENTS.md mandates; it is not yet in `mix.lock` (the skeleton was generated without it). No new npm packages. Client: `BroadcastChannel`, `window.open`, `fetch` — native APIs.

**Storage**: PostgreSQL 18 (compose `db`, `localhost:5432`, `pg_isready` healthcheck). New tables `users` and `user_sessions` ([data-model.md](./data-model.md)). Sign-in attempt in the encrypted cookie session (R-04). Device storage (IndexedDB/localStorage) is never cleared by this feature (R-15).

**Testing**: ExUnit (DataCase, ConnCase, LiveViewTest, CaptureLog, `Req.Test`) against compose `db`; Vitest + happy-dom for `sign_in.ts` and `session_owner.ts`; Playwright 1.65.2 (`@playwright/test` pinned to `1.65.2`) + axe-core against a `MIX_ENV=e2e` release over HTTPS (R-13). Single entry point `scripts/check.sh`; `mix precommit` before handover.

**Target Platform**: Same as 001 — Linux container (`mix release`, `MIX_ENV=prod`) on one node + managed PostgreSQL; desktop, tablet and phone browsers 320–1920 px.

**Project Type**: Web application — single Phoenix/LiveView project at the repository root with client TypeScript in `assets/`.

**Performance Goals**: Sign-in screen still usable < 2 s (001 SC-009); simulated sign-in from button press to Plan < 3 s in Playwright; session validation is one primary-key query per request/event (100 concurrent users).

**Constraints**: Only name, email, photo collected; no provider tokens kept (FR-004); identity by provider + provider id (constitution); email shown only to its owner (FR-006); no third-party scripts (AGENTS.md bundle rule → no Google JS); all text from Gettext (Principle V); notices announced via a polite live region without moving focus (FR-016); logs carry only user id + outcome (FR-021); simulator absent from prod builds (FR-019); prod boots without Google credentials (FR-020).

**Scale/Scope**: Constitution target (1 node, ≤ 1,000 users, 100 concurrent). This feature: 2 tables, 4 public auth routes + 1 sign-out route, 3 gated LiveViews, 1 account-menu component, 1 popup outcome page, 1 dev/test simulator screen, ~20 Gettext keys, 2 TypeScript modules.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

Constitution v1.2.0. Pre-research evaluation and post-design re-check give the same result: **PASS**, no violations. Complexity Tracking records assumptions and rejected alternatives only.

**Principles**

- [x] **I. Practice never stalls** — No practice session in this feature; its parts are met: failure messages say what happened and what to do, with no codes (FR-013–FR-016, R-09), and expiry/sign-out never clear device data so queued facts survive (R-15, Playwright US5-4).
- [x] **II. Server for durable data, device for timing/audio** — Accounts and sessions live in PostgreSQL; `Scope` (`current_scope`) is the owner handle later contexts filter by, and the owner id is exposed to the client so queued facts are never sent under another account (R-15). No timing/audio touched.
- [x] **III. Timing and audio accuracy (NON-NEGOTIABLE)** — N/A: no metronome, timer, tuner or video is touched by sign-in.
- [x] **IV. Privacy and untrusted content** — Only `sub`, name, email, photo are read; tokens discarded (R-01); email rendered only in the owner's `#account-email` with a test across all routes (R-12); photo only over `https` (R-06, DB check constraint); names HEEx-escaped; logs allow-listed to user id + outcome with a CaptureLog PII test (contracts/observability.md).
- [x] **V. Accessible and bilingual by construction** — Brand button and menu targets ≥ 44 px with visible focus; disclosure pattern with `aria-expanded`; polite live region for every notice, focus never moved; Esc/outside-click close; reduced motion respected; every string from Gettext (R-12, R-16); axe runs on each notice state and the open menu.
- [x] **VI. Agnostic specs, technical decisions in the plan** — `spec.md` names only Google (fixed by the source); OIDC, PKCE, tables, cookies and libraries live here and in research.md. Simplest fit: one new dependency (`req`, the mandated HTTP client), no attempts table, in-memory alert window on one node (R-01, R-04, R-10).
- [x] **VII. Autonomous development by default** — Built by the autonomous tool; every requirement maps to an automated check against the simulator (traceability below). The only manual items — creating the real Google OAuth client and verifying the real popup in three browsers — are documented operations steps outside the backlog (R-03, R-14).

**Technology Stack**

- [x] **Backend** — Elixir + Phoenix; new context `GuitarRitual.Accounts` (identity component) and web module `GuitarRitualWeb.UserAuth`.
- [x] **Database** — PostgreSQL 18; full-text search N/A (gallery, wave 006).
- [x] **CRUD screens** — Account menu is rendered inside the frame LiveViews (stack row lists it as LiveView). The sign-in screen stays controller-rendered, as in 001 R-04 — it is not in the stack's LiveView list and the popup outcome must reach it independently of a socket (R-03).
- [x] **Practice engine** — N/A: not touched; the frame LiveViews keep their shape for the future hook.
- [x] **Metronome / Tuner / Recorder / Video** — N/A: not in this feature.
- [x] **Offline queue (IndexedDB)** — N/A as a queue (arrives with 006/008); this feature guarantees its preconditions: device data survives, owner id available on the client (R-15).
- [x] **Tablature/fretboard editors, Music theory module** — N/A: wave 003 / 001-mvp/009.
- [x] **Background jobs** — Oban: daily `PruneSessions` cron job (housekeeping only, R-07).
- [x] **Identity** — OAuth/OIDC with Google; account identified by `(provider, provider_uid)` unique index, never by email (R-05).
- [x] **Languages** — Gettext keys added to `priv/gettext` (pt-BR); default display name translated at render time so EN (wave 005) needs only texts (R-06, R-16).
- [x] **Deployment** — Same single node + managed PostgreSQL over HTTPS; `GOOGLE_CLIENT_ID`/`GOOGLE_CLIENT_SECRET` optional runtime env; image built with `MIX_ENV=prod` and asserted free of the simulator (R-13, R-14).
- [x] **Library versions pinned in lockfiles** — Only `req ~> 0.5` (+ its transitive `finch`/`mint`/`nimble_*` if not present) added and locked in `mix.lock`; `assets/package-lock.json` and `e2e/package-lock.json` unchanged.

**Development workflow and gates**

- [x] **Repository language en-US** — All plan artifacts are en-US; Portuguese only in `.po` files.
- [x] **Tooling declared in `.autonomous.toml`** — Needs only mise toolchains, Docker (`db`) and Playwright 1.65.2 browsers, all already declared; nothing installed by hand.
- [x] **Spec Kit version / no `specify init --force`** — Untouched.
- [x] **Server domain logic has automated tests** — Accounts upsert/normalisation, sessions, monitor, Google adapter, ReturnTo, AuthController outcomes, UserAuth gate (quickstart § 2).
- [x] **Music-theory/practice-engine client tests** — N/A (no such modules touched); new client modules have Vitest suites.
- [x] **Timing/audio limits demonstrated** — N/A: no timing/audio.
- [x] **PR review of accessibility and data exposure** — New UI (button, notices, outcome page, menu) covered by axe + keyboard Playwright checks; data exposure covered by the email-exposure and log-PII tests.

## Requirement traceability

| Requirement | Design | Verification |
|---|---|---|
| FR-001, FR-003 / US1-1, SC-001 | R-01, R-03 | Playwright US1-1 (popup → `/plan`, no reload) |
| FR-002 / US1-2 | R-16, ui-screens § 1 | ConnTest (single button, statements, links) + Playwright widths + axe |
| FR-004 | R-05, R-06, data-model § 1 | Accounts tests (fields, no tokens, placeholder/default name/missing email) |
| FR-005 / US1-3/4, SC-004 | R-05 | Accounts concurrency test (parallel upserts → 1 row) + Playwright re-sign-in |
| FR-006 / US1-5, SC-007 | R-12 | ExUnit email-exposure test across routes and `/auth/status` |
| FR-007 / US2-1, SC-003 | R-08 | UserAuth ConnTest/LiveViewTest for each frame route + Playwright |
| FR-008 / US2-2…5, SC-005 | R-09 | ReturnTo table test + Playwright US2 |
| FR-009, FR-010 / US3-1…3 | R-12 | LiveViewTest contents + Playwright close-three-ways + axe |
| FR-011 / US3-4…6 | R-07, R-08, R-15 | Session revoke test (only this row), disconnect broadcast test, Playwright two contexts + back button |
| FR-012 / US5 | R-07, R-08, R-11, R-15 | Session validity/renewal tests (14 d + 1 min, 13 d, hourly write) + Playwright `/__test__/session/age` + device markers |
| FR-013 / US4-1 | R-03, R-09 | Vitest state machine + Playwright close/Decline |
| FR-014 / US4-2 | R-03, R-09 | AuthController provider-error tests + Playwright Fail |
| FR-015 / US4-3 | R-03 | Vitest `window.open → null` + Playwright init-script override |
| FR-016, SC-006 | R-09, R-16 | Catalog-coverage test + axe + live-region assertions |
| FR-017 | R-03, R-04 | AuthController tests: state mismatch, replay, > 10 min, missing attempt; Vitest second press focuses popup |
| FR-018, SC-008 | R-10 | SignInMonitor tests (11 → 1, 10 → 0, cancels 0, re-arm) |
| FR-019, SC-002 | R-02, R-13 | Full Playwright suite on `e2e` build; `production_build_test.exs`; image 404 check |
| FR-020 | R-14 | ExUnit not-configured path + boot log test; quickstart § 6 |
| FR-021 | R-10, contracts/observability.md | CaptureLog PII test over every outcome |

## Project Structure

### Documentation (this feature)

```text
specs/002-google-sign-in/
├── spec.md              # Feature spec (specify + clarify)
├── plan.md              # This file
├── research.md          # Phase 0 output (R-01 … R-16)
├── data-model.md        # Phase 1 output
├── quickstart.md        # Phase 1 output
├── contracts/           # Phase 1 output
│   ├── http-routes.md
│   ├── ui-screens.md
│   ├── observability.md
│   └── identity-provider.md
├── checklists/requirements.md
└── tasks.md             # Phase 2 output (/speckit-tasks, not created here)
```

### Source Code (repository root)

Existing directories from 001-skeleton; *(new)* marks files this feature creates, *(changed)* files it modifies.

```text
mix.exs, mix.lock                 # (changed) add {:req, "~> 0.5"}
config/
├── config.exs                    # (changed) Accounts/SignInMonitor defaults, Oban Cron plugin
├── dev.exs, test.exs             # (changed) simulated_google: true, identity_provider: SimulatedGoogle
├── e2e.exs                       # (new) import prod.exs + simulator + test_routes (R-13)
├── prod.exs                      # (changed) logger metadata allow-list (event, outcome, alert, count, window_seconds)
└── runtime.exs                   # (changed) prod-like envs = [:prod, :e2e]; optional GOOGLE_CLIENT_ID/SECRET
lib/guitar_ritual/
├── application.ex                # (changed) SignInMonitor, SimulatedGoogle.Store (flagged), credentials log
├── clock.ex                      # (new) R-11
├── accounts.ex                   # (new) context: sign_in_with_identity, sessions, display_name
└── accounts/                     # (new)
    ├── user.ex, user_session.ex, scope.ex
    ├── identity_provider.ex      #   behaviour (contracts/identity-provider.md)
    ├── google.ex                 #   real adapter (Req)
    ├── simulated_google.ex       #   compiled only with simulated_google (+ store)
    ├── sign_in_monitor.ex        #   R-10
    └── workers/prune_sessions.ex #   Oban cron
lib/guitar_ritual_web/
├── endpoint.ex                   # (changed) session encryption_salt
├── router.ex                     # (changed) pipelines, auth routes, gated live_session, simulator/test routes
├── user_auth.ex                  # (new) plugs + on_mount (R-08)
├── return_to.ex                  # (new) R-09
├── components/
│   ├── layouts.ex                # (changed) frame takes current_scope; popup layout
│   ├── layouts/root.html.heex    # (changed) body data-user-id
│   └── account_menu.ex           # (new) R-12
├── controllers/
│   ├── page_controller.ex        # (changed) sign_in assigns return_to/outcome, COOP header
│   ├── page_html/sign_in.html.heex   # (changed) button, statements, notices
│   ├── auth_controller.ex, auth_html.ex, auth_html/outcome.html.heex   # (new)
│   ├── session_controller.ex     # (new) DELETE /sign-out
│   ├── simulated_google_controller.ex + html  # (new, flagged)
│   └── test_support_controller.ex             # (new, test_routes only)
└── live/                         # (changed) plan/practice/exercises pass current_scope to Layouts.frame
priv/
├── gettext/                      # (changed) default.pot + pt_BR default.po keys (R-16)
├── repo/migrations/              # (new) create_users, create_user_sessions
└── static/images/google-g.svg    # (new) brand mark
assets/
├── css/app.css                   # (changed) brand button, notices, account menu
├── js/app.ts                     # (changed) init sign_in, pageshow bfcache reload
├── js/sign_in.ts                 # (new) R-03 state machine
├── js/session_owner.ts           # (new) R-15
└── test/sign_in.test.ts, test/session_owner.test.ts   # (new)
test/
├── guitar_ritual/accounts_test.exs, accounts/*_test.exs, production_build_test.exs   # (new)
├── guitar_ritual_web/return_to_test.exs, controllers/auth_controller_test.exs,
│   controllers/session_controller_test.exs, live/user_auth_test.exs, live/account_menu_test.exs  # (new)
├── guitar_ritual_web/live/frame_test.exs, controllers/page_controller_test.exs  # (changed) sign in first; button now present
└── support/conn_case.ex          # (changed) register_and_sign_in helper
e2e/
├── support/auth.ts               # (new) signIn() via simulator popup, ageSession()
└── tests/                        # (new) google-sign-in, restricted, account-menu, sign-in-failures, session-expiry specs;
                                  # (changed) sign-in.spec.ts (button now expected), frame/keyboard/a11y/layout specs sign in first
scripts/
├── e2e/start_prod.sh             # (changed) MIX_ENV=e2e
└── release/build_image.sh        # (changed) assert simulator 404 on the prod image
docs/operations/
├── production-config.md          # (changed) GOOGLE_CLIENT_ID/SECRET, redirect URI
└── go-live-runbook.md            # (changed) manual: create OAuth client, verify real popup in Chrome/Firefox/Safari
```

**Structure Decision**: Keep the single Phoenix project at the repository root established by 001-skeleton. Domain code goes into a new `GuitarRitual.Accounts` context under `lib/guitar_ritual/accounts/`; web concerns into `lib/guitar_ritual_web/` (controllers, components, `user_auth.ex`); client code into `assets/js/`; tests into the existing `test/`, `assets/test/` and `e2e/tests/` trees. No new top-level project or service.

## Complexity Tracking

No constitution violations. Recorded assumptions and rejected alternatives (headless plan, no human to ask):

| Decision / assumption | Why | Simpler or alternative option rejected because |
|---|---|---|
| New Mix env `e2e` (prod config + simulator) for Playwright (R-13) | FR-019 forbids the simulator in production builds, but the 001 suite runs on a production-mode build | Build-time env flag inside `prod.exs` would make the simulator "selectable by configuration"; running Playwright on `dev` loses HTTPS/digest/secure-cookie coverage |
| Hand-rolled OIDC + PKCE with `Req` instead of a library (R-01) | One provider, only `req` added (AGENTS.md HTTP client), full control of popup outcome page and simulator seam | Ueberauth/Assent add dependencies and redirect-centric flows; Google's JS button is a third-party script (forbidden) |
| ID-token signature not verified with JWKS; claims validated after a direct TLS token-endpoint call (R-01) | Permitted by OIDC Core § 3.1.3.7; removes key caching | JWKS verification adds an outbound call and rotation logic with no security gain for a code obtained over TLS with PKCE |
| Attempt stored in encrypted session cookie, not a table (R-04) | "Most recent per device" = this browser's cookie | A table needs a device id, cleanup job and a write per press |
| Missing name stored as `NULL`, rendered as catalog key `account.default_name` (R-06) | Keeps the text translatable for wave 005 | Storing the pt-BR literal freezes language into data |
| `return_to` carried as a query parameter, not the session (R-09) | LiveView `on_mount` cannot write the cookie session; one mechanism for HTTP and LiveView | Two mechanisms (session for HTTP, query for LiveView) double the attack surface |
| Popup "closed" detection gated on opener focus; late success overrides a shown cancel (R-03) | Google's COOP can make `popup.closed` read true early | Pure polling risks false cancels; real-Google behaviour verified manually before go-live (documented) |
| In-memory failure window (R-10) | One node per constitution; exact and cheap | DB counting adds writes during an incident; losing the window on restart only delays an alert |
| Simulator screen text not in the catalog | Dev/test-only tool, not product UI, absent from prod builds | Translating test tooling adds keys no user sees; it is excluded from the catalog-coverage test by path |
