# Implementation Plan: Delete my account

**Branch**: `feature/036-delete-account` | **Date**: 2026-12-12 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `specs/036-delete-account/spec.md`

## Summary

A signed-in user chooses "Delete account" in the account menu, between "Export my data" and
"Sign out". The new `/account/delete` screen lists what will be erased, recommends exporting
first (link to `/account/export`) and says that recordings stay on the device. The user must
type the confirmation word ("DELETE" in English, "EXCLUIR" in Portuguese; case and surrounding
spaces are ignored). In one all-or-nothing transaction, the server then erases the account and
everything it owns, ends every session, and the user lands on the sign-in screen with "Your
account was deleted." Cancel or any other exit changes nothing. Signing in again creates a
new, empty account.

Approach (see [research.md](research.md)):

- **Erasure (R-03):** the schema already cascades every user table from `users`, and the 029
  trigger `usage_events_anonymize` re-keys usage events to a random id. A new
  `Accounts.delete_own_account(%Scope{})` locks the user row, collects the session token hashes,
  runs one `DELETE FROM users` and commits. There is a test fault point *after* the delete, so a
  midway failure is proven to roll back. There is no migration and no new dependency.
- **Delivery (R-02, R-05, R-06):** an authenticated `POST /account/delete` (session + CSRF, the
  only body parameter is `confirmation`). The server checks the word again against the account
  language before any write. On success it broadcasts `disconnect` to every *other* session's
  LiveView sockets, clears and renews the cookie session, and stores the flash
  `account_deleted: <locale>`. The sign-in page shows the notice once, in that language.
- **Screen (R-01, R-04, R-08, R-14):** a LiveView in the `:frame` live_session renders all texts
  with gettext. A TypeScript hook `AccountDelete` owns the button state (idle, armed, busy,
  failed, offline): it arms the button by matching the word on the client, sends the form with
  `fetch`, and keeps the user on the page with "Try again" when the deletion fails. There is no
  accent fill. The danger style appears only when armed.
- **Device (R-07):** after a `200`, the hook discards the account's pending outbox facts and
  day states, plus the device-owner key, then navigates. Recordings are never touched.
- **Tests (R-13):** ExUnit for the context, controller, LiveView and sign-in notice. Vitest
  for the hook and the outbox and store additions. Playwright for US1–US4, two tabs, offline,
  re-sign-in, both languages, a11y and the conformance audit, with fail-next/delay-next seams.

**Assumptions recorded (headless plan):**

- **The requesting tab's own LiveView socket is not broadcast a disconnect.** Its other tabs
  in the same browser share the token, so they reach sign-in on their next event or
  reconnection, which FR-008 allows. Rejected: broadcasting to all sockets, which races the
  hook's navigation and can replace the "account deleted" notice with the restricted one
  (R-05).
- **The notice language travels in the flash value.** Rejected: a query parameter, which
  repeats on reload, and keeping the session locale, which `put_locale` drops when signed out
  (R-06).
- **Arming happens on the client, and the server re-checks.** Rejected: a LiveView
  `phx-change` round trip, which fails offline and splits ownership of `disabled` (R-04).
- **Deletion requires JavaScript.** The button is rendered disabled, and the hook enables it.
  Without JS nothing can be erased, which is safe. Rejected: a no-JS form fallback, because a
  plain post cannot keep the user on the page on failure (FR-012).
- **"Export my data" on this page is an outline-button link, not accent-filled.** Rejected: an
  accent fill, which would compete visually with the destructive decision (R-14).
- **Gallery publications:** none exist until wave 006. `delete_own_account/1` is the single
  place where wave 006 adds the withdrawal, and wave 006 must handle the `on_delete: :restrict`
  FK from `gallery_plan_blocks.exercise_id` (R-10, data-model § 4).
- **Day-state records and the `fretmonk-owner` key are discarded too**, not only the outbox
  facts. They are the same account's device practice data. Rejected: keeping them, which would
  make the next account look like a "different owner" on this device (R-07).

## Technical Context

**Language/Version**: Elixir 1.20 / Erlang OTP 28 (mise.toml: erlang 28.5.0.9, elixir 1.20.5-otp-28); TypeScript ~5.9 on Node 24.23.0 (mise.toml)

**Primary Dependencies**: Phoenix 1.8 (`~> 1.8`), Phoenix LiveView 1.1+ (`JS.ignore_attributes`, `disconnected`/`reconnected` hook callbacks), Ecto SQL 3.13 / Postgrex, Gettext 1.x, Oban 2.20+. The existing `Metrics.Workers.RecordEvent` already skips deleted accounts, and this feature enqueues no job. No new dependency.

**Storage**: PostgreSQL 18 as the Docker Compose service `db` (`compose.yaml`, localhost:5432, `pg_isready` healthcheck, `docker compose up --wait`); psql, pg_dump and pg_restore run through `docker compose exec db`. No migration: the existing FK cascades and the `usage_events_anonymize` trigger define the erasure (data-model.md). On the client, IndexedDB `guitar-ritual` (outbox and day states, owner-scoped) and `localStorage["fretmonk-owner"]`.

**Testing**: ExUnit (`DataCase`, `ConnCase`, `Phoenix.LiveViewTest` + `LazyHTML`), Vitest 3 + happy-dom (`assets/test`), Playwright 1.65.2 (`@playwright/test` pinned to the image's version) against the e2e production build with the simulated Google provider and `/__test__` seams. `mix precommit`.

**Target Platform**: One Phoenix node (Linux) + managed PostgreSQL; evergreen desktop and mobile browsers from 320 to 1920 points wide. Toolchain through mise; local services through Docker Compose.

**Project Type**: Web application (Phoenix monolith: LiveView screens + TypeScript hooks).

**Performance Goals**: The whole flow takes under 1 minute for the user (SC-001). The server erasure for the largest expected account (500 exercises, 5 years of history: about 1,800 sessions and thousands of tempo entries) commits in under 2 s, because every cascade FK column is indexed (`*_user_id_*`, `plan_blocks.plan_id`, `video_clips.exercise_id`). Opening the screen runs no query beyond the session check.

**Constraints**: All-or-nothing (FR-012). Server-side word check before any write (FR-005). No account identifier in the request (FR-013). Every session ends (FR-008). At most once (FR-016). No hard-coded text (Principle V). WCAG 2.x AA. No horizontal overflow at 320. No accent fill, and danger only on the armed button or the error notice (Principle VIII, rule 2). Recordings untouched (Principle IV).

**Scale/Scope**: Up to 1,000 users and 100 concurrent; deletions are rare. The work is one new page route (LiveView `GET`), one controller `POST`, one context function, one hook, two outbox/store methods, about 30 catalog keys per language, one menu entry, one sign-in notice and two test seams.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

- [x] **I. Practice never stalls**: The feature is a separate account screen. It changes the outbox only by adding an owner-scoped `discardOwner`, which runs only after a confirmed deletion, and it never drops another owner's facts (R-07). The failure and offline messages use plain words, give the next step and show no error code (FR-012).
- [x] **II. Durable data on the server, timing/audio on the device**: The server is the source of truth for the erasure. The deleted id comes only from the session scope, and the request accepts no identifier (FR-013, data-model I-1). The feature has no timing or audio path.
- [x] **III. Timing and audio accuracy**: N/A. The feature does not touch the metronome, timer, tuner, recorder, clip timing or the session engine.
- [x] **IV. Privacy and untrusted content**:
  - Personal data (name, email, photo, `provider_uid`) is removed with the `users` row.
  - Usage events keep no link to the person (029 trigger).
  - Recordings are never touched, and the page says so (FR-004).
  - Logs record only `account_deleted` with the user id.
  - The JSON responses contain no account data.
  - The typed word is not logged.
- [x] **V. Accessible and bilingual by construction**:
  - Every string is in gettext (en + pt_BR), including both confirmation words, and the parity test enforces them.
  - The field has a visible label.
  - The armed state is announced and conveyed by enabling the button, not by color alone.
  - Busy and offline are announced politely, failure with `role="alert"`, and the sign-in notice through the polite live region with a `lang` attribute.
  - Targets are 44 points with visible focus.
  - One column from 320 to 1920 (contracts/ui-delete-screen.md § 6).
- [x] **VI. Agnostic specs, decisions in the plan**: `spec.md` stays technology-free, and every choice is here and in research.md. It is the simplest solution at the target scale: one SQL delete over the existing cascades, synchronous, with no job, tombstone, migration or new dependency (R-03, R-09).
- [x] **VII. Autonomous development**: Every acceptance scenario is automatable: ExUnit, Vitest, and Playwright with fail and delay seams, two browser contexts, offline emulation, and re-sign-in through the simulated provider. The 1440/320 comparison and the real screen-reader check go under "Pre-merge manual verification" in `tasks.md`, not as checkbox tasks.
- [x] **VIII. Design system conformance**:
  - Only documented components and `--fm-*` tokens: button variants (02 §1.1, including "Danger, on confirmation" for the armed state), card (02 §5), text field (02 §3), back link (02 §6.4), page header (02 §7) and notices (02 §8).
  - Zero accent fills, and danger only when armed or errored (rule 2).
  - No picture exists, so `06-screens.md` gets a registry row with a provisional "Deviations recorded" status and a § 8 composition with the states idle, armed, busy, failed and offline. The deviation recorded there: the 02 §1.4 two-step rule is satisfied by typing the word as the arming step.
  - 02 §6.3 is updated to list the menu action.
  - No durations, tempos or media times are formatted (rule 3 is not triggered).
  - No new variant (rule 4).
- [x] **Technology stack**: Phoenix context function, controller and LiveView for an account-menu screen; a TypeScript hook; PostgreSQL cascades and trigger; Gettext; IndexedDB for the device queue. Oban needs no change. No deviation.
- [x] **Repository language**: All artifacts are in en-US. Portuguese appears only as catalog values in the contract's key table.
- [x] **Screens named (workflow rule)**:
  - Delete screen `/account/delete`: no picture in `docs/system-design/screens/`. Its composition is recorded in `06-screens.md` § 8 by this feature. It builds from `02-components.md` §1.1, §1.4, §3, §5, §6.3, §6.4, §7 and §8, and from `04-patterns.md` §1.1, §2, §3.1, §3.2, §4 (states, focus, disabled, offline) and §5. `03-domain-components.md` does not apply (no domain component).
  - Account menu: no picture; 02 §6.3 is updated.
  - Sign-in screen: picture `sign-in.png` / `Login.dc.html`, unchanged layout. It gains one informational notice in the existing notice slot (03 §19, 02 §8), and its registry row's state list gets "account deleted".
- [x] **Route registry/audit task (workflow rule)**: `tasks.md` must carry a task that adds `/account/delete`:
  - to the `06-screens.md` § 2 registry, checked by `test/fretmonk_web/screen_registry_test.exs`;
  - to `SCREENS` and `isGated` in `e2e/support/screens.ts`;
  - to `VISITS` in `e2e/support/conformance.ts`, the runtime conformance audit.

  `POST /account/delete` and the `/__test__` seams are not page routes.

**Post-design re-check (after Phase 1):** all gates still pass. The design adds one context
function, one controller with a dedicated pipeline, one LiveView, one hook, two client store
methods, a sign-in notice and two test seams. It needs no migration and no new dependency.
There are no violations, so Complexity Tracking lists only design choices.

## Project Structure

### Documentation (this feature)

```text
specs/036-delete-account/
├── plan.md              # This file
├── research.md          # Phase 0: decisions R-01 … R-14
├── data-model.md        # Phase 1: erasure set, kept/anonymized data, invariants, device data, state machine
├── quickstart.md        # Phase 1: validation guide
├── contracts/
│   ├── http-delete.md       # GET /account/delete, POST /account/delete, GET /sign-in notice, test seams
│   └── ui-delete-screen.md  # menu entry, DOM ids, hook state machine, catalog keys, a11y
├── checklists/          # from specify/clarify
└── tasks.md             # Phase 2 (/speckit-tasks; not created here)
```

### Source Code (repository root)

```text
lib/fretmonk/
└── accounts.ex                                # NEW delete_own_account/1 (transaction, lock, token hashes, fault points); delete_account/1 kept
lib/fretmonk_web/
├── router.ex                                  # :account_delete pipeline; live "/account/delete"; post "/account/delete"; /__test__ seams
├── account_deletion.ex                        # NEW confirmation_word/1, confirmation_matches?/2
├── controllers/account_delete_controller.ex   # NEW create/2: 200 | 401 | 422 | 503
├── controllers/page_controller.ex             # sign_in/2 reads the :account_deleted flash
├── controllers/page_html/sign_in.html.heex    # #notice-account-deleted
├── controllers/test_support_controller.ex     # fail_next_delete/2, delay_next_delete/2
├── live/account_delete_live.ex                # NEW AccountDeleteLive
└── components/account_menu.ex                 # #account-delete-link entry
priv/gettext/{en,pt_BR}/LC_MESSAGES/default.po, priv/gettext/default.pot   # account.delete.*, login.account_deleted.*
assets/js/
├── account_delete.ts                          # NEW AccountDelete hook + pure helpers + discardOwnerData
├── practice/outbox.ts                         # Outbox.discardOwner(ownerId)
├── practice/store.ts                          # PracticeStore.removeOwner(ownerId) (MemoryStore, IdbStore)
└── app.ts                                     # register the hook
assets/css/app.css                             # delete screen + armed danger button styles (tokens only)
assets/test/account_delete.test.ts             # NEW Vitest; practice_outbox.test.ts extended
test/fretmonk/accounts/delete_account_test.exs                      # NEW
test/fretmonk_web/controllers/account_delete_controller_test.exs   # NEW
test/fretmonk_web/live/account_delete_live_test.exs                # NEW
test/fretmonk_web/controllers/page_controller_test.exs             # notice cases
test/support/                                  # reuse data_export_fixtures.ex (full account) for the erasure tests
e2e/tests/account-delete.spec.ts               # NEW US1–US4, two tabs, offline, re-sign-in, layout 320/1440
e2e/tests/a11y.spec.ts                         # add /account/delete
e2e/support/screens.ts, e2e/support/conformance.ts   # add /account/delete
docs/system-design/06-screens.md               # registry row + § 8 composition and states; sign-in states list
docs/system-design/02-components.md            # § 6.3 lists "Delete account"
```

**Structure Decision**: This is the existing Phoenix monolith, with no new top-level
directory.

- Domain logic stays in the `Fretmonk.Accounts` context in `lib/fretmonk/accounts.ex`, which
  owns users and sessions.
- The web layer is in `lib/fretmonk_web/`: router, `controllers/`, `live/`,
  `components/account_menu.ex`, and a small `account_deletion.ex` for the catalog word.
- The client hook is in `assets/js/` next to `practice/`, with Vitest in `assets/test/`.
- Browser tests are in `e2e/tests/`, with helpers in `e2e/support/`.
- Catalogs are in `priv/gettext/`, and design records in `docs/system-design/`.

All of these directories exist today.

## Phase 0 / Phase 1 outputs

- [research.md](research.md) resolves every unknown. The Technical Context has no "NEEDS
  CLARIFICATION" left.
- [data-model.md](data-model.md), [contracts/](contracts/) (2 files) and
  [quickstart.md](quickstart.md) are produced.
- The agent context file was not changed, because `AGENTS.md` holds project rules, not
  per-feature context.

## Complexity Tracking

No constitution violations. The table records the non-obvious design choices so reviewers
and the `analyze` gate can check them.

| Choice | Why Needed | Simpler Alternative Rejected Because |
|---|---|---|
| Client hook with `fetch` instead of a plain form post | FR-012 needs the user to stay on the page with "Try again". FR-017 needs the device queue discarded after success and before navigation. FR-016 needs repeat submits ignored. | A native post navigates away on failure and leaves no moment to clean the device queue. A LiveView event cannot clear the cookie session. |
| Dedicated `:account_delete` pipeline answering `401`/`422` as JSON | `fetch` would silently follow a `302`. The pipeline needs `fetch_flash` to set the post-deletion notice. | Reusing `:export_download` lacks `fetch_flash` and ties deletion to the export contract. |
| Fault point *after* the `DELETE`, inside the transaction | Proves that a failure midway through the cascade leaves everything intact (US4, SC-004). | A fault before the delete would only prove that nothing ran, not that a partial erasure rolls back. |
| Disconnect broadcast to other sessions only | Ends other devices' LiveViews at once, without racing the deleting tab's navigation and notice. | Broadcasting to every session lets the requester's rejoin redirect with the restricted flash first. |
| Locale carried in the flash value | The notice must be in the deletion-time language, while the signed-out page follows `accept-language`. | A query parameter shows the notice again on reload, and the session locale is dropped for signed-out visitors. |
| `JS.ignore_attributes` on the hook-owned state attributes | Texts and the confirmation word must re-render on a language switch while the armed, busy, failed and offline state survives. | `phx-update="ignore"` would freeze the texts and the word in the previous language. |
