// The block timer on a wall-clock deadline (R-05). Remaining time is always derived from
// `endsAt - now`, never decremented per tick, so a hidden tab or a locked screen cannot make
// it drift; the display refresh is only a view of that value.

export type Clock = {now(): number}

export const SYSTEM_CLOCK: Clock = {now: () => Date.now()}

/** How often the display is refreshed while a timer runs (ms). */
export const REFRESH_MS = 250

/** Safety margin subtracted when a running timer is restored after a crash (R-07). */
export const CRASH_MARGIN_MS = 1000

export type TimerOptions = {
  durationMs: number
  /** Time left when created; defaults to the full duration. */
  remainingMs?: number
  clock?: Clock
}

function clamp(value: number, max: number): number {
  return Math.min(Math.max(Math.round(value), 0), max)
}

export class Timer {
  readonly durationMs: number
  private readonly clock: Clock
  private stored: number
  private deadline: number | null = null

  constructor(options: TimerOptions) {
    this.durationMs = options.durationMs
    this.clock = options.clock ?? SYSTEM_CLOCK
    this.stored = clamp(options.remainingMs ?? options.durationMs, this.durationMs)
  }

  get running(): boolean {
    return this.deadline !== null
  }

  /** Epoch ms at which the running timer reaches zero, or `null` when paused. */
  get endsAt(): number | null {
    return this.deadline
  }

  /** Milliseconds left, in `[0, duration]`. */
  remaining(): number {
    if (this.deadline === null) return this.stored
    return clamp(this.deadline - this.clock.now(), this.durationMs)
  }

  /** True once the time ran out (running or not). */
  atZero(): boolean {
    return this.remaining() === 0
  }

  /** Starts counting down; does nothing at zero or when already running. */
  start(): void {
    if (this.deadline !== null || this.stored === 0) return
    this.deadline = this.clock.now() + this.stored
  }

  /** Stops counting and keeps the time left. Reaching zero also stops the timer. */
  pause(): void {
    if (this.deadline === null) return
    this.stored = this.remaining()
    this.deadline = null
  }

  /** Back to the full duration, paused. */
  reset(): void {
    this.deadline = null
    this.stored = this.durationMs
  }
}

/** `MM:SS`, seconds rounded up so `00:00` is shown only at true zero. */
export function formatClock(ms: number): string {
  const seconds = Math.ceil(Math.max(ms, 0) / 1000)
  const minutes = Math.floor(seconds / 60)
  return `${String(minutes).padStart(2, "0")}:${String(seconds % 60).padStart(2, "0")}`
}

/**
 * Time a block is restored with after a crash while it was running: one second less than the
 * last checkpoint, so it never shows more than it really had.
 */
export function restoreRemaining(checkpointRemainingMs: number): number {
  return Math.max(0, checkpointRemainingMs - CRASH_MARGIN_MS)
}
