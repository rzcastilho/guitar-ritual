// Speed trainer: pure step arithmetic, validation and prefill (feature 052).

import {MIN_BPM, MAX_BPM, clampBpm} from "./tempo"

/** Widest possible increment: the whole tempo range. */
export const MAX_INCREMENT = MAX_BPM - MIN_BPM
export const MAX_BARS_PER_STEP = 64
export const DEFAULT_START = 60
export const DEFAULT_TARGET = 100
export const DEFAULT_INCREMENT = 5
export const DEFAULT_BARS = 4

export type TrainerMode = "fixed" | "trainer"
export type AtTarget = "hold" | "stop"
export type TrainerField = "start" | "target" | "increment" | "bars"
export type TrainerError =
  | "whole"
  | "bpm_range"
  | "target_above_start"
  | "increment_range"
  | "bars_range"

export type TrainerDraft = {
  start: string
  target: string
  increment: string
  bars: string
  atTarget: AtTarget
  errors: Partial<Record<TrainerField, TrainerError>>
}

export type TrainerSettings = {
  startBpm: number
  targetBpm: number
  increment: number
  barsPerStep: number
  atTarget: AtTarget
}

export type BarStep =
  | {kind: "step"; index: number; bpm: number; last: boolean}
  | {kind: "hold"; index: number; bpm: number}
  | {kind: "end"}

const WHOLE = /^\d+$/

/** Block range clamped to 40–240; 60/100 when target is not above start after clamping. */
export function prefillTrainer(startBpm: number | null, targetBpm: number | null): TrainerDraft {
  let start = DEFAULT_START
  let target = DEFAULT_TARGET
  if (startBpm !== null && targetBpm !== null) {
    const clampedStart = clampBpm(startBpm)
    const clampedTarget = clampBpm(targetBpm)
    if (clampedTarget > clampedStart) {
      start = clampedStart
      target = clampedTarget
    }
  }
  return {
    start: String(start),
    target: String(target),
    increment: String(DEFAULT_INCREMENT),
    bars: String(DEFAULT_BARS),
    atTarget: "hold",
    errors: {},
  }
}

/** The whole number a field holds, or null when it is not one (never corrected). */
function whole(text: string): number | null {
  const trimmed = text.trim()
  return WHOLE.test(trimmed) ? Number(trimmed) : null
}

/** Strict: never corrects a value. Every invalid field gets its own error. */
export function validateTrainer(
  draft: TrainerDraft,
): {ok: true; settings: TrainerSettings} | {ok: false; errors: Partial<Record<TrainerField, TrainerError>>} {
  const errors: Partial<Record<TrainerField, TrainerError>> = {}
  const start = whole(draft.start)
  const target = whole(draft.target)
  const increment = whole(draft.increment)
  const bars = whole(draft.bars)

  if (start === null) errors.start = "whole"
  else if (start < MIN_BPM || start > MAX_BPM) errors.start = "bpm_range"

  if (target === null) errors.target = "whole"
  else if (target < MIN_BPM || target > MAX_BPM) errors.target = "bpm_range"
  else if (start !== null && !errors.start && target <= start) errors.target = "target_above_start"

  if (increment === null) errors.increment = "whole"
  else if (increment < 1 || increment > MAX_INCREMENT) errors.increment = "increment_range"

  if (bars === null) errors.bars = "whole"
  else if (bars < 1 || bars > MAX_BARS_PER_STEP) errors.bars = "bars_range"

  if (Object.keys(errors).length > 0 || start === null || target === null || increment === null || bars === null) {
    return {ok: false, errors}
  }
  return {
    ok: true,
    settings: {startBpm: start, targetBpm: target, increment, barsPerStep: bars, atTarget: draft.atTarget},
  }
}

/** Number of tempo levels: the start, then one per increment, the last clamped to the target. */
export function stepCount(s: TrainerSettings): number {
  return 1 + Math.ceil((s.targetBpm - s.startBpm) / s.increment)
}

/** Tempo of step `index`: never above the target, so the last step is always the target. */
export function stepBpm(s: TrainerSettings, index: number): number {
  return Math.min(s.startBpm + index * s.increment, s.targetBpm)
}

/** What plays at 0-based `bar` since the run began. */
export function stepAtBar(s: TrainerSettings, bar: number): BarStep {
  const count = stepCount(s)
  const index = Math.floor(bar / s.barsPerStep)
  if (index < count) return {kind: "step", index, bpm: stepBpm(s, index), last: index === count - 1}
  if (s.atTarget === "stop") return {kind: "end"}
  return {kind: "hold", index: count - 1, bpm: s.targetBpm}
}

/** Adapter for `Metronome.setProgram`: BPM of the bar, or null to end playback at that bar. */
export function programFor(s: TrainerSettings): (bar: number) => number | null {
  return bar => {
    const step = stepAtBar(s, bar)
    return step.kind === "end" ? null : step.bpm
  }
}
