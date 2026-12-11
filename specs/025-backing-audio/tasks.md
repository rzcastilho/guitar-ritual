---

description: "Task list for 025-backing-audio"
---

# Tasks: Backing Audio by Link

**Input**: Design documents from `/specs/025-backing-audio/`

**Prerequisites**: plan.md, spec.md, research.md (R-01 … R-12), data-model.md, contracts/ (exercises-context, editor-form, practice-audio, ui-audio), quickstart.md

**Tests**: Included. The plan's traceability table and quickstart § 2–3 require ExUnit, Vitest and Playwright checks for every FR/scenario (constitution Principle VII). Real-host timing, real refusals, picture comparison and the screen-reader pass are listed under Pre-merge manual verification at the end of this file (quickstart § 4), not tasks.

**Organization**: Tasks are grouped by user story. US1 and US2 are both P1 and share the add-audio form; US1 is the MVP, US2 hardens it. US4 (P1) is the session player and depends only on the foundation plus saved audio (US1 for adding through the UI; tests may seed rows directly).

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies on incomplete tasks)
- **[Story]**: US1…US5 (spec.md user stories)
- Field constraints are cited as `data-model.md` + `Entity.field`; do not restate them in code comments beyond what the citation resolves to.
- Follow the 004 video-clips implementation as the pattern for every mirrored piece (`video_clips` table, `Clip` schema, `ClipTime`, clip section in the editor, `clip_player/`).

## Path Conventions

Single Phoenix project at the repository root (plan.md "Structure Decision"): `lib/fretmonk/`, `lib/fretmonk_web/`, `assets/js/`, `assets/test/`, `test/`, `e2e/tests/`, `priv/`.

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: Configuration and scaffolding shared by every story. No new dependencies (plan "No new Hex or npm dependency").

- [X] T001 [P] Extend `config :phoenix, :filter_parameters` with `"audio_items"` and `"audio"` in `config/config.exs` (contracts/exercises-context.md § 5, R-10)
- [X] T002 Generate the migration with `mix ecto.gen.migration create_audio_items` (file under `priv/repo/migrations/`); body written in T004
- [X] T003 [P] Create empty module folder `assets/js/audio_player/` and e2e helper `e2e/support/audio.ts` serving a generated WAV plus `page.route("https://audio.fretmonk.test/**")` helpers for playable, HTML page, 404 and aborted hosts (R-11, quickstart § 3)

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Table, schema, link grammar, exercise association and shared fixtures that every story needs.

**⚠️ CRITICAL**: No user story work can begin until this phase is complete.

- [X] T004 Write the migration body in `priv/repo/migrations/<timestamp>_create_audio_items.exs`: table `audio_items` with every column, default, `CHECK` (named as in data-model.md), cascade FK and deferrable unique `audio_items_exercise_position_index` per data-model.md `audio_items.exercise_id`, `audio_items.position`, `audio_items.url`, `audio_items.start_seconds`, `audio_items.end_seconds`, `audio_items.name` and `audio_items.kind` (R-01)
- [X] T005 [P] Implement `Fretmonk.Exercises.AudioLink` (`validate/1`, `domain/1`) in `lib/fretmonk/exercises/audio_link.ex` using `URI.new/1`; grammar and acceptance table in research R-02 and contracts/exercises-context.md § 2; the link rules behind `AudioItem.url` are defined in data-model.md `audio_items.url`
- [X] T006 [P] Test `AudioLink` in `test/fretmonk/exercises/audio_link_test.exs`: one case per row of the acceptance table and the three `domain/1` examples
- [X] T007 Implement `Fretmonk.Exercises.AudioItem` schema and `changeset/3` in `lib/fretmonk/exercises/audio_item.ex` implementing data-model.md `AudioItem.url`, `AudioItem.start_seconds`, `AudioItem.end_seconds`, `AudioItem.name`, `AudioItem.kind` and `AudioItem.position`, with `check_constraint` mapping for every named constraint (data-model § 2; depends on T004, T005)
- [X] T008 Update `lib/fretmonk/exercises/exercise.ex`: `has_many :audio_items` (preload order by position, `on_replace: :delete`), virtual `audio_count`, `put_audio_items/2` with `cast_assoc` and the max-20 `validate_length` (data-model § 3; depends on T007)
- [X] T009 Update `lib/fretmonk/exercises.ex`: `get_exercise/2`, `create_exercise/2` and the stale `latest` reload preload `[:clips, :audio_items]`; `update_exercise/4` passes `"audio_items"` through unchanged semantics (absent = untouched, present = replaced whole) (contracts/exercises-context.md § 1; depends on T008)
- [X] T010 [P] Add an audio-item attrs helper to `test/support/exercises_fixtures.ex` (url, start/end seconds, name, kind, position)
- [X] T011 [P] Test the schema and constraints in `test/fretmonk/migrations_test.exs`: direct inserts violating each constraint of data-model.md `audio_items.url`, `audio_items.start_seconds`, `audio_items.end_seconds`, `audio_items.kind`, `audio_items.name`, `audio_items.position` are refused, and deleting the exercise cascades

**Checkpoint**: `mix test` for T006/T011 passes; stories can start.

---

## Phase 3: User Story 1 - Add audio to an exercise by link (Priority: P1) 🎯 MVP

**Goal**: Add audio items (link, optional start/end/name) in the exercise editor, list them with name or domain, type, source and interval, and persist them with Save.

**Independent Test**: Open an exercise, enter `https://site.com/track.mp3` with start 0:30, add it: the list shows one item named "site.com", "Backing track", source `site.com`, "from 0:30"; Save and reopen: still there.

### Tests for User Story 1

- [X] T012 [P] [US1] Test `AudioInput` valid paths in `test/fretmonk/exercises/audio_input_test.exs`: empty start/end → `nil`, explicit `0:00` stored as 0, trimmed name, empty name → `nil`, `apply/1` result shape (data-model § 4)
- [X] T013 [P] [US1] Test save/reopen in `test/fretmonk/exercises_test.exs`: url, times, name, kind and order equal after reopen (SC-003); owner scoping — foreign exercise not found (FR-017, SC-007)
- [X] T014 [P] [US1] Test add flow in `test/fretmonk_web/live/exercise_editor_live_test.exs`: `#audio-form` submit appends a row (`#audio-row-{key}`, `#audio-name-{key}` shows domain, `#audio-interval-{key}` wording, kind "Backing track"), form cleared, `#audio-status` announces, Save then reopen shows the rows; a `<script>`-like name is rendered as text (FR-010)
- [X] T015 [P] [US1] Playwright `e2e/tests/audio-add.spec.ts`: scenario 1 of quickstart § 3 (add with start, with start+end+name, focus back on `#audio_url`, Save, reload)

### Implementation for User Story 1

- [X] T016 [P] [US1] Implement `Fretmonk.Exercises.AudioInput` (schemaless changeset + `apply/1`) in `lib/fretmonk/exercises/audio_input.ex`, reusing `ClipTime` for times and `AudioLink` for the link (R-03) implementing data-model.md `AudioInput.url`, `AudioInput.start`, `AudioInput.end` and `AudioInput.name` and the end-after-start order rule of data-model § 4
- [X] T017 [P] [US1] Add `audio.*` Gettext messages (errors, kinds, interval wording, headings, announcements, hint, empty text, limit note) to `priv/gettext/default.pot`, `priv/gettext/errors.pot`, `priv/gettext/en/LC_MESSAGES/*.po` and `priv/gettext/pt_BR/LC_MESSAGES/*.po` (editor-form.md § 4 for keys and EN text; Portuguese texts for all)
- [X] T018 [US1] Add `audio_section/1` and `audio_row/1` function components (list, form outside `#exercise-form`, hidden `exercise[audio_items][i][…]` inputs, labelled fields, hint) with the ids of editor-form.md § 1 in `lib/fretmonk_web/components/exercise_components.ex`; interval and domain text via `AudioLink.domain/1` (depends on T016, T017)
- [X] T019 [US1] Wire the Audio section into `lib/fretmonk_web/live/exercise_editor_live.ex`: assigns (`audio_items` draft with `key`, `audio_form`, `audio_announcement`), `validate_audio` and `add_audio` handlers (valid → append `kind: :backing`, clear form, `push_event("audio:focus", %{id: "audio_url"})`), initial draft from the stored list, hidden inputs submitted with `save` (`Map.put_new(params, "audio_items", %{})`) and in `overwrite`/`reload`/recovery (editor-form.md § 2; depends on T009, T018)
- [X] T020 [P] [US1] Add `audio:focus` handling in `assets/js/exercise_editor.ts` (move focus to the id in the event) mirroring the clip focus event (editor-form.md § 2)
- [X] T021 [P] [US1] Style `.audio-row`, `.audio-fields` with `--fm-*` tokens only (wraps to one column at 320) in `assets/css/app.css` (ui-audio.md § 1, R-12)
- [X] T022 [P] [US1] Add the client catalog keys used by the editor (`audio.kind.*`, `audio.interval.*`, announcements) to `assets/js/i18n/locales/en.json` and `assets/js/i18n/locales/pt-BR.json`

**Checkpoint**: US1 works end to end through the UI; MVP demonstrable.

---

## Phase 4: User Story 2 - Clear errors for invalid input (Priority: P1)

**Goal**: Every invalid link, time or name is refused with its own message next to the field, nothing is added, typed text stays; a bypassed form is refused on Save.

**Independent Test**: Submit `www.site.com/track.mp3`, `http://site.com/a.mp3`, then a valid link with start 1:30 and end 0:45: each refused with its message and the list does not change.

### Tests for User Story 2

- [X] T023 [P] [US2] Extend `test/fretmonk/exercises/audio_input_test.exs`: time grammar (`2:7x`, `2:5`, `2:60`, `:30`, `90`, `1:02:03`, `1:30.5`, `-1:00`), 720:00 accepted and above refused, end-after-start (equal, empty start + `0:00`), name over 100 refused, several errors at once (spec clarifications; data-model § 4)
- [X] T024 [P] [US2] Extend `test/fretmonk/exercises/audio_item_test.exs` (new) and `test/fretmonk/exercises_test.exs`: item changeset rules of data-model.md `AudioItem.url`, `AudioItem.end_seconds`, `AudioItem.name`, `AudioItem.kind`; a forged hidden `http:` item is refused on Save and nothing is stored (FR-002)
- [X] T025 [P] [US2] Extend `test/fretmonk_web/live/exercise_editor_live_test.exs`: refusals show `#audio_url_error`, `#audio_end_error` etc., list unchanged, typed values kept, `#audio-alert` present, `audio:focus_invalid` pushed, errors only after first failed add (`validate_audio`)
- [X] T026 [P] [US2] Playwright `e2e/tests/audio-errors.spec.ts`: scenario 2 of quickstart § 3

### Implementation for User Story 2

- [X] T027 [US2] Render field errors with `aria-describedby`/`aria-invalid`, the `#audio-alert` summary and `push_event("audio:focus_invalid", %{})` on a refused add in `lib/fretmonk_web/components/exercise_components.ex` and `lib/fretmonk_web/live/exercise_editor_live.ex`; typed values kept (editor-form.md § 1–2)
- [X] T028 [US2] Handle `audio:focus_invalid` (focus the first invalid field of `#audio-form`) in `assets/js/exercise_editor.ts`
- [X] T029 [US2] Map nested `audio_items` changeset errors on Save to the editor's error state (Save refused, no data lost) in `lib/fretmonk_web/live/exercise_editor_live.ex` and `lib/fretmonk_web/components/exercise_components.ex` (FR-002 server check)

**Checkpoint**: US1 + US2 independently complete.

---

## Phase 5: User Story 3 - Choose the type and manage the list (Priority: P2)

**Goal**: Switch each item's type, remove items, enforce 20 items, and have audio changes count as unsaved and participate in stale-tab handling.

**Independent Test**: With two items, switch the first to "Reference", Save and reopen: first is "Reference", second "Backing track". Remove the first: only the second remains.

### Tests for User Story 3

- [X] T030 [P] [US3] Extend `test/fretmonk_web/live/exercise_editor_live_test.exs`: toggle flips kind and announces, unknown key ignored, remove keeps order and pushes focus event (next/previous/`audio_url`), 20th item disables `#add-audio` and shows `#audio-limit`, removing re-enables; Overwrite/Reload/recovery handle audio
- [X] T031 [P] [US3] Extend `test/fretmonk/exercises_test.exs`: 21 items refused with `audio.error.limit`; audio-only change bumps `lock_version` and a second tab gets `{:error, :stale, latest}` with `latest.audio_items`; Overwrite replaces the stored list (FR-007, FR-008)
- [X] T032 [P] [US3] Extend `assets/test/exercise_editor.test.ts`: `audioTuples` dirty check (toggle, add, remove make the form dirty; typing in `#audio-form` does not)
- [X] T033 [P] [US3] Playwright `e2e/tests/audio-manage.spec.ts`: scenario 3 of quickstart § 3 (toggle, Save, reload, remove focus, leave guard, 20-item limit)

### Implementation for User Story 3

- [X] T034 [US3] Add `toggle_audio_kind` and `remove_audio` handlers, the 20-item limit refusal and note, and announcements `{:kind, type}` / `{:removed, name}` with focus events in `lib/fretmonk_web/live/exercise_editor_live.ex` (editor-form.md § 2)
- [X] T035 [US3] Add the type toggle button (`aria-describedby`, visible text = current type), remove button (`aria-label`), `#audio-limit` and disabled `#add-audio` to `lib/fretmonk_web/components/exercise_components.ex` (ui-audio.md § 2)
- [X] T036 [US3] Add `audioTuples(form)` to the dirty check/baseline comparison in `assets/js/exercise_editor.ts` (editor-form.md § 3)

**Checkpoint**: US1–US3 work in the editor.

---

## Phase 6: User Story 4 - Play audio during practice (Priority: P1)

**Goal**: The session lists the block's audio and plays the selected item in an embedded player honoring start/end, falls back to "Couldn't play here" + "Open in another tab", pauses video (and vice versa) and drives the metronome mute.

**Independent Test**: Start a session on an exercise with a playable item with start 0:10 and end 0:40: it starts at 0:10 and stops at 0:40; with "mute metronome during media" on, the metronome is silent while it plays and resumes after.

### Tests for User Story 4

- [X] T037 [P] [US4] Test `day_blocks` audio payload in `test/fretmonk/plans_test.exs`: each block has `audio` with `domain`, ordered by `position`, `[]` without audio, only the scope's own blocks (data-model § 7, FR-017)
- [X] T038 [P] [US4] Vitest `assets/test/audio_model.test.ts`: effective end, interval display, position-before-start, decide helpers
- [X] T039 [P] [US4] Vitest `assets/test/audio_controller.test.ts` with fake adapter and fake clock: contract P1–P8, P10, P12 incl. 1 s limits and background return (P6)
- [X] T040 [P] [US4] Extend `assets/test/practice_material.test.ts`: audio list rows, `aria-current`, section visibility with audio only, P9 single-medium rule both directions, missing `audio` key read as `[]`
- [X] T041 [P] [US4] Extend `assets/test/practice_mute.test.ts`, `assets/test/practice_engine.test.ts` and `assets/test/practice_metronome.test.ts`: reason `"media"`, mute on audio playing, unmute within 1 s of pause/finish/fail/block change (P11), video mute still works, combined video+audio
- [X] T042 [P] [US4] Playwright `e2e/tests/audio-practice.spec.ts`: scenario 4 of quickstart § 3 (no request before play, plays and stops at end with "Play again", `data-metronome-muted`, HTML/404/abort notices with link attributes, timer keeps counting, video start pauses audio)
- [X] T043 [P] [US4] Playwright `e2e/tests/audio-a11y.spec.ts` and `e2e/tests/audio-layout.spec.ts`: axe on editor and session in both themes, keyboard walk (add/toggle/remove/play), 320 and 1440 no overflow, ≥ 44-pt targets (ui-audio.md § 3; also covers FR-018 for US1–US3)

### Implementation for User Story 4

- [X] T044 [US4] Add `with_audio` to `Plans.day_blocks/2` (one grouped query, own blocks only, `domain` from `AudioLink.domain/1`) in `lib/fretmonk/plans.ex` (contracts/exercises-context.md § 3, R-06)
- [X] T045 [P] [US4] Implement pure helpers in `assets/js/audio_player/audio_model.ts` (effective interval/end, interval display text, display name, https re-check) (R-07, P12)
- [X] T046 [P] [US4] Implement `assets/js/audio_player/html_audio_adapter.ts`: `<audio preload="none">` without `crossorigin`, `setSource`, `seek`, `play`, `pause`, `timeupdate`/`ended`/`error`/`playing` events, no Web Audio routing (R-07)
- [X] T047 [US4] Implement the `AudioController` state machine in `assets/js/audio_player/controller.ts` (states of data-model § 8, `timeupdate` + 100 ms poll, visibility return check, 10 s no-playback timeout, optional `localStorage["audio-player:measure"]` logging) (depends on T045)
- [X] T048 [US4] Implement session rows, controls (`practice-audio-play`, `-restart`, `-position`), live status and failure notice with `practice-audio-open` link in `assets/js/audio_player/view.ts` per contracts/practice-audio.md § 3 (depends on T045, T047)
- [X] T049 [P] [US4] Add `audio` to `PracticeBlock` in `assets/js/practice/session.ts` (default `[]` when missing)
- [X] T050 [P] [US4] Rename the metronome mute reason `"video"` → `"media"` in `assets/js/practice/metronome.ts` (storage key unchanged, R-08)
- [X] T051 [US4] Integrate the audio part into `assets/js/practice/material.ts`: section visibility (tablature, clips or audio), build audio view/controller/adapter, pause the other medium on start, report combined playback state, stop and release on block change/leave/summary (P9, P10; depends on T048, T049)
- [X] T052 [US4] Add `applyMediaMute` combining video and audio playing into `metronome.setMuted("media", …)` in `assets/js/practice/engine.ts` (P11; depends on T050, T051)
- [X] T053 [P] [US4] Add `audio_player.*`, practice audio heading and the changed `practice.metronome.mute_video` label text ("Mute metronome while media plays" and Portuguese) to `assets/js/i18n/locales/en.json`, `assets/js/i18n/locales/pt-BR.json`, and the matching server strings in `priv/gettext/` if the practice screen renders any server-side text
- [X] T054 [P] [US4] Style `.practice-audio*` rows, selected state (`bg.selected` + `accent.default` border) and failure notice with `--fm-*` tokens only in `assets/css/app.css` (ui-audio.md § 1)

**Checkpoint**: US4 plays and fails gracefully; timer/metronome untouched on failure.

---

## Phase 7: User Story 5 - Count audio and carry it in plan copies (Priority: P3)

**Goal**: The material line in library and editor summary counts audio items (updating before Save), and ready-made plan copies carry the audio.

**Independent Test**: An exercise with two audio items shows "2 audio"; copy a plan containing it and the copy's exercise has the same two items.

### Tests for User Story 5

- [X] T055 [P] [US5] Extend `test/fretmonk/exercises_test.exs`: `audio_count` in `list_exercises/2` and `list_library/2` without loading rows
- [X] T056 [P] [US5] Extend `test/fretmonk/plans/copy_ready_plan_test.exs`: copying a template fixture with audio rows creates new exercises with the same url/times/name/kind/position and new ids, independent of the source; duplicating an own plan keeps the same exercises (FR-016)
- [X] T057 [P] [US5] Extend `test/fretmonk_web/exercise_components_test.exs` and `test/fretmonk_web/live/exercises_live_test.exs`: `material_text/1` order videos · audio · tablature · fretboard, "1 audio"/"3 audio" in EN and PT-BR, "Instructions only" only when none, lone part lowercase
- [X] T058 [P] [US5] Extend `assets/test/exercise_editor.test.ts` and `assets/test/catalog.test.ts`: summary line recomputed from row counts before Save, `summary-audio` rows, all new keys present in both locales
- [X] T059 [P] [US5] Extend `test/fretmonk_web/exercises_logging_test.exs` and `test/fretmonk_web/catalog_coverage_test.exs`: log sentinel with an audio URL and name never appears; new Gettext keys covered in both languages (Principle IV, FR-018)
- [X] T060 [P] [US5] Playwright `e2e/tests/audio-summary.spec.ts`: scenario 5 of quickstart § 3 (library row, editor summary, Portuguese plural, ready-plan copy)

### Implementation for User Story 5

- [X] T061 [US5] Add the `audio_count` correlated subquery to `list_exercises/2` and `list_library/2` in `lib/fretmonk/exercises.ex` (contracts/exercises-context.md § 1; depends on T009)
- [X] T062 [US5] Implement `copy_audio/2` (same position, url, times, name, kind; new ids) after `copy_clips/2` in `Plans.insert_copy/2` in `lib/fretmonk/plans.ex` (contracts/exercises-context.md § 3, R-09)
- [X] T063 [US5] Rebuild `material_text/1` from per-part entries (`clips`, `audio`, `tablature?`, `fretboard?`) joined by `exercise.material.separator`, update `exercise_row/1` to pass `audio_count`, and render the summary material rows (`#summary-material-line`, `#summary-audio`) in `lib/fretmonk_web/components/exercise_components.ex` (R-05)
- [X] T064 [P] [US5] Add `exercise.material.part.audio` (plural), `.part.videos`, `.part.tablature`, `.part.fretboard`, `.separator`, `.instructions_only` to `priv/gettext/default.pot`, `priv/gettext/en/LC_MESSAGES/default.po` and `priv/gettext/pt_BR/LC_MESSAGES/default.po`, and to `assets/js/i18n/locales/en.json` and `assets/js/i18n/locales/pt-BR.json` with plural forms (R-05)
- [X] T065 [US5] Recompute the summary material line and audio rows client-side on `phx:update`/input in `assets/js/exercise_editor.ts` using `tn`/`t` (editor-form.md § 3; depends on T036, T064)

**Checkpoint**: All user stories independently functional.

---

## Phase 8: Polish & Cross-Cutting Concerns

- [X] T066 [P] Update `docs/system-design/03-domain-components.md` § 15 (built audio states, the two documented deviations: no "Open link" in the editor row, embedded player instead of "Open" in the session) and `docs/system-design/06-screens.md` (editor and session audio rows) (R-12, plan Constitution VIII)
- [X] T067 [P] If any size/token is missing, add it to `tokens.json` first and then both `tokens.css` copies; verify `assets/css/app.css` audio rules use only `--fm-*` tokens
- [X] T068 Run `mix gettext.extract --merge` and fix any untranslated or fuzzy audio entries in `priv/gettext/**`
- [X] T069 Run `scripts/check.sh` (format, compile with warnings as errors, gettext check, mix test, tsc, vitest, playwright) and fix every failure
- [X] T070 Run `mix precommit` and fix any pending issues
- [X] T071 Walk quickstart § 1–3 on a fresh database (`docker compose up -d --wait db`, `mix ecto.migrate`) and confirm the automated checks and Playwright scenarios pass (the Pre-merge manual verification steps below are for the operator, not this task)

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)**: no dependencies; T004 needs T002.
- **Foundational (Phase 2)**: needs Setup; blocks all stories. Order: T004 → T007 → T008 → T009; T005/T006/T010/T011 parallel where their inputs exist.
- **US1 (P1)**: needs Foundational. MVP.
- **US2 (P1)**: needs US1's form and handlers (T018, T019) to harden them.
- **US3 (P2)**: needs US1 (rows to toggle/remove).
- **US4 (P1)**: server payload needs Foundational only; client work is independent of the editor UI (tests/e2e seed audio rows directly), so US4 can run in parallel with US2/US3 after Foundational.
- **US5 (P3)**: `audio_count` and copy need Foundational; client summary (T065) needs T036 (US3).
- **Polish**: after all desired stories.

### Within Each Story

Tests that need no new code (pure tests of foundation) first; implementation then components → LiveView → client; story is done when its Independent Test and checkpoint pass.

### Parallel Opportunities

- Setup: T001, T003.
- Foundational: T005+T006, T010, T011 after T004.
- US1: T012–T015 together; T016, T017, T020, T021, T022 together; T018 then T019 sequential (same files as US2/US3 afterwards).
- US4: T037–T043 together; T045, T046, T049, T050, T053, T054 together; T047 → T048 → T051 → T052 sequential.
- US4 client work and US2/US3 editor work are different files and can proceed in parallel; `exercise_editor_live.ex`, `exercise_components.ex` and `exercise_editor.ts` tasks are sequential across stories.

### Parallel Example: User Story 4

```text
Together: T045 audio_model.ts, T046 html_audio_adapter.ts, T049 session.ts, T050 metronome.ts, T053 locales, T054 app.css
Then:     T047 controller.ts → T048 view.ts → T051 material.ts → T052 engine.ts
Tests:    T038, T039, T040, T041 (Vitest) alongside the implementation
```

---

## Implementation Strategy

### MVP First

1. Phase 1 + 2 (table, schema, link grammar, exercise association).
2. Phase 3 (US1): add and save audio. Validate with the US1 Independent Test.
3. Phase 4 (US2): error handling — links are untrusted input, ship together with US1.
4. Phase 6 (US4) is the reason the feature exists; deliver it right after US1/US2 (before US3 if schedule requires).

### Incremental Delivery

US1 → US2 → US4 → US3 → US5 → Polish; each checkpoint is shippable. Every FR/SC maps to a task via plan.md "Requirement traceability".

---

## Notes

- [P] tasks touch different files with no dependency on incomplete tasks.
- Commit after each task or logical group; run the focused command from quickstart § 2 for the story.
- Audio failures must never reach timer, metronome or outbox (Principle I); URL and name are never logged and are rendered only as plain text.

### Pre-merge manual verification

Steps need a person or a real third-party host (quickstart § 4); results are recorded in the PR description.

- Real-host timing (Principle III, SC-004): in Chrome and Firefox, with a real public `https` MP3 that allows hotlinking, start `0:10`, end `0:40` and `localStorage["audio-player:measure"] = "1"`, run 10 plays and record the position at first `playing` and at the forced pause; pass when ≥ 95% are within 1 s of 0:10 and 0:40; repeat 3 runs with the tab in the background. Results recorded in the PR description.
- Real refusals: a web page URL, a host that refuses cross-site playback and a deleted file each show the notice and open in a new tab. Results recorded in the PR description.
- Design pictures: compare the editor Audio section and the session audio list with `docs/system-design/screens/exercise-editor.png` and `session.png` at 1440 and check 320, noting the two documented deviations. Results recorded in the PR description.
- Screen reader pass: VoiceOver or NVDA announces add, remove, type change, selection, playing/paused, finished and the failure notice. Results recorded in the PR description.
