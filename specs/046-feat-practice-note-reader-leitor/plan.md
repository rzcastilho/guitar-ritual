# Implementation Plan: Note Reader

**Branch**: `feature/046-feat-practice-note-reader-leitor` | **Date**: 2026-12-17 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `/specs/046-feat-practice-note-reader-leitor/spec.md`
(feature 101, GitHub issue #104)

## Summary

Note Reader (pt-BR "Leitor de Notas", key `note_reader`) is a fourth per-block tool. It shows the
note the guitarist plays with its octave (`A2`), the frequency (`110.0 Hz`) and the deviation in
cents (`+20 cents`), plus fixed-do solfege (`Lá 2`) in Portuguese. Below the note it keeps a trail
of the last 8 distinct stable notes.

**Client.** The tool reuses the tuner's audio pipeline instead of forking it: `openMicrophone`
(AudioWorklet, raw capture), the McLeod detector `detectPitch` and the median-of-three
`ReadingTracker`. The detector gains an optional `maxHz` argument. The tuner keeps 1,000 Hz and Note
Reader passes 1,400 Hz. The worst measured error is 0.03 cents up to 1,400 Hz (research R-01).
A new pure model (`note_reader_model.ts`) has three parts:

- `noteReadingFor` names the note: nearest MIDI number, octave = floor(midi / 12) − 1, signed cents.
- `StableNoteTracker` reports a note once it has been stable for 150 ms on the audio clock (sample
  count).
- `NoteTrail` keeps 8 entries and never repeats the newest one.

A new controller (`note_reader.ts`) mirrors the tuner's phases (explain, start, starting, listening,
error), errors, disconnection and ambient notice. The engine arbitrates the microphone across the
three tools: the most recent start wins. The well renders after the recorder and needs no exercise.
Three client-only formatters produce the note, the solfege and the cents.

**Server.** `Plans.Tool` gains `:note_reader`, and a migration widens the `plan_blocks_tools_valid`
check constraint. The test-support seed accepts the value. Community publication snapshots drop the
value. Copy, duplicate, export and the practice payload carry it with no further change, because
they already go through `Tool.readable/1` or copy the whole array.

**Assumptions recorded (headless plan):**

- *Publications drop only Note Reader.* FR-002 says publishing drops Note Reader "as it already does
  not carry the tuner or recorder". That premise is true only for the team gallery, whose constraint
  allows `metronome` only. Community publication snapshots carry the tuner and the recorder today
  (`snapshot_test.exs`). The plan honors the MUST for Note Reader with a new `Tool.publishable/1` and
  leaves the tuner and recorder behavior unchanged.
  - Rejected: carrying Note Reader like the other two tools, which violates FR-002.
  - Rejected: also stripping the tuner and recorder, which changes shipped features 037, 043 and 044
    without a spec (R-12).
- *Audio-clock time.* The 150 ms hold and the 1 s clear are measured by counting received samples,
  not with `performance.now()`. This follows the clarification ("measured on the audio clock") and
  makes the tests deterministic (R-03).
- *Start is a secondary button.* "Start Note Reader" is not accent-filled, so a block with the tuner
  and Note Reader stays inside `/practice`'s recorded allowance of two accent fills. Rejected: copying
  the tuner's accent-filled Start (R-16).
- *Solfege by catalog flag.* The pt-BR-only second line is switched on by a catalog value
  (`note_reader.show_solfege`), not by a language-code check, so a third language decides in its own
  catalog. Rejected: `if (locale === "pt-BR")` (R-10).
- *Recorder `endedBy` rename.* The recorder's internal `Take.endedBy` value `"tuner"` becomes
  `"displaced"`, because the tuner and Note Reader can both displace a recording. It is client-only
  and never stored (R-06).
- *Issue guidance not followed literally.* The issue's suggested artifact folder `specs/046-note-reader/`
  was not used. It also proposed a change to the plan copy query (`plans.ex:470`), which is not
  needed: the query already copies every tool except `fretboard_scales` (R-11). No instruction-like
  text in the issue changed this plan.

## Technical Context

**Language/Version**: The server runs Elixir 1.20 on Erlang/OTP 28, and the client practice engine
is TypeScript 5.9 bundled by esbuild. Node 24 is used. All versions are pinned in `mise.toml`.

**Primary Dependencies**: Phoenix and Phoenix LiveView: the `/practice` page with its
`PracticeSession` hook (`phx-update="ignore"`) and the plan screen. Ecto with PostgreSQL. In the
browser, `getUserMedia`, `AudioContext` and `AudioWorklet`, through the existing
`practice/microphone.ts`. No new Hex or npm package. Oban is in the stack but unused here, because
Note Reader produces no server facts and no background work.

**Storage**: PostgreSQL 18 runs as the Docker Compose service `db` (`compose.yaml`) on
`localhost:5432` with a `pg_isready` healthcheck, so `docker compose up --wait` returns only when the
database accepts connections. `psql`, `pg_dump` and `pg_restore` run via `docker compose exec db`.
Schema change: one migration recreating the check constraint `plan_blocks_tools_valid` with
`note_reader`. On the client, the only stored item is the existing `localStorage` flag
`fretmonk:tuner:explained`. Readings and the trail live in memory only.

**Testing**:

- ExUnit (`mix test`, `mix precommit`): `Tool`, `Plans` (set_tool, copy, duplicate), `Snapshot`
  (publication drop), data export and the constraint.
- Vitest 3 with happy-dom (`npm --prefix assets test`): model, detector ceiling, controller, latency,
  formatters, session, render, engine arbitration, plan chips and catalog parity. It uses the
  existing fake microphone factory.
- Playwright 1.65.2 (`@playwright/test` pinned to the image's version) runs against the production
  build with the fake oscillator microphone (`e2e/support/microphone.ts`). It covers flows, a11y,
  layout, privacy, offline, the plan chip and the `/practice` conformance audit.
- Targeted runs use `npm --prefix e2e run test:only -- <pattern>`. The full suite runs once, last,
  through `scripts/check.sh`.

**Target Platform**: Current desktop and mobile browsers with `getUserMedia` and `AudioWorklet`
(Chromium, Firefox, Safari). Other browsers get the "unsupported" message. The server is one Linux
node.

**Project Type**: Web application: a Phoenix server and a TypeScript client engine in one
repository.

**Performance Goals**:

- A reading appears in under 200 ms of a pluck. The pipeline adds 42.7 ms for the first window, then
  10.7 ms per hop and at most one animation frame (R-05).
- Error under 3 cents from 70 to 1,400 Hz (measured ≤ 0.03 cents, R-01).
- At most one DOM paint per animation frame.
- The metronome's 5 ms guarantee is untouched: Note Reader uses its own `AudioContext`, the same way
  the tuner does.

**Constraints**:

- The microphone opens only on a press (FR-004). Only one microphone tool listens at a time (FR-017).
- No audio, reading or trail leaves the device or is stored (FR-018, Principle IV).
- The tool works offline after load (Principle I).
- Every text comes from the catalog in pt-BR and en-US.
- CSS uses `--fm-*` tokens only.
- Under reduced motion there is no animation.
- The layout has no horizontal overflow from 320 to 1920 points.
- The tuner's 70–1,000 Hz range is unchanged.
- Only the `app.js` and `app.css` bundles are used.

**Scale/Scope**:

- One screen (`/practice`), with one new well that has 5 phases, 4 error variants and 2 notices.
- One plan-screen chip.
- About 3 new TypeScript modules plus wiring in `engine.ts`, `session.ts`, `render.ts`, `pitch.ts`,
  `theory.ts`, `format.ts` and `plan/*`.
- About 35 catalog keys.
- One Elixir module change, one snapshot change, one migration and one test-support line.
- No server load. The target scale (one node, ≤ 1,000 users) is unaffected.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

The initial check and the post-design re-check give the same result: **PASS**. The one deviation
(client-only formatters) is recorded in Complexity Tracking.

- [x] **I. Practice never stalls**
  - Note Reader runs from `app.js` with no network once the session has loaded (R-18).
  - The four microphone errors and the disconnection are handled inside the well, with a cause and a
    fix in words and no error codes. The timer, metronome, material and other tools keep working
    (FR-013, FR-015).
  - Displacement by another tool shows no error (FR-017).
  - No queued facts are produced.
- [x] **II. Durable data on the server, timing and audio on the device**
  - Capture, detection, naming, stability and the trail run in the browser, with no round trip per
    event.
  - The only durable data is the tool setting on the plan block. It is stored on the server through
    the existing owner-checked `set_tool` path.
- [x] **III. Timing and audio accuracy (NON-NEGOTIABLE)**
  - Note accuracy under 3 cents is verified by Vitest at E2, A4, the C4 boundary, D6 and the range
    ends. The measured worst case is 0.03 cents (R-01).
  - The 200 ms reaction is verified by a Vitest latency test on audio time (R-05), plus a documented
    real-device measurement under Pre-merge manual verification.
  - The tuner's limits are unchanged: its default ceiling stays at 1,000 Hz and its tests stay green.
  - The metronome is unaffected (a separate `AudioContext`, as with the tuner).
- [x] **IV. Privacy and untrusted content**
  - Audio, readings and the trail never leave the device or get stored (FR-018). Vitest spies and a
    Playwright request and socket-frame inspection verify this.
  - The tool setting is excluded from community publications (R-12).
  - No user text is introduced.
- [x] **V. Accessible and bilingual by construction**
  - One polite live region announces stable note changes only (FR-020).
  - The trail is a labeled `<ol>`.
  - Native buttons are at least 44 × 44 with visible focus. The cents direction is carried by its
    sign in text, not by color.
  - No animation plays under reduced motion.
  - The layout spec checks 320 to 1920 points.
  - All strings, including the solfege syllables and the pt-BR-only line switch, come from the
    pt-BR and en-US catalogs ([contracts/ui-note-reader.md](contracts/ui-note-reader.md) §4).
- [x] **VI. Agnostic specs, technical decisions in the plan**
  - `spec.md` stays free of technology. All choices are here and follow the stack table.
  - It is the simplest design: it reuses the tuner pipeline and adds no endpoint, table or
    dependency.
- [x] **VII. Autonomous development by default**
  - The autonomous tool builds the feature through specify → clarify → plan → tasks → analyze →
    implement → converge.
  - Every rule here is checkable from `spec.md`, this plan and `tasks.md`.
  - Real-guitar, screen-reader and picture checks go to "Pre-merge manual verification"
    ([quickstart.md](quickstart.md) §4), not to checkbox tasks.
- [x] **VIII. Design system conformance**
  - **Screen and sources.** The screen is `/practice`. Its pictures are `session.png` (the tools
    card) and `states.png` (the tuner states the well mirrors). It builds from:
    - `02-components.md` §1 (buttons), §8 (notices) and §11 (small marks: the new "Note trail
      entry");
    - `03-domain-components.md` §9 (tuner built states), §27 (tools row) and §29 (material and
      tools);
    - `04-patterns.md` §4.2–4.5 and §5.3.
  - **No picture for the well.** Its composition is recorded in a new `03-domain-components.md` §30
    "Note Reader" and in the `/practice` row of `06-screens.md` in the same PR. §27 and §29 are
    updated to four tools.
  - **Plan screen.** `plan.png`, `03-domain-components.md` §4 (selected block editor) and
    `02-components.md` §2.1 (toggle chip). The fourth chip is the same component.
  - **Tokens.** Only `--fm-*` tokens are used (contracts/ui-note-reader.md §6). No new token is
    expected. If one is needed it goes into `tokens.json` first.
  - **Rule 1 (registry).** No new route. The `/practice` and `/plan` rows exist, and the `/practice`
    row gains the Note Reader states.
  - **Rule 2 (runtime audit).** The audit seed in `e2e/support/conformance.ts` adds `note_reader`, so
    `/practice` is audited with the well (a task). The Start button is secondary, so the accent
    allowance stays at two.
  - **Rule 3 (formatters).** Three new formats get one client formatter each (`formatNoteName`,
    `formatSolfegeName`, `formatCents`) and §5.3 rows. The missing server twins are recorded in
    Complexity Tracking. The frequency reuses `formatFrequency`.
  - **Rule 4 (variants).** The trail entry is documented in `02-components.md` §11 before merge. All
    other controls are existing variants.
- [x] **Technology Stack**
  - Elixir + Phoenix with contexts: the change lives in the `Plans` and `Publications` contexts.
  - PostgreSQL.
  - The practice engine is TypeScript in the LiveView hook (`phx-update="ignore"`;
    `disconnected`/`reconnected` untouched).
  - Tuner stack row: AudioWorklet + McLeod detection on the device, reused.
  - Music theory: the single `music/theory.ts` gains `accidental` and `octaveOf`.
  - Languages: Gettext untouched (no server strings), client catalog in PT and EN.
  - Oban: N/A, no background work.
  - Identity (Google sign-in): N/A, the feature does not touch authentication.
- [x] **Repository language**: every artifact of this feature is written in en-US. Portuguese
  appears only as catalog values and format examples.
- [x] **Workflow gates**
  - This plan names the screens, pictures and sections.
  - `tasks.md` will carry the conformance-audit task for `/practice`. No route is added, so no
    registry row is added.
  - Browser runs are targeted with `test:only`, and the full suite runs once through
    `scripts/check.sh` ([quickstart.md](quickstart.md) §2).
  - Real-device checks are pre-merge manual verification.
  - Tooling is the one already declared in `.autonomous.toml`.
- [x] **Wave 006 gallery moderation gate**: N/A. The feature adds no publication capability. It only
  keeps a new tool value out of publication snapshots, and the team gallery constraint is unchanged.

## Project Structure

### Documentation (this feature)

```text
specs/046-feat-practice-note-reader-leitor/
├── plan.md              # This file
├── research.md          # Phase 0: R-01…R-18 decisions
├── data-model.md        # Phase 1: tool value, reading, stability, trail, flag, state machine
├── quickstart.md        # Phase 1: validation guide and pre-merge manual verification
├── contracts/
│   ├── note-reader-engine.md   # TS module signatures and engine wiring
│   ├── ui-note-reader.md       # DOM ids, catalog keys, formats, accessibility, plan chip
│   └── server-tool.md          # Tool module, migration, interfaces carrying the value
├── checklists/          # from specify
└── tasks.md             # Phase 2 (/speckit-tasks; not created here)
```

### Source Code (repository root)

```text
lib/fretmonk/
├── plans/tool.ex                       # :note_reader in @values/@settable/@readable; publishable/1
└── publications/snapshot.ex            # Tool.readable → Tool.publishable (build, readable, detail)
lib/fretmonk_web/controllers/
└── test_support_controller.ex          # seed allow-list += note_reader
priv/repo/migrations/
└── <timestamp>_allow_note_reader_tool.exs   # NEW: recreate plan_blocks_tools_valid

test/fretmonk/
├── plans/tool_test.exs                 # values, cast, publishable
├── plans_test.exs                      # set_tool, copy, duplicate keep note_reader; constraint
├── publications/snapshot_test.exs      # note_reader dropped; tuner/recorder unchanged
└── data_export_test.exs                # note_reader listed

assets/js/
├── music/theory.ts                     # accidental(), octaveOf()
├── i18n/format.ts                      # formatNoteName, formatSolfegeName, formatCents, showsSolfege
├── i18n/locales/en-US.json             # note_reader.*, practice.tool.note_reader, plan.block.note_reader
├── i18n/locales/pt-BR.json             #   same keys in Portuguese
├── plan/model.ts                       # set_tool union += note_reader
├── plan/render.ts                      # PLAN_TOOL_CHIPS += note_reader
└── practice/
    ├── pitch.ts                        # detectPitch(…, maxHz = MAX_HZ)
    ├── note_reader_model.ts            # NEW: noteReadingFor, StableNoteTracker, NoteTrail
    ├── note_reader.ts                  # NEW: NoteReader controller
    ├── recorder.ts                     # endedBy "tuner" → "displaced"
    ├── session.ts                      # ToolKey, TOOL_ORDER, BUILT_TOOLS += note_reader
    ├── render.ts                       # BuiltTool += note_reader; renderNoteReaderPanel, paintNoteReaderReading
    └── engine.ts                       # three-way arbitration, focus, ambient, pagehide, destroy

assets/css/app.css                      # .note-reader* rules with --fm-* tokens; reduced motion

assets/test/
├── note_reader_model.test.ts           # NEW
├── note_reader_controller.test.ts      # NEW
├── note_reader_latency.test.ts         # NEW
├── tuner_pitch.test.ts                 # maxHz ceiling; default unchanged
├── format.test.ts                      # three formatters, SC-008
├── practice_session.test.ts            # order, no exercise needed
├── practice_render.test.ts             # panel per phase
├── practice_engine.test.ts             # arbitration, focus, ambient, pagehide
├── recorder_controller.test.ts         # "displaced"
├── plan_render.test.ts / plan_model.test.ts   # fourth chip
└── catalog.test.ts                     # key parity

e2e/
├── support/conformance.ts              # WEEK tools += note_reader
├── support/practice.ts / plans.ts      # seed helpers accept note_reader (if typed)
└── tests/
    ├── practice-note-reader.spec.ts          # NEW: US1–US6 flows, both languages
    ├── practice-note-reader-a11y.spec.ts     # NEW
    ├── practice-note-reader-layout.spec.ts   # NEW
    ├── practice-note-reader-privacy.spec.ts  # NEW
    ├── plan-block.spec.ts                    # Note Reader chip
    └── practice-offline.spec.ts              # Note Reader offline

docs/system-design/
├── 02-components.md                    # §11: Note trail entry
├── 03-domain-components.md             # §27 four tools; §29 list; NEW §30 Note Reader
├── 04-patterns.md                      # §4.4 announcement row; §5.3 three format rows
├── 06-screens.md                       # /practice row: Note Reader well and states
├── strings.en-US.json                  # catalog keys mirrored
└── strings.pt-BR.json
```

**Structure Decision**: This is a single Phoenix repository. The server change sits in the existing
`lib/fretmonk/plans/` and `lib/fretmonk/publications/` contexts, plus one migration in
`priv/repo/migrations/` and tests in `test/fretmonk/`. The client tool is a set of new flat modules
in `assets/js/practice/`, next to `tuner.ts`, `microphone.ts` and `pitch.ts`, which it reuses. It is
wired through the existing `engine.ts`, `session.ts` and `render.ts`, and the plan chip lives in
`assets/js/plan/`. Vitest tests go in `assets/test/`, Playwright specs and helpers in `e2e/tests/`
and `e2e/support/`, and design-system documentation in `docs/system-design/`. All of these
directories exist today.

## Complexity Tracking

One row is a constitution deviation (Principle VIII rule 3), justified as the workflow gate allows.
The other rows are interpretations of the spec, recorded for the `analyze` gate.

| Decision | Why Needed | Simpler Alternative Rejected Because |
|----------|------------|-------------------------------------|
| Constitution deviation, Principle VIII rule 3: three client-only formatters (`formatNoteName`, `formatSolfegeName`, `formatCents`) with no server twin | Readings never reach the server, so the server never renders these values. This is the same deviation as `formatFrequency` (043) and `formatRecordedAt` (044) | Server twins in `FretmonkWeb.Format` would be dead code kept only for the pairing |
| `Tool.publishable/1` drops only `note_reader` from community publications | FR-002 and US6-5 require publications not to carry Note Reader | Carrying it like the tuner and recorder violates the MUST. Stripping the tuner and recorder too changes shipped features without a spec (R-12) |
| Audio-clock time from sample counts for the 150 ms hold and the 1 s clear | The clarification measures the hold "on the audio clock", and sample counts make tests deterministic | `performance.now()` measures main-thread handling time, not sound time (R-03) |
| "Start Note Reader" as a secondary button, unlike the tuner's accent-filled Start | It keeps `/practice` within its recorded two-accent allowance when the tuner and Note Reader share a block | Copying the tuner would need a third recorded accent exception (R-16) |
| Catalog flag `note_reader.show_solfege` instead of a language check | FR-006 shows solfege in Portuguese only, and Principle V requires a third language to need only texts | A locale check in code would have to change for every new language (R-10) |
