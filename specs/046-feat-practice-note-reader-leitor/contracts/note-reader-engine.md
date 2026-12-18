# Contract: Note Reader engine (TypeScript)

Client module signatures and engine wiring. State and rules: [data-model.md](../data-model.md) §§ 2–6.
Decisions: [research.md](../research.md).

## 1. `assets/js/practice/pitch.ts` (changed)

```ts
export const MAX_HZ = 1000              // unchanged: the tuner's ceiling
export function detectPitch(samples: Float32Array, sampleRate: number, maxHz?: number): PitchFrame
// maxHz defaults to MAX_HZ; only the `pitched` test uses it (frequency >= MIN_HZ && frequency <= maxHz).
```

The tuner's call sites do not change.

## 2. `assets/js/music/theory.ts` (added)

```ts
/** Natural letter key ("c"…"b") and accidental symbol ("", "♯", "♭") of a pitch class in a spelling. */
export function accidental(pc: number, spelling: Spelling): {letter: "c" | "d" | "e" | "f" | "g" | "a" | "b"; symbol: "" | "♯" | "♭"}
/** Scientific-pitch octave of a MIDI number: floor(midi / 12) - 1 (C4 = 60). */
export function octaveOf(midi: number): number
```

## 3. `assets/js/practice/note_reader_model.ts` (new, pure, DOM-free)

```ts
export const NOTE_READER_MAX_HZ = 1400
export const STABLE_MS = 150
export const TRAIL_SIZE = 8

export type NoteReading = {
  frequency: number; midi: number; pc: number; octave: number
  cents: number; rounded: number; spelling: Spelling; at: number
}

export function noteReadingFor(frequency: number, at: number, spelling: Spelling): NoteReading

export class StableNoteTracker {
  /** Returns the midi number when the note has just become stable, otherwise null. */
  push(reading: NoteReading | null): number | null
  reset(): void
}

export class NoteTrail {
  /** Returns true when the entry was added. */
  add(midi: number): boolean
  clear(): void
  get entries(): readonly number[]
}
```

## 4. `assets/js/i18n/format.ts` (added; client-only formatters, Principle VIII rule 3)

```ts
export function formatNoteName(midi: number, spelling: Spelling): string     // "E2", "E♭2", "D♯3"
export function formatSolfegeName(midi: number, spelling: Spelling): string  // "Mi 2", "Mi♭ 2", "Ré♯ 3"
export function formatCents(rounded: number): string                         // "+20 cents", "−20 cents", "0 cents"
export function showsSolfege(): boolean                                       // catalog flag note_reader.show_solfege
// existing, reused: formatFrequency(hz) → "82.4 Hz" / "82,4 Hz"
```

## 5. `assets/js/practice/note_reader.ts` (new controller)

```ts
export type NoteReaderDeps = {
  microphone?: MicrophoneFactory          // default openMicrophone (shared with the tuner)
  explained?: ExplainedFlag               // the engine's shared instance
  storage?: Storage                       // only when `explained` is not given
  frame?: (callback: () => void) => void  // animation-frame scheduler; tests run at once
}

export class NoteReader {
  constructor(deps?: NoteReaderDeps)
  viewState(): NoteReaderViewState
  setSpelling(spelling: Spelling): void   // from spellingFor(block.tuning) on focus change
  setAmbient(on: boolean): void           // shown only while listening
  allow(): void                           // explain → marks the flag, then start()
  start(): void                           // synchronous from the press handler (audio context resume)
  stop(): void                            // releases, clears reading, trackers, trail; → start
  reset(): void                           // focus change: stop + clear error/notice; → idle phase
  onChange(cb: (s: NoteReaderViewState) => void): () => void      // phase, notice, ambient, trail, announcement
  onReading(cb: (r: NoteReading | null) => void): () => void       // at most once per animation frame
  destroy(): void
}
```

**Per hop** (`onHop(samples, sampleRate)`, only while `listening`):

1. Slide the 2,048-sample window by the hop; `audioMs += samples.length / sampleRate * 1000`.
2. Once the window is full: `frame = detectPitch(window, sampleRate, NOTE_READER_MAX_HZ)`.
3. `frequency = readingTracker.push(frame, audioMs)` (median of three, cleared after 1,000 ms).
4. `reading = frequency === null ? null : noteReadingFor(frequency, readingTracker.at, spelling)`.
5. `stable = stableTracker.push(reading)`. When non-null: `trail.add(stable)`; if
   `stable !== announced`, set `announced = stable` and notify `onChange` (the live region text and
   the trail redraw).
6. Schedule the reading paint for the next animation frame when `reading` changed.

**Microphone ended** (track `ended`): release, clear, `notice = "disconnected"`, phase `start`. No
restart.

**Guarantees.** No `pushEvent`, outbox, `fetch`, IndexedDB or measurement call. The only write is
`ExplainedFlag.mark()`. A start that resolves after `stop()`/`reset()`/`destroy()` closes the
microphone it got (the tuner's `attempt` counter).

## 6. `assets/js/practice/recorder.ts` (changed)

`Take.endedBy` value `"tuner"` is renamed `"displaced"`. `interrupt()` is unchanged in behavior: a
recording in progress stops into the review and the take is kept for the user's decision.

## 7. `assets/js/practice/session.ts` (changed)

```ts
export type ToolKey = "metronome" | "tuner" | "recorder" | "note_reader"
const TOOL_ORDER: ToolKey[] = ["metronome", "tuner", "recorder", "note_reader"]
export const BUILT_TOOLS: ToolKey[] = ["metronome", "tuner", "recorder", "note_reader"]
// toolWells: no extra condition for note_reader (no exercise and no owner needed).
```

## 8. `assets/js/practice/engine.ts` (changed)

| Hook | Note Reader call |
|---|---|
| constructor | `this.noteReader = deps.noteReader ?? new NoteReader({explained})`; subscribe `onChange` → `refreshNoteReader()`, `onReading` → `paintNoteReader()` |
| click `note-reader-allow` | `tuner.stop()`, `recorder.interrupt()`, `noteReader.allow()`; focus → `note-reader-stop` |
| click `note-reader-start` / `note-reader-retry` | `tuner.stop()`, `recorder.interrupt()`, `noteReader.start()`; focus → `note-reader-stop` |
| click `note-reader-stop` | `noteReader.stop()`; focus → `note-reader-start` |
| tuner allow/start/retry (existing) | adds `noteReader.stop()` |
| `startRecording` (existing) | adds `noteReader.stop()` |
| `syncAmbient()` | `noteReader.setAmbient(metronome.on \|\| mediaPlaying)` |
| `syncMetronomeFocus()` (focus change) | `noteReader.reset()`; `noteReader.setSpelling(spellingFor(block.tuning))` |
| `onPageHide` | `noteReader.stop()` |
| summary shown | `noteReader.stop()` (the well is not rendered) |
| `destroy()` | `noteReader.destroy()` |
| `toolsView()` | `panels.note_reader = renderNoteReaderPanel(noteReader.viewState())` |

`EngineDeps` gains `noteReader?: NoteReader` for tests.

## 9. `assets/js/plan/*` (changed)

```ts
// plan/render.ts
export const PLAN_TOOL_CHIPS = ["metronome", "tuner", "recorder", "note_reader"] as const
// plan/model.ts
| {op: "set_tool"; block_id: string; tool: "metronome" | "tuner" | "recorder" | "note_reader"; on: boolean}
```

The server channel accepts `"note_reader"` through `Tool.cast_settable/1`; no channel code changes.
