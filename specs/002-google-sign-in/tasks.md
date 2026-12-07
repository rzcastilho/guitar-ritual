---

description: "Task list for Google Sign-In (002-google-sign-in)"
---

# Tasks: Google Sign-In

**Input**: Design documents from `/specs/002-google-sign-in/`

**Prerequisites**: plan.md, spec.md, research.md (R-01 … R-16), data-model.md, contracts/ (http-routes, identity-provider, observability, ui-screens), quickstart.md

**Tests**: Included. plan.md (constitution check, "Server domain logic has automated tests") and spec FR-019 require every scenario to be verifiable automatically against the simulated Google, so each story carries ExUnit, Vitest and Playwright tasks.

**Organization**: Tasks are grouped by user story so each can be implemented and tested independently. Paths follow the single Phoenix project at the repository root (plan.md "Source Code"). Run `mix precommit` before handover (AGENTS.md).

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies on incomplete tasks)
- **[Story]**: US1…US5 (spec.md user stories); Setup, Foundational and Polish carry none
- Constrained fields cite `data-model.md` and `Entity.field`; constraints are not restated unless a task narrows them

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: Dependency, configuration and environment scaffolding

- [X] T001 Add `{:req, "~> 0.5"}` to `deps` in `mix.exs` and run `mix deps.get` so `mix.lock` pins `req` and its transitive deps (plan.md "Primary Dependencies")
- [X] T002 [P] Add configuration defaults in `config/config.exs`: `GuitarRitual.Accounts` (`:session_inactivity`, `:session_renew_after`, `:attempt_ttl`), `GuitarRitual.Accounts.SignInMonitor` (`:threshold`, `:window`), `:identity_provider` = `GuitarRitual.Accounts.Google`, `:simulated_google` = false, `:test_routes` = false, and the `Oban.Plugins.Cron` entry for `GuitarRitual.Accounts.Workers.PruneSessions` once daily (values per data-model.md § 6)
- [X] T003 [P] Set `simulated_google: true`, `identity_provider: GuitarRitual.Accounts.SimulatedGoogle` in `config/dev.exs`; additionally `test_routes: true` in `config/test.exs` (R-02, R-13)
- [X] T004 [P] Create `config/e2e.exs` that imports `prod.exs` then enables `simulated_google`, `identity_provider: SimulatedGoogle` and `test_routes` (R-13); update `config/runtime.exs` so prod-like envs are `[:prod, :e2e]` and read optional `GOOGLE_CLIENT_ID` / `GOOGLE_CLIENT_SECRET` into `GuitarRitual.Accounts.Google` config without raising when unset (R-14)
- [X] T005 [P] Extend the logger metadata allow-list in `config/prod.exs` with `event`, `outcome`, `alert`, `count`, `window_seconds` (contracts/observability.md "Allowed fields")
- [X] T006 [P] Point `scripts/e2e/start_prod.sh` at `MIX_ENV=e2e` and keep `scripts/check.sh` running the e2e suite against it (R-13)
- [X] T007 [P] Add the Google "G" brand mark `priv/static/images/google-g.svg` (R-16)

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Persistence, identity, session and routing primitives that every story needs

**⚠️ CRITICAL**: No user story work can begin until this phase is complete

- [X] T008 Generate with `mix ecto.gen.migration create_users` and fill `priv/repo/migrations/*_create_users.exs`: columns, unique index `users_provider_provider_uid_index` and check constraint `users_photo_url_https` exactly as `data-model.md` `User.provider`, `User.provider_uid`, `User.name`, `User.email`, `User.photo_url`, `User.locale`, `User.last_access_at`, `User.id`
- [X] T009 Generate with `mix ecto.gen.migration create_user_sessions` and fill `priv/repo/migrations/*_create_user_sessions.exs` per `data-model.md` `UserSession.user_id` (cascade FK), `UserSession.token_hash` (unique), `UserSession.last_active_at` and the `(user_id)` / `(last_active_at)` indexes
- [X] T010 [P] Create `lib/guitar_ritual/accounts/user.ex` (`GuitarRitual.Accounts.User`) with `identity_changeset/2`: cast only `name`, `email`, `photo_url`; programmatic `provider`, `provider_uid`, `locale`, `last_access_at`; validations and constraint names per `data-model.md` `User.email`, `User.name`, `User.photo_url`, `User.provider_uid`, `User.locale`
- [X] T011 [P] Create `lib/guitar_ritual/accounts/user_session.ex` (`GuitarRitual.Accounts.UserSession`) per `data-model.md` `UserSession.token_hash`, `UserSession.last_active_at` (no `updated_at`)
- [X] T012 [P] Create `lib/guitar_ritual/accounts/scope.ex` (`%Scope{user, session_id}`, `Scope.for_session/…`) per data-model.md § 4
- [X] T013 [P] Create `lib/guitar_ritual/clock.ex` with `Clock.utc_now/0` reading an overridable source so tests can age sessions (R-11)
- [X] T014 [P] Create `lib/guitar_ritual/accounts/identity_provider.ex` behaviour with the `attempt`, `identity`, `failure` types and the `authorize_url/2`, `exchange/3` callbacks (contracts/identity-provider.md)
- [X] T015 Create `lib/guitar_ritual/accounts.ex` context: `sign_in_with_identity/1` (R-06 normalisation: trim/truncate name, https-only photo, missing email/`sub` → `{:error, :account_error}`; atomic upsert on `[:provider, :provider_uid]` replacing `name`, `email`, `photo_url`, `last_access_at`, `updated_at`, per data-model.md "Upsert on sign-in"), `create_session/1` (random 32-byte token, store SHA-256 per `data-model.md` `UserSession.token_hash`), `fetch_scope_by_token/1` (validity + renewal per data-model.md § 2, ≤ 1 write/hour, deletes expired row on sight), `delete_session/1`, `display_name/1` (R-06, R-07, R-05)
- [X] T016 [P] Create `lib/guitar_ritual_web/return_to.ex` with `ReturnTo.sanitize/1` rejecting absolute, `//`, `/\`, encoded variants, `/`, `/sign-out`, `/auth/…`, and non-internal paths (R-09, FR-008)
- [X] T017 Create `lib/guitar_ritual_web/user_auth.ex`: `fetch_current_scope` plug (reads `"user_token"`, calls `Accounts.fetch_scope_by_token/1`), `redirect_if_authenticated`, `require_authenticated` (flash `:restricted`, `302 /?return_to=…` for GET, `no-store, private` + `pragma: no-cache`), `on_mount(:require_authenticated)` with per-event re-validation, `log_in_user/…`, `log_out_user/…` (R-08, contracts/http-routes.md "Pipelines")
- [X] T018 Update `lib/guitar_ritual_web/endpoint.ex` with the session `encryption_salt` (R-04) and `lib/guitar_ritual_web/router.ex`: add `fetch_current_scope` to `:browser`, `:redirect_if_authenticated`, `:require_authenticated`, `:auth_json` pipelines and move `/plan`, `/practice`, `/exercises` into a `live_session` with `on_mount: {UserAuth, :require_authenticated}` (leave `/terms`, `/privacy`, `/offline`, `/health` public)
- [X] T019 Update `lib/guitar_ritual_web/components/layouts.ex` so `Layouts.frame` takes a required `current_scope` attr, add `Layouts.popup`, and have `lib/guitar_ritual_web/components/layouts/root.html.heex` set `data-user-id` on `<body>` when a scope exists (R-15, ui-screens § 5); pass `current_scope` from `lib/guitar_ritual_web/live/plan_live.ex`, `practice_live.ex`, `exercises_live.ex` and `frame_hooks.ex`
- [X] T020 [P] Add `register_and_sign_in/1` / `log_in_user` helpers to `test/support/conn_case.ex` and a `user_fixture` in `test/support/` (plan.md "Source Code")
- [X] T021 Update existing tests that now require sign-in: `test/guitar_ritual_web/live/frame_test.exs` and the frame/navigation tests under `test/guitar_ritual_web/` (sign in first)
- [X] T022 [P] Write `test/guitar_ritual_web/return_to_test.exs` table test (`//`, `/\`, `https:`, `javascript:`, encoded, `/sign-out`, `/auth/*`, valid internal paths with query)
- [X] T023 [P] Write `test/guitar_ritual/accounts_test.exs`: first sign-in creates one account with only the fields in `data-model.md` `User.name`, `User.email`, `User.photo_url`, `User.provider`, `User.provider_uid`, `User.locale`; re-sign-in matches by provider + `User.provider_uid` and refreshes values; changed email does not create a second account; 20 parallel upserts → 1 row (SC-004); photo `http://` / missing → nil; name missing → nil; email/`sub` missing → error with no rows
- [X] T024 [P] Write `test/guitar_ritual/accounts/session_test.exs`: last active 14 d + 1 min → invalid and row deleted, 13 d → valid and renewed, second request within the hour → no write, token stored only as hash (`data-model.md` `UserSession.token_hash`, `UserSession.last_active_at`)

**Checkpoint**: Foundation ready — migrations run (`mix ecto.migrate`), `mix test` for the files above passes

---

## Phase 3: User Story 1 - First sign-in with Google and landing on the Plan (Priority: P1) 🎯 MVP

**Goal**: A visitor presses "Sign in with Google", confirms in a popup (simulated Google in dev/test/e2e) and lands on the Plan without a manual reload, with an account holding name, email and photo.

**Independent Test**: Against the simulated Google, open `/`, press `#google-sign-in`, Continue in the popup, and verify landing on `/plan` and one `users` row (quickstart § 4 US1).

### Tests for User Story 1

- [X] T025 [P] [US1] Write `test/guitar_ritual/accounts/google_test.exs` with `Req.Test` stubs: token OK; 4xx/5xx/timeout → `:provider_error`; bad `iss`/`aud`/`exp`/`iat`/`nonce` → `:rejected`; not configured → `{:error, :not_configured}`; request body contains PKCE verifier and no tokens are retained (contracts/identity-provider.md)
- [X] T026 [P] [US1] Write the success and attempt-validation rows of `test/guitar_ritual_web/controllers/auth_controller_test.exs`: `/auth/google` stores the attempt and redirects with `code_challenge_method=S256`, `state`, `nonce`, `prompt=select_account`; callback success inserts user + session, renews the session, sets `user_token` and `live_socket_id`; state mismatch, replay, attempt older than 10 min, missing attempt → `failed` with no DB writes (data-model.md § 3)
- [X] T027 [P] [US1] Write `test/guitar_ritual_web/controllers/page_controller_test.exs` updates: `GET /` contains `#google-sign-in` as the only `button` in `main`, `#social-only`, `#data-used`, `#sign-in-notice` live region, `#terms-link`, `#privacy-link`, COOP header; signed in → `302 /plan` (FR-002, FR-008)
- [X] T028 [P] [US1] Write `assets/test/sign_in.test.ts` (Vitest + happy-dom) for the state machine in ui-screens § 3: idle → waiting, success message → navigate to `destination`, origin and shape filtering, `isSafeInternalPath` table, cross-tab BroadcastChannel success, second press focuses the open popup (FR-017)
- [X] T029 [P] [US1] Write `e2e/support/auth.ts` (`signIn()` driving the simulator popup, `ageSession()`) and `e2e/tests/google-sign-in.spec.ts`: US1-1 popup → `/plan` without reload, US1-3/4 repeat sign-in keeps one account and shows updated data, edge cases omit picture / insecure picture / omit name (`#account-name` is present, non-empty and not the email; exact text is covered against the `account.default_name` catalog entry in T048) / omit email (`#notice-failed`, no account)
- [X] T030 [P] [US1] Write the email-exposure test in `test/guitar_ritual_web/live/account_menu_test.exs` skeleton asserting no route or `/auth/status` response contains the email outside `#account-email` (FR-006, SC-007); finish assertions in T048

### Implementation for User Story 1

- [X] T031 [P] [US1] Create `lib/guitar_ritual/accounts/google.ex` (`GuitarRitual.Accounts.Google`): `authorize_url/2`, `exchange/3` with `Req` (`receive_timeout: 10_000`, `retry: false`), ID-token claim validation, token discard, `{:error, :not_configured}` when credentials unset (R-01, contracts/identity-provider.md)
- [X] T032 [P] [US1] Create `lib/guitar_ritual/accounts/simulated_google.ex` plus its store, compiled only when `Application.compile_env(:guitar_ritual, :simulated_google)` is true; `exchange/3` rejects unknown/redeemed codes and PKCE mismatches (R-02)
- [X] T033 [US1] Start the simulator store in `lib/guitar_ritual/application.ex` only when the flag is set (T032)
- [X] T034 [US1] Create `lib/guitar_ritual_web/controllers/auth_controller.ex`, `auth_html.ex` and `auth_html/outcome.html.heex` (`GET /auth/google`, `GET /auth/google/callback`, `GET /auth/status`): attempt per `data-model.md` § 3 fields `SignInAttempt.state` (43 chars), `SignInAttempt.verifier` (86 chars, PKCE S256), `SignInAttempt.nonce` (43 chars), `SignInAttempt.return_to` (sanitised) and `SignInAttempt.started_at` (600 s `attempt_ttl`) stored under `"sign_in_attempt"`, removed before exchange, constant-time `state` compare, `Layouts.popup` page with `#sign-in-outcome`, `#sign-in-outcome-text`, `#sign-in-outcome-continue`, `no-store` and COOP headers, sanitised `return_to` (R-01, R-03, R-04, contracts/ui-screens.md § 2)
- [X] T035 [US1] Add routes in `lib/guitar_ritual_web/router.ex`: `/auth/google`, `/auth/google/callback`, `/auth/status` (`:auth_json`), and the simulator routes gated by `compile_env` (contracts/http-routes.md)
- [X] T036 [P] [US1] Create `lib/guitar_ritual_web/controllers/simulated_google_controller.ex` + HTML (flagged): consent screen with the selectors `#simulated-google-form`, `#sim-sub`, `#sim-name`, `#sim-email`, `#sim-picture`, `#sim-omit-*`, `#sim-continue`, `#sim-decline`, `#sim-fail`, `#sim-tamper-state`, `#sim-reuse-code` (ui-screens § 4)
- [X] T037 [US1] Update `lib/guitar_ritual_web/controllers/page_controller.ex` and `page_html/sign_in.html.heex`: Google-branded `#google-sign-in` button with `data-label-initial`, `data-label-retry`, `data-return-to`, `#google-sign-in-label`, `#social-only`, `#data-used`, empty `#sign-in-notice` region, COOP header, `redirect_if_authenticated` (R-16, ui-screens § 1)
- [X] T038 [P] [US1] Add Gettext keys (`sign_in.button`, `sign_in.social_only`, `sign_in.data_used`, `sign_in.popup.working`, `sign_in.popup.continue`, `account.default_name`, …) to `priv/gettext/default.pot` and `priv/gettext/pt_BR/LC_MESSAGES/default.po` (R-16); keep `catalog_coverage_test.exs` green
- [X] T039 [P] [US1] Add brand button, notice and popup styles to `assets/css/app.css` (≥ 44 px targets, visible focus, reduced motion)
- [X] T040 [US1] Create `assets/js/sign_in.ts` (state machine, `window.open`, `BroadcastChannel("guitar-ritual-auth")`, `postMessage`, `/auth/status` check, `isSafeInternalPath`) and register it in `assets/js/app.ts` (R-03); make the outcome page post `SignInOutcomeMessage` and close the popup
- [X] T041 [US1] Add the `pageshow` bfcache reload in `assets/js/app.ts` (R-15 / FR-011 back button)
- [X] T042 [US1] Write the success-path logging in `lib/guitar_ritual_web/controllers/auth_controller.ex` (`event=sign_in`, `outcome=success`, `user_id` only, contracts/observability.md)

**Checkpoint**: US1 independently demonstrable — sign in via simulator reaches `/plan`; `mix test`, `npm --prefix assets test`, and `google-sign-in.spec.ts` pass

---

## Phase 4: User Story 2 - Restricted areas and return to the intended screen (Priority: P1)

**Goal**: Internal screens are reachable only when signed in; a signed-out visitor is sent to `/` with the restricted notice and lands back on the screen they wanted after signing in.

**Independent Test**: Signed out, open `/practice` → `/` with `#notice-restricted`; sign in → `/practice`; opening `/` signed in → `/plan` (quickstart § 4 US2).

### Tests for User Story 2

- [X] T043 [P] [US2] Write `test/guitar_ritual_web/live/user_auth_test.exs`: each frame route signed out → `302 /?return_to=…` with flash `restricted`; `no-store, private` + `pragma: no-cache` headers; LiveView mount, reconnect and per-event re-validation after the session row is deleted; public pages reachable signed in/out (FR-007, FR-008)
- [X] T044 [P] [US2] Write `e2e/tests/restricted.spec.ts`: US2-1/2/3 gated redirect and return, malicious `return_to` values fall back to `/plan`, US2-4/5 direct sign-in and signed-in `/` redirect

### Implementation for User Story 2

- [X] T045 [US2] Carry `return_to` end to end: the sign-in controller reads and sanitises it into `data-return-to`, `/auth/google?return_to=` stores it in the attempt (`data-model.md` `SignInAttempt.return_to`), the callback's `data-destination` and `sign_in.ts` fallback use it (R-09) in `lib/guitar_ritual_web/controllers/page_controller.ex`, `auth_controller.ex` and `assets/js/sign_in.ts`
- [X] T046 [US2] Render `#notice-restricted` from flash `:restricted` in `lib/guitar_ritual_web/controllers/page_html/sign_in.html.heex` and add `sign_in.notice.restricted` to `priv/gettext/default.pot` and `priv/gettext/pt_BR/LC_MESSAGES/default.po`
- [X] T047 [US2] Verify `lib/guitar_ritual_web/user_auth.ex` sets `no-store, private` on every frame LiveView dead render and disconnects sockets on revoked sessions (R-08, R-15)

**Checkpoint**: US1 + US2 both work independently

---

## Phase 5: User Story 3 - Account menu and sign-out (Priority: P2)

**Goal**: Every internal screen shows an account menu (photo, name); opening it shows photo, name, email, provider and "Sign out"; sign-out revokes only this browser's session.

**Independent Test**: Sign in, open the menu, close it by trigger, outside click and Esc, then sign out and confirm internal addresses redirect to sign-in (quickstart § 4 US3).

### Tests for User Story 3

- [X] T048 [P] [US3] Complete `test/guitar_ritual_web/live/account_menu_test.exs`: panel contents and IDs (`#account-menu-trigger`, `#account-menu-panel`, `#account-photo`/`#account-photo-placeholder`, `#account-name`, `#account-email`, `#account-provider`, `#sign-out`), missing name → `#account-name` text equals `Gettext.dgettext(GuitarRitualWeb.Gettext, "default", "account.default_name")` (compare against the catalog entry, never a literal), email only in `#account-email` across all routes (FR-006, FR-009, FR-010)
- [X] T049 [P] [US3] Write `test/guitar_ritual_web/controllers/session_controller_test.exs`: `DELETE /sign-out` deletes only this session row, broadcasts `"disconnect"`, drops the cookie, redirects `/` without flash, idempotent when signed out, CSRF protected, logs `event=sign_out` with user id only
- [X] T050 [P] [US3] Write `e2e/tests/account-menu.spec.ts`: close three ways, sign-out, other tab redirected on next interaction, two browser contexts (sign-out in one leaves the other), back button shows sign-in only (US3-1…6), axe with the menu open

### Implementation for User Story 3

- [X] T051 [P] [US3] Create `lib/guitar_ritual_web/components/account_menu.ex` (disclosure pattern, `aria-expanded`, `JS` commands, `phx-click-away`, Esc closes and refocuses, `referrerpolicy="no-referrer"` avatar, placeholder icon `hero-user-circle`) and render it in `Layouts.frame` (R-12, ui-screens § 5)
- [X] T052 [US3] Create `lib/guitar_ritual_web/controllers/session_controller.ex` (`DELETE /sign-out`), add the route in `lib/guitar_ritual_web/router.ex`, and implement `UserAuth.log_out_user/…` broadcast on `live_socket_id` (R-08)
- [X] T053 [P] [US3] Add Gettext keys `account.menu.open`, `account.provider.google`, `account.sign_out` to `priv/gettext/default.pot` and `priv/gettext/pt_BR/LC_MESSAGES/default.po`; add menu styles to `assets/css/app.css`

**Checkpoint**: US1–US3 work independently

---

## Phase 6: User Story 4 - Sign-in problems are explained and recoverable (Priority: P2)

**Goal**: Canceled, failed and blocked outcomes each show an announced, code-free notice and a retry; counted failures alert the team exactly once per spike; production boots without Google credentials.

**Independent Test**: Against the simulated Google trigger close/Decline, Fail and a blocked window, verify each message and that a retry then succeeds (quickstart § 4 US4).

### Tests for User Story 4

- [X] T054 [P] [US4] Write `test/guitar_ritual/accounts/sign_in_monitor_test.exs`: 11 counted failures in 15 min → one error-level `sign_in_failure_spike`, 10 → none, cancels never count, re-arm after a full quiet window (SC-008, data-model.md § 5)
- [X] T055 [P] [US4] Extend `test/guitar_ritual_web/controllers/auth_controller_test.exs`: every outcome row of data-model.md § 3 (decline → canceled uncounted; provider error, adapter not configured → `provider_error`; missing email → `account_error`, no writes), plus a CaptureLog test that no persona email/name/`sub`/picture appears in logs (FR-021)
- [X] T056 [P] [US4] Extend `assets/test/sign_in.test.ts`: `window.open → null` → blocked, closed popup with focus → `/auth/status` → canceled, failed message → failed, retry label changes, notice exclusivity, focus never moved
- [X] T057 [P] [US4] Write `e2e/tests/sign-in-failures.spec.ts`: US4-1 close/Decline, US4-2 Fail, US4-3 init-script `window.open` → `null`, US4-4 retry succeeds, tampered state/reused code → `#notice-failed`, `POST /__test__/sign-in-failures` smoke, axe with each notice visible and `role=status` assertions
- [X] T058 [P] [US4] Write `test/guitar_ritual/production_build_test.exs` (prod config has no simulator/test routes, FR-019) and the not-configured path test: boot log contains exactly one `google_credentials_missing` error and `/health`, `/terms` still respond (FR-020)

### Implementation for User Story 4

- [X] T059 [US4] Create `lib/guitar_ritual/accounts/sign_in_monitor.ex` (GenServer with `:queue` window and `armed?` per data-model.md § 5, one alert with `alert: true`, `count`, `window_seconds`) and add it to the supervision tree in `lib/guitar_ritual/application.ex` (R-10)
- [X] T060 [US4] Wire outcome counting and `event=sign_in` logging for every outcome (allow-listed metadata only) into `lib/guitar_ritual_web/controllers/auth_controller.ex` (contracts/observability.md)
- [X] T061 [US4] Log `google_credentials_missing` once at boot in prod-like builds in `lib/guitar_ritual/application.ex` when credentials are unset (R-14, FR-020)
- [X] T062 [US4] Add hidden notice templates `#notice-canceled`, `#notice-failed`, `#notice-blocked`, support `?outcome=canceled|failed` (popup-as-tab fallback) in `lib/guitar_ritual_web/controllers/page_html/sign_in.html.heex` and `page_controller.ex`, and the outcome handling in `assets/js/sign_in.ts` (ui-screens § 1)
- [X] T063 [P] [US4] Add Gettext keys for the canceled, failed, blocked notices and retry label to `priv/gettext/default.pot` and `priv/gettext/pt_BR/LC_MESSAGES/default.po`; add notice styles to `assets/css/app.css`
- [X] T064 [P] [US4] Create `lib/guitar_ritual_web/controllers/test_support_controller.ex` with `POST /__test__/sign-in-failures` and its `test_routes`-gated route in `lib/guitar_ritual_web/router.ex` (contracts/http-routes.md)

**Checkpoint**: US1–US4 work independently

---

## Phase 7: User Story 5 - Session expiry returns the user to where they were (Priority: P3)

**Goal**: A session idle for 14 days ends on the next interaction with the restricted notice, and signing in again returns to the same screen; device data is untouched.

**Independent Test**: Sign in, age the session past the limit, click a menu link, verify the redirect with the notice, sign in, and verify return to the same screen (quickstart § 4 US5).

### Tests for User Story 5

- [X] T065 [P] [US5] Write `assets/test/session_owner.test.ts` (owner id from `body[data-user-id]`, never cleared on expiry, different owner detection) (R-15)
- [X] T066 [P] [US5] Extend `test/guitar_ritual_web/live/user_auth_test.exs`: expired session mid-LiveView → redirect with `return_to` of the current screen, `event=session_expired` log with user id only; add a test for `lib/guitar_ritual/accounts/workers/prune_sessions.ex`
- [X] T067 [P] [US5] Write `e2e/tests/session-expiry.spec.ts`: `POST /__test__/session/age minutes=20161` then a menu link → `/` with restricted notice; re-sign-in returns to the same screen; IndexedDB + localStorage markers intact with the same `data-user-id` (US5-1/2/4)

### Implementation for User Story 5

- [X] T068 [US5] Add to `lib/guitar_ritual_web/controllers/test_support_controller.ex` (created in T064) the action for `POST /__test__/session/age` (subtract minutes from `UserSession.last_active_at` per data-model.md and `User.last_access_at`) and its `test_routes`-gated route in `lib/guitar_ritual_web/router.ex`
- [X] T069 [US5] Ensure expiry detection on HTTP and LiveView (mount, reconnect, event) deletes the row, logs `session_expired`, and redirects to `/?return_to=<current path>` with the restricted flash in `lib/guitar_ritual_web/user_auth.ex` (R-08, FR-012)
- [X] T070 [P] [US5] Create `lib/guitar_ritual/accounts/workers/prune_sessions.ex` (Oban worker deleting rows by `UserSession.last_active_at` beyond the inactivity limit, R-07)
- [X] T071 [P] [US5] Create `assets/js/session_owner.ts` exposing the owner id for later offline-queue code and initialise it from `assets/js/app.ts` (R-15)

**Checkpoint**: All user stories independently functional

---

## Phase 8: Polish & Cross-Cutting Concerns

- [X] T072 [P] Update e2e specs `e2e/tests/sign-in.spec.ts` (button now expected) and sign in first in `frame.spec.ts`, `keyboard.spec.ts`, `a11y.spec.ts`, `layout.spec.ts`, `motion.spec.ts`, `performance.spec.ts` using `e2e/support/auth.ts`
- [X] T073 [P] Add the simulator-404 assertion to `scripts/release/build_image.sh` (`GET /__simulated_google/authorize` → 404 on the prod image, FR-019)
- [X] T074 [P] Document `GOOGLE_CLIENT_ID`, `GOOGLE_CLIENT_SECRET`, redirect URI `https://<PHX_HOST>/auth/google/callback` in `docs/operations/production-config.md`, and the manual real-Google verification (Chrome/Firefox/Safari) plus the `sign_in_failure_spike` monitoring rule in `docs/operations/go-live-runbook.md`
- [X] T075 Run `mix gettext.extract --merge`, confirm `catalog_coverage_test.exs` passes (simulator screen excluded by path)
- [X] T076 Run `scripts/check.sh` (format, compile with warnings as errors, gettext, ExUnit, tsc, Vitest, Playwright on the `e2e` build) and walk through quickstart §§ 1–6
- [X] T077 Run `mix precommit` and fix every pending issue

---

## Dependencies & Execution Order

- **Phase 1 → Phase 2 → stories**: Setup first; Foundational blocks all stories.
- **US1 (P1)** starts after Phase 2; it is the MVP and supplies the real sign-in that US2–US5 e2e tests use.
- **US2 (P1)** depends on Phase 2 gating (T017/T018) and US1's `auth_controller`/`sign_in.ts` for the e2e return path (T045 edits files from US1).
- **US3 (P2)** needs a signed-in user (US1) and `Layouts.frame` from T019.
- **US4 (P2)** extends US1's controller, template and `sign_in.ts` (T060, T062 follow T034, T037, T040).
- **US5 (P3)** needs US2's gate and US3's menu (menu link click in the e2e scenario).
- **Polish** after all desired stories.
- Within a story: tests first (expect failure), then context/adapter, controllers, UI, then integration.

### Parallel opportunities

- Phase 1: T002–T007 after T001.
- Phase 2: T010–T014, T016, T020, T022–T024 are in separate files; T015 follows T010–T014; T017 follows T015/T016; T018, T019 follow T017.
- US1: T025–T030 together; T031, T032, T036, T038, T039 together; T034 after T031/T032; T040 after T038/T039 are independent of server work.
- US3 and US4 can proceed in parallel after US1 (different files except shared `auth_controller.ex` and `sign_in.html.heex`, edited in US4 only).

### Parallel example: User Story 1

```text
T025 google_test.exs      T026 auth_controller_test.exs   T028 sign_in.test.ts
T031 google.ex            T032 simulated_google.ex        T036 simulated_google_controller.ex
```

## Implementation Strategy

- **MVP**: Phases 1–3 (US1) — a working simulated sign-in landing on `/plan`; stop and validate with `google-sign-in.spec.ts`.
- **Increment 2**: US2 (gating + return) completes the P1 value; ship P1 together.
- **Increment 3**: US3 and US4 (can overlap), then US5.
- Validate after each checkpoint with the story's Independent Test and `mix test`; finish with Polish gates T076–T077.
