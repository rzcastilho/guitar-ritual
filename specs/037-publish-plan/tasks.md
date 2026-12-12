---

description: "Task list for Publish a Plan to the Gallery (037)"
---

# Tasks: Publish a Plan to the Gallery

**Input**: Design documents from `/specs/037-publish-plan/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/contexts.md, contracts/ui.md, quickstart.md

**Tests**: Included. The plan and constitution require ExUnit coverage of server domain logic and Playwright journeys, XSS, layout and conformance audits (plan.md Technical Context, research R-18).

**Organization**: Grouped by user story. Citations such as `data-model.md Publication.title` point to the canonical field definition; constraints are not restated.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies on incomplete tasks)
- **[Story]**: US1–US4 from spec.md

## Path Conventions

Single Phoenix project: `lib/fretmonk/`, `lib/fretmonk_web/`, `priv/`, `test/`, `e2e/`, `docs/system-design/`.

---

## Phase 1: Setup

**Purpose**: Baseline before changing shared code

- [X] T001 Run `docker compose up --wait db` and `mix test test/fretmonk/plans_test.exs test/fretmonk/gallery_test.exs test/fretmonk/accounts_test.exs` to record a green baseline (plan.md "Notes for tasks")
- [X] T002 Generate the migration with `mix ecto.gen.migration create_publications` (creates `priv/repo/migrations/<ts>_create_publications.exs`)

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Schema, ledger extraction, snapshot builder and shared i18n that all stories need

**⚠️ CRITICAL**: No user story work can begin until this phase is complete

- [X] T003 Extract `Fretmonk.Plans.Ledger.run/5` (former private `with_request/4` + `record_request/3`, unchanged semantics) into `lib/fretmonk/plans/ledger.ex` and make `lib/fretmonk/plans.ex` call it with its existing replays (contracts/contexts.md §4); then run `mix test test/fretmonk/plans_test.exs` and the existing copy e2e specs unchanged (pure refactor)
- [X] T004 Fill the migration `priv/repo/migrations/<ts>_create_publications.exs`: create table `publications` with every column, check constraint, generated `search_document` and the five indexes of `data-model.md` §1 (all `Publication.*` fields, including the generated `Publication.search_document` with its GIN index); widen `plans_origin_valid` and `plans_source_consistent` (`data-model.md` §3 `plans.origin`, `plans.source_key`, `plans.source_title`, `plans.source_author`), `exercises_source_consistent` (`data-model.md` §4 `exercises.source_key`, `exercises.source_title`, `exercises.source_author`), and add `'publish'` to `plan_changes_action_valid` (`data-model.md` §5 `plan_changes.action`); reversible `up`/`down`
- [X] T005 [P] Create schema `Fretmonk.Publications.Publication` with `create_changeset/3` in `lib/fretmonk/publications/publication.ex`; implement fields and validations per `data-model.md` Publication.title, Publication.title_key, Publication.description, Publication.level, Publication.topics, Publication.search_text, Publication.study_days, Publication.weekly_minutes, Publication.content, Publication.content_digest, Publication.published_at; set `Publication.user_id`/`Publication.source_plan_id` (`data-model.md` §1) from the struct, never cast; map `check_constraint`/`unique_constraint` (one live publication per plan) to messages
- [X] T006 [P] Add `:community` to the `origin` enum and a kind argument to `copy_changeset/3` in `lib/fretmonk/plans/plan.ex` per `data-model.md` §3 `plans.origin`; never cast `plans.source_key`, `plans.source_title`, `plans.source_author` from input
- [X] T007 [P] Create embedded schema `Fretmonk.Publications.PublishForm` in `lib/fretmonk/publications/publish_form.ex` per `data-model.md` PublishForm.title, PublishForm.description, PublishForm.level, PublishForm.topics (trim, dedupe, reorder to `Topic.values/0`, message keys from §6)
- [X] T008 Create pure `Fretmonk.Publications.Snapshot` in `lib/fretmonk/publications/snapshot.ex`: `build/2` (allow-list select that never reads notes, tempo entries, sessions or email; media re-validation with the exercise editor's rules: YouTube video, `https` audio; `{:error, :no_blocks | {:invalid_media, name}}`), `digest/2` (SHA-256 of deterministic encoding), `detail/1` (read model of `data-model.md` §8, `totals` via `Plans.totals/1`); document shape per `data-model.md` §2 (research R-03, R-04, R-05)
- [X] T009 [P] Unit tests for the snapshot builder in `test/fretmonk/publications/snapshot_test.exs`: allow-list privacy (notes, ids, email absent), no-blocks, invalid video/audio naming the exercise, derived `study_days`/`weekly_minutes`, digest determinism and sensitivity to form values
- [X] T010 Add the base gettext keys shared by all stories (`publish.*`, `gallery.source.*`, `gallery.author.by`, "Yours", `plan.copy.community_mark`, origin line, refusal and rate-limit plurals via `ngettext`) to `priv/gettext/default.pot`, `priv/gettext/en/LC_MESSAGES/default.po`, `priv/gettext/pt_BR/LC_MESSAGES/default.po` (research R-17); keep catalogs in sync as later tasks add strings

**Checkpoint**: Migration runs (`mix ecto.migrate`), existing tests still green, snapshot unit tests green.

---

## Phase 3: User Story 1 - Publish my plan with a clear preview (Priority: P1) 🎯 MVP

**Goal**: Owner opens the publish flow from the Plan screen, fills the form, sees the exact preview and confirms, creating an immutable snapshot; the Plan screen then shows "Published".

**Independent Test**: Open a plan with blocks, fill form, preview, confirm; verify a publication row exists with only previewed content and the Plan screen shows the published mark and link (quickstart scenarios 1, 2, 9).

### Tests for User Story 1

- [X] T011 [P] [US1] Context tests in `test/fretmonk/publications_test.exs`: `publish_state/2`, `change_form/3` prefill, `preview/3` (valid, `{:invalid, _}`, `:no_blocks`, `{:invalid_media, _}`, `:not_found`), `publish/4` success, duplicate request id returns `duplicate: true`, concurrent confirmations create one row, `{:changed, preview}` after plan/exercise edit, `{:already_published, id}`, `:no_blocks` at confirm, foreign plan `:not_found` writes nothing, tampered level/topics, snapshot unchanged after plan edit/delete (SC-006, source plan deleted keeps publication), privacy (SC-002)
- [X] T012 [P] [US1] LiveView tests in `test/fretmonk_web/live/publish_plan_live_test.exs` using ids `#publish-form`, `#publish-title`, `#publish-description`, `#publish-level-<v>`, `#publish-topic-<v>`, `#publish-public`, `#publish-private`, `#publish-terms-link`, `#publish-continue`, `#publish-preview`, `#publish-not-published`, `#publish-back`, `#publish-confirm`, `#publish-changed`, `#publish-error`; field errors, foreign plan redirect to `/plan`, already published redirect
- [X] T013 [P] [US1] Extend `test/fretmonk_web/live/plan_live_test.exs`: `#plan-publish` link, `#plan-published` and `#plan-published-link` after publishing, `#plan-action-status` message

### Implementation for User Story 1

- [X] T014 [US1] Implement `Fretmonk.Publications` in `lib/fretmonk/publications.ex`: `publish_state/2`, `change_form/3`, `preview/3`, `publish/4` (single transaction under `Plans.Ledger` action `"publish"`: lock user → record request id → lock plan FOR UPDATE owner-only → already-published check → build snapshot with exercises FOR SHARE → compare digest → insert; `Repo` calls with `log: false`) per contracts/contexts.md §1 and research R-06, R-07; rate-limit check is added in US3 (T031) at the marked step
- [X] T015 [P] [US1] Create `lib/fretmonk_web/components/publish_components.ex`: form step (inputs via `<.input>`, level radio chips and topic checkbox chips in fieldsets with legends, `#publish-public`/`#publish-private` wells, terms line and link to `/terms`), preview step reusing `GalleryComponents` week/load/material rows (contracts/ui.md §3)
- [X] T016 [US1] Create `lib/fretmonk_web/live/publish_plan_live.ex` (`:new`): steps `:form`/`:preview`, events `validate`, `preview`, `back`, `confirm` (request id assigned at mount, digest carried), `{:changed, preview}` shows `#publish-changed`, success `redirect/2` to `/plan/:id` with status, refusals in `#publish-error` (`role="alert"`), unknown events ignored; wrap in `<Layouts.app flash={@flash} ...>`
- [X] T017 [US1] Add route `live "/plan/:id/publish", PublishPlanLive, :new` to the `:plan` live session in `lib/fretmonk_web/router.ex`
- [X] T018 [US1] Change `lib/fretmonk_web/live/plan_live.ex` to load `publish_state` and refresh block count after changes, and `lib/fretmonk_web/components/plan_components.ex` `plan_header/1` aside: `#plan-publish` (link-button), `#plan-published` tag + `#plan-published-link` (contracts/ui.md §2); disabled state is completed in US4 (T037)
- [X] T019 [US1] Add US1 strings (form labels, hints, wells, preview, confirm, changed notice, success status, refusals) to the three gettext files

**Checkpoint**: US1 fully works and is independently testable; ExUnit for US1 green.

---

## Phase 4: User Story 2 - Others find, view and copy the publication (Priority: P1)

**Goal**: Publications appear in the gallery list with team plans, filterable and searchable, with author name and "Yours"; detail view and copy work.

**Independent Test**: As a second user search the published title; see card with "4 days · 180 min a week" and author name, no email; switch source filter; open and copy (quickstart 3, 4, 5).

### Tests for User Story 2

- [X] T020 [P] [US2] Extend `test/fretmonk/gallery_test.exs`: union list ordering `published_at DESC, title_key, kind, id`, `source` filter parsing/`filters_to_params/1`, level/topic/search (title and description, accent-insensitive prefix) over publications, `count_plans/2` and `any_plans?/1`, `author_name` is current display name, `own?`, no email key in any card/detail, `get_publication/2`, `get_publication_exercise/3`, `fetch_publication_for_copy/1`
- [X] T021 [P] [US2] Extend `test/fretmonk/plans_test.exs`: `copy_publication/4` result variants (ok, duplicate, `:already_copied` and `again: true`, `:not_found`, `:rate_limited` sharing action `"copy"`, `:limit`, `:gone`), origin `:community` with `source_key`/`source_title`/`source_author`, exercises with `template_id` NULL, duplicate-name mark `plan.copy.community_mark`, all-or-nothing
- [X] T022 [P] [US2] Extend `test/fretmonk_web/live/gallery_live_test.exs` (`#gallery-source`, `#gallery-source-all|team|community`, community card path, `[data-own]`) and `test/fretmonk_web/live/gallery_plan_live_test.exs` (`:publication` and `:publication_exercise` actions, `#gallery-plan-own`, copy events, unavailable state for malformed/missing id)

### Implementation for User Story 2

- [X] T023 [US2] Change `lib/fretmonk/gallery.ex`: `source` filter in `parse_filters/1`/`filters_to_params/1`; `list_plans/3`, `count_plans/2`, `any_plans?/1` as `UNION ALL` over `gallery_plans` and `publications` (research R-08, R-09) with card shape of `data-model.md` §8 joined to `users` for the display name only; add `get_publication/2`, `get_publication_exercise/3`, `fetch_publication_for_copy/1` (FOR SHARE) per contracts/contexts.md §3; module stays read-only for user content
- [X] T024 [US2] Add `Plans.copy_publication/4` to `lib/fretmonk/plans.ex` reusing the existing copy rules and `Plans.Ledger` with action `"copy"` (research R-11); origin `:community`, author display name recorded at copy time
- [X] T025 [P] [US2] Change `lib/fretmonk_web/components/gallery_components.ex`: source segmented control `#gallery-source` (three options incl. "All", inside `#gallery-filters`), card author line "by <name>" vs team label, outline tag `[data-own]` "Yours", detail header meta and `#gallery-plan-own`; and `lib/fretmonk_web/components/plan_components.ex` community origin line `#plan-origin` "Copied from “title” by <author>"
- [X] T026 [US2] Change `lib/fretmonk_web/live/gallery_live.ex` (source filter handling via `phx-change="filter"` patching the address, community card paths `/gallery/publications/:id?<filters>`) and `lib/fretmonk_web/live/gallery_plan_live.ex` (`:publication` and `:publication_exercise` actions, copy dispatch to `Plans.copy_publication/4`, `unavailable/1` for missing ids)
- [X] T027 [US2] Add routes `/gallery/publications/:id` (`GalleryPlanLive, :publication`) and `/gallery/publications/:id/exercises/:ref` (`:publication_exercise`) to the `:frame` live session in `lib/fretmonk_web/router.ex`
- [X] T028 [US2] Add US2 strings to the three gettext files (source filter labels, "by", "Yours", community origin)
- [X] T029 [P] [US2] Add Playwright specs `e2e/tests/gallery-community-browse.spec.ts` (search, source filter in address, card summary and author, no email, own mark, SC-003 findability) and `e2e/tests/gallery-community-copy.spec.ts` (open, copy, "Not now", origin line), with helpers in `e2e/support/gallery.ts` and `e2e/support/plans.ts`

**Checkpoint**: US1 + US2 work together; publish as A, find and copy as B.

---

## Phase 5: User Story 3 - Content is safe and abuse is limited (Priority: P2)

**Goal**: Untrusted text renders literally; media addresses validated; at most 5 publications per rolling 24 h with a clear message.

**Independent Test**: Publish a plan with markup in the description and see it literal; hit the limit and see the refusal (quickstart 6, 7).

### Tests for User Story 3

- [X] T030 [P] [US3] Add to `test/fretmonk/publications_test.exs`: five successes then `{:rate_limited, {:hours, n}}`/`{:minutes, n}` rounding and plurals, refused attempts do not count, window counted on committed `plan_changes` rows, nothing written on refusal, duplicate request id of a successful publish is not rate-limited
- [X] T031 [P] [US3] Add XSS ExUnit assertions to `test/fretmonk_web/live/gallery_plan_live_test.exs` and `test/fretmonk_web/live/publish_plan_live_test.exs` (title, description, instructions, names, display name rendered escaped; media only as validated `https` links)

### Implementation for User Story 3

- [X] T032 [US3] Add the rate-limit step to `Publications.publish/4` in `lib/fretmonk/publications.ex` (`@publish_rate_max 5`, `@publish_rate_window_s 86_400`, counted on committed ledger rows, result `{:rate_limited, {:minutes, n} | {:hours, n}}`) per contracts/contexts.md §1 and research R-06; map the result to the `#publish-error` message with limit and wait in `lib/fretmonk_web/live/publish_plan_live.ex`
- [X] T033 [US3] Audit publication rendering paths in `lib/fretmonk_web/components/publish_components.ex`, `lib/fretmonk_web/components/gallery_components.ex` and `lib/fretmonk_web/live/gallery_plan_live.ex` for escaped HEEx interpolation only (no `raw/1`), links only to validated `https` targets (research R-14)
- [X] T034 [US3] Add rate-limit and invalid-media strings (with `ngettext` plurals) to the three gettext files
- [X] T035 [P] [US3] Add Playwright specs `e2e/tests/publish-xss.spec.ts` (script/markup literal in card, detail, preview; no dialog; SC-004) and `e2e/tests/publish-rate-limit.spec.ts` (sixth refused, message, nothing created)

**Checkpoint**: Safety and limits verified.

---

## Phase 6: User Story 4 - No empty publications; account deletion (Priority: P2)

**Goal**: Empty plans cannot be published, with explanation; account deletion erases publications atomically while others' copies remain.

**Independent Test**: Empty plan shows disabled action; delete account and confirm publication gone, copy intact (quickstart 8, 10).

### Tests for User Story 4

- [X] T036 [P] [US4] Extend `test/fretmonk/accounts_test.exs`: `delete_own_account/1` erases the user's publications in the same transaction (rolled back with it on failure), other users' publications untouched, copies by others keep content and recorded author name, deleted detail address yields `{:error, :not_found}`; add `Publications.erase_for_user!/1` case to `test/fretmonk/publications_test.exs`

### Implementation for User Story 4

- [X] T037 [US4] Complete the empty-plan state in `lib/fretmonk_web/components/plan_components.ex`: disabled `#plan-publish` with `aria-describedby="plan-publish-hint"` and hint `#plan-publish-hint`; ensure `/plan/:id/publish` refuses empty plans (redirect/notice) in `lib/fretmonk_web/live/publish_plan_live.ex`; add strings to the three gettext files
- [X] T038 [US4] Add `Publications.erase_for_user!/1` to `lib/fretmonk/publications.ex` and call it from `Accounts.delete_own_account/1` in `lib/fretmonk/accounts.ex` after locking the user row and before deleting it (contracts/contexts.md §5, research R-12)
- [X] T039 [P] [US4] Add Playwright specs `e2e/tests/publish-empty-plan.spec.ts` and `e2e/tests/gallery-community-account-delete.spec.ts` (publication absent from list/search/detail, copy remains), extending `e2e/tests/gallery-account-delete.spec.ts` helpers if shared

**Checkpoint**: All four stories independently functional.

---

## Phase 7: Polish & Cross-Cutting Concerns

- [X] T040 [P] Add Playwright journey `e2e/tests/publish-flow.spec.ts` (US1 end to end under 2 minutes, snapshot unchanged after edits, changed-since-preview refusal and refreshed preview, double submit one publication) and `e2e/tests/publish-a11y.spec.ts` (labels, `aria-describedby`, `role="alert"`/`status`); extend the signed-in route list in `e2e/tests/design-conformance-layout.spec.ts` with `/plan/:id/publish`, `/gallery/publications/:id` and `/gallery/publications/:id/exercises/:ref` (seeded plan and publication ids) so each is checked at 1440 (brand at 40, content box aligned to the 1360 page container, no horizontal overflow, 44-point targets) and at 320 (no horizontal overflow, 44-point targets), using `expectNoPageHScroll` (`e2e/support/layout.ts`) and `expectTargetsLargeEnough` (`e2e/support/targets.ts`) (Principle VIII)
- [X] T041 Register the new/changed routes in `e2e/support/screens.ts` and `e2e/support/conformance.ts` (`/plan/:id/publish`, `/gallery?source=community`, `/gallery/publications/:id`, `/gallery/publications/:id/exercises/:ref`; 1440 and 320, both themes) and extend `e2e/tests/gallery-conformance-audit.spec.ts`
- [X] T042 Update `docs/system-design/06-screens.md`: new "Publish plan" row (§2) and composition (§8), Gallery deviations (third "All" option, header button still not built), Published plan deviations ("by author" and "Yours" built, report not built), new routes on existing rows (plan.md "Screens touched"); write the status of the new "Publish plan" row, and of every existing row whose route list gains a new route, as "Not built to design" with this feature's tracking issue number — never "Conformant" or "Deviations recorded", which are set only after the 1440/320 comparison in "Pre-merge manual verification" below
- [X] T043 [P] Add only token-based CSS in `assets/css/` if a layout rule is needed for the chips, wells or segmented control (never `@apply`)
- [X] T044 Run `mix gettext.extract --merge` and verify PT and EN catalogs have no missing or fuzzy entries for the new keys
- [X] T045 Run `mix precommit` and fix all issues; then `cd e2e && npx playwright test publish- gallery-community- gallery-conformance-audit design-conformance`
- [X] T046 Remove dead code left by the `Plans.Ledger` extraction and confirm no `Repo` call on user text logs (`log: false`) across `lib/fretmonk/publications.ex` and `lib/fretmonk/gallery.ex`

### Pre-merge manual verification

(Manual only; not implementation tasks.)

- Compare `/gallery`, `/gallery/publications/:id` and `/plan/:id` at 1440 points with `gallery.png`, `published-plan.png`, `plan.png`, and check them at 320 points, in both themes; record the result in each route's row status in `docs/system-design/06-screens.md` §2.
- Compare the new "Publish plan" page (`/plan/:id/publish`) at 1440 and 320 points, in both themes, with its `docs/system-design/06-screens.md` §8 composition (derived from `Planos.dc.html` publish panel and `published-plan.png`); record the result in the "Publish plan" row status in `06-screens.md` §2.
- Compare `/gallery/publications/:id/exercises/:ref` at 1440 and 320 points, in both themes, with the existing `docs/system-design/06-screens.md` §8 composition ("Material of templates"); record the result in the Gallery exercise row status in `06-screens.md` §2.
- Walk through quickstart.md "Manual scenarios" 1–10 against the dev server (two users, two tabs for scenario 9) and record any deviation in the pull request description.

---

## Dependencies & Execution Order

- **Phase 1** → **Phase 2** (blocks all stories). Inside Phase 2: T003 and T004 first (T003 before any `"publish"`/`"copy"` ledger work); T005, T006, T007 parallel after T004; T008 after T005/T007; T009 after T008; T010 anytime.
- **US1 (Phase 3)**: after Phase 2. T014 before T016; T015 parallel with T014; T017 with T016; T018 after T014.
- **US2 (Phase 4)**: after Phase 2; needs publications to exist, so its tests seed via `Publications.publish/4` (T014) — start after US1's T014. T023 and T024 independent of each other; T026/T027 after T023–T025.
- **US3 (Phase 5)**: T032 depends on T014; T033 after US1/US2 components exist.
- **US4 (Phase 6)**: T037 after T018; T038 after T014; independent of US2/US3.
- **Polish**: after the desired stories are complete; T041 after T017/T027.

### Story completion order

US1 → US2 → (US3 ∥ US4) → Polish.

## Parallel Examples

- Phase 2: T005, T006, T007 (separate files) then T009 ∥ T010.
- US1: T011, T012, T013 (tests) ∥ T015.
- US2: T020, T021, T022 (tests) ∥ T025; T029 after T027.
- US3 and US4 can run concurrently on separate developers: T030–T035 ∥ T036–T039.

## Implementation Strategy

- **MVP**: Phases 1–3 (US1) — an owner can preview and publish a snapshot. Because the gallery is the point of publishing, ship US2 immediately after; the wave is not public until 006/003 and 006/004 merge (release gate, not a task here).
- **Incremental**: US1 → US2 → US3 (safety/limits; US3's limit must land before the gallery is public) → US4 → Polish.
- Run `mix precommit` at the end of each phase where code changed.
