# Implementation Plan: Clip recorder

**Branch**: `feature/044-recorder` | **Date**: 2026-12-14 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `/specs/044-recorder/spec.md`

## Summary

The practice session gets a **Recorder well** in the "Block tools" card, after the metronome and the
tuner, for blocks whose tool set already includes `recorder` and that have an exercise. The recorder
runs entirely on the device.

**Recording.** A user press opens the microphone with raw constraints (`getUserMedia`, echo
cancellation, noise suppression and AGC off). `MediaRecorder` records it in 1-second chunks, using
Opus/WebM or AAC/MP4, whichever the browser supports. The elapsed time shows as "0:42 of 2:00" with a
6-point limit bar, through the existing media-time formatter `formatClipTime`. The recording stops by
itself at the single constant `MAX_TAKE_MS = 120_000`, which tests can inject.

**Review and keep.** After a stop, the take is reviewed on the spot (one shared `<audio>` element)
and is then kept or discarded. Kept recordings go into a dedicated IndexedDB database,
`fretmonk-recordings`, keyed by account and exercise, and are listed newest first. Each row shows a
localized "Dec 14, 2026 · 7:42 PM" (a new client-only formatter `formatRecordedAt`) and its
duration, and has a play button and a two-step delete.

**Shared behavior with the tuner.** The first-use explanation reuses the tuner's
`fretmonk:tuner:explained` flag through one shared in-memory holder, with its own sentence. The four
microphone errors, the disconnection notice and the ambient (metronome) notice mirror the tuner's
built states. The engine arbitrates the microphone so that the most recent start wins: starting the
recorder stops the tuner, and starting the tuner stops the recording into review.

**Other session effects.** A recording start pauses the clip and audio players. A block change holds
the undecided take in memory for that block. Page hide and destroy release everything and write
nothing.

**Storage failures.** A full device shows the "No space on the device" alert, disables Start, and
keeps the take for a retry after a delete.

**Server.** There is **no server change**. The `load` reply already carries `exercise_id` and `tools`,
and `recorder` is already a settable tool. Nothing the recorder produces is sent, queued, exported,
copied or published.

**Assumptions recorded (headless plan):**

- *Separate IndexedDB database.* Recordings use their own database, not a new store in
  `guitar-ritual`. The upgrade of the database holding the offline queue is avoided, and account
  deletion's `removeOwner` cannot erase recordings, which matches "recordings stay on this device".
  The rejected alternative is to bump `guitar-ritual` to v2 (research R-06).
- *Non-quota write failures.* The spec names only "no space". Any other failure to keep (IndexedDB
  refused, private mode) shows a `save_failed` alert with the same retry flow, instead of a silent
  in-memory fallback. It is documented as an added state in §10. The rejected alternative is a
  memory fallback that loses the take on reload (R-11).
- *Summary view.* Showing the session summary stops a recording (the take goes into review), but
  held takes stay in memory until the page is left. The clarification ties discarding to "closing
  or reloading the session view", and the summary is part of the same view. The rejected
  alternative is to discard on summary.
- *Accent fills.* The review play button is accent-filled, as §10 draws it. In Listen and decide,
  `/practice` can show three accent fills (session Start, Start tuner, review play). This is
  recorded as a deviation in `06-screens.md`, and the conformance exception is raised only if the
  audit visits that state. The rejected alternative is to demote the play button, which contradicts
  the design (R-18).
- *Delete arming.* The visual two-press variant (`.delete-button[data-state]`) is reused, but its
  module `two_press_delete.ts` is not, because that module is bound to server replies (R-13).

## Technical Context

**Language/Version**: The server runtime is Elixir 1.20.5 on Erlang/OTP 28.5, unchanged. The client
practice engine is TypeScript 5.9, bundled by esbuild to ES2022. Node 24.23.0 is used. All versions
are pinned in `mise.toml`.

**Primary Dependencies**: Phoenix and Phoenix LiveView, for the `/practice` page and its
`PracticeSession` hook with `phx-update="ignore"`. In the browser, `navigator.mediaDevices.getUserMedia`,
`MediaRecorder`, `IndexedDB`, `HTMLAudioElement` and `URL.createObjectURL`. No new Hex or npm package
is added. Oban is in the stack but not used: the recorder produces no server facts and no background
work.

**Storage**: PostgreSQL 18 runs as the Compose service `db` on `localhost:5432` with a `pg_isready`
healthcheck. The schema is unchanged. On the client:

- A new IndexedDB database `fretmonk-recordings` v1, store `recordings`, index `by_owner_exercise`.
- The existing `localStorage` flag `fretmonk:tuner:explained`.

Both are described in [contracts/client-storage.md](contracts/client-storage.md).

**Testing**:

- ExUnit (`mix test`, `mix precommit`) stays green. No server code changes, so no new ExUnit test is
  needed.
- Vitest 3 with happy-dom (`npm --prefix assets test`) covers the model, controller, store, playback,
  formatter, render and engine wiring. It uses a fake MediaRecorder, a fake capture factory and a
  memory store.
- Playwright 1.65.2 runs against the production build (`@playwright/test` pinned to the image), with
  the existing fake `getUserMedia` oscillator. It uses a real MediaRecorder and IndexedDB, a
  `window.__fmRecorderLimitMs` seam and a quota-failure stub. It covers flows, privacy (no network
  traffic carrying recorder data), offline, axe/a11y, layout and the runtime conformance audit of
  `/practice` (research R-17).

**Target Platform**: Current desktop and mobile browsers with `getUserMedia` and `MediaRecorder`
(Chromium, Firefox, Safari 14.3+). Other browsers get the "unsupported" message. The server is one
Linux node.

**Project Type**: Web application: a Phoenix server and a TypeScript client engine in one repository.

**Performance Goals**:

- An automatic stop at 2:00 with the take within 1 s of the limit (SC-006).
- The elapsed display is never more than 250 ms behind (R-04).
- Start, stop, keep, play and delete respond without waiting on the server.
- Keep writes about 2 MB per 2:00 take in a single IndexedDB transaction.
- The metronome's 5 ms guarantee is untouched: the recorder uses no `AudioContext`.

**Constraints**:

- The microphone opens only on a press and only while recording (FR-002, FR-013).
- No audio, recording data or recorder event leaves the device (FR-007, Principle IV).
- The recorder works offline after load (Principle I).
- The tuner and the recorder never hold the microphone at once (FR-014).
- Every text comes from the catalog in pt-BR and en-US, with plurals.
- CSS uses only `--fm-*` tokens. The one new token is `--fm-radius-indicator`, 3.
- Under reduced motion there is no pulse.
- Only the `app.js` and `app.css` bundles are used.

**Scale/Scope**:

- One screen (`/practice`), with one new well that has 6 phases, 4 error variants, 3 notices and 2
  storage alerts.
- About 5 new TypeScript modules, a small change to `tuner_explained.ts` and `tuner.ts` (the shared
  flag), and engine, session and render wiring.
- About 40 catalog keys.
- No server load. Device storage grows by about 1 MB per kept minute.
- The target scale (one node, ≤ 1,000 users) is unaffected.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

The initial check and the post-design re-check give the same result: **PASS**, with no unjustified
violation.

- [x] **I. Practice never stalls**
  - Record, keep, play and delete need no network. The code ships in `app.js`, and storage is
    IndexedDB (R-16).
  - Each microphone failure, the disconnection, the limit and the storage failures are handled
    inside the well, with a cause and a fix in words and no error codes. The timer, metronome,
    material, tuner and playback of kept recordings keep working (FR-012, US6).
  - The recorder produces no queued facts.
- [x] **II. Durable data on the server, timing and audio on the device**
  - Capture, encoding, storage and playback all run in the browser, with no round trip per event.
  - Recordings are explicitly device-only data (the stack row "Recorder: MediaRecorder + IndexedDB").
  - The server is untouched, so owner checks on server data are unchanged.
- [x] **III. Timing and audio accuracy**
  - The recorder's measurable limit is the 2:00 stop within 1 s. A Vitest test with an injected
    clock and scheduler and a shortened limit verifies it, plus a Playwright test with a shortened
    limit. A full real-device 2:00 take is listed under Pre-merge manual verification (quickstart §3).
  - The metronome's 5 ms limit is unaffected, because the recorder creates no `AudioContext`, and
    the existing `practice-metronome-timing.spec.ts` stays green.
  - The tuner's limits are unaffected, because the microphone is never shared at once.
- [x] **IV. Privacy and untrusted content**
  - Recordings stay in IndexedDB only.
  - No recorder path calls `pushEvent`, the outbox, `fetch` or a measurement event. Vitest asserts
    this, and Playwright inspects every request and socket frame (R-17).
  - Recordings are absent from data export, plan copy and publication by construction, because
    those read server data only.
  - Rows are scoped per account, so another account on the same browser sees nothing.
  - No user text is introduced.
- [x] **V. Accessible and bilingual**
  - Native buttons have accessible names, including "Play recording from {date}".
  - `aria-pressed` is set on the record button, and the indicator changes shape as well as color
    (§4.5).
  - One polite live region announces start, stop, limit, disconnection, keep and delete. Errors use
    `role="alert"`.
  - Focus moves are defined, Escape or blur disarms the delete, every target is at least 44 points,
    and there is no pulse under reduced motion. A 320-point layout spec covers the narrow width.
  - Every text is a catalog key in pt-BR and en-US, with plurals
    ([contracts/ui-recorder.md](contracts/ui-recorder.md) §2 and §4).
- [x] **VI. Agnostic specs, technical decisions in the plan**
  - `spec.md` stays free of technology. All choices are here and follow the stack table.
  - It is the simplest design: no dependency, no bundle, no endpoint and no table. One small
    database holds the device-only data.
- [x] **VII. Autonomous development by default**
  - The autonomous tool builds the feature through specify → clarify → plan → tasks → analyze →
    implement → converge.
  - Every rule above can be verified from `spec.md`, this plan and `tasks.md`.
  - Real-device checks go to "Pre-merge manual verification", not to checkbox tasks.
- [x] **VIII. Design system conformance**
  - **Screen and sources.** The screen is `/practice`. Its pictures are `states.png` (recorder
    states, `Estados.dc.html`) and `session.png` (tools card). It builds from `02-components.md`
    (outline, secondary and primary buttons, notices, the two-step destructive button),
    `03-domain-components.md` §10, §26, §27 and §29, and `04-patterns.md` §4.5 and §5.3.
  - **Tokens.** Only tokens are used: `--fm-color-status-recording`, `--fm-color-bg-raised`,
    `--fm-color-border-control`, `--fm-color-bg-selected`, `--fm-color-bg-page`, `--fm-radius-lg`,
    `--fm-radius-pill` and `--fm-font-size-h1`. The new `--fm-radius-indicator` is added to
    `tokens.json` first.
  - **Built states.** These are documented in §10 in the same PR: explanation, compact start, four
    errors, disconnection, metronome notice, save failure and empty state with other-devices text.
  - **Rule 1.** No new route. The `/practice` row exists, and its deviations list gains the accent
    fill in review.
  - **Rule 2.** The conformance audit visits `/practice` with a recorder block (a task).
  - **Rule 3.** Durations and elapsed time use the existing `formatClipTime`. The new date-time
    format gets one client formatter, `formatRecordedAt`, with a §5.3 row marked client-only.
  - **Rule 4.** The record button (pill with indicator), the review player and the take row are §10
    parts. The delete reuses the documented two-step variant.
- [x] **Technology Stack**
  - The stack is Elixir + Phoenix, PostgreSQL, and a LiveView page with the TypeScript engine as a
    hook (`phx-update="ignore"`, `disconnected`/`reconnected` untouched).
  - "Recorder: MediaRecorder + IndexedDB" is followed exactly.
  - Languages: client catalog in PT and EN.
  - Music theory: N/A, the recorder uses no theory.
  - Oban: N/A, no background work.
- [x] **Repository language**: all artifacts of this feature are written in en-US. Portuguese
  appears only as catalog values and format examples.
- [x] **Workflow gates**
  - This plan names the screen, its pictures and its sections.
  - `tasks.md` will carry the conformance-audit task for `/practice`. There is no new route, so no
    registry row is added.
  - Real-device checks and the 1440/320 picture comparison are pre-merge manual verification
    ([quickstart.md](quickstart.md) §3).
- [x] **Wave 006 gallery moderation gate**: N/A. The feature does not touch the gallery or
  publications. The tool setting is already part of the published snapshot and does not change.

## Project Structure

### Documentation (this feature)

```text
specs/044-recorder/
├── plan.md              # This file
├── research.md          # Phase 0: R-01…R-18 decisions
├── data-model.md        # Phase 1: recording record, take, flag, view state, state machine
├── quickstart.md        # Phase 1: validation guide and pre-merge manual verification
├── contracts/
│   ├── recorder-engine.md   # TS module signatures and engine wiring
│   ├── ui-recorder.md       # DOM ids, catalog keys, formats, accessibility
│   └── client-storage.md    # IndexedDB database, shared flag, privacy guarantees, unchanged payload
├── checklists/          # from specify
└── tasks.md             # Phase 2 (/speckit-tasks; not created here)
```

### Source Code (repository root)

```text
assets/js/
├── i18n/format.ts                   # formatRecordedAt (the one client formatter, rule 3)
├── i18n/locales/en-US.json          # recorder.* keys
├── i18n/locales/pt-BR.json          #   same keys in Portuguese
└── practice/
    ├── recorder_model.ts            # NEW: MAX_TAKE_MS, mime choice, elapsed/limit texts (R-02–R-04)
    ├── recorder_capture.ts          # NEW: getUserMedia + MediaRecorder, chunks, classify reuse (R-01, R-05)
    ├── recorder_store.ts            # NEW: IndexedDB `fretmonk-recordings` + memory store (R-06, R-11)
    ├── recorder_playback.ts         # NEW: single audio element, one at a time, unplayable (R-09)
    ├── recorder.ts                  # NEW: Recorder controller / state machine (data-model § 5–6)
    ├── tuner_explained.ts           # ExplainedFlag holder shared by tuner and recorder (R-08)
    ├── tuner.ts                     # optional `explained` dep
    ├── session.ts                   # BUILT_TOOLS += "recorder"; no well without exerciseId
    ├── render.ts                    # BuiltTool += "recorder"; renderRecorderPanel
    └── engine.ts                    # arbitration, material pause, focus change, summary, pagehide, destroy

assets/css/app.css                   # .recorder*, .record-button rules with --fm-* tokens; reduced motion

assets/test/
├── recorder_model.test.ts           # NEW
├── recorder_capture.test.ts         # NEW: chunks kept on track end, unsupported, error mapping
├── recorder_store.test.ts           # NEW
├── recorder_playback.test.ts        # NEW
├── recorder_controller.test.ts      # NEW: US1, US2, US5, US6, FR-013/014, privacy
├── format.test.ts                   # formatRecordedAt en-US/pt-BR
├── tuner_controller.test.ts         # shared flag still hides the explanation
├── practice_session.test.ts         # well order, exerciseId rule
├── practice_render.test.ts          # recorder panel per phase
├── practice_engine.test.ts          # arbitration, material pause, metronome notice, focus change
└── support/
    ├── fake_media_recorder.ts       # NEW
    └── fake_capture.ts              # NEW

e2e/
├── support/recorder.ts              # NEW: limit seam, quota-failure stub, list helpers
├── support/conformance.ts           # /practice visited with a recorder block; ACCENT_EXCEPTIONS if confirmed
└── tests/
    ├── practice-recorder.spec.ts         # NEW: US1–US7 in the browser
    ├── practice-recorder-privacy.spec.ts # NEW: SC-003 network and socket inspection
    ├── practice-recorder-a11y.spec.ts    # NEW
    ├── practice-recorder-layout.spec.ts  # NEW
    └── practice-offline.spec.ts          # record/keep/play/delete offline

docs/system-design/
├── tokens.json / tokens.css         # radius.indicator (3)
├── 03-domain-components.md          # §10: built variants and states (044)
├── 04-patterns.md                   # §5.3: recorded date-time format (client only)
├── 06-screens.md                    # Practice session: recorder as built; accent deviation if confirmed
├── strings.en-US.json               # catalog keys mirrored
└── strings.pt-BR.json
```

**Structure Decision**: This is a single Phoenix repository with the client engine under
`assets/js/`. The recorder is a set of new flat modules in `assets/js/practice/`, next to `tuner.ts`,
`microphone.ts` and `store.ts`, and it is wired through the existing `engine.ts`, `session.ts` and
`render.ts`. Vitest tests and fakes go in `assets/test/` and `assets/test/support/`. Playwright specs
and helpers go in `e2e/tests/` and `e2e/support/`. Design-system documentation and tokens go in
`docs/system-design/`. `lib/` and `test/` (server) are not changed. All of these directories exist
today.

## Complexity Tracking

One row is a recorded deviation from the constitution: the client-only date-time formatter departs
from Principle VIII rule 3 (one server and one client function per `04-patterns.md` §5.3 format),
and is justified here as the Development Workflow gate allows. The other rows depart from the most
literal reading of the spec or the design, and are recorded for the `analyze` gate:

| Decision | Why Needed | Simpler Alternative Rejected Because |
|----------|------------|-------------------------------------|
| A second IndexedDB database (`fretmonk-recordings`) | It isolates device-only audio from the offline queue and from account-deletion cleanup | A v2 upgrade of `guitar-ritual` risks the queued facts, and `removeOwner` would erase recordings, contradicting "recordings stay on this device" |
| An extra `save_failed` storage state | FR-011 requires that "nothing is lost silently" for every write failure, not only quota | A memory fallback makes a take look kept and then lose it on reload |
| Constitution deviation, Principle VIII rule 3: a client-only date-time formatter (`formatRecordedAt` with no server twin) | Recordings never reach the server, so the server never renders this value | A server twin in `FretmonkWeb.Format` is dead code kept only for the pairing |
| Local two-step delete logic, not `two_press_delete.ts` | That module is bound to `pushEvent` replies and a server timeout | Adapting it adds a server-less mode to a shared module for a single caller. The visual variant is reused instead |
| A possible third accent fill on `/practice` (review play) | §10 draws the review play button with an accent fill | Demoting it diverges from the picture. It is recorded as a deviation instead |
| Undecided takes held in memory per block | FR-013 and US1-6 require that returning to the block shows the take again | Discarding on a block change loses a take the user never chose to discard |
