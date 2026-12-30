// Keeps the screen on while a practice session is under way (feature 064, FR-009..FR-012). Best
// effort: a missing API, a refusal or a throw changes nothing on screen. Client memory only; never
// awaited by the metronome, the timer or the outbox.

type WakeLockSentinelLike = {
  release(): Promise<void>
  addEventListener(type: "release", listener: () => void): void
}

export type WakeLock = {request(type: "screen"): Promise<WakeLockSentinelLike>}

export type ScreenWakeDeps = {
  wakeLock?: WakeLock | undefined
  document?: Document
}

export class ScreenWake {
  private readonly lock: WakeLock | undefined
  private readonly doc: Document
  private wanted = false
  private pending = false
  private sentinel: WakeLockSentinelLike | null = null

  constructor(deps: ScreenWakeDeps = {}) {
    this.doc = deps.document ?? document
    this.lock = "wakeLock" in deps ? deps.wakeLock : defaultWakeLock()
    this.doc.addEventListener("visibilitychange", this.onVisibility)
  }

  /** Idempotent: requests the lock when wanted and visible, releases it when not wanted. */
  want(on: boolean): void {
    this.wanted = on
    if (on) this.request()
    else this.release()
  }

  destroy(): void {
    this.doc.removeEventListener("visibilitychange", this.onVisibility)
    this.wanted = false
    this.release()
  }

  private onVisibility = () => {
    if (this.wanted) this.request()
  }

  private request(): void {
    if (!this.lock || this.sentinel || this.pending || this.doc.visibilityState === "hidden") return
    this.pending = true
    let promise: Promise<WakeLockSentinelLike>
    try {
      promise = this.lock.request("screen")
    } catch {
      this.pending = false
      return
    }
    promise.then(
      sentinel => {
        this.pending = false
        // The lock was dropped (or wanted off) while the request was in flight.
        if (!this.wanted) {
          void sentinel.release().catch(() => {})
          return
        }
        this.sentinel = sentinel
        sentinel.addEventListener("release", () => {
          if (this.sentinel === sentinel) this.sentinel = null
        })
      },
      () => {
        this.pending = false
      },
    )
  }

  private release(): void {
    const sentinel = this.sentinel
    this.sentinel = null
    if (!sentinel) return
    try {
      void sentinel.release().catch(() => {})
    } catch {
      // Nothing to show.
    }
  }
}

function defaultWakeLock(): WakeLock | undefined {
  try {
    return typeof navigator === "undefined" ? undefined : (navigator as {wakeLock?: WakeLock}).wakeLock
  } catch {
    return undefined
  }
}
