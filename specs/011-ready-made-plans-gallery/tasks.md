---

description: "Task list for 011-ready-made-plans-gallery — Ready-made Plans Gallery"
---

# Tasks: Ready-made Plans Gallery

**Input**: Design documents from `/specs/011-ready-made-plans-gallery/`

**Prerequisites**: plan.md, spec.md, research.md (R-01 – R-18), data-model.md, contracts/ (`team-api.md`, `contexts.md`, `ui-gallery.md`), quickstart.md

**Tests**: Included. The constitution (Quality gates: automated tests) and plan.md require ExUnit and Playwright coverage of every acceptance scenario. Tests precede the implementation they cover. No client TypeScript changes, so no Vitest tasks.

**Organization**: Tasks are grouped by user story. Server code is in `lib/guitar_ritual/`, web code in `lib/guitar_ritual_web/`, tests in `test/` and `e2e/`.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependency on an incomplete task)
- **[Story]**: US1 – US5 (spec.md user stories)
- Constrained fields cite `data-model.md` and `Entity.field`; constraints are not restated unless a task narrows them. Team input rules are the table in data-model.md § 6.

---

## Phase 1: Setup

**Purpose**: Test scaffolding shared by every story. No new dependency (R-18).

- [X] T001 [P] Create `test/support/gallery_fixtures.ex`: a plan input builder (`plan_input/1` with overrides for key, level, topics, texts, blocks, per data-model.md § 6 shape) and `load_plans!/2` that applies plans (and templates) through `TeamContent.apply/2` with a granted team identity
- [X] T002 [P] Create `e2e/support/gallery.ts`: helpers to push plans through `PUT /team/content`, call `POST /__test__/team/starter-plans`, `POST /__test__/gallery/seed-many` and `DELETE /__test__/team/plans` (contracts/team-api.md "Test-only routes")

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Tables, schemas, vocabularies, input validation, the team operation and the shared web helpers. Every story needs these.

**⚠️ CRITICAL**: No user story work can begin until this phase is complete.

- [X] T003 Generate the migration with `mix ecto.gen.migration create_gallery_plans` and implement it in `priv/repo/migrations/<ts>_create_gallery_plans.exs` creating the four tables, checks, indexes and the append-only trigger per data-model.md § 1–4 (`ReadyPlan.team_key`, `ReadyPlan.level`, `ReadyPlan.topics`, `ReadyPlan.listed`, `ReadyPlan.title`, `ReadyPlan.title_key`, `ReadyPlan.description`, `ReadyPlan.search_text`, `ReadyPlan.search_document` generated via `execute/2`, `ReadyPlan.study_days`, `ReadyPlan.weekly_minutes`, `ReadyPlan.content_digest`, `ReadyPlan.published_at`; `ReadyPlanText.gallery_plan_id`, `ReadyPlanText.language`, `ReadyPlanText.title`, `ReadyPlanText.description`; `ReadyBlock.gallery_plan_id`, `ReadyBlock.exercise_id`, `ReadyBlock.day`, `ReadyBlock.position`, `ReadyBlock.duration_minutes`, `ReadyBlock.start_bpm`, `ReadyBlock.target_bpm`, `ReadyBlock.tools`; `PlanChange.team_identity_id`, `PlanChange.identity_label`, `PlanChange.action`, `PlanChange.plan_key`, `PlanChange.inserted_at`); no existing table altered
- [X] T004 [P] Create `lib/guitar_ritual/gallery/level.ex` and `lib/guitar_ritual/gallery/topic.ex` with `values/0`, `cast/1`, `label/1` (data-model.md § 8, contracts/contexts.md; Gettext keys `gallery.level.*`, `gallery.topic.*`)
- [X] T005 [P] Create the schemas `lib/guitar_ritual/gallery/ready_plan.ex`, `ready_plan_text.ex`, `ready_block.ex`, `plan_change.ex` mapping data-model.md § 1–4 (`ReadyPlan.team_key` immutable, `ReadyBlock.exercise_id` FK to template rows; no cast of programmatic fields)
- [X] T006 [P] Write `test/guitar_ritual/gallery/plan_input_test.exs`: one case per rule and error `code` of data-model.md § 6 (including every example the spec refuses: duration 7, tempo 241, tool "tuner", 31 blocks on a day, empty week, duplicate position, bad level/topic/language, missing title, overlong title/description), all problems reported together, messages never echo titles or descriptions
- [X] T007 Implement `lib/guitar_ritual/gallery/plan_input.ex` (`validate_batch/2`, error shape as `Templates.Input`) to make T006 pass; fields per data-model.md § 6 `PlanInput` table: `PlanInput.plans`, `PlanInput.key`, `PlanInput.level`, `PlanInput.topics`, `PlanInput.texts`, `PlanInput.texts.<lang>.title`, `PlanInput.texts.<lang>.description`, `PlanInput.blocks`, `PlanInput.blocks[i].template`, `PlanInput.blocks[i].day`, `PlanInput.blocks[i].position`, `PlanInput.blocks[i].duration_minutes`, `PlanInput.blocks[i].start_bpm`, `PlanInput.blocks[i].target_bpm`, `PlanInput.blocks[i].tools`
- [X] T008 [P] Write additions to `test/guitar_ritual/templates_test.exs` asserting `apply_batch/2` behavior is unchanged after the refactor and covering `Templates.apply_items/2` and `Templates.visible_keys/1`
- [X] T009 Refactor `lib/guitar_ritual/templates.ex`: extract public `apply_items/2` (runs inside the caller's transaction) and `visible_keys/1`, with `apply_batch/2` still owning its transaction and now calling `apply_items/2` (contracts/contexts.md "Templates (changed)"); keep the 009 suite green. Switching `apply_batch/2` to `TeamContent.apply_templates/2` happens in T011, once `TeamContent` exists
- [X] T010 [P] Write `test/guitar_ritual/team_content_test.exs`: all-or-nothing across sections (invalid plan + valid template writes nothing), templates applied first so a plan can reference a template of the same request, `loaded`/`updated`/`unchanged` per key, exactly one `load`/`update` record per change and none for unchanged, full replacement (languages not sent removed, `published_at` kept), plan without `pt` unlisted, topic/tool order not counted as a difference (R-06), user plans/blocks/exercises/active plan/practice rows identical before and after (FR-019)
- [X] T011 Implement `lib/guitar_ritual/gallery.ex` team side — `apply_items/2` (row locks by key, `FOR SHARE` on templates, display copy, `search_text`, totals, SHA-256 digest, records) and `list_changes/1` per contracts/contexts.md — and `lib/guitar_ritual/team_content.ex` (`apply/2`, `apply_templates/2`, one retry on first-load unique conflict, section-tagged errors); make `Templates.apply_batch/2` a wrapper over `TeamContent.apply_templates/2`; make T010 pass and keep T008 and the 009 suite green
- [X] T012 [P] Create `lib/guitar_ritual_web/duration.ex` with `format_minutes/1` ("Y min" / "X h" / "X h Y min") and a test `test/guitar_ritual_web/duration_test.exs`; add Gettext keys `plan.minutes`, `plan.hours`, `plan.hours_minutes` if absent
- [X] T013 [P] Write `test/guitar_ritual_web/controllers/team_content_controller_test.exs`: 200 shape (both lists always present), 422 shape with `section`/`key`/`index`/`field`/`code`, 401 matrix (no header, non-Bearer, unknown, revoked, expired, session cookie only), body > 1 MB rejected, `content_required`/`field_unknown`, `GET /team/plans/changes` (newest first, invalid key 422, unknown key empty), `cache-control: no-store`, and that `PUT /team/templates` still answers with its 009 shape
- [X] T014 Implement `lib/guitar_ritual_web/controllers/team_content_controller.ex` and `team_content_json.ex`; add `PUT /team/content` and `GET /team/plans/changes` (both `log: false`) to the `:team_api` pipeline in `lib/guitar_ritual_web/router.ex`; point `team_template_controller.ex` through `TeamContent` without changing its contract; make T013 pass
- [X] T015 [P] Write `priv/content/plans.json` (6 plans, 2 per level, topics covering at least technique, scales, rhythm, improvisation, music-theory, `pt` and `en` texts, only the five templates of `priv/content/templates.json`; R-15) and `test/guitar_ritual/gallery/starter_content_test.exs` (valid under `PlanInput`, ≥ 6 plans, ≥ 2 per level, ≥ 4 topics, both languages, loads through `TeamContent` and is `unchanged` on a second run)
- [X] T016 [P] Implement `lib/mix/tasks/content.push.ex` (Req client, `retry: false`, `FILE` default `priv/content/plans.json`, `--url`, output per contracts/team-api.md "Mix task", non-zero exit on non-200)
- [X] T017 Add test-only routes (`POST /__test__/team/starter-plans`, `POST /__test__/gallery/seed-many`, `DELETE /__test__/team/plans`) to `lib/guitar_ritual_web/controllers/test_support_controller.ex` and the router's `:test_routes` block; make the existing `DELETE /__test__/team/templates` delete gallery plans first; update `e2e/support/reset-templates.ts` to reset gallery plans before templates

**Checkpoint**: Team operation works end to end; starter content loads. User stories can begin.

---

## Phase 3: User Story 1 - Browse the team's plans (Priority: P1) 🎯 MVP

**Goal**: A signed-in user opens **Galeria** and sees the "from the team" list of cards, newest first, with a no-plans-yet state.

**Independent Test**: Load starter plans, sign in, open Gallery, verify the labeled area, card fields and order; signed out is redirected; with nothing loaded a distinct message shows.

### Tests for User Story 1

- [X] T018 [P] [US1] Write `test/guitar_ritual/gallery_test.exs` (first part): `list_plans/3` order (`published_at` DESC, `title_key`, `id`; updates do not change it), page size 20 and offset, `count_plans/2`, `any_plans?/1`, card read model (data-model.md § 7), unlisted plans (no `pt`) absent from list and count, plural-ready totals (`study_days`, `weekly_minutes` computed per FR-004)
- [X] T019 [P] [US1] Write `test/guitar_ritual_web/live/gallery_live_test.exs` (first part): signed out redirects to sign in with `return_to` and renders no plan content; `#gallery-heading`, `#gallery-team`, cards `#gallery_plans-<id>` with `[data-role=title|author|level|topics|totals]`, `#gallery-count`, `#gallery-show-more` only when more than 20, `#gallery-empty` when no plans, `#gallery-load-error` with `#gallery-retry` on query failure
- [X] T020 [P] [US1] Write `e2e/tests/gallery-browse.spec.ts`: load starter plans, sign in, open Galeria from the menu (`aria-current`), assert six cards newest first, card fields and "4 dias por semana · 80 min por semana" format on a known plan; signed-out redirect; empty state with `DELETE /__test__/team/plans`

### Implementation for User Story 1

- [X] T021 [US1] Implement `Gallery` reads in `lib/guitar_ritual/gallery.ex`: `parse_filters/1`, `list_plans/3`, `count_plans/2`, `any_plans?/1` (all take `%Scope{}`, `log: false`, partial listed-order index per R-10); search is added in US2 but `parse_filters/1` already returns `q`/`level`/`topic`; no user write function (FR-011)
- [X] T022 [P] [US1] Create `lib/guitar_ritual_web/components/gallery_components.ex` with `filters/1` (skeleton), `plan_card/1`, `empty_state/1`, `load_error/1` per contracts/ui-gallery.md § 2; plan text only via HEEx escaping with `data-user-data`
- [X] T023 [US1] Implement `lib/guitar_ritual_web/live/gallery_live.ex` (`:index`: streams cards 20 at a time, `show_more` at `at: -1`, count in a separate assign, `handle_params` from the address, query failure → `#gallery-load-error`; unknown events ignored) and add `live "/gallery"` in `live_session :frame` in `lib/guitar_ritual_web/router.ex`
- [X] T024 [US1] Add the `:gallery` destination to `lib/guitar_ritual_web/navigation.ex` after Exercises (`menu.gallery`, `page_title.gallery`, live views `GalleryLive`, `GalleryPlanLive`) and extend `test/guitar_ritual_web/navigation_test.exs`
- [X] T025 [US1] Add Gettext keys for the list screen (`menu.gallery`, `page_title.gallery`, `gallery.heading`, `gallery.team.heading`, `gallery.author.team`, `gallery.level.*`, `gallery.topic.*`, `gallery.count`, `gallery.card.*`, `gallery.show_more`, `gallery.empty.*`, `gallery.load_error`, `gallery.retry`) in `priv/gettext/default.pot`, `priv/gettext/pt_BR/LC_MESSAGES/default.po`, `priv/gettext/en/LC_MESSAGES/default.po`, and list them in `test/guitar_ritual_web/catalog_coverage_test.exs`
- [X] T026 [US1] Add gallery card/grid styles (single column at 320 px, grid from `sm`, long-title wrap and 2-line clamp, 44 px targets, hover lift disabled under `prefers-reduced-motion`) to `assets/css/app.css` keeping the existing `@import`/`@source` syntax

**Checkpoint**: US1 works independently (MVP: browse starter plans).

---

## Phase 4: User Story 2 - Search and filter (Priority: P1)

**Goal**: Search as typed (≤ 300 ms debounce), filter by level and topic, combined, kept in the address, with count, no-results and Clear filters; fast at 5,000 plans.

**Independent Test**: With plans of several levels and topics, filter "beginner", search "pentatonic", combine, and verify results, counts and the no-results message.

### Tests for User Story 2

- [X] T027 [P] [US2] Extend `test/guitar_ritual/gallery_test.exs`: search rule examples ("penta" matches "Pentatônica", "tonica" does not, any word order, every word must prefix-match, case/accent-insensitive, blank/whitespace equals no search, tsquery metacharacters in `q` are inert), `search_terms/1`, level filter, topic filter, all three combined, invalid level/topic → `nil`
- [X] T028 [P] [US2] Write `test/guitar_ritual/gallery/performance_test.exs`: 5,000 listed plans, every search/level/topic/combined query and the count under the 200 ms server budget (FR-021)
- [X] T029 [P] [US2] Extend `test/guitar_ritual_web/live/gallery_live_test.exs`: `#gallery-filters`, `#gallery-q`, `#gallery-level`, `#gallery-topic`; `filter` patches the address and resets the stream and count; `q`/`level`/`topic` restored from the address on mount; invalid level/topic fall back to All; `#gallery-no-results` with `#gallery-clear-filters` resets everything; `#gallery-empty` stays distinct from no-results; unknown events ignored
- [X] T030 [P] [US2] Write `e2e/tests/gallery-search.spec.ts` (type "penta" without Enter, "tonica" finds nothing, combine with level and topic, Clear filters, reload and browser Back keep results, count region updates) and `e2e/tests/gallery-performance.spec.ts` (seed 5,000 plans, each change visible within 2 s)

### Implementation for User Story 2

- [X] T031 [US2] Implement search in `lib/guitar_ritual/gallery.ex`: `search_terms/1` (normalize with `NameKey.normalize/1`, drop non-word characters, each word a `word:*` prefix term, one bound parameter, `'simple'` config) and apply `search_document`, `level` and `topics` filters in `list_plans/3` and `count_plans/2` (R-09, R-10)
- [X] T032 [US2] Complete `GalleryComponents.filters/1` in `lib/guitar_ritual_web/components/gallery_components.ex` (search input with `phx-debounce="300"`, level and topic selects with "All", polite `#gallery-count` live region, `#gallery-no-results` with `#gallery-clear-filters`) and add `filter`/`clear_filters` events with `push_patch` (empty values omitted) to `lib/guitar_ritual_web/live/gallery_live.ex`
- [X] T033 [US2] Add Gettext keys `gallery.search.label`, `gallery.search.placeholder`, `gallery.filter.level`, `gallery.filter.topic`, `gallery.filter.all`, `gallery.no_results.body`, `gallery.clear_filters` in `priv/gettext/` (pot, `pt_BR`, `en`) and the coverage test list

**Checkpoint**: US1 and US2 both work independently.

---

## Phase 5: User Story 3 - Read a plan in full, read-only (Priority: P1)

**Goal**: Open a plan to see the whole week Monday–Sunday with totals, open a block's exercise read-only, and get a clear "no longer available" state for dead addresses.

**Independent Test**: Open a plan, verify every day and block in order with totals, open an exercise ("Instructions only", no edit/save/customize), and verify stale addresses show the unavailable message.

### Tests for User Story 3

- [X] T034 [P] [US3] Extend `test/guitar_ritual/gallery_test.exs`: `get_plan/2` (blocks ordered by `(day, position)`, template name/category current, `pt` description) and `get_plan_exercise/3` read models (data-model.md § 7); `:not_found` for unknown key, invalid key format, unlisted plan, template not referenced by the plan; a renamed template shows its new name in the plan (R-05)
- [X] T035 [P] [US3] Write `test/guitar_ritual_web/live/gallery_plan_live_test.exs`: `#gallery-plan`, `#gallery-week`, `#gallery-day-1..7` with `-total` or `-rest`, `#gallery-block-<n>-<pos>` and `-open` links carrying the list query, `#gallery-plan-totals`, `#gallery-back`; exercise view `#gallery-exercise-*` with no `#template-customize`, no clip/player, no edit/save/delete/copy controls; `#gallery-unavailable` and `#gallery-unavailable-back` for every dead address; hand-built events ignored (FR-011)
- [X] T036 [P] [US3] Write `e2e/tests/gallery-plan.spec.ts`: open a plan from a filtered list, assert week order, rest days, per-day and weekly totals, open an exercise, "Voltar ao plano", Back to gallery restores search/filters, stale address shows the unavailable state, no editing controls anywhere

### Implementation for User Story 3

- [X] T037 [US3] Implement `Gallery.get_plan/2` and `Gallery.get_plan_exercise/3` in `lib/guitar_ritual/gallery.ex` (listed plans only; per-day and weekly totals via `Plans.totals/1`; contracts/contexts.md)
- [X] T038 [P] [US3] Add `week/1`, `exercise_view/1`, `unavailable/1` to `lib/guitar_ritual_web/components/gallery_components.ex` per contracts/ui-gallery.md § 3–5, using `GuitarRitualWeb.Duration.format_minutes/1`, escaped plain text with `data-user-data` and `white-space: pre-line` for descriptions and instructions
- [X] T039 [US3] Implement `lib/guitar_ritual_web/live/gallery_plan_live.ex` (`:show` and `:exercise`, address by team key and template key, list query carried for the back links, unknown events ignored) and add `live "/gallery/plans/:key"` and `live "/gallery/plans/:key/exercises/:template_key"` in `live_session :frame` in `lib/guitar_ritual_web/router.ex`
- [X] T040 [US3] Add Gettext keys `page_title.gallery_plan`, `gallery.back`, `gallery.plan.study_days`, `gallery.plan.week_total`, `gallery.exercise.back`, `gallery.unavailable.heading`, `gallery.unavailable.body`, `gallery.unavailable.back`, `gallery.card.open` in `priv/gettext/` (pot, `pt_BR`, `en`) and the coverage test list; add week/day styles to `assets/css/app.css`

**Checkpoint**: US1–US3 work independently.

---

## Phase 6: User Story 4 - First visit to an empty Plan screen leads here (Priority: P2)

**Goal**: A user with no plan sees two paths: "Pick a ready-made plan" (opens the gallery's team area) and "Create empty plan" (unchanged).

**Independent Test**: Sign in with no plans, open Plan, verify both paths, follow the first and land on `/gallery#gallery-team`.

### Tests for User Story 4

- [X] T041 [P] [US4] Extend `test/guitar_ritual_web/live/plan_live_test.exs`: `#plan-empty` shows `#plan-empty-gallery` (href `/gallery#gallery-team`) and `#create-plan` (same event and behavior); a user with a plan never sees the state; `#plan-empty-gallery` present even when the gallery has no plans
- [X] T042 [P] [US4] Write `e2e/tests/gallery-entry.spec.ts`: no-plan user sees both paths, follows the first to the gallery team area, returns and creates an empty plan as before

### Implementation for User Story 4

- [X] T043 [US4] Update `empty_state/1` in `lib/guitar_ritual_web/components/plan_components.ex`: add the `#plan-empty-gallery` primary link and keep `#create-plan` and its event untouched
- [X] T044 [US4] Add or change Gettext keys `plan.empty.pick_ready_made` and the values of `plan.empty.body` and `plan.create` ("Criar plano vazio") in `priv/gettext/` (pot, `pt_BR`, `en`) and the coverage test list; update existing tests/specs that match the old `plan.create` text

**Checkpoint**: US4 works; only the plan empty state changed.

---

## Phase 7: User Story 5 - The team loads and updates plans outside the screens (Priority: P2)

**Goal**: Team loads/updates through the audited operation; users see changes on their next view. The operation itself is built in Phase 2; this phase proves end-to-end behavior, visibility and docs.

**Independent Test**: Run the operation with valid, invalid, revoked and missing identities; verify gallery, records and untouched user data.

### Tests for User Story 5

- [X] T045 [P] [US5] Extend `test/guitar_ritual_web/live/gallery_live_test.exs`: a plan loaded after mount appears on the user's next gallery view, an updated plan shows new content, a plan that loses its `pt` text disappears from list, count, search and address (FR-013), no user plan data changed
- [X] T046 [P] [US5] Write `e2e/tests/gallery-team.spec.ts`: push plans through `PUT /team/content` with a granted identity, see them in the gallery; update one and see the change; invalid batch (duration 7) leaves the gallery unchanged; revoked and missing tokens get 401 and change nothing

### Implementation for User Story 5

- [X] T047 [US5] Write `docs/operations/` guidance (new section next to the existing templates push documentation) for `PUT /team/content`, `GET /team/plans/changes`, `mix content.push` and the release `curl` form (contracts/team-api.md)

**Checkpoint**: All five stories work independently.

---

## Phase 8: Polish & Cross-Cutting Concerns

- [X] T048 [P] Write `test/guitar_ritual_web/gallery_logging_test.exs` (CaptureLog): browsing, searching (`q` filtered), viewing plans/exercises and `PUT /team/content` never log plan or template text (FR-020, R-16)
- [X] T049 [P] Write `e2e/tests/gallery-a11y.spec.ts`: axe on list, plan, exercise, unavailable and the Plan empty state; keyboard-only flow with visible focus; widths 320 and 1920; reduced motion; 44 px targets (FR-024)
- [X] T050 Add the `gallery` project after `templates` in `e2e/playwright.config.ts` and run it against the `MIX_ENV=e2e` build; confirm existing specs pass unchanged
- [X] T051 Confirm the Gettext catalog coverage test passes for every key in contracts/ui-gallery.md § 7 in PT and EN (`mix gettext.extract --check-up-to-date`), filling any gap in `priv/gettext/`
- [X] T052 Walk `quickstart.md` § 2 (`mix content.push` twice, records, refusals) against the dev server and fix any discrepancy found
- [X] T053 Run `scripts/check.sh` (format, warnings-as-errors, gettext, ExUnit, tsc, Vitest, Playwright) and `mix precommit`; fix all findings

---

## Dependencies & Execution Order

- **Phase 1** → **Phase 2** (blocks all stories) → stories → **Phase 8**.
- Inside Phase 2: T003 → T005 → T007/T011; T004 before T007; T006 before T007; T008 before T009; T010 before T011; T009 before T011; T011 before T014, T015, T016, T017; T013 before T014.
- **US1 (P1)** needs Phase 2 only. **US2** extends the same `gallery.ex`, `gallery_live.ex`, `gallery_components.ex` and `gallery_live_test.exs`, so it follows US1. **US3** needs US1's context and components files and the router; run after US2 to avoid edit conflicts in `gallery.ex`. **US4** is independent of US2/US3 (only `plan_components.ex`) and needs only the `/gallery` route from T023. **US5** is verification plus docs once Phase 2 and US1 exist.
- Files shared across stories (`gallery.ex`, `gallery_live.ex`, `gallery_components.ex`, `router.ex`, `app.css`, the three Gettext catalogs, `catalog_coverage_test.exs`) are edited sequentially in story order.

### Parallel Opportunities

- Phase 1: T001 ‖ T002.
- Phase 2: T004 ‖ T005 ‖ T006 ‖ T008 ‖ T010 ‖ T012 ‖ T013 ‖ T015 ‖ T016 (after their listed predecessors).
- Per story: all test tasks marked [P] together, e.g. US1: T018 ‖ T019 ‖ T020; US3: T034 ‖ T035 ‖ T036; US4 can run alongside US2/US3 by a second developer.

## Implementation Strategy

### MVP First (User Story 1)

1. Phase 1 and Phase 2 (team operation and starter content included).
2. Phase 3 (US1): browse the starter plans.
3. **STOP and VALIDATE**: quickstart § 2–3 first half.

### Incremental Delivery

1. Add US2 (search, filters, performance) → validate.
2. Add US3 (plan and exercise views) → validate.
3. Add US4 (empty Plan paths) and US5 (end-to-end team proof, docs) → validate.
4. Phase 8: logging, a11y, e2e project, full check.

### Pre-merge manual verification

- Visual and legibility check of the gallery list, plan view, exercise view and unavailable state on a phone and a desktop browser (operator, not a task checkbox; constitution v1.3.0). Record the result, with device/browser and any issue found, as a comment on the feature's pull request.
