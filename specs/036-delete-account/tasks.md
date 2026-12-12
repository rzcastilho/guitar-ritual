---

description: "Task list for Delete my account"
---

# Tasks: Delete my account

**Input**: Design documents from `/specs/036-delete-account/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/http-delete.md, contracts/ui-delete-screen.md, quickstart.md

**Tests**: Included. The plan (R-13) and constitution principle VII require every acceptance scenario to be automated: ExUnit, Vitest and Playwright.

**Organization**: Tasks are grouped by user story. US1 (P1) is the MVP and carries the screen, the endpoint and the erasure. US2 and US3 (P1) and US4 (P2) are verified increments on top of it, each with its own tests and the small pieces of behavior only it needs.

**Data model note**: This feature adds no migration, table or field (data-model.md § 1). There are no new constrained fields to cite. Erasure follows the existing FK cascades and the 029 trigger `usage_events_anonymize` (data-model.md § 1–2).

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies on incomplete tasks)
- **[Story]**: US1–US4, from spec.md
- Paths are relative to the repository root

## Path Conventions

Phoenix monolith: `lib/fretmonk/` (contexts), `lib/fretmonk_web/` (router, controllers, LiveViews, components), `assets/js/` + `assets/test/` (TypeScript hooks, Vitest), `e2e/` (Playwright), `priv/gettext/` (catalogs), `docs/system-design/` (design records).

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: Catalog keys and design records every story depends on. No migration and no new dependency.

- [X] T001 [P] Add every `account.delete.*` and `login.account_deleted.*` key from contracts/ui-delete-screen.md § 5 (en and pt_BR values, incl. `account.delete.confirm_word` = DELETE / EXCLUIR) to `priv/gettext/default.pot`, `priv/gettext/en/LC_MESSAGES/default.po` and `priv/gettext/pt_BR/LC_MESSAGES/default.po`
- [X] T002 [P] Record the screen in `docs/system-design/06-screens.md`: add the `/account/delete` row to the § 2 registry (provisional status "Deviations recorded (provisional: 1440/320 comparison pending operator pre-merge verification)" and no picture), a § 8 composition with the states idle, armed, busy, failed and offline (per plan Constitution Check VIII, incl. the 02 §1.4 two-step deviation), and add "account deleted" to the sign-in row's state list
- [X] T003 [P] Update `docs/system-design/02-components.md` § 6.3 so the account menu lists "Delete account" between "Export my data" and "Sign out"

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Core pieces every story uses: the erasure function, the confirmation-word helper, the route skeleton and the test seam.

**⚠️ CRITICAL**: No user story work can begin until this phase is complete

- [X] T004 Implement `Accounts.delete_own_account(%Scope{})` in `lib/fretmonk/accounts.ex` per research R-03 and data-model.md § 1: inside one `Repo.transaction`, `SELECT … FOR UPDATE` the user row, collect session token hashes into `socket_ids`, run `DELETE FROM users WHERE id = $1` (id from the scope only, FR-013), then call the `:account_delete` `FaultInjection` point *after* the delete; return `{:ok, %{locale: l, socket_ids: ids}}`, `{:error, :not_found}` (no user row, zero writes) or `{:error, :failed}`. Keep the existing `delete_account/1`
- [X] T005 [P] Create `lib/fretmonk_web/account_deletion.ex` with `confirmation_word/1` (gettext word for a locale) and `confirmation_matches?/2` (trim + case-insensitive equality with that locale's word only; `false` for nil/missing/empty)
- [X] T006 Add routes to `lib/fretmonk_web/router.ex`: the `:account_delete` pipeline (`accepts ["json"]`, `fetch_session`, `fetch_flash`, `protect_from_forgery`, `fetch_current_scope`, `put_locale`), `live "/account/delete", AccountDeleteLive` in `live_session :frame` under `[:browser, :require_authenticated]`, `post "/account/delete", AccountDeleteController, :create`, and the two `/__test__/account/fail-next-delete` and `/__test__/account/delay-next-delete` routes next to the export seams (contracts/http-delete.md § 1, 2, 4)
- [X] T007 Add `fail_next_delete/2` and `delay_next_delete/2` (with `ms` validation, `422` on invalid) to `lib/fretmonk_web/controllers/test_support_controller.ex`, using `FaultInjection` key `:account_delete` scoped to the user id, same pattern as `fail_next_export`/`delay_next_export`

**Checkpoint**: Foundation ready. `delete_own_account/1`, the word helper, the routes and the seams exist.

---

## Phase 3: User Story 1 - Close my account and erase my data (Priority: P1) 🎯 MVP

**Goal**: A signed-in user opens "Delete account" from the menu, reads what will be erased, types the word, and the account and all its data are erased, every session ends and they land on sign-in with "Your account was deleted."

**Independent Test**: Sign in with a user that has exercises, plans, tempo entries and sessions; delete the account; the user lands on sign-in with the notice (once, in their language), none of their data remains, and signing in again yields an empty new account.

### Tests for User Story 1

> Write these first and confirm they fail before the implementation.

- [X] T008 [P] [US1] Context test in `test/fretmonk/accounts/delete_account_test.exs` using the full-account fixture from `test/support/data_export_fixtures.ex`: after `delete_own_account/1` the user, sessions, exercises (+ clips/audio), plans, blocks, plan changes, tempo entries, practice sessions and day states are gone; `usage_events` survive re-keyed to one new id; second call returns `{:error, :not_found}` with zero writes (I-4); a stale-scope `Practice.record_fact/2` writes nothing (I-5); signing in again with the same `provider_uid` creates a new empty user (I-6)
- [X] T009 [P] [US1] Controller test in `test/fretmonk_web/controllers/account_delete_controller_test.exs`: `200` JSON `{"status":"deleted","redirect":"/sign-in"}` with `account_deleted` flash carrying the locale and a cleared session; `401` with no session (no flash); `403` with a bad CSRF token; `422` for missing, wrong and other-language words with nothing erased; an `id`/`user_id` parameter is ignored (I-1, FR-013); a concurrent second call gets `401` without the flash (FR-016)
- [X] T010 [P] [US1] LiveView test in `test/fretmonk_web/live/account_delete_live_test.exs`: signed-out redirect to `/sign-in?return_to=…`; all ids from contracts/ui-delete-screen.md § 2 render; exactly one `h1`; submit rendered `disabled`; no accent-filled button; the confirmation word and label follow the account language (en and pt_BR); the account menu shows `#account-delete-link` between `#account-export-link` and `#sign-out`
- [X] T011 [P] [US1] Sign-in notice cases in `test/fretmonk_web/controllers/page_controller_test.exs`: flash `account_deleted: "en"|"pt_BR"` renders `#notice-account-deleted` with the matching `lang` inside `#sign-in-notice` and replaces the restricted notice; a reload shows none; an unsupported or tampered value shows none
- [X] T012 [P] [US1] Vitest tests in `assets/test/account_delete.test.ts` for the pure helpers `matches`, `inputChanged`, `canSubmit`, `connectionChanged`, `outcome` and `discardOwnerData` (contracts/ui-delete-screen.md § 3; `discardOwnerData` never throws and keeps other owners' data); extend `assets/test/practice_outbox.test.ts` for `Outbox.discardOwner` and the store `removeOwner` for both `MemoryStore` and `IdbStore`
- [X] T013 [P] [US1] Playwright test in `e2e/tests/account-delete.spec.ts` (US1 part): seed an account, open the menu, delete in English, land on `/sign-in` with `#notice-account-deleted`, reload shows no notice, DB-visible data is gone, re-sign-in shows an empty new account with the welcome; pt_BR run with "EXCLUIR" and a Portuguese notice; the other language's word does not arm the button

### Implementation for User Story 1

- [X] T014 [P] [US1] Create `lib/fretmonk_web/controllers/account_delete_controller.ex` `create/2` per contracts/http-delete.md § 2: `401` without scope; `422` when `AccountDeletion.confirmation_matches?/2` fails (before any write); call `Accounts.delete_own_account/1`; on `:ok` broadcast `"disconnect"` to every `socket_ids` entry except the requester's own `live_socket_id`, log `account_deleted` with the user id only (never the typed word, email or name), `configure_session(renew: true)`, `clear_session()`, `put_flash(:account_deleted, locale)`, respond `200`; `:not_found` → clear session, `401`; `:failed` → `503`. JSON bodies carry no account data
- [X] T015 [US1] Update `sign_in/2` in `lib/fretmonk_web/controllers/page_controller.ex` to read the `:account_deleted` flash (accept only supported locale codes) and pass it to the template; it takes precedence over the restricted notice for that request
- [X] T016 [US1] Add `#notice-account-deleted` (`.notice.notice-info`, `lang` = deletion language, title and text from `login.account_deleted.*` in that language) inside `#sign-in-notice` in `lib/fretmonk_web/controllers/page_html/sign_in.html.heex`
- [X] T017 [P] [US1] Add the `#account-delete-link` outline entry (`<.link navigate={~p"/account/delete"} class="outline-button account-action">`, neutral at rest) between the export link and `#sign-out` in `lib/fretmonk_web/components/account_menu.ex`
- [X] T018 [US1] Create `lib/fretmonk_web/live/account_delete_live.ex` (`AccountDeleteLive`, wrapped in `<Layouts.frame>`) rendering the whole DOM of contracts/ui-delete-screen.md § 2: back link above the single `h1`, erased-items card with the six items, export card with `#account-delete-export-link` → `/account/export`, recordings notice, the form (`phx-hook="AccountDelete"`, `data-confirm-word`, `data-delete-state="idle"`, `data-signin-url`, CSRF token), labelled field, Cancel link to `/plan`, disabled submit, status/busy/error/offline regions, and `JS.ignore_attributes` on the hook-owned attributes; all text via gettext; no query beyond the session check
- [X] T019 [P] [US1] Add `Outbox.discardOwner(ownerId)` in `assets/js/practice/outbox.ts` and `PracticeStore.removeOwner(ownerId)` (`MemoryStore` and `IdbStore`) in `assets/js/practice/store.ts`; only the given owner's records are removed, recordings are never touched (data-model.md § 5)
- [X] T020 [US1] Create `assets/js/account_delete.ts` with the pure helpers and the `AccountDelete` hook per contracts/ui-delete-screen.md § 3 (arming on the client, `fetch` with `x-csrf-token`, outcome handling, `discardOwnerData` then `outbox.stop()` then `location.assign` on `200`, `401` → sign-in without notice, `updated` re-reads the word on language switch, ignore repeated submits while busy) and register the hook in `assets/js/app.ts` (depends on T019)
- [X] T021 [P] [US1] Add the delete screen and armed danger-button styles to `assets/css/app.css` using `--fm-*` tokens only: no accent fill, danger styling only on `#account-delete-submit[data-armed="true"]` and `#account-delete-error`, 44-point targets, visible focus, one column with no horizontal overflow at 320 (contracts/ui-delete-screen.md § 6)

**Checkpoint**: US1 works end to end. Deleting with the right word erases everything and lands on sign-in with the notice.

---

## Phase 4: User Story 2 - Change my mind (Priority: P1)

**Goal**: Cancelling, the back link or any other exit leaves data, session and preferences unchanged, and a wrong word cannot erase anything.

**Independent Test**: Open the screen, type the word, click Cancel (or go back): everything is intact and the user is on the Plan screen.

### Tests for User Story 2

- [X] T022 [P] [US2] Add to `e2e/tests/account-delete.spec.ts`: type the word then click `#account-delete-cancel` → `/plan`, session and data intact; the back link `#account-delete-back` does the same; browser back and closing the tab erase nothing; wrong, empty and other-language words keep `#account-delete-submit` disabled and not danger-styled; the keyboard path (back → export link → field → Cancel → Delete when armed → retry) with visible focus (SC-005, SC-006)
- [X] T023 [P] [US2] Add to `test/fretmonk_web/controllers/account_delete_controller_test.exs` a case table for words that must not erase (empty, whitespace only, other language, partial) asserting the user and a sample of owned rows are unchanged (FR-005, SC-005)

### Implementation for User Story 2

- [X] T024 [US2] Verify and fix in `lib/fretmonk_web/live/account_delete_live.ex` and `assets/js/account_delete.ts` that Cancel and the back link are plain navigations to `/plan` with no write, and that the armed state reverts to idle when the word stops matching (`inputChanged`); adjust only if T022/T023 fail

**Checkpoint**: US1 and US2 pass together.

---

## Phase 5: User Story 3 - Others' copies of my plans stay intact (Priority: P1)

**Goal**: Deleting one account changes no data of other users or Team gallery content; copies stay independent and complete.

**Independent Test**: User B owns plans, exercises and a copy of a Team gallery plan; user A also copied it and deletes their account; B's full row set, including `source_*` origin fields, and the Team gallery rows are unchanged.

### Tests for User Story 3

- [X] T025 [P] [US3] Add to `test/fretmonk/accounts/delete_account_test.exs`: capture user B's full row set (plans, plan_blocks, exercises incl. `source_key`/`source_title`/`source_author`, tempo entries, sessions, day states) and Team content (`exercises` with `user_id IS NULL`, `exercise_template_texts`, `gallery_plans*`, `template_changes`, `gallery_plan_changes`) before deleting A and assert equality after (I-2, I-3, FR-010, SC-003)
- [X] T026 [P] [US3] Add to `e2e/tests/account-delete.spec.ts`: two accounts that copied the same Team gallery plan; after A deletes, B's plan, blocks and exercises still open and complete, and the gallery still lists the same Team plans (FR-010, FR-011)

### Implementation for User Story 3

- [X] T027 [US3] Add a comment at the top of `Accounts.delete_own_account/1` in `lib/fretmonk/accounts.ex` marking it as the single place where wave 006 withdraws user publications *before* the `users` delete, and noting the `gallery_plan_blocks.exercise_id … on_delete: :restrict` hazard (data-model.md § 4). No behavior change. If T025 fails, fix the cause here

**Checkpoint**: US3 passes. No cross-user effect is proven.

---

## Phase 6: User Story 4 - Failure leaves nothing half-done (Priority: P2)

**Goal**: A failure during erasure rolls back everything. The user stays signed in on the page, sees a plain-language error with "Try again", and a retry behaves like a first success. Offline disables deletion.

**Independent Test**: Force a failure with `/__test__/account/fail-next-delete`; nothing is erased, the user is still signed in and sees the error; retry succeeds and erases everything.

### Tests for User Story 4

- [X] T028 [P] [US4] Add to `test/fretmonk/accounts/delete_account_test.exs`: with the `:account_delete` fault injected after the delete, `delete_own_account/1` returns `{:error, :failed}` and every row (user, sessions, owned data, usage events' original `account_id`) is unchanged (SC-004); a retry then succeeds
- [X] T029 [P] [US4] Add to `test/fretmonk_web/controllers/account_delete_controller_test.exs`: a failed deletion answers `503` `{"status":"failed"}`, the session stays valid and no flash is set; the retry answers `200`
- [X] T030 [P] [US4] Add to `assets/test/account_delete.test.ts` the state-machine cases for `failed` (stays failed while matched, → idle when not, retry allowed only while matched), `busy → failed` on connection loss, `offline` return to the previous state, and `outcome()` for `503` and network errors
- [X] T031 [P] [US4] Add to `e2e/tests/account-delete.spec.ts`: fail-next-delete shows `#account-delete-error` (`role="alert"`, no error code) with focus on `#account-delete-retry`, user still signed in with all data present, retry succeeds; delay-next-delete + double submit and a second tab produce one deletion, and the second attempt reaches sign-in with no error and no second notice (FR-016); offline emulation disables the submit and shows `#account-delete-offline`, and going back online restores the prior state (FR-012); a second browser signed in as the same account is sent to sign-in; device IndexedDB holds no records for the deleted owner while recordings remain (FR-017)

### Implementation for User Story 4

- [X] T032 [US4] Verify and fix in `assets/js/account_delete.ts` and `lib/fretmonk_web/live/account_delete_live.ex` the `failed`, `offline` and `422` (field `aria-invalid`, mismatch message) behaviors: error notice shown, focus moved to `#account-delete-retry`, polite announcements for busy/armed/offline and assertive for failure; adjust only if T028–T031 fail

**Checkpoint**: All four stories pass independently.

---

## Phase 7: Polish & Cross-Cutting Concerns

**Purpose**: Route registry, audits, accessibility and the final gate.

- [X] T033 [P] Register `/account/delete` in the three route registries: the `06-screens.md` § 2 row is checked by `test/fretmonk_web/screen_registry_test.exs`; add the route to `SCREENS` and `isGated` in `e2e/support/screens.ts`; add it to `VISITS` in `e2e/support/conformance.ts` (the runtime conformance audit). `POST /account/delete` and the `/__test__` seams are not page routes
- [X] T034 [P] Add `/account/delete` to `e2e/tests/a11y.spec.ts` (axe, both languages), add it to `SIGNED_IN` in `e2e/tests/design-conformance-layout.spec.ts` (alignment to the page container at 1440: brand at 40, content 1360; no horizontal overflow and 44-point targets at 1440 and 320), and add 320 and 1440 layout assertions (no horizontal overflow, 44-point targets) to `e2e/tests/account-delete.spec.ts` (contracts/ui-delete-screen.md § 6)
- [X] T035 [P] Add the account-menu order check (Export, Delete, Sign out) to `e2e/tests/account-menu.spec.ts`
- [X] T036 Run the catalog parity and unused-key checks (`mix gettext.extract --merge` and the existing catalog parity test) and fix any drift in `priv/gettext/`
- [X] T037 Run `mix test`, `(cd assets && npm test)` and `(cd e2e && npx playwright test tests/account-delete.spec.ts tests/a11y.spec.ts tests/gallery-conformance-audit.spec.ts)` and fix failures
- [X] T038 Run `mix precommit` and fix every pending issue

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)**: No dependencies. All three tasks are parallel.
- **Foundational (Phase 2)**: Depends on Setup (T004 and T005 use the catalog keys). T006 and T007 depend on T004/T005 only for module names. BLOCKS all stories.
- **US1 (Phase 3)**: Depends on Phase 2. It is the MVP.
- **US2, US3 (Phases 4, 5)**: Depend on US1 being implemented (they test and refine the same screen and function). Independent of each other.
- **US4 (Phase 6)**: Depends on US1. Uses the seams from T007.
- **Polish (Phase 7)**: Depends on all stories. T033 can start once T002 is done.

### Within Each Story

- Tests first and failing, then implementation.
- T004 → T014 (controller) → T018 (LiveView) → T020 (hook, also needs T019) → T021.
- T015 → T016 (sign-in notice).
- T033 touches `e2e/support/*` and the registry, so keep it separate from the story spec files to avoid conflicts. `e2e/tests/account-delete.spec.ts` is shared by T013, T022, T026, T031 and T034, so those edits are sequential.
- `test/fretmonk/accounts/delete_account_test.exs` is shared by T008, T025 and T028. `account_delete_controller_test.exs` is shared by T009, T023 and T029. `assets/test/account_delete.test.ts` is shared by T012 and T030. Edit these sequentially.

### Parallel Opportunities

- Setup: T001, T002, T003.
- Foundational: T005 alongside T004.
- US1 tests: T008–T012 in parallel (different files). T013 is a separate e2e file.
- US1 implementation: T014, T017, T019 and T021 in parallel. T015 → T016 in sequence. T018 and T020 follow.
- Polish: T033, T034 (different files from T033), T035.

---

## Parallel Example: User Story 1

```bash
# Tests together (different files):
Task: "Context test in test/fretmonk/accounts/delete_account_test.exs"
Task: "Controller test in test/fretmonk_web/controllers/account_delete_controller_test.exs"
Task: "LiveView test in test/fretmonk_web/live/account_delete_live_test.exs"
Task: "Vitest in assets/test/account_delete.test.ts"

# Independent implementation pieces together:
Task: "AccountDeleteController in lib/fretmonk_web/controllers/account_delete_controller.ex"
Task: "Account menu entry in lib/fretmonk_web/components/account_menu.ex"
Task: "Outbox.discardOwner / PracticeStore.removeOwner in assets/js/practice/"
Task: "Styles in assets/css/app.css"
```

---

## Implementation Strategy

### MVP First (User Story 1 Only)

1. Phase 1 Setup, then Phase 2 Foundational.
2. Phase 3 (US1): the user can delete their account from the menu and land on sign-in with the notice.
3. **STOP and VALIDATE**: run the US1 tests and the quickstart steps 1–5 and 9–11.

### Incremental Delivery

1. Setup + Foundational → erasure function, routes and seams ready.
2. US1 → full happy path (MVP). The confirmation word, rollback inside the transaction and the 401/422/503 answers already exist from this phase.
3. US2 → cancel and non-matching words proven.
4. US3 → no cross-user effect proven.
5. US4 → failure, retry, offline, double submit and two tabs proven.
6. Polish → registries, a11y, layout, `mix precommit`, manual walkthrough.

US2–US4 are mostly proof and small corrections of behavior built in US1. Each leaves the product shippable.

---

## Notes

- [P] tasks = different files, no dependencies on incomplete tasks.
- [Story] labels map each task to a user story for traceability.
- Never log the typed word, the email or the name (constitution IV).
- Recordings on the device are never touched (FR-004, constitution IV).
- Commit after each task or logical group.

### Pre-merge manual verification

Per plan Constitution Check VII and quickstart.md § 3 (operator steps, not checkbox tasks):

- Compare `/account/delete` at 1440 and 320 points, in both themes and both languages, with the `06-screens.md` § 8 composition (idle, armed, busy, failed, offline), and record the result in the registry row's status, replacing the provisional status written by T002.
- With a real screen reader, confirm that the armed, busy, failed and "account deleted" announcements are spoken, the notice in the deletion language.
- Walk through the parts of quickstart.md § 2 that need a person and are not covered by T013, T022, T026 and T031: DevTools offline mode on the screen (step 7), the second browser signed in as the same account (step 10), IndexedDB inspection after deleting with a pending fact (step 12), and visual judgments such as the armed button's danger outline (step 3).
