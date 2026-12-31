# Research: Linked Sign-in Methods (067)

Phase 0 of the plan. Every decision below was made against the code delivered by 002/013 (Google
sign-in), 035 (export), 036 (deletion), 063 (reminders) and 066 (email sign-in), and against
constitution 1.9.0. No `NEEDS CLARIFICATION` remains in the Technical Context.

Format: **Decision** / **Rationale** / **Alternatives considered**.

---

## R-01 Where sign-in methods live

**Decision**: A new table `user_sign_in_methods` (schema `Fretmonk.Accounts.SignInMethod`) becomes the
only source of account identity: one row per connected method, `kind` (`google` | `email`),
`identifier` (Google `sub`, or the normalized address), `email` (the address shown on the row),
`inserted_at` (the "date added"). Unique `(kind, identifier)` (one holder per method, FR-034) and
unique `(user_id, kind)` (at most one of each kind, Clarifications). `user_id` references `users`
with `ON DELETE CASCADE` (FR-035).

The migration backfills one row per existing user from `users.provider`, `users.provider_uid`,
`users.email` and `users.inserted_at` (FR-005), then drops the unique index
`users_provider_provider_uid_index`, the partial index `users_google_email_lower_index` and the column
`users.provider_uid`. `down` recreates the column and the index from the oldest method of each user.

**Rationale**: Today the identity *is* the `users` row (`(provider, provider_uid)` unique). With two
methods per account that key cannot hold both, and a removed Google identity must be free to create
another account (FR-021) while the account it left still exists — impossible while the identity sits
in the account's own row. A child table is the constitution's "Identity" row literally: "each
identified by provider + provider identifier".

**Alternatives considered**:
- *Add `google_sub` and `email_address` columns to `users`*: needs two nullable unique columns, a
  check "at least one non-null", and every future method adds columns; the date added per method
  needs two more columns. Rejected as less clear and no simpler.
- *Keep `provider_uid` as the original method and add a table only for the second one*: two places
  to look an identity up, and removing the original method would leave a dangling key. Rejected.

## R-02 What remains on `users`

**Decision**: Keep `users.provider` but give it one meaning: **the method the account was created
with** (immutable, never shown as "the" method). It is read only by `display_name_pending?/1` (an
email-created account with no name still owes the name step, unchanged from 066) and by the Google
sign-in upsert (a Google-created account keeps having its name refreshed from Google, as today,
FR-044; an email-created one never does, FR-010). Keep `users.email` as a **denormalized copy of the
account's own address** (FR-006): the `email` of the oldest connected method, rewritten in the same
transaction as every add, remove and Google sign-in. Reminders (`Reminders.Email`), the export and the
account menu keep reading `users.email` unchanged.

**Rationale**: `users.email` is read in reminders, export, account menu and tests; recomputing it
on each write keeps those readers untouched and the rule in one function
(`SignInMethods.refresh_own_address!/1`). The created-with fact is needed to keep FR-044 exact.

**Alternatives considered**: computing the own address with a join on every read (touches every
reader and the reminder batch query); dropping `provider` (loses the created-with rule for the name
refresh and the name step). Rejected.

## R-03 Resolving a Google sign-in

**Decision**: `Accounts.sign_in_with_identity/2` looks up `user_sign_in_methods` by
`(google, sub)`. Found: update the method's `email`, the user's `photo_url`, `last_access_at`, and the
name only when `users.provider == :google`; then refresh the own address. Not found: insert the user
and its Google method in one transaction; the method insert uses `on_conflict: :nothing` on
`(kind, identifier)` and, when it loses a race, rolls back and signs the winner's account in (same
idiom as 066 `create_account/4`). Account creation is still measured once (029).

**Rationale**: keeps every existing Google scenario's outcome (FR-044) while the identity moves to the
new table.

**Alternatives considered**: an upsert on `users` with a join target — PostgreSQL cannot use a child
table as `ON CONFLICT` target. Rejected.

## R-04 Resolving an email sign-in link (066 FR-020 / FR-021 with methods)

**Decision**: `EmailSignIn.consume/2` resolves `purpose = sign_in` links through the methods table:
an `email` method with `identifier = address` signs its account in (FR-024); otherwise a `google`
method of any account whose `lower(btrim(email)) = address` gives the Google-account page and now also
returns that account's id (for the connect proof, R-08); otherwise a new account and its email method
are created. A new partial index `user_sign_in_methods_google_email_lower_index` on
`lower(btrim(email)) WHERE kind = 'google'` replaces the one dropped from `users`.

**Rationale**: "the address is held by another account when that account has the email method with
it, or when it is the stored Google email of another account that has the Google method connected"
(Clarifications) is exactly two lookups on the one table; an account that removed Google no longer
holds its old Google address because the row is gone.

## R-05 The "add email" link

**Decision**: Reuse `email_sign_in_links` with two new columns: `purpose` (`sign_in` | `add_method`,
default `sign_in`) and `user_id` (nullable, FK `users ON DELETE CASCADE`). A check constraint requires
`user_id` for `add_method`; `device_hash` becomes nullable and is required only for `sign_in`. The
row stays unique per address, so a newer link of either purpose replaces the older (FR-012). The
request goes through the same `EmailSignIn.request_link/2` (new opts `purpose:` and `user_id:`), so
the per-address and per-place counts and the 60-second rule are shared across purposes with no new
code (FR-014). `DeliverSignInLink` builds the message by purpose (contracts/email.md).

**Rationale**: one link table, one limiter, one delivery worker, one pruner; the FK cascade erases a
pending addition with the account (FR-035).

**Alternatives considered**: a second link table — duplicates hashing, replacement, pruning and
limits, and makes "a newer link of either purpose replaces the older one" a cross-table rule.
Rejected.

## R-06 Opening an "add email" link

**Decision**: `GET /auth/email/open` peeks the link (now returning `purpose` and `user_id`). For an
`add_method` link: if the browser is signed in and `scope.user.id == link.user_id`, the link is
consumed with `EmailSignIn.consume_addition/2`, which deletes the row with
`WHERE token_hash = ? AND expires_at > now AND user_id = ?` and then calls
`SignInMethods.add_email/2` in the same transaction. In any other state (signed out, other account)
nothing is consumed and the new page "Open this link where you asked for it" is rendered (FR-015).
The 066 rule "a signed-in browser is sent on without using the link" (066 FR-018) keeps applying to
`sign_in` links only. A `POST /auth/email/open` (the confirm button) never consumes an `add_method`
link: it shows the same page.

**Rationale**: binding to the account rather than to the device lets a phone finish what a laptop
started (Clarifications) and makes mail scanners harmless (signed out → not used up).

## R-07 The "add Google" step

**Decision**: "Add" on the Google row opens the existing popup flow with `GET /auth/google?intent=add`.
`AuthController.request/2`, when the browser is signed in, inserts a **proof row** in a new table
`sign_in_method_proofs` (`kind = add_google`, `user_id`, `session_id` FK `user_sessions ON DELETE
CASCADE`, `token_hash`, `expires_at = now + 15 min`) and stores only the raw token in the existing
attempt map in the encrypted session cookie. On `/auth/google/callback`, if the attempt carries a
proof token, the proof row is deleted-and-returned (single use) where it is unexpired and its
`session_id` is still the current browser's session; then `SignInMethods.add_google/2` runs. A
missing, expired or foreign proof falls back to the usual Google sign-in (FR-009). The popup's
outcome page sends the opener to `/account/sign-in-methods` with a flash carrying the result.

An attempt that carries a proof (`intent` `add` or `connect`) is not checked against the 10-minute
`attempt_ttl`: its age limit is `proof_ttl` (15 minutes), and the proof row's own `expires_at` is the
authority, so the add step lasts exactly 15 minutes from the click (FR-009) and a return at minute 12
adds Google. An attempt without a proof keeps the 10-minute `attempt_ttl`, so 002's attempt rule is
untouched for every existing sign-in (FR-044).

**Rationale**: the attempt cookie is already single use and browser-bound, but FR-009 binds the step
to the *account and session* and FR-035 requires pending additions to be erased with the account; a
server row with FK cascades (to the session and the user) gives both for free and makes "the browser
no longer signed in to that account" a join, not a guess.

**Alternatives considered**: intent only in the cookie (cannot be erased on deletion or revocation,
and a stale cookie could outlive the session); a LiveView-driven redirect without popup (diverges from
the stack choice "popup window" and from the existing Google button hook). Rejected.

## R-08 Connecting at sign-in (Story 5)

**Decision**: When `consume/2` answers `{:google_account, return_to, holder_id}`, the controller
inserts a `sign_in_method_proofs` row (`kind = connect_email`, `user_id = holder_id` with FK cascade,
`email = address`, `token_hash`, `expires_at = now + 15 min`) and puts the raw token in the session
cookie under `"connect_proof"`. The page's new "Connect this address to that account" button starts
`GET /auth/google?intent=connect`, which copies that token into the attempt. On callback, after the
normal identity resolution and `log_in_user/2`, `SignInMethods.connect_email/2` consumes the proof and
adds the email method only when the signed-in account is the proof's `user_id`, its Google method's
email equals the address (trimmed, lower case), it has no email method and no email method elsewhere
holds the address (FR-026). Every other return yields a reason (`:other_account`,
`:has_email`, `:taken`, `:expired`) shown as a flash on the destination (FR-027).

**Rationale**: both proofs (mailbox, then Google) in one short flow; binding the proof to the holder
account also erases it when that account is deleted (FR-035, Story 8 scenario 1).

## R-09 Removing a method atomically

**Decision**: `SignInMethods.remove/2` runs in one transaction: `SELECT … FROM users WHERE id = ?
FOR UPDATE`, count the account's methods, refuse with `{:error, :last_method}` when fewer than two,
otherwise delete the method row, delete every `user_sessions` row of the account except
`scope.session_id` (collecting their LiveView socket ids), delete any `email_sign_in_links` row of the
removed address (`erase_for_address/1` minus the limit records — the shared limits stay, they are not
"links"), erase `photo_url` when the kind is `google`, delete the account's pending proofs, refresh
the own address, and insert the change notices (R-11). After commit the caller broadcasts
`"disconnect"` on every collected socket id (same mechanism as 036's account deletion).

**Rationale**: the row lock serialises two concurrent removals of one account (Story 3 scenario 4,
FR-020, SC-003); deleting the sessions in the same transaction makes FR-022 exact.

**Alternatives considered**: a `CHECK`/trigger counting methods — PostgreSQL checks are row-local; a
trigger is heavier than a row lock that the deletion flow already uses. Rejected.

## R-10 Concurrency for additions

**Decision**: `add_email/2`, `add_google/2`, `connect_email/2` and 066's email account creation all
lock the account row `FOR UPDATE` (when an account exists) and take the per-address advisory lock
already used by the limiter (`pg_advisory_xact_lock` on the address key) for email operations; the
unique indexes `(kind, identifier)` and `(user_id, kind)` are the final guard and their violation is
mapped to `{:error, :taken}` / `{:error, :already_connected}`.

**Rationale**: "held as another account's Google email" is not covered by a unique index (two
different kinds), so the advisory lock serialises "check Google email holders, then insert the email
method" against a concurrent connect or creation for the same address (FR-034, Story 4 scenario 5).

## R-11 Change notices

**Decision**: A new table `sign_in_method_notices` (id, `user_id` FK `ON DELETE CASCADE`, `recipient`,
`event` `added` | `removed`, `method_kind`, `method_email`, `occurred_at`, `locale`) gets one row per
distinct recipient, inserted in the transaction of the change. The recipients are the distinct
`lower(btrim(email))` of the methods the account had just before the change, minus the address just
added; for a removal the removed method's address is part of that set (FR-029). A connection is an
`added` event. Each row enqueues `DeliverMethodNotice` (queue `sign_in`, args `%{"notice_id" => id}`
only, unique on `notice_id`). The worker sends with `Reminders.Mailer`, deletes the row on success or
permanent refusal, retries with the backoff of `DeliverSignInLink`, and cancels (deleting the row)
when `occurred_at` is older than 15 minutes (FR-031, 066 FR-012). The time is formatted in UTC with
the label "UTC" by a new `FretmonkWeb.Format.utc_datetime/2` (Principle VIII rule 3: one formatter).

**Rationale**: the removed address is no longer in any table after a removal, so it must be kept
somewhere until delivery; keeping it in a row that is deleted after delivery and cascades with the
account (rather than in `oban_jobs.args`, which Oban keeps after completion) mirrors 066's "job args
hold only an id" rule and FR-038.

**Alternatives considered**: addresses in job args (persisted beyond delivery, visible in failure
records); one job with a recipient list (one failing recipient retries all, duplicating others).
Rejected.

## R-12 The Sign-in methods screen

**Decision**: `FretmonkWeb.SignInMethodsLive` at `/account/sign-in-methods`, in the `:frame`
`live_session` (signed-in rules, name gate, no-store, restricted-area notice for visitors — FR-001).
Rows from `SignInMethods.list/1`. The add-email form is a LiveView form (`to_form/2`, `<.input>`),
whose submit calls `EmailSignIn.request_link/2` with `place` from
`ClientAddress.from_connect_info/2` (the same source the plan-page limiter uses) and renders the 066
neutral answer in place (`role="status"`) or the throttled refusal (`role="alert"`), keeping the
typed value. Removal opens the design system's Dialog (02 §12) via `<dialog>` with `showModal()`
through a small colocated hook; Cancel/Escape/close restore focus to the opener (FR-019). Remove
submits `"remove"` with the method kind; the server answers from `SignInMethods.remove/2` and re-reads
the list, so a stale screen gets the current state and a message. Offline: LiveView's
`phx-disconnected` state shows the "connection needed" notice and disables submit; the field keeps
its value.

**Rationale**: every other `/account/*` screen is a LiveView in `:frame`; the dialog is a documented
component.

## R-13 Revoked sessions on other devices

**Decision**: No new mechanism. Deleting the `user_sessions` rows makes `fetch_scope_by_token/1`
return `nil` on the next HTTP request (sent to sign-in as in 002 FR-011) and the broadcast closes live
sockets, whose reconnect fails the same way. The service worker of 065 treats the resulting redirect
as an expired sign-in (FR-022). The redirect uses the plain `/sign-in` path — the restricted-area
notice is added only for a visitor who opened a restricted URL, which is the existing behaviour.

## R-14 Account menu, export and deletion

**Decision**: The menu's provider line lists every connected method ("Google · Email", from the
catalog, in row order) instead of `provider_label/1`, and adds the outline link "Sign-in methods"
(`#account-sign-in-methods-link`) after "Reminders". The export replaces `sign_in_provider` with
`sign_in_methods: [{kind, email, added_at}]` (FR-036); `email` stays the own address. Deletion needs
no new code beyond calling `EmailSignIn.erase_for_address/1` for **every** email method's address
(today it uses `users.provider`) — methods, add links (FK), proofs (FK) and notices (FK) cascade.

## R-15 Logging and measurement

**Decision**: One log event `sign_in_method` with `outcome` in
`added | removed | connected | refused_taken | refused_last | refused_expired | not_connected` and
`user_id` only (FR-038). No `Metrics.record/3` or feature-use event for any of these (FR-039).

## R-16 Browser tests and groups

**Decision**: New Playwright specs named `sign-in-methods-*.spec.ts`, which the existing `account`
project regex (`sign-in.*`) already matches, so they run in the `account` group with no change to
`e2e/groups.json`. The tasks phase runs `npm --prefix e2e run check:groups -- --union`; if `account`
passes 400 tests, the new specs move to a new `sign-in` project and group in `e2e/groups.json` and
`e2e/playwright.config.ts` (constitution workflow rule). The simulated Google provider (compiled only
into dev/test/e2e) supplies identities; messages are read from the existing test capture
(`FakeMailbox` / `/__test__` routes of 066).

## R-17 Production safety of the fake provider

**Decision**: Unchanged: `AuthController` reads the identity provider with `Application.compile_env`
and the simulated routes compile only when `:simulated_google` is set, so a production build can
never be pointed at the stand-in. The new `intent` parameter is accepted only by the real flow's
`request/2`; it adds no provider endpoint. `GOOGLE_CLIENT_ID` / `GOOGLE_CLIENT_SECRET` stay as
documented in `docs/operations/production-config.md`; no new secret is needed.
