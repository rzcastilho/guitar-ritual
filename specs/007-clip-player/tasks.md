---

description: "Task list for 007-clip-player"
---

# Tasks: Video Clip Player

**Input**: Design documents from `/specs/007-clip-player/`

**Prerequisites**: plan.md, spec.md, research.md (R-01 … R-18), data-model.md, contracts/ (`practice-protocol-delta.md`, `clip-player-module.md`, `ui-clip-player.md`), quickstart.md

**Tests**: Requested by the spec (FR-018, SC-001, plan traceability table): ExUnit, Vitest (simulated player + clock) and Playwright (fake IFrame API) tasks are included, written before the implementation they cover.

**Organization**: Grouped by user story. US1, US2 and US5 are all P1 and share the player core, so that core is Foundational; the stories then add behavior on top of it.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies on incomplete tasks)
- **[Story]**: US1…US6 from spec.md
- Constrained clip fields are cited as `data-model.md` `Entity.field` (canonical definition: data-model.md § 1 and § 3)

## Path Conventions

Single Phoenix project at the repository root: `lib/`, `test/`, `priv/gettext/`, `assets/js/`, `assets/test/`, `assets/css/`, `e2e/` (plan.md "Source Code").

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: Scaffolding only; no new dependencies and no migration (R-18).

- [X] T001 Create the empty module folder `assets/js/clip_player/` and the test folders' placeholders; confirm `assets/package.json`, `assets/package-lock.json`, `e2e/package-lock.json` and `mix.lock` stay unchanged (R-18)
- [X] T002 [P] Add the `clip_player.*` key skeleton (material heading, pick_label, selected, loading, play/pause/play_again, restart, loop, speed + unavailable, open + new-tab hint, position label, status announcements, `failure.unavailable`, `failure.load`, retry) to `assets/js/i18n/locales/pt-BR.json` and the same keys with the English reference texts to a new shipped `assets/js/i18n/locales/en.json`, registered as `"en"` in `assets/js/i18n/catalog.ts` `LOCALES`, using the reference texts in contracts/ui-clip-player.md (§ 2, Failure texts) with `{name}`, `{elapsed}`, `{length}`, `{speed}` interpolation (R-14, FR-015)
- [X] T003 [P] Add Gettext keys `clip.preview` and `clip.preview_named` to `priv/gettext/default.pot` and `priv/gettext/pt_BR/LC_MESSAGES/default.po`, and their shipped English translations to a new `priv/gettext/en/LC_MESSAGES/default.po` (add `en` to the `locales` of `GuitarRitualWeb.Gettext`; switch `test/guitar_ritual_web/catalog_coverage_test.exs` to an untranslated locale such as `"xx"` so it still sees bare msgids), plus the English stub entries under `test/support/gettext_stub/en` (R-14, FR-015)
- [X] T004 [P] Add `.clip-material`, `.clip-picker`, `.clip-pick`, `.clip-player` (16:9 `aspect-ratio` box, 44 px targets, `:focus-visible`, wrap at 320 px) and `.clip-preview` styles with `prefers-reduced-motion` rule (no transitions) in `assets/css/app.css`, keeping the Tailwind v4 import syntax intact (R-13, ui-clip-player.md § 2)

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Server payload, pure clip model, controller, loader, adapter and view that every story uses.

**⚠️ CRITICAL**: No user story work can begin until this phase is complete.

### Tests first (must fail before implementation)

- [X] T005 [P] ExUnit: `Plans.day_blocks/2` returns `exercise_id` and `clips` with exactly the keys `id, video_id, start_seconds, end_seconds, name, loop`, ordered by `position`, `[]` when none, fresh values after edit, in `test/guitar_ritual/plans_test.exs`; extend `test/support/plans_fixtures.ex` with blocks whose exercises have clips; cite `data-model.md` `VideoClip.position`, `VideoClip.video_id`, `VideoClip.start_seconds`, `VideoClip.end_seconds`, `VideoClip.name`, `VideoClip.loop`
- [X] T006 [P] ExUnit: `day_blocks/2` never returns another user's clips (ownership) in `test/guitar_ritual/plans/ownership_test.exs` (data-model.md § 5)
- [X] T007 [P] Vitest `assets/test/clip_model.test.ts`: the acceptance table of contracts/clip-player-module.md (`0:12 / 0:30`, `decide` loop/finish/to_start/none, effective end with duration 210, `watchUrl` valid/invalid, `failureOf` 2/100/101/150 → unavailable, 5/unknown → load, `formatClipTime`)
- [X] T008 [P] Vitest `assets/test/youtube_api.test.ts`: single injection, chaining a pre-existing `onYouTubeIframeAPIReady`, rejection on script error, rejection after 10 s timeout, `resetYouTubeApi` re-injects, nothing loaded at import
- [X] T009 [P] Create the `FakeVideo` adapter and fake-clock helpers (position advances with the clock; configurable duration, rates, error injection) in `assets/test/support/fake_video.ts`
- [X] T010 [P] Vitest `assets/test/clip_controller.test.ts` using `FakeVideo` + fake clock: guarantees 1–8 of contracts/clip-player-module.md (start ≤ 1 s, loop/finish ≤ 1 s, `ended` handling, visibility → visible re-check, 10 s timeout, offline, error mapping, rate ignored when unavailable and re-applied after load, no `fetch`/`pushEvent`)

### Implementation

- [X] T011 Change `Plans.day_blocks/2` in `lib/guitar_ritual/plans.ex` to add `exercise_id` and `clips` per block with one `where exercise_id in ^ids` query grouped in Elixir (no N+1), `Repo` calls with `log: false`; clip fields per `data-model.md` `VideoClip.id`, `VideoClip.video_id`, `VideoClip.start_seconds`, `VideoClip.end_seconds`, `VideoClip.name`, `VideoClip.loop`, ordered by `VideoClip.position` (R-08, contracts/practice-protocol-delta.md)
- [X] T012 [P] Implement pure `assets/js/clip_player/clip_model.ts` (`Clip`, `Status`, `SPEEDS`, `effectiveEnd`, `clipLength`, `elapsed`, `decide`, `formatClipTime`, `watchUrl`, `failureOf`); `watchUrl` re-validates the id against the `data-model.md` `VideoClip.video_id` pattern and floors `VideoClip.start_seconds` to whole seconds (R-04, FR-016)
- [X] T013 [P] Implement `assets/js/clip_player/youtube_api.ts` (`IFRAME_API_URL`, `loadYouTubeApi`, `resetYouTubeApi`; lazy, single injection, 10 s timeout) (R-01, R-06)
- [X] T014 [P] Implement `assets/js/clip_player/youtube_adapter.ts` (`youtubeAdapter: AdapterFactory` over `YT.Player` on `https://www.youtube-nocookie.com` with `playsinline/rel/controls/enablejsapi/origin`; `cueVideoById`/`loadVideoById`; maps `YT.PlayerState` → `onState`) (R-02, contracts/clip-player-module.md)
- [X] T015 Implement `assets/js/clip_player/controller.ts`: `ClipController`, `VideoAdapter`, `AdapterEvents`, `AdapterFactory`; state machine of data-model.md § 3 with fields `PlaybackState.clip`, `PlaybackState.status` (`idle | loading | ready | playing | paused | finished | failed`), `PlaybackState.loop` (reset to `clip.loop` on select/focus), `PlaybackState.rate` (`0.5 | 0.75 | 1`, default `1`), `PlaybackState.availableRates` (subset of `[0.5, 0.75, 1]`, others disabled), `PlaybackState.position`, `PlaybackState.duration` (`null` until known) and `PlaybackState.failure` (`"unavailable" | "load" | null`), 250 ms watchdog + `ENDED` + `visibilitychange`, 10 s load timeout, `online()` check, per-selection loop reset, rate kept and re-applied, measurement samples only when `localStorage["clip-player:measure"] === "1"` (R-03, R-05, R-06, R-10, R-16) (depends on T012)
- [X] T016 Implement `assets/js/clip_player/view.ts`: the DOM of contracts/ui-clip-player.md § 2 with parameterised id prefix, `textContent` for `VideoClip.name`, no `name` attributes or non-button controls, `aria-busy`, polite `role="status"` region, `<progress>` with `aria-valuetext`, speed buttons with `aria-pressed` and unavailable labeling, focus moves to status text after "Try again", strings via `t()` (R-13, FR-014, FR-016) (depends on T002, T015)
- [X] T017 Add Vitest `assets/test/clip_view.test.ts` for the view: ids, `aria-pressed`/`aria-disabled`, failure text replaces the video box, class names untrusted (`<img onerror>` clip name stays literal), English via the shipped `en.json` catalog; extend `assets/test/catalog.test.ts` so every `clip_player.*` key exists in both shipped catalogs `pt-BR.json` and `en.json` with the same interpolation placeholders (FR-015)

**Checkpoint**: Server sends clips; the player core passes its simulated-clock suites. User stories can now start.

---

## Phase 3: User Story 1 - Watch the right clip during practice (Priority: P1) 🎯 MVP

**Goal**: A block with clips shows a material section with the clip list and a player with the first clip cued; picking a clip plays it; blocks without clips show nothing; the session is usable while the player loads.

**Independent Test**: Open a block with two clips → first cued paused; play → stops at the end; pick the second → plays from its own start; a block without clips shows no section; timer works while loading.

### Tests for User Story 1 ⚠️ write first

- [X] T018 [P] [US1] ExUnit LiveViewTest in `test/guitar_ritual_web/live/practice_live_test.exs`: `load` and `load_day` replies carry `exercise_id` and `clips` (and `[]` when none)
- [X] T019 [P] [US1] Vitest `assets/test/practice_material.test.ts`: section hidden for `[]`, summary and rest views; first clip cued paused; picking another selects + plays; list shows name, interval, duration and a "Selected" badge + `aria-current`; focus change stops playback, rate reset to 1×, loop reset; no `io.push` on focus change; API requested only after the day renders (no call at import)
- [X] T020 [P] [US1] Extend `assets/test/practice_session.test.ts` (clips mapping to `PracticeBlock.clips`, missing `clips` → `[]`, `mergeState` passes clips through) and `assets/test/practice_engine.test.ts` (timer start/pause/complete re-renders do not re-create `#practice-player` host nor the iframe; summary hides material; destroy/`pagehide` pauses)
- [X] T021 [P] [US1] Create e2e support `e2e/support/fake_youtube_iframe_api.js` (fake `YT.Player` per R-15 video-id conventions: `removed0001`, `noembed0001`, `broken00001`, `short000001`, `noslow00001`, default 1200 s), `e2e/support/clip_player.ts` (fake / abort / hang route installers, sample helpers) and extend `e2e/support/plans.ts` + `lib/guitar_ritual_web/controllers/test_support_controller.ex` so `seedPlan` accepts clips per exercise (test-only routes)
- [X] T022 [US1] Playwright `e2e/tests/practice-clips.spec.ts` (list, first clip cued, play, pick → plays from its start, block without clips no section, block switch stops, summary hides, timer usable while the player is loading, no requests to app routes during playback) (depends on T021)

### Implementation for User Story 1

- [X] T023 [US1] Map `clips` into `PracticeBlock.clips: Clip[]` (`{key: id, videoId: video_id, start: start_seconds, end: end_seconds, name, loop}`; missing → `[]`) in `assets/js/practice/session.ts`; field semantics per `data-model.md` `VideoClip.id`, `VideoClip.video_id`, `VideoClip.start_seconds`, `VideoClip.end_seconds`, `VideoClip.name`, `VideoClip.loop`
- [X] T024 [US1] Implement `Material` in `assets/js/practice/material.ts`: owns persistent `#practice-material`, `#practice-clips` picker buttons (`practice-clip-<id>`), `#practice-player`; `focus(block)` (destroy current adapter, cue first clip paused, loop = stored, speed 1×), `hide()`, `pause()`, `destroy()`; picking a non-selected clip → `select(clip, {play: true})`; the platform API is requested only when the focus block has clips and after the day rendered (R-07, R-09, R-17) (depends on T015, T016, T023)
- [X] T025 [US1] Refactor `Engine.render()` in `assets/js/practice/engine.ts` to stable slots (`#practice-header`, `#practice-main` with `#practice-summary-slot`, `#practice-focus-slot`, `#practice-material`, `#practice-blocks-slot`); call `material.focus/hide/pause/destroy` on focus change, summary/rest/no-plan, `pagehide` and `destroy()`; no server event on focus change (R-07, R-17) (depends on T024)
- [X] T026 [US1] Verify that the engine hook `phx-update="ignore"` container and `disconnected`/`reconnected` handling are unchanged in `assets/js/practice/engine.ts`/`lib/guitar_ritual_web/live/practice_live.ex`, and fix any regression found by T019–T022

**Checkpoint**: US1 works alone — MVP.

---

## Phase 4: User Story 2 - Control playback: loop, speed, restart (Priority: P1)

**Goal**: Play/pause, back to clip start, loop override (never persisted), speed 0.5×/0.75×/1×, position text, platform-seek handling.

**Independent Test**: Clip 2:15–2:45 loop on → jumps back to 2:15 at 2:45; 0.5× slows; loop off stops at the end with "Play again"; the editor still shows loop on.

### Tests for User Story 2 ⚠️ write first

- [X] T027 [P] [US2] Extend `assets/test/clip_controller.test.ts` and `assets/test/practice_material.test.ts`: loop 2:15–2:45 returns to 2:15 ±1 s; loop override reset on re-select and block refocus; speed kept across clips and reset per block; unavailable speed disabled; back to start keeps play state (finished counts as paused, shows `0:00`); `0:12 / 0:30` refreshed ≥ 1/s; seek past end → end behavior, seek before start while playing → to start; announcements in `#practice-player-status`
- [X] T028 [P] [US2] Extend `e2e/tests/practice-clips.spec.ts` with loop 2:15–2:45 under `page.clock`, speed buttons, back to start, play/pause label changes, `#practice-player-position` and `#practice-player-progress` values, loop override not changing the exercise (editor still shows loop on, no request to app routes)

### Implementation for User Story 2

- [X] T029 [US2] Wire controls in `assets/js/clip_player/controller.ts`/`view.ts`: `togglePlay`, `backToStart`, `setLoop`, `setRate`, "Play again", position/progress refresh, disabled-while-loading/failed, status announcements; loop initialised from `data-model.md` `VideoClip.loop` on every `select()` and never sent to the server (FR-005, FR-006, FR-019, R-10)
- [X] T030 [US2] Make `assets/js/practice/material.ts` re-apply stored loop and 1× speed on block focus and keep the chosen speed across clip switches within a block (FR-005, FR-006, R-09)

**Checkpoint**: US1 + US2 complete the core practice experience.

---

## Phase 5: User Story 5 - Failures never stall the session (Priority: P1)

**Goal**: Unavailable vs couldn't-load messages, per-clip failures, finish at real video end, session keeps working.

**Independent Test**: A removed video shows "can't be played here" + "Open on YouTube"; blocked platform shows "couldn't load" + "Try again" within 10 s; timer and completion work throughout.

### Tests for User Story 5 ⚠️ write first

- [X] T031 [P] [US5] Extend `assets/test/clip_controller.test.ts` and `assets/test/practice_material.test.ts`: errors 100/101/150/2 → unavailable (no retry button); 5, unknown, script error, offline, 10 s without ready → load failure with "Try again"; retry reloads; failures are per clip and other clips stay selectable; 1:00–20:00 on a 3:30 video ends at 3:30 (loop off → finished, loop on → restarts at 1:00); no error codes in text
- [X] T032 [P] [US5] Playwright `e2e/tests/practice-clips-failures.spec.ts`: `removed0001`/`noembed0001` unavailable, `route.abort()` and never-fulfilled script → couldn't load ≤ 10 s via `page.clock`, timer runs and block completes meanwhile, offline queue unaffected, `short000001` ends at its real end, other clips remain selectable

### Implementation for User Story 5

- [X] T033 [US5] Implement failure handling in `assets/js/clip_player/controller.ts`/`view.ts`: `failureOf` mapping, `failed:unavailable` and `failed:load`, 10 s timeout, `online()` precheck, retry that destroys the adapter and re-injects the script via `resetYouTubeApi`, failure text replacing the video box at the same size, polite announcement, per-clip scope (R-06, FR-012)
- [X] T034 [US5] Apply the effective end (`min(VideoClip.end_seconds, duration)`) once the platform reports duration, so length text and end behavior follow the real video (FR-011) in `assets/js/clip_player/controller.ts`/`clip_model.ts`
- [X] T035 [US5] Make sure no player failure or slow load reaches the engine's timer/outbox path: audit `assets/js/practice/material.ts` and `assets/js/practice/engine.ts` for awaits or throws on the render path; wrap player creation so exceptions only set `failed:load` (Principle I, FR-010)

**Checkpoint**: All P1 stories independently functional.

---

## Phase 6: User Story 3 - Open the clip on YouTube (Priority: P2)

**Goal**: "Open on YouTube" opens the clip start in a new tab and pauses the session player.

**Independent Test**: Press the link → `https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=135s` opens in a new tab; session paused on the same block.

- [X] T036 [P] [US3] Vitest in `assets/test/clip_view.test.ts`/`assets/test/practice_material.test.ts`: `#practice-player-open` href from `watchUrl`, `target="_blank"`, `rel="noopener noreferrer"`, new-tab hint, click calls `pause()`; invalid stored id yields no link
- [X] T037 [P] [US3] Extend `e2e/tests/practice-clips.spec.ts`: popup URL `&t=135s`, session player paused, same block still focused, malicious clip name rendered literally
- [X] T038 [US3] Implement the `#P-open` anchor in `assets/js/clip_player/view.ts` with href from `watchUrl(videoId, start)` built only from `data-model.md` `VideoClip.video_id` and `VideoClip.start_seconds`; click pauses via `ClipController.pause()`; always enabled when a clip is selected (R-12, FR-008, FR-016)

---

## Phase 7: User Story 4 - Preview clips in the exercise editor (Priority: P2)

**Goal**: A "Preview" button per clip row plays that clip with the same player; uses the editor's current (possibly unsaved) values; never dirties the draft.

**Independent Test**: Press Preview on a saved clip and on an unsaved clip; controls do not mark the form dirty; removing the clip closes the player; no player request before the first Preview.

### Tests for User Story 4 ⚠️ write first

- [X] T039 [P] [US4] ExUnit LiveViewTest in `test/guitar_ritual_web/live/exercise_editor_live_test.exs`: `#clip-preview-<key>` per row with accessible name, `#clip-preview` has `phx-hook="ClipPreview"` and `phx-update="ignore"`, no server event bound to preview; update `test/guitar_ritual_web/catalog_coverage_test.exs` for `clip.preview` and `clip.preview_named`
- [X] T040 [P] [US4] Vitest `assets/test/clip_preview.test.ts`: values read from the row hidden inputs (`data-model.md` `VideoClip.video_id`, `VideoClip.start_seconds`, `VideoClip.end_seconds`, `VideoClip.name`) and the live `#clip-loop-<key>` checkbox; unsaved clip works; first click loads the API, none before; removing the row (MutationObserver) stops and hides; `isDirty()` stays false after using controls
- [X] T041 [P] [US4] Playwright `e2e/tests/clips-preview.spec.ts`: no platform request before Preview, preview unsaved clip and toggled loop, player controls don't mark unsaved or alter the stored loop, remove closes, exercise loop still stored value (SC-005)

### Implementation for User Story 4

- [X] T042 [US4] Add the "Preview" `type="button"` (`id="clip-preview-<key>"`, `data-clip-preview`, `aria-label` via `clip.preview_named`) to `clip_row/1` and the `#clip-preview` container (`phx-hook="ClipPreview"`, `phx-update="ignore"`, `hidden`) after `#clip-list` in `clip_section/1` in `lib/guitar_ritual_web/components/exercise_components.ex`
- [X] T043 [US4] Implement the `ClipPreview` hook in `assets/js/clip_preview.ts` (delegated click on `#clips-section`, read draft values from the row at click time, create the controller lazily with prefix `clip-preview-player`, `select(clip, {play: true})`, `MutationObserver` closing when the previewed `#clip-row-<key>` disappears) and register it in `assets/js/app.ts`; no named form controls, no server events (R-10, R-11)
- [X] T044 [US4] Verify `assets/js/exercise_editor.ts` `isDirty`/`clipTuples` ignore the preview container and fix only if T040/T041 reveal an effect

---

## Phase 8: User Story 6 - Updated material appears on reopening (Priority: P3)

**Goal**: Reloading Practice shows the latest saved clips; focus changes make no server request.

**Independent Test**: Edit/remove clips in a second tab, reload Practice → new limits used, removed clip gone, no section if none remain.

- [X] T045 [P] [US6] Playwright `e2e/tests/practice-clips-reopen.spec.ts`: edit and remove clips in a second page, reload Practice → updated; no `live` event on focus change; no section when none remain
- [X] T046 [US6] Confirm in `assets/test/practice_engine.test.ts` that a block-focus change makes no `io.push`, and fix `assets/js/practice/engine.ts` if any request is issued (FR-013)

---

## Phase 9: Polish & Cross-Cutting Concerns

- [X] T047 [P] Playwright `e2e/tests/practice-clips-a11y.spec.ts`: axe at 320/1280/1920 px in pt-BR and in English (shipped `en.json` / `en` Gettext catalog), keyboard-only walk, 44 px targets, 20 clips at 320 px without horizontal scroll, reduced motion (FR-014, SC-006)
- [X] T048 [P] Opt-in real-platform spec `e2e/tests/clip-player-real.spec.ts` (`REAL_YOUTUBE=1`): ≥ 10 starts, stops and loops at 1× and 0.5×, assert `|position − limit| ≤ 1 s` using `window.__clipPlayerSamples` (R-16, FR-018)
- T049 (moved out of the task list, see "Pre-merge manual verification" below)

### Pre-merge manual verification (operator, not an automated task)

The real-platform measurement needs a developer machine with a browser and internet access, which no headless session has. It is a merge gate for this feature's pull request, performed by the operator before merging, and is deliberately NOT a checkbox task: do not re-add it as a task and do not record a "pending" entry.

- Run the real-platform measurement (quickstart § 5, `REAL_YOUTUBE=1` with `e2e/tests/clip-player-real.spec.ts`) and record date, browser, video id and max deviation for start/stop/loop in `docs/operations/performance-log.md`; the entry MUST show ≥ 10 runs each of start, stop and loop, all with `|position − limit| ≤ 1 s` (FR-018, SC-001, constitution "demonstrate Principle III limits before merge"). Do not merge the pull request until this entry exists.
- [X] T050 [P] Gettext check: run `mix gettext.extract --merge` and confirm `priv/gettext/default.pot`, `pt_BR/default.po` and `en/default.po` are up to date (`clip.preview*` translated in both) and the catalog coverage test passes
- [X] T051 Run `scripts/check.sh` (format, warnings-as-errors, ExUnit, `tsc`, Vitest, Playwright) and `mix precommit`; fix every pending issue
- [X] T052 Walk through quickstart.md § 6 and confirm each step; update quickstart.md if any command or path drifted

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)**: no dependencies; T002–T004 parallel.
- **Foundational (Phase 2)**: depends on Setup; blocks all stories. Tests T005–T010 before T011–T017; T012–T014 parallel; T015 after T012; T016 after T015 and T002.
- **US1 (P1, MVP)**: after Foundational. T024 after T015/T016/T023; T025 after T024.
- **US2 (P1)**: after Foundational; its UI/wiring lives in the same files as US1 (`controller.ts`, `view.ts`, `material.ts`), so run after US1 when one developer works, or coordinate edits.
- **US5 (P1)**: after Foundational; same files again — sequence after US2 for one developer.
- **US3 (P2)**: after Foundational; independent of US1 for the view, tested through US1's material.
- **US4 (P2)**: after Foundational only (own hook and component); fully independent of US1.
- **US6 (P3)**: after US1 (needs the practice screen).
- **Polish**: after the desired stories.

### Within Each Story

Tests written first and failing → pure/model code → controller/view → integration (material/engine/hook).

### Parallel Opportunities

- Setup: T002, T003, T004.
- Foundational tests: T005–T010; implementation: T012, T013, T014 together.
- US1 tests: T018–T021 together.
- US4 (T039–T041, then T042–T043) can run in parallel with US1/US2/US5 by another developer.
- Polish: T047, T048, T050.

## Parallel Example: Foundational

```bash
Task: "Vitest clip_model acceptance table in assets/test/clip_model.test.ts"          # T007
Task: "Vitest youtube_api loader in assets/test/youtube_api.test.ts"                  # T008
Task: "ExUnit day_blocks clips in test/guitar_ritual/plans_test.exs"                  # T005
Task: "Implement clip_model.ts"  Task: "Implement youtube_api.ts"  Task: "Implement youtube_adapter.ts"   # T012–T014
```

## Implementation Strategy

### MVP First (US1)

1. Phase 1 → Phase 2 (server clips + player core with simulated-clock tests).
2. Phase 3 (US1): material section, cued first clip, pick-to-play.
3. **STOP and VALIDATE**: `practice-clips.spec.ts` basics + Vitest; the 1 s limits are already covered by Foundational controller tests.

### Incremental Delivery

US1 → US2 (loop/speed/restart) → US5 (failures; required before shipping, Principle I) → US3 → US4 → US6 → Polish. US1, US2 and US5 are all P1 and should ship together.

### Parallel Team Strategy

After Foundational: Developer A runs US1→US2→US5 (shared files); Developer B runs US4 (editor) and later US3/US6/Polish.

## Notes

- [P] = different files, no dependency on incomplete tasks.
- Player code must never call `fetch`/`pushEvent`, never use named form controls, and render clip names with `textContent` only.
- Commit after each task or logical group; run `mix precommit` before handover.
