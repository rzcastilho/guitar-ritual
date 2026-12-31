---

description: "Task list for Linked Sign-in Methods (067)"
---

# Tasks: Linked Sign-in Methods

**Input**: Design documents from `/specs/067-linked-sign-in-methods/`

**Prerequisites**: plan.md, spec.md, research.md (R-01 … R-17), data-model.md, contracts/ (`contexts.md`,
`http-routes.md`, `email.md`), quickstart.md

**Tests**: Included. FR-040 requires every scenario to be verifiable automatically, and the plan and
quickstart list the ExUnit and Playwright checks. Within a story, write the tests first and see them fail.

**Organization**: Tasks are grouped by user story. Stories 1–4 are P1, 5–7 are P2, 8 is P3. The
screen shell (rows, route) sits in Foundational because Stories 1–3 all start from that screen;
Story 7 covers the rest of the screen's contract (menu, offline state, layout, registry, design docs).

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependency on an incomplete task)
- **[Story]**: User story the task serves (US1 … US8)
- Field citations name `data-model.md` and the table-qualified field (`user_sign_in_methods.kind`) so
  the canonical constraint is not repeated here

## Path Conventions

Phoenix monolith (plan.md "Source Code"): domain code in `lib/fretmonk/accounts/`, web code in
`lib/fretmonk_web/`, ExUnit in `test/fretmonk/` and `test/fretmonk_web/`, Playwright in
`e2e/tests/` with helpers in `e2e/support/`, docs in `docs/system-design/`, catalogs in
`priv/gettext/{default.pot,en/LC_MESSAGES/default.po,pt_BR/LC_MESSAGES/default.po}`.

String tasks mean: add the keys to `default.pot`, `en` and `pt_BR` (no exclamation marks, no error
codes, plurals and interpolation correct, FR-042) and mirror the new keys in
`docs/system-design/strings.en-US.json` and `strings.pt-BR.json`.

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: Configuration, e2e helpers and a green baseline before the identity move.

- [X] T001 Add `config :fretmonk, Fretmonk.Accounts.SignInMethods, proof_ttl: {15, :minute}, notice_ttl: {15, :minute}` to `config/config.exs` and a shortened override hook in `config/test.exs` (contracts/contexts.md "Configuration"; no new env var or secret)
- [X] T002 [P] Create e2e helpers in `e2e/support/sign-in-methods.ts`: sign in with the simulated Google identity (sub/email/name/picture), open the sign-in-methods screen, read the captured mailbox for add-address links and change notices (reusing `e2e/support/email-sign-in.ts` and `e2e/support/auth.ts`), call the `/__test__/sign-in-methods/*` routes
- [X] T003 Record the baseline: run `mix test test/fretmonk/accounts test/fretmonk_web/controllers/auth_controller_test.exs test/fretmonk_web/controllers/email_link_controller_test.exs test/fretmonk/accounts_test.exs test/fretmonk/data_export_test.exs` and note any failure that exists before the change — baseline (2026-12-31): 281 tests, 0 failures

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Move identity to `user_sign_in_methods`, keep every existing Google and email sign-in
working on it (FR-044), and lay the pieces every change uses (own address, notice rows and delivery,
screen shell).

**⚠️ CRITICAL**: No user story work can begin until this phase is complete.

- [X] T004 Generate the migration with `mix ecto.gen.migration add_linked_sign_in_methods` and write it in `priv/repo/migrations/<ts>_add_linked_sign_in_methods.exs` per data-model.md §1–§6: create `user_sign_in_methods` (`user_sign_in_methods.user_id`, `.kind`, `.identifier`, `.email`, `.inserted_at`, `.updated_at` with the unique `(kind, identifier)`, unique `(user_id, kind)` and partial Google-email indexes), backfill one row per user (FR-005), drop `users.provider_uid` and the indexes `users_provider_provider_uid_index` and `users_google_email_lower_index` (`users.provider` and `users.email` stay), alter `email_sign_in_links` (`email_sign_in_links.purpose`, `email_sign_in_links.user_id`, `email_sign_in_links.device_hash` made nullable, check `email_sign_in_links_purpose_fields`), create `sign_in_method_proofs` (`sign_in_method_proofs.kind`, `.token_hash`, `.user_id`, `.session_id`, `.email`, `.expires_at`, `.inserted_at`, its two checks and the `expires_at` index) and `sign_in_method_notices` (`sign_in_method_notices.user_id`, `.recipient`, `.event`, `.method_kind`, `.method_email`, `.locale`, `.occurred_at`); write the reversible `down` of data-model.md §2
- [X] T005 [P] Create schema `lib/fretmonk/accounts/sign_in_method.ex` (`Fretmonk.Accounts.SignInMethod`): `user_sign_in_methods.kind` as `Ecto.Enum [:google, :email]`, `user_sign_in_methods.identifier`, `user_sign_in_methods.email`; `user_id` set on the struct, never cast; unique-constraint names mapped to `:taken` / `:already_connected` errors
- [X] T006 [P] Create schema `lib/fretmonk/accounts/sign_in_method_proof.ex` for `sign_in_method_proofs.kind`, `.token_hash`, `.user_id`, `.session_id`, `.email`, `.expires_at` (never cast owner fields)
- [X] T007 [P] Create schema `lib/fretmonk/accounts/sign_in_method_notice.ex` for `sign_in_method_notices.user_id`, `.recipient`, `.event`, `.method_kind`, `.method_email`, `.locale`, `.occurred_at`
- [X] T008 [P] Update `lib/fretmonk/accounts/email_sign_in_link.ex` for `email_sign_in_links.purpose` (`Ecto.Enum [:sign_in, :add_method]`, default `:sign_in`), `email_sign_in_links.user_id`, and the nullable `email_sign_in_links.device_hash`
- [X] T009 [P] Update `lib/fretmonk/accounts/user.ex`: remove the `provider_uid` field, its changeset use and the `users_provider_provider_uid_index` unique constraint; document `users.provider` as "created with" and `users.email` as the maintained own address; add `has_many :sign_in_methods`
- [X] T010 Update `test/support/accounts_fixtures.ex`: `unique_provider_uid/0` stays as the sub generator; fixtures create the user plus its `user_sign_in_methods` row(s); add `user_with_methods/1` (`:google`, `:email`, `:both`, with address/sub/date options) and a second-session helper
- [X] T011 [P] Write `test/fretmonk/accounts/sign_in_methods_migration_test.exs` (and extend `test/fretmonk/migrations_test.exs` if it exists): backfill gives one row per user with `kind = users.provider` and `inserted_at = users.inserted_at`; both unique indexes and `user_sign_in_methods.kind` check hold; `down` restores `users.provider_uid`; quickstart "Migration check"
- [X] T012 Create `lib/fretmonk/accounts/sign_in_methods.ex` (`Fretmonk.Accounts.SignInMethods`) with the shared core of contracts/contexts.md: `list/1` (rows in fixed order Google, Email), `own_address/1` (`users.email` is the `user_sign_in_methods.email` of the smallest `(inserted_at, id)`), `refresh_own_address!/1` (rewrites `users.email`), `notice_recipients/2` (pure, data-model.md §6 rule), `record_notices/…` (inserts `sign_in_method_notices` rows for those recipients inside the caller's transaction and enqueues `DeliverMethodNotice`; none when the set is empty), the `Postgrex.Error` / `DBConnection.ConnectionError` → `{:error, :failed}` wrapper and the `event=sign_in_method outcome=… user_id` log helper (FR-038, R-15)
- [X] T013 Write the pure-function part of `test/fretmonk/accounts/sign_in_methods_test.exs`: `own_address/1` picks the oldest method, `notice_recipients/2` over every row of contracts/email.md §4 (case-insensitive dedupe, added address excluded, empty set), `list/1` order
- [X] T014 [P] Add `utc_datetime/2` (always ends with "UTC", en-US `December 31, 2026, 04:20 UTC`, pt-BR `31 de dezembro de 2026, 04:20 UTC`) and `day/2` (unless an existing date formatter is found: reuse it) to `lib/fretmonk_web/format.ex`, with tests in `test/fretmonk_web/format_test.exs` (Principle VIII rule 3: one formatter per format)
- [X] T015 [P] Create `lib/fretmonk/accounts/method_notice_email.ex` (`MethodNoticeEmail.build/1`) per contracts/email.md §2 (envelope rules of 066, HTML and plain text, no link besides `/terms` and `/privacy`, no display name) from `sign_in_method_notices.recipient`, `.event`, `.method_kind`, `.method_email`, `.locale`, `.occurred_at`; add its strings (`sign_in_methods.notice.*`, method names Google/Email)
- [X] T016 Create `lib/fretmonk/accounts/workers/deliver_method_notice.ex` (queue `:sign_in`, args `%{"notice_id" => id}` only, `unique: [keys: [:notice_id], period: :infinity]`) with the delivery rules of contracts/email.md §3 (row gone → `:ok`; `sign_in_method_notices.occurred_at` older than 15 min → delete + `{:cancel, :expired}`; success and permanent refusal delete the row; temporary error retries with backoff `min(5·2^(n−1), 60)` s; logs `user_id` and outcome only)
- [X] T017 Rewrite `Accounts.sign_in_with_identity/2` in `lib/fretmonk/accounts.ex` to resolve by `(google, sub)` in `user_sign_in_methods` (R-03): found → refresh the method's `email`, `users.photo_url`, `last_access_at`, `users.name` only when `users.provider = :google`, then `refresh_own_address!/1`; not found → insert user and Google method in one transaction with `on_conflict: :nothing` on `(kind, identifier)` and the 066 race idiom; same return values; account creation still measured once
- [X] T018 Update `lib/fretmonk/accounts/email_sign_in.ex` (the lookups at `Repo.get_by(User, provider: :email, provider_uid: …)` and `create_account/4`): resolve `sign_in` links through the methods table (R-04: email method of any account wins, FR-024; else Google method whose `lower(btrim(email))` equals the address → `{:google_account, return_to, holder_id}`; else create user + email method, `on_conflict: :nothing`, winner signs in), take the per-address advisory lock for creation (R-10)
- [X] T019 Update `Accounts.delete_own_account/1` and `delete_account/1` in `lib/fretmonk/accounts.ex` to call `EmailSignIn.erase_for_address/1` for every email method of the account instead of testing `users.provider` (R-14, FR-035); methods, add links, proofs and notices go by FK cascade
- [X] T020 Update existing tests that read `provider_uid` to read the method row: `test/fretmonk/accounts_test.exs`, `test/fretmonk/accounts/delete_account_test.exs`, `test/fretmonk/accounts/user_email_test.exs`, `test/fretmonk/accounts/email_sign_in_test.exs`, `test/fretmonk/data_export_test.exs` (keep the "no `provider_uid` in the export" refutations), `test/fretmonk_web/controllers/auth_controller_test.exs`, `test/fretmonk_web/controllers/email_link_controller_test.exs`; add cases: an email-created account keeps its name on Google sign-in, a freed `sub` creates a new account, a Google-created account still has its name refreshed (FR-010, FR-044)
- [X] T021 Update the test-only account seeding near line 1217 of `lib/fretmonk_web/controllers/test_support_controller.ex` to insert the `user_sign_in_methods` row instead of `provider_uid`, and keep `test/fretmonk_web/controllers/test_support_controller_test.exs` green
- [X] T022 [P] Sweep the other readers for assumptions that break: `lib/fretmonk/reminders.ex`, `lib/fretmonk/data_export.ex`, `lib/fretmonk_web/components/account_menu.ex` keep reading `users.email` / `users.provider` unchanged (R-02); change nothing unless compilation or their tests fail
- [X] T023 Create `lib/fretmonk_web/live/sign_in_methods_live.ex` (`FretmonkWeb.SignInMethodsLive`) and add `live "/account/sign-in-methods", SignInMethodsLive` to the `:frame` live session in `lib/fretmonk_web/router.ex`: `<Layouts.app>` wrapper, back link `#sign-in-methods-back`, `#sign-in-methods-title`, status and error regions (`#sign-in-methods-status` `role="status"`, `#sign-in-methods-error` `role="alert"`), rows `#sign-in-method-google` / `#sign-in-method-email` with `data-connected`, address, date (`FretmonkWeb.Format.day/2`), `#sign-in-method-<kind>-missing`, "Add" and "Remove" buttons (events wired in the stories), `#sign-in-methods-last-hint` and `aria-disabled` Remove when one method (FR-002–FR-004); strings; method rows styled with tokens in `assets/css/app.css`
- [X] T024 Write the shell part of `test/fretmonk_web/live/sign_in_methods_live_test.exs`: rows for a Google-only, an email-only and a two-method account, "Not connected" with no address, Remove unavailable with `#sign-in-methods-last-hint` for one method, original method dated by account creation (FR-005), visitor redirected to sign-in with the restricted-area notice, pending display name sent to `/account/name` first (Story 7 scenarios 2–5)
- [X] T025 Extend `lib/fretmonk/accounts/workers/prune_sign_in_records.ex` and add `SignInMethods.prune/1` to delete expired `sign_in_method_proofs.expires_at` rows and notices whose `sign_in_method_notices.occurred_at` is older than 15 minutes; extend `test/fretmonk/accounts/workers/prune_sign_in_records_test.exs`

**Checkpoint**: `mix ecto.migrate`, `mix ecto.rollback`, `mix ecto.migrate` work; the baseline suites of T003 pass again on the new table; every Google and email sign-in scenario behaves as before. User stories can now start.

---

## Phase 3: User Story 1 - Add email to my Google account (Priority: P1) 🎯 MVP

**Goal**: A Google account adds an email address through a link and then signs in by email to the same account.

**Independent Test**: With a Google account holding an exercise and a plan, add an address, open the captured link in the same browser, sign out, request a sign-in link for that address, open it and check the same exercise and plan are there and no second account exists.

### Tests for User Story 1

- [X] T026 [P] [US1] Extend `test/fretmonk/accounts/email_sign_in_test.exs`: `request_link/2` with `purpose: :add_method` requires `user_id`; per-address and per-place counts and the 60-second rule are shared across both purposes (FR-014); a newer link of either purpose replaces the older (FR-012); `consume/2` answers `:expired` for an add link; `consume_addition/2` with another account or no scope consumes nothing (`:wrong_account`); expired and unknown tokens answer `:expired`
- [X] T027 [P] [US1] Add `add_email` cases to `test/fretmonk/accounts/sign_in_methods_test.exs`: adds the method, refreshes `users.email` only when it is the oldest, never changes name, locale, tier, content or other sessions (FR-018); `:already_connected` when the account has an email method; the account's own Google email is accepted (FR-017); no notice when the address equals the only known address (contracts/email.md §4)
- [X] T028 [P] [US1] Extend `test/fretmonk_web/controllers/email_link_controller_test.exs`: add link opened signed in as the asking account → redirect to `/account/sign-in-methods` with flash `email_added`; opened signed out or as another account → `#email-link-wrong-account` page with no address or name and the link not used up; POST never consumes an add link; link after account deletion → 066 expired page; opened when already connected → `email_already`
- [X] T029 [P] [US1] Extend `test/fretmonk/accounts/workers/deliver_sign_in_link_test.exs` and `test/fretmonk/accounts/sign_in_email_test.exs`: message chosen by purpose, add message per contracts/email.md §1 (one button link, 15-minute sentence, no display name, no account information, language from the link's `locale`), identical for held and unheld addresses
- [X] T030 [US1] Add the add-email cases to `test/fretmonk_web/live/sign_in_methods_live_test.exs`: invalid address shows a field error and sends nothing; valid address shows `#add-email-sent` and queues one message; the answer is identical for an address held by another account and an unheld one (Story 1 scenario 5, SC-008); throttled refusal in `#sign-in-methods-error` with the typed address kept; flash `email_added` maps to the status text
- [X] T031 [P] [US1] Write `e2e/tests/sign-in-methods-add-email.spec.ts`: Google account with an exercise and a plan adds an address, opens the link in the same browser, sees both rows and the announced status, signs out, signs in by email and finds the same content and no second account; neutral answer text identical for held and unheld addresses in both languages (SC-001, SC-002, SC-008) — written and type-checked, `check:groups` passes (lands in `account`); not run in the browser: port 4443 is held by another worktree's release (`066-email-sign-in`), so the e2e server could not start in this session

### Implementation for User Story 1

- [X] T032 [US1] Extend `EmailSignIn.request_link/2` in `lib/fretmonk/accounts/email_sign_in.ex` with `purpose:` and `user_id:` options (`email_sign_in_links.purpose`, `email_sign_in_links.user_id`; `email_sign_in_links.device_hash` required only for `:sign_in`), returning `peek/1` data with `purpose` and `user_id`; make `consume/2` answer `:expired` for `add_method` links (R-05)
- [X] T033 [US1] Add `EmailSignIn.consume_addition/2` in `lib/fretmonk/accounts/email_sign_in.ex` (contracts/contexts.md): delete the row only when token, expiry, purpose and `user_id = scope.user.id` match, then call `SignInMethods.add_email/2` in the same transaction; `:wrong_account` consumes nothing (R-06)
- [X] T034 [US1] Implement `SignInMethods.add_email/2` in `lib/fretmonk/accounts/sign_in_methods.ex`: lock the user row `FOR UPDATE` and take the per-address advisory lock (R-10); refuse `:already_connected`, `:taken` (another account has `(email, address)`), `:taken_google` (another account's Google method has that `user_sign_in_methods.email`; own Google email never blocks, FR-017); insert the method (`user_sign_in_methods.kind`, `.identifier` normalized by `EmailAddress.normalize/1`, `.email`), `refresh_own_address!/1`, `record_notices/…`; log outcome (`added`, `refused_taken`) without address
- [X] T035 [P] [US1] Update `lib/fretmonk/accounts/sign_in_email.ex` to build the add-address message by `link.purpose` (contracts/email.md §1) and `lib/fretmonk/accounts/workers/deliver_sign_in_link.ex` to pass the purpose through; add strings `sign_in_methods.email.add.*`
- [X] T036 [US1] Update `lib/fretmonk_web/controllers/email_link_controller.ex` for `add_method` links (http-routes.md §2): GET signed in as `link.user_id` → `consume_addition/2` and redirect to `/account/sign-in-methods` with flash `sign_in_methods` = `email_added` / `email_taken` / `email_taken_google` / `email_already` (link used up in each); signed out or other account → render the wrong-account page without consuming; POST never consumes; keep `no-store`, `no-referrer`, `noindex` headers
- [X] T037 [P] [US1] Create `lib/fretmonk_web/controllers/email_link_html/wrong_account.html.heex` (`#email-link-wrong-account`, `#email-link-wrong-account-title`, the one sentence, outline link `#email-link-wrong-account-sign-in`; no address, name or account data; built from the 066 system-page components) and its strings
- [X] T038 [US1] Add to `lib/fretmonk_web/live/sign_in_methods_live.ex`: `#sign-in-method-email-add` opens `#add-email-form` (`to_form/2`, `<.input>` field `#add-email-address` `type="email"` `autocomplete="email"`, submit `#add-email-submit`), `request_email` event calling `EmailSignIn.request_link/2` with `purpose: :add_method`, the account id from the scope and `place` from `ClientAddress.from_connect_info/2`; neutral answer `#add-email-sent`, 066 throttled refusal text, field keeps the typed value in every case; map flash values `email_added`, `email_taken`, `email_taken_google`, `email_already` to the status/error regions (values outside the list ignored); strings for every text (refusal for a Google-held address names the way to connect: sign out and ask for a sign-in link, FR-016)

**Checkpoint**: Story 1 works alone: an email is added by link and signs in to the same account.

---

## Phase 4: User Story 2 - Add Google to my email account (Priority: P1)

**Goal**: An email account adds Google through the existing popup sign-in and then signs in with Google to the same account.

**Independent Test**: With an email account holding an exercise, add Google through the simulated provider, sign out, sign in with Google and check the same exercise is there and no new account exists.

### Tests for User Story 2

- [X] T039 [P] [US2] Add `create_proof(:add_google, scope)` and `add_google/2` cases to `test/fretmonk/accounts/sign_in_methods_test.exs`: proof is single use, 15 minutes, bound to the session (deleting the session or user cascades it); `{:error, :invalid_proof}` for expired, foreign-session and reused; adds the method with Google email, stores the photo, keeps the chosen display name, language, content, tier and other sessions (FR-010); `:already_connected` when Google exists
- [X] T040 [P] [US2] Extend `test/fretmonk_web/controllers/auth_controller_test.exs`: `intent=add` signed in writes a proof and an attempt with `proof` and `intent: "add"`; signed out ignores the intent; callback success → flash `google_added`, no `log_in_user`; `access_denied` → `google_cancelled`; invalid or expired proof → the usual Google sign-in (FR-009); existing cases unchanged
- [X] T041 [P] [US2] Extend `test/fretmonk_web/live/sign_in_methods_live_test.exs`: `#sign-in-method-google-add` points at `/auth/google?intent=add` and uses the Google button; flashes `google_added`, `google_cancelled`, `google_already` map to the status/error regions
- [X] T042 [P] [US2] Write `e2e/tests/sign-in-methods-add-google.spec.ts`: email account adds Google in 2 actions (SC-001), signs out and in with Google to the same account with its chosen display name; leaving Google's sign-in unfinished shows "nothing added"; the browser signed out when Google returns runs the usual sign-in — written and type-checked, `check:groups` passes (lands in `account`); not run in the browser: the e2e server could not start in this session (Erlang node `fretmonk@autonomous` and port 4443 are held by another worktree's release)

### Implementation for User Story 2

- [X] T043 [US2] Implement `SignInMethods.create_proof/2` (`:add_google`), `add_google/2` and `discard_proof/1` in `lib/fretmonk/accounts/sign_in_methods.ex`: 32 random URL-safe bytes, only the SHA-256 stored in `sign_in_method_proofs.token_hash`, `sign_in_method_proofs.user_id`, `.session_id` (required for `add_google`), `.expires_at = now + proof_ttl`; `add_google/2` deletes-and-returns the proof under single-use rules, then inserts the Google method (`user_sign_in_methods.identifier` = `sub`, `.email`), stores `users.photo_url`, never writes `users.name`, `refresh_own_address!/1`, `record_notices/…`; `{:error, :taken}` when any account has `(google, sub)` and changes nothing (FR-008)
- [X] T044 [US2] Update `lib/fretmonk_web/controllers/auth_controller.ex` `request/2` and `callback/2` for `intent=add` per http-routes.md §2: signed in → create proof, attempt gets `proof`, `intent: "add"`, `return_to: "/account/sign-in-methods"` (an attempt carrying a proof is aged against `proof_ttl`, 15 minutes, instead of the 10-minute `attempt_ttl`, which still applies to attempts without a proof, R-07, FR-009; controller test: an add return at minute 12 adds Google, at minute 16 falls back to the usual sign-in, a plain sign-in attempt still expires at 10 minutes); `callback/2` branches before sign-in, never calls `log_in_user` for a valid add, flashes `google_added` / `google_taken` / `google_already` / `google_cancelled`, falls back to the usual sign-in for an invalid proof; the popup outcome page sends the opener to `/account/sign-in-methods`
- [X] T045 [US2] Add the Add-Google control to `lib/fretmonk_web/live/sign_in_methods_live.ex` (`#sign-in-method-google-add`, the Google button of `03-domain-components.md` §19 using the existing `GoogleSignIn` hook in `assets/js/` to open `/auth/google?intent=add`; extend the hook only if it hard-codes the URL) and the strings for the Google-added, cancelled and already-connected results

**Checkpoint**: Stories 1 and 2 both work; either method added to the other kind of account.

---

## Phase 5: User Story 3 - Remove a method, never the last one (Priority: P1)

**Goal**: Remove a method after confirmation, sign out other devices, never leave an account with no method.

**Independent Test**: With an account holding both methods and a second open session, remove one, check the second session is refused on its next interaction, the current browser stays signed in, the removed method no longer opens the account, and removing the remaining method is refused.

### Tests for User Story 3

- [X] T046 [P] [US3] Add `remove/2` cases to `test/fretmonk/accounts/sign_in_methods_test.exs`: refused with one method (`:last_method`); `:not_connected` for a stale request; deletes the method, every session except `scope.session_id`, the removed address's links, the account's proofs, and `users.photo_url` when Google (FR-021); `users.email` becomes the remaining method's address; name, locale, content, tier unchanged; returns the revoked `socket_ids`; two concurrent removals (two tasks, `Ecto.Adapters.SQL.Sandbox` shared mode) leave at least one method and refuse one (SC-003); a link already sent to the removed address answers expired; the removed `sub` or address creates a new account on use (Story 3 scenarios 6–7)
- [X] T047 [P] [US3] Extend `test/fretmonk_web/live/sign_in_methods_live_test.exs`: `remove` event with a single method answers `#sign-in-methods-error` and changes nothing; with two methods re-reads the list and announces the status; stale `remove` re-reads and reports "already removed"; the dialog `#remove-method-dialog` names the method (`#remove-method-title`) and has `#remove-method-confirm` and `#remove-method-cancel`; other sessions' sockets get `"disconnect"`
- [X] T048 [P] [US3] Write `e2e/tests/sign-in-methods-remove.spec.ts`: confirm removes and keeps the current browser signed in; cancel, close and Escape change nothing and return focus to the opener; Remove on the only method is `aria-disabled`, focusable and explained in words; a second browser is sent to sign-in on its next action (SC-005); the removed Google identity creates a new empty account; two tabs removing different methods at once leave one method — written and type-checked, `check:groups` passes (lands in `account`); not run in the browser: port 4080 (HTTP) is held by another worktree's release, so the e2e server could not start in this session

### Implementation for User Story 3

- [X] T049 [US3] Implement `SignInMethods.remove/2` in `lib/fretmonk/accounts/sign_in_methods.ex` per R-09 in one transaction: `SELECT … FROM users … FOR UPDATE`, count methods, `{:error, :last_method}` under two, delete the method, delete the other `user_sessions` (collect socket ids), delete the removed address's `email_sign_in_links` rows without touching the shared limit records, erase `users.photo_url` for Google, delete the account's `sign_in_method_proofs`, `refresh_own_address!/1`, `record_notices/…` including the removed address (`sign_in_method_notices.event = removed`); log outcome `removed` / `refused_last`
- [X] T050 [US3] Add the `remove` event to `lib/fretmonk_web/live/sign_in_methods_live.ex`: `{:ok, %{socket_ids: ids}}` → broadcast `"disconnect"` on each socket id after commit (same mechanism as the 036 account-deletion flow), re-read the list, announce status; `{:error, :last_method}` → alert; `{:error, :not_connected}` → re-read plus status; other errors → generic retry text; never `log_in_user` or move focus away from the control
- [X] T051 [US3] Add the removal dialog to `lib/fretmonk_web/live/sign_in_methods_live.ex`: `<dialog id="remove-method-dialog">` per `02-components.md` §12 naming the method and saying that other devices will be signed out, that the method will stop opening the account and that it can be added again (FR-019); danger styling only when armed (`02-components.md` §1.4); colocated hook (`Phoenix.LiveView.ColocatedHook`, name starting with `.`) calling `showModal()`, closing on Cancel/Escape/close and restoring focus to the opener; dialog styles with tokens in `assets/css/app.css`; strings. If the hook holds testable logic, add a Vitest file beside the existing client tests
- [X] T052 [US3] Verify revoked sessions follow R-13/FR-022 with no new mechanism: a browser whose `user_sessions` row is gone is sent to `/sign-in` without a restricted-area notice and treated as 065 expired sign-in; add the case to `test/fretmonk_web/controllers/session_controller_test.exs` if no existing test covers a deleted session row

**Checkpoint**: Stories 1–3 work: add, add, remove, last method protected.

---

## Phase 6: User Story 4 - A method that belongs to another account is refused (Priority: P1)

**Goal**: Adding a method held by a different account is refused safely: nothing merges, nothing leaks, concurrency yields one holder.

**Independent Test**: With two accounts A and B, try to add B's Google identity to A and B's address as email to A, and check both refusals, that A and B keep the same methods, content and sessions, and that nothing about B is shown to A.

### Tests for User Story 4

- [X] T053 [P] [US4] Extend `test/fretmonk/accounts/sign_in_methods_test.exs`: `add_google/2` with B's `(google, sub)` → `{:error, :taken}` and A, B unchanged (methods, content, sessions, `users.email`); `add_email/2` for B's email method → `:taken`; for B's Google email (B has the Google method) → `:taken_google`; B with Google removed no longer holds its old Google address; two tasks adding one address, and two adding one Google identity, to different accounts (Sandbox shared mode) give exactly one holder (FR-034, Story 4 scenario 5)
- [X] T054 [P] [US4] Extend `test/fretmonk_web/controllers/auth_controller_test.exs` and `test/fretmonk_web/controllers/email_link_controller_test.exs`: refusal flashes `google_taken`, `email_taken`, `email_taken_google`; the browser stays signed in as A; the refused add link is used up; refusal bodies contain no display name, no other address, no content of B; Google return with another account open does not sign the other account in
- [X] T055 [P] [US4] Write `e2e/tests/sign-in-methods-refused.spec.ts`: A tries B's Google identity and B's address (email and Google-address cases); both accounts' methods, content and sessions are identical before and after; the screen shows nothing about B (SC-004); A's own Google address is accepted as email (Story 4 scenario 4) — written and type-checked, `check:groups` passes (lands in `account`); not run in the browser: ports 4080 and 4443 are held by another worktree's release, so the e2e server could not start in this session

### Implementation for User Story 4

- [X] T056 [US4] Review `add_email/2`, `add_google/2` and `EmailSignIn.create_account` in `lib/fretmonk/accounts/sign_in_methods.ex` and `lib/fretmonk/accounts/email_sign_in.ex` against R-10: every path that can create a holder takes the user-row lock (when an account exists) and the per-address advisory lock for email operations; unique-index violations on `(kind, identifier)` and `(user_id, kind)` map to `:taken` / `:already_connected`; fix any path that lets both of two concurrent attempts succeed
- [X] T057 [US4] Make every refusal text name no account, person, display name or other address (FR-008, FR-016, SC-004): `google_taken` says the Google account already belongs to another Fretmonk account; `email_taken` and `email_taken_google` follow FR-016; strings in the catalogs for both languages and the status/error placement in `lib/fretmonk_web/live/sign_in_methods_live.ex`

**Checkpoint**: All four P1 stories work and are safe under concurrency.

---

## Phase 7: User Story 5 - Connect a Google account and an email address (Priority: P2)

**Goal**: The Google-account page of 066 offers "Connect this address to that account"; after Google's sign-in as the holder, the address is connected.

**Independent Test**: With a Google account whose stored email is `a@example.com`, request and open a link for it, press "Connect", complete Google's sign-in with that account and check the email method is listed, no second account exists and a link for the address now signs in to it.

### Tests for User Story 5

- [X] T058 [P] [US5] Add `create_proof(:connect_email, holder_id, address)` and `connect_email/2` cases to `test/fretmonk/accounts/sign_in_methods_test.exs`: succeeds only under the four conditions of data-model.md §10 (proof valid, signed-in account is `sign_in_method_proofs.user_id`, its Google `user_sign_in_methods.email` equals `sign_in_method_proofs.email`, no email method, no account holds the address); `:other_account`, `:has_email`, `:taken`, `:expired` otherwise; single use; deleting the holder account erases the proof; no notice (FR-029)
- [X] T059 [P] [US5] Extend `test/fretmonk_web/controllers/email_link_controller_test.exs` and `test/fretmonk_web/controllers/auth_controller_test.exs`: Google-account page shows `#google-sign-in` and `#email-link-connect`, uses up the link, creates nothing, signs nobody in, writes the `connect_email` proof and the `connect_proof` session key; `intent=connect` without `connect_proof` falls back to the usual sign-in; callback outcomes per http-routes.md §2 (connected, other Google account, has email, expired, destination `return_to` or `/plan`); Google sign-in with no link never adds an email method (FR-028)
- [X] T060 [P] [US5] Write `e2e/tests/sign-in-methods-connect.spec.ts`: connect in 3 actions after the page (SC-007) and land on the destination; a link for the address now signs in to the account; a different Google account signs in without connecting and shows the reason; an account with another email shows the "remove it first" reason; an aged proof (`/__test__/sign-in-methods/age-proofs`) shows the "ask for a new link" reason; no notice captured in the normal case — written, `check:groups` passes (lands in `account`); not run in the browser: the e2e release built but could not start, the Erlang node `fretmonk@autonomous` is held by another worktree's release (`066-email-sign-in`)

### Implementation for User Story 5

- [X] T061 [US5] Implement `create_proof(:connect_email, …)` and `connect_email/2` in `lib/fretmonk/accounts/sign_in_methods.ex` (`sign_in_method_proofs.kind`, `.user_id`, `.email`, `.expires_at`; `session_id` NULL) following data-model.md §10 and contracts/contexts.md, with the user-row lock and the address advisory lock; log outcome `connected` / `refused_*` with no address
- [X] T062 [US5] Update `lib/fretmonk_web/controllers/email_link_controller.ex` so the `{:google_account, return_to, holder_id}` answer also creates the proof and stores the raw token under session key `connect_proof` (dropped on use and sign-out); update `lib/fretmonk_web/controllers/email_link_html/google_account.html.heex` with `#email-link-connect` ("Connect this address to that account", secondary button, popup to `/auth/google?intent=connect`) and one explanatory sentence; strings
- [X] T063 [US5] Update `lib/fretmonk_web/controllers/auth_controller.ex`: `request/2` with `intent=connect` copies `connect_proof` into the attempt (ignored when absent); `callback/2` runs the usual identity resolution and `log_in_user/2`, then `SignInMethods.connect_email/2`, drops `connect_proof`, flashes `connected` or `not_connected_<reason>` (`other_account`, `has_email`, `taken`, `expired`) with a plain-words message saying why and what can be done (FR-027), and redirects to the saved `return_to` or `/plan`
- [X] T064 [US5] Add the test-only route `POST /__test__/sign-in-methods/age-proofs` (moves every proof's `expires_at` into the past) to `lib/fretmonk_web/controllers/test_support_controller.ex` and the `/__test__` scope of `lib/fretmonk_web/router.ex` (compiled into dev/test/e2e only), with a case in `test/fretmonk_web/controllers/test_support_controller_test.exs`

**Checkpoint**: The 066 Google-account page no longer dead-ends.

---

## Phase 8: User Story 6 - A stranger's change gets noticed (Priority: P2)

**Goal**: Every addition, removal and connection sends exactly one notice per distinct known address, never blocking the change.

**Independent Test**: With a Google account (address g) adding email (address e): one message to g, none to e; remove the email method and messages go to g and e; contents as specified.

**Note**: The worker, message builder and row insertion are in Foundational (T012, T015, T016) because every change calls them; this phase proves the behaviour end to end and covers the failure path.

### Tests for User Story 6

- [X] T065 [P] [US6] Write `test/fretmonk/accounts/workers/deliver_method_notice_test.exs`: sent once and the row deleted; retry after a temporary error does not duplicate; dropped after 15 minutes; row gone after account deletion → `:ok`, nothing sent; permanent refusal cancels; job args hold only `notice_id`; captured logs contain no address (FR-038, contracts/email.md §3)
- [X] T066 [P] [US6] Write `test/fretmonk/accounts/method_notice_email_test.exs`: subject by event, body names the method, address and time ending "UTC" in en-US and pt-BR, `not_you` sentence is plain text not a link, no sign-in or action link, no display name, only `/terms` and `/privacy` links, `TrackOpens`/`TrackLinks` settings
- [X] T067 [P] [US6] Extend `test/fretmonk/accounts/sign_in_methods_test.exs` with the recipients matrix of contracts/email.md §4 through `add_email`, `add_google`, `remove` and `connect_email` (one message per distinct address, none to the added address, none for connect and own-Google-address cases, same address in different letter case once, no row when no address remains)
- [X] T068 [P] [US6] Write `e2e/tests/sign-in-methods-notices.spec.ts`: recipients and contents per Story 6 scenarios 1–4 and 6, time ends with "UTC"; with `/__test__/sign-in-methods/fail-notices` active the change still takes effect and the screen does not claim a message arrived (Story 6 scenario 5) — passes in the browser (6 tests; run on ports 4180/4543 and a distinct `RELEASE_NODE` because the 066 release of another worktree holds the default ones)

### Implementation for User Story 6

- [X] T069 [US6] Add the test-only route `POST /__test__/sign-in-methods/fail-notices` (makes the capture mailbox refuse the next notices, reusing the existing mailbox fault seam of `Fretmonk.Reminders.FakeMailbox` if present) to `lib/fretmonk_web/controllers/test_support_controller.ex` and `lib/fretmonk_web/router.ex`, with a case in `test/fretmonk_web/controllers/test_support_controller_test.exs`
- [X] T070 [US6] Confirm the screen never reports delivery: `lib/fretmonk_web/live/sign_in_methods_live.ex` status texts announce the change only (FR-031); add a LiveView case in `test/fretmonk_web/live/sign_in_methods_live_test.exs` where notice delivery fails and the result text is still the change's

**Checkpoint**: Notices verified for every change kind.

---

## Phase 9: User Story 7 - See my sign-in methods (Priority: P2)

**Goal**: The account menu leads to the screen; the screen meets the accessibility, layout and design-system rules.

**Independent Test**: Open the screen for a Google-only, an email-only and a two-method account and check rows, dates, actions and the no-horizontal-scroll rule from 320 to 1920 points in both languages.

### Tests for User Story 7

- [X] T071 [P] [US7] Extend `test/fretmonk_web/live/account_menu_test.exs`: `#account-provider` lists every connected method in row order, `#account-sign-in-methods-link` follows `#account-reminders-link` and leads to `/account/sign-in-methods`, `#account-email` shows the oldest method's address after a removal (FR-006) — also moved `#account-sign-in-methods-link` to follow `#account-reminders-link` and updated the menu specs that fixed the old order (`shell_components_test`, `reminders_live_test`, e2e `account-menu`, `account-reminders`, `account-install-app`)
- [X] T072 [P] [US7] Add the offline case to `test/fretmonk_web/live/sign_in_methods_live_test.exs`: `#sign-in-methods-offline` text and inert submits; add `test/fretmonk_web/screen_registry_test.exs` coverage (or extend it) for the `/account/sign-in-methods` row
- [X] T073 [P] [US7] Write `e2e/tests/sign-in-methods-screen.spec.ts`: rows for three account shapes (Google-only, email-only, both), menu entry by keyboard, original method dated by creation date, signed-out visit goes to sign-in with the restricted-area notice, name step first for an email account without a name (Story 7 scenarios 1–5) — passes in the browser (6 tests; run on ports 4180/4543 and node `fretmonk067@autonomous` because another release holds the default ones)
- [X] T074 [P] [US7] Write `e2e/tests/sign-in-methods-layout.spec.ts`: no horizontal overflow from 320 to 1920 points, 44-point targets, alignment to the page container, every control named, dialog keyboard operation with visible focus, no information by color alone, reduced motion, both themes and both languages (FR-041, SC-009), for `/account/sign-in-methods` and for the two changed states of `/auth/email/open`: the "Open this link where you asked for it" page and the Google-account page with its "Connect" button (Principle VIII) — passes in the browser (20 tests: 2 languages × 2 themes × 4 widths plus the two changed `/auth/email/open` states; same ports)

### Implementation for User Story 7

- [X] T075 [US7] Update `lib/fretmonk_web/components/account_menu.ex`: `#account-provider` lists every connected method from `SignInMethods.list/1` (replacing `provider_label/1`, strings "Google · Email"), add outline link `#account-sign-in-methods-link` "Sign-in methods" right after `#account-reminders-link`, keep `#account-email` on `users.email`; every call site of the component passes the data it needs without extra queries per page where the scope already carries it
- [X] T076 [US7] Add the offline state to `lib/fretmonk_web/live/sign_in_methods_live.ex`: `#sign-in-methods-offline` notice "You need a connection to change sign-in methods." on `phx-disconnected`, submits inert, typed address kept; strings
- [X] T077 [P] [US7] Add `/account/sign-in-methods` to the runtime conformance audit in `e2e/support/conformance.ts` (both themes, 1440 and 320), and extend its existing `/auth/email/open` entry with the "Open this link where you asked for it" state and the Google-account state with "Connect" (FR-041, Principle VIII), and the screen registry row in `docs/system-design/06-screens.md` §2 — `/account/sign-in-methods` row and a wrong-account state added to the audit; both pass in the browser, as does the Google-account state with "Connect"
- [X] T078 [P] [US7] Document the design in `docs/system-design/06-screens.md` §8 (composition of the screen, removal dialog, "Open this link where you asked for it" and the changed Google-account state of `/auth/email/open`, extended registry row of that route) and in `docs/system-design/03-domain-components.md` (method row variant if it is not an existing list row, FR-043)
- [X] T079 [US7] Review `assets/css/app.css` additions for the method rows and dialog: tokens only, no `@apply`, one accent fill per viewport (add-email submit when the form is open, otherwise none), reduced-motion respected; check at 320 and 1920 points

**Checkpoint**: The screen is reachable, documented and audited.

---

## Phase 10: User Story 8 - Deleting the account frees every method (Priority: P3)

**Goal**: Deleting an account erases every method and its pending steps; freed methods can be reused; export lists the methods.

**Independent Test**: Delete an account holding both methods, then sign in with each: each starts a new, empty account.

### Tests for User Story 8

- [X] T080 [P] [US8] Extend `test/fretmonk/accounts/delete_account_test.exs` and `test/fretmonk/accounts_test.exs`: deletion erases both methods, unused links, `sign_in_method_proofs` (add-Google and connect rows), notices and pending add links; the freed Google `sub` and address each create a new empty account; another account can add a freed method (Story 8 scenarios 1–3)
- [X] T081 [P] [US8] Extend `test/fretmonk/data_export_test.exs`: `account.sign_in_methods` lists `{kind, email, added_at}` in row order (Google, Email), `sign_in_provider` and `provider_uid` are absent (FR-036)
- [X] T082 [P] [US8] Add the deletion and export cases to `e2e/tests/sign-in-methods-screen.spec.ts`: delete an account with both methods and sign in with each method (new empty accounts); export lists both methods with dates — written, type-checked, `check:groups` passes; not run in the browser: ports 4080/4443 are held by the still-running release of another worktree (`066-email-sign-in`, started 03:21), so the e2e release cannot bind. Also updated `sign-in-email-account-parity.spec.ts` for the `sign_in_methods` export key

### Implementation for User Story 8

- [X] T083 [US8] Update `lib/fretmonk/data_export.ex` so the `account` object replaces `sign_in_provider` with `sign_in_methods: [{"kind", "email", "added_at" (ISO 8601)}]` from `SignInMethods.list/1`; `email` stays the own address (contracts/http-routes.md "POST /account/export"); update any export documentation or schema in `docs/` that names `sign_in_provider`
- [X] T084 [US8] Verify the erasure of pending steps on deletion: add the FK-cascade assertions to `test/fretmonk/accounts/delete_account_test.exs` and fix `Accounts.delete_own_account/1` if any pending row survives (T019 covers the links) — verified: every pending row goes by FK cascade, no fix needed to `delete_own_account/1`

**Checkpoint**: All eight stories independently functional.

---

## Phase 11: Polish & Cross-Cutting Concerns

**Purpose**: Gates, group sizes, catalog completeness, regressions.

- [X] T085 [P] Run `mix gettext.extract --merge` and confirm `priv/gettext/default.pot`, `en` and `pt_BR` hold every new key with no untranslated or fuzzy entry, plural forms correct, and that `docs/system-design/strings.en-US.json` and `strings.pt-BR.json` match (FR-042)
- [X] T086 [P] Check logging (FR-038, R-15): grep the new modules for `Logger` calls and confirm each logs only `event`, `outcome` and `user_id`; confirm no `Metrics.record/3` or feature-use event is emitted by any new path (FR-039)
- [X] T087 Run `npm --prefix e2e run check:groups -- --union`; if the `account` group passes 400 tests, move the `sign-in-methods-*` specs to a new `sign-in` project and group in `e2e/playwright.config.ts` and `e2e/groups.json` (R-16)
- [X] T088 Run the targeted browser specs, one command per quickstart row, each with `npm --prefix e2e run test:only -- <pattern>` (never the full suite): `sign-in-methods-add-email`, `sign-in-methods-add-google`, `sign-in-methods-remove`, `sign-in-methods-refused`, `sign-in-methods-connect`, `sign-in-methods-notices`, `sign-in-methods-screen`, `sign-in-methods-layout`, then the affected existing specs `sign-in-email google-sign-in restricted session-expiry account-menu account-delete data-export` and `gallery-conformance-audit design-conformance-layout` (FR-044, SC-010); fix regressions — ran on free ports (`E2E_HTTPS_PORT=4543 E2E_HTTP_PORT=4180 E2E_DB=fretmonk_e2e_067 E2E_NODE=fretmonk067@localhost`, new overrides in `start_prod.sh`, `playwright.config.ts`, `reset-templates.ts`) because 066's release holds 4080/4443; every `sign-in-methods-*` spec passes (spec fixes: add-email reopen/rate limit, refused rate limit; `sign-in` project now `workers: 1` as `age-proofs`/`fail-notices` are global); existing specs pass except `account-delete` "device queue" (IndexedDB version 1 vs 3, pre-existing, unrelated) and `data-export` (stale `publications` key, fixed)
- [X] T089 Run `mix precommit` and fix every pending issue
- [X] T090 Run `scripts/check.sh fast` (final gate, includes `check:groups`) and fix every failure

### Pre-merge manual verification

Human-only checks, performed by the operator before merging; not checkbox tasks. Record the results (date, widths, themes, anything that differs) in the pull request description.

- Compare each new or changed screen with its composition in `docs/system-design/06-screens.md` §8 at 1440 points wide, then check it at 320 points wide, in both themes: the `/account/sign-in-methods` screen (rows, add email form and neutral answer, last-method hint, offline, refusals, results), the remove method confirmation dialog, the "Open this link where you asked for it" state of `/auth/email/open`, the address-signs-in-with-Google state with "Connect" on `/auth/email/open`, and the account menu method line and "Sign-in methods" entry (Principle VIII).
- Walk quickstart.md "Manual walk" steps 1–6 on the dev server once with the simulated Google and the captured mailbox.
- Run the quickstart.md "Migration check" (N users → N methods, rollback and re-migrate) against a copy of realistic data.

---

## Dependencies & Execution Order

### Phase dependencies

- **Setup (Phase 1)**: no dependencies; T002 and T003 can start immediately.
- **Foundational (Phase 2)**: needs Phase 1. Blocks every story. Inside it: T004 first; T005–T009 after T004 (parallel); T010 after T005/T009; T012 after T005–T007; T015, T016 after T007, T012; T017–T019 after T005, T009, T012; T020–T022 after T017–T019; T023 after T012, T014.
- **User Stories (Phases 3–10)**: all need Phase 2.
  - US1 (P1) first; it is the MVP.
  - US2, US3, US4 need only Foundational but share files with US1 (`sign_in_methods.ex`, `sign_in_methods_live.ex`, catalogs, `auth_controller.ex`): run them one after another, or in parallel only with separate branches and a merge of the shared files.
  - US4 reviews code written in US1–US2, so it follows them.
  - US5 needs US2's `auth_controller.ex` intent handling and proof helpers (T043–T044).
  - US6 tests need US1–US3 changes to exercise add, remove and connect (connect rows after US5).
  - US7 and US8 need only Foundational for the screen shell, but US7's menu and layout checks are best run after US1–US3 so the full screen is in place.
- **Polish (Phase 11)**: needs every story that is in scope.

### Within each story

Tests first (they must fail), then context functions, then controllers and LiveView, then strings and docs. Tests in `sign_in_methods_test.exs` and `sign_in_methods_live_test.exs` are in shared files: add them one after another within and across stories.

### Parallel opportunities

- Phase 1: T002 ‖ T003.
- Phase 2: T005 ‖ T006 ‖ T007 ‖ T008 ‖ T009; T011 ‖ T013; T014 ‖ T015; T022 ‖ T021.
- Within a story, the [P] test tasks touch different files and can be written together (for US1: T026 ‖ T027 ‖ T028 ‖ T029 ‖ T031); T035 ‖ T037 in implementation.
- Different stories' e2e specs (T031, T042, T048, T055, T060, T068, T073, T074) are separate files and can be written in parallel once their story's UI exists.
- Polish: T085 ‖ T086.

### Parallel example: User Story 1 tests

```text
T026  test/fretmonk/accounts/email_sign_in_test.exs
T027  test/fretmonk/accounts/sign_in_methods_test.exs
T028  test/fretmonk_web/controllers/email_link_controller_test.exs
T029  test/fretmonk/accounts/{workers/deliver_sign_in_link_test.exs,sign_in_email_test.exs}
T031  e2e/tests/sign-in-methods-add-email.spec.ts
```

---

## Implementation Strategy

### MVP first (User Story 1)

1. Phase 1 and Phase 2 (identity moved, no behaviour change, existing suites green).
2. Phase 3 (add email by link). Stop and validate: Story 1's independent test and `sign-in-methods-add-email`.
3. Ship only if US3 (removal) is also in; adding a way in without being able to remove it is not an acceptable release, so the smallest releasable increment is **US1 + US3** with the P1 safety pieces of US4.

### Incremental delivery

1. Foundation → US1 → US2 → US3 → US4 (all P1; release candidate; notices already sent because the Foundational worker runs on every change).
2. US5 (connect at sign-in) → US6 (notice verification) → US7 (menu, offline, audit, design docs).
3. US8 (export and deletion proof) → Polish → pre-merge manual verification.

### Notes

- A migration that drops `users.provider_uid` changes every test that read it (T020); do that in the same commit as T004–T009 or the suite will not compile.
- Never run the full browser suite in this session (`AGENTS.md`); use `test:only` per spec and `scripts/check.sh fast`.
- Commit after each task or story checkpoint; verify each story at its checkpoint before starting the next.
