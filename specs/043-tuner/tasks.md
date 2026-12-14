---

description: "Task list for the Tuner feature (043)"
---

# Tasks: Tuner

**Input**: Design documents from `/specs/043-tuner/`

**Prerequisites**: plan.md, spec.md, research.md (R-01…R-15), data-model.md, contracts/ (`practice-payload.md`, `tuner-engine.md`, `ui-tuner.md`, `client-storage.md`), quickstart.md

**Tests**: Included. The spec requires automated verification (FR-009, SC-001, SC-002, SC-003, SC-005, SC-006) and the plan lists Vitest, ExUnit and Playwright suites.

**Organization**: Grouped by user story. US1 and US2 are both P1; US1 carries the first end-to-end slice (well + listening), US2 adds the explanation/permission flow. The well wiring (`BUILT_TOOLS`, panel container) lands in US1 because nothing can be shown without it; US5 verifies its order/absence rules.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependencies on incomplete tasks)
- **[Story]**: US1…US5 from spec.md
- Paths are relative to the repository root. Module signatures are in `contracts/tuner-engine.md`; DOM ids, states and catalog keys in `contracts/ui-tuner.md`.

## Path Conventions

Phoenix server in `lib/`, `test/`; TypeScript practice engine in `assets/js/` with Vitest tests in `assets/test/`; Playwright in `e2e/`; design docs in `docs/system-design/`.

---

## Phase 1: Setup

**Purpose**: Test fixtures and shared scaffolding used by several stories

- [X] T001 [P] Create synthesized-signal helpers `pluck(f, cents, sampleRate)`, `whiteNoise`, `pinkNoise` (Voss–McCartney), `clicks`, `silence` per research R-08 in `assets/test/support/tuner_signals.ts`
- [X] T002 [P] Create the `MicrophoneFactory` fake (emits injected hops, can reject with a `MicError`, can fire `onEnded`, records call count) in `assets/test/support/fake_microphone.ts` per `contracts/tuner-engine.md` § 4
- [X] T003 [P] Create the Playwright fake `getUserMedia` init-script helper (oscillator stream, reject by `DOMException` name, `window.__fmMic.setFrequency/silence/disconnect`, call counter) in `e2e/support/microphone.ts` per research R-15

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: Server tuning payload, music theory, formatter, catalog, detector and device adapters that every story depends on

**⚠️ CRITICAL**: No user story work can begin until this phase is complete

- [X] T004 Keep `:tuning` on the block row in `with_tablature/1` (still feeding `Tablature.to_payload/1`) so every practice `load` block carries top-level `tuning`, in `lib/fretmonk/plans.ex`; value is `exercises.tuning` per data-model.md `Exercise.tuning` (research R-09, `contracts/practice-payload.md` § 1)
- [X] T005 [P] Add an ExUnit test that a `drop_d` exercise with no tablature notes and no fretboard yields `tuning: :drop_d` in the `load` reply, and `standard` by default, in `test/fretmonk/plans_test.exs`
- [X] T006 [P] Add to `assets/js/music/theory.ts`: `Spelling`, `spellingFor`, `noteKey(pc, spelling)` (sharp default unchanged), `midiFrequency`, `nearestMidi`, `stringTarget(t, string)` per `contracts/tuner-engine.md` § 1; target values follow data-model.md `String target` table (A4 = 440 Hz)
- [X] T007 [P] Add theory tests (18 targets vs the data-model.md `String target` table, flat spelling only in half-step down, `nearestMidi`/`midiFrequency` round trip) in `assets/test/music_theory.test.ts`
- [X] T008 [P] Add `formatFrequency(hz)` (one decimal via `formatDecimal`, `t("tuner.frequency")`) in `assets/js/i18n/format.ts` and its en-US/pt-BR tests ("82.4 Hz", "82,4 Hz") in `assets/test/format.test.ts` (research R-14)
- [X] T009 [P] Add all tuner catalog keys listed in `contracts/ui-tuner.md` § 4 (existing, replaced `tuner.help.{standard,drop_d,half_step_down}`, new, and `fretboard.note.{db,eb,gb,ab,bb}`) in en-US to `assets/js/i18n/locales/en-US.json`
- [X] T010 [P] Add the same keys in pt-BR to `assets/js/i18n/locales/pt-BR.json`
- [X] T011 [P] Mirror the new/replaced keys in `docs/system-design/strings.en-US.json` and `docs/system-design/strings.pt-BR.json`
- [X] T012 [P] Implement the MPM detector `detectPitch`, constants `WINDOW`, `HOP`, `MIN_HZ`, `MAX_HZ`, `MIN_CLARITY`, `SILENCE_RMS` and `PitchFrame` in `assets/js/practice/pitch.ts` (research R-01, R-05); `pitched` rule per data-model.md `Pitch frame.pitched`
- [X] T013 [P] Implement the AudioWorklet processor source string `fm-tuner-tap` (128-sample quanta → 512-sample hops, transferred buffers, not connected to destination) in `assets/js/practice/tuner_worklet.ts` (research R-02)
- [X] T014 [P] Implement `readExplained`/`writeExplained` for `localStorage["fretmonk:tuner:explained"]` (never throws, in-memory fallback) in `assets/js/practice/tuner_explained.ts` per `contracts/client-storage.md` and data-model.md `"Explanation seen" flag`
- [X] T015 Implement `classify(error)` and `openMicrophone` (own `AudioContext` created/resumed before first `await`, `getUserMedia` constraints with echoCancellation/noiseSuppression/autoGainControl off, Blob-URL `addModule` then revoke, track `ended` → `onEnded`, `stop()` releases tracks and closes context) in `assets/js/practice/microphone.ts` (research R-03, R-04; depends on T013)
- [X] T016 Map `ServerBlock.tuning` → `PracticeBlock.tuning` (absent/unknown → `"standard"`; data-model.md `PracticeBlock.tuning`) and set `BUILT_TOOLS = ["metronome", "tuner"]` in `assets/js/practice/session.ts`

**Checkpoint**: Foundation ready — detector, adapters, theory, catalog and payload exist; user stories can begin

---

## Phase 3: User Story 1 - Tune a string with live feedback (Priority: P1) 🎯 MVP

**Goal**: A block with the tuner tool shows the Tuner well; while listening it shows nearest note, frequency, needle and status text, clears after 1 s without pitch, and meets the 3-cent / 200 ms targets.

**Independent Test**: With a fake microphone already allowed (flag set), start the tuner in a tuner block and feed 81.0 Hz → note E, "81.0 Hz", needle left, "30 cents flat · tighten the string"; feed silence 1 s → "—" and "Play one string at a time".

### Tests for User Story 1

- [X] T017 [P] [US1] Accuracy/resolution/range/noise tests: 18 targets × {0, ±10, ±25} cents × 44.1/48 kHz error < 3 cents (SC-001), adjacent-cent resolution, 70–1,000 Hz range, ≥ 95 % noise windows rejected (SC-006) in `assets/test/tuner_pitch.test.ts`
- [X] T018 [P] [US1] Latency test: first pitched reading within ≤ 200 ms of audio after pluck onset through the production frame path (SC-002) in `assets/test/tuner_latency.test.ts`
- [X] T019 [P] [US1] Model tests for US1-1…7 (81.0 Hz → E, −30 cents; ±5 in tune inclusive; sharp text; needle clamp with full amount; `-0` → 0; median-of-3; 1 s clear) in `assets/test/tuner_model.test.ts`
- [X] T020 [P] [US1] Render tests for the tuner panel in listening states (`data-phase`/`data-status`, `tuner-needle`, `tuner-note`, `tuner-frequency`, `tuner-status` with `role="status"`, check icon when in tune) in `assets/test/practice_render.test.ts`

### Implementation for User Story 1

- [X] T021 [US1] Implement `readingFor`, `statusText`, `ReadingTracker`, `HOLD_MS`, `IN_TUNE_CENTS`, `DIAL_CENTS` in `assets/js/practice/tuner_model.ts` (research R-06; fields per data-model.md `Tuner reading` — `rounded`, `status`, `amount`, `needle`, `at`)
- [X] T022 [US1] Implement the `Tuner` controller listening path: `viewState`, `start`, `stop`, `reset`, `setTuning`, `onChange`, `onReading` (≤ 1 per animation frame), 2,048-sample ring fed by `onHop`, `ReadingTracker` clearing, transitions `start → starting → listening` and `error` per data-model.md `Tuner state` in `assets/js/practice/tuner.ts` (depends on T015, T021)
- [X] T023 [P] [US1] Controller tests with the fake microphone: start → listening, readings flow, 1 s clear, stop releases the microphone, no `pushEvent`/outbox/store calls in `assets/test/tuner_controller.test.ts`
- [X] T024 [US1] Add `BuiltTool = "metronome" | "tuner"` and `renderTunerPanel` (well `#practice-tool-tuner`, heading `#practice-tool-tuner-heading`, `section#tuner`, dial, needle, note, frequency, status, stop button, fixed min-height) per `contracts/ui-tuner.md` §§ 1–3 in `assets/js/practice/render.ts` (depends on T016)
- [X] T025 [US1] Wire the tuner into `assets/js/practice/engine.ts`: `EngineDeps.tuner?`, click delegation by element id, in-place per-frame writes to `#tuner-note/#tuner-frequency/#tuner-needle/#tuner-status` (status text replaced only on change), rebuild panel from `tuner.viewState()` on `render()` (research R-12; depends on T022, T024)
- [X] T026 [P] [US1] Add `.tuner*` rules using only `--fm-*` tokens, needle transition `--fm-motion-duration-fast` disabled under `prefers-reduced-motion: reduce`, in `assets/css/app.css`
- [X] T027 [US1] Browser test US1-1…7 against the production build with the fake microphone in `e2e/tests/practice-tuner.spec.ts` (depends on T003, T025, T026)

**Checkpoint**: US1 works end to end with the flag pre-set; MVP deliverable

---

## Phase 4: User Story 2 - First-time explanation and microphone permission (Priority: P1)

**Goal**: First use shows the explanation with "Allow microphone" and no microphone request; afterwards a compact "Start tuner"; listening stops on Stop and block change.

**Independent Test**: Clear the device flag, open a tuner block → explanation, zero `getUserMedia` calls; press Allow → flag written then request; reload → "Start tuner" only.

### Tests for User Story 2

- [X] T028 [P] [US2] Controller tests: initial phase `explain` without flag / `start` with flag, `allow()` writes the flag before the microphone request, no request before a press (SC-003), flag write failure keeps in-memory seen, stop on `reset()` in `assets/test/tuner_controller.test.ts`
- [X] T029 [P] [US2] Render tests for `explain` (icon, explanation, `tuner-allow`, no dial/chips) and `start` (`tuner-start`, no explanation) states in `assets/test/practice_render.test.ts`

### Implementation for User Story 2

- [X] T030 [US2] Add `allow()`, explanation-flag initial phase, flag write before request, `reset()` returning to `explain`/`start` in `assets/js/practice/tuner.ts` (depends on T014, T022)
- [X] T031 [US2] Render the `explain` and `start` states (`tuner-mic-icon`, `tuner-explanation`, `tuner-allow`, `tuner-start`, `tuner-help` naming the tuning) and focus-keeping/`pendingFocus` rules (focus to `tuner-start` after stop) in `assets/js/practice/render.ts` and `assets/js/practice/engine.ts` (depends on T025)
- [X] T032 [US2] Engine lifecycle: `tuner.reset()` + `setTuning(block.tuning)` in the focus-change branch next to `syncMetronomeFocus`, `tuner.stop()` on summary and `pagehide`, `tuner.destroy()` in `destroy()`; add tests in `assets/test/practice_engine.test.ts` (research R-12)
- [X] T033 [US2] Browser test US2-1…4 incl. zero `getUserMedia` calls before press, reload shows Start, block change releases the stream, no network request while tuning (SC-005) in `e2e/tests/practice-tuner.spec.ts`

**Checkpoint**: US1 + US2 deliver the privacy-correct first-run flow

---

## Phase 5: User Story 3 - Choose the string and follow the exercise tuning (Priority: P2)

**Goal**: Six chips (6 → 1) in the exercise's tuning; reference becomes the chosen string's exact pitch; second press clears.

**Independent Test**: Drop D block, choose string 6 → chip "D", reference 73.42 Hz; play A2 → large note A, needle pinned right.

### Tests for User Story 3

- [X] T034 [P] [US3] Model/controller tests for US3-1…6: Drop D and half-step-down targets, string-mode cents vs chosen string, note stays nearest, toggle clears, switch updates next reading, default standard, +1,200 cents pinned at needle 1 in `assets/test/tuner_model.test.ts` and `assets/test/tuner_controller.test.ts`
- [X] T035 [P] [US3] Render tests: six chips ordered 6→1 with `aria-label` "String {number}, {note}", `aria-pressed`, flat spelling in half-step down in `assets/test/practice_render.test.ts`

### Implementation for User Story 3

- [X] T036 [US3] Add `chooseString(n)` toggle and string-mode reference in `assets/js/practice/tuner.ts` (uses `stringTarget`; `string` reset per data-model.md `Tuner state`) (depends on T022)
- [X] T037 [US3] Render `tuner-strings` group (`role="group"`, `aria-label` `tuner.strings_label`) and chips `tuner-string-{n}` visible in `start`/`starting`/`listening`, 44×44 minimum, selected = `bg.selected` + accent border, in `assets/js/practice/render.ts`, with chip click wiring in `assets/js/practice/engine.ts`; styles in `assets/css/app.css` (depends on T036)
- [X] T038 [US3] Browser test US3-1…5 (Drop D chip, string-mode pinned needle, toggle) in `e2e/tests/practice-tuner.spec.ts`

**Checkpoint**: Tuning-aware string mode works independently

---

## Phase 6: User Story 4 - Problems with the microphone or the sound (Priority: P2)

**Goal**: Four distinct error messages with "Try again", disconnection handling, noise → no note, ambient-sound notice; the rest of the session keeps working.

**Independent Test**: Reject with each `DOMException` name → matching message + retry; end the track → start state with disconnection notice; run the metronome while listening → ambient notice.

### Tests for User Story 4

- [X] T039 [P] [US4] Tests for `classify` (NotAllowed/Security → denied; NotFound/Overconstrained/TypeError/other → missing; NotReadable/Abort/context stuck → in_use; missing APIs/`addModule` reject → unsupported) in `assets/test/tuner_controller.test.ts`
- [X] T040 [P] [US4] Controller tests: retry reopens the microphone, `onEnded` → `start` + `notice = "disconnected"` with no auto-restart, `setAmbient` only visible while listening in `assets/test/tuner_controller.test.ts`
- [X] T041 [P] [US4] Render tests for `tuner-error` (`role="alert"`, per-error title/text), `tuner-retry`, `tuner-disconnected`, `tuner-ambient`, no chips in `error` in `assets/test/practice_render.test.ts`; engine ambient wiring (`metronome.on || mediaPlaying`) in `assets/test/practice_engine.test.ts`

### Implementation for User Story 4

- [X] T042 [US4] Implement failure handling (`error` phase and cause, release of anything opened), disconnection notice, `setAmbient` in `assets/js/practice/tuner.ts` (depends on T022)
- [X] T043 [US4] Render error notices, `tuner-retry`, `tuner-disconnected`, `tuner-ambient`; move focus to `tuner-retry` on error in `assets/js/practice/render.ts` and `assets/js/practice/engine.ts` (depends on T042)
- [X] T044 [US4] Wire `tuner.setAmbient(metronome.on || mediaPlaying)` on metronome start/stop and `Material.onPlayback` in `assets/js/practice/engine.ts` (research R-11; depends on T042)
- [X] T045 [US4] Browser tests US4-1…7 (each error, timer and metronome still usable, noise shows "Play one string at a time", ambient notice appears/disappears, disconnect) in `e2e/tests/practice-tuner.spec.ts`

**Checkpoint**: All failure modes covered; session never stalls

---

## Phase 7: User Story 5 - Tuner available from the plan block's tools (Priority: P2)

**Goal**: The well appears only for blocks whose tools include `tuner`, after the metronome and before the recorder.

**Independent Test**: Blocks with and without the tool; tool order `["recorder","tuner","metronome"]` renders metronome, tuner.

- [X] T046 [P] [US5] Tests: `toolWells` order/filtering, `tuning` mapping with absent and unknown values in `assets/test/practice_session.test.ts`; well presence/absence and order in `assets/test/practice_render.test.ts`
- [X] T047 [US5] Browser test US5-1/2 (well after metronome, absent without the tool) in `e2e/tests/practice-tuner.spec.ts`; adjust `toolWells`/`renderToolsColumn` in `assets/js/practice/session.ts` / `assets/js/practice/render.ts` only if T046 reveals gaps

**Checkpoint**: All user stories independently functional

---

## Phase 8: Polish & Cross-Cutting Concerns

- [X] T048 [P] Accessibility browser spec (axe clean, keyboard order, `aria-pressed`, polite live region, reduced-motion needle jump) in `e2e/tests/practice-tuner-a11y.spec.ts`
- [X] T049 [P] Layout browser spec (320 and 1440: 44-point targets, no horizontal overflow, equal well height across states) in `e2e/tests/practice-tuner-layout.spec.ts`
- [X] T050 Run the design-conformance audit of `/practice` with a tuner block in `e2e/support/conformance.ts`; if two accent fills are counted, add `ACCENT_EXCEPTIONS["/practice"]` and record the deviation in `docs/system-design/06-screens.md` (research R-13)
- [X] T051 Document new tuner variants/states (compact start, Stop, four errors, disconnection, ambient notice, string toggle) in `docs/system-design/03-domain-components.md` §9 and the frequency format in `docs/system-design/04-patterns.md` §5.3 (row marked client-only: `formatFrequency`, no server twin, per plan.md Complexity Tracking); record the tuner as built in `docs/system-design/06-screens.md`: the `/practice` row's states and deviations (the undrawn tuner states above, versus `session.png` and `states.png`) and the Practice session entry of §3 (after T050, same file)
- [X] T052 Verify the metronome timing spec still passes (`e2e/tests/practice-metronome-timing.spec.ts`) with the tuner listening alongside
- [X] T053 Run `quickstart.md` § 1 automated checks, then `mix precommit`, and fix any pending issue

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (1)** → none; **Foundational (2)** → after Setup (T003 needed only by e2e tasks); blocks all stories
- **US1 (3)** → after Foundational; **US2 (4)**, **US3 (5)**, **US4 (6)** → after US1's controller/render (T022, T024, T025) since they extend the same modules; **US5 (7)** → after US1
- **Polish (8)** → after desired stories

### Within Stories

- Tests can be written first and should fail; model → controller → render → engine → e2e
- Tasks touching the same file (`tuner.ts`, `render.ts`, `engine.ts`, `practice-tuner.spec.ts`) are sequential across stories

### Parallel Opportunities

- Setup T001–T003; Foundational T005–T014 (different files); US1 tests T017–T020; US3/US4 test tasks; Polish T048, T049

## Parallel Example: Foundational

```bash
Task: "Theory additions in assets/js/music/theory.ts"        # T006
Task: "formatFrequency in assets/js/i18n/format.ts"          # T008
Task: "MPM detector in assets/js/practice/pitch.ts"          # T012
Task: "Worklet source in assets/js/practice/tuner_worklet.ts" # T013
Task: "Explained flag in assets/js/practice/tuner_explained.ts" # T014
```

## Implementation Strategy

### MVP First (US1)

1. Setup → Foundational → US1; validate with the fake microphone (flag pre-set)
2. Add US2 (explanation/permission, required for a shippable privacy story — both are P1)
3. Then US3 → US4 → US5 → Polish

### Incremental Delivery

Each story adds behavior without breaking earlier ones; real-device latency/accuracy and picture comparison remain pre-merge manual verification (`quickstart.md` § 3), not tasks.

## Notes

- Constrained fields cite `data-model.md` entities rather than restating rules; nothing here narrows them.
- No migration or new stored data; the only server change is T004.
- Commit after each task or logical group.

### Pre-merge manual verification (operator, not tasks)

- Real-device latency: pluck → visible reading under 200 ms, filmed at 240 fps on one desktop and one phone (quickstart.md § 3); record the result in the PR description.
- Real-guitar accuracy spot check against a reference tuner on all six strings in standard tuning (quickstart.md § 3); record the result in the PR description.
- Picture comparison of `/practice` with a tuner block at 1440 and 320 points against `docs/system-design/screens/session.png` and `states.png`, both themes (quickstart.md § 3); record the result in the PR description.
