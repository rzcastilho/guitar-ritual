# Research: Sign in with Email (066)

Every decision below follows the constitution 1.9.0 stack (Identity row: "a single-use, expiring
email link, stored only as a hash"; Email row: Swoosh from Oban jobs with retry) and reuses what the
repository already has: `Fretmonk.Accounts` (sign-in upsert, server-side sessions), `FretmonkWeb.UserAuth`
(gates, session cookie), `FretmonkWeb.ReturnTo` (destination validation), `FretmonkWeb.ClientAddress`
(trusted-proxy client address), `Fretmonk.Reminders.Mailer` with its `FakeMailbox`, `NotConfigured` and
Postmark adapters (063), and the `/__test__` routes compiled only with `:test_routes`.

No item in Technical Context was left unresolved; the entries below record how each open
technical question was settled.

## R-01 Where an email account lives

- **Decision**: Keep one `users` row per account. Extend `users.provider` (`Ecto.Enum`, stored as a
  string) with `:email`; for an email account `provider_uid` and `email` both hold the normalized
  address. Make `users.name` nullable in practice for email accounts (the column is already nullable);
  "waiting for a display name" is derived: `provider == :email and is_nil(name)`.
- **Rationale**: The existing unique index `users_provider_provider_uid_index` on
  `(provider, provider_uid)` is exactly the constitution's "method + provider identifier", and it makes
  concurrent first sign-ins for one address yield one row (FR-022) through `ON CONFLICT DO NOTHING` +
  re-read. Nothing that reads `users` (plans, exercises, gallery, export, deletion, tier, reminders)
  has to learn a new table, so FR-030 ("no feature depends on the method") holds by construction.
- **Alternatives considered**: A separate `user_identities` table (one row per method) now. Rejected
  for this feature: it is the shape feature 012/002 (connecting methods) needs, but adding it here
  means migrating every Google account and rewriting the Google upsert, which FR-037 says must behave
  exactly as before. 002 will introduce it; the `(provider, provider_uid)` pair moves over unchanged.
  A `name_pending` boolean column was rejected: the derived predicate cannot disagree with the data.

## R-02 The link credential

- **Decision**: Table `email_sign_in_links`, at most one row per normalized address (unique index on
  `email`). The raw token is 32 random bytes, URL-safe Base64 (43 chars); only `SHA-256(token)` is
  stored in `token_hash`. A new request for an address replaces the row (`INSERT … ON CONFLICT (email)
  DO UPDATE`), so every older token stops matching (FR-009, US3-3). Using a link is one statement:
  `DELETE FROM email_sign_in_links WHERE token_hash = $1 AND expires_at > now() RETURNING *`, so
  concurrent uses sign in at most one browser (FR-014, SC-003).
- **Rationale**: "Used", "replaced", "expired" and "unknown" all collapse into "no live row matches",
  which is what FR-017 asks the page to say (one page, no reason). A plain SHA-256 is enough for a
  256-bit random token (no dictionary to guess), and it is the scheme `user_sessions.token_hash`
  already uses.
- **Alternatives considered**: `Phoenix.Token`/signed tokens carrying the address — rejected: they
  are rebuildable by the server and cannot be revoked one by one (FR-009, FR-013). Keeping a `used_at`
  column — rejected: it adds a state nobody reads; the row is deleted on use and pruned on expiry.

## R-03 Generating the token without storing it anywhere readable

- **Decision**: The request handler inserts the link row with `token_hash = NULL` and enqueues
  `Fretmonk.Accounts.Workers.DeliverSignInLink` with args `%{"link_id" => id}` only. Each job attempt
  generates a fresh token, writes its hash on the row (`UPDATE … WHERE id = $1 AND expires_at > now()`),
  builds the message and hands it to the mailer. Oban's `jobs.args` therefore never holds the token or
  the address.
- **Rationale**: FR-013 (the link must not be rebuildable from what is stored) rules out putting the
  raw token, or an encrypted copy, in the job args, which Oban keeps after completion. A retry after a
  temporary sending error sends a message whose link is the only one that works; a previous attempt's
  token, if one was handed over and the answer lost, stops matching. That is "retried without
  duplicating" in the sense the spec cares about: at most one working link per address.
- **Alternatives considered**: Generating the token in the request and encrypting it into the job
  args (`Plug.Crypto.encrypt`) — rejected, rebuildable. Sending synchronously in the request — rejected
  by the constitution's Email row and by FR-012 retry.

## R-04 Sending: queue, retry, lateness, adapter

- **Decision**: New Oban queue `sign_in: 5` (separate from `reminders`, so a reminder burst never
  delays a link; SC-002). Worker: `max_attempts: 20`, backoff `min(5 * 2^(attempt-1), 60)` seconds,
  `unique` on `link_id`. Each attempt first checks `expires_at`; a link past its 15 minutes is
  dropped (`{:cancel, :expired}`), so a message never goes out after it could work (FR-012). The
  message is sent through the existing `Fretmonk.Reminders.Mailer` (same adapter selection: Postmark
  with credentials, `NotConfigured` in prod without them, `FakeMailbox` in dev and e2e,
  `Swoosh.Adapters.Test` in ExUnit). Postmark options: message stream from `SIGN_IN_MESSAGE_STREAM`
  (default `outbound`, Postmark's transactional stream, not the `reminders` broadcast stream); sender
  `SIGN_IN_FROM_EMAIL`, falling back to `REMINDER_FROM_EMAIL`, then `no-reply@<host>`. Permanent
  refusals (Postmark 406/300) cancel the job; nothing is shown beyond the neutral answer.
- **Rationale**: One mail adapter configuration and one capture mailbox for the whole product (the
  spec's assumption: "reuses them and adds no new mail provider"). The boot warning that already
  fires when `POSTMARK_SERVER_TOKEN` is missing is reworded to name sign-in links too (FR-032: log
  once at startup, keep booting).
- **Alternatives considered**: A second `Swoosh.Mailer` module (`Fretmonk.Accounts.Mailer`) — rejected,
  it duplicates the adapter selection and the FakeMailbox wiring for no behavioral gain. Renaming
  `Reminders.Mailer` to `Fretmonk.Mailer` — deferred: a pure rename touching 063 code is outside scope.

## R-05 Same device or another device

- **Decision**: When a link is requested, the browser gets a random 16-byte device nonce in its
  encrypted Phoenix session (`"email_link_device" => %{"nonce" => …, "at" => unix}`); the link row
  stores `device_hash = SHA-256(nonce)`. On `GET /auth/email/open?token=…`, the browser is "the one that
  asked" when its session nonce hashes to the row's `device_hash` and `at` is less than 15 minutes old.
  Same device → consume and sign in at once (FR-015). Otherwise → the confirmation page, rendered after
  only a read-only `SELECT` that checks the token is live; it does not delete the row and does not
  look at accounts (FR-016). The confirmation button posts the token to `POST /auth/email/open`.
- **Rationale**: The session cookie is `SameSite=Lax`, so it is sent on the top-level GET a mail
  client opens; a scanner or another browser never has it. Sign-in renews the session
  (`configure_session(renew: true)`), which drops the nonce, so a nonce never outlives its use.
- **Alternatives considered**: A separate long-lived cookie — rejected, the spec bounds the value to
  15 minutes. Fingerprinting (user agent, address) — rejected, unreliable and a privacy smell.

## R-06 Which account a used link opens (FR-019 to FR-021)

- **Decision**: After the row is deleted (consumed), in one transaction:
  1. `users` where `provider = 'email' and provider_uid = $address` → sign in, update `last_access_at` (FR-020).
  2. Else, any `users` where `provider = 'google' and lower(btrim(email)) = $address` → the
     "belongs to Google" page; the link is already used up; nothing is created (FR-021).
  3. Else insert `%User{provider: :email, provider_uid: address, email: address, locale: detected}` with
     `on_conflict: :nothing, conflict_target: [:provider, :provider_uid]`, then re-read by the pair, so
     two racing first sign-ins return the same row (FR-022). Record `Metrics.record(id, :account_created,
     date)` only when this call inserted it (same rule as the Google path).
  A functional index `users_google_email_lower_index ON users (lower(btrim(email))) WHERE provider = 'google'`
  serves step 2.
- **Rationale**: Order is exactly the clarify answers (email account wins; Google match by stored
  email, trimmed, lower case; no `+`/dot folding). Deciding only after consumption means a page load
  reveals nothing (FR-016).
- **Alternatives considered**: Matching in the request step to skip sending — rejected: FR-007 sends a
  message for Google-held addresses too, and the answer must be neutral (FR-006).

## R-07 Limits (FR-025 to FR-027)

- **Decision**: Table `email_sign_in_requests (id, kind, key_hash, inserted_at)` with `kind` in
  `address | place`. `key_hash = HMAC-SHA256(limiter_key, kind <> ":" <> value)` where `limiter_key`
  is derived from `secret_key_base` with `Plug.Crypto.KeyGenerator` (salt `"email sign-in limits"`).
  The request runs in one transaction that takes `pg_advisory_xact_lock` on the address key hash and
  then on the place key hash (fixed order, no deadlock), counts rows in the last hour per key, reads
  the latest address row for the 60-second rule, and either refuses (writing nothing) or inserts the
  two rows, the link row and the Oban job together (`Oban.insert` in the same `Repo.transaction`). The
  wait shown is the longest of: oldest-of-last-5 address rows + 1 h, oldest-of-last-20 place rows + 1 h,
  latest address row + 60 s, minus now; rounded up to minutes (seconds when under 60, never 0).
  Values come from `config :fretmonk, Fretmonk.Accounts.EmailSignIn, per_address_per_hour: 5,
  per_place_per_hour: 20, resend_after: {60, :second}, link_ttl: {15, :minute}`. A cron job
  (`PruneSignInRecords`, every 15 minutes) deletes request rows older than 1 hour and link rows past
  `expires_at`, so a record is gone at most 15 minutes after its window ends (FR-027 "within one hour").
- **Rationale**: The HMAC with a server secret means a stolen table cannot be dictionary-reversed to
  addresses or IPs (a bare SHA-256 of an email can), while account deletion can still compute the hash
  of its own address to erase its rows (FR-029). Postgres rather than ETS: the counts survive a
  restart or deploy inside the hour, and the transaction makes check + insert atomic. The "place" is
  `FretmonkWeb.ClientAddress.from_conn/1` (peer address, or the configured `CLIENT_IP_HEADER` behind
  Fly's proxy; `X-Forwarded-For` is never read), formatted with `:inet.ntoa/1`.
- **Alternatives considered**: An ETS limiter like `PublicPlanLimiter` — rejected, a deploy would
  reset the per-address hour and let a mailbox be flooded. `Hammer` or another dependency — rejected,
  no new dependency for two counters at this scale.

## R-08 The sign-in screen: form, answer, refusal, offline

- **Decision**: The email option is a plain HTML form inside the existing controller-rendered sign-in
  card (`PageController.sign_in`, `page_html/sign_in.html.heex`), posting to `POST /sign-in/email`
  (`EmailSignInController.create`, CSRF-protected). Outcomes:
  - malformed address → re-render `/sign-in` with status 422, field error, typed value kept;
  - refused by a limit → re-render with 429, the refusal notice (`role="alert"`) and the value kept;
  - accepted → store `%{"email" => address, "sent_at" => unix}` in the session and `303` to
    `GET /sign-in/email/sent`, the "check your email" state, whose "Send again" posts the same form with
    `resend=true` (address taken from the session) and "Use another address" links to
    `/sign-in?email=focus`.
  The "Send again" button is disabled with a seconds countdown for the remaining wait; the server
  enforces the same rule. A small addition to `assets/js/sign_in.ts` handles the countdown and the
  offline case: on submit with `navigator.onLine === false` it cancels the post and reveals a
  server-rendered hidden notice ("A connection is needed…"), keeping the field. Announcements go to the
  card's existing `#sign-in-notice` (`role="status"`) and `#sign-in-alert` (`role="alert"`) regions,
  so focus stays on the control in use (FR-034).
- **Rationale**: The Google popup flow and its markup stay untouched (FR-037); the email option works
  without JavaScript. The neutral answer is one template with no address in it, so screens for known
  and unknown addresses are byte-identical (SC-004).
- **Alternatives considered**: Turning the sign-in screen into a LiveView — rejected, it changes the
  Google screen and its COOP/popup handling. A JSON endpoint driven by JS — rejected, more client code
  and a no-JS failure mode.

## R-09 Address format (FR-005)

- **Decision**: `String.trim/1`, `String.downcase/1`, then accept when `byte_size <= 254`, exactly one
  `@`, a non-empty local part without whitespace or control characters, and a domain with at least one
  dot, labels of `[a-z0-9-]` (Unicode domains rejected; they can be typed in punycode), no empty label.
  Implemented once in `Fretmonk.Accounts.EmailAddress.normalize/1` → `{:ok, address} | :error` and used
  by the request, the Google-match comparison and deletion.
- **Rationale**: Conservative and testable; the spec forbids other folding.
- **Alternatives considered**: Full RFC 5322 grammar — rejected: it accepts quoted forms no mail form
  needs and adds parser risk.

## R-10 Display name step

- **Decision**: `FretmonkWeb.DisplayNameLive` at `/account/name`, in its own `live_session :name_step`
  with `on_mount {UserAuth, :require_authenticated}` but outside the gate below. It uses a
  `User.display_name_changeset/2` (cast `:name`, trim, `validate_length(1..60)` in graphemes, refuse
  `~r/@.*\./`), and a minimal frame (`Layouts.name_step`: brand lockup and a "Sign out" button only).
  The gate: `UserAuth.require_authenticated/2` (plug) and `on_mount(:require_authenticated)` redirect
  a scope whose user is waiting for a name to `/account/name?return_to=<sanitized current path>`;
  `export_download` and `account_delete` pipelines go through the same plug. JSON endpoints answer
  `403` for such a scope. Public pages (`mount_current_scope`, landing, gallery, plan pages, terms,
  privacy) treat a waiting account as a visitor (`current_scope: nil` for rendering). After saving, the
  LiveView `push_navigate`s to the sanitized destination or `/plan`.
- **Rationale**: One choke point for "every screen that needs a signed-in account" (FR-023) and no
  change to any individual LiveView.
- **Alternatives considered**: A flag checked in each LiveView — rejected, easy to miss on a new
  screen.

## R-11 Destination (FR-008)

- **Decision**: The request saves `ReturnTo.sanitize(params["return_to"])` on the link row
  (`return_to`, ≤ 2048 bytes). It is re-sanitized when used. `ReturnTo` additionally excludes
  `/sign-in/…` and `/account/name`. After a first sign-in the destination is passed as
  `?return_to=` to the name step. The Google-account page passes it to the Google button
  (`data-return-to`).
- **Rationale**: Same validation as the Google flow; open redirects impossible.

## R-12 The "belongs to Google" page and "Continue with Google"

- **Decision**: That page renders the existing Google button markup (`#google-sign-in`, label
  "Continue with Google") with `data-return-to`, so `assets/js/sign_in.ts` binds the same popup flow
  (it already initializes on `document.getElementById("google-sign-in")`); the page sends the same
  `cross-origin-opener-policy: same-origin-allow-popups` header as `/sign-in`.
- **Rationale**: "Starts the normal Google flow with the same destination" without a second
  implementation.

## R-13 Logs and URLs (FR-031)

- **Decision**: The link is `https://<host>/auth/email/open?token=<token>`, never a path segment:
  `Phoenix.Logger` logs the request path, not the query string, and `"token"` and `"email"` are added
  to `:phoenix, :filter_parameters`, so parameters print as `[FILTERED]`. Every new log line carries
  only `event`, `outcome` (`requested | refused | invalid | sent | dropped | signed_in | confirm_shown |
  expired | google_account | created`) and, when known, `user_id`. Pages under `/auth/email/` send
  `referrer-policy: no-referrer`, `cache-control: no-store` and `x-robots-tag: noindex`.

## R-14 Testing without a mailbox (FR-032)

- **Decision**: ExUnit uses `Swoosh.Adapters.Test` (`assert_email_sent`) and `Oban.Testing`
  (`perform_job`). The browser suite uses `FakeMailbox` and the existing
  `GET/DELETE /__test__/reminders/mailbox` (they list every captured message, whatever its kind), plus
  one new test route `POST /__test__/sign-in/links/age` (moves `inserted_at`/`expires_at` of every link
  and request row back by N seconds, so the 15-minute and 60-second rules are testable without
  waiting). All `/__test__` routes exist only when `:test_routes` is compiled in; a prod build answers
  404 and no runtime configuration can turn them on. A second browser device is a second Playwright
  `browser.newContext()`.
- **Rationale**: Reuses the 063 capture seams; no real mailbox, no real credentials.

## R-15 Account menu, export, deletion, reminders

- **Decision**: `account_menu.ex` shows `gettext("account.provider.email")` ("Email") when
  `user.provider == :email` (Google keeps `account.provider.google`); the photo is the existing neutral
  placeholder named by `Accounts.display_name/1`. `DataExport` already writes `email` and
  `sign_in_provider` (`"email"` for these accounts) — no change beyond a test. `Accounts.delete_account/1`
  also deletes, inside its transaction, the link row where `email = user.email` and the request rows
  whose `key_hash` is the HMAC of that address. Reminders already send to `users.email`; unchanged.
- **Rationale**: FR-028, FR-029, FR-030 with minimal code.

## R-16 Design system

- **Decision**: Pictures: `sign-in.png` (card extended under an "or" divider; no picture exists for
  the email part, so its composition is recorded in `06-screens.md`), and no picture for the sent,
  refusal, confirmation, expired, Google-account and name-step states, which get compositions in
  `06-screens.md`. Built from `02-components.md` §1 (buttons; one accent fill per viewport: on
  `/sign-in` the Google button keeps its documented brand deviation and "Send me a link" is the
  primary button), §3 (text field with visible label and inline error), §8 (notices / status lines),
  §5 (panel) and `03-domain-components.md` §19 (sign-in card); patterns from `04-patterns.md` (forms
  and validation, feedback and announcements, empty/error states). New registry rows: `/sign-in/email/sent`,
  `/auth/email/open` (confirmation, expired, Google-account states) and `/account/name`.
