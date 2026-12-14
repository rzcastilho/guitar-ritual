# Contract: recorder engine modules (TypeScript)

Signatures that tasks and tests build against. They are flat modules in `assets/js/practice/`,
matching `tuner.ts`, `metronome.ts` and `timer.ts`. None of them imports `outbox.ts` or `store.ts`,
calls `pushEvent` or `fetch`, or emits a measurement event.

## 1. `recorder_model.ts` (pure)

```ts
export const MAX_TAKE_MS = 120_000
export const MIME_CANDIDATES = ["audio/webm;codecs=opus", "audio/mp4;codecs=mp4a.40.2", "audio/mp4", "audio/ogg;codecs=opus"]
export function chooseMimeType(isSupported: (type: string) => boolean): string   // "" when none
export function elapsedText(ms: number): string        // formatClipTime(floor(ms/1000)), "0:42"
export function limitText(limitMs: number): string     // "2:00"
export function limitFraction(ms: number, limitMs: number): number   // clamp 0..1, the 6-point bar
```

## 2. `recorder_capture.ts` (microphone + MediaRecorder adapter)

```ts
import type {MicError} from "./microphone"     // reuses classify()
export type CaptureEvents = {
  onStarted(): void                             // MediaRecorder "start"
  onEnded(): void                               // track ended (disconnection)
}
export interface Capture {
  /** Stops the recorder, stops every track synchronously, resolves with the joined chunks. */
  stop(): Promise<{audio: Blob; mimeType: string}>
  /** Releases everything and drops the data (pagehide/destroy). */
  abort(): void
}
/** Rejects with {error: MicError}. "unsupported" when getUserMedia or MediaRecorder is missing. */
export type CaptureFactory = (events: CaptureEvents) => Promise<Capture>
export const openCapture: CaptureFactory
```

Constraints: `getUserMedia` constraints as R-01, `start(1000)`, `audioBitsPerSecond: 128_000`. The
`stop()` safety timeout is 2 s (R-05).

## 3. `recorder_store.ts` (IndexedDB)

```ts
export type RecordingRecord = {id: string; owner_id: string; exercise_id: string; recorded_at: number; duration_ms: number; mime_type: string; audio: Blob}
export type StoreFailure = "no_space" | "save_failed"
export interface RecordingStore {
  list(ownerId: string, exerciseId: string): Promise<RecordingRecord[]>   // newest first; [] on read failure
  add(record: RecordingRecord): Promise<void>                             // rejects with {failure: StoreFailure}
  remove(id: string): Promise<void>
}
export const DB_NAME = "fretmonk-recordings", DB_VERSION = 1, STORE = "recordings", INDEX = "by_owner_exercise"
export class IdbRecordingStore implements RecordingStore { static open(factory: IDBFactory): Promise<IdbRecordingStore> }
export class MemoryRecordingStore implements RecordingStore { failNext?: StoreFailure }   // tests
export function recordingStore(): Promise<RecordingStore | null>   // lazy, opened once; null when IndexedDB is refused
export function setRecordingStore(store: RecordingStore | null): void  // test seam
```

## 4. `recorder_playback.ts`

```ts
export type PlaybackSource = {kind: "take"} | {kind: "recording"; id: string}
export type PlaybackEvents = {onChange(): void; onUnplayable(source: PlaybackSource): void}
export class RecorderPlayback {
  constructor(events: PlaybackEvents, createAudio?: () => HTMLAudioElement)
  toggle(source: PlaybackSource, audio: Blob): void   // play, or pause when it is the current one
  stop(): void                                        // pauses, revokes the URL
  current(): PlaybackSource | null
  positionMs(): number
  playing(): boolean
  destroy(): void
}
```

## 5. `recorder.ts` (controller; data-model § 5–6)

```ts
export type RecorderDeps = {
  capture?: CaptureFactory
  store?: () => Promise<RecordingStore | null>
  explained?: ExplainedFlag                 // shared with the tuner (R-08)
  clock?: {now(): number}                   // ms, monotonic
  wallClock?: () => number                  // Date.now, for recorded_at
  scheduler?: {set(fn: () => void, ms: number): unknown; clear(handle: unknown): void}
  limitMs?: number                          // default MAX_TAKE_MS; e2e seam window.__fmRecorderLimitMs
  playback?: RecorderPlayback
  announce?: (text: string) => void         // the well's polite region
}
export class Recorder {
  constructor(deps?: RecorderDeps)
  viewState(): RecorderViewState
  onChange(listener: (state: RecorderViewState) => void): () => void
  focusBlock(blockId: string | null, exerciseId: string | null, ownerId: string | null): void
  allow(): void                 // writes the flag, then start()
  start(): void                 // no-op while storageError === "no_space" or a take is held
  stop(): void                  // "Stop recording"
  interrupt(): void             // tuner started: same as stop(), endedBy "tuner"
  togglePlay(source: PlaybackSource): void
  keep(): Promise<void>
  discard(): void
  armDelete(id: string): void   // first press; a second press on the same id deletes
  disarm(): void                // blur, Escape, press elsewhere
  setMetronome(on: boolean): void
  explainedChanged(): void      // re-reads the shared flag (tuner pressed Allow)
  pageHidden(): void            // stop + drop the active take; keep held takes
  destroy(): void               // release everything, drop every take
  readonly active: boolean      // starting or recording, for the engine's arbitration
}
```

## 6. Engine wiring (`engine.ts`)

| Trigger | Engine action |
|---|---|
| Click `#recorder-allow`, `#recorder-start` or `#recorder-retry` | `tuner.stop()`, `material.pause()`, then `recorder.allow()` or `recorder.start()` |
| Click `#tuner-allow`, `#tuner-start` or `#tuner-retry` | `recorder.interrupt()` before the existing tuner call |
| Click `#recorder-stop` | `recorder.stop()`; pending focus `#recorder-review-play` |
| Click `#recorder-keep` or `#recorder-discard` | `keep()` or `discard()`; pending focus `#recorder-start` |
| Click `[data-recording-play]` or `#recorder-review-play` | `togglePlay(...)` |
| Click `[data-recording-delete]` | `armDelete(id)` |
| Focus out of the button, Escape, or a press elsewhere | `disarm()` |
| `syncMetronomeFocus` (block change) | `recorder.focusBlock(block.id, block.exerciseId, ownerId())` |
| Summary shown | `recorder.stop()` |
| `syncAmbient` | `recorder.setMetronome(metronome.on)` |
| Tuner phase change after an allow | `recorder.explainedChanged()` |
| `pagehide` | `recorder.pageHidden()` |
| `destroy()` | `recorder.destroy()` |
| `visibilitychange` to visible | reload the list (two tabs: the next view shows new rows) |

`session.ts`: `BUILT_TOOLS = ["metronome", "tuner", "recorder"]`. `toolWells` drops `recorder` when
`exerciseId === null`. `render.ts`: `BuiltTool` adds `"recorder"`, and `renderRecorderPanel(state)`
is added.
