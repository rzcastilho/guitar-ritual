# Research: Delete my account

**Feature**: `036-delete-account` | **Date**: 2026-12-12 | **Plan**: [plan.md](plan.md)

Each decision below resolves an unknown or a design choice from the Technical Context. The
facts about the repository were read from the code on this branch (commit `4e994be`).

## Repository facts that shape the design

- **Every user table already cascades from `users`.** `user_sessions`, `exercises`, `plans`,
  `plan_changes`, `practice_day_states`, `practice_sessions` and `practice_tempo_entries` all
  reference `users` with `on_delete: :delete_all`. `video_clips`, `audio_items` and (through
  plans) `plan_blocks` cascade from their parents. Tablature and fretboard material are columns
  or child rows of `exercises`. One `DELETE FROM users WHERE id = $1` erases the whole account.
- **Usage events are already anonymized by the database.** Migration
  `20261211202028_create_usage_events.exs` installs the trigger `usage_events_anonymize`
  (`BEFORE DELETE ON users`). It moves every event of the deleted id to one new
  `gen_random_uuid()` in the same transaction. `usage_events` has no FK to `users`.
- **Queued usage events for a deleted account write nothing.**
  `Fretmonk.Metrics.Workers.RecordEvent` locks the user row `FOR KEY SHARE` and inserts only
  when it exists. This is stricter than the spec allows (FR-007 accepts a late write under a
  dead id), so no change is needed.
- **`Fretmonk.Accounts.delete_account/1` exists** (`Repo.delete(user)`, "no UI yet; entry point
  for the future account-deletion flow"). Only `test/fretmonk/metrics/anonymization_test.exs`
  calls it.
- **Sessions are server-side rows.** The cookie holds a random token, and only its SHA-256 is
  stored in `user_sessions.token_hash`. Every LiveView socket of a session joins the topic
  `"user_sessions:" <> Base.url_encode64(token_hash)` (`Accounts.live_socket_id/1`).
  `UserAuth.on_mount(:require_authenticated)` checks the token again on every mount,
  reconnect and client event.
- **The device outbox is keyed by owner.** Each IndexedDB record (`assets/js/practice/store.ts`,
  DB `guitar-ritual`) has an `owner_id`. Day states use the key `owner|date|weekday`, and
  `localStorage["fretmonk-owner"]` records the device owner. A new account gets a new id, so an
  old account's facts are never sent under it.
- **Gallery publications are Team-only today.** `gallery_plans` has `team_key NOT NULL` and no
  user owner. No user-owned publication row exists in the schema.
- **Copies are physical.** Copying a gallery plan creates the user's own `plans`, `plan_blocks`
  and `exercises` rows with `source_key/source_title/source_author` text
  (`plans_source_consistent` requires `source_author = 'team'`). `exercises.template_id`
  points only at Team templates (`user_id IS NULL`); the code writes no other value.

## R-01 — Where the deletion screen lives

- **Decision**: A new LiveView `FretmonkWeb.AccountDeleteLive` at `GET /account/delete`, in the
  existing `:frame` live_session (signed-in only, `FrameHooks`), next to `/account/export`. The
  account menu gets an outline-button link "Delete account" between "Export my data" and
  "Sign out".
- **Rationale**: Mirrors 035 (clarification 1). The stack row "CRUD screens … account menu"
  names LiveView. The `:frame` session already redirects signed-out visitors to
  `/sign-in?return_to=…` with the restricted notice (FR-001 edge case).
- **Alternatives considered**: A modal inside the account menu was rejected. It has no room for
  the explanation (FR-002–FR-004), it is not a registry route, and the clarification fixes the
  route. Putting it in the `:plan` live_session was rejected because that session exists only
  for the Plan leave guard.

## R-02 — How the deletion request is sent

- **Decision**: The screen's real form (`id="account-delete-form"`,
  `action="/account/delete"`, `method="post"`) is intercepted by a TypeScript hook,
  `AccountDelete`. The hook sends it with `fetch` (`x-csrf-token` header,
  `credentials: "same-origin"`, body `confirmation=<typed text>`) and acts on a JSON answer:
  `200` success, `401` no session, `422` word mismatch, `503` failure. The route is
  `POST /account/delete` → `FretmonkWeb.AccountDeleteController.create/2`, behind a new
  `:account_delete` pipeline: `accepts json`, `fetch_session`, `fetch_flash`,
  `protect_from_forgery`, `fetch_current_scope`, `put_locale`. The request carries no account
  identifier (FR-013).
- **Rationale**: A plain form post would leave the page on failure. FR-012 needs the user to stay
  on the page with a "Try again" action, and FR-017 needs client code to run after success but
  before navigation (discarding the device queue). A `fetch` call would silently follow a `302`
  for a signed-out request, so the controller answers `401` itself (same reasoning as 035 R-02).
- **Alternatives considered**: A LiveView `phx-submit` event was rejected. A LiveView cannot
  change the cookie session, so it cannot end the session or set the post-deletion flash. A
  `DELETE /account` verb was rejected for symmetry with 035's `POST /account/export` and because
  HTML forms cannot send `DELETE` without method override. Reusing the `:export_download`
  pipeline was rejected: it lacks `fetch_flash`, and its name ties it to export.
- **No-JS behavior**: The delete button is rendered `disabled`, and only the hook enables it, so
  without JavaScript the account cannot be deleted. That is safe: nothing is erased. It is
  recorded as a known limit (the whole frame needs JavaScript today).

## R-03 — All-or-nothing erasure

- **Decision**: A new `Fretmonk.Accounts.delete_own_account(%Scope{})` runs one
  `Repo.transaction`:
  1. `SELECT … FROM users WHERE id = ^scope.user.id FOR UPDATE`. If there is no row, the result
     is `{:error, :not_found}` (already deleted, FR-016).
  2. `SELECT token_hash FROM user_sessions WHERE user_id = ^id`, kept to disconnect sockets
     after commit.
  3. `DELETE FROM users WHERE id = ^id`. FK cascades remove all owned rows, and the
     `usage_events_anonymize` trigger rewrites the events' id (FR-007).
  4. `FaultInjection.maybe_fail!(:account_delete, id)`. In test and e2e builds this raises
     *after* the cascade, so a "midway" failure is proven to roll back everything (US4,
     SC-004).
  5. `FaultInjection.maybe_delay!(:account_delete, id)`. A seam for the busy state and the
     double-submit test.

  It returns `{:ok, %{locale: user.locale, socket_ids: [...]}}`, `{:error, :not_found}` or
  `{:error, :failed}` (any `DBConnection.ConnectionError`/`Postgrex.Error`/injected fault, with
  rollback). The existing `delete_account/1` stays as the low-level primitive used by feature
  029's tests. `delete_own_account/1` is the only entry point used by the web layer.
- **Rationale**: The database already defines the cascade, so one statement inside one
  transaction is the simplest correct implementation (Principle VI). The row lock serializes
  two concurrent submits: the second waits, then finds no row (FR-016). Gallery publications
  have no user-owned table yet (R-10), so the function holds the single place where wave 006
  adds "withdraw publications" to the same transaction.
- **Alternatives considered**: Deleting table by table in Elixir was rejected. It duplicates the
  FK graph and can miss a table that a later feature adds. An Oban job (asynchronous deletion)
  was rejected: FR-015 asks for immediate deletion, and FR-012 needs a synchronous outcome to
  show. Soft delete with a grace period is excluded by FR-015.

## R-04 — Confirmation word and matching rule

- **Decision**: The word is the catalog key `account.delete.confirm_word`, with the en value
  `DELETE` and the pt_BR value `EXCLUIR`. One server function,
  `FretmonkWeb.AccountDeletion.confirmation_matches?(input, locale)`, compares
  `String.downcase(String.trim(input))` with the downcased word of the account's interface
  language, rendered with `Gettext.with_locale/3`. The controller calls it before any write. A
  mismatch answers `422` and erases nothing (FR-005, SC-005). The client applies the same rule to
  arm the button: `input.trim().toLowerCase() === word.toLowerCase()`, with the word read from
  `data-confirm-word` on the form, which the server renders in the current language.
- **Rationale**: The word lives in the catalog (Principle V: no hard-coded text). Both words are
  ASCII, so plain lower-casing is exact on both sides. Only the current language's word matches,
  because the server reads the locale from the account, not from the request.
- **Alternatives considered**: Arming through a LiveView `phx-change` round trip was rejected. It
  does not work while disconnected, and it would split ownership of the button's `disabled`
  attribute between the server and the hook. Accepting either language's word was rejected by
  the clarification.

## R-05 — Ending every session on every device and tab

- **Decision**: The transaction deletes every `user_sessions` row through the cascade, which
  invalidates every cookie at once. After commit, the controller broadcasts `"disconnect"` on
  `Accounts.live_socket_id` for every collected `token_hash` *except the requesting session's*.
  Sockets of other devices then reconnect, fail `on_mount`, and go to `/sign-in`. The requesting
  browser's other tabs share its token. Their next event or reconnection fails the
  `revalidate_session` hook or `on_mount` and sends them to `/sign-in` (FR-008: "on their next
  request or reconnection").
- **Rationale**: Disconnecting the requesting tab's own socket would race the hook's navigation.
  The LiveView rejoin would redirect to `/sign-in` with the restricted flash and could replace
  the "account deleted" notice. The requesting tab leaves by full navigation anyway.
- **Alternatives considered**: Broadcasting to all sessions was rejected (the race above).
  Broadcasting nothing was rejected: other devices' idle LiveViews would keep showing deleted
  data until their next interaction.
- **Response**: The success path calls `configure_session(renew: true)` and `clear_session()`,
  then `put_flash(:account_deleted, locale)`. The browser keeps a fresh session cookie with only
  the flash. `fetch` stores the `Set-Cookie`, and the hook then calls
  `window.location.assign("/sign-in")`.

## R-06 — The "Your account was deleted." notice

- **Decision**: `PageController.sign_in/2` reads `Phoenix.Flash.get(flash, :account_deleted)`.
  When it holds a supported language code, it renders a new
  `<.notice id="notice-account-deleted" kind={:info}>` inside the existing polite
  `#sign-in-notice` live region. The notice text is rendered with
  `Gettext.with_locale(FretmonkWeb.Gettext, gettext_locale(code), …)` and the element gets
  `lang={code}`. It takes precedence over the restricted notice. The flash is consumed by that
  request, so a reload shows nothing (FR-008 "shown once").
- **Rationale**: Once the session is cleared, the sign-in page's language comes from
  `accept-language`, which can differ from the language the account used. Carrying the code in
  the flash keeps the notice in the deletion-time language without changing the rest of the
  public page. The `lang` attribute lets assistive technology pronounce it correctly (NFR-5.9).
- **Alternatives considered**: A query parameter (`/sign-in?deleted=1`) was rejected. It
  reappears on reload or when the URL is shared, so the notice would not appear once. Keeping the
  session `"locale"` was rejected because `put_locale` deliberately drops it for signed-out
  visitors.

## R-07 — Discarding the account's pending practice facts on the device

- **Decision**: On a `200` answer, before navigating, the hook calls a new
  `discardOwnerData(ownerId)` (`assets/js/account_delete.ts`). `ownerId` is
  `currentOwnerId()`, read before the request. The call does three things:
  1. A new `Outbox.discardOwner(ownerId)` (serialized with the store mutations) removes every
     outbox record with that `owner_id` and refreshes the pending counts.
  2. A new `PracticeStore.removeOwner(ownerId)` (`MemoryStore` + `IdbStore`) removes the owner's
     day-state records.
  3. `localStorage["fretmonk-owner"]` is removed when it equals `ownerId`.

  Then `outbox.stop()` detaches the `beforeunload` guard, because pending facts of *other*
  owners must not block the navigation. Any failure in this cleanup is swallowed, and the
  navigation still happens. Recording storage (MediaRecorder/IndexedDB recordings) is never
  touched (Principle IV, FR-004).
- **Rationale**: FR-017 asks for "on the device that deletes the account". Owner-scoped records
  make the discard exact. Even if the cleanup fails, the old facts can never be sent under
  another account (the owner id differs), and the server refuses them (R-09).
- **Alternatives considered**: Deleting the whole IndexedDB database was rejected. It would drop
  another account's pending facts on a shared device. Doing the cleanup *before* the request was
  rejected: if the deletion fails, the user would lose queued practice facts (FR-012: nothing
  changes on failure).

## R-08 — Screen states: idle, armed, busy, failed, offline

- **Decision**: The hook owns a small pure state machine, `idle | armed | busy | failed |
  offline`, exported for Vitest:
  - `idle`: the word does not match. The button is `disabled`, has the neutral outline style,
    and `data-armed="false"`.
  - `armed`: the word matches. The button is enabled, uses the "Danger, on confirmation" variant
    (02 §1.1), and has `data-armed="true"`.
  - `busy`: the request is in flight. The button is disabled with `aria-busy="true"`, a spinner
    and a polite "Deleting your account…" message are shown, and repeat submits are ignored.
  - `failed`: an error notice (`role="alert"`) with "Try again". Retry re-sends the current
    input (FR-012).
  - `offline`: from `connection.ts` `isOffline()`, `online`/`offline` events and the hook's
    `disconnected`/`reconnected` callbacks. The button is disabled and a neutral notice says a
    connection is needed. When the connection returns, the previous state is restored.

  The hook-owned attributes (`disabled`, `hidden`, `aria-busy`, `aria-disabled`, `data-armed`,
  `data-delete-state`) are protected with `JS.ignore_attributes`, so a language switch
  re-renders the texts while the state survives (035 R-08 pattern). The hook re-reads
  `data-confirm-word` in `updated()` and re-evaluates the match.
- **Rationale**: Same proven pattern as the export hook. Offline works because nothing needs a
  server round trip to decide the state.
- **Alternatives considered**: Server-rendered states were rejected for the same reason as in
  R-04.

## R-09 — Facts that arrive after deletion

- **Decision**: No server change. `POST /practice/facts` already answers `401` without a scope,
  and every session row is gone. If a fact request is mid-flight during the deletion, the FK on
  `user_id` makes its insert fail after commit (`Postgrex.Error` → `503`), and the retry gets
  `401`. A fact cannot recreate data, because every practice table requires an existing user
  row. An ExUnit test pins this: after deletion, `Practice.record_fact/2` with the stale scope
  writes no row.
- **Rationale**: The database invariant already covers FR-017's server half.
- **Alternatives considered**: A deleted-accounts tombstone table was rejected. It would keep an
  identifier of the deleted person, which goes against FR-007, and it is unnecessary.

## R-10 — Gallery publications (Story 3)

- **Decision**: Nothing to withdraw today, because no user-owned publication rows exist.
  `delete_own_account/1` documents the single place where wave 006 adds the withdrawal inside the
  same transaction. The test suite proves FR-010/FR-011 as they can be tested now:
  - Another user's own plans, blocks, exercises, tempo entries and sessions are unchanged
    (deep equality before and after).
  - Their copy of a Team gallery plan, including `source_key/source_title/source_author`, is
    unchanged.
  - The Team `gallery_plans`/`gallery_plan_blocks`/template exercises are unchanged.
  - The gallery listing is identical.
- **Risk recorded for wave 006**: `gallery_plan_blocks.exercise_id` references `exercises` with
  `on_delete: :restrict`. If user publications point their blocks at the author's own exercise
  rows, account deletion would fail with an FK error until the publication is withdrawn first.
  Wave 006 must withdraw publications before the user `DELETE` in the same transaction (EC-8.7).
- **Alternatives considered**: Building a stub publication table now was rejected as out of scope
  (wave 006 owns the model).

## R-11 — Other users' data is never changed

- **Decision**: The FKs that *nilify* instead of cascade (`practice_tempo_entries.exercise_id`,
  `practice_*.plan_id`, `exercises.template_id`) only ever point at the same user's rows or at
  Team templates. This invariant is pinned by the FR-010 test (another user's rows are
  byte-identical after deletion) and recorded in [data-model.md](data-model.md) § 3.
- **Rationale**: A nilify on another user's row would be a silent FR-010 violation. The test
  catches any future code path that breaks the invariant.

## R-12 — Signing in again

- **Decision**: No change. `Accounts.sign_in_with_identity/2` upserts on
  `[:provider, :provider_uid]`. With the old row gone, it inserts a new row with a new UUID,
  default theme and animation, the detected language, and `welcomed_at = nil` (first-sign-in
  welcome). It also records a fresh `account_created` usage event. An e2e test covers delete →
  sign in with the same simulated Google identity → empty account + welcome.

## R-13 — Test strategy and seams

- **Decision**:
  - **ExUnit**:
    - `test/fretmonk/accounts/delete_account_test.exs`: erasure of every table, anonymized
      events, other user unchanged, Team content unchanged, injected failure rolls back,
      already-deleted returns `:not_found`, late fact writes nothing.
    - `test/fretmonk_web/controllers/account_delete_controller_test.exs`: 200 + flash + session
      cleared, 401 signed out, 422 wrong or other-language word, 503 on injected failure with
      the session still valid, CSRF required, a `user_id` param is ignored.
    - `test/fretmonk_web/live/account_delete_live_test.exs`: elements, ids, both languages,
      signed-out redirect.
    - `page_controller_test.exs`: the notice appears once and in the flash locale.
    - `account_menu` test: entry order.
  - **Vitest**: `assets/test/account_delete.test.ts` covers matching, the state machine, the
    response handling and `discardOwnerData`. The store and outbox tests are extended for
    `removeOwner`/`discardOwner`.
  - **Playwright**: `e2e/tests/account-delete.spec.ts` covers US1–US4, two tabs, offline, both
    languages, keyboard only, re-sign-in, and the 320/1440 layout. `a11y.spec.ts` is extended.
  - **Test seams**: `POST /__test__/account/fail-next-delete` and
    `POST /__test__/account/delay-next-delete?ms=N` on `TestSupportController`, using the existing
    `arm`/`arm_delay` helpers and the `:account_delete` fault key.
- **Rationale**: Same layering as 035. Every acceptance scenario is automatable, and only the
  1440/320 picture comparison is manual (Principle VIII).

## R-14 — Design-system composition (no picture)

- **Decision**: The page is built only from documented components:
  - page header with back link (02 §6.4, §7);
  - a card "What will be erased" with six items and the sentence "This cannot be undone" (02 §5);
  - a card "Before you go" with the export suggestion and an outline-button link
    "Export my data" to `/account/export`, called the recommended first step;
  - a neutral notice about recordings on the device (02 §8);
  - a text field labelled "Type DELETE to confirm" / "Digite EXCLUIR para confirmar", with the
    word also shown in the label (02 §3);
  - an action row: an outline link "Cancel" → `/plan`, and the delete button (disabled outline
    at rest, "Danger, on confirmation" variant when armed).

  The page has **no accent-filled control**. The 02 §1.4 two-step rule ("first press arms,
  second executes") is met by the typed word as the arming step, and this is recorded as a
  deviation in `06-screens.md` § 8. The registry row is added with status "Deviations recorded
  (provisional…)", like 035, and 02 §6.3 is updated to list the new menu action.
- **Rationale**: Constitution VIII rules 1–2 and 4. The audit checks that the danger color
  appears only on an armed or errored element, that there is one `h1`, that the back link sits
  above it, and that every field has a visible label.
- **Alternatives considered**: An accent-filled "Export my data" was rejected. Visually it would
  compete with the destructive decision, and the spec only calls export "recommended", not the
  page's primary action. A danger-filled button was rejected: no such variant exists in 02 §1.1
  (rule 4 would need a new variant).
