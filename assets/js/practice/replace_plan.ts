// When the connection comes back, the shell's kept plan may be replaced by a newer one (065, R-06,
// FR-006, FR-011, FR-013). The swap never happens under a running block, metronome, tuner or
// recorder: a refreshed week waits until the engine is idle, then is shown in place (no reload).
// Pure of the document, so the decision is tested with a fake clock.

import type {KeptWeek} from "./kept_week"

export type PlanReplacerOptions = {
  /** True while a block runs or a metronome, tuner, note reader or recorder is on. */
  busy: () => boolean
  /** Shows `week` in place; called once per accepted week, only while idle. */
  apply: (week: KeptWeek) => void
  /** The week the screen shows now: a week of another owner, or one not newer than it, is ignored. */
  current: () => KeptWeek
  /** How often a deferred week looks again for an idle engine. */
  pollMs?: number
  setInterval?: (task: () => void, ms: number) => unknown
  clearInterval?: (handle: unknown) => void
}

export type PlanReplacer = {
  /** A refreshed week arrived: applies it now when idle, else once idle. */
  offer(week: KeptWeek | null | undefined): void
  /** Whether a week waits for the engine to go idle. */
  pending(): boolean
  destroy(): void
}

export function createPlanReplacer(options: PlanReplacerOptions): PlanReplacer {
  const startTimer = options.setInterval ?? ((task, ms) => setInterval(task, ms))
  const stopTimer = options.clearInterval ?? (handle => clearInterval(handle as ReturnType<typeof setInterval>))
  let waiting: KeptWeek | null = null
  let handle: unknown = null

  function stop(): void {
    if (handle !== null) stopTimer(handle)
    handle = null
  }

  function attempt(): void {
    if (!waiting) return stop()
    if (options.busy()) return
    const week = waiting
    waiting = null
    stop()
    options.apply(week)
  }

  return {
    offer(week) {
      if (!week) return
      const shown = options.current()
      if (week.owner_id !== shown.owner_id) return
      // A late or repeated answer is never newer than what is shown or already waiting.
      if (Date.parse(week.confirmed_at) <= Date.parse(shown.confirmed_at)) return
      if (waiting && Date.parse(week.confirmed_at) <= Date.parse(waiting.confirmed_at)) return
      waiting = week
      attempt()
      if (waiting && handle === null) handle = startTimer(attempt, options.pollMs ?? 1000)
    },
    pending: () => waiting !== null,
    destroy() {
      waiting = null
      stop()
    },
  }
}
