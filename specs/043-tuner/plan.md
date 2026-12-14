# Implementation Plan: Tuner

**Branch**: `feature/043-tuner` | **Date**: 2026-12-14 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `/specs/043-tuner/spec.md`

## Summary

The practice session gains a **Tuner well** in the "Block tools" card (after the metronome, before
the recorder) for blocks whose tool set already includes `tuner`. The tuner runs entirely on the
device: on a user press it opens the microphone in its own `AudioContext`, an `AudioWorklet`
(loaded from a Blob URL so it ships inside `app.js` and works offline) forwards 512-sample hops to
the main thread, and a McLeod Pitch Method detector (2,048-sample window, clarity ≥ 0.90, RMS gate,
70–1,000 Hz) produces readings. A pure model turns readings into the nearest note (flats in
half-step down), frequency ("82.4 Hz"), whole-cent deviation against the nearest note (chromatic) or
the chosen string's exact open pitch in the exercise's tuning, a needle clamped to ±50 cents, and a
polite status line ("In tune" within ±5 rounded cents, else "N cents flat/sharp · …"). Readings clear
after 1 s without pitch. A first-use explanation precedes the first microphone request
(device-wide `localStorage` flag); afterwards a compact "Start tuner" state is shown. Four failures
(denied, missing, in use, unsupported) and disconnection have distinct messages; listening stops on
"Stop tuner", block change, summary, page hide and engine destroy. An ambient-sound notice shows
while the metronome or any clip/audio plays.

The only server change is additive: the practice `load` reply now carries the exercise's existing
`tuning` on every block, because today it is dropped when the exercise has no tablature notes and no
fretboard (research R-09). No migration, no new stored data, nothing sent by the tuner.

**Assumptions recorded (headless plan):**

- *Tuning source.* The spec says "no new server data"; the plan treats exposing an already-stored
  exercise field in an existing reply as compliant. Rejected alternative: derive the tuning on the
  client from `tablature?.tuning ?? fretboard?.tuning`, which shows wrong (standard) targets for a
  Drop D exercise without tablature or fretboard.
- *Accent fills.* "Allow microphone"/"Start tuner" are primary buttons as the design and spec state;
  if the runtime audit counts two accent fills on `/practice`, the deviation is recorded in
  `06-screens.md` and `ACCENT_EXCEPTIONS` (research R-13). Rejected alternative: a secondary
  "Start tuner", which contradicts the clarified spec.
- *Separate AudioContext.* The tuner does not reuse the metronome's context (research R-03), to keep
  the metronome's timing guarantee isolated and to release the input fully on stop.

## Technical Context

**Language/Version**: Elixir 1.20.5 on Erlang/OTP 28.5 (server, unchanged runtime); TypeScript 5.9
(client practice engine) bundled by esbuild 0.25.4 to ES2022; Node 24.23.0 — all pinned in
`mise.toml`.

**Primary Dependencies**: Phoenix + Phoenix LiveView (practice page and its `PracticeSession` hook,
`phx-update="ignore"`); Web Audio API (`AudioContext`, `AudioWorklet`, `MediaStreamAudioSourceNode`)
and `navigator.mediaDevices.getUserMedia` in the browser. No new Hex or npm package. Oban is in the
stack but not used by this feature (the tuner produces no server facts).

**Storage**: PostgreSQL 18 (Compose service `db`, `localhost:5432`, `pg_isready` healthcheck) —
unchanged schema; reads the existing `exercises.tuning` and `plan_blocks.tools`. Client:
one `localStorage` key `fretmonk:tuner:explained` ([contracts/client-storage.md](contracts/client-storage.md)).

**Testing**: ExUnit (`mix test`, payload `tuning` key); Vitest 3 + happy-dom
(`npm --prefix assets test`) for the detector with synthesized plucks/noise, the model, the
controller with a fake microphone, render and engine wiring; Playwright 1.65.2 (`@playwright/test`
pinned to the image) against the production build with a fake `getUserMedia` (research R-15),
including layout, axe and the runtime conformance audit of `/practice`.

**Target Platform**: Current desktop and mobile browsers with `getUserMedia` and `AudioWorklet`
(Chromium, Firefox, Safari); others get the "unsupported" message. Server: one Linux node.

**Project Type**: Web application (Phoenix server + TypeScript client engine in one repository).

**Performance Goals**: deviation error < 3 cents at the 18 targets ± 10/25 cents (FR-009, SC-001);
reading < 200 ms after a pluck (FR-010, SC-002; budget ≈ 80–120 ms, research R-07); ≥ 95 % of noise
windows rejected (SC-006); detector < 2 ms per 512-sample hop on the main thread; view updates at
most once per animation frame.

**Constraints**: microphone opened only on a press (FR-002, SC-003); no audio, reading or tuner
event leaves the device or is stored (FR-016, SC-005); works offline after load (Principle I); the
metronome's 5 ms timing guarantee is unaffected (separate context); every text from the catalog in
pt-BR and en-US; only `--fm-*` tokens in CSS; reduced motion → the needle jumps; only `app.js` /
`app.css` bundles.

**Scale/Scope**: one screen (`/practice`), one new well with 5 phases + 4 error variants; ~6 new
TypeScript modules, 1 engine wiring change, 1 server line change; ~30 catalog keys; target scale is
the product's (one node, ≤ 1,000 users) and is unaffected — the feature adds no server load.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

Initial check and post-design re-check give the same result: **PASS**, no unjustified violation.

- [x] **I. Practice never stalls** — the tuner needs no server after load (worklet is in `app.js`
  via Blob URL, R-02); every microphone failure is caught inside the tuner well with a cause and fix
  in words, no error codes, and the timer, metronome and material keep running (FR-011, US4-1…4);
  no fact is queued because the tuner produces none.
- [x] **II. Durable data on the server, timing and audio on the device** — capture and detection run
  in the browser (AudioWorklet + main-thread MPM), no round trip per event; the only server touch is
  an additive read-only `tuning` key in the existing owner-scoped `load` reply (`Plans` already
  filters by the scope's plan).
- [x] **III. Timing and audio accuracy** — < 3 cents verified by Vitest at 18 targets × {0, ±10,
  ±25} cents at 44.1 and 48 kHz (R-08); < 200 ms verified by an automated latency test (R-07) plus a
  documented real-device measurement under "Pre-merge manual verification"; the metronome keeps its
  own context, so its 5 ms limit is untouched (existing `practice-metronome-timing.spec.ts` stays
  green).
- [x] **IV. Privacy and untrusted content** — audio never leaves the device: the worklet node is not
  connected to the destination, nothing is posted, stored or measured; tests assert no `pushEvent`,
  outbox or store call from the tuner; the explanation states it before the first request; the only
  stored item is a boolean flag in `localStorage`. No user text is introduced.
- [x] **V. Accessible and bilingual** — native buttons with accessible names, chips with
  `aria-pressed` and "String {number}, {note}" names, polite `role="status"` line that always states
  direction, amount and action, check icon + words for in-tune (not color alone), 44-point targets,
  needle jumps with reduced motion, 320-point layout spec; every text is a catalog key in pt-BR and
  en-US ([contracts/ui-tuner.md](contracts/ui-tuner.md) § 4).
- [x] **VI. Agnostic specs, technical decisions in the plan** — `spec.md` stays technology-free; all
  stack choices are here and follow the Technology Stack table; the simplest design is used (no new
  dependency, no new bundle, no new endpoint, no table).
- [x] **VII. Autonomous development by default** — built by the autonomous tool through
  specify → clarify → plan → tasks → analyze → implement → converge; every rule above is verifiable
  from `spec.md`, this plan and the forthcoming `tasks.md`; real-device checks go to "Pre-merge
  manual verification", not checkbox tasks.
- [x] **VIII. Design system conformance** — screen `/practice`; pictures `session.png` (tools card)
  and `states.png` (tuner states, `Estados.dc.html`); builds from `02-components.md` (primary and
  outline buttons, chip, notice), `03-domain-components.md` §9, §27, §29, and `04-patterns.md`
  §4.5, §5.3 and the fixed-column grids rule. Tokens only (`--fm-color-instrument-barline`,
  `--fm-color-border-strong`, `--fm-color-text-success`, `--fm-color-accent-default`,
  `--fm-font-size-numeral`, `--fm-motion-duration-fast`, …); selection uses `color.bg.selected` +
  accent border. New variants and states not drawn in the design (compact start state, Stop, four
  error texts, disconnection notice, ambient notice) are documented in `03-domain-components.md` §9
  in the same PR. Rule 1: no new route (the `/practice` registry row exists; its deviations list is
  updated). Rule 2: the conformance audit visits `/practice` with a tuner block (task). Rule 3: the
  new frequency format gets exactly one client formatter `formatFrequency` in `i18n/format.ts`,
  recorded in `04-patterns.md` §5.3 (no server twin: the server never formats a frequency). Rule 4:
  see variants above.
- [x] **Technology Stack** — Elixir + Phoenix, PostgreSQL, LiveView page with the TypeScript practice
  engine as a hook (`phx-update="ignore"`, `disconnected`/`reconnected` untouched); "Tuner:
  AudioWorklet + pitch detection (YIN or McLeod), processed on the device" — McLeod chosen (R-01);
  Music theory stays the single `music/theory.ts` module (string targets and note spelling added
  there); Languages: client catalog PT/EN. Oban: N/A — the feature creates no background work.
- [x] **Repository language** — all artifacts of this feature are written in en-US; Portuguese
  appears only as catalog values.
- [x] **Workflow gates** — the plan names the screen, its pictures and sections (above); `tasks.md`
  will carry the conformance-audit task for `/practice` (no new route, so no registry row to add);
  real-device latency and accuracy, and the picture comparison at 1440/320, are listed as
  pre-merge manual verification ([quickstart.md](quickstart.md) § 3).
- [x] **Wave 006 gallery moderation gate** — N/A: the feature does not touch the gallery or
  publications (tools are already part of the published snapshot and are unchanged).

## Project Structure

### Documentation (this feature)

```text
specs/043-tuner/
├── plan.md              # This file
├── research.md          # Phase 0: R-01…R-15 decisions
├── data-model.md        # Phase 1: targets, readings, tuner state machine, device flag
├── quickstart.md        # Phase 1: validation guide
├── contracts/
│   ├── practice-payload.md   # `load` reply block `tuning` key; tool wells
│   ├── tuner-engine.md       # TS module signatures (theory, pitch, model, microphone, controller, engine)
│   ├── ui-tuner.md           # DOM ids, states, catalog keys, a11y, layout
│   └── client-storage.md     # `fretmonk:tuner:explained`
├── checklists/          # from specify
└── tasks.md             # Phase 2 (/speckit-tasks — not created here)
```

### Source Code (repository root)

```text
lib/fretmonk/
└── plans.ex                         # with_tablature/1 keeps :tuning on the block row (R-09)

test/fretmonk/
└── plans_test.exs                   # load reply carries tuning without tablature/fretboard

assets/js/
├── music/theory.ts                  # Spelling, noteKey(pc, spelling), midiFrequency, nearestMidi, stringTarget
├── i18n/format.ts                   # formatFrequency (the one client formatter, rule 3)
├── i18n/locales/en-US.json          # tuner.* and fretboard.note.{db,eb,gb,ab,bb}
├── i18n/locales/pt-BR.json          #   same keys in Portuguese
└── practice/
    ├── pitch.ts                     # NEW: MPM detector, thresholds (R-01, R-05)
    ├── tuner_model.ts               # NEW: reading rules, ReadingTracker (R-06)
    ├── tuner_worklet.ts             # NEW: AudioWorkletProcessor source string (R-02)
    ├── microphone.ts                # NEW: openMicrophone, classify (R-03, R-04)
    ├── tuner_explained.ts           # NEW: device flag (R-10)
    ├── tuner.ts                     # NEW: Tuner controller / state machine (data-model § 6)
    ├── session.ts                   # PracticeBlock.tuning; BUILT_TOOLS += "tuner"
    ├── render.ts                    # BuiltTool += "tuner"; renderTunerPanel
    └── engine.ts                    # wiring: focus change, summary, pagehide, destroy, ambient, clicks

assets/css/app.css                   # .tuner* rules with --fm-* tokens; reduced-motion needle

assets/test/
├── music_theory.test.ts             # targets, spelling
├── format.test.ts                   # formatFrequency en-US/pt-BR
├── tuner_pitch.test.ts              # NEW: accuracy, resolution, range, noise (SC-001, SC-006)
├── tuner_latency.test.ts            # NEW: first reading ≤ 200 ms of audio (SC-002)
├── tuner_model.test.ts              # NEW: US1/US3 scenarios
├── tuner_controller.test.ts         # NEW: US2/US4 scenarios, privacy assertions
├── practice_session.test.ts         # tuning mapping, toolWells order
├── practice_render.test.ts          # tuner panel per state
├── practice_engine.test.ts          # stop on focus change, ambient wiring
└── support/
    ├── tuner_signals.ts             # NEW: pluck, white/pink noise, clicks, silence
    └── fake_microphone.ts           # NEW: MicrophoneFactory fake

e2e/
├── support/microphone.ts            # NEW: init-script fake getUserMedia (R-15)
├── support/conformance.ts           # /practice visited with a tuner block; ACCENT_EXCEPTIONS if confirmed
└── tests/
    ├── practice-tuner.spec.ts       # NEW: US1–US5 in the browser
    ├── practice-tuner-a11y.spec.ts  # NEW: axe, keyboard, aria-pressed, live region, reduced motion
    └── practice-tuner-layout.spec.ts# NEW: 320/1440, 44-point targets, no overflow, equal well height

docs/system-design/
├── 03-domain-components.md          # §9: added states/variants (start, stop, errors, notices, string toggle)
├── 04-patterns.md                   # §5.3: frequency format
├── 06-screens.md                    # Practice session deviations (accent fills, if confirmed); tuner built
├── strings.en-US.json               # catalog keys mirrored
└── strings.pt-BR.json
```

**Structure Decision**: Single Phoenix repository with the client engine under `assets/js/`. The
tuner lives as new flat modules in `assets/js/practice/` (matching `metronome.ts`, `timer.ts`,
`chime.ts`), its music-theory part in the existing single module `assets/js/music/theory.ts`, client
tests in `assets/test/` (Vitest) with fakes in `assets/test/support/`, browser tests in
`e2e/tests/` with helpers in `e2e/support/`, the server change in `lib/fretmonk/plans.ex` with its
test in `test/fretmonk/`, and design-system documentation in `docs/system-design/`. All of these
directories exist today.

## Complexity Tracking

No constitution violation requires justification. Decisions that deviate from the most literal
reading of the spec or design, recorded for the `analyze` gate:

| Decision | Why Needed | Simpler Alternative Rejected Because |
|----------|------------|-------------------------------------|
| Additive `tuning` key in the `load` reply (server change in a "client-only" feature) | The exercise tuning is dropped today when there is no tablature and no fretboard; FR-007 needs it | Client derivation from tablature/fretboard gives wrong targets for such exercises |
| Worklet source as a string loaded via Blob URL | AudioWorklet is mandated; only `app.js`/`app.css` bundles are supported; must work offline | A separate esbuild entry needs a new profile and service-worker caching for offline use |
| Separate `AudioContext` for the tuner | Isolates metronome timing (Principle III) and releases the input on stop (Principle IV) | Sharing `PracticeAudio`'s context couples the mic graph to the click scheduler |
| Client-only frequency format (`formatFrequency` with no server twin; Principle VIII rule 3) | Frequency is measured and shown only in the browser while listening; the server never renders a frequency, so a server function would be dead code. The §5.3 row is marked client-only (T051) | A server twin in `FretmonkWeb.Format` adds an unused function and test only to satisfy the "one server, one client" pairing |
| Possible accent-fill exception on `/practice` | Design and spec make "Allow microphone"/"Start tuner" primary | Demoting them contradicts the clarified spec; recorded as a deviation instead |
