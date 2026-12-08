// Pure tempo helpers of the metronome: limits, steps and tap tempo (R-11).

export const MIN_BPM = 40
export const MAX_BPM = 240

export type StepDelta = -5 | -1 | 1 | 5

/** A tap more than this long after the previous one starts a new sequence. */
const TAP_RESET_MS = 2000
/** 5 timestamps are 4 intervals. */
const TAP_KEEP = 5

export function clampBpm(n: number): number {
  return Math.min(MAX_BPM, Math.max(MIN_BPM, Math.round(n)))
}

export function step(bpm: number, delta: StepDelta): number {
  return clampBpm(bpm + delta)
}

/** False when the tempo is already at the limit the step points to. */
export function canStep(bpm: number, delta: StepDelta): boolean {
  return delta > 0 ? bpm < MAX_BPM : bpm > MIN_BPM
}

export type TapState = {times: number[]}

export function tap(state: TapState, nowMs: number): {state: TapState; bpm: number | null} {
  const previous = state.times[state.times.length - 1]
  if (previous === undefined || nowMs - previous > TAP_RESET_MS) {
    return {state: {times: [nowMs]}, bpm: null}
  }
  const times = [...state.times, nowMs].slice(-TAP_KEEP)
  const mean = (times[times.length - 1] - times[0]) / (times.length - 1)
  return {state: {times}, bpm: mean > 0 ? clampBpm(60000 / mean) : MAX_BPM}
}
