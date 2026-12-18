---

description: "Task list for Note Reader (feature 101, GitHub issue #104)"
---

# Tasks: Note Reader

**Input**: Design documents from `/specs/046-feat-practice-note-reader-leitor/`

**Prerequisites**: plan.md, spec.md, research.md (R-01…R-18), data-model.md, contracts/
(`note-reader-engine.md`, `ui-note-reader.md`, `server-tool.md`), quickstart.md

**Tests**: INCLUDED. The spec requires automated verification (FR-009 accuracy, FR-010 latency,
SC-001…SC-009), and plan.md R-17 lists the Vitest, ExUnit and Playwright files. Each story writes its
tests first and sees them fail before implementing.

**Organization**: Tasks are grouped by user story. The server tool value, the detector ceiling, the
music-theory helpers, the catalog and the formatters are shared by every story and sit in Phase 2.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependency on an unfinished task)
- **[Story]**: User story of spec.md (US1…US6)
- Paths are relative to the repository root. `data-model.md` citations name the entity and field
  that carry the rule; the canonical rule is not repeated here.

## Path Conventions

- Server: `lib/fretmonk/`, `lib/fretmonk_web/`, `priv/repo/migrations/`, `test/fretmonk/`
- Client engine: `assets/js/` (practice in `assets/js/practice/`), tests in `assets/test/`
- Browser tests: `e2e/tests/`, helpers in `e2e/support/`
- Design system: `docs/system-design/`

## Test commands (targeted only)

- Server: `mix test <files>`
- Client: `npm --prefix assets test -- <pattern>` and `npm --prefix assets run typecheck`
- Browser: `npm --prefix e2e run test:only -- <pattern>`. **Never** use plain
  `npm --prefix e2e test -- <pattern>`. The full suite runs once, in the last task (T067).

## Shared-file note

`assets/js/practice/note_reader.ts`, `render.ts`, `engine.ts`, `app.css` and
`e2e/tests/practice-note-reader.spec.ts` are extended by several stories. Tasks that touch the same
file are NOT marked [P] against each other; run them in task order.

---

## Phase 1: Setup

**Purpose**: Confirm the starting point before anything changes.

- [X] T001 Confirm the baseline is green before editing: run `mix test test/fretmonk/plans/tool_test.exs test/fretmonk/publications/snapshot_test.exs`, then `npm --prefix assets test -- tuner_pitch recorder_controller practice_engine practice_session` and `npm --prefix assets run typecheck`. Note any pre-existing failure in the PR description; do not fix unrelated failures.

---

## Phase 2: Foundational (Blocking Prerequisites)

**Purpose**: The value, constraint, detector ceiling, theory helpers, catalog, formatters and session
key that every story uses.

**⚠️ CRITICAL**: No user story work can begin until this phase is complete.

### Server value

- [X] T002 Add `:note_reader` after `:recorder` to `@values`, `@settable` and `@readable` in `lib/fretmonk/plans/tool.ex`, per `contracts/server-tool.md` §1 and `data-model.md` `Block tool value` (`Plans.Tool` `@values`, `@settable`, `@readable`). `cast_settable("note_reader")` must return `{:ok, :note_reader}`; unknown strings stay `:error`.
- [X] T003 Generate the migration with `mix ecto.gen.migration allow_note_reader_tool`, then fill `priv/repo/migrations/<timestamp>_allow_note_reader_tool.exs`: `up` drops and recreates `plan_blocks_tools_valid` with the five values; `down` first runs `UPDATE plan_blocks SET tools = array_remove(tools, 'note_reader') WHERE 'note_reader' = ANY(tools)` and then recreates the four-value constraint (data-model.md `Block tool value` constraint `plan_blocks_tools_valid`; `contracts/server-tool.md` §2). Leave `gallery_plan_blocks_tools_valid` unchanged. Run `mix ecto.migrate`.
- [X] T004 [P] Add `note_reader` to the tools allow-list (`~w(metronome tuner fretboard_scales recorder)`, near line 868) in `lib/fretmonk_web/controllers/test_support_controller.ex` so Playwright can seed Note Reader blocks.
- [X] T005 [P] Extend `test/fretmonk/plans/tool_test.exs` (values, `cast_settable("note_reader")`, `readable/1` keeps and orders it after `recorder`) and `test/fretmonk/plans/constraints_test.exs` (inserting a block with `note_reader` passes `plan_blocks_tools_valid`; an unknown value still fails; the team gallery constraint still rejects it). Depends on T002 and T003.

### Detector, theory, catalog, formatters, session key

- [X] T006 [P] Add the optional `maxHz = MAX_HZ` third parameter to `detectPitch` in `assets/js/practice/pitch.ts`; only the `pitched` test uses it. Export nothing else new; the tuner's call sites stay two-argument (`contracts/note-reader-engine.md` §1, research R-01). Extend `assets/test/tuner_pitch.test.ts`: 1,000 Hz default ceiling unchanged; with `maxHz = 1400`, D6 (1,174.66 Hz), E6 (1,318.51 Hz) and 1,400 Hz read within 3 cents; 1,450 Hz and 65 Hz read unpitched; D2 (73.42 Hz) reads.
- [X] T007 [P] Add `accidental(pc, spelling)` and `octaveOf(midi)` to `assets/js/music/theory.ts` per `contracts/note-reader-engine.md` §2 (`octaveOf` follows `data-model.md` `Note reading.octave`; C4 = 60). Extend `assets/test/music_theory.test.ts`: octave changes at C (59 → 3, 60 → 4), flat and sharp spellings for all five accidental pitch classes.
- [X] T008 [P] Add every key of `contracts/ui-note-reader.md` §4 to `assets/js/i18n/locales/en-US.json` and `assets/js/i18n/locales/pt-BR.json`: `practice.tool.note_reader`, `plan.block.note_reader`, all `note_reader.*` keys including `show_solfege`, `solfege.c`…`solfege.b`, the plural `cents`, and the four error title/text pairs copied from the tuner's wording (`tuner.denied.*`, `tuner.missing.*`, `tuner.in_use.*`, `tuner.unsupported.*`). Run `npm --prefix assets test -- catalog` for parity.
- [X] T009 [P] Mirror the same keys in `docs/system-design/strings.en-US.json` and `docs/system-design/strings.pt-BR.json` (parity is checked by `catalog.test.ts`). Depends on T008.
- [X] T010 Add `formatNoteName`, `formatSolfegeName`, `formatCents` and `showsSolfege` to `assets/js/i18n/format.ts` per `contracts/note-reader-engine.md` §4 and `contracts/ui-note-reader.md` §5. `formatCents` writes `+`, `−` (U+2212) or no sign at 0 over the absolute value, with the plural catalog key (data-model.md `Note reading.rounded`). `showsSolfege` reads the catalog flag `note_reader.show_solfege`, never a language code (research R-10). Reuse `formatFrequency`. Extend `assets/test/format.test.ts`: `E2`, `E♭2`, `D♯3`; `Mi 2`, `Mi♭ 2`, `Ré♯ 3`; `+20 cents`, `−20 cents`, `0 cents`; all seven solfege syllables and their accidentals in every octave 1…6 (SC-008); `82,4 Hz` in pt-BR. Depends on T007 and T008.
- [X] T011 Add `"note_reader"` after `"recorder"` to `ToolKey`, `TOOL_ORDER` and `BUILT_TOOLS` in `assets/js/practice/session.ts` (`contracts/note-reader-engine.md` §7); add no exercise or owner filter in `toolWells`. Extend `assets/test/practice_session.test.ts`: order is metronome, tuner, recorder, note_reader; a block with no exercise still gets the Note Reader well (FR-003).
- [X] T012 [P] Check `e2e/support/practice.ts`, `e2e/support/plans.ts` and `e2e/support/microphone.ts`: let the seed helpers accept `"note_reader"` in `tools` where the type lists tool names, and confirm the fake microphone can produce 70–1,400 Hz and silence (extend `setMicFrequency` limits only if it clamps). Add no other helper yet.

**Checkpoint**: Foundation ready. Run `mix test test/fretmonk/plans`, `npm --prefix assets test -- tuner_pitch music_theory format catalog practice_session` and the typecheck, then start the user stories.

---

## Phase 3: User Story 1 - See which note I am playing, with its octave (Priority: P1) 🎯 MVP (with US3 and US6)

**Goal**: A block with Note Reader shows the played note with octave, frequency, cents and (pt-BR)
solfege, clears after 1 s of silence, and reads in under 200 ms.

**Independent Test**: Seed a plan whose block has `note_reader`; with the fake microphone already
allowed, press Start, play 82.41 Hz, 440 Hz, 261.63 Hz, ±20 cents of A3, 1,175 Hz, 65 Hz and 1,450 Hz
and check the display for each, in both languages. The first-use explanation is covered by US3; until
then the controller starts in the `start` phase.

### Tests for User Story 1 ⚠️ (write first, see them fail)

- [X] T013 [P] [US1] Create `assets/test/note_reader_model.test.ts` with the `noteReadingFor` cases: 82.41 Hz → E2, 0 cents; 440 Hz → A4; 261.63 Hz → C4; 261.0 Hz → C4 at −4 cents; 1,174.66 Hz → D6; A3 ×2^(±20/1200) → A3, ±20; `-0` becomes `0`; `rounded` stays within −50…+50 (data-model.md `Note reading.rounded`); flat versus sharp `spelling`; error under 3 cents at 70, 73.42, 82.41, 261.63, 440, 1,174.66, 1,318.51 and 1,400 Hz (FR-009, SC-001).
- [X] T014 [P] [US1] Create `assets/test/note_reader_controller.test.ts` with the US1 cases, using the fake microphone factory from `assets/test/support`: start → `starting` → `listening` on the press; hops feed `detectPitch` with `maxHz = 1400`; a pitched signal emits an `onReading` with the right note, frequency and cents; 65 Hz and 1,450 Hz emit no reading; a reading clears 1,000 ms of audio time after the last pitched hop; readings reach `onReading` at most once per animation frame; the audio clock is the received sample count (research R-03).
- [X] T015 [P] [US1] Create `assets/test/note_reader_latency.test.ts` (model it on `assets/test/tuner_latency.test.ts`): a synthetic pluck produces the first reading within 200 ms of audio time at 44.1 kHz and 48 kHz (FR-010, SC-002, research R-05).
- [X] T016 [P] [US1] Extend `assets/test/practice_render.test.ts` for `renderNoteReaderPanel` in the `start`, `starting` and `listening` phases: the section `#note-reader` with `data-phase` and `data-has-reading`, `output#note-reader-note` showing `—` with `note-reader-note-empty` when empty, `p#note-reader-detail` hint, `p#note-reader-solfege` rendered only when `showsSolfege()`, `button#note-reader-start` (class `secondary-button`) and `button#note-reader-stop` (class `outline-button`), and `paintNoteReaderReading` writing `E2`, `82.4 Hz · 0 cents` in place (`contracts/ui-note-reader.md` §2).

### Implementation for User Story 1

- [X] T017 [US1] Create `assets/js/practice/note_reader_model.ts` with `NOTE_READER_MAX_HZ = 1400`, the `NoteReading` type and `noteReadingFor(frequency, at, spelling)` per `contracts/note-reader-engine.md` §3 and `data-model.md` `Note reading` (`midi`, `pc`, `octave`, `cents`, `rounded`, `spelling`, `at`). Use `nearestMidi`, `midiFrequency` and `octaveOf` from `music/theory.ts`. Pure and DOM-free. Makes T013 pass.
- [X] T018 [US1] Create `assets/js/practice/note_reader.ts`: the `NoteReader` class with `NoteReaderDeps`, `viewState()`, `setSpelling`, `start()` (synchronous from the press handler), `stop()`, `reset()`, `onChange`, `onReading` and `destroy()` per `contracts/note-reader-engine.md` §5. Reuse `openMicrophone` (`microphone.ts`), `detectPitch` with `NOTE_READER_MAX_HZ`, and the tuner's `ReadingTracker` (median of three, 1,000 ms hold) from `tuner_model.ts`. Slide a 2,048-sample window by each hop; derive `audioMs` from the received sample count; schedule the reading paint at most once per animation frame via `deps.frame`. Use the `attempt` counter so a start that resolves after `stop`/`reset`/`destroy` closes the microphone it got. Phases for this story: `start`, `starting`, `listening` (the `explain` and `error` phases come in US3 and US4). No `pushEvent`, outbox, `fetch` or IndexedDB call. Makes T014 and T015 pass.
- [X] T019 [US1] Add `renderNoteReaderPanel(state)` and `paintNoteReaderReading(root, reading, state)` to `assets/js/practice/render.ts` (extend `BuiltTool` with `"note_reader"`, section `#note-reader`, `aria-labelledby="practice-tool-note_reader-heading"`, the display block and the start/stop buttons per `contracts/ui-note-reader.md` §2), and render the new well after the recorder's in the "Block tools" card with heading `practice.tool.note_reader`. Include the always-present `p#note-reader-announce` (`role="status"`, `aria-live="polite"`, visually hidden) but leave it empty until US2. The note is an `<output>` without `aria-live`. Only changed nodes are written per paint. Makes T016 pass.
- [X] T020 [US1] Add the `.note-reader*` rules to `assets/css/app.css` with `--fm-*` tokens only, per `contracts/ui-note-reader.md` §6: panel with minimum height `--note-reader-panel-measure` in every phase, note in `--fm-font-size-numeral` 700 tabular, empty dash in `--fm-color-text-tertiary`, solfege line 16/500 secondary, detail line 13 tertiary tabular, full-width 48-point buttons, no transition under `prefers-reduced-motion`. No raw color, size or duration values (Principle VIII). Add a token to `docs/system-design/tokens.json` first only if one is truly missing.
- [X] T021 [US1] Wire the controller into `assets/js/practice/engine.ts`: add `noteReader?: NoteReader` to `EngineDeps`; construct it with the shared `ExplainedFlag`; subscribe `onChange` → `refreshNoteReader()` (redraw keeping focus, as the tuner does) and `onReading` → `paintNoteReader()`; route clicks on `note-reader-start` and `note-reader-stop`; move focus to `#note-reader-stop` after Start and to `#note-reader-start` after Stop; set `panels.note_reader` in `toolsView()`; call `noteReader.setSpelling(spellingFor(block.tuning))` where the engine already calls `tuner.setTuning`; call `noteReader.destroy()` in `destroy()` (`contracts/note-reader-engine.md` §8). Extend `assets/test/practice_engine.test.ts` for the start/stop clicks, the focus targets, the spelling per block tuning (half-step down → flats, standard, drop D, no exercise → sharps; FR-007) and `destroy`.
- [X] T022 [US1] Create `e2e/tests/practice-note-reader.spec.ts` with the US1 flows against the fake oscillator microphone: seed a plan with a `note_reader` block (flag already accepted), press Start, check `#note-reader-note`, `#note-reader-detail` for 82.41 Hz (`E2`, `82.4 Hz · 0 cents`), 440 Hz (`A4`), 261.63 Hz (`C4`), +20 and −20 cents of A3, ~1,175 Hz (`D6`), the `—` state, clearing after 1 s of silence, 65 Hz and 1,450 Hz showing no note, pt-BR second line `Mi 2` and `82,4 Hz`, half-step-down flats (`E♭2`, `Mi♭ 2`) and a block with no exercise. Run `npm --prefix e2e run test:only -- practice-note-reader`.

**Checkpoint**: US1 works with the explanation pre-accepted: `npm --prefix assets test -- note_reader practice_render practice_engine` and the e2e spec pass.

---

## Phase 4: User Story 3 - First-time explanation and shared microphone permission (Priority: P1)

**Goal**: The explanation shows before any microphone request, is shared with the tuner and recorder
in both directions, and the microphone opens only on a press.

**Independent Test**: On a fresh profile, open Note Reader: the explanation shows and no microphone
request was made. Press "Allow microphone": the flag is stored and listening starts. Open the tuner
on another block: no explanation; and the reverse order.

### Tests for User Story 3 ⚠️

- [X] T023 [P] [US3] Extend `assets/test/note_reader_controller.test.ts`: with no flag the phase is `explain` and the fake microphone factory has not been called; `allow()` marks the shared `ExplainedFlag` and then starts; with the flag set the phase is `start` and nothing opens until `start()`; a flag marked by another consumer (tuner or recorder) moves `explain` to `start` at once; `stop()` releases the microphone and returns to `start`; a new controller never restarts by itself; the only storage write is the flag (FR-004, FR-016, FR-018; `data-model.md` §5, §6).
- [X] T024 [P] [US3] Extend `assets/test/practice_render.test.ts` for the `explain` phase: `span.hero-microphone` (aria-hidden), `p#note-reader-explanation`, `button#note-reader-allow` (class `secondary-button`), and no display block or trail.
- [X] T025 [P] [US3] Extend `assets/test/practice_engine.test.ts`: `note-reader-allow` click calls `noteReader.allow()` and moves focus to `#note-reader-stop`; a flag marked by the tuner or recorder re-renders the Note Reader well from `explain` to `start`; no microphone is requested when the session or block opens.

### Implementation for User Story 3

- [X] T026 [US3] Add the `explain` phase and `allow()` to `assets/js/practice/note_reader.ts`: `idlePhase()` is `explain` until `ExplainedFlag` reports seen and `start` afterwards; subscribe to the flag so an `explain` phase moves to `start` when another tool marks it; `allow()` calls `flag.mark()` then `start()`; `stop()` and `reset()` return to `idlePhase()`. Never open the microphone from `explain` or without a press. Makes T023 pass.
- [X] T027 [US3] Render the `explain` phase in `assets/js/practice/render.ts` per `contracts/ui-note-reader.md` §2 (`.hero-microphone`, `#note-reader-explanation`, `#note-reader-allow`), and wire the `note-reader-allow` click in `assets/js/practice/engine.ts` (`noteReader.allow()`; focus `#note-reader-stop`). Makes T024 and T025 pass.
- [X] T028 [US3] Extend `e2e/tests/practice-note-reader.spec.ts` with the US3 flows: on a fresh profile the explanation shows and no `getUserMedia` call happened; Allow stores `fretmonk:tuner:explained` and listens; reload shows `Start` and no request until pressed; accepting in the tuner skips the explanation in Note Reader and the reverse; Stop and a block change release the microphone and never restart it. Run `npm --prefix e2e run test:only -- practice-note-reader`.

**Checkpoint**: US1 and US3 together deliver a complete first-use journey.

---

## Phase 5: User Story 6 - Plan author enables Note Reader per block (Priority: P1)

**Goal**: The plan editor offers a fourth tool toggle, the value is stored, copied and exported, and
publications do not carry it.

**Independent Test**: Edit a plan block, switch on Note Reader, save, reload, start the session and
check the tool shows for that block only; copy the plan and check it is kept; export data and check
the value is listed; publish and check the snapshot omits it.

### Tests for User Story 6 ⚠️

- [X] T029 [P] [US6] Extend `test/fretmonk/plans_test.exs`: `set_tool` turns `note_reader` on and off and keeps one copy when set twice; `copy_plan` keeps it while still removing `fretboard_scales`; `duplicate_block` keeps it; plans created before the feature are unchanged (no tool added).
- [X] T030 [P] [US6] Extend `test/fretmonk/data_export_test.exs`: a block with `note_reader` lists `"note_reader"` among its tools after `"recorder"`.
- [X] T031 [P] [US6] Extend `test/fretmonk/plans/tool_test.exs` and `test/fretmonk/publications/snapshot_test.exs`: `Tool.publishable(["note_reader", "tuner", "metronome"])` returns `[:metronome, :tuner]`; a snapshot built from a block with all four tools omits `note_reader` in `build`, in the stored-document `readable/1` and in `detail/1`, while the existing assertions that `tuner` and `recorder` survive stay unchanged; toggling `note_reader` does not change the publication fingerprint (research R-12).
- [X] T032 [P] [US6] Extend `assets/test/plan_render.test.ts` and `assets/test/plan_model.test.ts`: `PLAN_TOOL_CHIPS` has four chips; `button#block-note_reader` has `aria-pressed` that follows the block's tools and the label `plan.block.note_reader`; the `set_tool` op accepts `"note_reader"`.

### Implementation for User Story 6

- [X] T033 [US6] Add `Tool.publishable/1` (`readable/1` minus `:note_reader`) to `lib/fretmonk/plans/tool.ex` per `contracts/server-tool.md` §1, and use it in place of `Tool.readable` at the three places in `lib/fretmonk/publications/snapshot.ex` (block builder near line 88, `tools/1` near line 229, `detail/1` near line 247). Do not change the tuner or recorder publication behavior (research R-12). Makes T031 pass.
- [X] T034 [P] [US6] Add `"note_reader"` to `PLAN_TOOL_CHIPS` in `assets/js/plan/render.ts` (chip id `block-note_reader`, after `block-recorder`) and to the `set_tool` union in `assets/js/plan/model.ts` (`contracts/note-reader-engine.md` §9). The server channel needs no change. Makes T032 pass.
- [X] T035 [US6] Extend `e2e/tests/plan-block.spec.ts`: the tools group offers four chips (update the existing "metronome, tuner and recorder" test), `#block-note_reader` toggles, persists across reload and is kept in a copied plan; the practice session shows the Note Reader well only for the block that has it. Run `npm --prefix e2e run test:only -- plan-block`.

**Checkpoint**: The tool can be enabled, reached and persisted. Run `mix test test/fretmonk/plans_test.exs test/fretmonk/data_export_test.exs test/fretmonk/publications/snapshot_test.exs test/fretmonk/plans/tool_test.exs`.

---

## Phase 6: User Story 2 - Follow a short trail of the notes I just played (Priority: P2)

**Goal**: A labeled trail shows the last 8 distinct stable notes, oldest to newest, and a stable note
is announced once.

**Independent Test**: Play ten different notes with a pause on each, vibrato on one and a slide
between two: the trail holds the last 8 stable notes, with no passing notes, no repeat of the newest
entry, `A2 B2 A2` kept in full, and it is cleared on stop.

### Tests for User Story 2 ⚠️

- [X] T036 [P] [US2] Extend `assets/test/note_reader_model.test.ts` with `StableNoteTracker` and `NoteTrail`: a note becomes stable after 150 ms on the same `midi` (data-model.md `Stable note candidate`: STABLE_MS), a change of note before 150 ms restarts the count, cents movement inside the same note does not restart it, a long hold reports once, `null` drops the candidate; `NoteTrail.add` ignores a note equal to the newest entry, adds a note equal to an older entry (`A2 B2 A2`), adds `A2` then `A3`, caps at 8 (data-model.md `Note trail`: TRAIL_SIZE) dropping the oldest, `clear()` empties it, `entries` is a read-only copy. Include SC-003 sequences with vibrato, slides and repeated notes.
- [X] T037 [P] [US2] Extend `assets/test/note_reader_controller.test.ts`: a stable note is added to the trail and notifies `onChange` once; passing notes (under 150 ms) never enter it; the same note is announced only when it differs from the last announced note; `stop()`, `reset()`, `destroy()` clear the trail and `announced`; a reading cleared by silence leaves the trail intact (US2-8); the trail renders with the current spelling after a spelling change.
- [X] T038 [P] [US2] Extend `assets/test/practice_render.test.ts`: `ol#note-reader-trail` has `aria-label` from `note_reader.trail_label` and one `li.note-reader-trail-entry` per entry, oldest first, text from `formatNoteName`; `#note-reader-announce` holds the main line, plus `", "` and the solfege line when `showsSolfege()`, and nothing else writes to it.

### Implementation for User Story 2

- [X] T039 [US2] Add `STABLE_MS = 150`, `TRAIL_SIZE = 8`, `StableNoteTracker` and `NoteTrail` to `assets/js/practice/note_reader_model.ts` per `contracts/note-reader-engine.md` §3 and `data-model.md` (`Stable note candidate`: candidate, since, committed; `Note trail`: entries). Pure and DOM-free. Makes T036 pass.
- [X] T040 [US2] Extend `assets/js/practice/note_reader.ts` per the per-hop steps 5–6 of `contracts/note-reader-engine.md` §5: push each reading into `StableNoteTracker`; on a stable note call `trail.add`, and when it differs from `announced` set `announced` and notify `onChange`; clear the tracker, trail and `announced` on `stop()`, `reset()` and `destroy()`; expose the trail and `announced` through `viewState()` (`trail` holds `midi` numbers, `data-model.md` §6). Makes T037 pass.
- [X] T041 [US2] Render the trail and the announcement in `assets/js/practice/render.ts`: `ol#note-reader-trail` in the `start`, `starting` and `listening` phases (empty when there are no entries), kept visible after a reading clears; write `#note-reader-announce` only from the stable-note announcement. Add `.note-reader-trail` and `.note-reader-trail-entry` rules to `assets/css/app.css` per `contracts/ui-note-reader.md` §6 (tokens only, entries wrap, newest entry not color-coded). Makes T038 pass.
- [X] T042 [US2] Extend `e2e/tests/practice-note-reader.spec.ts` with the US2 flows: hold `A2`, `B2`, `A2` 150 ms or longer → trail `A2 B2 A2`; a slide through several frequencies adds no passing notes; `A2` then `A3` adds both; a ninth distinct note keeps 8; the trail stays after silence and clears after Stop and after a block change; `#note-reader-announce` changes once per stable note. Run `npm --prefix e2e run test:only -- practice-note-reader`.

**Checkpoint**: US2 works on top of US1; the trail never exceeds 8 and never repeats the newest entry.

---

## Phase 7: User Story 4 - Problems with the microphone or the sound (Priority: P2)

**Goal**: Each failure says what happened and what to do, the ambient notice shows while the
metronome or media plays, a disconnection stops listening, and the rest of the session keeps working.

**Independent Test**: Deny permission, simulate no microphone, microphone in use, unsupported browser
and a disconnection; start the metronome while listening. Check each message and that other tools stay
usable.

### Tests for User Story 4 ⚠️

- [X] T043 [P] [US4] Extend `assets/test/note_reader_controller.test.ts`: `denied`, `missing`, `in_use` and `unsupported` open failures set phase `error` with that cause and no reading or trail; `start()` from `error` retries; a track `ended` event releases the microphone, sets `notice = "disconnected"` and phase `start`, and never restarts; `setAmbient(true)` is visible only while listening and `false` clears it; `error` and `notice` clear on the next start and on `reset()`; no other tool state is touched.
- [X] T044 [P] [US4] Extend `assets/test/practice_render.test.ts`: `div#note-reader-error.notice.notice-error[role=alert][data-cause]` with `note_reader.<cause>.title` and `.text` and `button#note-reader-retry`; `p#note-reader-disconnected.notice.notice-neutral[role=status]` in the `start` phase; `p#note-reader-ambient.notice.notice-neutral` only while listening.
- [X] T045 [P] [US4] Extend `assets/test/practice_engine.test.ts`: `syncAmbient()` feeds `noteReader.setAmbient(metronome.on || mediaPlaying)` and never stops the playback; focus change calls `noteReader.reset()`; `pagehide` and the session summary call `noteReader.stop()`; `note-reader-retry` restarts and moves focus to `#note-reader-stop`; a new error moves focus to `#note-reader-retry`.

### Implementation for User Story 4

- [X] T046 [US4] Extend `assets/js/practice/note_reader.ts`: map the microphone factory's failures to `MicError` (`denied`, `missing`, `in_use`, `unsupported`) the way `tuner.ts` does; add the `error` phase, `notice = "disconnected"` on the track `ended` path, `setAmbient`, and clearing of `error` and `notice` on the next start and on `reset()`. Makes T043 pass.
- [X] T047 [US4] Render the error, disconnection and ambient states in `assets/js/practice/render.ts` per `contracts/ui-note-reader.md` §2 and wire them in `assets/js/practice/engine.ts`: `note-reader-retry` click, `syncAmbient()`, `noteReader.reset()` plus `setSpelling` in `syncMetronomeFocus()`, `noteReader.stop()` in `onPageHide` and when the summary shows, and the focus rules of `contracts/ui-note-reader.md` §3. Makes T044 and T045 pass.
- [X] T048 [US4] Extend `e2e/tests/practice-note-reader.spec.ts` with the US4 flows using the fake microphone's failure modes: denied, missing, in use and unsupported each show the cause and "Try again" while the timer, metronome and other tools keep working; noise and unpitched sound show no note and add nothing to the trail; the ambient notice appears with the metronome and with a playing clip or audio and disappears when it stops, without stopping the playback; a disconnection shows the message and does not restart. Run `npm --prefix e2e run test:only -- practice-note-reader`.

**Checkpoint**: Every failure case is handled in the well; the session never stalls (Principle I).

---

## Phase 8: User Story 5 - One microphone tool listens at a time (Priority: P2)

**Goal**: Starting the tuner, the recorder or Note Reader stops any other microphone tool, with no
error shown and a displaced recording kept.

**Independent Test**: On a block with all three tools, start each in turn and check that the previous
one stopped cleanly, and that a displaced recording is offered as if "Stop recording" was pressed.

### Tests for User Story 5 ⚠️

- [X] T049 [P] [US5] Extend `assets/test/practice_engine.test.ts` with three-way arbitration (research R-06, SC-006): Note Reader start stops a listening tuner and calls `recorder.interrupt()`; tuner allow/start/retry stops Note Reader and clears its trail; `startRecording` stops Note Reader; exactly one tool listens after every start in every order; no error state in the displaced tool.
- [X] T050 [P] [US5] Update `assets/test/recorder_controller.test.ts` for the rename of `Take.endedBy` `"tuner"` → `"displaced"` and assert a recording interrupted by Note Reader is kept for review.

### Implementation for User Story 5

- [X] T051 [P] [US5] Rename the `Take.endedBy` value `"tuner"` to `"displaced"` in `assets/js/practice/recorder.ts` and in every reference found with `grep -rn '"tuner"' assets/js/practice` that concerns `endedBy` (the value is client-only and never stored; `contracts/note-reader-engine.md` §6). Behavior of `interrupt()` is unchanged. Makes T050 pass.
- [X] T052 [US5] Add the arbitration to `assets/js/practice/engine.ts` per `contracts/note-reader-engine.md` §8: the existing tuner allow/start/retry handlers also call `noteReader.stop()`; `startRecording` also calls `noteReader.stop()`; the Note Reader allow/start/retry handlers call `tuner.stop()` and `recorder.interrupt()` before starting. Displaced tools keep focus on the pressed control. Makes T049 pass.
- [X] T053 [US5] Extend `e2e/tests/practice-note-reader.spec.ts` with the US5 flows on a block with the tuner, recorder and Note Reader: tuner → Note Reader → recorder → Note Reader in turn, each time exactly one tool in its `listening` or `recording` state, no error notice, Note Reader trail empty after displacement, and the displaced take available in the recorder's review. Run `npm --prefix e2e run test:only -- practice-note-reader practice-tuner practice-recorder`.

**Checkpoint**: All six stories work independently and together.

---

## Phase 9: Polish & Cross-Cutting Concerns

**Purpose**: Accessibility, layout, privacy and offline specs, design-system records, conformance
audit and final gates.

### Browser specs

- [X] T054 [P] Create `e2e/tests/practice-note-reader-a11y.spec.ts` (model on `practice-tuner-a11y.spec.ts`): axe finds no violation in every phase; one polite `role="status"` live region that changes once per stable note and never for frequency, cents or clearing (FR-020); the trail is a labeled `ol`; all controls reachable by keyboard with visible focus, accessible names and 44-point targets; the cents direction is readable from the text sign; reduced motion plays no animation. Run `npm --prefix e2e run test:only -- practice-note-reader-a11y`.
- [X] T055 [P] Create `e2e/tests/practice-note-reader-layout.spec.ts` (model on `practice-tuner-layout.spec.ts`): no horizontal overflow from 320 to 1920 points in every phase and in both languages, the trail wraps, and the well keeps a stable height across `explain`, `start`, `listening` and `error` (FR-022, SC-009). Run `npm --prefix e2e run test:only -- practice-note-reader-layout`.
- [X] T056 [P] Create `e2e/tests/practice-note-reader-privacy.spec.ts` (model on `practice-recorder-privacy.spec.ts`): during use no network request, socket frame, `localStorage` or IndexedDB write carries a reading, a note or the trail; the only stored item is `fretmonk:tuner:explained` (FR-018, SC-007). Run `npm --prefix e2e run test:only -- practice-note-reader-privacy`.
- [X] T057 [P] Extend `e2e/tests/practice-offline.spec.ts`: with the session loaded and the network offline, Note Reader starts, reads and keeps its trail. Run `npm --prefix e2e run test:only -- practice-offline`.
- [X] T058 [P] Add `note_reader` to the practice blocks' `tools` (the `WEEK` seed near `e2e/support/conformance.ts:471`, currently `["metronome", "tuner", "recorder"]`) so `/practice` is audited with the well. Run `npm --prefix e2e run test:only -- gallery-conformance-audit design-conformance-layout`. The start button is secondary, so `ACCENT_EXCEPTIONS["/practice"]` stays at 2; fix the well, not the allowance, if the audit fails.

### Design system (Principle VIII, in the same pull request)

- [X] T059 [P] Document the "Note trail entry" small mark in `docs/system-design/02-components.md` §11 (surface `bg.raised`, `border.subtle` 1 point, `radius.md`, 13 weight 600, tabular figures, non-interactive; `contracts/ui-note-reader.md` §6).
- [X] T060 [P] Update `docs/system-design/03-domain-components.md`: §27 "four tools" with the order metronome, tuner, recorder, Note Reader; §29 tools list; and a new §30 "Note Reader" recording the well composition, its phases, DOM ids, focus rules and the secondary Start button (`contracts/ui-note-reader.md` §§1–3, research R-16).
- [X] T061 [P] Update `docs/system-design/04-patterns.md`: §4.4 announcement row (stable note only, no frequency or cents) and three §5.3 format rows (note with octave, solfege note, cents deviation) from `contracts/ui-note-reader.md` §5, citing the client-only formatters.
- [X] T062 [P] Update the `/practice` row of `docs/system-design/06-screens.md` with the Note Reader well and its states, and extend the plan screen note for the fourth chip.

### Final checks

- [X] T063 [P] Run `npm --prefix assets run typecheck` and `npm --prefix assets test` (the whole Vitest suite) and fix any failure introduced by this feature.
- [X] T064 Run `mix precommit` and fix every pending issue (compile warnings, format, credo, tests).
- [X] T065 Walk `quickstart.md` §1 and §2 using only the targeted commands listed there (confirm the migration constraint with the `psql` query in §1) and tick off each row; do not run any extra full-suite pass.
- [X] T066 Add the "Pre-merge manual verification" list from `quickstart.md` §4 to the pull request description as unchecked operator items (real guitar in the three tunings, 200 ms pluck-to-reading measurement, vibrato and slides, VoiceOver and NVDA, visual comparison at 1440 and 320 points in both themes, USB microphone unplug); results are recorded there by the operator and are not tasks.
- [X] T067 **Final gate, run once and last**: `scripts/check.sh` (runs the full Playwright suite once, about 20 minutes). Do not run the full suite anywhere else.

---

## Dependencies & Execution Order

### Phase Dependencies

- **Setup (Phase 1)**: none.
- **Foundational (Phase 2)**: after Setup. **Blocks every story.**
- **US1 (Phase 3)**, **US3 (Phase 4)** and **US6 (Phase 5)** (all P1): start after Phase 2. US3 extends
  files created by US1 (`note_reader.ts`, `render.ts`, `engine.ts`), so run US1 → US3 for the
  client controller. US6 is independent of US1/US3 except that its end-to-end check of the session
  well (T035) needs T019.
- **US2, US4, US5** (P2): after US1. US2, US4 and US5 touch the same client files, so run them in
  order US2 → US4 → US5 when one developer works. US5's recorder rename (T051) and tests are
  independent.
- **Polish (Phase 9)**: after the stories that are in scope.

### Task Dependencies

- T005 needs T002, T003. T009 needs T008. T010 needs T007, T008.
- T017 needs T007. T018 needs T006, T017. T019 needs T010, T018. T021 needs T011, T018, T019.
  T022 needs T004, T012, T020, T021.
- T026 needs T018. T027 needs T019, T021, T026.
- T033 needs T002. T035 needs T019, T034.
- T039 needs T017. T040 needs T018, T039. T041 needs T019, T040.
- T046 needs T018, T026. T047 needs T019, T021, T046.
- T051 is independent. T052 needs T021 and T051.
- T058 needs T004 and T019.

### Within Each Story

- Tests are written first and must fail before the implementation.
- Model → controller → render → engine → browser spec.

### Parallel Opportunities

- Phase 2: after T002 and T003, T004, T006, T007, T008 and T012 run in parallel; T005 and T009 follow
  their prerequisites.
- Within a story, all tests marked [P] (different files or independent test blocks in different
  files) run in parallel. Tests that extend the same file (`note_reader_controller.test.ts`,
  `practice_render.test.ts`, `practice_engine.test.ts`) are only [P] across stories, not inside the
  same editing session.
- US6 server tasks (T029–T031, T033) run in parallel with the US1 client work: they touch different
  files.
- Polish: T054–T062 are independent files and run in parallel.

---

## Parallel Example: Foundational

```text
# After T002 and T003:
Task: "Add maxHz to detectPitch in assets/js/practice/pitch.ts" (T006)
Task: "Add accidental and octaveOf in assets/js/music/theory.ts" (T007)
Task: "Add catalog keys in assets/js/i18n/locales/{en-US,pt-BR}.json" (T008)
Task: "Seed allow-list in lib/fretmonk_web/controllers/test_support_controller.ex" (T004)
```

## Parallel Example: User Story 1 and User Story 6

```text
# Different files, no dependency on each other:
Task: "noteReadingFor tests in assets/test/note_reader_model.test.ts" (T013)
Task: "Controller tests in assets/test/note_reader_controller.test.ts" (T014)
Task: "Latency test in assets/test/note_reader_latency.test.ts" (T015)
Task: "set_tool, copy, duplicate tests in test/fretmonk/plans_test.exs" (T029)
Task: "Export test in test/fretmonk/data_export_test.exs" (T030)
```

---

## Implementation Strategy

### MVP First (US1 + US3 + US6, all P1)

1. Complete Phase 1 and Phase 2.
2. Complete US1 (the reading), then US3 (first-use explanation) and US6 (plan toggle and
   publication rule). A user can then enable the tool, accept the explanation and read notes.
3. **STOP and VALIDATE**: `practice-note-reader` and `plan-block` specs, plus the unit suites.

### Incremental Delivery

1. Foundation → US1 → US3 → US6: MVP (the tool is usable end to end).
2. Add US2 (trail and announcement).
3. Add US4 (failures, ambient notice, disconnection).
4. Add US5 (one microphone tool at a time). Until US5 lands, avoid shipping a block that enables
   both Note Reader and another microphone tool.
5. Polish, design-system records and the final gate.

### Notes

- [P] tasks touch different files with no dependency on an unfinished task.
- The tuner's behavior and its 70–1,000 Hz range must not change; its tests stay green in every
  phase.
- Commit after each task or logical group. Do not contact or modify the GitHub issue;
  the orchestrator closes issue #104 through the pull request.
- Avoid: raw color, size or duration values in CSS, language-code checks for solfege, any write other
  than the shared "explanation seen" flag, and full-suite runs before T067.

### Pre-merge manual verification (operator, not tasks)

- Real guitar on a laptop microphone and on a phone: open strings in standard, drop D (D2) and half-step down (flats), fret 12 of the sixth string, fret 22 and fret 24 of the first string; note and octave correct, deviation within 3 cents of a reference tuner (quickstart.md § 4); record the result in the PR description.
- Pluck-to-reading delay under 200 ms, measured from a screen recording at 60 fps or more (quickstart.md § 4); record the result in the PR description.
- Vibrato and slides on a real guitar: the trail does not fill with passing notes (quickstart.md § 4); record the result in the PR description.
- Screen reader (VoiceOver and NVDA): a stable note is announced once; frequency, cents and clearing are not (quickstart.md § 4); record the result in the PR description.
- Visual comparison of the `/practice` well with the composition in `06-screens.md` and `03-domain-components.md` §30 at 1440 and 320 points, both themes (quickstart.md § 4); record the result in the PR description.
- Unplug a USB microphone while listening: the disconnection message shows and nothing restarts (quickstart.md § 4); record the result in the PR description.
