---

description: "Task list for 040 Team Moderation of the Gallery"
---

# Tasks: Team Moderation of the Gallery

**Input**: Design documents from `/specs/040-team-moderation/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/ (team-moderation-api.md, contexts.md, ui.md), quickstart.md

**Tests**: Included. The constitution requires ExUnit coverage of server domain logic and Playwright coverage of UI flows (plan.md Constitution Check, Notes for `tasks`, research R-17).

**Organization**: Grouped by user story. US1 (withdraw), US2 (author notice and republish block) and US4 (refusals) are P1; US3 (reports and restore) is P2. The shared schema, authentication callback and controller skeleton are foundational because every story writes records through them.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies on incomplete tasks)
- **[Story]**: US1–US4, from spec.md
- Field constraints are cited as `data-model.md` `Entity.field`; the canonical rule is not restated.
- Every Repo call in new modules uses `log: false` (contracts/contexts.md preamble).

## Path Conventions

Single Phoenix project: `lib/fretmonk/`, `lib/fretmonk_web/`, `priv/`, `test/`, `e2e/`, `docs/`.

---

## Phase 1: Setup

**Purpose**: Test support and directory layout. No dependency and no config is added.

- [X] T001 Create the directory `lib/fretmonk/moderation/` (only new directory of this feature) by adding the `Fretmonk.Moderation.Record` file in T004; confirm `.autonomous.toml`, `mise.toml` and `compose.yaml` need no change (plan.md Technical Context)
- [X] T002 [P] Create `test/support/moderation_fixtures.ex` with `team_identity_fixture/1` returning `{identity, token}` (reuse the 009 identity grant helper and `test/support/templates_fixtures.ex` if present) and `team_withdrawn_publication_fixture/1` (published publication by a user from `test/support/publications_fixtures.ex`, then withdrawn through `Fretmonk.Moderation.withdraw/3` once T012 exists), per contracts/contexts.md § 9

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Migration, schemas, credential classification, the opt-in refusal callback and the controller skeleton that every story uses.

**⚠️ CRITICAL**: No user story work can begin until this phase is complete.

- [X] T003 Generate the migration with `mix ecto.gen.migration add_team_moderation`, then in `priv/repo/migrations/<ts>_add_team_moderation.exs` implement data-model.md §§ 1–2: add `publications.team_prior_status` with `publications_team_prior_status_valid` and `publications_team_prior_status_coherent` (backfill existing `withdrawn_by_team` rows before the coherence constraint; `down` sets such rows to `withdrawn_by_author` then drops constraints and column); create `moderation_records` with all columns and the nine check constraints of data-model.md § 2 (`moderation_records.id` identity PK, `moderation_records.occurred_at`, `moderation_records.team_identity_id` FK `ON DELETE RESTRICT`, `moderation_records.identity_label`, `moderation_records.action`, `moderation_records.outcome`, `moderation_records.refusal`, `moderation_records.publication_id` with no FK, `moderation_records.prior_state`, `moderation_records.resulting_state`, `moderation_records.reason`), the index `moderation_records_publication_id_index` on `(publication_id, id DESC)`, and the two immutability triggers (`moderation_records_no_delete`, `moderation_records_no_update`, created with `execute/2`; `down` drops triggers and functions before the table). Run `mix ecto.migrate`, `mix ecto.rollback`, `mix ecto.migrate`
- [X] T004 [P] Create the `Fretmonk.Moderation.Record` schema in `lib/fretmonk/moderation/record.ex`: `@primary_key {:id, :id, autogenerate: true}`, fields per data-model.md § 2 with `Ecto.Enum` for `Record.action`, `Record.outcome`, `Record.refusal`, `Record.prior_state`, `Record.resulting_state`, an insert-only `create_changeset/1` fed from a programmatic map (nothing cast from request params), and `check_constraint/3` mappings for the data-model.md § 2 constraints including `Record.reason` length
- [X] T005 [P] Update `lib/fretmonk/publications/publication.ex`: add `field :team_prior_status, Ecto.Enum, values: [:published, :withdrawn_by_author]` (`data-model.md` `publications.team_prior_status`), `team_withdraw_changeset/2` and `team_restore_changeset/1` exactly as data-model.md § 1 (restore never touches `title`, `description`, `level`, `topics`, `content`, `content_digest`, `published_at`, `study_days`, `weekly_minutes`, `search_text`, `title_key`, `id`), make `republish_changeset/3` also set `team_prior_status: nil`, and map the two new check constraints with `check_constraint/3`
- [X] T006 [P] Add `Templates.identify/1` in `lib/fretmonk/templates.ex` returning `{:ok, identity} | {:error, :missing_credential | :invalid_credential | :revoked_credential}` from the raw `authorization` header list per research R-03 (revoked takes precedence over expired); keep `authenticate/1` signature and results, now implemented over `identify/1`
- [X] T007 Add the optional `:on_refused` `{module, function}` option to `lib/fretmonk_web/plugs/team_auth.ex`: call it with `(conn, kind)` using `Templates.identify/1` before sending the unchanged `401 {"error":"unauthorized"}` with `cache-control: no-store`; with no option behaviour is byte-identical to today (depends on T006)
- [X] T008 Add `Moderation.record_refused/3` and the `Fretmonk.Moderation` module skeleton in `lib/fretmonk/moderation.ex`: anonymous refused record (`Record.team_identity_id` and `Record.identity_label` nil, `Record.refusal` the credential kind), `Record.publication_id` stored only when the target casts via `Ecto.UUID.cast/1` (research R-04), `Record.occurred_at` from `DateTime.utc_now/0` (depends on T003, T004)
- [X] T009 Create `lib/fretmonk_web/controllers/team_moderation_controller.ex` skeleton with `record_refused/2` (maps `conn.private.phoenix_action` to `:read_reports | :withdraw | :restore | :read_records`; target from `conn.path_params["id"]` or `conn.query_params["publication_id"]`) and the DB-unavailable rescue to `503 {"error":"unavailable"}` like `TeamMetricsController`; create `lib/fretmonk_web/controllers/team_moderation_json.ex` skeleton with ISO 8601 UTC microsecond formatting and the publication representation of contracts/team-moderation-api.md (depends on T008)
- [X] T010 Update `lib/fretmonk_web/router.ex`: add the `:team_moderation` pipeline (`accepts ["json"]` + `FretmonkWeb.TeamAuth, on_refused: {FretmonkWeb.TeamModerationController, :record_refused}`) and, inside `scope "/team"`, the four routes `get "/publications/:id/reports"`, `post "/publications/:id/withdraw"`, `post "/publications/:id/restore"`, `get "/moderation/records"` with `log: false` and the session never fetched; the 009/011/029 routes keep `:team_api` (depends on T009)
- [X] T011 [P] Extend `test/fretmonk/templates_test.exs` with `identify/1` cases for every kind of research R-03 (no header, repeated header, not Bearer, empty, no `grt_` prefix, over 200 bytes, unknown hash, expired, revoked-and-expired, valid) and a regression that `authenticate/1` results are unchanged

**Checkpoint**: Schema, classification, callback and routes exist; user stories can begin.

---

## Phase 3: User Story 1 - Withdraw a publication at once (Priority: P1) 🎯 MVP

**Goal**: A team member withdraws a publication through the API; it vanishes at once for everyone, one permanent record is written, repeats are no-ops, and the team can read the records.

**Independent Test**: Publish a plan, `POST /team/publications/:id/withdraw` with a valid token; verify list, search, filters, detail and copy no longer serve it, a copy made earlier is unchanged, and `GET /team/moderation/records` shows one record with label, UTC time, action and publication.

### Tests for User Story 1

- [X] T012 [P] [US1] Write `test/fretmonk/moderation_test.exs` withdraw cases: published → `withdrawn_by_team` (`changed`, `team_prior_status` `published`, `withdrawn_at` set), `withdrawn_by_author` → `withdrawn_by_team` (prior kept, `withdrawn_at` kept), repeat → `no_change` with still exactly one record per call, reason trimmed and stored (`data-model.md` `moderation_records.reason`), 501-character and non-string reason → `{:invalid_input, …}` with refused `invalid_input` record and no transition, unknown UUID / non-UUID / ready-made plan key → `:publication_not_found` with refused record (`publication_id` nil for non-UUID), copies untouched (FR-016)
- [X] T013 [P] [US1] Write the `list_records/2` cases in `test/fretmonk/moderation_test.exs`: newest first, page of 100 with `next_cursor`, cursor round-trip, `publication_id` filter, `cursor_invalid` and `publication_id_invalid` → `{:invalid_input, …}`, revoked identity's older records remain, no record for a successful read, check-constraint `moderation_records_read_records_unrecorded` holds
- [X] T014 [P] [US1] Write immutability tests in `test/fretmonk/moderation_test.exs`: `Repo.update_all`/`delete_all` on `moderation_records` raise the trigger error, a reason-to-`NULL` update succeeds, any other column update raises, rows insert without credential, body or user content columns
- [X] T015 [P] [US1] Write the gallery regression in `test/fretmonk/gallery_test.exs` (or the existing gallery context test file): after `Moderation.withdraw/3` the publication is absent from list, search, topic/level filters, detail (existing "not available" state) and copy (`plan no longer available`, nothing created), and the earlier copy is still usable (SC-001, SC-007)
- [X] T016 [P] [US1] Write the concurrency tests in `test/fretmonk/moderation_test.exs` using two processes with `Ecto.Adapters.SQL.Sandbox.allow/3` and `Process.monitor/1` (never `Process.sleep/1`): team withdraw vs author update, author withdraw, author publish, plan delete and gallery copy; the team withdrawal is never undone and records are in order (FR-018)
- [X] T017 [P] [US1] Write `test/fretmonk_web/controllers/team_moderation_controller_test.exs` withdraw and records endpoint cases: 200 bodies of contracts/team-moderation-api.md (`changed`, `no_change`, `prior_state`, `record_id`), `404 publication_not_found` recorded, `422 reason_invalid` / `reason_too_long` recorded `invalid_input`, `GET /team/moderation/records` pagination and filter, `cache-control: no-store`, response sent only after commit

### Implementation for User Story 1

- [X] T018 [US1] Implement `Moderation.withdraw/3` in `lib/fretmonk/moderation.ex`: one `Repo.transaction/1` that casts the id (`Ecto.UUID.cast/1`), `SELECT … FROM publications WHERE id = $1 FOR UPDATE`, validates `params["reason"]` (optional string, trimmed, empty → nil, ≤ 500 chars, `data-model.md` `moderation_records.reason`), applies `Publication.team_withdraw_changeset/2` or nothing for an already team-withdrawn row, and inserts exactly one `Record` (`changed`/`no_change`, prior and resulting state); `publication_not_found` and `invalid_input` insert their refused record and commit no other change; ready-made plan keys are refused as not found (research R-04, R-05, R-06, R-11)
- [X] T019 [US1] Implement `Moderation.list_records/2` in `lib/fretmonk/moderation.ex`: `id DESC`, fetch 101 for the next-page check, cursor `Base.url_encode64(Integer.to_string(last_id), padding: false)`, optional `publication_id`, `{:invalid_input, …}` for bad `cursor`/`publication_id` (codes `cursor_invalid`, `publication_id_invalid`); a successful read inserts nothing, a refused read from a valid identity inserts a refused `read_records` `invalid_input` record
- [X] T020 [US1] Implement `withdraw/2` and `records/2` actions in `lib/fretmonk_web/controllers/team_moderation_controller.ex` and their bodies in `lib/fretmonk_web/controllers/team_moderation_json.ex` per contracts/team-moderation-api.md (`404`, `422` error lists with English messages that never echo submitted text, record fields `id`, `occurred_at`, `action`, `outcome`, `refusal`, `identity_label`, `publication_id`, `prior_state`, `resulting_state`, `reason`, `next_cursor`); every response `no-store` JSON (depends on T018, T019)
- [X] T021 [P] [US1] Create `e2e/tests/moderation-withdraw.spec.ts` and extend `e2e/support/gallery.ts` with a team API helper (token from `POST /__test__/team/identities`; revoke via `POST /__test__/team/identities/revoke`): publish a plan, reader copies it, withdraw through the real `/team` route with a reason; assert list, search, filter, detail ("plan not available") and copy are gone, the earlier copy still works, repeat returns `no_change`, and the records endpoint shows label, time, action and publication

**Checkpoint**: US1 works alone — takedown and its audit trail.

---

## Phase 4: User Story 4 - Unauthorized attempts are refused and recorded (Priority: P1)

**Goal**: Every refused moderation call is identical to the caller (401), changes nothing, and leaves exactly one record with the kind of refusal and no credential data.

**Independent Test**: Call each route with a session cookie only, no header, malformed header, unknown token, expired token and revoked token; verify the same 401 body, no publication change, one refused record per call with the right kind, and that 009 routes record nothing.

### Tests for User Story 4

- [X] T022 [P] [US4] Extend `test/fretmonk_web/controllers/team_moderation_controller_test.exs` with the 401 matrix over all four routes: session-only, missing, malformed, unknown, expired, revoked → identical body `{"error":"unauthorized"}`, `cache-control: no-store`, one refused record each with `Record.refusal` of the right kind, `Record.team_identity_id` and `Record.identity_label` nil, target stored only when a UUID, no token bytes in any column of the row (`data-model.md` `moderation_records.refusal`, `moderation_records.team_identity_id`, `moderation_records.identity_label`); a malformed JSON body gets `400` and no record (research R-12)
- [X] T023 [P] [US4] Update `test/fretmonk_web/controllers/team_template_controller_test.exs` to assert a `401` on `/team/templates` (and `/team/content`, `/team/plans/changes`, `/team/metrics` where tests exist) still creates no `moderation_records` row
- [X] T024 [P] [US4] Add a controller test that a revoked identity's earlier records remain readable by a fresh identity, that revocation does not affect other identities (FR-002), and that a team token gives no access on `/sign-in` or `/plan` (US4-5)
- [X] T025 [P] [US4] Create `e2e/tests/moderation-refusals.spec.ts`: a signed-in browser user's request to each route carrying only the session cookie, no header, `Bearer grt_bogus`, and a revoked token → 401, publication unchanged, and the records read with a fresh token show one refused row per attempt without label and with the earlier rows of the revoked identity intact

### Implementation for User Story 4

- [X] T026 [US4] Verify and complete the refusal path end to end in `lib/fretmonk_web/plugs/team_auth.ex`, `lib/fretmonk_web/controllers/team_moderation_controller.ex` and `lib/fretmonk/moderation.ex` so T022–T024 pass: callback runs for all four routes, `action` mapping covers `read_records`, an exception writing the record still answers the same 401, the 401 body never differs between kinds, and `credential_refusal_anonymous` / `identity_required` check constraints (`data-model.md` `moderation_records.refusal`, `moderation_records.team_identity_id`) are never violated by a valid-identity refusal

**Checkpoint**: US1 and US4 together make the takedown safe to use.

---

## Phase 5: User Story 2 - The author sees the withdrawal and must change the plan (Priority: P1)

**Goal**: The author sees "Publication withdrawn by the team" on the plan and "Withdrawn by the team" in My plans; publishing is blocked until the plan's content differs from the withdrawn snapshot, enforced under lock; republishing returns the same publication.

**Independent Test**: Team-withdraw a publication; as the author open the plan (notice, no publish action), edit a note or the plan name (still blocked), change a block (publish offered, form prefilled), revert it (blocked again), change and publish (same id back in the gallery, notice gone); direct update/withdraw/publish requests while blocked change nothing.

### Tests for User Story 2

- [X] T027 [P] [US2] Extend `test/fretmonk/publications_test.exs`: `publish_state/2` and `marks/1` return `changed?` for `:withdrawn_by_team` rows; block lifted by a block change and by a change to a used exercise; not lifted by note, plan name, tempo log, session or recording changes or active-plan choice; `preview/3` and `publish/4` refuse with `{:error, :withdrawn_by_team}` and write nothing when content equals the snapshot (revert between preview and confirm, checked under lock); `update_publication/4` → `{:not_published, :withdrawn_by_team}` and `withdraw/3` → `:not_found`; republish keeps the id, sets `published_at`, clears `withdrawn_at` and `team_prior_status`, applies the publication limit and rate limit; deleting the plan leaves `withdrawn_by_team` and nulls `source_plan_id` (FR-022)
- [X] T028 [P] [US2] Create `test/fretmonk_web/live/plan_team_withdrawn_live_test.exs` against the ids of contracts/ui.md § 1: `#plan-team-withdrawn` present with `role="status"`, no `#plan-published`, `#plan-unpublished-changes`, `#plan-published-link`, `#plan-update-publication`, `#plan-withdraw`; no `#plan-publish` before a counted change; `#plan-publish` link after one (disabled button and `#plan-publish-hint` when `block_count == 0`); notice text switches without reload after an edit; no moderation reason, identity label, report comment or count anywhere in the rendered Plan, Publish and gallery pages (FR-017, research R-16)
- [X] T029 [P] [US2] Extend `test/fretmonk_web/live/plans_live_test.exs` for `#plans-team-withdrawn-<id>`: tag shown, no Published or Unpublished-changes tag, delete confirmation does not mention withdrawing a publication; extend `test/fretmonk_web/live/publish_plan_live_test.exs`: mount for `:new` accepts `withdrawn_by_team` + `changed?`, prefilled title, description, level and topics, redirects to `/plan/:id` otherwise, confirm on equal content shows `publish.error.withdrawn_by_team` and changes nothing
- [X] T030 [P] [US2] Create `e2e/tests/moderation-author.spec.ts`: withdraw via the team API; author sees the notice and the My plans tag, no publish action; note/plan-name edits keep it blocked; block change offers publish with prefilled form; revert blocks again; change and publish restores the same `/gallery/publications/:id` with new content and removes the notice; another user sees no trace

### Implementation for User Story 2

- [X] T031 [US2] Update `lib/fretmonk/publications.ex`: widen the `changed_plans/2` filter in `publish_state/2` and `marks/1` to `published` and `withdrawn_by_team`; make `publish_target/1` (preview) and `lock_publish_target/1` (publish) accept a `withdrawn_by_team` row only when the freshly built normalized document differs from `publication.content` (build error counts as differing), else `{:error, :withdrawn_by_team}` with nothing written; run the comparison inside `publish_locked/5` on the document built under lock; reuse `Publication.republish_changeset/3` for that row (depends on T005)
- [X] T032 [P] [US2] Update `lib/fretmonk_web/components/plan_components.ex` `plan_header/1` per contracts/ui.md § 1: neutral `<.notice id="plan-team-withdrawn" kind={:neutral} role="status">` with title and the `change_first` / `can_publish` body, `#plan-publish` link or disabled button with `#plan-publish-hint` per the state table, none of the published-state actions for this status; make the live-refresh points that already re-read `publish_state/2` update the notice
- [X] T033 [P] [US2] Update `lib/fretmonk_web/live/plans_live.ex`: add `team_withdrawn?/1` and the `<li id={"plans-team-withdrawn-#{@row.id}"} class="tag">` per contracts/ui.md § 2, keeping `published?/1` false for the row
- [X] T034 [P] [US2] Update `lib/fretmonk_web/live/publish_plan_live.ex`: mount for `:new` accepts `status: :withdrawn_by_team, changed?: true` with `block_count > 0` and prefills from the publication; other `withdrawn_by_team` cases redirect to `/plan/:id`; confirm errors use the existing `publish.error.withdrawn_by_team` message
- [X] T035 [US2] Add the four gettext keys of contracts/ui.md § 6 (`plan.team_withdrawn.title`, `plan.team_withdrawn.change_first`, `plan.team_withdrawn.can_publish`, `plan.team_withdrawn.tag`) to `priv/gettext/default.pot`, `priv/gettext/en/LC_MESSAGES/default.po` and `priv/gettext/pt_BR/LC_MESSAGES/default.po` (Portuguese only in pt_BR); run `mix gettext.extract --merge` and check no fuzzy entries
- [X] T036 [P] [US2] Add the same four keys to `docs/system-design/strings.en-US.json` and `docs/system-design/strings.pt-BR.json`
- [X] T037 [US2] Update `docs/system-design/06-screens.md`: the Plan row gains "withdrawn by the team (change required)" and "withdrawn by the team (can publish again)", the My plans row gains the "Withdrawn by the team" tag, the Publish plan row gains "form prefilled after a team withdrawal"
- [X] T038 [US2] Extend `e2e/support/conformance.ts` so the `/plan/:id` and `/plans` conformance-audit entries visit the team-withdrawn states (before and after a counted change) in both themes at 1440 and 320 points; create `e2e/tests/moderation-a11y.spec.ts` with axe, keyboard and 44-point target checks of the notice, tag and publish action at 320 and 1440 points

**Checkpoint**: US1, US2 and US4 deliver the full takedown with the author side.

---

## Phase 6: User Story 3 - Check reports and restore by mistake (Priority: P2)

**Goal**: The team reads a publication's reports (no emails) and restores one withdrawn by mistake exactly as it was, with every step recorded.

**Independent Test**: Report a publication as a user, read its reports with a team token, withdraw, restore; verify title, description, level, topics, content, `published_at` and id are byte-identical, the author's notice is gone, and records exist for each step.

### Tests for User Story 3

- [X] T039 [P] [US3] Extend `test/fretmonk/moderation_test.exs` with restore cases for every restore row of research R-05: prior `published` with source plan → `published` (all content and card columns, `published_at` and id identical, `withdrawn_at` and `team_prior_status` nil), prior `withdrawn_by_author` → `withdrawn_by_author`, source plan deleted → `withdrawn_by_author` keeping content with prior and resulting states on the record, any other state → `no_change`, not subject to the publication limit, no usage event; `read_reports/2` writes one `read_reports` `no_change` record in any publication state and `:publication_not_found` is recorded
- [X] T040 [P] [US3] Extend `test/fretmonk/reports_test.exs` for `Reports.for_team/1`: explicit columns only (no email field anywhere), oldest first, `[]` when none, reporter deleted → `%{account_id: nil, display_name: "deleted account"}`, publication author fields, comment returned as stored plain text, `:not_found` for an unknown id; confirm `Reports.submit/4` still refuses non-published publications
- [X] T041 [P] [US3] Extend `test/fretmonk_web/controllers/team_moderation_controller_test.exs` for `GET /team/publications/:id/reports` and `POST /team/publications/:id/restore`: bodies per contracts/team-moderation-api.md (`reason_label`, `submitted_at`, `forwarded`, `record_id`), markup in comments JSON-escaped, `404` and `422` recorded, restore `no_change`
- [X] T042 [P] [US3] Extend `test/fretmonk/accounts_test.exs` for FR-021: both `delete_account/1` and `delete_own_account/1` clear `reason` on the author's records, keep id, action, outcome, states, label, time and `publication_id`, erase the publication and its reports, and leave other users' records untouched
- [X] T043 [P] [US3] Create `e2e/tests/moderation-restore.spec.ts`: user reports a publication; team reads reports (no email, comment as text), withdraws, restores; gallery shows the same title, date and id; author's notice is gone and the plan shows Published (plus Unpublished changes when the plan changed meanwhile); a withdraw → author-withdrawn case and a plan-deleted case restore to `withdrawn_by_author`; records list withdraw, read_reports and restore newest first

### Implementation for User Story 3

- [X] T044 [P] [US3] Implement `Reports.for_team/1` in `lib/fretmonk/reports.ex` per contracts/contexts.md § 6 and data-model.md § 3: explicit column selects (`id`, `reason`, `comment`, `reporter_id`, reporter display name, `inserted_at`, `forwarded_at`), publication state/title/author display name and account id, oldest first, never an email
- [X] T045 [US3] Implement `Moderation.restore/3` and `Moderation.read_reports/2` in `lib/fretmonk/moderation.ex`: same transaction shape as `withdraw/3` (lock row, validate reason for restore, `Publication.team_restore_changeset/1` or nothing, one record); `read_reports/2` delegates to `Reports.for_team/1` and inserts the `read_reports` record (`no_change`, prior = resulting = current state) in the same transaction (depends on T018, T044)
- [X] T046 [US3] Implement `reports/2` and `restore/2` in `lib/fretmonk_web/controllers/team_moderation_controller.ex` and their bodies in `lib/fretmonk_web/controllers/team_moderation_json.ex` per contracts/team-moderation-api.md (depends on T045)
- [X] T047 [US3] Implement `Moderation.clear_reasons_for_user!/1` in `lib/fretmonk/moderation.ex` (sets `moderation_records.reason` to `NULL` for records whose `publication_id` belongs to the user's publications, using the only update the trigger allows) and call it in both deletion transactions of `lib/fretmonk/accounts.ex` immediately before `Publications.erase_for_user!/1` (research R-09)

**Checkpoint**: All four stories work independently.

---

## Phase 7: Polish & Cross-Cutting Concerns

**Purpose**: Operations documentation, privacy regression and the final gate.

- [X] T048 [P] Create `docs/operations/team-moderation.md` per research R-18: obtaining an identity with the existing mix tasks, curl recipes for the four endpoints, the rights-holder takedown procedure (reason format "copyright, request received YYYY-MM-DD"), reading records, interpreting refusal kinds, and the owner and response-time decision recorded as an operational decision (Q-1)
- [X] T049 [P] Add a privacy regression test (extend `test/fretmonk_web/live/plan_team_withdrawn_live_test.exs` and the gallery live tests) that rendered Plan, My plans, Publish and gallery pages never contain a withdraw reason, identity label, report comment or reporter after a withdraw and a restore (FR-017, SC-008)
- [X] T050 Run the quickstart.md validation: `mix ecto.rollback && mix ecto.migrate`, the `psql` `DELETE FROM moderation_records` trigger check, the listed `mix test` files, `(cd e2e && npx playwright test moderation gallery-conformance-audit design-conformance)` (automated steps only; the manual walkthrough steps 1–5 are listed under "Pre-merge manual verification")
- [X] T051 Run `mix precommit` and fix every pending issue (formatting, warnings, Gettext, Credo/Dialyzer as configured)
- T052 (moved out of the task list, see "Pre-merge manual verification" at the end of this file)

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)**: no dependencies; T002's `team_withdrawn_publication_fixture/1` is completed after T018
- **Foundational (Phase 2)**: blocks all user stories. Order: T003 → T004/T005 [P]; T006 → T007; T003, T004 → T008 → T009 → T010; T011 after T006
- **US1 (Phase 3)**: after Phase 2
- **US4 (Phase 4)**: after Phase 2; tests exercise the routes as soon as T020 exists for the happy paths but the 401 matrix needs only Phase 2
- **US2 (Phase 5)**: after Phase 2 for code; its tests and e2e use team withdrawal from US1 (T018, T020)
- **US3 (Phase 6)**: after Phase 2; T045 builds on T018; T047 touches `accounts.ex` independent of other stories
- **Polish (Phase 7)**: after the stories wanted

### User Story Dependencies

- **US1 (P1)**: no dependency on other stories — MVP
- **US4 (P1)**: independent of US1 logic (refusal path is foundational); verified across all four routes once US3 adds the remaining two actions
- **US2 (P1)**: needs a team-withdrawn publication, produced by US1's `withdraw/3` (or a direct fixture insert)
- **US3 (P2)**: independent; restore reuses US1's transaction shape

### Within Each User Story

- Tests are written first and must fail before implementation
- Schema/changesets (Phase 2) → context → controller/JSON → UI → catalogs → docs/e2e
- Same-file tasks are sequential: `lib/fretmonk/moderation.ex` (T008, T018, T019, T045, T047), `lib/fretmonk_web/controllers/team_moderation_controller.ex` (T009, T020, T046), `test/fretmonk/moderation_test.exs` (T012–T014, T016, T039), `test/fretmonk_web/controllers/team_moderation_controller_test.exs` (T017, T022, T024, T041)

### Parallel Opportunities

- Phase 2: T004, T005, T006 together after T003 where applicable; T011 beside T007
- US1 tests T012–T017 and T021 in parallel (T012–T014 and T016 share a file, so write them as separate `describe` blocks in sequence or by one author)
- US2: T032, T033, T034, T036 are different files and run in parallel after T031
- US3: T040, T041, T042, T043, T044 in parallel; T045 follows T044
- US1, US2, US3 can be staffed in parallel once Phase 2 is done

---

## Parallel Example: User Story 2

```bash
# After T031 (Publications changes), launch together:
Task: "Update plan_header/1 in lib/fretmonk_web/components/plan_components.ex (T032)"
Task: "Add the team-withdrawn tag in lib/fretmonk_web/live/plans_live.ex (T033)"
Task: "Accept withdrawn_by_team on mount in lib/fretmonk_web/live/publish_plan_live.ex (T034)"
Task: "Add the four keys to docs/system-design/strings.*.json (T036)"
```

---

## Implementation Strategy

### MVP First (User Story 1 Only)

1. Phase 1 (Setup) and Phase 2 (Foundational — includes the 401 recording, so the endpoint is safe from the start)
2. Phase 3 (US1): withdraw, records read, immutability
3. **Stop and validate**: withdraw a publication with `curl` and confirm it vanishes everywhere with one record

### Incremental Delivery

1. Setup + Foundational → schema, auth callback, routes
2. US1 → takedown works (MVP)
3. US4 → refusal matrix proven on all routes
4. US2 → author notice and republish block (the takedown cannot be undone by the author)
5. US3 → reports and restore, account-deletion reason clearing
6. Polish → operations doc, `mix precommit`, pre-merge manual checks

### Parallel Team Strategy

After Phase 2: one developer on US1 + US4 (API), one on US2 (Publications and LiveViews), one on US3 (reports, restore, account deletion).

---

## Notes

- [P] tasks = different files, no dependencies on incomplete tasks
- The migration must be generated with `mix ecto.gen.migration add_team_moderation` (AGENTS.md); its triggers are dropped in `down` before the table
- Never use `Process.sleep/1` or `Process.alive?/1` in tests; use `Process.monitor/1` and `:sys.get_state/1`
- Use `start_supervised!/1` for any process started in tests
- Commit after each task or logical group; stop at any checkpoint to validate the story

---

### Pre-merge manual verification (operator, not an automated task)

These checks need a person (visual comparison against the reference pictures) or the production environment, which no headless session has. They are a merge gate for this feature's pull request, performed by the operator, and are deliberately NOT checkbox tasks: do not re-add them as tasks and do not record a "pending" entry.

- Compare the Plan screen in the team-withdrawn states (before and after a counted change) and the My plans row with `docs/system-design/screens/plan.png` and `my-plans.png` at 1440 points and check at 320 points, both themes; record the result in `06-screens.md` (quickstart.md "Pre-merge manual verification").
- Walk through quickstart.md "Manual walkthrough" steps 1–5 in a dev server with an author A and a reader B in the browser (gallery reloads, plan notice, cookie-only request from devtools) and the curl recipes.
- After deploy, run the withdraw/restore recipe of `docs/operations/team-moderation.md` against a throwaway publication in production and record it in `docs/operations/go-live-log.md`.
