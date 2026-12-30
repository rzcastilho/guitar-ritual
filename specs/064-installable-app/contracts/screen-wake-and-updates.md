# Contract: screen kept on during practice, and updates without interruption

## `ScreenWake` (`assets/js/practice/wake_lock.ts`)

```ts
export class ScreenWake {
  constructor(deps?: {wakeLock?: WakeLock | undefined; document?: Document})
  want(on: boolean): void   // idempotent; requests when on and visible, releases when off
  destroy(): void           // releases and removes the visibilitychange listener
}
```

- Uses `navigator.wakeLock.request("screen")` only. Missing API, rejection or throw: no-op, no
  console error surfaced to the person, no alert, no banner, no disabled control (FR-011).
- On `visibilitychange` to `visible` with `want(true)` in effect and no live sentinel: request again
  (FR-010).
- Never awaits a server reply; never called from the metronome scheduler, timer tick or outbox
  (FR-012).

## `screenWakeWanted(session, running)` (`assets/js/practice/session.ts`)

Pure: `viewOf(session) === "session" && (running || started(session))`, where `started` is true when
any block is completed or has `remainingMs < durationMs(block)`.

## Engine wiring (`assets/js/practice/engine.ts`)

- After each state change the engine already renders (timer start, pause, tick-completion, restart,
  restore from store or server, summary), call `wake.want(screenWakeWanted(session, timerRunning))`.
- With no session (rest view, no plan, loading): `wake.want(false)`.
- `destroy()` (leaving `/practice`) and `pagehide`: `wake.destroy()` / `wake.want(false)`.
- Within 5 s of the summary showing or the screen being left the lock is released (SC-005); in
  practice it is synchronous with the render.

## Updates (FR-013, FR-014)

- `assets/js/sw.ts`: keeps `skipWaiting()`; removes `clients.claim()`; cache `fm-offline-v2`; fetch
  handler unchanged (only failed navigations get `/offline`).
- `assets/js/app.ts`: registers `/sw.js` as today; MUST NOT add a `controllerchange`, `updatefound`
  or version-check reload.
- No LiveView MAY call `static_changed?/1` to force a reload. A socket drop/restore rejoins the
  practice LiveView; the engine's `reconnected()` keeps view, timer, metronome, recorder and outbox.
- The new version takes over at the next full page load (relaunch or opening the product again).
