# Research: Clip recorder (044)

Phase 0 decisions. Each entry gives the decision, why it was chosen, and the alternatives that were
rejected. Code references point to what exists on `feature/044-recorder` today.

## R-01 Capture API: MediaRecorder on a raw `getUserMedia` stream

- **Decision**: Capture with `navigator.mediaDevices.getUserMedia({audio: {echoCancellation: false,
  noiseSuppression: false, autoGainControl: false, channelCount: 1}})` and record that stream with
  `MediaRecorder`. No `AudioContext` and no worklet are used. The tuner's `openMicrophone`
  (`assets/js/practice/microphone.ts`) is not reused, because it builds an analysis graph the
  recorder does not need. Its `classify(error)` is reused as is.
- **Rationale**: The constitution's stack table requires "Recorder: MediaRecorder + IndexedDB".
  Echo cancellation, noise suppression and AGC are tuned for speech, so they pump and cut guitar
  sustain. The tuner already turns them off for the same reason.
- **Alternatives**: Record PCM through an AudioWorklet and encode WAV. This is rejected because it
  stores about 10 MB per minute, it does not use the mandated MediaRecorder, and it adds an encoder.
  Sharing the tuner's graph is rejected because only one of the two tools may hold the microphone
  (R-07), so nothing would be shared.

## R-02 Container and codec selection

- **Decision**: Use the first candidate that `MediaRecorder.isTypeSupported` accepts, in this order:
  `audio/webm;codecs=opus`, `audio/mp4;codecs=mp4a.40.2`, `audio/mp4`, `audio/ogg;codecs=opus`.
  If none is accepted, the browser default `""` is used. The actual `recorder.mimeType` is stored
  with each recording. `audioBitsPerSecond` is 128,000. A 2:00 take is then about 2 MB.
- **Rationale**: Chromium and Firefox record Opus in WebM. Safari 14.3+ records AAC in MP4.
  Storing the real type lets the `<audio>` element pick the decoder later. 128 kbps Opus is
  transparent for one guitar.
- **Alternatives**: A fixed `audio/webm` is rejected because it throws on Safari. A lower bitrate
  (64 kbps) is rejected because it makes listening back for tone worse. The saving is negligible at
  2 MB per take.

## R-03 Duration is measured, not read from the file

- **Decision**: The controller measures the duration with an injected clock
  (`performance.now()` by default). It counts from the MediaRecorder `start` event to the moment the
  stop is requested, caps the value at the limit, and stores it as `duration_ms`. Elapsed, review and
  row texts all use `formatClipTime(Math.floor(ms / 1000))` from
  `assets/js/clip_player/clip_model.ts`, which is the existing client media-time formatter of
  `04-patterns.md` §5.3. The review position bar uses `audio.currentTime / (duration_ms / 1000)`,
  clamped to 1.
- **Rationale**: WebM files from Chromium's MediaRecorder carry no duration header, so
  `audio.duration` is `Infinity` until the whole file is scanned. A measured value is exact enough
  for SC-006 (±1 s) and is available at once. The clarified spec mandates the existing media-time
  formatter (Principle VIII rule 3). A take under 1 s shows "0:00" (US edge case).
- **Alternatives**: Patching the WebM duration with a library is rejected because it adds a
  dependency and a Safari code path. Reading `audio.duration` after a seek to the end is rejected
  because it is slow and unreliable.

## R-04 Elapsed display and the 2:00 limit

- **Decision**: `MAX_TAKE_MS = 120_000` is one exported constant in `recorder_model.ts`. The
  controller takes `limitMs` and a `scheduler` (`setTimeout`/`clearTimeout` pair) as injectable
  dependencies. Recording schedules two things. The first is a one-shot stop at `limitMs` after the
  start event. The second is a display tick every 250 ms that re-reads the clock. Because of that,
  the shown second is never more than 250 ms late and never drifts. When the one-shot fires, the
  recording stops with `notice = "limit"` ("The recording stopped at 2:00", the limit text being
  `formatClipTime(limitMs / 1000)`).
- **Rationale**: SC-006 needs the take within 1 s of 2:00. A one-shot timer fires within a few ms in
  a foreground tab. In a background tab Chromium throttles it to at most 1 s, which is still inside
  the tolerance, and the measured duration is capped at the limit anyway. Injected time makes the
  automated test exact. Timers that drive no audio timing are allowed; the "no `setTimeout`" rule
  covers metronome clicks only.
- **Alternatives**: `MediaRecorder` timeslice counting is rejected because the slices are not
  precise. A single 1-second interval is rejected because it can show the wrong second for up to
  999 ms.

## R-05 Chunks are collected during recording

- **Decision**: Call `recorder.start(1000)`, so a `dataavailable` chunk arrives every second, and
  collect the chunks in memory. On stop (by the user, the limit, a block change, the tuner or a
  disconnection) call `recorder.stop()`, then stop all tracks. The take Blob is built from the chunks
  after the final `dataavailable` and `stop` events, with a 2 s safety timeout that uses the chunks
  collected so far.
- **Rationale**: FR-010 requires that what was captured before a disconnection is kept. When the
  track ends, some browsers stop the MediaRecorder with an error instead of a clean flush. One-second
  chunks bound the loss to under 1 s.
- **Alternatives**: `start()` with no timeslice is rejected because a single blob at the end can be
  lost entirely when the track dies.

## R-06 Device storage: a dedicated IndexedDB database

- **Decision**: Use a new database `fretmonk-recordings`, version 1, with one object store
  `recordings` (`keyPath: "id"`) and one index `by_owner_exercise` on `["owner_id", "exercise_id"]`.
  Each record holds the audio `Blob` directly. The module `recorder_store.ts` exposes a
  `RecordingStore` interface (`list`, `add`, `remove`). It has an `IdbRecordingStore` and a
  `MemoryRecordingStore` for Vitest. Listing sorts by `recorded_at` descending (newest first). Ids
  come from `crypto.randomUUID()`.
- **Rationale**: The practice store (`assets/js/practice/store.ts`, database `guitar-ritual` v1) is
  shared with the outbox, and `account_delete.ts` wipes it per owner through `removeOwner`. A
  separate database needs no schema migration on a database that holds queued facts. It cannot be
  erased by accident by the account-deletion cleanup either, because the delete-account screen
  states that "recordings stay on this device" (`06-screens.md`). The compound index makes the
  per-account, per-exercise query (FR-014c, US3-4) one range read. IndexedDB stores Blobs natively
  in every current browser, including Safari 14+.
- **Alternatives**: Bumping `guitar-ritual` to v2 and adding a store is rejected because of the
  upgrade risk on the offline queue and because `removeOwner` would have to learn to skip it.
  The Cache API or OPFS are rejected because the stack table mandates IndexedDB. Base64 in
  `localStorage` is rejected because it has a 5 MB limit and blocks the main thread.

## R-07 Microphone arbitration: the most recent start wins

- **Decision**: The engine (`assets/js/practice/engine.ts`) arbitrates; the controllers stay unaware
  of each other. The recorder's start, allow and retry presses call `tuner.stop()` before
  `recorder.start()`/`allow()`, and the tuner returns to its compact start. The tuner's start, allow
  and retry presses call `recorder.interrupt()` before the tuner starts. `interrupt()` is the same
  path as "Stop recording" and yields a review take. Neither path shows an error.
- **Rationale**: FR-014 requires symmetric, lossless behavior. Keeping the policy in the engine
  matches how it already coordinates the metronome, the material and the tuner (`syncAmbient`,
  `syncMetronomeFocus`). Both tools release the input synchronously, because `track.stop()` runs
  inside `stop`, so the next `getUserMedia` does not hit "in use".
- **Alternatives**: A shared "microphone lock" module is rejected because it is extra machinery for
  two callers. Refusing the second tool ("microphone busy") is rejected because the clarified spec
  replaced it.

## R-08 Shared "explanation seen" flag

- **Decision**: Keep the key `fretmonk:tuner:explained`. Add a small `ExplainedFlag` holder to
  `tuner_explained.ts`. It reads once, holds the value in memory, and writes through without ever
  throwing. The engine creates one and passes it to both `Tuner` (new optional dep `explained`) and
  `Recorder`. Allowing in either tool marks it for both at once, in the same page and on the next
  load. The recorder's explanation text is its own catalog key, `recorder.permission.text`.
- **Rationale**: The clarified spec requires one shared flag. Today `Tuner` caches its own
  in-memory copy, so without a shared holder a press of "Allow microphone" in the tuner would not
  hide the recorder's explanation until reload.
- **Alternatives**: Re-reading `localStorage` on every render is rejected because it fails in privacy
  mode, where the in-memory copy is what keeps the explanation hidden. A second key is rejected
  because the spec says the flag is shared.

## R-09 Playback: one audio element, one at a time

- **Decision**: `recorder_playback.ts` owns a single `HTMLAudioElement`. `play(source)` takes the
  review take or a kept recording id. It stops whatever is playing, revokes the previous object URL,
  creates one from the Blob and plays. Pause and resume are on the same button. Starting another
  source stops the first (US3-2). `ended` resets the play button. An `error` event, or a `play()`
  rejection with `NotSupportedError`, marks that recording `unplayable`. Its row then says "This
  recording can't be played" and keeps Delete (edge case "corrupted"). Playback never asks for the
  microphone (US6-5).
- **Rationale**: One element enforces "only one plays" by construction. Object URLs avoid copying
  2 MB into memory twice, and revocation prevents leaks.
- **Alternatives**: Web Audio decoding is rejected because it uses more memory and needs a context
  resume. One element per row is rejected because it needs cross-row coordination.

## R-10 Other sound sources

- **Decision**: When a recording starts, the engine calls `this.material.pause()`, which already
  pauses the clip and the audio player (`material.ts:339`). It never resumes them. The metronome is
  untouched. The engine forwards `metronome.on` to `recorder.setMetronome(on)`; while recording with
  it on, a neutral notice `#recorder-metronome-notice` (`role="status"`) shows.
- **Rationale**: This is FR-014a, using the engine hooks the tuner's ambient notice already uses
  (`syncAmbient`).

## R-11 Storage failures

- **Decision**: When `add()` fails, the error is read like this. A `QuotaExceededError` (from the
  request, the transaction `error`, or an `abort` with that name) gives `storageError = "no_space"`:
  the `role="alert"` notice asks the user to delete old recordings, and "Start recording" is
  disabled. Any other failure (IndexedDB missing or refused, private mode) gives
  `storageError = "save_failed"`, with its own alert sentence "This device couldn't keep the
  recording. Try Keep again." In both cases the take stays in review with Keep and Discard, and a
  later Keep retries. A successful delete clears `no_space`. Opening the store lazily, only on first
  list or keep, means a refused database turns the list into the empty state, and the device notice
  still shows.
- **Rationale**: FR-011 requires "Nothing MUST be lost silently". The spec names only the quota
  case, but a non-quota write failure would otherwise look like success or crash the well. The extra
  state is documented in `03-domain-components.md` §10 (Principle VIII rule 4).
- **Alternatives**: Falling back to the in-memory store, as the practice store does, is rejected
  because a take that looks kept but vanishes on reload is exactly the silent loss FR-011 forbids.
  Calling `navigator.storage.estimate()` up front is rejected because the spec says space is checked
  only when a write fails.

## R-12 Undecided takes per block

- **Decision**: The controller keeps `Map<blockId, Take>`. A recording belongs to the block that was
  focused when it started. When focus changes (`syncMetronomeFocus`, the same hook the tuner's
  `reset()` uses), the engine calls `recorder.focusBlock(blockId, exerciseId)`. That call stops an
  active recording (the take is stored under its own block), pauses playback, disarms delete,
  reloads the list for the new exercise, and shows the new block's held take, if any, in review.
  `destroy()` and `pagehide` stop the recording, release the microphone, revoke URLs and drop the
  map. Nothing is written. The session summary stops a recording but keeps the map until the page
  is left.
- **Rationale**: This is FR-013 and US1-6. Holding Blobs in memory for one page is bounded: at most
  one take per block, each at most about 2 MB.

## R-13 Two-step delete without a server

- **Decision**: Reuse the visual variant of the existing two-press delete: `.delete-button` with
  `data-state` set to `idle` or `armed`, child labels `.delete-idle` and `.delete-armed`, and the
  danger fill only when armed (`assets/css/app.css` around line 1047). The behavior is local to the
  recorder controller (`armedId`). The first press arms. A second press on the same button deletes.
  Blur, Escape, a press elsewhere or arming another row disarms. `two_press_delete.ts` is not
  reused, because it is bound to `pushEvent` replies and a 10 s server timeout that a local delete
  does not have.
- **Rationale**: FR-014b, with the same look and the same disarm rules as deleting an exercise
  (`02-components.md` destructive two-step rule).

## R-14 Account and exercise scoping

- **Decision**: Every record carries `owner_id` (from `currentOwnerId()` in `session_owner.ts`, the
  engine's `ownerId` dep) and `exercise_id`, which is the exercise's UUID (`binary_id`, never
  reused). The list query uses the compound index with the current owner. When there is no owner or
  the block has no exercise, the recorder well is not shown (`toolWells`). Account deletion and
  exercise deletion do not touch the database. Their recordings simply never match a live
  owner/exercise pair again (FR-016, clarification "never shown again").
- **Rationale**: This is FR-014c and FR-016. UUID exercise ids rule out showing a recording under a
  different exercise.

## R-15 No server change

- **Decision**: The server is unchanged. The `load` reply already carries `exercise_id` and `tools`
  per block (`session.ts:76,142`), and `recorder` is already settable and readable
  (`lib/fretmonk/plans/tool.ex`). The client only adds `"recorder"` to `BUILT_TOOLS`
  (`session.ts:279`). Plan copy and publication copy `tools` only. Data export (035) reads only the
  server. Neither can ever include a recording.
- **Rationale**: This is FR-001, FR-007 and US7-3. Privacy is guaranteed by construction because no
  recorder code path calls `pushEvent`, the outbox, `fetch` or a measurement event. Tests assert this
  (R-17).

## R-16 Offline

- **Decision**: No new asset is needed. Recorder code ships inside `app.js`, and MediaRecorder,
  IndexedDB and object-URL playback need no network. The existing `e2e/tests/practice-offline.spec.ts`
  pattern (`context.setOffline(true)` after load) is extended with record, keep, play and delete.
- **Rationale**: Principle I.

## R-17 Testing strategy

- **Decision**:
  - **Vitest (happy-dom)** uses the new fakes in `assets/test/support/`.
    `fake_media_recorder.ts` provides a `MediaRecorder` with controllable `dataavailable`, `stop`
    and `error` events and `isTypeSupported`. `fake_capture.ts` provides a capture factory that
    resolves, rejects with each `MicError`, or ends. The existing `memory_storage.ts` covers the
    flag. These files are covered:
    - `recorder_model.test.ts`: formatting, limit math and mime choice.
    - `recorder_store.test.ts`: the memory store, plus IdbStore error mapping with a stub request.
    - `recorder_controller.test.ts`: every phase transition, the limit with an injected clock and
      scheduler and `limitMs = 3000` (SC-006 automated, duration within 1 s), disconnection keeping
      chunks, no-space and retry, held takes per block, the shared flag, and the privacy assertions
      (no pushEvent, outbox or fetch).
    - `recorder_playback.test.ts`: one at a time and unplayable.
    - Additions to `practice_render.test.ts`, `practice_session.test.ts` and
      `practice_engine.test.ts`: well order, arbitration with the tuner, and material pause.
  - **Playwright** (Chromium, `@playwright/test` 1.65.2) reuses `e2e/support/microphone.ts`. Its
    oscillator `MediaStream` is recordable by a real MediaRecorder. A
    `window.__fmRecorderLimitMs` init-script seam, read only when present, shortens the limit. A
    `navigator.storage`/IndexedDB quota stub forces `QuotaExceededError` for US5-3/4. These specs
    are covered:
    - `practice-recorder.spec.ts`: US1–US7 in the browser, reload persistence, and a second account
      on the same browser.
    - `practice-recorder-a11y.spec.ts`: axe, keyboard, `aria-pressed`, the live region, focus moves,
      Escape disarm, and reduced motion.
    - `practice-recorder-layout.spec.ts`: 320 and 1440, 44-point targets, no overflow, and a stable
      well height.
    - `practice-recorder-privacy.spec.ts`: no HTTP request and no WebSocket frame carrying recorder
      data or binary audio during record, keep, play and delete.
    - The offline flow, added to `practice-offline.spec.ts`.
- **Rationale**: Constitution, "practice engine MUST have automated client tests, including the
  spec's acceptance scenarios". The full 2:00 take on a real device and real-microphone quality go
  to "Pre-merge manual verification".
- **Alternatives**: `fake-indexeddb` is rejected because it is a new npm dependency, and the real
  IndexedDB is exercised in Playwright.

## R-18 Design conformance and accent fills

- **Decision**: The record button follows §10. It is a full-width pill, height 56, `bg.raised`, with
  a `border.control` border and a 14-point indicator in `color.status.recording`: a circle at rest
  and a 3-radius square while recording, with a recording-colored border and `aria-pressed="true"`.
  It is **not** accent-filled, so the Ready and With saved takes states add no accent fill. The
  review play button **is** accent-filled per §10. In Listen and decide, `/practice` can therefore
  show the session "Start", the tuner's "Start tuner" and the review play, which is 3 accent fills.
  This is recorded as a deviation in `06-screens.md`, and `ACCENT_EXCEPTIONS["/practice"]` in
  `e2e/support/conformance.ts` becomes 3 only if the audit visits that state. Under reduced motion,
  the indicator has no pulse.
  Tokens:
  - Already used: `--fm-color-status-recording`, `--fm-color-bg-raised`,
    `--fm-color-border-control`, `--fm-color-bg-selected`, `--fm-color-bg-page`,
    `--fm-radius-lg`, `--fm-radius-pill`.
  - The elapsed time uses `--fm-font-family-display` at `--fm-font-size-h1` (36 px, the size §10
    gives).
  - The one missing value, the 3-point radius of the recording square, is added to `tokens.json` as
    `radius.indicator` (3) and regenerated into `tokens.css` as `--fm-radius-indicator`. No raw value
    appears in `app.css`.
- **Rationale**: Principle VIII and rules 2 and 4. This is the same approach the tuner took (043
  R-13).
