---

description: "Task list for 066 Sign in with Email"
---

# Tasks: Sign in with Email

**Input**: Design documents from `/specs/066-email-sign-in/`

**Prerequisites**: plan.md, spec.md (US1..US8, FR-001..FR-037), research.md (R-01..R-16), data-model.md, contracts/ (http-routes, email, contexts), quickstart.md

**Tests**: Included. plan.md (Technical Context) and quickstart.md "Automated checks" require ExUnit, `Oban.Testing`, LiveView and Playwright coverage, and the constitution requires automated tests for server domain logic. Browser specs are run only with `npm --prefix e2e run test:only -- <pattern>`; the full suite is never run (AGENTS.md). Final gate: `scripts/check.sh fast` plus the targeted `test:only` runs.

**Organization**: grouped by user story (US1..US8 from spec.md). Design-doc paths are relative to `specs/066-email-sign-in/`. `data-model.md <table>.<column>` is the citation for a constrained field (the canonical rule lives there; tasks do not restate it, they only name additions).

## Format: `[ID] [P?] [Story] Description`

- **[P]**: can run in parallel (different files, no dependency on an incomplete task)
- **[Story]**: US1..US8, only in user-story phases
- New routes: `POST /sign-in/email`, `GET /sign-in/email/sent`, `GET|POST /auth/email/open`, `GET /account/name`, test route `POST /__test__/sign-in/links/age` (contracts/http-routes.md). Their screen-registry and conformance-audit tasks are T071 and T072.

## Path Conventions

Phoenix app: server `lib/fretmonk/`, `lib/fretmonk_web/`; client `assets/js/`; tests `test/`, `e2e/tests/`; design docs `docs/system-design/`; texts `priv/gettext/{en,pt_BR}/LC_MESSAGES/default.po` (+ `default.pot`). New browser specs are named `e2e/tests/sign-in-email-*.spec.ts`: they match the `account` project's `sign-in.*` pattern in `e2e/playwright.config.ts`, so no `e2e/groups.json` change is expected (T075 verifies).

---

## Phase 1: Setup

**Purpose**: confirm the baseline and create the migration shell.

- [X] T001 Read `lib/fretmonk/accounts.ex`, `lib/fretmonk/accounts/user.ex`, `lib/fretmonk_web/user_auth.ex`, `lib/fretmonk_web/return_to.ex`, `lib/fretmonk_web/client_address.ex`, `lib/fretmonk/reminders/{mailer,email,fake_mailbox,not_configured}.ex`, `lib/fretmonk/reminders/workers/`, `lib/fretmonk_web/controllers/{page_controller,reminder_off_controller,test_support_controller}.ex` and `assets/js/sign_in.ts`; run `mix test test/fretmonk/accounts test/fretmonk/accounts_test.exs test/fretmonk_web/controllers/auth_controller_test.exs test/fretmonk_web/live/user_auth_test.exs` to record a green baseline (no file change).
- [X] T002 Generate the migration with `mix ecto.gen.migration add_email_sign_in` (never hand-name the file) in `priv/repo/migrations/`.

---

## Phase 2: Foundational (blocking prerequisites)

**Purpose**: schema, address rule, config and the account changesets every story uses. No story can start before this phase.

**⚠️ CRITICAL**: complete before Phase 3+.

- [X] T003 Fill the migration from T002 per data-model.md §§ 1–3: create `email_sign_in_links` (`id` uuid PK, `email`, `token_hash`, `device_hash`, `return_to`, `locale`, `inserted_at`, `expires_at`; unique index `email_sign_in_links_email_index` on `email`, unique index on `token_hash` where not null, index on `expires_at`) and `email_sign_in_requests` (`id` bigserial, `kind` with the check constraint, `key_hash`, `inserted_at`; index `(key_hash, inserted_at)`), and the partial functional index `users_google_email_lower_index` on `users (lower(btrim(email))) WHERE provider = 'google'`. Column types, nullability and lengths follow data-model.md `email_sign_in_links.email`, `email_sign_in_links.token_hash`, `email_sign_in_links.device_hash`, `email_sign_in_links.return_to`, `email_sign_in_links.locale`, `email_sign_in_links.inserted_at`, `email_sign_in_links.expires_at`, `email_sign_in_requests.kind`, `email_sign_in_requests.key_hash`, `email_sign_in_requests.inserted_at`; no change to `users` columns. Run `mix ecto.migrate` and `mix test test/fretmonk/migrations_test.exs`.
- [X] T004 [P] Create `lib/fretmonk/accounts/email_address.ex` with `normalize/1 :: {:ok, String.t()} | :error` (trim, downcase, format and 254-byte limit per research.md R-09 and spec FR-005; no `+` or dot folding), per contracts/contexts.md. Rule source: data-model.md `users.provider_uid` (for email accounts the normalized address).
- [X] T005 [P] Add ExUnit `test/fretmonk/accounts/email_address_test.exs`: trim and lower case, 254-byte boundary (accepted at 254, refused at 255), no `@`, two `@`, empty local part, whitespace/control characters, domain without dot, empty label, Unicode domain refused, non-binary input → `:error`.
- [X] T006 [P] Create `lib/fretmonk/accounts/email_sign_in_link.ex` and `lib/fretmonk/accounts/email_sign_in_request.ex` (Ecto schemas, `binary_id` for the link, `:string` types, `utc_datetime`, no field cast from params; `Ecto.Enum` or string guard for `kind`) matching data-model.md §§ 2–3: `email_sign_in_links.email`, `email_sign_in_links.token_hash`, `email_sign_in_links.device_hash`, `email_sign_in_links.return_to`, `email_sign_in_links.locale`, `email_sign_in_links.inserted_at`, `email_sign_in_links.expires_at`, `email_sign_in_requests.kind`, `email_sign_in_requests.key_hash`, `email_sign_in_requests.inserted_at`.
- [X] T007 Extend `lib/fretmonk/accounts/user.ex`: add `:email` to the `provider` enum (`users.provider`), add `email_account_changeset/2` (sets `provider`, `provider_uid`, `email`, `locale`, `last_access_at` on the struct, nothing cast; `users.provider_uid`, `users.email`, `users.locale`) and `display_name_changeset/2` (casts only `:name`, trims, required, graphemes length and the email-shaped refusal per `users.name`; plain text only, Principle IV). Google changeset and `Accounts.sign_in_with_identity/2` stay byte-for-byte unchanged (FR-037).
- [X] T008 [P] Add ExUnit `test/fretmonk/accounts/user_email_test.exs`: `email_account_changeset/2` fields and unique `(provider, provider_uid)` conflict; `display_name_changeset/2` accepts 1 and 60 graphemes, trims, refuses empty, 61, `a@b.co`, `x@y.z`-shaped values and accepts a name with `@` and no dot after it (boundary of the rule in `users.name`), counts graphemes not bytes.
- [X] T009 Add configuration: in `config/config.exs` `config :fretmonk, Fretmonk.Accounts.EmailSignIn` (`link_ttl`, `resend_after`, `per_address_per_hour`, `per_place_per_hour`, `message_stream`, `from_email` per contracts/contexts.md "Configuration"), Oban queue `sign_in: 5` next to `reminders: 5`, the `PruneSignInRecords` cron entry `*/15 * * * *`, and `"token"` and `"email"` in `:phoenix, :filter_parameters` (R-13); in `config/runtime.exs` `SIGN_IN_FROM_EMAIL` → `REMINDER_FROM_EMAIL` → `no-reply@<host>`, `SIGN_IN_MESSAGE_STREAM` (default `outbound`), and reword the existing boot warning for a missing `POSTMARK_SERVER_TOKEN` to name sign-in links too (logged once, prod still boots, FR-032); in `config/test.exs` the test values. `mix compile` and `mix test test/fretmonk/reminders_test.exs` stay green. _(Phase 2 note: the `PruneSignInRecords` crontab line is not added yet — Oban refuses to boot a crontab worker it cannot load, which would break dev, e2e and prod until T063 creates the worker; T063 adds the line.)_
- [X] T010 Add `Fretmonk.Accounts.SignInEmail.build/2` in `lib/fretmonk/accounts/sign_in_email.ex` per contracts/email.md (envelope, Postmark stream and tracking off, HTML and text bodies with identical content, `https://<host>/auth/email/open?token=<token>`, only terms and privacy as other links, no display name, `Gettext.with_locale` from the link row's `locale`, no exclamation marks); add its strings (`sign_in_email.*`, PT and EN) to `priv/gettext/{en,pt_BR}/LC_MESSAGES/default.po`, then `mix gettext.extract --merge`.
- [X] T011 [P] Add ExUnit `test/fretmonk/accounts/sign_in_email_test.exs`: one button link, the 15-minute sentence, the ignore sentence, terms and privacy as the only other links, `en-US` and `pt-BR` bodies, identical structure for any address, no `!`, Postmark options (`message_stream`, `TrackOpens: false`, `TrackLinks: "None"`), no `List-Unsubscribe`.
- [X] T012 Update `lib/fretmonk_web/return_to.ex` so `sanitize/1` also rejects `/sign-in` prefixes (`/sign-in/…`) and `/account/name` (contracts/http-routes.md "ReturnTo"); add cases to the existing `ReturnTo` test (find it with `grep -rl ReturnTo test/`) for those two plus the unchanged rejections (absolute, protocol-relative, malformed, `/sign-in`, `/sign-out`).

**Checkpoint**: migrated schema, address rule, changesets, config, message builder ready.

---

## Phase 3: User Story 1 — Return to my account with an emailed link (P1) 🎯 MVP

**Goal**: an existing email account asks for a link on `/sign-in`, opens it in the same browser and is signed in at the destination or the Plan.

**Independent Test**: with an existing email account, open a restricted address signed out, request a link, read the captured message, open its link in the same browser: signed in at the restricted address (quickstart "Browser: return with a link").

### Tests for User Story 1

- [X] T013 [P] [US1] Add ExUnit `test/fretmonk/accounts/email_sign_in_test.exs` (first part): `request_link/2` with an existing address returns `{:ok, :queued}`, upserts one link row with `token_hash` NULL and a `link_id`-only Oban job (`assert_enqueued`, args hold no address or token), newer request replaces the row (older token stops matching, FR-009), `return_to` saved sanitized, `expires_at` = request + 15 minutes; `peek/1` read-only; `consume/2` for an existing email account returns `{:signed_in, user, return_to}`, deletes the row, updates `last_access_at`, second call → `:expired`; two concurrent `consume/2` calls with one token → one `{:signed_in, …}` (`Task.async_stream`, SC-003).
- [X] T014 [P] [US1] Add ExUnit `test/fretmonk/accounts/workers/deliver_sign_in_link_test.exs` (with `Oban.Testing.perform_job`): sends one message to the normalized address and writes `token_hash` (only the SHA-256, the raw token only inside the message), a retry after a temporary mailer error writes a fresh hash and only the newest token matches, link row gone → `:ok` and nothing sent, `expires_at` passed → `{:cancel, :expired}`, Postmark 406/300 → `{:cancel, :rejected}`, `NotConfigured` adapter → temporary error, log lines carry only `event`/`outcome` (`ExUnit.CaptureLog`, FR-031), backoff `min(5·2^(n-1), 60)`.
- [X] T015 [P] [US1] Add ExUnit `test/fretmonk_web/controllers/email_sign_in_controller_test.exs` (first part): `POST /sign-in/email` accepted → `303` `/sign-in/email/sent`, session holds `"email_link_device"` and `"email_request"`, `no-store` header; `GET /sign-in/email/sent` renders `#email-sent` with no address on the page, without `"email_request"` → `303` `/sign-in`; signed-in browser is redirected by `redirect_if_authenticated`.
- [X] T016 [P] [US1] Add ExUnit `test/fretmonk_web/controllers/email_link_controller_test.exs` (first part): `GET /auth/email/open?token=` same device + existing email account → session created and `302` to the saved `return_to` (re-sanitized) or `/plan`; signed-in browser → `302` without consuming the link (FR-018); response carries `referrer-policy: no-referrer`, `x-robots-tag: noindex`, `cache-control: no-store, private`.
- [X] T017 [P] [US1] Add Playwright `e2e/tests/sign-in-email-return.spec.ts` (US1 scenarios 1–4): create an email account through a test fixture (an existing e2e helper or `/__test__` seam; if none exists, add the minimal seam to `lib/fretmonk_web/controllers/test_support_controller.ex` with its router line under `:test_routes`), open `/plan` signed out, request, read the message from `GET /__test__/reminders/mailbox`, open the link in the same context → lands on `/plan` signed in; restricted-destination variant; session survives a browser restart within 14 days (reuse the `session-expiry.spec.ts` technique); "Sign out" ends only that session and `/sign-in` offers both ways again.

### Implementation for User Story 1

- [X] T018 [US1] Create `lib/fretmonk/accounts/email_sign_in.ex` with `request_link/2` (format via `EmailAddress.normalize/1` → upsert link row `INSERT … ON CONFLICT (email) DO UPDATE` + `Oban.insert` of `DeliverSignInLink` in one `Repo.transaction`; `return_to` via `ReturnTo.sanitize/1`; `device_hash`, `locale`, `expires_at = now + link_ttl` from config; limits are added in T062), `peek/1`, and `consume/2` (`DELETE … WHERE token_hash = $1 AND expires_at > now() RETURNING *`, then the existing-email-account branch of R-06 step 1: sign in and update `last_access_at`; other branches added in T031 and T047). Types per contracts/contexts.md. Uses `email_sign_in_links.email`, `email_sign_in_links.token_hash`, `email_sign_in_links.device_hash`, `email_sign_in_links.return_to`, `email_sign_in_links.locale`, `email_sign_in_links.expires_at`; raw token = 32 random bytes URL-safe Base64, only SHA-256 stored (R-02).
- [X] T019 [US1] Create `lib/fretmonk/accounts/workers/deliver_sign_in_link.ex` (queue `:sign_in`, `max_attempts: 20`, backoff, `unique: [keys: [:link_id], …]`, args `%{"link_id" => id}`) per contracts/email.md "Delivery rules" and R-03/R-04: per attempt check `expires_at`, generate the token, write `token_hash` (`UPDATE … WHERE id = $1 AND expires_at > now()`), build with `SignInEmail.build/2`, send through `Fretmonk.Reminders.Mailer` with the sign-in sender and stream from T009, map results as in the contract table, log `event=sign_in_link outcome=…` only.
- [X] T020 [US1] Create `lib/fretmonk_web/email_sign_in_session.ex` (small shared helper not in plan.md's tree, used by both controllers): `put_request/3` writes the session keys of data-model.md § 4 (`"email_link_device"` nonce of 16 bytes + `at`, `"email_request"` address + `sent_at`), `same_device?/2` (hash of the nonce equals `device_hash`, `at` under 15 minutes), `drop/1` (cleared when sign-in renews the session). Add ExUnit `test/fretmonk_web/email_sign_in_session_test.exs`.
- [X] T021 [US1] Create `lib/fretmonk_web/controllers/email_sign_in_controller.ex` with `create/2` (accepted path only: `EmailSignIn.request_link/2` with `place` from `FretmonkWeb.ClientAddress` formatted by `:inet.ntoa/1`, `locale` from the detected interface language, `device_hash`, `return_to`; store session keys; `303` `/sign-in/email/sent`; `resend=true` reads the address from the session, missing → `303` `/sign-in?email=focus`) and `sent/2`, plus `email_sign_in_html.ex` and `email_sign_in_html/sent.html.heex` (`#email-sent` `role="status"` region, `#email-use-another` link to `/sign-in?email=focus` keeping `return_to`, `#email-send-again` form with `resend=true`, no address on the page). Controller-rendered, built from the sign-in layout (03 §19, 02 §1 and §8). Add routes to `lib/fretmonk_web/router.ex` (`POST /sign-in/email`, `GET /sign-in/email/sent`, pipelines `:browser` + `:redirect_if_authenticated`). `no-store, private` on both responses.
- [X] T022 [US1] Create `lib/fretmonk_web/controllers/email_link_controller.ex` with `open/2` for the two cases of this story: signed-in browser → `302` peeked `return_to` (re-sanitized) or `/plan` without consuming (FR-018); live token and `same_device?` → `EmailSignIn.consume/2` then `UserAuth.log_in_user/2` (14-day session, session renewed, `drop/1`), `302` destination or `/plan`. Dead tokens and other devices are added in T040 and T052. Add `GET /auth/email/open` to the router (pipeline `:browser`, no `:redirect_if_authenticated`), set `referrer-policy: no-referrer`, `x-robots-tag: noindex`, `cache-control: no-store, private`. Log only `event`, `outcome`, `user_id` (FR-031).
- [X] T023 [US1] Extend the sign-in screen (`lib/fretmonk_web/controllers/page_controller.ex`, `page_html/sign_in.html.heex`): below the unchanged Google part add `#sign-in-divider` ("or"), `#email-sign-in-form` (`POST /sign-in/email`, CSRF, hidden `return_to`), `#email-sign-in-address` (`type="email"`, `autocomplete="email"`, visible label, kept value), `#email-sign-in-explain` (no password, once, 15 minutes, never shown to others), `#email-sign-in-submit` ("Send me a link", the card's one accent fill), hidden `#notice-email-offline` (`role="alert"` region); `email=focus` gives the field `autofocus`; the restricted notice and destination apply to both ways (FR-004). Use the `<.input>` component. Google markup, ids and COOP header untouched (FR-037).
- [X] T024 [P] [US1] Extend `assets/js/sign_in.ts`: on submit of `#email-sign-in-form` with `navigator.onLine === false`, cancel the post, reveal `#notice-email-offline` and keep the typed address (FR-002); do not touch the Google popup code. Add Vitest `assets/test/sign_in_email.test.ts`. Add new sign-in card styles (`assets/css/app.css`, tokens only, no `@apply`, reduced motion respected).
- [X] T025 [US1] Add every US1 string in PT and EN (field label, explanation, button, divider, offline notice, "Check your email" text, "Use another address", "Send again") to `priv/gettext/{en,pt_BR}/LC_MESSAGES/default.po`, `mix gettext.extract --merge`; run `mix test test/fretmonk_web/catalog_parity_test.exs test/fretmonk_web/catalog_coverage_test.exs test/fretmonk_web/controllers/page_controller_test.exs`.
- [X] T026 [US1] Run `mix test test/fretmonk/accounts test/fretmonk_web/controllers` and `npm --prefix e2e run test:only -- sign-in-email-return sign-in-screen google-sign-in restricted`; fix findings.

**Checkpoint**: an existing email account can sign in with a link. MVP is not complete until US2 (nobody can start with email without it).

---

## Phase 4: User Story 2 — Create my account with a new address (P1)

**Goal**: a new address's link creates exactly one account and leads to the display-name step, which gates every signed-in screen until a valid name is saved.

**Independent Test**: request and open a link for an address with no account, check the only reachable signed-in screen is the name step, save a valid name, check the menu and a published plan show the name and never the address.

### Tests for User Story 2

- [X] T027 [P] [US2] Extend `test/fretmonk/accounts/email_sign_in_test.exs`: `consume/2` for an address with no account → `{:created, user, return_to}` with `provider: :email`, `provider_uid` = `email` = normalized address, `locale` = the detected language, `name` nil, `Metrics.record(id, :account_created, date)` once (no method recorded); two concurrent first sign-ins of one address (two links cannot exist, so race `consume/2` against a second account insert path) → exactly one `users` row (FR-022); existing account keeps its locale. Cite `users.provider_uid`, `users.email`, `users.locale`, `users.name`.
- [X] T028 [P] [US2] Add ExUnit `test/fretmonk_web/live/display_name_live_test.exs`: `#display-name-form` / `#display-name-input` / `#display-name-save`; empty, 61-grapheme and `a@b.co` values show the inline error and save nothing; a valid name saves and `push_navigate`s to the sanitized `return_to` or `/plan`; a user whose name is not pending is sent on; `#sign-out` is the only other action; name rendered as plain text (a `<b>` in the name is escaped).
- [X] T029 [P] [US2] Extend `test/fretmonk_web/live/user_auth_test.exs` and `test/fretmonk_web/controllers/email_link_controller_test.exs`: pending account on `require_authenticated` plug routes (including `export_download`, `account_delete`) → `302 /account/name?return_to=<sanitized GET path>`; `on_mount(:require_authenticated)` halts with the same redirect; `mount_current_scope` and public controllers (`/`, `/gallery`, `/terms`, `/privacy`, public plan page) render as a visitor; JSON pipelines (`practice_json`, `auth_json` except `/auth/status`) answer `403 {"error":"name_required"}`; `redirect_if_authenticated` → `/plan` → name step; first link use → `302 /account/name?return_to=…`.
- [X] T030 [P] [US2] Add Playwright `e2e/tests/sign-in-email-new-account.spec.ts` (US2 scenarios 1–5): first link opens the name step; `/progress`, `/plan`, `/account/export`-equivalent and account deletion all lead back to it with only "Sign out" offered; `/` and `/gallery` render as a visitor; invalid names (empty, 61 characters, shaped like an address) refused with the screen saying what to fix; valid name lands on the destination; the menu shows the name and a published plan shows the name and never the address (create the plan through the existing e2e publish helpers); two tabs opening the two links in turn → one account; abandoned step: a new link returns to the same step.

### Implementation for User Story 2

- [X] T031 [US2] Extend `EmailSignIn.consume/2` in `lib/fretmonk/accounts/email_sign_in.ex` with the creation branch (R-06 step 3): insert `User.email_account_changeset/2` with `on_conflict: :nothing, conflict_target: [:provider, :provider_uid]`, re-read by the pair, `Metrics.record/3` only when this call inserted it, return `{:created, user, return_to}`; database failure → `{:error, :account_error}` logged as outcome `account_error`. Fields per data-model.md `users.provider`, `users.provider_uid`, `users.email`, `users.locale`, `users.name`; nothing beyond them is stored (FR-019).
- [X] T032 [US2] Add `display_name_pending?/1`, `change_display_name/2` and `save_display_name/2` (scoped by `Scope`, uses `User.display_name_changeset/2`) to `lib/fretmonk/accounts.ex`, per contracts/contexts.md; check `Accounts.display_name/1` and every caller that reads `user.name` tolerate `nil` for a pending account (menu accessible name, export, welcome intro) and fix the ones that do not; extend `test/fretmonk/accounts_test.exs`.
- [X] T033 [US2] Implement the name gate in `lib/fretmonk_web/user_auth.ex` per contracts/http-routes.md "Name gate": `require_authenticated/2` and `on_mount(:require_authenticated)` redirect a pending scope to `/account/name?return_to=<sanitized current GET path>` (skipped on the name step's own route and `DELETE /sign-out`); `mount_current_scope` and public controllers assign `current_scope: nil` for a pending user; JSON pipelines that resolve a scope answer `403 {"error":"name_required"}`; `redirect_if_authenticated` unchanged (lands on `/plan`, then the gate).
- [X] T034 [US2] Create `lib/fretmonk_web/live/display_name_live.ex` (`FretmonkWeb.DisplayNameLive`, `/account/name`, `phx-change="validate"` / `phx-submit="save"`, `to_form` from `Accounts.change_display_name/2`, field `#display-name-input` label "Display name" with the hint "Other people see it on plans you publish. Your email is never shown.", `#display-name-save`, inline error through `<.input>`, announcements without moving focus, `push_navigate` to the sanitized `return_to` or `/plan`) and `Layouts.name_step` in `lib/fretmonk_web/components/layouts.ex` (brand lockup and `#sign-out` only, `DELETE /sign-out`). Add `live_session :name_step` with `on_mount: [{UserAuth, :require_authenticated}]` (gate skipped for this route) to `lib/fretmonk_web/router.ex`. Built from 02 §3 and §1, 04 forms.
- [X] T035 [US2] Update `EmailLinkController.open/2` (`lib/fretmonk_web/controllers/email_link_controller.ex`): `{:created, …}` → log in, `302 /account/name?return_to=…`; `{:signed_in, user, …}` whose name is pending → same redirect; `{:error, :account_error}` → `200` page with the generic sign-in failure notice (`login.failed.*`) and a link to `/sign-in`, outcome `account_error`.
- [X] T036 [US2] Add US2 strings (name step heading, label, hint, errors, save, the failure page) in PT and EN to `default.po` and run `mix gettext.extract --merge`; run `mix test test/fretmonk_web/live/display_name_live_test.exs test/fretmonk_web/live/user_auth_test.exs test/fretmonk_web/controllers/email_link_controller_test.exs test/fretmonk/accounts` and `npm --prefix e2e run test:only -- sign-in-email-new-account sign-in-email-return`; fix findings.

**Checkpoint**: US1 + US2 = MVP (a new person can start with email, an existing one can return).

---

## Phase 5: User Story 3 — Understand a link that no longer works (P1)

**Goal**: a used, expired, replaced, malformed or invented link shows one page with a working "Send me another link".

**Independent Test**: open a link twice, after 15 minutes, and an older link after a newer one; every time the same page and a working offer.

### Tests for User Story 3

- [X] T037 [P] [US3] Extend `test/fretmonk_web/controllers/email_link_controller_test.exs`: used, aged past `expires_at`, replaced, malformed, empty and missing `token` all → `200` with `#email-link-expired`, `#email-link-send-another` → `/sign-in?link=expired`, byte-identical bodies for every case (US3 scenario 5, FR-017), no address or account in the body, nobody signed in.
- [X] T038 [P] [US3] Extend `test/fretmonk_web/controllers/test_support_controller_test.exs` for `POST /__test__/sign-in/links/age`: `{"seconds": n}` moves `inserted_at` and `expires_at` of every link row and `inserted_at` of every request row back by `n`; 404 when `:test_routes` is not compiled (as the existing mailbox routes).
- [X] T039 [P] [US3] Add Playwright `e2e/tests/sign-in-email-expired.spec.ts` (US3 scenarios 1–5): reused link, aged link (`/__test__/sign-in/links/age` with 901 s), replaced link (two requests; the 60-second rule means age the first by 61 s between them), invented link — same heading and action; pressing "Send me another link" lands on `/sign-in?link=expired` with the info notice in `#sign-in-notice` and the email field focused; the newer link still works.

### Implementation for User Story 3

- [X] T040 [US3] Add the dead-token branch to `EmailLinkController.open/2` (no live row, or `consume/2` → `:expired`): `200` `#email-link-expired` page (h1 "This link has expired or was already used", action `#email-link-send-another` → `/sign-in?link=expired`), in `lib/fretmonk_web/controllers/email_link_controller.ex`, `email_link_html.ex` and `email_link_html/expired.html.heex` (02 §5 panel, §6.5 link, §8). The page never says which reason applies and shows no address.
- [X] T041 [US3] Handle `link=expired` on `/sign-in` in `lib/fretmonk_web/controllers/page_controller.ex` and `page_html/sign_in.html.heex`: info notice "That link no longer works. Ask for a new one below." in `#sign-in-notice` and `autofocus` on `#email-sign-in-address`.
- [X] T042 [US3] Add `POST /__test__/sign-in/links/age` in `lib/fretmonk_web/controllers/test_support_controller.ex` and in the `:test_routes` block of `lib/fretmonk_web/router.ex` (pipeline `:health_json`); compiled out of prod like the mailbox routes.
- [X] T043 [US3] Add US3 strings (expired heading, text, action, `link=expired` notice) in PT and EN, `mix gettext.extract --merge`; run the three test files above and `npm --prefix e2e run test:only -- sign-in-email-expired`; fix findings.

**Checkpoint**: P1 stories complete.

---

## Phase 6: User Story 4 — Never end up with two accounts for one person (P2)

**Goal**: a link for an address held only by a Google account creates nothing, signs nobody in and offers "Continue with Google"; an email account always wins.

**Independent Test**: with a Google account whose stored email is `a@example.com`, request and open a link for that address; no account added, nobody signed in, "Continue with Google" offered.

### Tests for User Story 4

- [X] T044 [P] [US4] Extend `test/fretmonk/accounts/email_sign_in_test.exs`: Google account with stored email `  A@Example.com ` and address `a@example.com` → `{:google_account, return_to}`, link row deleted, no `users` row added; both an email and a Google account hold the address → `{:signed_in, email_user, _}` (FR-020 wins); no `+`/dot folding (`a+x@…` does not match); second use → `:expired` (US4 scenario 5). Cite `users.provider`, `users.email`.
- [X] T045 [P] [US4] Extend `test/fretmonk_web/controllers/email_link_controller_test.exs`: Google-held address, same device → `200` `#email-link-google-account` with `#google-sign-in` labelled "Continue with Google", `data-return-to`, header `cross-origin-opener-policy: same-origin-allow-popups`, nobody signed in; with both accounts present the page is not shown.
- [X] T046 [P] [US4] Add Playwright `e2e/tests/sign-in-email-google-account.spec.ts` (US4 scenarios 1–5): create the simulated Google account (existing simulated-provider flow of `google-sign-in.spec.ts`), sign out, request the link in upper case with spaces, open it → page and "Continue with Google" runs the normal popup flow to the saved destination; no account added (`/__test__` count seam or the export of the signed-in account); then the same link again → expired page.

### Implementation for User Story 4

- [X] T047 [US4] Add the Google-held branch to `EmailSignIn.consume/2` in `lib/fretmonk/accounts/email_sign_in.ex` (R-06 step 2, after the email-account check and before creation): `from u in User, where: u.provider == :google and fragment("lower(btrim(?))", u.email) == ^address` (served by `users_google_email_lower_index`), return `{:google_account, return_to}` with the row already consumed; creates nothing; `Accounts.sign_in_with_identity/2` untouched (FR-037).
- [X] T048 [US4] Render the Google-account page: `EmailLinkController` branch plus `email_link_html/google_account.html.heex` (h1 "This address signs in with Google", explanatory text, the existing Google button markup `#google-sign-in` labelled "Continue with Google" with `data-return-to`; `cross-origin-opener-policy: same-origin-allow-popups`, R-12). Confirm `assets/js/sign_in.ts` binds the popup flow on this page's `#google-sign-in` (extend the init guard only if needed; add a Vitest case in `assets/test/sign_in_email.test.ts`).
- [X] T049 [US4] Add US4 strings in PT and EN, `mix gettext.extract --merge`; run `mix test test/fretmonk/accounts test/fretmonk_web/controllers/email_link_controller_test.exs test/fretmonk_web/controllers/auth_controller_test.exs` and `npm --prefix e2e run test:only -- sign-in-email-google-account google-sign-in`; fix findings.

---

## Phase 7: User Story 5 — Sign in on a different device from the one that asked (P2)

**Goal**: any browser other than the requesting one shows a confirmation page and is signed in only after pressing the button; loading never uses the link.

**Independent Test**: ask in one browser, open in another: not signed in until the button; reload leaves the link usable; the asking browser is not signed in.

### Tests for User Story 5

- [X] T050 [P] [US5] Extend `test/fretmonk_web/controllers/email_link_controller_test.exs`: no session nonce, wrong nonce and nonce older than 15 minutes each → `200` `#email-link-confirm` (`#email-link-confirm-form` with hidden `token`, `#email-link-confirm-submit`, `#email-link-leave` → `/`), no address or name in the body, link row still present and no account lookup after two GETs; `POST /auth/email/open` with a live token signs in that browser only (an account is created, or the existing one opened, or the Google page shown); dead token → expired page; signed-in browser → redirect without consuming.
- [X] T051 [P] [US5] Add Playwright `e2e/tests/sign-in-email-other-device.spec.ts` (US5 scenarios 1–4): context A requests, context B (`browser.newContext()`) opens the link → confirmation page, reload twice, still not signed in; press the button → B signed in at the destination and A not; a cookie-less context counts as another device; "Not now" goes to `/` signed out and the link still works in A within its time.

### Implementation for User Story 5

- [X] T052 [US5] Add the other-device branch to `EmailLinkController.open/2` (live token, `same_device?` false → `200` `#email-link-confirm` after the read-only `peek/1`, no account lookup, FR-016) and `confirm/2` for `POST /auth/email/open` (consume → same resolution as T022/T035/T048; the requesting browser's session is never touched), in `lib/fretmonk_web/controllers/email_link_controller.ex`, `email_link_html/confirm.html.heex` (02 §5 panel and §1, h1 "Sign in on this device?"); add the `POST /auth/email/open` route in `lib/fretmonk_web/router.ex`. Share the resolution code between `open` and `confirm` in one private function.
- [X] T053 [US5] Add US5 strings in PT and EN, `mix gettext.extract --merge`; run the controller test and `npm --prefix e2e run test:only -- sign-in-email-other-device sign-in-email-return`; fix findings.

---

## Phase 8: User Story 6 — Same answer for every address (P2)

**Goal**: the screen after asking is identical for every well-formed address; a malformed address is refused with nothing sent.

**Independent Test**: request a link for an address with an account and one without; compare the screens element by element, in both languages.

### Tests for User Story 6

- [X] T054 [P] [US6] Extend `test/fretmonk_web/controllers/email_sign_in_controller_test.exs`: `POST /sign-in/email` for a known email address, a Google-held address and an unknown address → identical `303` target and byte-identical `/sign-in/email/sent` body (SC-004), a message queued for each (FR-007); malformed, empty, missing and 255-byte values → `422`, `/sign-in` re-rendered with the field error ("Enter a valid email address") and the typed value kept, nothing written (no link row, no job, no request row).
- [X] T055 [P] [US6] Add Playwright `e2e/tests/sign-in-email-neutral.spec.ts` (US6 scenarios 1–3): accessible-tree and visible-text comparison of the sent screen for an account address and a new address in English and Portuguese; a malformed address shows the error with the value kept and sends nothing (mailbox empty); the offline case (`context.setOffline(true)`) shows `#notice-email-offline` and keeps the address.

### Implementation for User Story 6

- [X] T056 [US6] Add the invalid-address path to `EmailSignInController.create/2` in `lib/fretmonk_web/controllers/email_sign_in_controller.ex` (`{:error, :invalid_address}` → `422`, re-render `/sign-in` through `PageController`'s template with the field error on `#email-sign-in-address` and the kept value; announce through the existing `role="alert"` region without moving focus) and make `sent.html.heex` the single template for every accepted address (no conditional on account existence). Order is format → limits → queue (spec clarify).
- [X] T057 [US6] Add US6 strings (invalid-address error) in PT and EN, `mix gettext.extract --merge`; run the controller test and `npm --prefix e2e run test:only -- sign-in-email-neutral`; fix findings.

---

## Phase 9: User Story 7 — Too many requests are refused with a clear message (P2)

**Goal**: the sixth link per address per hour, the twenty-first per place per hour and any link within 60 seconds of the previous one for the address are refused with a plain wait message, identical for every address; limit records hold no address or place and are pruned.

**Independent Test**: ask for 6 links for one address in an hour and 21 from one place; the extra requests send nothing and show the message.

### Tests for User Story 7

- [X] T058 [P] [US7] Extend `test/fretmonk/accounts/email_sign_in_test.exs`: 5 accepted per address then the 6th → `{:error, {:throttled, seconds}}` writing nothing; 21st from one place across different addresses refused; second request within 60 s refused and after aging 61 s accepted; only accepted requests write rows (refused and malformed write nothing, so a refused person is not locked out longer); longest wait wins and `wait_text_parts/1` rounds up (minutes rounded up and never 0, seconds when under 60); `key_hash` is the HMAC and holds neither address nor IP (compare against `Plug.Crypto.KeyGenerator`-derived key; the raw value never appears in the table); concurrent requests for one address never exceed 5 rows (advisory lock, `Task.async_stream`); values come from config. Cite `email_sign_in_requests.kind`, `email_sign_in_requests.key_hash`, `email_sign_in_requests.inserted_at`.
- [X] T059 [P] [US7] Add ExUnit `test/fretmonk/accounts/workers/prune_sign_in_records_test.exs`: request rows older than one hour and link rows past `expires_at` are removed, younger ones kept; the cron entry exists in the Oban config; prune returns `{links, requests}`.
- [X] T060 [P] [US7] Extend `test/fretmonk_web/controllers/email_sign_in_controller_test.exs`: refusal → `429`, `/sign-in` re-rendered with `#notice-email-throttled` in `#sign-in-alert` ("Too many links were asked for…" in minutes or seconds with plural forms), value kept, identical body for an address with and without an account; `resend=true` refusal re-renders the sent state with the notice; `#email-send-again` is disabled with `data-wait-seconds` while the 60-second rule applies.
- [X] T061 [P] [US7] Add Playwright `e2e/tests/sign-in-email-limits.spec.ts` (US7 scenarios 1–5): six requests for one address (age by 61 s between them via `/__test__/sign-in/links/age`; the sixth is refused with the minutes wording and nothing new in the mailbox), 21 requests from one place with different addresses, "Send again" disabled with a visible seconds countdown and enabled after the wait, identical refusal screens for an account address and an unknown address under the same limit, after aging past an hour a request is accepted again.

### Implementation for User Story 7

- [X] T062 [US7] Add the limits to `EmailSignIn.request_link/2` in `lib/fretmonk/accounts/email_sign_in.ex` per R-07: inside the existing transaction take `pg_advisory_xact_lock` on the address key hash then the place key hash (fixed order), count rows in the last hour per key, read the latest address row for the 60-second rule, refuse with `{:throttled, wait_seconds}` (longest wait; nothing written) or insert the two request rows with the link and the Oban job; `key_hash = HMAC-SHA256(limiter_key, kind <> ":" <> value)` with `limiter_key` derived from `secret_key_base` by `Plug.Crypto.KeyGenerator` (salt `"email sign-in limits"`); add `wait_text_parts/1` and `prune/1`. Fields: `email_sign_in_requests.kind`, `email_sign_in_requests.key_hash`, `email_sign_in_requests.inserted_at`. The key helper is also what `erase_for_address/1` (T070) uses, so expose it as one private-to-context function.
- [X] T063 [US7] Create `lib/fretmonk/accounts/workers/prune_sign_in_records.ex` (cron worker on the `default` queue, calls `EmailSignIn.prune/1`, logs only counts) and confirm the crontab entry added in T009 points at it.
- [X] T064 [US7] Handle `{:error, {:throttled, seconds}}` in `EmailSignInController.create/2`: `429`, re-render `/sign-in` (or the sent state when `resend=true`) with `#notice-email-throttled` in `#sign-in-alert` using `wait_text_parts/1` and Gettext plurals (`ngettext`) for minutes and seconds, value kept, nothing written; update `sent.html.heex` with the disabled "Send again" (`data-wait-seconds`, visible "Send again in %{count} s", `role="status"` announcement that does not move focus). The countdown seconds come from the session's `"email_request"` `sent_at` and the configured `resend_after`.
- [X] T065 [P] [US7] Extend `assets/js/sign_in.ts` with the "Send again" countdown (decrements `data-wait-seconds`, enables the button at 0, respects reduced motion, no focus move) and Vitest cases in `assets/test/sign_in_email.test.ts`.
- [X] T066 [US7] Add US7 strings (refusal in minutes and seconds with plural forms in PT and EN, "Send again in %{count} s") to `default.po`, `mix gettext.extract --merge`; run the three test files above, `npm --prefix assets test -- sign_in_email` and `npm --prefix e2e run test:only -- sign-in-email-limits sign-in-email-neutral`; fix findings.

---

## Phase 10: User Story 8 — Everything else works as with Google (P2)

**Goal**: an email account signs out, stays signed in, exports, deletes (erasing its links and limit rows) and has the same tier, limits and reminders as a Google account.

**Independent Test**: with an email account export the data (method and address present); delete it; a later link for the address starts a new account at the name step.

### Tests for User Story 8

- [X] T067 [P] [US8] Extend `test/fretmonk/accounts/delete_account_test.exs` and `test/fretmonk/data_export_test.exs`: deleting an email account also deletes the `email_sign_in_links` row whose `email` is its address and the `address` request rows keyed by the HMAC of that address (rows of other addresses untouched), an unused link then shows the expired page, a later link starts a new account (`:created`); the export has `sign_in_provider = "email"`, `email` and `name`; reminders for an email account go to `users.email` under the existing eligibility rules (`test/fretmonk/reminders_test.exs` case); `Fretmonk.Entitlements` gives the same tier and limits for `:email` and `:google` providers.
- [X] T068 [P] [US8] Extend `test/fretmonk_web/live/account_menu_test.exs`: an email account's menu shows the neutral photo placeholder named by the display name, the name, its own address, "Email" and "Sign out"; a Google account's menu is unchanged.
- [X] T069 [P] [US8] Add Playwright `e2e/tests/sign-in-email-account-parity.spec.ts` (US8 scenarios 1–4): menu shows "Email" and the address, export download contains the method and address, account deletion erases the account and a new link for the address ends at the name step, an address never appears on a published plan page or the gallery read by another context.

### Implementation for User Story 8

- [X] T070 [US8] Implement `EmailSignIn.erase_for_address/1` (link row + `address` request rows by the HMAC key helper of T062) in `lib/fretmonk/accounts/email_sign_in.ex` and call it inside the transaction of `Accounts.delete_account/1` in `lib/fretmonk/accounts.ex` for `provider: :email` accounts (address from `users.email`; the normalized form from `EmailAddress.normalize/1`); in `lib/fretmonk_web/components/account_menu.ex` show `gettext("account.provider.email")` when `user.provider == :email` (add the string in PT and EN); verify `lib/fretmonk/data_export.ex` writes the provider and address for `:email` and change it only if the test fails. Run the three ExUnit files above and `npm --prefix e2e run test:only -- sign-in-email-account-parity account-menu account-delete data-export`; fix findings.

---

## Phase 11: Polish & cross-cutting

- [X] T071 [P] Update the design docs in the same change (FR-036, Principle VIII): `docs/system-design/06-screens.md` registry rows for `/sign-in/email/sent`, `/auth/email/open` (confirmation, expired and Google-account states) and `/account/name` (status "Deviations recorded" or "Conformant" per the table's meaning, compositions as in plan.md "Screens touched", no picture), the `/sign-in` row's new states (email field, refusal, `link=expired`, offline), `02-components.md` (the "or" divider if absent), `03-domain-components.md` §19 (sign-in card with the email option), and the new strings in `docs/system-design/strings.en-US.json` and `strings.pt-BR.json`. Add the new controllers to `@page_plugs` in `test/fretmonk_web/screen_registry_test.exs` (`FretmonkWeb.EmailSignInController`, `FretmonkWeb.EmailLinkController`) so the registry test covers them, and run it.
- [X] T072 Add the new routes and states to the runtime conformance audit in `e2e/tests/gallery-conformance-audit.spec.ts` (and `e2e/tests/design-conformance-layout.spec.ts` when it keeps its own list): `/sign-in/email/sent`, `/auth/email/open` (confirmation, expired, Google-account states reached with the fixtures of the US specs), `/account/name`, plus `/sign-in` with the email part; both themes at 1440 and 320 points.
- [X] T073 [P] Add Playwright `e2e/tests/sign-in-email-layout.spec.ts` automating the measurable parts (FR-034, SC-008, Principle VIII): for the sign-in card with the email option, sent, refusal, confirmation, expired, Google-account and name-step screens, at 320, 768, 1440 and 1920 points wide, in both themes and in PT and EN: no horizontal overflow (`document.documentElement.scrollWidth <= clientWidth`), every interactive element at least 44 × 44 points, labelled controls, keyboard reachability with visible focus, results announced by `role="status"`/`role="alert"` without a focus move, edges aligned to the page container; fix findings in the touched templates and `assets/css/app.css`.
- [X] T074 [P] Add ExUnit `test/fretmonk_web/controllers/email_sign_in_logging_test.exs` (FR-031, R-13): with `ExUnit.CaptureLog`, run request, open, confirm, expired, refusal and delivery and assert no log line contains the address, the raw token, the name or the client address; `"token"` and `"email"` print `[FILTERED]` as parameters; no job in `oban_jobs` holds the address or token in `args`; no `email_sign_in_requests` row holds either.
- [X] T075 Update `docs/operations/production-config.md`: new rows `SIGN_IN_FROM_EMAIL` and `SIGN_IN_MESSAGE_STREAM`, `POSTMARK_SERVER_TOKEN` row extended to say it also sends sign-in links; then run `npm --prefix e2e run check:groups -- --union` and confirm the new `sign-in-email-*` specs run in `account` only and the group stays under 400 tests (split by feature area in `e2e/groups.json` only if it does not).
- [X] T076 Run the affected existing specs by targeted commands: `npm --prefix e2e run test:only -- sign-in google-sign-in restricted session-expiry account-menu account-delete data-export gallery-conformance-audit design-conformance-layout account-reminders-email`; fix regressions without changing Google behaviour (FR-037, SC-009).
- [X] T077 Final gate: run `mix precommit` and `scripts/check.sh fast`, then re-run `npm --prefix e2e run test:only -- sign-in-email-return sign-in-email-new-account sign-in-email-expired sign-in-email-google-account sign-in-email-other-device sign-in-email-neutral sign-in-email-limits sign-in-email-account-parity sign-in-email-layout`; fix all findings. Do not run the full browser suite (AGENTS.md). The picture comparison is listed under "Pre-merge manual verification" below.

---

## Dependencies & Execution Order

- Phase 1 → Phase 2 (blocks all stories) → Phases 3–10 → Phase 11.
- Inside Phase 2: T002 → T003; T004 → T005; T006 needs T003; T007 → T008; T010 → T011; T009, T012 independent after T003.
- **US1 (P1)**: needs Phase 2. T018 needs T004, T006; T019 needs T010, T018; T020 independent; T021 needs T018, T020; T022 needs T018, T020; T023 and T024 independent of the server tasks; T025 follows T023, T021.
- **US2 (P1)**: needs US1 (T018, T022). T031 extends T018; T032, T033 independent of each other; T034 needs T032, T033; T035 needs T022, T031.
- **US3 (P1)**: needs US1. T040 and T041 touch different files; T042 independent.
- **US4 (P2)**: needs US2 (the consume order: email account → Google → create) and T040.
- **US5 (P2)**: needs US1, US2, US4 (the shared resolution) and T040.
- **US6 (P2)**: needs US1; T056 edits the controller of T021.
- **US7 (P2)**: needs US1 and T042 (age route in tests); T062 extends T018; T064 edits files of T021/T056; T070 (US8) reuses the key helper of T062.
- **US8 (P2)**: needs US2 (name step), US7 (T062 key helper).
- Same-file tasks are not [P]: `lib/fretmonk/accounts/email_sign_in.ex` (T018, T031, T047, T062, T070), `lib/fretmonk_web/controllers/email_link_controller.ex` (T022, T035, T040, T048, T052), `lib/fretmonk_web/controllers/email_sign_in_controller.ex` (T021, T056, T064), `lib/fretmonk_web/router.ex` (T021, T022, T034, T042, T052), `lib/fretmonk_web/user_auth.ex` (T033), `assets/js/sign_in.ts` (T024, T048, T065), `priv/gettext/*/default.po` (every story's strings task: run them in story order).

## Parallel Execution Examples

- Phase 2 after T003: T004 ‖ T006 ‖ T009 ‖ T012; then T005 ‖ T007 ‖ T010.
- US1 tests: T013 ‖ T014 ‖ T015 ‖ T016 ‖ T017. US1 code: T018 → T019 ‖ T020; T023 ‖ T024 in parallel with the server work.
- US2 tests: T027 ‖ T028 ‖ T029 ‖ T030; code: T032 ‖ T033, then T034.
- US3–US6 tests are all in distinct files per story and can be written in parallel with each other once US1 is in.
- Phase 11: T071 ‖ T073 ‖ T074.
- With two developers after Phase 2: one takes US1 → US2 → US3 → US5, the other US6 → US7 → US4 → US8 once the shared files (`email_sign_in.ex`, `email_link_controller.ex`) are merged.

## Implementation Strategy

- **MVP = Phase 1 + Phase 2 + US1 + US2 (+ US3)**: a new person can start with email, an existing one can return, and a dead link has a way out. Validate at that checkpoint with T026, T036 and T043.
- Increment 2: US4 (no duplicate accounts — must ship before email goes live because a Google-held address would otherwise create one) and US5 (other-device confirmation — must ship with it: scanners would consume links), US6 and US7 (neutral answer and limits — must ship before the screen is public: Principle IV, FR-025).
- Increment 3: US8 parity, then Phase 11.
- Each phase ends with a targeted run (`test:only`, never the full suite); the last task runs `mix precommit` and `scripts/check.sh fast`.

### Pre-merge manual verification

Not checkbox tasks; the operator performs them before merging and records the results in the PR.

- Compare the sign-in card (with the email option under the divider) against `docs/system-design/screens/sign-in.png` at 1440 points wide, and check it at 320 points wide, in both themes and both languages (Principle VIII)
- Compare the "Check your email", refusal, confirmation, expired, Google-account and "Choose your display name" screens with their compositions in `docs/system-design/06-screens.md` at 1440 points wide, and check each at 320 points wide, in both themes (Principle VIII)
- With a real Postmark server token on a staging deployment, send one sign-in link to a real mailbox and open it on a phone mail app's built-in browser: confirm delivery within 1 minute (SC-002), that the mail provider rewrites or scans nothing in the link (`TrackLinks: "None"`), and that the confirmation page appears; record the measured delivery time
