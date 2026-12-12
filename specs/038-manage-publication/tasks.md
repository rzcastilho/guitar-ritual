---

description: "Task list for Update and Withdraw a Publication (038)"
---

# Tasks: Update and Withdraw a Publication

**Input**: Design documents from `/specs/038-manage-publication/`
**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/contexts.md, contracts/ui.md, quickstart.md
**Tests**: Included (plan.md lists ExUnit and Playwright files; constitution requires server domain logic covered by ExUnit and the registry/audit task per touched route).
**Organization**: grouped by user story. US1 (marks), US2 (update), US3 (withdraw/republish) are P1; US4 (plan deletion) is P2.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: parallel (different files, no dependency on incomplete tasks)
- Paths are relative to the repository root. Field constraints are cited as `data-model.md` `Entity.field`.
- Concurrency tests use two processes with `Ecto.Adapters.SQL.Sandbox` shared mode or `Sandbox.allow/3`, never `Process.sleep/1`.

---

## Phase 1: Setup

- [X] T001 Generate the migration with `mix ecto.gen.migration add_publication_status` (creates `priv/repo/migrations/<ts>_add_publication_status.exs`)
- [X] T002 [P] Add all new PT and EN catalog keys listed in contracts/ui.md § 6 to `priv/gettext/default.pot`, `priv/gettext/en/LC_MESSAGES/default.po` and `priv/gettext/pt_BR/LC_MESSAGES/default.po`

---

## Phase 2: Foundational (blocks all stories)

**⚠️ CRITICAL**: no story work until this phase is complete.

- [X] T003 Implement the migration `up` in `priv/repo/migrations/<ts>_add_publication_status.exs` per data-model.md § 2: add columns `publications.status` and `publications.withdrawn_at`, backfill orphans (`source_plan_id IS NULL`) to `withdrawn_by_author`, add checks `publications_status_valid`, `publications_withdrawn_at_coherent`, `publications_published_has_source`, recreate `publications_list_order_index` as partial (`WHERE status = 'published'`), widen `plan_changes_action_valid` with `update_publication` and `withdraw_publication` (data-model.md `plan_changes.action`)
- [X] T004 Implement the migration `down` in the same file per data-model.md § 2 (delete non-published rows, restore 037 action check and index, drop checks and columns); verify `mix ecto.migrate`, `mix ecto.rollback`, `mix ecto.migrate` on a DB with published and withdrawn rows
- [X] T005 Update `lib/fretmonk/publications/publication.ex`: add `status` (`Ecto.Enum`, data-model.md `Publication.status`) and `withdrawn_at` (data-model.md `Publication.withdrawn_at`), never cast; add `update_changeset/2` and `republish_changeset/3` (resets `published_at` per data-model.md `Publication.published_at`), both with the 037 validations of data-model.md `Publication.title` (1–100, trimmed), `Publication.description` (1–2,000, trimmed), `Publication.level` (`Level.values/0`), `Publication.topics` (1–8, distinct, `Topic.values/0`) and the `Publication.source_plan_id` unique constraint (`publications_source_plan_id_index`, across all states), and `withdraw_changeset/2`; add the three check constraint names for error mapping
- [X] T006 [P] Add `normalize/1` (Jason encode/decode round trip) to `lib/fretmonk/publications/snapshot.ex` for the unpublished-changes comparison
- [X] T007 Filter every gallery read with `status == :published` in `lib/fretmonk/gallery.ex` (`community_cards`/`list/3`, `count/2`, `any_plans?/1`, `publication_query` used by `get_publication/2`, `get_publication_exercise/3`, `fetch_publication_for_copy/1`) so withdrawn ids return `{:error, :not_found}` (contracts/contexts.md § 2)
- [X] T008 [P] Add status-filter tests to `test/fretmonk/gallery_test.exs`: withdrawn row absent from list, search, level/topic/source filters, count, detail and copy fetch
- [X] T009 [P] Add a copy-refused test to `test/fretmonk/plans_test.exs`: `Plans.copy_publication/4` of a withdrawn publication returns `{:error, :not_found}` and creates nothing (FR-012)

**Checkpoint**: schema, migration and gallery filter ready.

---

## Phase 3: User Story 1 - See which plans are published and whether they have unpublished changes (P1) 🎯 MVP

**Goal**: "Published" mark and "Unpublished changes" indication on the Plan screen and `/plans`.
**Independent Test**: publish a plan, add a block; the plan shows "Published" and "Unpublished changes" while the gallery detail still shows the original week; editing only a note shows no indication.

### Tests

- [X] T010 [P] [US1] Add `publish_state/2` and `marks/1` tests to `test/fretmonk/publications_test.exs`: changed on block/exercise/week/language change, not on note/tempo log/session/recording/plan name/active flag, build error counts as changed, `changed?` false when not `:published`, foreign plan `:not_found`, `marks/1` query count fixed
- [X] T011 [P] [US1] Add LiveView tests to `test/fretmonk_web/live/plan_live_test.exs` for `#plan-published`, `#plan-unpublished-changes`, `#plan-published-link`, `#plan-update-publication`, `#plan-withdraw`, `#plan-publish`, and the `:withdrawn_by_team` state with none of them
- [X] T012 [P] [US1] Add tests to `test/fretmonk_web/live/plans_live_test.exs` for `#plans-published-<plan_id>` and `#plans-unpublished-<plan_id>`

### Implementation

- [X] T013 [US1] Change `Publications.publish_state/2` in `lib/fretmonk/publications.ex` to return `status`, `publication_id` and `changed?` (computed only for `:published` using `Snapshot.build` + `Snapshot.normalize/1`; build error → true) per contracts/contexts.md § 1
- [X] T014 [US1] Add `Publications.marks/1` in `lib/fretmonk/publications.ex` returning `%{plan_id => %{status, changed?}}` in a fixed number of queries (research R-05)
- [X] T015 [US1] Render the header states and tags in `lib/fretmonk_web/components/plan_components.ex` per contracts/ui.md § 2 (outline tags, "View in the gallery" link, "Update publication" link, "Withdraw from gallery" button; no publication elements for `:withdrawn_by_team`; publish link for `nil`/`:withdrawn_by_author`)
- [X] T016 [US1] In `lib/fretmonk_web/live/plan_live.ex` assign `publish_state` and reload it after the existing `change` event so `changed?` updates
- [X] T017 [US1] In `lib/fretmonk_web/live/plans_live.ex` merge `Publications.marks/1` into rows and render the tags with ids `plans-published-<plan_id>` / `plans-unpublished-<plan_id>` (reuse key `plan.published`; add `plan.unpublished_changes`)

**Checkpoint**: US1 independently testable and shippable.

---

## Phase 4: User Story 2 - Update the publication with the plan's current state (P1)

**Goal**: preview and confirm an update that replaces the snapshot, keeps `published_at`, and is not rate limited.
**Independent Test**: publish, add a block, update; the gallery detail shows the new block and the indication disappears.

### Tests

- [X] T018 [P] [US2] Add `preview_update/3` and `update_publication/4` tests to `test/fretmonk/publications_test.exs`: replaces content and form values, keeps `published_at`, sets `updated_at`, not counted toward the publish limit, `{:changed, preview}` on digest mismatch, `{:invalid, _}`, `:no_blocks`, `{:invalid_media, name}`, `{:not_published, status}`, foreign `:not_found`, replayed request id → one update with `duplicate: true`, concurrent confirmations → one update, other users' copies untouched (FR-013), `unchanged?` flag
- [X] T019 [P] [US2] Add update-page tests to `test/fretmonk_web/live/publish_plan_live_test.exs`: prefilled form, `#publish-update-note`, `#publish-confirm` label, redirect with flash, `#publish-changed`, `#publish-not-published`, redirects for withdrawn and foreign plans
- [X] T020 [P] [US2] Add gallery-detail test to `test/fretmonk_web/live/gallery_plan_live_test.exs`: after update the detail shows the new content and gallery order is unchanged

### Implementation

- [X] T021 [US2] Change `Publications.change_form/3` in `lib/fretmonk/publications.ex` to prefill title, description, level and topics from an existing publication (any state), else plan name
- [X] T022 [US2] Add `Publications.preview_update/3` in `lib/fretmonk/publications.ex` (same builder and digest as `preview/3`, requires `:published`, writes nothing)
- [X] T023 [US2] Add `Publications.update_publication/4` in `lib/fretmonk/publications.ex`: ledger action `update_publication` (data-model.md `plan_changes.action`), lock order plan → publication → status → form → build (exercises `FOR SHARE`) → digest → `update_changeset/2` (validates data-model.md `Publication.title` 1–100, `Publication.description` 1–2,000, `Publication.level`, `Publication.topics` 1–8; refusal `{:invalid, changeset}`); result `{"publication_id", "unchanged"}`; never rate limited
- [X] T024 [US2] Add route `live "/plan/:id/publish/update", PublishPlanLive, :update` in `lib/fretmonk_web/router.ex` (live session `:plan`)
- [X] T025 [US2] Add the `:update` action to `lib/fretmonk_web/live/publish_plan_live.ex`: mount guards (owned and `:published`, else redirect per contracts/ui.md § 3), prefilled form, `update_publication/4` with mount-time `request_id` and preview digest, results (`flash` `publish_status`, `#publish-changed`, `#publish-error` refusals); add `page_title.publish_update`
- [X] T026 [P] [US2] Add update heading, `#publish-update-note` and confirm label "Update publication" in `lib/fretmonk_web/components/publish_components.ex`
- [X] T027 [US2] Show the `publish_status` flash results (updated / unchanged) in `#plan-action-status` in `lib/fretmonk_web/live/plan_live.ex`

**Checkpoint**: US1 and US2 work independently.

---

## Phase 5: User Story 3 - Withdraw the publication and publish again later (P1)

**Goal**: inline-confirmed withdrawal that removes the plan from the gallery immediately; republish reuses the same row and id.
**Independent Test**: withdraw; absent from gallery and search, address shows "plan not available", copy refused; publish again and it is back with the same id.

### Tests

- [X] T028 [P] [US3] Add `withdraw/3` and republish tests to `test/fretmonk/publications_test.exs`: `:published` → `:withdrawn_by_author` with `withdrawn_at` and content kept, second withdraw `already_withdrawn?`, `:withdrawn_by_team`/none/foreign → `:not_found`, replay → `duplicate: true`, republish same id, `published_at` reset, counts toward the 5-per-24 h limit, `{:error, :withdrawn_by_team}`, `preview/3` allowed for `:withdrawn_by_author`, withdraw vs. copy and update vs. withdraw concurrency, copies untouched
- [X] T029 [P] [US3] Add withdraw panel tests to `test/fretmonk_web/live/plan_live_test.exs`: `#plan-withdraw` opens `#plan-withdraw-panel` (heading, body), cancel writes nothing, confirm shows status, already-withdrawn message, `#plan-publish` returns
- [X] T030 [P] [US3] Add republish tests to `test/fretmonk_web/live/publish_plan_live_test.exs` (prefilled form for `:withdrawn_by_author`, redirect for `:withdrawn_by_team`) and a withdrawn-detail/copy-refused test to `test/fretmonk_web/live/gallery_plan_live_test.exs` (`outcome: "refused"`, nothing created)

### Implementation

- [X] T031 [US3] Add `Publications.withdraw/3` in `lib/fretmonk/publications.ex`: ledger action `withdraw_publication`, lock plan then publication, `withdraw_changeset/2`, idempotent, results per contracts/contexts.md § 1
- [X] T032 [US3] Extend `Publications.preview/3` and `publish/4` in `lib/fretmonk/publications.ex` to republish a `:withdrawn_by_author` row via `republish_changeset/3` (same id, counted in the limit; validates data-model.md `Publication.title` 1–100, `Publication.description` 1–2,000, `Publication.level`, `Publication.topics` 1–8; keeps the row's `Publication.source_plan_id`, unique across states) and to return `{:error, :withdrawn_by_team}`
- [X] T033 [US3] Add the withdraw panel and confirm button (danger-on-confirmation variant, focus on open, `role="region"`, `aria-labelledby`) to `lib/fretmonk_web/components/plan_components.ex` per contracts/ui.md § 2
- [X] T034 [US3] Add events `withdraw`, `withdraw_cancel`, `withdraw_confirm`, assign `withdraw_confirm?` and `withdraw_request_id`, status messages and focus return to `#plan-withdraw` in `lib/fretmonk_web/live/plan_live.ex`
- [X] T035 [US3] Handle republish in `lib/fretmonk_web/live/publish_plan_live.ex` `:new` (prefill from the withdrawn publication, redirect to `/plan/:id` for `:withdrawn_by_team`, `publish.error.withdrawn_by_team` refusal)

**Checkpoint**: US1–US3 work independently.

---

## Phase 6: User Story 4 - Deleting a published plan withdraws its publication (P2)

**Goal**: deleting a published plan withdraws the publication in the same transaction and the confirmation says so.
**Independent Test**: delete a published plan; the hint states the withdrawal; afterwards the publication is gone from the gallery.

### Tests

- [X] T036 [P] [US4] Add tests to `test/fretmonk/plans_test.exs`: `delete_plan/3` withdraws a `:published` publication atomically (rollback leaves both), leaves an already-withdrawn publication unchanged, leaves other users' copies intact with origin, and `publications_published_has_source` rejects a published row without a plan
- [X] T037 [P] [US4] Add tests to `test/fretmonk_web/live/plans_live_test.exs`: `#plans-delete-<id>` `data-hint`/`data-confirm-label` include the withdrawal sentence only for published rows
- [X] T047 [P] [US4] Add tests to `test/fretmonk/accounts_test.exs`: `Accounts.delete_own_account/1` and `Accounts.delete_account/1` of a user with a `:published` and a `:withdrawn_by_author` publication succeed, erase every publication of that user (spec edge case "Deleting the account") and leave other users' copies intact; this guards `publications_published_has_source` against the `plans` cascade nulling `source_plan_id` (FK `ON DELETE SET NULL`) on a still-published row

### Implementation

- [X] T038 [US4] Add `Publications.withdraw_for_plan_deletion!/1` in `lib/fretmonk/publications.ex` (withdraws iff `:published`, returns 0 or 1)
- [X] T039 [US4] Call it inside the ledger transaction of `Plans.delete_plan/3` in `lib/fretmonk/plans.ex` before deleting the plan row
- [X] T048 [US4] Make `Accounts.delete_account/1` in `lib/fretmonk/accounts.ex` run `Publications.erase_for_user!/1` before deleting the user, in one transaction, like `delete_own_account/1` already does, so no account-deletion path relies on FK cascade order (data-model.md § 4)
- [X] T040 [US4] Append `plans.delete.withdraws_publication` to the delete button `data-hint` and `data-confirm-label` for published rows in `lib/fretmonk_web/live/plans_live.ex`

**Checkpoint**: all stories complete.

---

## Phase 7: Polish & Cross-Cutting

- [X] T041 [P] Extend `e2e/support/gallery.ts` with update/withdraw helpers and `e2e/support/conformance.ts` with `/plan/:id/publish/update` (both themes, 1440/320) and the published state of `/plan/:id` with the withdraw confirmation open and `/plans`
- [X] T042 [P] Add `e2e/tests/publication-update.spec.ts` (journey incl. changed-since-preview) and `e2e/tests/publication-withdraw.spec.ts` (withdraw, copy refused, republish same address)
- [X] T043 [P] Add `e2e/tests/publication-delete-plan.spec.ts` and `e2e/tests/publication-manage-a11y.spec.ts` (keyboard only, focus, `role="status"`/`alert`, 44-point targets, 320/1440, PT and EN)
- [X] T044 [P] Add the update step to `e2e/tests/publish-xss.spec.ts`
- [X] T045 Update `docs/system-design/06-screens.md`: registry row `/plan/:id/publish/update`, new Plan/Publish/My plans states, `/plans` row-actions deviation (R-14)
- [X] T046 Run the quickstart.md automated validation; run `mix gettext.extract --merge`, then `mix precommit` and fix any issue

### Pre-merge manual verification

(Manual only; not implementation tasks.)

- Compare `/plan/:id` (published, unpublished changes, withdraw confirmation open) at 1440 points with `docs/system-design/screens/plan.png`, and check it at 320 points, in both themes; record the result in the "Plan" row status in `docs/system-design/06-screens.md` §2.
- Compare `/plans` (published and unpublished-changes tags, delete confirmation of a published plan) at 1440 points with `docs/system-design/screens/my-plans.png`, and check it at 320 points, in both themes; record the result in the "My plans" row status in `06-screens.md` §2.
- Compare `/plan/:id/publish/update` and the republish-prefilled `/plan/:id/publish` (no picture) at 1440 and 320 points, in both themes, with the "Publish plan" composition in `06-screens.md` §8; record the result in the "Publish plan" row status in `06-screens.md` §2.
- Walk through quickstart.md "Manual walkthrough" steps 1–7 against the dev server (two browsers: author A, reader B), in PT and EN, keyboard only, at 320 and 1440 points; record any deviation in the pull request description.

---

## Dependencies & Execution Order

- Phase 1 → Phase 2 (blocks all) → stories → Phase 7.
- US1 first (MVP; defines `publish_state`/`marks` and header states reused by later stories). US2 and US3 depend on Phase 2 and on T013/T015/T016 (header and state) but not on each other, except T021 (prefill) is reused by T035. US4 depends on Phase 2 only (T040 touches the same file as T017, so run after it).
- Same-file tasks in `lib/fretmonk/publications.ex` (T013, T014, T021–T023, T031, T032, T038) and `plan_live.ex` (T016, T027, T034) are sequential.

## Parallel Examples

- Phase 2: T006, T008, T009 together after T005.
- US1: T010, T011, T012 together; then T013 → T014, with T015 in parallel to them.
- US2: T018, T019, T020 together; T026 parallel to T022–T025.
- Phase 7: T041–T044 together.

## Implementation Strategy

- **MVP**: Phases 1–3 (US1): visible marks and unpublished-changes indication.
- Then US2 (update), US3 (withdraw/republish), US4 (deletion), each independently verifiable; finish with Phase 7 and `mix precommit`.
