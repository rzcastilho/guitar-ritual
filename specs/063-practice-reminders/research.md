# Research: Practice reminders (063)

All Technical Context unknowns are resolved below. Each item: Decision, Rationale, Alternatives
considered. Code references are to the repository as of commit `6eae36d`.

## R-01 Sending service and Swoosh adapter

- **Decision**: add `{:swoosh, "~> 1.19"}` and send through **Postmark** with
  `Swoosh.Adapters.Postmark`, using Swoosh's Req API client (`config :swoosh, :api_client,
  Swoosh.ApiClient.Req`). The adapter, server token (`POSTMARK_SERVER_TOKEN`), message stream
  (`POSTMARK_MESSAGE_STREAM`, default `reminders`), sender address (`REMINDER_FROM_EMAIL`) and webhook
  secret (`POSTMARK_WEBHOOK_SECRET`) are read in `config/runtime.exs` and documented in
  `docs/operations/production-config.md`. When no token is set the app uses the local fake adapter
  (R-02), so the pipeline needs no real credential. The domain's SPF/DKIM/DMARC records stay an operator
  task (spec Assumptions).
- **Rationale**: the constitution's Email row fixes Swoosh from Oban jobs and asks this plan to name the
  service. Postmark has a first-class Swoosh adapter, reports permanent rejections through a bounce
  webhook with a `Type` (`HardBounce`, `BadEmailAddress`, `SpamComplaint`…) and a `MessageID` that the
  send call returns, reports delivery through a delivery webhook, and returns synchronous error code
  `406` (inactive recipient) and `300` (invalid address). That is exactly what FR-032/FR-033 need, with
  one HTTPS call per email, at the target scale (≤ 1,000 users → ≤ 1,000 emails a day). Req is already
  the project's HTTP client (AGENTS.md).
- **Alternatives considered**: Amazon SES (bounces only through SNS topics, an extra AWS subscription
  and signature verification; heavier for one node); Resend and Mailgun (usable, but the bounce payloads
  are less explicit on permanent vs temporary); SMTP via `gen_smtp` (no structured bounce reporting,
  bounces arrive as mail); writing a Req client by hand (duplicates Swoosh, which the constitution
  mandates).

## R-02 Fake sending service for tests and e2e

- **Decision**: a `Fretmonk.Reminders.Mailer` module (`use Swoosh.Mailer, otp_app: :fretmonk`) whose
  adapter is `Swoosh.Adapters.Test` in `config/test.exs` and a project adapter
  `Fretmonk.Reminders.FakeMailbox` (implements `Swoosh.Adapter`) in `dev` and `e2e`. The fake keeps
  delivered emails in an ETS table, returns a generated `MessageID`, and has fault seams set through
  `/__test__/reminders/*` routes (only compiled when `:test_routes` is on, like the existing
  `/__test__/reports/channel/*` seams): `fail` (temporary, every send returns a 503-like error until
  `recover`), `reject` (permanent rejection: returns the 406 error), and `deliveries` (GET/DELETE).
  The bounce/delivery webhook is exercised by posting Postmark-shaped payloads.
- **Rationale**: mirrors `Fretmonk.Reports.Channel` and its test routes (spec 038/039), so the e2e
  stack needs no network; Principle IV: the fake never leaves the node.
- **Alternatives considered**: `Swoosh.Adapters.Local` with its mailbox preview (no fault injection,
  and its preview route would be another page route for the registry); a mock HTTP server for Postmark
  (more moving parts for the same coverage).

## R-03 Time zone database

- **Decision**: add `{:tz, "~> 0.28"}` and set `config :elixir, :time_zone_database, Tz.TimeZoneDatabase`.
  `Tz` ships the IANA data compiled into the release; no runtime updater is started.
- **Rationale**: the server has never needed a zone until now (all date logic used the device's zone,
  specs 005/006/027). Computing "19:00 in America/Sao_Paulo" and the gap/ambiguous rule of FR-012
  requires `DateTime.new/4` with a database; Elixir's standard library has the API but not the data.
  `tz` is small, has no HTTP dependency (unlike `tzdata`'s auto-updater using hackney) and returns
  `{:gap, before, after}` / `{:ambiguous, first, second}` for the clock-change rule. Data freshness is
  refreshed by the normal dependency updates.
- **Alternatives considered**: `tzdata` (pulls hackney and writes to disk at runtime); storing a fixed
  UTC offset (wrong across clock changes, violates FR-012); computing on the client (reminders are sent
  while the product is closed).

## R-04 Scheduling: one dispatcher cron plus one job per account and day

- **Decision**: an Oban cron entry `{"* * * * *", Fretmonk.Reminders.Workers.Dispatch}` on a new
  `reminders: 5` queue. Each minute the dispatcher selects settings with `enabled and not stopped`,
  computes for each the local date in its saved zone, the due instant (`due_at`, R-05) for that date,
  and enqueues `Fretmonk.Reminders.Workers.Deliver` with args `%{user_id, date, due_at}` when
  `due_at <= now < due_at + 2h`, `due_at > settings.armed_at` and there is no `reminder_days` row for
  `(user_id, date)`. The Deliver job is Oban-unique on `[:user_id, :date]` over all non-final states
  (`period: :infinity`). The dispatcher also looks at the previous local date, so a 23:45 reminder
  retried after midnight is still found (and dropped at 2 h). Records older than 30 days are deleted by
  a daily cron `Fretmonk.Reminders.Workers.PruneDays` at 04:00 UTC (FR-016).
- **Rationale**: at ≤ 1,000 accounts the per-minute scan is one indexed query on a small table, the
  simplest design meeting "within 10 minutes" (FR-022) with a 1-minute resolution. A per-account
  scheduled job would have to be cancelled and re-inserted on every settings change, zone change and
  account deletion; the scan reads the state as it is (FR-025). Oban cron already runs four jobs
  (`config/config.exs`).
- **Alternatives considered**: one scheduled Oban job per account inserted at save time (cancellation
  races with time/zone changes, harder to prove FR-025); a GenServer timer (lost on restart, no retry);
  a SQL-only due computation with `AT TIME ZONE` (possible, but the clock-change rule of FR-012 is
  clearer and testable in Elixir with `DateTime.new/4`; the scan is filtered in SQL by `enabled`, and
  the zone math runs in Elixir over ≤ 1,000 rows).

## R-05 Due instant and the clock-change rule

- **Decision**: `Fretmonk.Reminders.Schedule.due_at(date, time, zone)` calls
  `DateTime.new(date, time, zone)`: `{:ok, dt}` → `dt`; `{:gap, _before, after}` → `after` (first
  existing moment after the nonexistent local time); `{:ambiguous, first, _second}` → `first`. The result
  is converted to UTC. The local date of "now" is `DateTime.shift_zone!(now, zone) |> DateTime.to_date()`
  and the weekday is `Date.day_of_week/1` (1 = Monday, matching `blocks.day`).
- **Rationale**: FR-012 states exactly these two rules; `DateTime.new/4` with `Tz` returns them.
  A pure module is unit-testable with fixed dates in `America/Sao_Paulo` (historic DST), `America/New_York`
  and `Europe/Lisbon`.
- **Alternatives considered**: `NaiveDateTime` arithmetic plus offset lookup (re-implements the
  database's gap handling).

## R-06 "Armed" instant: no email right after saving

- **Decision**: `reminder_settings.armed_at` (UTC) is set to `now` on every save that changes `enabled`
  to true, `time_of_day` or `time_zone`. A date's reminder is eligible only when its `due_at > armed_at`.
  The Deliver job re-reads the settings and recomputes `due_at` for its `date`; if it no longer equals
  the job's `due_at` (time or zone changed) or `due_at <= armed_at`, the job ends without recording the
  day, so a new due time still ahead today is picked by the dispatcher (FR-025, edge case "time changed
  while a retry is pending").
- **Rationale**: one column gives FR-005 (saved after the time passed → nothing today; still ahead →
  sent at the new time) and FR-025 without cancelling jobs. Turning off and saving does not touch
  `armed_at`; `enabled = false` alone stops sending.
- **Alternatives considered**: writing a `skipped` day record on save (would wrongly block a later
  time still ahead today); cancelling Oban jobs on save (race with an executing job).

## R-07 At most one email per day, retries and the lateness rule

- **Decision**: table `reminder_days` with a unique index on `(user_id, date)` and `status` in
  `sending | sent | skipped | dropped`. The Deliver job:
  1. Loads the account and settings; no account, `enabled = false` or `stopped` → end, nothing recorded
     (account deletion and turn-off, FR-037, edge case "turned off while sending").
  2. `now > due_at + 2h` → insert/update the day as `dropped`, end (FR-024).
  3. Reads eligibility (R-08); not eligible → insert the day as `skipped`, end.
  4. In one transaction, insert the day as `sending` with `ON CONFLICT (user_id, date) DO NOTHING`
     unless an existing row is `sending` from an earlier attempt of the *same* job that returned a
     temporary error (tracked by `attempt_ref` = Oban job id). A row in `sent`, `skipped`, `dropped`, or
     `sending` owned by another job → end.
  5. Hands the email to the mailer. `{:ok, %{id: message_id}}` → row `sent`, `provider_message_id`
     stored. Temporary error → the row stays `sending` with this job's `attempt_ref`, the job returns
     `{:error, reason}` and Oban retries with backoff `min(30 * 2^(attempt-1), 600)` s; step 2 drops it
     once past 2 h. Permanent error (Postmark 406/300) → the row becomes `dropped` with `rejected_at`
     set, and the rejection counter is incremented (R-09); no retry.
  6. Just before the call in step 5 the job commits `handover_at = now` on its row; a returned temporary
     error clears it (`nil`) in the same update that keeps the row `sending`. A retry that finds its own
     row with `handover_at` still set means the job crashed mid-call (node restart) and the hand-over may
     have happened: the row becomes `dropped` and nothing is sent. Every path is therefore at most once
     (FR-016, SC-003); only a crash during the one HTTPS call can lose that day's reminder.
- **Rationale**: the unique index is the single guard for "one per account per day" across retries,
  time changes, zone changes and double dispatch (FR-016, SC-003); the `attempt_ref` lets the owning
  job retry without a second email. The state at the moment of sending is re-read every attempt
  (FR-013, US6-1).
- **Alternatives considered**: relying on Oban uniqueness alone (uniqueness ends when the job
  completes; a later time change could enqueue a second job for the same date); marking `sent` before
  the HTTP call (a temporary failure would then lose the reminder, violating FR-023); re-sending after
  a crash mid-call (the first hand-over may have happened, so a second email could arrive, violating
  FR-016).

## R-08 Eligibility: blocks today and "today is complete"

- **Decision**: `Fretmonk.Reminders.Eligibility.today(user, date, weekday)` runs two queries without a
  `Scope` round trip through the web layer but with the account's id:
  - blocks: `blocks ⋈ plans` where `plans.user_id = ^id and plans.active and blocks.day = ^weekday`,
    selecting block id, plan id, plan name, plan `inserted_at` and `duration_minutes`; grouped per plan and
    ordered with `Plans.plan_ranks/1` (the same plan order as the practice session, specs 053/054). A new
    narrow function `Plans.reminder_day_blocks/2` is added instead of reusing `active_day_blocks/2`,
    which loads exercises, tablatures, clips and audio that the email must not carry (FR-019).
  - completion: the `practice_day_states` row for `(user_id, date, weekday)`; a block is completed
    when `blocks[block_id]["completed"] == true`. Today is complete when every block id from the first
    query is completed. A block with no entry, or `completed` false (pending or skipped), is not
    completed; `practice_sessions` rows are not consulted (clarify review).
  - Result: `:no_blocks`, `:complete`, or `{:remind, %{plans: [%{name, blocks, minutes}], blocks,
    minutes}}` where totals count every block of today, completed or not (US2-4).
- **Rationale**: matches the clarify review exactly; reading per-block state lets "blocks added after
  completing" (US2-5) remind again.
- **Alternatives considered**: `Practice.day_totals/2` (counts completed sessions, which the spec
  explicitly rejects).

## R-09 Permanent rejections and the stop rule

- **Decision**: two sources of a permanent rejection: (a) synchronous send error with Postmark error
  code `406` or `300`; (b) the bounce webhook `POST /webhooks/email/postmark` with `RecordType = "Bounce"`
  and `Type` in `HardBounce`, `BadEmailAddress`, `ManuallyDeactivated`, `SpamComplaint`, matched to a
  `reminder_days.provider_message_id`. Each permanent rejection increments
  `reminder_settings.rejection_count` once per message (the day row gets `rejected_at`, so a repeated
  webhook is idempotent). At 3, the same update sets `enabled = false` and `stopped_reason = :rejected`.
  A delivery webhook (`RecordType = "Delivery"`) for a reminder message resets `rejection_count` to 0.
  Turning reminders on again resets the count and clears `stopped_reason` (FR-034). Soft bounces,
  `Transient`, `DnsError` and any other type are ignored (temporary, FR-033). The webhook is protected
  by HTTP basic auth with `POSTMARK_WEBHOOK_SECRET` (Postmark's supported webhook auth), compared with
  `Plug.Crypto.secure_compare/2`; with no secret configured the route answers 404.
- **Rationale**: Postmark reports most hard bounces asynchronously after the API accepted the message,
  so "accepted" in the spec's sense is the delivery report, not the API acceptance (otherwise the count
  could never reach 3). A per-message guard prevents double counting.
- **Alternatives considered**: counting only synchronous errors (misses most real bounces); Postmark's
  suppression list alone (does not drive the product setting or the notice of FR-034).

## R-10 Turn-off link and one-click unsubscribe

- **Decision**: each settings row gets `unsubscribe_token`, 32 random bytes from
  `:crypto.strong_rand_bytes/1`, created with the row and never rotated, unique index; the link is
  `https://<host>/reminders/off/<Base.url_encode64(token, padding: false)>`. Routes:
  - `GET /reminders/off/:token` — `ReminderOffController.show`: looks the token up, sets
    `enabled = false` (no-op when already off; `stopped_reason` untouched), renders the "Reminders are
    off" page, or the neutral "link no longer valid" page when no row matches (also for a malformed
    token). Never signs anyone in, never renders name, email or plans. Response headers
    `cache-control: no-store`, `referrer-policy: no-referrer`, `x-robots-tag: noindex`.
  - `POST /reminders/off/:token` — RFC 8058 one-click: same effect, answers `200` with an empty body;
    in its own pipeline without CSRF protection and without the session (mail programs post without
    cookies).
  - The email carries `List-Unsubscribe: <https://…/reminders/off/TOKEN>` and
    `List-Unsubscribe-Post: List-Unsubscribe=One-Click` (FR-020).
  - Language: the account's `locale` when the token matches; otherwise the existing browser-preference
    rule (`FretmonkWeb.UserAuth.put_locale/2`, spec 034).
- **Rationale**: a stored random token is unguessable and not derivable from any visible value
  (FR-026), stays valid as long as the account exists and across off/on (FR-028), and disappears with
  the account by cascade (FR-030). Its only power is turning reminders off, so it is stored as-is to be
  embedded in each email; a hash would make the email impossible to build. Signed tokens
  (`Phoenix.Token`) were rejected because a rotated `SECRET_KEY_BASE` would break every old link.
- **Alternatives considered**: `Phoenix.Token.sign(…, max_age: :infinity)` (breaks on secret rotation,
  embeds the id); a confirmation click (rejected by the spec's clarify review); a per-email token (needs
  a table of tokens, no added protection for a turn-off-only power).

## R-11 Email content, language and formats

- **Decision**: `Fretmonk.Reminders.Email.build(user, settings, summary, token)` returns a
  `Swoosh.Email` with text and HTML bodies rendered inside
  `Gettext.with_locale(FretmonkWeb.Gettext, Languages.gettext_locale(user.locale), …)` (the pattern of
  `DataExport`). Strings live in `priv/gettext/*/LC_MESSAGES/default.po` under keys `reminders.email.*`,
  with `ngettext` for "1 block / 3 blocks" and the existing server duration formatter
  (`FretmonkWeb.Duration`, constitution rule 3, one formatter per format) for minutes. Plan names are
  HTML-escaped (`Phoenix.HTML.html_escape/1`) in the HTML part and truncated to 60 characters with an
  ellipsis in both parts. The button is a link to `https://<host>/practice` (no query string, no
  credential); a signed-out visitor goes through `require_authenticated`, which already stores the
  return destination (`FretmonkWeb.ReturnTo`, spec 002). No images, no tracking pixel, no
  link tracking (Postmark `TrackOpens: false`, `TrackLinks: None`). The HTML part uses inline styles
  whose values come from a small map generated from `tokens.json` at compile time (email clients do
  not read CSS variables); this is recorded as a design-system deviation in `06-screens.md` (Email
  section).
- **Rationale**: FR-017–FR-021, Principle IV (plain text for user text, nothing tracked), Principle V
  (catalog strings, plurals).
- **Alternatives considered**: Phoenix.Swoosh templates (an extra dependency for two small bodies);
  MJML (build tool).

## R-12 Reminders screen (LiveView) and the device zone

- **Decision**: `FretmonkWeb.RemindersLive` at `/account/reminders` in the existing `:frame`
  live_session (`require_authenticated`), next to `/account/export` and `/account/delete`. The device
  zone arrives in the existing connect params `time_zone` (`assets/js/time_zone.ts`,
  `connectZoneParams/0`); the LiveView validates it with `Tz` (`Tz.TimeZoneDatabase` lookup via
  `DateTime.now(zone)`), falling back to `America/Sao_Paulo` (FR-009). The form is a `to_form/2` over a
  `Reminders.Settings` changeset: an Off / On segmented control (02 §2.3, the same control as the
  account menu's session-end animation setting) mirrored in a hidden `enabled` input, a time `<select>`
  with the 96 values 00:00…23:45 (FR-004; 19:00 preselected when there is no saved time), a Save
  button, the zone in use as text (`String.replace(zone, "_", " ")`), and, when the device zone
  differs from the saved one, a secondary button "Use <device zone>" that saves the new zone at once
  (FR-011). Before connection (dead render) and when the LiveView socket is disconnected, the Save
  button is disabled and a notice says a connection is needed (FR-008), using the
  `phx-disconnected`/`phx-connected` JS commands already used by the shell. The saved result is
  announced in a `role="status"` region (FR-007). The account menu gains a link
  `#account-reminders-link` between the session-end animation control and `#account-export-link`
  (FR-001).
- **Rationale**: Technology Stack row "CRUD screens: Phoenix LiveView … account menu"; reuses the
  device-zone channel already in place; no new hook needed.
- **Alternatives considered**: a control inside the account menu panel (too much for a floating panel:
  time, zone and a notice); a JS hook to read the zone (connect params already carry it).

## R-13 Data export, deletion, tiers, measurement

- **Decision**: `DataExport.account/1` gains a `"reminders"` object (`enabled`, `time_of_day`
  "HH:MM", `time_zone`, `stopped_for_rejections`) or `null` when the user never saved; the token,
  counts and day records are not exported (FR-038). Deletion: both new tables reference `users` with
  `on_delete: :delete_all`; `Accounts.delete_account/1` and the 036 flow need no change beyond a test.
  The Deliver job re-reads the user and ends silently when it is gone; Oban jobs for a deleted account
  are not cancelled explicitly (FR-037 holds through the re-read). No `Entitlements` call anywhere in
  the feature (FR-036); no `Metrics.record_feature_use` (FR-038).
- **Rationale**: Principle IV and IX; the cascade is the existing deletion pattern of spec 036.
- **Alternatives considered**: storing settings as columns on `users` (would put the token and the
  counters into every user load and into the export by accident; a separate table is erased the same
  way).

## R-14 Browser tests and groups

- **Decision**: new Playwright specs `account-reminders.spec.ts`, `account-reminders-email.spec.ts`,
  `account-reminders-off.spec.ts` and `account-reminders-layout.spec.ts`, all matched by the existing
  `account-.*` pattern, so they land in the `account` project and group (no `groups.json` change). Time
  travel uses a new test seam `POST /__test__/reminders/clock` that sets `config :fretmonk, :clock`
  through the existing `Fretmonk.Clock` indirection to a fixed module, plus
  `POST /__test__/reminders/dispatch` that runs the dispatcher and Deliver jobs inline (`Oban.drain_queue`
  is not available in e2e, so the seam calls the workers' `perform/1` directly).
- **Rationale**: `account` currently owns far fewer than 400 tests; the specs add about 20 tests.
- **Alternatives considered**: a new `reminders` group (would require a new CI job for ~20 tests).
