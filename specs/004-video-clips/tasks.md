---

description: "Task list for 004-video-clips"
---

# Tasks: Video Clips in the Exercise

**Input**: Design documents from `/specs/004-video-clips/`

**Prerequisites**: plan.md, spec.md, research.md (R-01 … R-16), data-model.md, contracts/ (exercises-context, youtube-lookup, http-routes, ui-clips, observability), quickstart.md

**Tests**: Included. The plan's traceability table and quickstart § 2–4 require ExUnit, Vitest and Playwright checks for every FR/scenario (constitution Principle VII).

**Organization**: Tasks are grouped by user story. US1 and US2 are both P1 and share the add-clip form; US1 is the MVP, US2 hardens it.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies on incomplete tasks)
- **[Story]**: US1…US5 (spec.md user stories)
- Field constraints are cited as `data-model.md` + `Entity.field`; do not restate them in code comments beyond what the citation resolves to.

## Path Conventions

Single Phoenix project at the repository root (plan.md "Structure Decision"): `lib/guitar_ritual/`, `lib/guitar_ritual_web/`, `assets/js/`, `assets/test/`, `test/`, `e2e/tests/`, `priv/`.

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: Configuration and scaffolding shared by every story. No new dependencies (R-15).

- [X] T001 [P] Add `:youtube` defaults (`oembed_url`, `thumbnail_base`, `lookup_timeout: 3000`, `req_options: []`) and extend `filter_parameters` with `clip`, `clips`, `url` in `config/config.exs` (contracts/youtube-lookup.md "Configuration", contracts/observability.md, R-14)
- [X] T002 [P] Configure `:youtube` for tests in `config/test.exs`: `req_options: [plug: {Req.Test, GuitarRitual.YouTube}]`, `lookup_timeout: 200` (R-11)
- [X] T003 [P] Configure `:youtube` for e2e in `config/e2e.exs`: `oembed_url` → `/__test__/youtube/oembed` on the e2e endpoint, `thumbnail_base` → `/__test__/youtube/thumb` (R-11)
- [X] T004 Generate the migration with `mix ecto.gen.migration create_video_clips` (file under `priv/repo/migrations/`); body written in T007

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Storage, schema, pure helpers and the platform client that every story uses.

**⚠️ CRITICAL**: No user story work can begin until this phase is complete.

- [X] T005 [P] Implement `GuitarRitual.Exercises.ClipTime` in `lib/guitar_ritual/exercises/clip_time.ex`: `parse/1` → `{:ok, seconds} | {:error, :format | :too_long}` using `~r/\A(\d+):([0-5]\d)\z/` on trimmed input, reject long digit strings as `:too_long` without converting; `format/1` → `"m:ss"` unbounded minutes; helper for interval (`start–end`, U+2013) and duration (R-08; limit 43 200 s per `data-model.md` `VideoClip.end_seconds`)
- [X] T006 [P] Implement `GuitarRitual.Exercises.YouTubeLink` in `lib/guitar_ritual/exercises/youtube_link.ex`: `video_id/1` → `{:ok, id} | {:error, :required | :not_recognized}` per R-04 (trim, default `https://` scheme, `URI.parse`, scheme/userinfo/port/host allow-list, path shapes watch/youtu.be/embed/shorts/live, id format from `data-model.md` `VideoClip.video_id`), and `watch_url/1`
- [X] T007 Write the `create_video_clips` migration in `priv/repo/migrations/<timestamp>_create_video_clips.exs`: table columns, `exercise_id` FK `ON DELETE CASCADE`, deferrable unique index `video_clips_exercise_position_index`, and the five `CHECK`s `video_clips_position_range`, `video_clips_video_id_format`, `video_clips_start_range`, `video_clips_end_range`, `video_clips_name_length`, exactly as defined in `data-model.md` § 1 (`VideoClip.exercise_id` — not null, FK `ON DELETE CASCADE`, never cast from params; `VideoClip.position`, `VideoClip.video_id`, `VideoClip.start_seconds`, `VideoClip.end_seconds`, `VideoClip.name`, `VideoClip.loop`); depends on T004
- [X] T008 Implement schema `GuitarRitual.Exercises.VideoClip` in `lib/guitar_ritual/exercises/video_clip.ex` with `changeset/3` (`clip, attrs, position`): cast only `video_id`, `start_seconds`, `end_seconds`, `name`, `loop`; trim name; `put_change(:position, position)`; validations and `check_constraint/3` mappings to the `clip.error.*` keys per `data-model.md` `VideoClip.video_id`, `VideoClip.start_seconds`, `VideoClip.end_seconds`, `VideoClip.name`, `VideoClip.position` (out-of-range → `clip.error.limit`); depends on T005, T007
- [X] T009 Extend `lib/guitar_ritual/exercises/exercise.ex`: `has_many :clips, VideoClip, preload_order: [asc: :position], on_replace: :delete`; virtual `clip_count`; in `changeset/2` apply `cast_assoc(:clips, with: &VideoClip.changeset/3, sort_param: nil)` only when attrs carry `clips`, then `validate_length(:clips, max: 20, message: "clip.error.limit")` (`data-model.md` § 2 `Exercise.clips`, R-03); depends on T008
- [X] T010 Update `lib/guitar_ritual/exercises.ex`: preload `:clips` in `get_exercise/2` and after create/update, accept `clips` in `create_exercise/2` / `update_exercise/4` (replace-all in the existing transaction, absent key = untouched; `log: false` on repo calls touching clips), add `clip_count` via correlated `count(*)` subquery `select_merge` in `list_exercises/2`, add pure `next_default_clip_name/2` (`data-model.md` § 3 "Default name", contracts/exercises-context.md); depends on T009
- [X] T011 [P] Implement `GuitarRitual.YouTube` in `lib/guitar_ritual/youtube.ex`: `video_info/1` (Req, `retry: false`, config timeouts, `Task.async`/`yield`/`shutdown` hard ceiling, status mapping 200→available with title truncated to 200 codepoints, 400/401/403/404→unavailable, else unknown; invalid id → `:unknown` without request), `thumbnail_url/1`, `:debug` logs with `event: "youtube.lookup"` and outcome only (contracts/youtube-lookup.md, R-10, R-14); depends on T001
- [X] T012 [P] Add the test-only fake oEmbed and thumbnail actions to `lib/guitar_ritual_web/controllers/test_support_controller.ex` and routes `GET /__test__/youtube/oembed` and `GET /__test__/youtube/thumb/:id/mqdefault.jpg` in `lib/guitar_ritual_web/router.ex` inside the existing `:test_routes` guard; ids `unavail0001`→401, `missing0001`→404, `brokenx0001`→500, `slowvid0001`→wait 5 s then 200, other valid id→200 `{"title":"Test video <id>"}`, invalid→400; thumbnail → 1×1 PNG (contracts/http-routes.md, R-11)
- [X] T013 [P] Add clip attrs helpers to `test/support/exercises_fixtures.ex` (build `clips` params for 0..n clips, string keys, deterministic video ids)
- [X] T014 Add all clip Gettext keys (default domain list and `errors` domain list from contracts/ui-clips.md § 4, incl. `clip.default_name` "Clip %{n}"/"Trecho %{n}" and plural `exercise.material.videos.one/.other`) to `priv/gettext/default.pot`, `priv/gettext/errors.pot`, `priv/gettext/pt_BR/LC_MESSAGES/default.po`, `priv/gettext/pt_BR/LC_MESSAGES/errors.po` (confirm real paths in the repo); run `mix gettext.extract --merge`

**Checkpoint**: Foundation ready; schema, helpers, lookup client, catalog and fixtures exist.

---

## Phase 3: User Story 1 - Add a clip to an exercise (Priority: P1) 🎯 MVP

**Goal**: Add a clip (link, start, end, optional name) in the editor, see it listed with thumbnail/interval/duration, and persist it with Save.

**Independent Test**: Open an exercise, paste a valid link, start 2:15, end 3:00, add → row "Clip 1", "2:15–3:00", "0:45"; save, reopen, still there.

### Tests for User Story 1

- [X] T015 [P] [US1] `YouTubeLink` accept/refuse tables (all forms of FR-002 and the counter-examples of `data-model.md` § 3 validation examples) in `test/guitar_ritual/exercises/youtube_link_test.exs`
- [X] T016 [P] [US1] `ClipTime` grammar table, 720:00 / 720:01 boundary, huge digit strings, `format/1` in `test/guitar_ritual/exercises/clip_time_test.exs`
- [X] T017 [P] [US1] Context tests in `test/guitar_ritual/exercises_test.exs`: create/update with clips keeps order and fields, same video twice + another video, replace-all on update, absent `clips` key leaves list, 21 clips refused, DB position check, cascade delete on exercise delete, only column list per FR-011 (no url column), `next_default_clip_name/2` table (EN and pt-BR), `FaultInjection` all-or-nothing
- [X] T018 [P] [US1] `YouTube.video_info/1` mapping tests with `Req.Test` (200 with/without title, 400/401/403/404, 429/500, timeout over `lookup_timeout`, transport error, malformed body, invalid id no request) in `test/guitar_ritual/youtube_test.exs`
- [X] T019 [P] [US1] LiveViewTest add-flow in `test/guitar_ritual_web/live/exercise_editor_live_test.exs`: `#clip-form` submit appends row `.clip-row` with name "Clip 1", "0:00–1:00", form cleared, `clip:focus` pushed to `clip_url`, `#clip-status` "Clip added", exercise not saved by add, new unsaved exercise accepts clips and stores them on first Save, save + reopen restores clips, async lookup updates `data-status`

### Implementation for User Story 1

- [X] T020 [US1] Implement `GuitarRitual.Exercises.ClipInput` in `lib/guitar_ritual/exercises/clip_input.ex` (schemaless changeset `changeset/1`, `apply/1`): minimal valid path for `url`, `start`, `end`, `name` per `data-model.md` `ClipInput.url`, `ClipInput.start`, `ClipInput.end`, `ClipInput.name`; `name` `""` → `nil`; full error set is completed in US2 (T028); depends on T005, T006
- [X] T021 [P] [US1] Add `clip_row` and `clip_fields` function components in `lib/guitar_ritual_web/components/exercise_components.ex` per contracts/ui-clips.md § 1: ordered list `#clip-list`, row ids, hidden inputs `exercise[clips][i][key|video_id|start_seconds|end_seconds|name]`, thumbnail `<img alt="" loading="lazy" referrerpolicy="no-referrer">` or placeholder span, name, title, interval/duration text with sr-only labels, `#clips-empty`, `#clip-fields` inputs with `form="clip-form"`, `#add-clip`, `#clip-alert`, `#clip-status`, `<template id="clip-offline-message">`; all text via Gettext; thumbnail via `YouTube.thumbnail_url/1` only when available
- [X] T022 [P] [US1] Clip section CSS in `assets/css/app.css` (clip rows stacking below 480 px, fixed 16:9 thumb box and placeholder, 44 px targets, visible focus, forced-colors-safe) without `@apply`
- [X] T023 [US1] Wire the editor in `lib/guitar_ritual_web/live/exercise_editor_live.ex`: `@clips` draft (items `key`, `video_id`, `start_seconds`, `end_seconds`, `name`, `loop`, `status`, `title`) loaded from the stored exercise on mount, `@clip_form`, `@clip_attempted?`, `@clip_announcement`; render the Videos section inside `#exercise-form` and the empty `#clip-form` (`phx-change="validate_clip"`, `phx-submit="add_clip"`, `novalidate`) after it; `add_clip` (validate with `ClipInput`, default name via `next_default_clip_name/2` with `gettext("clip.default_name", n: n)`, append `status: :pending`, reset form with new id suffix, announce, push `clip:focus`); `start_async({:lookup, video_id})` per distinct id on mount/add and `handle_async` updating all matching clips (`{:exit, _}` → `:unknown`, dropped if id gone); include clips in `save`, `overwrite`, `save_as_new` via `last_params`, normalising missing `clips` to `%{}`; `reload` replaces `@clips` and restarts lookups (contracts/http-routes.md); depends on T010, T011, T020, T021
- [X] T024 [P] [US1] Create `assets/js/video_clips.ts` with `clip:focus` handler (focus element by id on next animation frame) and register it for the editor hook in `assets/js/app.ts`
- [X] T025 [P] [US1] Vitest for `clip:focus` in `assets/test/video_clips.test.ts`
- [X] T026 [US1] Extend `ExerciseEditor` in `assets/js/exercise_editor.ts` so the baseline/dirty values include the clip tuple list `[video_id, start, end, name, loop]` serialised from `.clip-row` inputs (R-05), and cover it in `assets/test/exercise_editor.test.ts` (add makes dirty; clip-form text alone does not)
- [X] T027 [P] [US1] Playwright helpers in `e2e/support/clips.ts` and spec `e2e/tests/clips-add.spec.ts`: each link form, default names, typed name, same video twice, form cleared, Enter in the link field adds and does **not** save, save + reload restores everything (SC-006), add visible under 1 s (SC-004)

**Checkpoint**: US1 works end to end and is independently testable (MVP).

---

## Phase 4: User Story 2 - Clear, specific errors for invalid input (Priority: P1)

**Goal**: Every invalid input shows its own message next to the field; nothing is added; typed values kept; focus on first invalid.

**Independent Test**: Submit (a) non-YouTube link, (b) start `2:7x`, (c) start 1:30/end 1:00 → each message next to its field, list unchanged.

### Tests for User Story 2

- [X] T028 [P] [US2] `ClipInput` tests in `test/guitar_ritual/exercises/clip_input_test.exs`: every row of `data-model.md` § 3 validation examples, all errors at once, end-after-start only when both times valid, name 100/101 codepoints, whitespace-only name → default
- [X] T029 [P] [US2] LiveViewTest refusals in `test/guitar_ritual_web/live/exercise_editor_live_test.exs`: three `.field-error`s (`#clip_url_error`, `#clip_start_error`, `#clip_end_error`), list unchanged, typed values kept, `clip:focus_invalid` pushed, `#exercise-status` empty, errors only after an attempt
- [X] T030 [P] [US2] Playwright `e2e/tests/clips-errors.spec.ts`: each message beside its field, several at once, values kept, focus on first invalid field
- [X] T031 [P] [US2] Vitest for `clip:focus_invalid` (first `[aria-invalid="true"]` inside `#clip-fields`) in `assets/test/video_clips.test.ts`

### Implementation for User Story 2

- [X] T032 [US2] Complete `lib/guitar_ritual/exercises/clip_input.ex`: independent validation of `ClipInput.url` (required / not recognized), `ClipInput.start` (empty → 0; format / too long), `ClipInput.end` (required / format / too long), `ClipInput.name` (> 100 codepoints after trim), cross-field `clip.error.end_after_start` on `end`, per `data-model.md` § 3; error messages use the `errors` domain keys
- [X] T033 [US2] In `lib/guitar_ritual_web/live/exercise_editor_live.ex` implement `validate_clip` (keep values, show errors only after an attempt) and the refused-add path (`@clip_attempted?`, errors, push `clip:focus_invalid`); render per-field `<p id="clip_<field>_error" class="field-error">` with `aria-invalid` + `aria-describedby` in `exercise_components.ex` (as 003 `text_field`)
- [X] T034 [US2] Add `clip:focus_invalid` handling to `assets/js/video_clips.ts`

**Checkpoint**: US1 + US2 both work independently.

---

## Phase 5: User Story 3 - Loop option and remove (Priority: P2)

**Goal**: Per-clip "Loop clip" toggle and removal, both unsaved changes persisted on Save.

**Independent Test**: Two clips, toggle loop on the first, save, reopen (still on, second off); remove first → only second remains.

### Tests for User Story 3

- [X] T035 [P] [US3] LiveViewTest in `test/guitar_ritual_web/live/exercise_editor_live_test.exs`: new clip loop off, toggle via `validate` syncs `loop` by `key` without adding/dropping, save + reload keeps it, `remove_clip` keeps order, unknown key no-op, `#clip-status` "Clip removed: NAME", pushed `clip:focus` next/previous/`clip_url`, default name not reusing a shown number after removal, 20-clip behaviour (`#add-clip[disabled]`, `#clip-limit`, forged `add_clip` refused, removing re-enables)
- [X] T036 [P] [US3] Playwright `e2e/tests/clips-loop-remove.spec.ts`: loop default off, persisted toggle, remove keeps order, focus after remove, number not reused while shown, 20-clip limit message
- [X] T037 [P] [US3] Vitest in `assets/test/exercise_editor.test.ts`: toggle and remove make the editor dirty, toggling back makes it clean

### Implementation for User Story 3

- [X] T038 [US3] In `lib/guitar_ritual_web/live/exercise_editor_live.ex`: sync `loop` flags by `key` inside `validate`; implement `remove_clip` (drop, announce with name, push `clip:focus` to next remove button / previous / `clip_url`); refuse `add_clip` at 20 clips with `clip.limit_reached` (FR-020)
- [X] T039 [US3] In `lib/guitar_ritual_web/components/exercise_components.ex`: "Loop clip" native checkbox `#clip-loop-KEY` with hidden `false` companion and `aria-describedby` naming the clip, Remove button `#clip-remove-KEY` with `aria-label` from `clip.remove_named`, `#clip-limit` note and `disabled` `#add-clip` at 20 (contracts/ui-clips.md § 1); switch styling in `assets/css/app.css`

**Checkpoint**: US1–US3 independently functional.

---

## Phase 6: User Story 4 - Unavailable videos stay in the list (Priority: P2)

**Goal**: Clips with private/removed/embed-blocked videos are accepted and marked; platform failures degrade to "unknown" within 3 s without blocking.

**Independent Test**: Add `unavail0001` → "Unavailable" mark, Open on YouTube, Remove; add `slowvid0001` → added at once, unknown within 3 s.

### Tests for User Story 4

- [X] T040 [P] [US4] LiveViewTest in `test/guitar_ritual_web/live/exercise_editor_live_test.exs`: 401/404 stub → row `data-status="unavailable"` with `.clip-unavailable`, `#clip-open-KEY` `href` equals `YouTubeLink.watch_url/1`, `target="_blank"`; slow stub (> `lookup_timeout`) → `data-status="unknown"` and no unavailable mark, add returned first; mount with stored clips triggers lookups; one lookup per distinct id; XSS-shaped clip name and oEmbed title render as text (FR-018)
- [X] T041 [P] [US4] Playwright `e2e/tests/clips-availability.spec.ts` with ids `unavail0001`, `missing0001`, `slowvid0001`, `brokenx0001`: immediate add, mark + open (new tab, editor intact) + remove, slow → unknown within 3 s
- [X] T042 [P] [US4] Extend `test/guitar_ritual/production_build_test.exs`: `/__test__/youtube/*` routes absent from the prod router

### Implementation for User Story 4

- [X] T043 [US4] In `lib/guitar_ritual_web/components/exercise_components.ex` render status-specific parts: `data-status`, title text only when available, `.clip-unavailable` badge (icon + text), `#clip-open-KEY` link (`rel="noopener noreferrer"`, `clip.new_tab_hint` sr-only, href only from `YouTubeLink.watch_url/1`) for unavailable only; placeholder for pending/unknown; styles in `assets/css/app.css`
- [X] T044 [US4] Add `recover` event and `phx-auto-recover="recover"` on `#exercise-form` in `lib/guitar_ritual_web/live/exercise_editor_live.ex`: rebuild fields and `@clips` from recovered params (missing `clips` → `[]`), restart lookups (R-05)
- [X] T045 [US4] Offline add interception for `#clip-form` in `assets/js/exercise_editor.ts` showing `#clip-offline-message` in `#clip-alert`, typed values kept (R-16); Vitest case in `assets/test/exercise_editor.test.ts`

**Checkpoint**: US1–US4 independently functional.

---

## Phase 7: User Story 5 - Video count in summary and library (Priority: P3)

**Goal**: "N videos" replaces "Instructions only" in the editor summary (live) and library list.

**Independent Test**: Exercise with 2 clips shows "2 videos" in library and summary; with none "Instructions only"; summary updates on add/remove before save.

### Tests for User Story 5

- [X] T046 [P] [US5] LiveViewTest in `test/guitar_ritual_web/live/exercises_live_test.exs`: "Instructions only" / "1 video" / "3 videos" in `.exercise-material`, two clips from one video count twice, pt-BR plural
- [X] T047 [P] [US5] Vitest in `assets/test/exercise_editor.test.ts`: `#summary-material` text from `data-material-counts` updates on mount and `updated()`
- [X] T048 [P] [US5] Playwright `e2e/tests/clips-summary.spec.ts`: summary updates on add/remove before save, library counts, PT and EN

### Implementation for User Story 5

- [X] T049 [US5] `lib/guitar_ritual_web/live/exercises_live.ex`: render material text via `ngettext("exercise.material.videos.one", "exercise.material.videos.other", clip_count)` when `clip_count > 0` else `exercise.material.instructions_only` (no availability lookup)
- [X] T050 [US5] Add `data-material-counts` JSON map `"0".."20"` of pre-pluralised strings to `summary_panel` in `lib/guitar_ritual_web/components/exercise_components.ex`, and make `assets/js/exercise_editor.ts` write `#summary-material` from the `.clip-row` count on mount and every `updated()` (R-12)

**Checkpoint**: All five stories independently functional.

---

## Phase 8: Polish & Cross-Cutting Concerns

- [X] T051 [P] Logging sentinel test in `test/guitar_ritual_web/exercises_logging_test.exs`: clip name `SENTINEL-CLIP-NAME` and id `SENTINELx01` through add, toggle, remove, save, stale overwrite, failed save and lookup timeout → no log line (all levels) contains either (FR-019, contracts/observability.md)
- [X] T052 [P] Ownership matrix in `test/guitar_ritual/exercises_test.exs` and `test/guitar_ritual_web/live/exercise_editor_live_test.exs`: foreign exercise open/update with clips → not found; clip ids/`exercise_id`/`position` in params ignored (FR-015, SC-009)
- [X] T053 [P] Stale-version tests: second editor saves a clip-only change → first editor's save opens `#stale-exercise-dialog`; Overwrite replaces stored clip list (FR-010); in `test/guitar_ritual_web/live/exercise_editor_live_test.exs`
- [X] T054 [P] Extend `test/guitar_ritual_web/catalog_coverage_test.exs` to the clip section (every key in EN and pt-BR) and run `mix gettext.extract --check-up-to-date`
- [X] T055 [P] Playwright `e2e/tests/clips-leave.spec.ts`: add/remove/toggle triggers leave dialog, typing in clip fields alone does not, other-tab stale + Overwrite, offline add shows `#clip-alert` and keeps typing
- [X] T056 [P] Playwright `e2e/tests/clips-a11y.spec.ts` per contracts/ui-clips.md § 5: axe at 320/1920 px for 0 clips, mixed states, errors shown, 20-clip limit, library counts; keyboard-only walk; 44 px targets; forced-colors "Unavailable"
- [X] T057 [P] Document outbound HTTPS to `www.youtube.com` and thumbnails from `i.ytimg.com` in `docs/operations/production-config.md`
- [X] T058 Run `scripts/check.sh` and `mix precommit`; fix all findings (quickstart § 1)
- [X] T059 Run quickstart.md § 6 database checks (`\d video_clips`, 21st clip and `end <= start` inserts fail) and the § 5 manual smoke where network allows

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (1)**: none. **Foundational (2)**: after Setup; blocks all stories.
- **US1 (3)** after Phase 2. **US2 (4)** extends T020/T023 files from US1, so start after US1 implementation. **US3 (5)** and **US4 (6)** after US1 (they edit the same LiveView and components). **US5 (7)** after Phase 2; editor summary part touches `exercise_components.ex`/`exercise_editor.ts`, so sequence after US1.
- **Polish (8)** after the desired stories.

### Within Phase 2

T005, T006, T011, T012, T013 parallel; T007 → T008 → T009 → T010; T014 any time after T001.

### Parallel Opportunities

- Setup T001–T003 together.
- Foundational helpers T005/T006/T011/T012/T013.
- US1 tests T015–T019 together; T021, T022, T024, T025, T027 in parallel; T023 last.
- Tests of each story are mutually parallel (different files or independent additions).
- Same-file tasks (`exercise_editor_live.ex`, `exercise_components.ex`, `exercise_editor.ts`, `exercise_editor_live_test.exs`) must be serialized across stories.

## Parallel Example: User Story 1

```text
Task: "YouTubeLink tables in test/guitar_ritual/exercises/youtube_link_test.exs"
Task: "ClipTime tests in test/guitar_ritual/exercises/clip_time_test.exs"
Task: "YouTube.video_info/1 mapping tests in test/guitar_ritual/youtube_test.exs"
Task: "clip components in lib/guitar_ritual_web/components/exercise_components.ex"
Task: "clip focus handler in assets/js/video_clips.ts"
```

## Implementation Strategy

### MVP First (US1)

1. Phase 1 Setup → Phase 2 Foundational → Phase 3 US1.
2. **Stop and validate**: add a clip, save, reopen (quickstart §§ 2–4 for US1).

### Incremental Delivery

US2 (errors; also P1, ship together with US1 if possible) → US3 (loop/remove, limit) → US4 (availability, recovery, offline) → US5 (counts) → Polish. Each story adds value without breaking the previous.

## Notes

- Replace-all save via `cast_assoc` without clip ids (R-03); never accept a clip id from the client.
- Plain `@clips` list assign instead of a stream is intentional (plan Complexity Tracking).
- Commit after each task or logical group; run `mix precommit` before handover.
