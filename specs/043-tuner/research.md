# Research: Tuner (043)

Phase 0 output of `/speckit-plan`. Each entry records the decision, why it was taken and what was
rejected. Every "NEEDS CLARIFICATION" of the Technical Context is resolved here; none remain.

Code facts this research is based on (read from the repository on 2026-12-14):

- `assets/js/practice/session.ts` already lists `ToolKey = "metronome" | "tuner" | "recorder"`,
  `TOOL_ORDER` and `BUILT_TOOLS = ["metronome"]`; `toolWells(block)` filters by `BUILT_TOOLS`.
- `assets/js/practice/render.ts` `renderToolsColumn` already draws one well per tool
  (`#practice-tool-{tool}`, `h3` from `practice.tool.{tool}`), typed by `BuiltTool = "metronome"`.
- `assets/js/practice/engine.ts` rebuilds the tools column on every `render()`, tracks
  `metronome.on` and `mediaPlaying` (from `Material.onPlayback`, clips and audio items), and
  detects focus changes in `syncMetronomeFocus()`.
- `assets/js/music/theory.ts` has `Tuning`, `TUNINGS`, `stringNames`, `openMidi(t)` (string 6 → 1:
  standard 40 45 50 55 59 64, Drop D 38 …, half-step down 39 44 49 54 58 63) and sharp-only
  `noteKey(pc)` → `fretboard.note.*`.
- `lib/fretmonk/plans.ex` selects `e.tuning` for each session block but `with_tablature/1` splits it
  off into the tablature payload, which is `nil` when the exercise has no notes; `with_fretboard/1`
  passes it only inside a non-Blank fretboard. **An exercise with a tuning but no tablature notes
  and no fretboard reaches the client without its tuning.**
- `config/config.exs` builds two esbuild profiles: `fretmonk` (`js/app.ts`) and `service_worker`
  (`js/sw.ts`). No CSP header is set.
- Catalog keys `tuner.string`, `tuner.frequency`, `tuner.help`, `tuner.permission.*`,
  `tuner.denied.*`, `tuner.listening`, `tuner.flat`, `tuner.inTune`, `tuner.sharp` exist in
  `docs/system-design/strings.*.json` but not yet in `assets/js/i18n/locales/*.json`.
- `assets/js/i18n/format.ts` (the client's one formatter) has `formatDecimal(value, digits)`.

---

## R-01 Pitch detection algorithm

- **Decision:** McLeod Pitch Method (MPM): normalized square difference function (NSDF) over a
  2,048-sample window, key-maximum picking with `k = 0.93`, parabolic interpolation of the chosen
  peak, frequency = `sampleRate / interpolatedLag`. Implemented once as a pure TypeScript function
  `detectPitch(samples, sampleRate, options)` in `assets/js/practice/pitch.ts` returning
  `{frequency, clarity, rms}` or `null`.
- **Rationale:** the constitution allows YIN or McLeod (Stack row "Tuner"). MPM's NSDF is
  amplitude-normalized and its clarity (the NSDF peak height, 0…1) is a ready-made confidence value
  for the "pitched vs noise" decision the spec requires (FR-012, SC-006). Key-maximum picking makes
  it less prone than plain autocorrelation to octave-down errors on the strong second harmonic of a
  low guitar string. Parabolic interpolation gives sub-sample lag precision: at 48 kHz the 1st string
  (329.6 Hz, period ≈ 145.6 samples) would show ≈ 12 cents of error per whole sample without it;
  with it the error on clean harmonic signals is a fraction of a cent, well inside the 3-cent budget
  (FR-009).
- **Alternatives considered:** YIN (cumulative mean normalized difference) — equally accurate, but
  its aperiodicity threshold is less directly usable as a 0…1 clarity and it needs the same
  interpolation; FFT/harmonic product spectrum — needs very long windows for 1-cent resolution at
  82 Hz (latency) and is weak on the low strings; a third-party library (e.g. `pitchy`) — adds a
  dependency for ~80 lines of code and its build would have to be inlined into the worklet anyway.

## R-02 Where detection runs and how the AudioWorklet is loaded

- **Decision:** an `AudioWorkletProcessor` (`fm-tuner-tap`) copies 128-sample render quanta into a
  512-sample hop buffer and posts each full hop (transferring its buffer) to the main thread. The
  main-thread `Tuner` controller keeps a 2,048-sample ring, runs `detectPitch` once per hop
  (≈ 10.7 ms at 48 kHz, ≈ 11.6 ms at 44.1 kHz) and updates the view at most once per animation
  frame. The processor source is a string constant in `assets/js/practice/tuner_worklet.ts`, bundled
  into `app.js`, and loaded with `audioContext.audioWorklet.addModule(URL.createObjectURL(new
  Blob([source], {type: "text/javascript"})))`; the Blob URL is revoked after `addModule` resolves.
- **Rationale:** the stack mandates AudioWorklet for capture (Stack row "Tuner"), and the project
  guidelines allow only the `app.js`/`app.css` bundles. A Blob URL keeps the processor inside
  `app.js`, so the tuner works offline once the session has loaded (FR-016, Principle I) without a
  new esbuild profile or a service-worker cache entry. No CSP is set, so `blob:` script URLs are
  allowed. Running `detectPitch` on the main thread keeps it a plain importable module that Vitest
  exercises directly; its cost (2,048 × ≈700 lags ≈ 1.4 M multiply-adds per hop, < 2 ms) is far
  below the hop period. The worklet does no allocation in `process()` beyond swapping two
  preallocated hop buffers.
- **Alternatives considered:** detection inside the worklet — needs the detector duplicated or
  inlined as a string, which makes it untestable as a module; a separate esbuild entry
  (`tuner_worklet.js`) like `sw.js` — works, but must be cached by the service worker for offline
  use and adds a build profile; `AnalyserNode` + `getFloatTimeDomainData` polling — not the mandated
  API and polling cadence depends on timers; `ScriptProcessorNode` — deprecated.

## R-03 Audio context and microphone constraints

- **Decision:** the tuner owns its own `AudioContext`, created and resumed inside the click handler
  of "Allow microphone" / "Start tuner" / "Try again", and closed when listening stops. The
  microphone is opened with `navigator.mediaDevices.getUserMedia({audio: {echoCancellation: false,
  noiseSuppression: false, autoGainControl: false, channelCount: 1}})`. The graph is
  `MediaStreamAudioSourceNode → AudioWorkletNode` (the worklet node is not connected to the
  destination, so nothing is played back). Stopping stops every track, disconnects the nodes,
  closes the context, and clears the ring.
- **Rationale:** a separate context isolates the metronome's look-ahead scheduling (Principle III,
  5 ms) from worklet loading and microphone graph changes, and closing it on stop releases the
  device's audio input (browser "recording" indicator goes away), which is the privacy-first
  behavior the spec chose (stop on block change, on "Stop tuner", on view close). Echo
  cancellation, noise suppression and automatic gain control distort pitch and level; the tuner
  needs the raw signal. Not connecting to the destination guarantees no feedback loop.
- **Alternatives considered:** reuse `PracticeAudio`'s shared context — its `AudioContextLike` type
  has no worklet or media-stream API, and keeping one context alive with a mic graph attached while
  the metronome schedules was judged a needless timing risk; keeping the microphone open across
  blocks — rejected by the spec (Clarifications: "When does listening stop?").

## R-04 Failure classification

- **Decision:** map the outcome of opening the microphone to one of five tuner errors:

  | Condition | Tuner error | Catalog keys |
  |---|---|---|
  | `navigator.mediaDevices?.getUserMedia` missing, `AudioWorkletNode`/`AudioContext` missing, or `addModule` rejects | `unsupported` | `tuner.unsupported.title/text` |
  | `DOMException` `NotAllowedError` or `SecurityError` | `denied` | `tuner.denied.title/text` (existing) |
  | `NotFoundError`, `OverconstrainedError`, `TypeError` from constraints | `missing` | `tuner.missing.title/text` |
  | `NotReadableError`, `AbortError`, `AudioContext` fails to reach `running` within 2 s | `in_use` | `tuner.in_use.title/text` |
  | A live track fires `ended`, or `navigator.mediaDevices` `devicechange` leaves the active device absent | `disconnected` (start state with message) | `tuner.disconnected.text` |

  Any other rejection falls back to `missing` (the conservative, actionable message). Each error
  except `disconnected` shows the notice and an outline "Try again" button (`tuner.retry`); "Try
  again" is itself a user press, so it reopens the microphone directly.
- **Rationale:** these are the `DOMException` names browsers use for the cases EC-6.1–6.3 list;
  the spec requires each to be distinct (FR-011) and "unsupported" to read like "no microphone"
  with a browser hint (US4-4). A context stuck in `suspended` after a press usually means the
  device is held exclusively by another program.
- **Alternatives considered:** reading `navigator.permissions.query({name: "microphone"})` before
  asking — not available in every browser and would let the tuner skip the explanation; the spec
  makes the press the only trigger.

## R-05 Pitched-sound decision, silence and range

- **Decision:** a window is a **pitched reading** only when all of: RMS ≥ `0.0056` (≈ −45 dBFS);
  MPM clarity ≥ `0.90`; frequency within 70–1,000 Hz. Otherwise it is "no pitch". The thresholds are
  constants exported from `pitch.ts` (`SILENCE_RMS`, `MIN_CLARITY`, `MIN_HZ`, `MAX_HZ`) so tests pin
  them.
- **Rationale:** the spec fixes the range (70–1,000 Hz) and asks the plan to fix the confidence
  threshold. 0.90 is the conventional MPM clarity cut-off for monophonic instruments; white and pink
  noise produce NSDF peaks well below it, and an isolated click produces no repeated period. The
  RMS gate turns room hiss into silence (state 3). Tests (R-08) confirm ≥ 95 % of noise windows
  are rejected and every synthesized pluck is accepted.
- **Alternatives considered:** adaptive noise floor — more moving parts than the spec needs;
  0.8 clarity — accepts more noisy windows; 0.95 — drops the decaying tail of real plucks too early.

## R-06 Display rules (pure model)

- **Decision:** `assets/js/practice/tuner_model.ts` holds the pure rules:
  - nearest note: `midi = round(69 + 12·log2(f / 440))`; pitch class `midi mod 12`, spelled with
    flats in half-step down and sharps otherwise, no octave (theory.ts `noteKey(pc, spelling)`);
  - reference: chromatic → `440·2^((midi − 69)/12)` of the nearest note; string mode → open-string
    frequency of `openMidi(tuning)[6 − string]`;
  - `cents = 1200·log2(f / reference)`, `rounded = Math.round(cents)` (with `-0` normalized to `0`);
  - status: `|rounded| ≤ 5` → in tune; `< −5` → flat; `> 5` → sharp; amount = `|rounded|`;
  - needle offset = `clamp(cents, −50, 50) / 50` (−1 … 1);
  - display smoothing: the frequency shown is the median of the last three pitched readings
    (fewer right after onset, so the first reading is not delayed); a reading older than 1,000 ms
    with no newer pitched reading clears the display (state 3).
- **Rationale:** keeps every acceptance scenario of US1/US3 testable without audio. The median of
  three removes single-window octave jumps while adding at most two hops (≈ 22 ms) of latency.
  The clearing check runs on each processed hop (hops keep arriving while listening, silence
  included), so no `setTimeout` is needed.
- **Alternatives considered:** exponential smoothing of cents — lags the needle on a re-pluck;
  a 1-second `setTimeout` — duplicates a clock the hop stream already provides.

## R-07 Latency budget (FR-010, SC-002)

- **Decision:** budget from pluck onset to a painted reading: window fill ≤ 2,048 samples
  (42.7 ms at 48 kHz, 46.4 ms at 44.1 kHz) + one hop of alignment (≤ 11.6 ms) + detection (< 2 ms)
  + at most one animation frame (16.7 ms) + audio input latency (device, typically 10–40 ms)
  ≈ 80–120 ms < 200 ms. The automated check (Vitest) feeds a synthesized pluck, hop by hop, into the
  same `Tuner` frame-processing path used in production and asserts the first pitched reading
  arrives within the hops covering ≤ 200 ms of audio after onset (in practice ≤ 6 hops). The
  real-device measurement is listed under "Pre-merge manual verification".
- **Rationale:** Principle III requires automated verification or a documented measurement; the
  detector-side budget is automatable, the device input latency is not.
- **Alternatives considered:** a 4,096-sample window for lower-string stability — doubles latency
  for no accuracy gain above 70 Hz.

## R-08 Test signals and accuracy verification (FR-009, SC-001, SC-006)

- **Decision:** `assets/test/support/tuner_signals.ts` synthesizes, at 44.1 kHz and 48 kHz:
  - **pluck(f, cents):** additive harmonic tone at `f·2^(cents/1200)` with 8 partials
    (amplitudes `1/n`), per-partial exponential decay (faster for higher partials), a 5 ms
    filtered-noise attack burst and a small amount of white noise (−40 dB);
  - **white noise**, **pink noise** (Voss–McCartney), **percussive clicks** (decaying noise bursts
    at random intervals), and silence.
  Vitest cases: 18 targets (6 strings × 3 tunings) × deviations {0, −25, −10, +10, +25} cents ×
  2 sample rates → `|measuredCents − trueCents| < 3`, plus a 1-cent resolution check (adjacent
  whole-cent offsets yield different rounded readings). Noise cases assert ≥ 95 % of windows give no
  pitched reading. A pluck one octave above the 6th string with that string chosen reads ≈ +1,200
  cents with the needle pinned at +1.
- **Rationale:** these are exactly the cases the clarified spec lists; synthetic signals with known
  frequency make the error measurable. Inharmonic partials are deliberately not modeled: the
  "true" pitch of an inharmonic string is ill-defined and the spec measures against the fundamental.
- **Alternatives considered:** recorded guitar samples in the repository — unknown ground truth and
  binary fixtures; Karplus–Strong synthesis — its integer delay line detunes the reference itself.

## R-09 Exercise tuning in the session payload

- **Decision:** add a top-level `tuning` key (`"standard" | "drop_d" | "half_step_down"`) to every
  block of the practice `load` reply by keeping `:tuning` on the row in `Plans.with_tablature/1`
  (it is still passed into the tablature payload). `session.ts` maps it to `PracticeBlock.tuning`,
  defaulting to `"standard"` when absent (older cached replies) or unknown.
- **Rationale:** the spec says the tuning comes from the block's exercise (FR-007), and the server
  already selects it; it is only dropped on the way out when the exercise has no tablature notes and
  no fretboard. Reading it from `tablature?.tuning ?? fretboard?.tuning` on the client would show
  standard-tuning targets for a Drop D exercise that has no tablature yet — a wrong reading. This is
  an additive key of an existing stored field: no migration, no new stored data, no new endpoint,
  so it stays within the spec's "no data model change and no new server data" (nothing new is
  stored; the value already belongs to the exercise).
- **Alternatives considered:** client-side derivation from tablature/fretboard — wrong for exercises
  with neither (above); a new endpoint — a round trip the session does not need (Principle II).

## R-10 "Explanation seen" flag

- **Decision:** `localStorage` key `fretmonk:tuner:explained` = `"1"`, device-wide (not per owner),
  read through a small module `assets/js/practice/tuner_explained.ts` that never throws; a storage
  failure keeps the value in memory for as long as the engine lives (same pattern as
  `mute_preference.ts`). It is written immediately before `getUserMedia` is called on the
  "Allow microphone" press.
- **Rationale:** the spec says "remembered on the user's device only, not on the account"; the
  `fretmonk:` prefix follows the existing key convention (feature 020). No legacy key exists, so no
  migration.
- **Alternatives considered:** per-owner key like the mute preference — the spec scopes it to the
  device; IndexedDB — unnecessary for one boolean.

## R-11 Ambient-sound notice

- **Decision:** the engine passes `ambient = metronome.on || mediaPlaying` to the tuner on every
  change of either (`onBeat` start/stop handlers, `Material.onPlayback`); the notice
  (`#tuner-ambient`, `tuner.ambient`) shows only while the tuner is listening and `ambient` is true.
  The tuner never stops other playback.
- **Rationale:** reuses state the engine already tracks for the metronome-mute feature; covers
  clips and the audio player as the spec chose.

## R-12 Lifecycle in the engine

- **Decision:** a single `Tuner` instance per engine (constructed with injectable `MicrophoneFactory`,
  `clock`, `explained` storage). The engine calls `tuner.stop()` when the focused block changes
  (inside the same focus-change branch as `syncMetronomeFocus`), when the summary shows, on
  `pagehide`, and in `destroy()`. The panel element is rebuilt by `render()` from
  `tuner.viewState()`; live readings are written in place into the current panel's elements
  (`#tuner-note`, `#tuner-frequency`, `#tuner-needle`, `#tuner-status`) on each animation frame, so
  a re-render never interrupts listening. The status line is a separate `role="status"` region
  updated only when its text changes (avoids flooding screen readers at frame rate).
  `disconnected()`/`reconnected()` of the LiveView hook do not touch the tuner (it needs no server).
- **Rationale:** mirrors how the metronome panel is rebuilt from state while beats update in place;
  keeps the 1,560-line engine change small (wiring only), with the logic in new modules.

## R-13 Design-system conformance and the accent-fill rule

- **Decision:** the tuner is drawn per `03-domain-components.md` §9 and §27 and the "States" board
  (`docs/system-design/screens/states.png`, source `Estados.dc.html`). "Allow microphone" and
  "Start tuner" use the primary (accent-filled) button the design specifies. Because the session
  already has a primary control in view (the timer's start), the runtime conformance audit's
  "at most one accent fill" check would count two; the plan records this as a deviation in
  `06-screens.md` (Practice session row stays "Deviations recorded") and sets
  `ACCENT_EXCEPTIONS["/practice"]` accordingly in `e2e/support/conformance.ts` only if the audit
  run with a tuner block confirms the count. New elements not drawn in the design (compact start
  state, string-mode chips cleared by a second press, four distinct error texts, disconnection
  message, ambient notice, "Stop tuner") are documented in `03-domain-components.md` §9 in the same
  pull request (Principle VIII, rule 4). New CSS uses only `--fm-*` tokens; the needle glide uses
  `--fm-motion-duration-fast` and is disabled under `prefers-reduced-motion: reduce`.
- **Alternatives considered:** a secondary "Start tuner" to avoid the exception — contradicts the
  clarified spec ("primary Start tuner button").

## R-14 Frequency formatter

- **Decision:** `formatFrequency(hz)` in `assets/js/i18n/format.ts` returns
  `t("tuner.frequency", {value: formatDecimal(hz, 1)})` ("82.4 Hz", "82,4 Hz"); the element carries
  the tabular-figures class already used for numerals. No server twin is added: the server never
  formats a frequency (the tuner has no server-rendered text).
- **Rationale:** Principle VIII rule 3 requires exactly one client formatter per data format; the
  frequency is a new format used only on the client. Recorded in `04-patterns.md` §5.3 in the same
  PR.

## R-15 Browser tests with a fake microphone

- **Decision:** `e2e/support/microphone.ts` installs, via `page.addInitScript`, a replacement for
  `navigator.mediaDevices.getUserMedia` that either rejects with a chosen `DOMException` name, or
  resolves with a `MediaStream` from an `OscillatorNode` (frequency settable from the test through
  `window.__fmMic.setFrequency(hz)` / `silence()`), and can end its track
  (`window.__fmMic.disconnect()`) to simulate unplugging. It also counts calls, so tests assert no
  request happens before a press (SC-003). Real `AudioContext` + AudioWorklet run in Chromium.
- **Rationale:** deterministic, per-test, and needs no browser launch flags (Chromium's
  `--use-file-for-fake-audio-capture` is worker-wide and cannot simulate denial or "in use").
- **Alternatives considered:** `context.grantPermissions(["microphone"])` with Chromium fake devices —
  cannot produce chosen frequencies per test or the error cases.
