---

description: "Task list for Team Template Exercises (009)"
---

# Tasks: Team Template Exercises

**Input**: Design documents from `/specs/009-template-exercises/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/ (team-api.md, contexts-delta.md, ui-library.md), quickstart.md

**Tests**: Included. The plan and quickstart require ExUnit, LiveViewTest and Playwright coverage of every acceptance scenario (constitution quality gate: automated tests).

**Organization**: Tasks are grouped by user story. The team-side core (`Templates.apply_batch/2`) is Foundational because every story's tests need templates to exist; the story US4 then adds the authenticated HTTP interface, identity administration and push task.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies on incomplete tasks)
- **[Story]**: US1–US5 (maps to spec.md user stories)
- Paths are relative to the repository root (single Phoenix project)
- "data-model.md `Entity.field`" is the canonical constraint citation; do not restate those rules

## Path Conventions

`lib/guitar_ritual/` (contexts), `lib/guitar_ritual_web/` (web), `priv/`, `test/guitar_ritual/`, `test/guitar_ritual_web/`, `test/support/`, `e2e/tests/`, `e2e/support/`, `lib/mix/tasks/` (new).

---

## Phase 1: Setup

**Purpose**: Starter content and directories shared by later phases

- [X] T001 [P] Create starter content file `priv/content/templates.json` in the `PUT /team/templates` body format (contracts/team-api.md "Starter content file"): the five templates of research.md R-11, all with `pt` name and instructions (and `en` text), `chromatic-1-2-3-4` named "Cromático 1-2-3-4" in `warm_up`; field rules per data-model.md § 6 (`Input` table)
- [X] T002 [P] Create empty directories/placeholders needed by later tasks: `lib/mix/tasks/` and `lib/guitar_ritual/templates/` (no code yet; skip if created by a later task in the same commit)

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Migration, schemas, the `Templates` context core (`apply_batch/2`), and fixtures. Blocks all user stories.

**⚠️ CRITICAL**: No user story work can begin until this phase is complete

- [X] T003 Generate the migration with `mix ecto.gen.migration add_template_exercises` and implement it in `priv/repo/migrations/<ts>_add_template_exercises.exs`: alter `exercises` (data-model.md `exercises.user_id` nullable, `exercises.team_key`, `exercises.listed`; constraints `exercises_owner_xor_team_key`, `exercises_team_key_format`, unique `exercises_team_key_index`, partial index `exercises_templates_listed_name_key_index`); create `exercise_template_texts` (data-model.md `exercise_template_texts.exercise_id`, `.language`, `.name`, `.instructions`, unique `(exercise_id, language)`), `team_identities` (data-model.md `team_identities.label`, `.token_hash`, `.expires_at`, `.revoked_at`) and `template_changes` (data-model.md `template_changes.team_identity_id`, `.identity_label`, `.action`, `.template_key`, `.inserted_at`, index `(template_key, inserted_at DESC)`, trigger `template_changes_append_only` via `execute/2`); run `mix ecto.migrate` and confirm rollback works
- [X] T004 [P] Update `lib/guitar_ritual/exercises/exercise.ex`: add `field :team_key`, `field :listed` (data-model.md `exercises.team_key`, `exercises.listed`), `has_many :texts`, `origin/1` (`:template` | `:own` derived from `team_key`), and `template_changeset/2` used only by `Templates`; `changeset/2` must still not cast `user_id`, `team_key` or `listed`
- [X] T005 [P] Create schema `lib/guitar_ritual/templates/template_text.ex` for `exercise_template_texts` (data-model.md `exercise_template_texts.language`, `.name`, `.instructions`)
- [X] T006 [P] Create schema `lib/guitar_ritual/templates/team_identity.ex` for `team_identities` (data-model.md `team_identities.label`, `.token_hash`, `.expires_at`, `.revoked_at`)
- [X] T007 [P] Create schema `lib/guitar_ritual/templates/template_change.ex` for `template_changes` (data-model.md `template_changes.action`, `.template_key`, `.identity_label`)
- [X] T008 [P] Create embedded schema `lib/guitar_ritual/templates/input.ex` validating team input per data-model.md § 6 (all error codes: `key_invalid`, `key_duplicate`, `category_invalid`, `duration_invalid`, `tempo_invalid`, `texts_required`, `language_unsupported`, `name_required`, `name_too_long`, `instructions_too_long`, `field_unknown`, `templates_required`, `batch_too_large`); constraints from data-model.md `exercises.team_key`, `exercises.category`, `exercises.default_duration_minutes`, `exercises.default_start_bpm`, `exercises.default_target_bpm`, `exercise_template_texts.name`, `exercise_template_texts.instructions`; messages in English and never echoing submitted name/instructions text (R-12)
- [X] T009 Create context `lib/guitar_ritual/templates.ex` with `apply_batch/2` (validate whole batch first, then one transaction with `FOR UPDATE` row locks; statuses `loaded`/`updated`/`unchanged` with name trim normalization; full language replacement; recompute display copy `name`/`name_key`/`instructions` and `listed` from `pt` text per data-model.md `exercises.listed` and the state diagram; bump `lock_version` on update; insert one `template_changes` row only for `loaded`/`updated`; all queries `log: false`) and `display_language/0` (depends on T003–T008)
- [X] T010 [P] Create test fixtures `test/support/templates_fixtures.ex` (build/load a template via `Templates.apply_batch/2`, create a team identity, helper to hide a template by loading `en` only)
- [X] T011 Write `test/guitar_ritual/templates_test.exs`: load/update/unchanged, full replacement, all-or-nothing on any invalid item, every error code of data-model.md § 6 including refused examples (duration 7, tempo 241, category "jazz", blank pt name, language "es", key "Chromatic_1"), records only on change, display copy + `listed` states (en-only → unlisted; update dropping pt → unlisted keeping last pt copy), concurrent same-key serialization
- [X] T012 [P] Write `test/guitar_ritual/templates/starter_content_test.exs`: `priv/content/templates.json` applies cleanly through `Templates.apply_batch/2`, ≥ 3 templates, all with `pt` text, includes `chromatic-1-2-3-4` named "Cromático 1-2-3-4" (FR-021)
- [X] T013 [P] Write `test/guitar_ritual/templates/changes_test.exs`: trigger `template_changes_append_only` refuses UPDATE and DELETE at SQL level; record holds label, action, key, UTC time

**Checkpoint**: Templates can be loaded in tests; user stories can begin.

---

## Phase 3: User Story 1 - New user sees a ready-to-use library (Priority: P1) 🎯 MVP

**Goal**: Every signed-in user sees visible templates with a text "template" label, an invitation when they own none, and correct "N of M" counts, search and filters.

**Independent Test**: Load templates via `Templates.apply_batch/2`, sign in as a brand-new user, open `/exercises`: templates listed with the label and the invitation shown; `/exercises` search/filter/count include templates.

### Tests for User Story 1

- [X] T014 [P] [US1] Extend `test/guitar_ritual/exercises_test.exs`: `list_library/2` own ∪ visible templates in `name_key, inserted_at, id` order, search and category filter, hidden (unlisted) templates excluded, `library_counts/1` (`own`, `templates`), `usable_exercise_ids/2`, `get_library_item/2`, `get_visible_template/2` (missing/malformed/hidden/foreign ids → `nil`)
- [X] T015 [P] [US1] Write `test/guitar_ritual/exercises_performance_test.exs` (extend if it exists): 500 own + 100 templates, list/search/count within the 003 limits, one query each (SC-007)
- [X] T016 [P] [US1] Extend `test/guitar_ritual_web/live/exercises_live_test.exs` using ids `#exercises-count`, `#exercises-invitation`, `#invitation-new-exercise`, `#exercises-empty`, `[data-role=origin-badge]`: badges on templates vs own rows, invitation only when `own == 0 && templates > 0`, empty state only when both are 0, "N of M" with M = own + templates, "Instructions only" summary for templates

### Implementation for User Story 1

- [X] T017 [US1] Add to `lib/guitar_ritual/exercises.ex`: `list_library/2`, `library_counts/1`, `get_library_item/2`, `get_visible_template/2`, `usable_exercise_ids/2` per contracts/contexts-delta.md (single query for list; `log: false`; `list_exercises/2`, `count_exercises/1`, `get_exercise/2`, `create_exercise/2`, `owned_exercise_ids/2`, `duplicate_name?/3` stay owner-only)
- [X] T018 [P] [US1] Add `origin_badge/1` and `invitation/1` components and the template material summary to `lib/guitar_ritual_web/components/exercise_components.ex` (text label, not color alone; ≥ 44 px targets; selectors from contracts/ui-library.md § 1)
- [X] T019 [US1] Update `lib/guitar_ritual_web/live/exercises_live.ex` to use `list_library/2` and `library_counts/1`, render badge, count `#exercises-count`, `#exercises-invitation` / `#exercises-empty` rules, and link template rows to the same `/exercises/:id?<list query>` address (depends on T017, T018)
- [X] T020 [P] [US1] Add catalog keys `exercise.origin.template`, `exercise.origin.own`, `exercises.invitation.title`, `exercises.invitation.body`, `exercises.invitation.new_exercise`, `exercises.invitation.customize_hint` in PT-BR and EN under `priv/gettext/` (`default.pot`, `en/`, `pt_BR/`); run `mix gettext.extract --merge`
- [X] T021 [P] [US1] Write `e2e/support/templates.ts` (mint token via test route, push templates via real `PUT /team/templates`) and `e2e/tests/templates-library.spec.ts`: new user sees templates + invitation; search/filter count (running it needs the test-only route from T044)

**Checkpoint**: US1 independently functional.

---

## Phase 4: User Story 2 - Templates are protected, but can be practiced and planned (Priority: P1)

**Goal**: Read-only template view at `/exercises/:id`, every mutation refused server-side, templates usable in plan blocks, session and tempo log.

**Independent Test**: Add a template to a plan block, practice it, log a clean tempo; open the template and confirm no edit/delete exists, including via hand-built events and `update_exercise/4` / `delete_exercise/2`.

### Tests for User Story 2

- [X] T022 [P] [US2] Extend `test/guitar_ritual/exercises_test.exs`: `update_exercise/4` and `delete_exercise/2` on a template return `{:error, :template}` and leave it unchanged (hidden/unknown ids still `{:error, :not_found}`)
- [X] T023 [P] [US2] Extend `test/guitar_ritual/plans_test.exs`: `add_block` accepts a visible template and copies default duration/tempos; hidden template and other users' exercise → "not found"; block view carries `origin`; unlisted template referenced by an existing block still renders its last pt copy (R-02)
- [X] T024 [P] [US2] Extend `test/guitar_ritual/practice/tempo_entries_test.exs`: `tempo_logged` on a visible template is stored under the sender and linked; on a hidden template stored unlinked; entry shown under the template's current pt name; other users cannot read it (FR-022)
- [X] T025 [P] [US2] Extend `test/guitar_ritual_web/live/exercise_editor_live_test.exs` with ids `#template-view`, `#template-origin`, `#template-name`, `#template-category`, `#template-duration`, `#template-tempos`, `#template-instructions`, `#template-customize`, `#template-back`: read-only view contents, absence of form/Save/Delete/clips, every mutating event (save, delete, clip events, hand-built) → no change + flash `exercise.template.read_only`, hidden/unknown/malformed id → not found
- [X] T026 [P] [US2] Extend `test/guitar_ritual_web/live/plan_live_test.exs`: library picker includes templates with badge, invitation when `own == 0`, template added to a day, block shows origin badge and current template name

### Implementation for User Story 2

- [X] T027 [US2] In `lib/guitar_ritual/exercises.ex` make `update_exercise/4` and `delete_exercise/2` return `{:error, :template}` for template ids without touching them (contracts/contexts-delta.md "Changed behavior")
- [X] T028 [US2] In `lib/guitar_ritual/plans.ex` make `fetch_exercise/2` (used by `apply_change/2` `add_block`) accept an own exercise or a visible template, and add `origin` (`"own"`/`"template"`) to the block view in `snapshot/1` / `day_blocks/2` (depends on T017)
- [X] T029 [US2] In `lib/guitar_ritual/practice.ex` link `tempo_logged` `exercise_id` when it is in `Exercises.usable_exercise_ids/2` (replacing `owned_exercise_ids/2`); otherwise unlinked as in 008; entry `user_id` stays the sender (depends on T017)
- [X] T030 [P] [US2] Add `template_view/1` component (region `#template-view`, ids from contracts/ui-library.md § 2; instructions as escaped plain text with `whitespace-pre-line`, no links; ≥ 44 px targets) to `lib/guitar_ritual_web/components/exercise_components.ex`
- [X] T031 [US2] Update `lib/guitar_ritual_web/live/exercise_editor_live.ex`: resolve `:id` via `get_library_item/2`; template mode renders `template_view/1` with `#template-customize` (`/exercises/new?template=<id>&<list query>`) and `#template-back`; a single guard clause refuses every mutating `handle_event` in template mode with flash `exercise.template.read_only`; hidden/unknown ids use existing not-found handling (depends on T017, T030)
- [X] T032 [P] [US2] Update `lib/guitar_ritual_web/components/plan_components.ex` and `lib/guitar_ritual_web/live/plan_live.ex`: library via `list_library/2` + `library_counts/1`, origin badge on library items and blocks, invitation/empty rules (invitation "New exercise" → `/exercises/new?from=plan`); touch `assets/js/plan/library.ts` / `assets/js/plan/board.ts` and their Vitest tests only if items/blocks are rendered client-side (badge text from data attributes) (depends on T017, T028)
- [X] T033 [P] [US2] Add catalog keys `exercise.template.customize`, `exercise.template.customize_named`, `exercise.template.back`, `exercise.template.instructions_heading`, `exercise.template.no_instructions`, `exercise.template.read_only`, `page_title.template` in PT-BR and EN (`priv/gettext/`), then `mix gettext.extract --merge`
- [X] T034 [P] [US2] Write `e2e/tests/templates-readonly.spec.ts` (no Edit/Delete; direct editing address shows read-only view) and `e2e/tests/templates-plan.spec.ts` (template added to a block, practiced, clean tempo logged and listed under the template name)

**Checkpoint**: US1 and US2 work independently.

---

## Phase 5: User Story 3 - Customize a template into the user's own exercise (Priority: P1)

**Goal**: Customize opens a pre-filled unsaved new exercise; saving creates the user's own exercise and leaves the template untouched.

**Independent Test**: Customize "Chromatic 1-2-3-4", set duration 10, save; the library has the user's own exercise at 10 min and the template still has its original duration.

### Tests for User Story 3

- [X] T035 [P] [US3] Extend `test/guitar_ritual_web/live/exercise_editor_live_test.exs`: `/exercises/new?template=<id>` pre-fills name, category, duration, tempos, instructions; no exercise exists before save (FR-011); save creates one own exercise (`user_id` from scope, no `team_key`, no stored link) and patches to `/exercises/<new id>`; second save updates the same exercise; template unchanged; unknown/hidden template id → not found; unchanged leave asks nothing, changed leave shows the 003 unsaved-changes dialog; no Delete, no clips

### Implementation for User Story 3

- [X] T036 [US3] In `lib/guitar_ritual_web/live/exercise_editor_live.ex` handle `?template=<id>` on the new-exercise route: prefill via `Exercises.get_visible_template/2` as an unsaved form (`to_form/2`), title `page_title.exercise_new`, save through the unchanged `create_exercise/2`, then `push_patch` to `/exercises/<new id>`; unknown/hidden id → not found (depends on T031)
- [X] T037 [P] [US3] Write `e2e/tests/templates-customize.spec.ts`: customize → change to 10 min → save; copy listed as "your exercise"; template keeps its original duration; count "6 of 6"

**Checkpoint**: US1–US3 work independently.

---

## Phase 6: User Story 4 - The team loads and updates templates outside the product (Priority: P2)

**Goal**: Authorized team members, each with a personal identity, load/update templates through a token-authenticated HTTP API with a permanent record; no product screen offers it.

**Independent Test**: Call `PUT /team/templates` with a valid token (load, then update), then with a user session and with no credentials; verify results, refusals and the change records.

### Tests for User Story 4

- [X] T038 [P] [US4] Write `test/guitar_ritual/templates/identities_test.exs`: `grant_identity/2` returns plaintext token once and stores only the SHA-256 hash (data-model.md `team_identities.token_hash`), default 180 days and 1–365 bound (data-model.md `team_identities.expires_at`), label 1–100 chars (data-model.md `team_identities.label`), `authenticate/1` rejects unknown/revoked/expired/malformed, `revoke_identity/1` idempotent and isolated to one identity, `list_identities/0` never exposes hash; `list_changes/1` newest-first (≤ 500), `{:error, :key_invalid}`, records survive revocation
- [X] T039 [P] [US4] Write `test/guitar_ritual_web/controllers/team_template_controller_test.exs`: 401 for missing header, non-Bearer, wrong, expired, revoked token and session-cookie-only (identical body `{"error":"unauthorized"}`, nothing changed/recorded); 200 results ordered as the request with `loaded`/`updated`/`unchanged`; 422 listing every problem across items with `key: null` + `index` for bad keys and no echo of submitted text; 400 `malformed_json`; 413 over 1 MB; 1–200 batch bounds; idempotent resend adds no record; `GET /team/templates/changes?key=` returns records, 422 on bad key; other methods/paths → 404; `cache-control: no-store`; a team token is not accepted on user routes
- [X] T040 [P] [US4] Write `test/guitar_ritual_web/templates_logging_test.exs` (CaptureLog): no template/exercise text and no token in logs for team requests, library views and tempo logs (FR-019, R-12)

### Implementation for User Story 4

- [X] T041 [US4] In `lib/guitar_ritual/templates.ex` add `authenticate/1` (hash lookup; valid iff `revoked_at IS NULL AND expires_at > now()`), `grant_identity/2` (token `grt_` + 43 URL-safe base64 chars from `:crypto`), `list_identities/0`, `revoke_identity/1`, `list_changes/1` (depends on T009)
- [X] T042 [P] [US4] Create plug `lib/guitar_ritual_web/plugs/team_auth.ex`: Bearer token → `conn.assigns.team_identity` or 401 `{"error":"unauthorized"}`, `cache-control: no-store`, never reads the session
- [X] T043 [US4] Create `lib/guitar_ritual_web/controllers/team_template_controller.ex` (`update` for PUT, `changes` for GET) and `lib/guitar_ritual_web/controllers/team_template_json.ex` per contracts/team-api.md; body limit 1 MB in the endpoint/parsers config where needed (`lib/guitar_ritual_web/endpoint.ex`) (depends on T041, T042)
- [X] T044 [US4] Update `lib/guitar_ritual_web/router.ex`: `:team_api` pipeline (`accepts ["json"]` + `TeamAuth`, no session fetch), `scope "/team"` with `PUT /templates` and `GET /templates/changes` (`log: false`), plus the test-only route `POST /__test__/team/identities` (and starter-content apply route) in the existing test/e2e-only scope; add handlers in `lib/guitar_ritual_web/controllers/test_support_controller.ex` (depends on T043)
- [X] T045 [P] [US4] Add `grant_team_identity/2`, `list_team_identities/0`, `revoke_team_identity/1` to `lib/guitar_ritual/release.ex` (load app, start repo, delegate to `Templates`, print token once / list without hash)
- [X] T046 [P] [US4] Create Mix tasks `lib/mix/tasks/team.identity.grant.ex` (`"Label" --days N`), `lib/mix/tasks/team.identity.list.ex`, `lib/mix/tasks/team.identity.revoke.ex` (`<id>`) per contracts/team-api.md "Identity administration"
- [X] T047 [P] [US4] Create `lib/mix/tasks/templates.push.ex`: `mix templates.push [FILE] [--url URL]`, defaults `priv/content/templates.json` and `http://localhost:4000`, token from `GUITAR_RITUAL_TEAM_TOKEN`, `Req.put/2`, one line per key or every error, non-zero exit on non-200

**Checkpoint**: US4 works independently; also unblocks e2e specs (T021, T034, T037).

---

## Phase 7: User Story 5 - Updating a template never rewrites users' copies (Priority: P2)

**Goal**: A team update reaches all users and plan blocks' joined text on next view, but never alters customized copies or block-owned values.

**Independent Test**: Customize a template and save; update the template's instructions via the team operation; the copy keeps the old text, the template and plan blocks show the new text.

### Tests for User Story 5

- [X] T048 [P] [US5] Extend `test/guitar_ritual/plans_test.exs` and `test/guitar_ritual/templates_test.exs`: after a template update, a block referencing it shows new name/category/instructions but keeps block-owned duration/tempos; a previously customized copy keeps all its values; `list_library/2` shows the new text
- [X] T049 [P] [US5] Write `e2e/tests/templates-update.spec.ts`: push template, customize, update via `PUT /team/templates`, verify template and today's block show new instructions while the block duration and the copy are unchanged (SC-006)

### Implementation for User Story 5

- [X] T050 [US5] Verify (and fix if needed) that `Templates.apply_batch/2` update writes only the template row, its texts and display copy — never `plan_blocks`, tempo entries or other users' exercises — and that blocks/session read name/category/instructions through the join (`lib/guitar_ritual/templates.ex`, `lib/guitar_ritual/plans.ex`); no new code expected beyond fixes

**Checkpoint**: All user stories functional.

---

## Phase 8: Polish & Cross-Cutting Concerns

- [X] T051 [P] Write `e2e/tests/templates-a11y.spec.ts`: axe on list, read-only view, Customize, Plan library; keyboard operation, focus visibility, ≥ 44 px targets, 320 and 1920 px, PT and EN
- [X] T052 [P] Confirm `test/guitar_ritual_web/catalog_coverage_test.exs` passes for both locales with all ~13 new keys and gettext is up to date (`mix gettext.extract --check-up-to-date`)
- [X] T053 Review that no template text, token or hash is logged or echoed anywhere (queries `log: false`, `/team` routes `log: false`, error messages) and that team tokens are refused outside `/team` and sessions refused on `/team` (FR-013, FR-019)
- [X] T054 Run quickstart.md § 4 manual walkthrough against the dev server (grant, push twice, changes, 401, customize, plan/practice, update, revoke)
- [X] T055 Run `scripts/check.sh` and `mix precommit`; fix any failures

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (1)** → **Foundational (2)** blocks all stories.
- **US1 (3)**, **US2 (4)**, **US3 (5)** (all P1) depend on Phase 2 only; US2 and US3 touch `exercise_editor_live.ex` (T031 before T036) and all three share `exercises.ex` (T017 first).
- **US4 (6)** depends on Phase 2 (T009); independent of US1–US3 in code, but its test route (T044) is needed to run the e2e specs T021, T034, T037, T049.
- **US5 (7)** depends on Phase 2, US2 (blocks) and US3 (copies), and US4 for the e2e spec.
- **Polish (8)** after the desired stories are complete.

### Within Each Story

Tests written first and failing → context functions → components → LiveView → catalog keys → e2e.

### Story Order for Delivery

US1 (MVP) → US2 → US3 → US4 → US5. Because US4's HTTP interface is only needed for e2e and real use, ExUnit-level work on US1–US3 can proceed using `Templates.apply_batch/2` fixtures.

## Parallel Opportunities

- Phase 2: T004–T008 together; then T010, T012, T013 in parallel with T011.
- US1: T014, T015, T016 together; T018 and T020 in parallel with T017.
- US2: T022–T026 together; T030, T032, T033 in parallel once T017/T028 are in.
- US4: T038–T040 together; T042, T045, T046, T047 in parallel after T041.
- Different stories can run in parallel by different developers once Phase 2 is done (coordinate on `exercises.ex` and `exercise_editor_live.ex`).

### Parallel Example: User Story 1

```text
Task: "Extend test/guitar_ritual/exercises_test.exs for list_library/library_counts"        (T014)
Task: "Write test/guitar_ritual/exercises_performance_test.exs"                             (T015)
Task: "Extend test/guitar_ritual_web/live/exercises_live_test.exs"                          (T016)
Task: "Add origin_badge/invitation components in exercise_components.ex"                     (T018)
Task: "Add catalog keys exercise.origin.* and exercises.invitation.*"                        (T020)
```

## Implementation Strategy

### MVP First (User Story 1)

1. Phase 1 + Phase 2 (templates loadable via `apply_batch/2`).
2. Phase 3 (US1): library list with badges, counts, invitation.
3. **Stop and validate** with `mix test` for the US1 tests; demo with fixtures.

### Incremental Delivery

1. Add US2 (protection, plan, practice) → validate.
2. Add US3 (Customize) → validate.
3. Add US4 (team API, identities, push task) → run the e2e specs and quickstart § 4.
4. Add US5 (update propagation) → Polish → `scripts/check.sh` and `mix precommit`.

## Notes

- [P] = different files, no dependency on incomplete tasks.
- Templates are rows of `exercises` with `user_id IS NULL` (R-01): user-facing owner checks stay on every path; only `Templates` writes templates.
- Commit after each task or logical group; stop at any checkpoint to validate.
