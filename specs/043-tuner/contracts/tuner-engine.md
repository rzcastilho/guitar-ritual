# Contract: tuner client modules

TypeScript modules under `assets/js/`. Signatures are the contract tests are written against; bodies
belong to the implementation.

## 1. Music theory additions (`assets/js/music/theory.ts`)

```ts
export type Spelling = "sharp" | "flat"
export function spellingFor(t: Tuning): Spelling              // half_step_down → "flat", else "sharp"
export function noteKey(pc: number, spelling?: Spelling): string
// sharp (default, unchanged): fretboard.note.{c,cs,d,ds,e,f,fs,g,gs,a,as,b}
// flat: fretboard.note.{c,db,d,eb,e,f,gb,g,ab,a,bb,b}   (5 new catalog keys: db eb gb ab bb)
export function midiFrequency(midi: number): number          // 440 · 2^((midi − 69)/12)
export function nearestMidi(frequency: number): number       // round(69 + 12·log2(f/440))
export function stringTarget(t: Tuning, string: 1|2|3|4|5|6): {midi: number; frequency: number; pc: number}
```

## 2. Pitch detector (`assets/js/practice/pitch.ts`)

```ts
export const WINDOW = 2048
export const HOP = 512
export const MIN_HZ = 70
export const MAX_HZ = 1000
export const MIN_CLARITY = 0.9
export const SILENCE_RMS = 0.0056
export type PitchFrame = {frequency: number; clarity: number; rms: number; pitched: boolean}
export function detectPitch(samples: Float32Array, sampleRate: number): PitchFrame
```

- Pure, allocation-bounded (reuses an internal NSDF buffer per window size), no DOM, no Web Audio.
- `pitched` per [data-model.md § 4](../data-model.md).

## 3. Tuner model (`assets/js/practice/tuner_model.ts`)

```ts
export type TunerStatus = "in_tune" | "flat" | "sharp"
export type TunerReading = {
  frequency: number; pc: number; cents: number; rounded: number
  status: TunerStatus; amount: number; needle: number; at: number
}
export function readingFor(frequency: number, at: number, tuning: Tuning, string: 1|2|3|4|5|6 | null): TunerReading
export function statusText(r: TunerReading): string         // tuner.in_tune | tuner.flat | tuner.sharp
export class ReadingTracker {                                // median of 3 + 1 s hold
  push(frame: PitchFrame, now: number): number | null        // smoothed frequency or null
  current(now: number): number | null
  reset(): void
}
export const HOLD_MS = 1000
export const IN_TUNE_CENTS = 5
export const DIAL_CENTS = 50
```

## 4. Microphone adapter (`assets/js/practice/microphone.ts`)

```ts
export type MicError = "denied" | "missing" | "in_use" | "unsupported"
export type MicEvents = {onHop(samples: Float32Array, sampleRate: number): void; onEnded(): void}
export interface Microphone { stop(): void }
export type MicrophoneFactory = (events: MicEvents) => Promise<Microphone>   // rejects with {error: MicError}
export const openMicrophone: MicrophoneFactory     // real: AudioContext + getUserMedia + AudioWorklet (research R-02–R-04)
export function classify(error: unknown): MicError // DOMException name → MicError (research R-04)
```

- `openMicrophone` must be called synchronously from the press handler (the `AudioContext` is
  created and `resume()` called before the first `await`).
- Tests inject a fake factory that emits synthesized hops (`assets/test/support/fake_microphone.ts`).

## 5. Tuner controller (`assets/js/practice/tuner.ts`)

```ts
export type TunerDeps = {microphone?: MicrophoneFactory; clock?: {now(): number}; storage?: Storage}
export class Tuner {
  constructor(deps?: TunerDeps)
  viewState(): TunerViewState                  // what render.ts draws (phase, error, notice, string, tuning, ambient, reading)
  setTuning(t: Tuning): void
  setAmbient(on: boolean): void
  allow(): void                                // "Allow microphone": write flag, then start()
  start(): void                                // "Start tuner" / "Try again"
  stop(): void                                 // "Stop tuner" / focus change / summary / pagehide / destroy
  chooseString(n: 1|2|3|4|5|6): void           // toggles; second press on the same chip clears
  reset(): void                                // focus change: stop + string := null
  onChange(cb: (s: TunerViewState) => void): () => void   // phase/notice/ambient/string changes (re-render)
  onReading(cb: (r: TunerReading | null) => void): () => void  // at most once per animation frame
  destroy(): void
}
```

## 6. Engine wiring (`assets/js/practice/engine.ts`)

- `EngineDeps.tuner?: Tuner` (tests inject one with a fake microphone).
- Focus change (same branch as `syncMetronomeFocus`): `tuner.reset()`, `tuner.setTuning(block.tuning)`.
- Summary shown, `pagehide`, `destroy()`: `tuner.stop()` / `tuner.destroy()`.
- `metronome` on/off and `material.onPlayback`: `tuner.setAmbient(metronome.on || mediaPlaying)`.
- Clicks delegated by element id (see [ui-tuner.md](ui-tuner.md)).
- `disconnected`/`reconnected`: no tuner call.
- The engine never calls `pushEvent`, the outbox or the store for the tuner.
