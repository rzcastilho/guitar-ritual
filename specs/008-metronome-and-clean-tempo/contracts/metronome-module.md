# Contract: Client modules (metronome, tempo, tempo log)

TypeScript under `assets/js/practice/`, bundled into `app.js` by esbuild, used only by the
`PracticeEngine` hook. All time and audio sources are injectable so Vitest runs them on a simulated
clock (R-16). No module touches the network.

## `audio.ts` (new, extracted from `chime.ts`)

```ts
export type AudioContextLike = /* existing chime type + */ {
  readonly outputLatency?: number
  getOutputTimestamp?(): {contextTime: number; performanceTime: number}
  addEventListener?(type: "statechange", cb: () => void): void
}
export class PracticeAudio {
  constructor(opts?: {createContext?: () => AudioContextLike | null})
  get context(): AudioContextLike | null
  /** Create + resume inside a user gesture; resolves true when `running` within `timeoutMs` (default 1000). */
  unlock(timeoutMs?: number): Promise<boolean>
  onStateChange(cb: (running: boolean) => void): () => void
}
```

`Chime` receives the shared `PracticeAudio` instead of creating its own context (behavior unchanged).

## `metronome.ts` (new)

```ts
export type Signature = "2/4" | "3/4" | "4/4" | "6/8"
export const BEATS: Record<Signature, number> = {"2/4": 2, "3/4": 3, "4/4": 4, "6/8": 6}
export type Beat = {time: number; index: number; beat: number; beats: number} // time: audio seconds
export type MetronomeDeps = {
  audio: PracticeAudio
  driver?: {every(ms: number, fn: () => void): () => void}   // default setTimeout loop, 25 ms
  hidden?: () => boolean                                     // default document.visibilityState
  onVisibility?: (cb: () => void) => () => void
  frame?: (cb: (now: number) => void) => number              // default requestAnimationFrame
  visualNow?: () => number                                   // default performance.now (blocked-audio clock)
}
export class Metronome {
  constructor(deps: MetronomeDeps)
  readonly bpm: number; readonly signature: Signature; readonly on: boolean
  readonly soundState: "idle" | "running" | "blocked"
  setBpm(bpm: number): void            // clamps 40–240; applies from the next click, grid re-anchored there
  setSignature(sig: Signature): void   // applies at the next measure start
  start(): Promise<void>               // call from the click handler; unlocks audio (R-08)
  stop(): void                         // cancels all scheduled nodes; indicator to rest
  setMuted(reason: "video", muted: boolean): void  // gain bus only (R-09)
  onBeat(cb: (b: Beat) => void): () => void        // fired by the rAF loop when the beat is heard
  onSoundState(cb: (s: "idle" | "running" | "blocked") => void): () => void
  destroy(): void
}
```

Guarantees (each a Vitest case):

1. Click `k` of a run is scheduled at `anchor + k·60/bpm` (no accumulation); intervals within
   5 ms and drift < 1 click over 600 s at 40/120/240 bpm, with jittered driver ticks and a hidden
   period whose driver gaps reach 60 s (horizon 75 s hidden, 0.12 s visible).
2. Beat 0 of every measure uses the accent click (higher frequency, e.g. 1760 Hz vs 1000 Hz,
   30 ms envelope); other beats the normal click.
3. `setBpm` while on: no click lost or doubled, the next click keeps its time, following clicks use
   the new interval; nodes beyond it are stopped and disconnected.
4. `setSignature` while on: current measure finishes with the old beat count.
5. `setMuted` never changes any `start(when)`; bus gain 0 within one `currentTime` step.
6. `start()` with a context that never reaches `running` → `soundState = "blocked"`, `onBeat` keeps
   firing from the visual clock at the same tempo; a later `statechange` to running re-anchors on the
   audio clock at the next beat and sets `running`.
7. `onBeat` fires when `getOutputTimestamp` maps `time` to ≤ now (≤ one frame late).

## `tempo.ts` (new, pure)

```ts
export const MIN_BPM = 40, MAX_BPM = 240
export function clampBpm(n: number): number
export function step(bpm: number, delta: -5 | -1 | 1 | 5): number
export function canStep(bpm: number, delta: -5 | -1 | 1 | 5): boolean  // false when already at the limit
export type TapState = {times: number[]}
export function tap(state: TapState, nowMs: number): {state: TapState; bpm: number | null}
```

`tap`: gap > 2000 ms since the previous tap → `{times: [now]}`, `bpm: null`; otherwise keeps the
last 5 times (4 intervals) and returns `clampBpm(Math.round(60000 / mean))`. 500 ms taps → 120.

## `tempo_log.ts` (new, pure + small class)

```ts
export type TempoEntry = {id: string; exercise_id: string | null; exercise_name: string; bpm: number;
                          logged_at: string; pending: boolean; local_seq: number}
export class TempoLog {
  static from(serverEntries: ServerTempoEntry[], pendingFacts: Fact[]): TempoLog
  history(exerciseId: string): TempoEntry[]          // oldest → newest
  last(exerciseId: string): TempoEntry | null
  ofDay(date: string, zone: string): TempoEntry[]    // time_zone.ts localDateFor
  add(entry: Omit<TempoEntry, "local_seq" | "pending">): TempoEntry  // pending = true
  remove(id: string): TempoEntry | null
  setPending(ids: Set<string>): void
}
export function openingTempo(block: {exercise_id: string; start_bpm: number; target_bpm: number},
                             log: TempoLog): {bpm: number; origin: "last" | "start"; date?: string; target: number}
export class LogGuard { constructor(now?: () => number); accept(): boolean } // 1000 ms window
```

## `mute_preference.ts` (new)

```ts
export function readMuteVideo(ownerId: string | null, storage?: Storage): boolean   // default false
export function writeMuteVideo(ownerId: string | null, on: boolean, storage?: Storage): void
```

Key `guitar-ritual:metronome:mute-video:<owner_id>`; exceptions swallowed (in-memory value used).

## `engine.ts` (changed) — integration points

- `PracticeAudio` created once per hook; passed to `Chime` and `Metronome`.
- On focus change: if block has `metronome` (and `start_bpm`), render metronome area, set
  `bpm = openingTempo(...)`, keep `on`/`signature`; else `metronome.stop()`, `on = false`, render the
  006 tools panel.
- `Material` exposes `onPlayback(cb: (playing: boolean) => void)` from 007 `ClipController.onChange`;
  the engine maps it to `metronome.setMuted("video", pref && playing)`; block change clears it.
- Log press: `LogGuard.accept()` → `TempoLog.add` → `outbox.enqueue(tempo_logged)` → re-render list,
  announce. Delete: `TempoLog.remove` → re-render, move focus → `outbox.withdraw(id)`.
- Outbox `change` → `TempoLog.setPending(outbox.pendingEntryIds())` → markers.
- `destroyed()` → `metronome.destroy()` (no clicks after leaving the screen).
- Test probe: when the engine element has `data-metronome-probe` (rendered only when compiled with
  `:test_routes`), `window.__metronomeProbe = {clicks: number[], paints: number[]}` records scheduled
  click times and indicator paint times mapped to `performance.now()`.
