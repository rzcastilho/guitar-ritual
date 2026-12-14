---

description: "Task list for the clip recorder (044)"
---

# Tasks: Clip recorder

**Input**: Design documents from `/specs/044-recorder/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/ (`recorder-engine.md`, `ui-recorder.md`, `client-storage.md`), quickstart.md

**Tests**: Included. The plan's Testing section (Vitest + Playwright), SC-003 and SC-006 require automated verification. Write each story's tests first and watch them fail.

**Organization**: Tasks are grouped by user story. The recorder is a client-only feature: **no server, migration or `lib/` change** (plan.md "Server"). Real-device checks are listed at the end under "Pre-merge manual verification" and are not checkbox tasks (constitution VII).

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependency on an incomplete task)
- **[Story]**: User story the task serves (US1…US7)
- `data-model.md` is the canonical source for field constraints. Tasks cite it as `data-model.md Entity.field` instead of restating the rule.

## Path Conventions

Single Phoenix repository, client engine under `assets/js/practice/`, Vitest in `assets/test/` (fakes in `assets/test/support/`), Playwright in `e2e/`, design system in `docs/system-design/`. Module signatures are in `contracts/recorder-engine.md`, DOM ids and catalog keys in `contracts/ui-recorder.md`.

---

## Phase 1: Setup (Shared Infrastructure)

**Purpose**: Tokens, catalog and test fakes that every story uses

- [X] T001 Add the `radius.indicator` token (value 3) to `docs/system-design/tokens.json` and `docs/system-design/tokens.css`, then expose `--fm-radius-indicator` wherever the app mirrors the tokens (check `assets/css/app.css` for the token import) (plan Constitution VIII "Tokens")
- [X] T002 [P] Add every `recorder.*` catalog key listed in `contracts/ui-recorder.md` §2 to `assets/js/i18n/locales/en-US.json` (with `recorder.count` one/other plural; microphone-error texts end with "The rest of the session keeps working.")
- [X] T003 [P] Add the same keys in Portuguese (with the catalog's plural forms) to `assets/js/i18n/locales/pt-BR.json`
- [X] T004 [P] Mirror the new keys into `docs/system-design/strings.en-US.json` and `docs/system-design/strings.pt-BR.json`
- [X] T005 [P] Create the fake MediaRecorder (chunks on `start(1000)`, `ondataavailable`/`onstop`, `isTypeSupported`, track-ended trigger) in `assets/test/support/fake_media_recorder.ts`
- [X] T006 [P] Create the fake `CaptureFactory` (resolve, reject with a `MicError`, fire `onStarted`/`onEnded`, `stop()` returning a Blob) in `assets/test/support/fake_capture.ts`

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Modules and wiring points every story builds on

**⚠️ CRITICAL**: No user story work can begin until this phase is complete

- [X] T007 [P] Write `assets/test/recorder_model.test.ts`: `elapsedText` ("0:42", "0:00" under 1 s), `limitText` ("2:00"), `limitFraction` clamp 0..1, `chooseMimeType` order and `""` fallback
- [X] T008 [P] Implement `assets/js/practice/recorder_model.ts` per `contracts/recorder-engine.md` §1 (`MAX_TAKE_MS = 120_000`, `MIME_CANDIDATES`, `chooseMimeType`, `elapsedText` via `formatClipTime`, `limitText`, `limitFraction`); the duration bound follows `data-model.md Recording.duration_ms`
- [X] T009 [P] Write `assets/test/recorder_capture.test.ts`: raw constraints (echo cancellation, noise suppression, AGC off), `start(1000)`, chunks joined on `stop()`, chunks kept when the track ends, 2 s `stop()` safety timeout, `unsupported` when `getUserMedia` or `MediaRecorder` is missing, error mapping through `classify` from `assets/js/practice/microphone.ts`
- [X] T010 [P] Implement `assets/js/practice/recorder_capture.ts` (`openCapture`, `Capture`, `CaptureFactory`, `CaptureEvents`) per `contracts/recorder-engine.md` §2 and research R-01, R-02, R-05; mime chosen with `chooseMimeType`, stored `mimeType` follows `data-model.md Take.mimeType`
- [X] T011 [P] Write `assets/test/recorder_store.test.ts` (fake-indexeddb or the memory store): newest first, scoping by owner and exercise (FR-014c, FR-016), `QuotaExceededError` → `no_space`, other failure → `save_failed`, `remove`, `[]` on read failure, `null` when IndexedDB is refused
- [X] T012 [P] Implement `assets/js/practice/recorder_store.ts` (`IdbRecordingStore`, `MemoryRecordingStore`, `recordingStore()`, `setRecordingStore()`, constants `DB_NAME`/`DB_VERSION`/`STORE`/`INDEX`) per `contracts/recorder-engine.md` §3 and `contracts/client-storage.md`; record fields and rules follow `data-model.md Recording.id`, `Recording.owner_id`, `Recording.exercise_id`, `Recording.recorded_at`, `Recording.duration_ms`, `Recording.mime_type`, `Recording.audio`. It must not import `store.ts` or `outbox.ts` and must not touch the `guitar-ritual` database
- [X] T013 [P] Write `assets/test/recorder_playback.test.ts`: one source at a time, toggle pauses the current one, `stop()` revokes the object URL, `onUnplayable` on audio error, position and playing getters
- [X] T014 [P] Implement `assets/js/practice/recorder_playback.ts` (`RecorderPlayback`, `PlaybackSource`) per `contracts/recorder-engine.md` §4 and research R-09
- [X] T015 [P] Add `formatRecordedAt(epochMs)` (localized medium date, ` · `, localized short time; client only, no server twin) to `assets/js/i18n/format.ts` and tests for en-US ("Dec 14, 2026 · 7:42 PM") and pt-BR ("14 de dez. de 2026 · 19:42") to `assets/test/format.test.ts` (FR-014d)
- [X] T016 Refactor `assets/js/practice/tuner_explained.ts` into the shared in-memory `ExplainedFlag` holder (reads/writes `fretmonk:tuner:explained`, `subscribe`/change notification) and add an optional `explained` dependency to `assets/js/practice/tuner.ts` (research R-08); extend `assets/test/tuner_controller.test.ts` so the tuner still hides its explanation once the shared flag is set
- [X] T017 Add the recorder to `assets/js/practice/session.ts`: `BUILT_TOOLS = ["metronome", "tuner", "recorder"]`, `TOOL_ORDER` after the tuner, and `toolWells` drops `recorder` when `exerciseId === null` (`data-model.md` §1); cover well order and the `exerciseId` rule in `assets/test/practice_session.test.ts`
- [X] T018 Create the `Recorder` controller skeleton in `assets/js/practice/recorder.ts`: `RecorderDeps`, `RecorderViewState` (`data-model.md` §5), `viewState`, `onChange`, `focusBlock`, `destroy`, `active`, per-block `Map<blockId, Take>`, injected `clock`/`wallClock`/`scheduler`/`limitMs` and the `window.__fmRecorderLimitMs` seam (`contracts/recorder-engine.md` §5). It must not import `outbox.ts`/`store.ts` or call `pushEvent`/`fetch`
- [X] T019 Add `renderRecorderPanel(state)` scaffold and `BuiltTool` += `"recorder"` in `assets/js/practice/render.ts`: `#recorder` section with `aria-labelledby="practice-tool-recorder-heading"`, `data-phase`, `#recorder-status` live region, `#recorder-device-notice`, and the shared minimum-height variable `--recorder-panel-measure` (`contracts/ui-recorder.md` §1)
- [X] T020 Add the base `.recorder*` and `.record-button` rules using only `--fm-*` tokens (well minimum height in every phase, 44-point targets, reduced-motion rules) to `assets/css/app.css`
- [X] T021 Wire the controller into `assets/js/practice/engine.ts`: construct `Recorder` with the shared `ExplainedFlag`, call `recorder.focusBlock(block.id, block.exerciseId, ownerId())` in `syncMetronomeFocus`, `recorder.pageHidden()` on `pagehide`, `recorder.destroy()` in `destroy()`, and render the recorder panel on change (`contracts/recorder-engine.md` §6)

**Checkpoint**: Foundation ready. User stories can now begin.

---

## Phase 3: User Story 1 - Record, listen back, keep or discard (Priority: P1) 🎯 MVP

**Goal**: Start a recording, see the elapsed time, stop, play the take, keep or discard it.

**Independent Test**: With the microphone allowed, open a block with the recorder on, record a few seconds, stop, play the take, keep one take and discard another.

### Tests for User Story 1

- [X] T022 [P] [US1] Write `assets/test/recorder_controller.test.ts` US1 cases: start → `recording` with elapsed advancing, stop → `review` with take held, play/pause the take, keep → row prepended and phase `ready`, discard → nothing stored and phase `ready`, focus change while recording holds the take for that block and `focusBlock` back shows review (US1-6, FR-013), view close drops it without storing, a take under 1 s is valid, no auto-keep
- [X] T023 [P] [US1] Add recorder panel render cases for phases `ready`, `recording` (aria-pressed, `#recorder-elapsed`, `#recorder-limit`, `#recorder-limit-bar`) and `review` (`#recorder-review-play`, `#recorder-review-time`, keep/discard) to `assets/test/practice_render.test.ts`
- [X] T024 [P] [US1] Write `e2e/support/recorder.ts` helpers (open a block with the recorder tool, press start/stop, list rows, limit seam) and the US1 flow in `e2e/tests/practice-recorder.spec.ts` using the fake microphone from `e2e/support/microphone.ts` (real MediaRecorder and IndexedDB)

### Implementation for User Story 1

- [X] T025 [US1] Implement `start`, `stop`, the elapsed ticker (≤ 250 ms behind, research R-04), duration measurement (R-03), `Take` fields per `data-model.md Take.blockId`, `Take.exerciseId`, `Take.startedAt`, `Take.durationMs`, `Take.mimeType`, `Take.audio`, `Take.endedBy`, and the `starting`/`recording`/`review` transitions in `assets/js/practice/recorder.ts`
- [X] T026 [US1] Implement `togglePlay`, `keep` (writes one `Recording` via the store; `recorded_at` is `Take.startedAt` per `data-model.md Recording.recorded_at`) and `discard`, plus the per-block held take (research R-12) in `assets/js/practice/recorder.ts`
- [X] T027 [US1] Implement announcements (`recorder.announce.started|stopped|kept|discarded`) through the `announce` dep in `assets/js/practice/recorder.ts`
- [X] T028 [US1] Render the `ready`, `recording` and `review` phases in `renderRecorderPanel` (`#recorder-start`, `#recorder-stop`, `#recorder-indicator` circle→square, `#recorder-elapsed`/`#recorder-limit`/`#recorder-limit-bar`, `#recorder-review`, `#recorder-discard`, `#recorder-keep`) in `assets/js/practice/render.ts`
- [X] T029 [US1] Wire clicks in `assets/js/practice/engine.ts`: `#recorder-start` (`tuner.stop()` then `recorder.start()`), `#recorder-stop` (pending focus `#recorder-review-play`), `#recorder-review-play`, `#recorder-keep` / `#recorder-discard` (pending focus `#recorder-start`), and summary shown → `recorder.stop()` (`contracts/recorder-engine.md` §6)
- [X] T030 [P] [US1] Add the record button (pill, indicator with `--fm-radius-indicator` square while recording, recording border, pulse only without reduced motion), the 6-point limit bar and the review well styles to `assets/css/app.css`

**Checkpoint**: US1 works alone with an explanation-less ready state (the shared flag is assumed set).

---

## Phase 4: User Story 2 - Microphone explanation and permission (Priority: P1)

**Goal**: The explanation shows once per device, shared with the tuner, and the microphone is never requested without a press.

**Independent Test**: On a device with no flag, open the recorder and confirm the explanation shows before any permission request and is not repeated.

### Tests for User Story 2

- [X] T031 [P] [US2] Add US2 cases to `assets/test/recorder_controller.test.ts`: phase `explain` when the flag is unset, no capture call on load or focus (SC-004), `allow()` writes the flag before the capture factory is called then starts recording at once, flag set by the tuner hides the explanation (`explainedChanged`), mic released outside `starting`/`recording`
- [X] T032 [P] [US2] Add the `explain` phase cases to `assets/test/practice_render.test.ts` (`#recorder-mic-icon`, `#recorder-explain`, `#recorder-allow`) and the arbitration/shared-flag cases to `assets/test/practice_engine.test.ts` (tuner allow → `recorder.explainedChanged()`)
- [X] T033 [P] [US2] Add the first-use flow (explanation shown, no `getUserMedia` call before Allow, not repeated after reload, hidden after the tuner's Allow) to `e2e/tests/practice-recorder.spec.ts`

### Implementation for User Story 2

- [X] T034 [US2] Implement the `explain` phase, `allow()` and `explainedChanged()` in `assets/js/practice/recorder.ts` using the shared `ExplainedFlag`
- [X] T035 [US2] Render the `explain` phase (microphone icon, the recorder's own sentence, `#recorder-allow`) in `assets/js/practice/render.ts`
- [X] T036 [US2] Wire `#recorder-allow` (`tuner.stop()`, `material.pause()`, `recorder.allow()`) and the tuner-allow → `recorder.explainedChanged()` hook in `assets/js/practice/engine.ts`

**Checkpoint**: US1 and US2 both work.

---

## Phase 5: User Story 3 - Kept recordings of the exercise (Priority: P1)

**Goal**: Kept recordings are listed newest first per exercise, playable one at a time and deletable with the two-step button.

**Independent Test**: Keep two takes, reload, open a block of the same exercise in another plan, play each, delete one, reload and confirm only the other remains.

### Tests for User Story 3

- [X] T037 [P] [US3] Add US3 cases to `assets/test/recorder_controller.test.ts`: list loaded on `focusBlock`, newest first, shared across blocks of one exercise, only one plays at a time, first press arms and second press deletes, `disarm()` keeps the row, delete clears `no_space`, unplayable row stays deletable, other owner or exercise sees nothing, deleted exercise's rows never appear elsewhere (FR-016)
- [X] T038 [P] [US3] Add the take-row cases (`li#recording-{id}`, `[data-recording-play]`, `[data-recording-delete]` `data-state` idle/armed, `#recorder-empty`, `.recording-unplayable`) to `assets/test/practice_render.test.ts`
- [X] T039 [P] [US3] Add to `e2e/tests/practice-recorder.spec.ts`: keep two, reload, second plan with the same exercise shows the same list, delete with confirm, Escape disarms, another account on the same browser sees nothing, two-tab refresh on `visibilitychange`

### Implementation for User Story 3

- [X] T040 [US3] Implement list loading on `focusBlock`, `RecordingRow` view models (`label` via `formatRecordedAt`, `duration` via `formatClipTime(floor(duration_ms / 1000))` per `data-model.md` §2 Display), `togglePlay` for rows and `unplayable` handling in `assets/js/practice/recorder.ts`
- [X] T041 [US3] Implement `armDelete(id)` (second press on the same id deletes), `disarm()` and `remove` through the store in `assets/js/practice/recorder.ts` (research R-13; `announce` `deleted`)
- [X] T042 [US3] Render `#recorder-recordings` rows, `.delete-button[data-state]` idle/armed, the `#recorder-empty` text and the list heading (`recorder.count`) in `assets/js/practice/render.ts`, plus the row and wrap-under layout (no horizontal overflow at 320) in `assets/css/app.css`
- [X] T043 [US3] Wire `[data-recording-play]`, `[data-recording-delete]`, Escape / focus-out / press-elsewhere → `disarm()`, delete focus move (next row's play button, else `#recorder-start`) and `visibilitychange` visible → list reload in `assets/js/practice/engine.ts`

**Checkpoint**: Record → keep → list → play → delete works across sessions.

---

## Phase 6: User Story 4 - Recordings live only on this device (Priority: P1)

**Goal**: The device notice always shows, the empty state explains other devices, and nothing leaves the device.

**Independent Test**: Read the recorder in every state, inspect network and socket traffic while recording, keeping, playing and deleting.

### Tests for User Story 4

- [X] T044 [P] [US4] Add to `assets/test/recorder_controller.test.ts` the FR-007 guard: during every action `pushEvent`, the outbox and `fetch` are never called
- [X] T045 [P] [US4] Add `#recorder-device-notice` (every phase after `explain`) and the empty-state "other devices" text assertions to `assets/test/practice_render.test.ts`
- [X] T046 [P] [US4] Write `e2e/tests/practice-recorder-privacy.spec.ts`: no request or LiveView socket frame carries recorder data during record, keep, play and delete (SC-003)

### Implementation for User Story 4

- [X] T047 [US4] Ensure `renderRecorderPanel` shows `#recorder-device-notice` in every phase after `explain` and the `recorder.other_devices` sentence inside `#recorder-empty` in `assets/js/practice/render.ts`
- [X] T048 [US4] Audit `assets/js/practice/recorder*.ts` imports: none may import `outbox.ts`, `store.ts` or call `pushEvent`/`fetch`; confirm no practice export, plan copy or publication path reads the `fretmonk-recordings` database (`contracts/client-storage.md` Guarantees)

**Checkpoint**: Privacy guarantees are verified automatically.

---

## Phase 7: User Story 5 - Maximum length and storage limits (Priority: P2)

**Goal**: The take stops itself at 2:00 and a full device never loses a take silently.

**Independent Test**: Record with a shortened limit; simulate a full device when keeping.

### Tests for User Story 5

- [X] T049 [P] [US5] Add to `assets/test/recorder_controller.test.ts` with injected clock and `limitMs = 3000`: stop at the limit with `endedBy = "limit"` and a duration within 1 s of the limit (SC-006), `recorder.limit_notice`; plus `no_space` (Keep fails, take stays, Start disabled, delete then Keep succeeds) and `save_failed` (retry flow)
- [X] T050 [P] [US5] Add the `#recorder-limit-notice` and `#recorder-storage-error` (`data-cause`, `role="alert"`, `#recorder-start` disabled) render cases to `assets/test/practice_render.test.ts`
- [X] T051 [P] [US5] Add the shortened-limit flow (`window.__fmRecorderLimitMs`) and a quota-failure stub (extend `e2e/support/recorder.ts`) to `e2e/tests/practice-recorder.spec.ts`

### Implementation for User Story 5

- [X] T052 [US5] Implement the automatic stop at `limitMs` (scheduler-based, take capped per `data-model.md Recording.duration_ms`) and the `limit` notice in `assets/js/practice/recorder.ts`
- [X] T053 [US5] Implement `storageError` (`no_space` / `save_failed`, keep take in review, `start()` no-op while `no_space`, cleared by a successful delete) in `assets/js/practice/recorder.ts` (research R-11)
- [X] T054 [US5] Render the limit notice, the storage alerts and the disabled `#recorder-start` in `assets/js/practice/render.ts` and `assets/css/app.css`

**Checkpoint**: Limit and storage failures behave as specified.

---

## Phase 8: User Story 6 - Problems with the microphone (Priority: P2)

**Goal**: Each failure shows cause and fix, never stalls the session, and the tuner/recorder arbitrate the microphone.

**Independent Test**: Deny permission, simulate no microphone, a busy microphone, an unsupported browser and a disconnection mid-recording.

### Tests for User Story 6

- [X] T055 [P] [US6] Add to `assets/test/recorder_controller.test.ts`: the four errors (`denied`, `missing`, `in_use`, `unsupported`) → phase `error` with Try again, disconnection keeps captured audio as a take with `notice = "disconnected"`, `interrupt()` stops into review with `endedBy = "tuner"`, kept rows stay playable in every error, `setMetronome` toggles the click notice
- [X] T056 [P] [US6] Add to `assets/test/practice_engine.test.ts`: starting the recorder stops the tuner, starting the tuner interrupts the recorder, starting a recording pauses clip and audio players and the metronome keeps running, `syncAmbient` → `setMetronome`
- [X] T057 [P] [US6] Add the error and notice render cases (`#recorder-error` with `data-cause` and `#recorder-retry`, `#recorder-disconnected-notice`, `#recorder-metronome-notice`) to `assets/test/practice_render.test.ts`
- [X] T058 [P] [US6] Add the error flows to `e2e/tests/practice-recorder.spec.ts` (denied, missing, tuner arbitration, metronome notice) reusing `e2e/support/microphone.ts`

### Implementation for User Story 6

- [X] T059 [US6] Implement error mapping into phase `error`, the track-ended disconnection path, `interrupt()` and `setMetronome()` in `assets/js/practice/recorder.ts`
- [X] T060 [US6] Render `#recorder-error` (title, sentence, `#recorder-retry`) and the disconnected and metronome notices in `assets/js/practice/render.ts`
- [X] T061 [US6] Wire arbitration in `assets/js/practice/engine.ts`: `#recorder-retry` like start, tuner buttons (`#tuner-allow`, `#tuner-start`, `#tuner-retry`) call `recorder.interrupt()` first, `material.pause()` on recorder start, `syncAmbient` → `recorder.setMetronome(metronome.on)`, error focus on `#recorder-retry`

**Checkpoint**: Every failure case has a stated cause and fix.

---

## Phase 9: User Story 7 - Recorder available from the plan block's tools (Priority: P2)

**Goal**: The well appears in the "Block tools" card after the metronome and tuner, only for blocks with the tool.

**Independent Test**: Enable the Recorder tool on a plan block, open the session, and verify the well shows in that block only.

- [X] T062 [P] [US7] Add to `e2e/tests/practice-recorder.spec.ts` a test that the recorder shows only on the block with the tool, after the metronome and tuner, and not on a block without an exercise (use the existing plan fixtures in `e2e/support/plans.ts` and `e2e/support/practice.ts`)
- [X] T063 [US7] Verify in `assets/test/practice_session.test.ts` and `assets/test/practice_render.test.ts` that the tools card renders the recorder after the tuner and omits it without the tool (extends T017); confirm the plan copy/publication payload carries only the tool setting by inspecting the existing copy and publish code paths (no recordings; no code change expected)

---

## Phase 10: Polish & Cross-Cutting Concerns

**Purpose**: Accessibility, layout, offline, design system and final gates

- [X] T064 [P] Write `e2e/tests/practice-recorder-a11y.spec.ts`: axe clean in each phase, `aria-pressed`, single polite live region, focus moves (stop → review play, keep/discard → start, error → retry, delete), 44-point targets, Escape disarm
- [X] T065 [P] Write `e2e/tests/practice-recorder-layout.spec.ts`: 1440 and 320 with no horizontal overflow, stable well height across phases, tokens only, reduced motion has no pulse
- [X] T066 [P] Add the offline record/keep/play/delete flow to `e2e/tests/practice-offline.spec.ts` (FR-007, Principle I)
- [X] T067 [P] Update `e2e/support/conformance.ts` so the `/practice` audit visits a block with the recorder tool; raise `ACCENT_EXCEPTIONS["/practice"]` only if the audit shows the third accent fill (plan R-18)
- [X] T068 [P] Document the built variants and states (explanation, compact start, four errors, disconnection, metronome notice, save failure, empty state with other-devices text) in `docs/system-design/03-domain-components.md` §10
- [X] T069 [P] Add the client-only "recorded date and time" row to `docs/system-design/04-patterns.md` §5.3 and record the recorder (and the accent-fill deviation if confirmed) in `docs/system-design/06-screens.md` Practice session
- [X] T070 Run `npm --prefix assets run typecheck` and `npm --prefix assets test`, and fix failures
- [X] T071 Run `scripts/e2e/start_prod.sh`, then `npm --prefix e2e test -- practice-recorder practice-offline practice-a11y design-conformance-layout practice-metronome-timing`, and fix failures (the metronome's 5 ms guarantee must stay green)
- [X] T072 Run `mix precommit` and fix any pending issue (no server change expected)

The `quickstart.md` §2 walkthrough is not a checkbox task: its headless parts are the e2e flows of T024, T033, T039, T051, T058 and T066, run by T071; the real-microphone parts are in "Pre-merge manual verification" at the end of this file.

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)**: no dependencies.
- **Foundational (Phase 2)**: depends on Setup. T016 (shared flag) precedes T018/T021. T017–T021 are sequential edits to shared files (`session.ts`, `recorder.ts`, `render.ts`, `app.css`, `engine.ts`). BLOCKS all stories.
- **User stories (Phase 3+)**: all depend on Foundational. `recorder.ts`, `render.ts` and `engine.ts` are edited by every story, so implementation tasks across stories are **sequential**, in priority order. Test-writing tasks can run in parallel.
- **Polish (Phase 10)**: depends on the stories being complete.

### User Story Dependencies

- **US1 (P1)**: starts after Foundational. MVP.
- **US2 (P1)**: after Foundational. Independent of US1 (the explanation gates the start), but integrates in `recorder.ts`.
- **US3 (P1)**: needs Keep from US1 to produce rows (tests may seed the store directly).
- **US4 (P1)**: verification of the guarantees of US1 and US3; best after them.
- **US5 (P2)**: extends US1 (stop) and US3 (delete clears `no_space`).
- **US6 (P2)**: extends US1/US2; arbitration touches the tuner.
- **US7 (P2)**: mostly delivered by T017; this phase verifies it.

### Within Each User Story

- Tests first (they must fail), then controller, then render, then engine wiring, then CSS.

### Parallel Opportunities

- T002–T006 together; T007–T015 together (separate files).
- Within a story, all `[P]` test tasks together (T022–T024, T031–T033, T037–T039, T044–T046, T049–T051, T055–T058).
- Polish tasks T064–T069 together.

---

## Parallel Example: Foundational

```bash
Task: "Write assets/test/recorder_model.test.ts"            # T007
Task: "Implement assets/js/practice/recorder_model.ts"       # T008
Task: "Write assets/test/recorder_store.test.ts"             # T011
Task: "Implement assets/js/practice/recorder_store.ts"       # T012
Task: "Add formatRecordedAt to assets/js/i18n/format.ts"     # T015
```

---

## Implementation Strategy

### MVP First (US1)

1. Phase 1 Setup, Phase 2 Foundational.
2. Phase 3 US1, then stop and validate: record, stop, play, keep, discard.
3. Add US2 (explanation), US3 (list and delete) and US4 (privacy checks): together they complete the P1 scope.

### Incremental Delivery

1. Foundation → US1 → demo.
2. US2 + US3 + US4 → P1 complete.
3. US5, US6, US7 → P2 complete.
4. Polish, then pre-merge manual verification.

---

## Notes

- No server, migration or `lib/` change: ExUnit only runs via `mix precommit`.
- `recorder.ts`, `render.ts`, `engine.ts` and `app.css` are shared by all stories: avoid parallel edits there.
- Every text is a catalog key in pt-BR and en-US; use only `--fm-*` tokens; no inline scripts.

---

### Pre-merge manual verification (operator, not checkbox tasks)

Record results in the PR description (quickstart.md §3):

- Full 2:00 take on desktop Chrome and iOS Safari: stops by itself within 1 s of 2:00 (SC-006).
- Unplug a USB microphone mid-recording: disconnection notice, captured audio playable.
- Fill storage (DevTools custom quota): no-space alert on Keep, then delete, then Keep succeeds.
- Compare the recorder states with `docs/system-design/screens/states.png` at 1440 and 320, both themes.
