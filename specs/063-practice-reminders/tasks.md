---

description: "Task list for Practice reminders (063)"
---

# Tasks: Practice reminders

**Input**: Design documents from `/specs/063-practice-reminders/`

**Prerequisites**: plan.md, spec.md, research.md (R-01 … R-14), data-model.md, contracts/ (contexts, email, http-routes, ui-reminders), quickstart.md

**Tests**: Included. The plan's Technical Context and quickstart.md list ExUnit, LiveViewTest and Playwright checks for every story, and Constitution I–V require them.

**Organization**: Grouped by user story (spec.md) so each can be implemented and tested alone. Foundational work (dependencies, schema, pure schedule, mailer, eligibility) blocks all stories.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: can run in parallel (different files, no dependency on an unfinished task)
- **[Story]**: US1 … US6 from spec.md
- Field-constraint citations name `data-model.md` and `Entity.field`; the constraint itself is not repeated here

## Path Conventions

Phoenix monolith (plan.md "Source Code"): `lib/fretmonk/reminders/`, `lib/fretmonk_web/{live,controllers,components}/`, `test/fretmonk/`, `test/fretmonk_web/`, `e2e/tests/`, `priv/gettext/{en,pt_BR}/LC_MESSAGES/default.po`, `docs/system-design/`, `docs/operations/`.

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: dependencies and configuration

- [X] T001 Add `{:swoosh, "~> 1.19"}` and `{:tz, "~> 0.28"}` to `mix.exs`, run `mix deps.get` so `mix.lock` pins them (research R-01, R-03)
- [X] T002 Edit `config/config.exs`: `config :elixir, :time_zone_database, Tz.TimeZoneDatabase`; `config :fretmonk, Fretmonk.Reminders.Mailer, adapter: Fretmonk.Reminders.FakeMailbox`; `config :swoosh, :api_client, Swoosh.ApiClient.Req`; add queue `reminders: 5` and cron entries `Dispatch` (`* * * * *`) and `PruneDays` (`0 4 * * *`) to the existing Oban config (contracts/contexts.md § 2, § 3)
- [X] T003 [P] Edit `config/test.exs`: mailer adapter `Swoosh.Adapters.Test`; Oban stays `testing: :manual` (contracts/contexts.md § 3)
- [X] T004 [P] Edit `config/runtime.exs`: when `POSTMARK_SERVER_TOKEN` is set use `Swoosh.Adapters.Postmark` with `POSTMARK_MESSAGE_STREAM` (default `reminders`), refuse to boot if `REMINDER_FROM_EMAIL` is unset, read `POSTMARK_WEBHOOK_SECRET`; in prod without a token select `Fretmonk.Reminders.NotConfigured` and log a boot warning; never select `FakeMailbox` in prod (contracts/contexts.md § 3)

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: tables, schemas, pure schedule math, mailer adapters, eligibility query. No story starts before this is done.

**⚠️ CRITICAL**: complete before any user-story phase

- [X] T005 Generate the migration with `mix ecto.gen.migration create_reminders` and fill `priv/repo/migrations/*_create_reminders.exs`: tables `reminder_settings` and `reminder_days` with every column, null rule, default, check constraint and index of data-model.md §§ 1–2 (`Settings.enabled`, `Settings.time_of_day` incl. check `reminder_settings_time_step`, `.time_zone`, `.armed_at`, `.stopped_reason`, `.rejection_count`, `.unsubscribe_token` unique index; `reminder_days.user_id` (not null, FK `users`, `on_delete: :delete_all`), `.date`, `.status`, `.due_at`, `.attempt_ref`, `.handover_at`, `.provider_message_id` index, `.rejected_at`; partial index `reminder_settings_enabled_index`; index `reminder_days_date_index`; unique `(user_id, date)`); `reminder_settings.user_id` and `reminder_days.user_id` both `on_delete: :delete_all` from `users`; run `mix ecto.migrate`
- [X] T006 [P] Create schema `lib/fretmonk/reminders/settings.ex` (`Fretmonk.Reminders.Settings`) with `save_changeset/3` and `zone_changeset/3` implementing data-model.md § 1 changesets and state transitions; cite `Settings.enabled`, `Settings.time_of_day` (step rule), `Settings.time_zone` (validated with `Tz`, never cast), `Settings.armed_at`, `Settings.rejection_count`, `Settings.stopped_reason`, `Settings.unsubscribe_token` (32 random bytes at insert, never cast, never rotated), `Settings.user_id` (never cast)
- [X] T007 [P] Create schema `lib/fretmonk/reminders/day.ex` (`Fretmonk.Reminders.Day`) per data-model.md § 2 citing `Day.user_id` (`belongs_to :user`, required, not cast), `Day.status`, `Day.date`, `Day.due_at`, `Day.attempt_ref`, `Day.handover_at`, `Day.provider_message_id`, `Day.rejected_at`; final rows are never changed back
- [X] T008 [P] Create pure module `lib/fretmonk/reminders/schedule.ex` with `due_at/3` (gap → first moment after, ambiguous → first occurrence, FR-012) and `local_date/2` (research R-05; data-model.md § 3 "Due instant")
- [X] T009 [P] Add `reminder_day_blocks(user_id, weekday)` to `lib/fretmonk/plans.ex`: active plans only, plan order from `Plans.plan_ranks/1`, returns `[%{plan_id, name, blocks: [%{id, duration_minutes}]}]` with no exercises, tablatures, clips or audio loaded (contracts/contexts.md § 1; research R-08)
- [X] T010 [P] Create `lib/fretmonk/reminders/mailer.ex` (`use Swoosh.Mailer, otp_app: :fretmonk`), `lib/fretmonk/reminders/fake_mailbox.ex` (in-memory Swoosh adapter for dev/e2e with fault seams: temporary failure on/off, permanent reject per address, list/clear delivered emails with `to, subject, text, html, headers`; started under supervision) and `lib/fretmonk/reminders/not_configured.ex` (every send returns a temporary error) (research R-01, R-02; contracts/http-routes.md § 6)
- [X] T011 Create `lib/fretmonk/reminders/eligibility.ex`: `today(user_id, date, weekday)` returning `:no_blocks | :complete | {:remind, %{plans: [%{name, blocks, minutes}], blocks, minutes}}` using `Plans.reminder_day_blocks/2` and the `practice_day_states` row for `(user_id, date, weekday)`; a block is completed only when `completed: true`; totals count every block of today (research R-08; data-model.md § 3) — depends on T009
- [X] T012 Create context skeleton `lib/fretmonk/reminders.ex` with `valid_zone/1` (unknown, empty or nil → `"America/Sao_Paulo"`, data-model.md `Settings.time_zone`), `get_settings/1`, `change_settings/2` (default `time_of_day` `~T[19:00:00]`, FR-004) per contracts/contexts.md § 1 — depends on T006
- [X] T013 [P] Test `test/fretmonk/reminders/schedule_test.exs`: due instant, nonexistent time (gap), repeated time (ambiguous), local date near midnight across zones (FR-012, FR-016)
- [X] T014 [P] Test `test/fretmonk/reminders/eligibility_test.exs`: rest day, no active plan, inactive plan ignored, all complete, partial (totals count whole day), block added after completion, other weekday practiced, several plans in plan order (US2-1…7, FR-013…FR-015)

**Checkpoint**: tables, schedule, eligibility and mailer ready; stories can start.

---

## Phase 3: User Story 1 - Get a reminder on a day with practice planned (Priority: P1) 🎯 MVP

**Goal**: opt in from the account menu, save a time, receive one bilingual email naming the plans, total blocks and minutes, with a button to today's practice.

**Independent Test**: plan with 3 blocks / 45 min on Tuesday; turn on at 19:00; advance to Tuesday 19:00 (clock seam + dispatch seam); the fake mailbox holds one email within the window with "3 blocks", "45 min", the practice button.

### Tests for User Story 1

- [X] T015 [P] [US1] Test `test/fretmonk/reminders_test.exs`: first save inserts with device zone or fallback (FR-009), save does not send (FR-005), `armed_at` rules, off keeps time and zone (FR-006), step rule rejects non-15-minute times, token stable across saves (`Settings.unsubscribe_token`)
- [X] T016 [P] [US1] Test `test/fretmonk/reminders/email_test.exs`: English and Portuguese, block plurals, minutes via `FretmonkWeb.Duration.format_total/1` ("45 min", "1h 05"), plan names HTML-escaped and truncated at 60 chars with "…", headers `List-Unsubscribe` / `List-Unsubscribe-Post`, Postmark provider options, To is only `users.email`, no forbidden content (FR-017…FR-020, FR-035)
- [X] T017 [P] [US1] Test `test/fretmonk/reminders/workers/dispatch_test.exs` and `deliver_test.exs`: dispatch window `due_at <= now < due_at + 2h`, `due_at > armed_at`, one job per account and date, email handed over within 10 minutes of due time, two active plans named once with summed totals, language from `users.locale` at sending time, re-read of plans at sending (FR-022, FR-018, US1-2, US1-3, US1-6, US1-7, US1-5)
- [X] T018 [P] [US1] Test `test/fretmonk_web/live/reminders_live_test.exs`: states `off-never`, `on`, `off`; segmented control sets the form only; save announces status in `#reminders-status`; time select has 96 options with 19:00 preselected; account-menu link `#account-reminders-link` sits immediately before `#account-export-link`; signed-out visitor redirected to sign-in
- [X] T019 [P] [US1] Test `test/fretmonk_web/components/shell_components_test.exs` (extend the existing shell components test): link order after the session-end animation control (FR-001)

### Implementation for User Story 1

- [X] T020 [US1] In `lib/fretmonk/reminders.ex` implement `save/3` (first insert puts `valid_zone(device_zone)`, later saves never change the zone, `armed_at` rules; cites `Settings.armed_at`, `Settings.time_zone`, `Settings.time_of_day`) and `unsubscribe_url/1` (uses `FretmonkWeb.Endpoint.url/0`) — depends on T012
- [X] T021 [P] [US1] Create `lib/fretmonk/reminders/email.ex` with `build/4` per contracts/email.md §§ 1–2 (headers, plan lines in plan order, block total via `ngettext`, minutes total only via `FretmonkWeb.Duration.format_total/1` with no inline minute text, button to `/practice`, turn-off link, no tracking) and `Gettext.with_locale` from `users.locale`; inline styles from `docs/system-design/tokens.json`
- [X] T022 [US1] Create `lib/fretmonk/reminders/workers/dispatch.ex` (queue `reminders`, `unique: [period: 50]`, scan enabled not-stopped settings, today and yesterday in the saved zone, enqueue `Deliver` per contracts/contexts.md § 2) — depends on T008, T012
- [X] T023 [US1] Create `lib/fretmonk/reminders/workers/deliver.ex` (queue `reminders`, `max_attempts: 20`, backoff `min(30 * 2^(n-1), 600)`, uniqueness keys `[:user_id, :date]`) implementing research R-07 steps 1, 4 and 5 for the accepted path: re-read user and settings, insert `Day` `sending` with `ON CONFLICT DO NOTHING`, commit `Day.handover_at` just before the call (R-07 step 6), call `Mailer`, record `sent` with `Day.provider_message_id` — depends on T011, T021, T022
- [X] T024 [US1] Create `lib/fretmonk_web/live/reminders_live.ex` (`FretmonkWeb.RemindersLive`) per contracts/ui-reminders.md § 1 and http-routes.md § 1: `to_form/2`, events `validate`, `save`, `set_enabled`, device zone from `get_connect_params(socket)["time_zone"]` validated with `Reminders.valid_zone/1`, ids `#reminders`, `#reminders-back`, `#reminders-title`, `#reminders-lead`, `#reminders-form`, `#reminders-enabled(-off/-on)`, `#reminders-time`, `#reminders-zone`, `#reminders-save`, `#reminders-status`, `#reminders-offline`, `data-state`, `save-error` state; starts with `<Layouts.app flash={@flash} current_scope={@current_scope}>`; no tier text (FR-036) — depends on T020
- [X] T025 [US1] Edit `lib/fretmonk_web/router.ex`: add `live "/account/reminders", RemindersLive` in the existing `:frame` live_session beside `/account/export`
- [X] T026 [P] [US1] Edit `lib/fretmonk_web/components/account_menu.ex`: add `#account-reminders-link` (`outline-button account-action`, `account.reminders.menu`) after `.session_end_animation_control` and before `#account-export-link`
- [X] T027 [US1] Add catalog keys (screen keys of contracts/ui-reminders.md § 5 and email keys of contracts/email.md § 3, incl. plural forms) to `priv/gettext/en/LC_MESSAGES/default.po`, `priv/gettext/pt_BR/LC_MESSAGES/default.po`, `docs/system-design/strings.en-US.json` and `docs/system-design/strings.pt-BR.json`; run catalog parity test
- [X] T028 [P] [US1] Create test-support seams in `lib/fretmonk_web/controllers/test_support_controller.ex` and `router.ex` (`:test_routes` only, never prod): `POST /__test__/reminders/clock`, `POST /__test__/reminders/dispatch` (calls `Dispatch.perform/1` and each `Deliver.perform/1` inline, returns `{"sent": n}`), `POST …/mailbox/fail|recover|reject`, `GET|DELETE …/mailbox` (contracts/http-routes.md § 6; research R-14)
- [X] T029 [P] [US1] Browser spec `e2e/tests/account-reminders.spec.ts`: open menu → Reminders → on → 19:00 → save (≤ 4 interactions, SC-001), status announced, off keeps time and zone, keyboard-only use
- [X] T030 [P] [US1] Browser spec `e2e/tests/account-reminders-email.spec.ts`: clock + dispatch seams, mailbox holds one email with plan, "3 blocks", "45 min", practice button; button for a signed-out visitor leads through sign-in to `/practice` (US1-4, FR-021); Portuguese account gets Portuguese email

**Checkpoint**: US1 deliverable alone is an MVP (send path works; eligibility foundation already blocks rest days at the query level but skip recording lands in US2).

---

## Phase 4: User Story 2 - No reminder when there is nothing to remind (Priority: P1)

**Goal**: never send on a rest day, with no active plan, or when all of today's blocks are completed; never two emails for one date.

**Independent Test**: reminders on at 19:00; rest day, no active plan, all blocks completed at 18:00, and an open day give exactly one email (the open day).

### Tests for User Story 2

- [X] T031 [P] [US2] Extend `test/fretmonk/reminders/workers/deliver_test.exs`: `:no_blocks` and `:complete` record a `skipped` day and send nothing; plan deactivated at 17:00; retry after a temporary error sends one email; double dispatch, time change and zone change on the same date produce one email (FR-013…FR-016, SC-003, US2-8)
- [X] T032 [P] [US2] Browser spec cases appended to `e2e/tests/account-reminders-email.spec.ts`: rest day, no plan, completed day, partial day sends with whole-day totals

### Implementation for User Story 2

- [X] T033 [US2] Extend `lib/fretmonk/reminders/workers/deliver.ex` with research R-07 steps 3 and the "other job owns the row" guard: `Eligibility` result `:no_blocks | :complete` → insert `Day` `skipped`; existing final or foreign-`sending` row (`Day.attempt_ref`) → end without sending; state re-read on every attempt

**Checkpoint**: US1 + US2 behave per SC-003.

---

## Phase 5: User Story 3 - Stop reminders in one step from any email (Priority: P1)

**Goal**: tokened link and one-click unsubscribe turn reminders off with no sign-in; confirmation and neutral pages reveal no account data.

**Independent Test**: take the link from a sent email, open it without a session → "Reminders are off"; open again → same page; garbled token → neutral page.

### Tests for User Story 3

- [X] T034 [P] [US3] Test `test/fretmonk_web/controllers/reminder_off_controller_test.exs`: GET match turns off and renders confirmation in the account's locale, repeat is identical, older email link turns off again (US3-3), malformed/unknown token → neutral page, no session written, no account data in body, headers `referrer-policy: no-referrer`, `x-robots-tag: noindex`, no-store; POST one-click always `200` empty body, same effect (FR-026…FR-030)
- [X] T035 [P] [US3] Extend `test/fretmonk/reminders_test.exs`: `turn_off_by_token/1` idempotent, returns locale, `:error` when no row, stopped state unchanged by the link (data-model.md § 1 transitions)
- [X] T036 [P] [US3] Browser spec `e2e/tests/account-reminders-off.spec.ts`: link from the mailbox in a fresh context, confirmation, second open, invalid link, deleted-account link, `/account/reminders` shows off afterwards, signed-in visitor works the same, single `h1` and announced result, EN and PT

### Implementation for User Story 3

- [X] T037 [US3] Implement `turn_off_by_token/1` in `lib/fretmonk/reminders.ex` (lookup by `Settings.unsubscribe_token`, set `enabled` false, no other change) — depends on T020
- [X] T038 [US3] Create `lib/fretmonk_web/controllers/reminder_off_controller.ex`, `reminder_off_html.ex` and `reminder_off_html/` templates (`show/2`, `one_click/2`; ids `#reminders-off-title`, `#reminders-off-text`, `#reminders-off-open`, `#reminders-off-invalid-title`, `#reminders-off-invalid-body`, `#reminders-off-sign-in`; system page layout; heading region `role="status"`) per contracts/ui-reminders.md §§ 2–3 and http-routes.md §§ 2–3
- [X] T039 [US3] Edit `lib/fretmonk_web/router.ex`: pipelines `:reminders_off` (GET) and `:reminders_one_click` (POST), routes `GET|POST /reminders/off/:token`
- [X] T040 [US3] Confirm `Email.build/4` and `Deliver` embed the personal link and both List-Unsubscribe headers using `Reminders.unsubscribe_url/1` (adjust `lib/fretmonk/reminders/email.ex` if T021 left it stubbed)

**Checkpoint**: US1–US3 complete; every email is stoppable.

---

## Phase 6: User Story 4 - Choose the time and keep the right time zone (Priority: P2)

**Goal**: change time or switch, and keep the saved zone unless the user accepts the device's.

**Independent Test**: save with device zone America/Sao_Paulo; open from Asia/Tokyo; saved zone shown as in use with a "Use Asia/Tokyo" action; accept; next reminder at 19:00 Tokyo.

### Tests for User Story 4

- [X] T041 [P] [US4] Extend `test/fretmonk/reminders_test.exs` and `workers/dispatch_test.exs`: `use_zone/2` (`{:error, :invalid_zone | :no_settings}`), time change drops the pending old-time reminder, new time still ahead is sent (FR-025), saved zone alone decides date and weekday (FR-010)
- [X] T042 [P] [US4] Extend `test/fretmonk_web/live/reminders_live_test.exs`: zone offer shown only when device zone differs and a row exists, `#reminders-use-device-zone` replaces zone and announces, matching zone shows no offer, unknown device zone falls back
- [X] T043 [P] [US4] Browser spec `e2e/tests/account-reminders.spec.ts` (append): emulated Tokyo device zone shows offer, accept, keep; change time to 06:00

### Implementation for User Story 4

- [X] T044 [US4] Implement `use_zone/2` in `lib/fretmonk/reminders.ex` (validates with `Tz`, `zone_changeset/3`, resets `Settings.armed_at`)
- [X] T045 [US4] Extend `lib/fretmonk_web/live/reminders_live.ex`: zone offer notice `#reminders-zone-offer` + `#reminders-use-device-zone`, event `use_device_zone` (device zone only from connect params, never event params), status `reminders.status.zone_changed`, `zone-differs` state
- [X] T046 [US4] Make `Dispatch`/`Deliver` re-read `time_of_day`, `time_zone` and `armed_at` at sending and drop a job whose date no longer matches the saved schedule (FR-025, edge "time changed while a retry is pending")

**Checkpoint**: US4 works with US1–US3.

---

## Phase 7: User Story 5 - Stop sending to an address that rejects mail (Priority: P2)

**Goal**: three consecutive permanent rejections stop reminders and the screen explains why.

**Independent Test**: simulate 3 permanent rejections in a row → off with `stopped_reason: :rejected`, notice shown; temporary failures do not count; a delivery report resets the count.

### Tests for User Story 5

- [X] T047 [P] [US5] Test `test/fretmonk/reminders/workers/deliver_test.exs` (extend): sync 406/300 → `dropped` + `rejected_at` + count +1, 3rd stops (`Settings.stopped_reason`, `Settings.rejection_count`), temporary errors leave count unchanged, turning on again resets
- [X] T048 [P] [US5] Test `test/fretmonk_web/controllers/email_webhook_controller_test.exs`: basic auth with `Plug.Crypto.secure_compare/2`, `404` without configured secret, `401` wrong credentials, bounce types and `SpamComplaint` count once (idempotent via `Day.rejected_at`), `Delivery` resets, unknown record ignored, unknown message id `200 {}`, malformed JSON `400`
- [X] T049 [P] [US5] Extend `test/fretmonk_web/live/reminders_live_test.exs`: `stopped` state shows `#reminders-stopped` (info notice, address cannot be changed here) and offers turning on again
- [X] T050 [P] [US5] Browser spec `e2e/tests/account-reminders-email.spec.ts` (append): reject seam ×3 → stopped notice; report seam `Delivery` resets

### Implementation for User Story 5

- [X] T051 [US5] Extend `lib/fretmonk/reminders/workers/deliver.ex` with the permanent-error mapping of contracts/email.md § 4 and the counter/stop rule (research R-09; data-model.md `Settings.rejection_count`, `Settings.stopped_reason`)
- [X] T052 [US5] Implement `record_report/1` in `lib/fretmonk/reminders.ex` (lookup by `Day.provider_message_id`, permanent mapping per http-routes.md § 4, idempotent on `Day.rejected_at`, reset on `Delivery`)
- [X] T053 [US5] Create `lib/fretmonk_web/controllers/email_webhook_controller.ex` and route `POST /webhooks/email/postmark` with pipeline `:email_webhook` (json, 64 KB limit, no session, basic auth) in `lib/fretmonk_web/router.ex`
- [X] T054 [US5] Add `POST /__test__/reminders/report` seam in `lib/fretmonk_web/controllers/test_support_controller.ex` calling `Reminders.record_report/1`
- [X] T055 [US5] Extend `lib/fretmonk_web/live/reminders_live.ex` with `#reminders-stopped` notice and `stopped` state (contracts/ui-reminders.md § 1 row 4)

**Checkpoint**: US5 independently verifiable.

---

## Phase 8: User Story 6 - Reminders stay safe around failures and account deletion (Priority: P2)

**Goal**: retried once, dropped past 2 hours, silent after deletion or turn-off, tier-independent, never touching practice.

**Independent Test**: fail 30 min → one email on recovery; fail 3 h → none that day, next day normal; delete account with queued job → nothing sent.

### Tests for User Story 6

- [X] T056 [P] [US6] Extend `test/fretmonk/reminders/workers/deliver_test.exs`: retry within 2 h sends once, retry after a crash mid-call (`handover_at` set) → `dropped` and no second email, > 2 h → `dropped` and never sent later or on another day, deleted account ends silently, turned off before sending, Free and lapsed-paid accounts get the same email, no `Entitlements` call, no metrics event (FR-023, FR-024, FR-036, FR-037, FR-038, SC-005, SC-006)
- [X] T057 [P] [US6] Test `test/fretmonk/reminders/workers/prune_days_test.exs`: rows older than 30 days deleted, newer kept
- [X] T058 [P] [US6] Extend `test/fretmonk/data_export_test.exs` and add deletion cascade to `test/fretmonk/reminders_test.exs`: `account.reminders` shape (null when never saved; no token, counters or day rows), both tables erased by account deletion (data-model.md § 5)
- [X] T059 [P] [US6] Browser spec `e2e/tests/account-reminders-email.spec.ts` (append): mailbox fail → recover within 2 h sends once; fail past 2 h drops; practice page works while the mailbox fails (SC-009)

### Implementation for User Story 6

- [X] T060 [US6] Extend `lib/fretmonk/reminders/workers/deliver.ex` with research R-07 step 1–2: end silently when user or settings gone, off or stopped; `now > due_at + 2h` → `dropped` with no message; temporary errors clear `Day.handover_at` and return `{:error, reason}` keeping the `sending` row owned by `attempt_ref`; a retry finding its own row with `Day.handover_at` still set (crash mid-call) → `dropped`, nothing sent (R-07 step 6, FR-016)
- [X] T061 [P] [US6] Create `lib/fretmonk/reminders/workers/prune_days.ex` (queue `default`, deletes `Day` rows with `date < today_utc - 30`)
- [X] T062 [US6] Implement `export/1` in `lib/fretmonk/reminders.ex` and add `"reminders"` to `lib/fretmonk/data_export.ex` per data-model.md § 5

**Checkpoint**: all six stories functional.

---

## Phase 9: Polish & Cross-Cutting Concerns

- [X] T063 [P] Add registry rows for `/account/reminders` and `/reminders/off/:token` (both states) plus the Reminders composition and the Email entry with token-derived inline styles to `docs/system-design/06-screens.md` sections 2 and 8 (FR-040); document the select variant of the text field in `docs/system-design/02-components.md` §3 if absent
- [X] T064 [P] Add the new routes to `e2e/tests/gallery-conformance-audit.spec.ts`; run `mix test test/fretmonk_web/screen_registry_test.exs test/fretmonk_web/catalog_parity_test.exs`
- [X] T065 [P] Browser spec `e2e/tests/account-reminders-layout.spec.ts`: 320 / 1440 widths, 44-point targets, focus, single `h1`, offline notice, a11y checks, EN and PT (FR-007, FR-008, FR-031, SC-008)
- [X] T066 [P] Document `POSTMARK_SERVER_TOKEN`, `POSTMARK_MESSAGE_STREAM`, `REMINDER_FROM_EMAIL`, `POSTMARK_WEBHOOK_SECRET`, and DNS records in `docs/operations/production-config.md`; the checks that need a person or a real service stay in tasks.md § Pre-merge manual verification
- [X] T067 Run targeted checks listed in quickstart.md: the `mix test` files above, `npm --prefix e2e run test:only -- account-reminders`, `… account-menu`, `… gallery-conformance-audit`, `npm --prefix e2e run check:groups -- --union`; never the full suite
- [X] T068 Run `mix precommit` and `scripts/check.sh fast`; fix every pending issue (final gate)

---

## Dependencies & Execution Order

- **Phase 1 → Phase 2 → stories**. Foundational blocks all stories.
- **US1** (MVP) needs only Phase 2. **US2** extends `Deliver` from US1. **US3** needs `Reminders` context (T020) and email links (T021). **US4** extends US1's LiveView and workers. **US5** extends `Deliver` and LiveView. **US6** extends `Deliver`; `PruneDays` and export independent.
- `deliver.ex` is edited by US1, US2, US5, US6 and US4 (T046): run those edits sequentially in story order. `reminders_live.ex` is edited by US1, US4, US5: sequential. `reminders.ex` is edited by US1, US3, US4, US5, US6: sequential.
- Story order for delivery: US1 → US2 → US3 (all P1), then US4, US5, US6 (P2, independent of each other after US3).
- Polish after all desired stories; T067–T068 last.

### Parallel Opportunities

- Setup: T003 ∥ T004.
- Foundational: T006 ∥ T007 ∥ T008 ∥ T009 ∥ T010; then T013 ∥ T014.
- US1: tests T015–T019 together; T021 ∥ T026 ∥ T028 ∥ T029 ∥ T030.
- US3: T034 ∥ T035 ∥ T036; US4: T041 ∥ T042 ∥ T043; US5: T047 ∥ T048 ∥ T049 ∥ T050; US6: T056 ∥ T057 ∥ T058 ∥ T059 and T061.
- US4, US5, US6 can proceed in parallel after US3 if the shared files above are coordinated.
- Polish: T063 ∥ T064 ∥ T065 ∥ T066.

### Parallel Example: User Story 1

```text
Task: T015 test/fretmonk/reminders_test.exs
Task: T016 test/fretmonk/reminders/email_test.exs
Task: T017 test/fretmonk/reminders/workers/{dispatch,deliver}_test.exs
Task: T018 test/fretmonk_web/live/reminders_live_test.exs
Task: T021 lib/fretmonk/reminders/email.ex
Task: T026 lib/fretmonk_web/components/account_menu.ex
Task: T028 test-support seams
```

## Implementation Strategy

**MVP first**: Phases 1–2, then US1 (send path, screen, email); validate with T029/T030 and `account-reminders` specs. Because the constitution makes a stop link mandatory in every message (US3), do not ship US1 without US2 and US3: all three P1 stories form the first release.

**Incremental delivery**: P1 stories → US4 (zones) → US5 (rejections) → US6 (hardening) → Polish. Run only targeted `test:only` specs in a session, then `scripts/check.sh fast`; CI runs the full browser suite on the pull request with the `e2e` label.

## Notes

- Every user-facing string goes through Gettext in both languages; no literal text in templates (Constitution V).
- Never call `Fretmonk.Reminders` from practice code paths (Constitution I); no `Entitlements` or `Metrics.record_feature_use` calls (FR-036, FR-038).
- Commit after each task or logical group.

### Pre-merge manual verification

Operator steps, not tasks: they need a person, real mail programs or the real sending service, so they gate merging the pull request and are deliberately not checkboxes (constitution, Development Workflow). Do not re-add them as tasks, do not record a "pending" result, and do not raise `## NEEDS HUMAN` for them.

- Real Postmark sending: with the production `POSTMARK_SERVER_TOKEN`, `POSTMARK_MESSAGE_STREAM` and `REMINDER_FROM_EMAIL`, and the domain's DNS records (SPF, DKIM, Return-Path) verified in Postmark, check that a reminder for a test account arrives in a real mailbox within 10 minutes of the chosen time (FR-022, SC-002); record the outcome and any deviation in the pull request description.
- Real bounce and delivery webhook reports: with `POSTMARK_WEBHOOK_SECRET` set and the webhook pointed at `POST /webhooks/email/postmark`, check that a hard bounce to a nonexistent address counts one rejection and a delivered message resets the count (FR-033, contracts/http-routes.md § 4); record the outcome in the pull request description.
- One-click unsubscribe in a real mail program (Gmail and Apple Mail): check that the program's unsubscribe control turns reminders off for the account via `List-Unsubscribe-Post` (FR-020, US3); record the outcome per mail program in the pull request description.
- Email look in real mail programs (Gmail web, Apple Mail, Outlook), light and dark, EN and PT: check layout, button, turn-off link, block plurals and the "45 min" duration format (contracts/email.md); record the outcome per mail program in the pull request description.
- Visual check at 320 and 1440 widths of `/account/reminders` and `/reminders/off/:token` (both states), EN and PT, against `docs/system-design/06-screens.md` (FR-040, Constitution VIII); record the result and the registry status in `docs/system-design/06-screens.md`.
