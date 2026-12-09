# Contract: Client Modules

Public TypeScript surface added or changed by this feature. Each module is unit-tested with Vitest
(happy-dom, fake timers) in `assets/test/`.

## 1. `assets/js/states/save_indicator.ts` (new)

```ts
export const SAVED_VISIBLE_MS = 3000
export type SaveState = "idle" | "saving" | "saved" | "not_saved"

export class SaveIndicator {
  constructor(options: {retryId: string; onRetry: () => void; el?: HTMLElement | null})
  readonly state: SaveState
  attach(el: HTMLElement | null): void   // (re)binds to a container and redraws the current state
  saving(): void
  saved(): void                          // restarts the 3 s timer
  notSaved(): void                       // persists until saving()/saved()/clear()
  clear(): void
  destroy(): void                        // stops timers, unbinds the retry click
}

/** Pure renderer shared with theme.ts: the DOM of contracts/ui-states.md § 3. */
export function renderIndicator(state: Exclude<SaveState, "idle">, retryId: string): HTMLElement
```

## 2. `assets/js/states/load_state.ts` and `skeleton.ts` (new)

```ts
export const SKELETON_DELAY_MS = 300
export const LOAD_TIMEOUT_MS = 10_000

export class LoadState {
  constructor(options: {
    region: HTMLElement
    label: string                         // catalog text for aria-label
    skeleton: () => HTMLElement           // listSkeleton(n) or cardSkeleton()
    failure: () => HTMLElement            // loadFailed(screen, onRetry)
    onTimeout?: () => void                // host hook, e.g. to ignore a late reply
  })
  start(): number                         // returns the attempt number
  succeed(attempt?: number): void         // ignored when attempt is stale
  fail(attempt?: number): void
  destroy(): void
}

export function listSkeleton(rows: number): HTMLElement
export function cardSkeleton(): HTMLElement
export function loadFailed(screen: "exercises" | "plan" | "session", idPrefix: string, onRetry: () => void): HTMLElement
```

## 3. `assets/js/states/connection.ts` (new; replaces `offline_indicator.ts`)

```ts
type SocketLike = {onOpen(cb: () => void): unknown; onError(cb: () => void): unknown}

export function initConnection(socket?: SocketLike): void   // same detection as initOfflineIndicator
export function isOffline(): boolean
export function registerPendingSource(id: string, count: () => number): () => void  // returns unregister
export function pendingChanged(): void                      // recompute the tag now
```

`app.ts` calls `initConnection(liveSocket.getSocket())` where it called `initOfflineIndicator`.
`startOutbox()` registers the `outbox` source; `PlanBoard.mounted` registers `plan` and unregisters
it in `destroyed`.

## 4. `assets/js/practice/outbox.ts` (observation only)

```ts
export type OutboxEvent =
  | {type: "change"; pending: number; ownerPending: number; held: boolean}   // ownerPending added
  | {type: "rejected"; fact: Fact}
  | {type: "sending"; fact: Fact}                                            // new
  | {type: "outcome"; fact: Fact; outcome: "sent" | "dropped" | "held" | "retry"}  // new
```

No change to ordering, locking, timeouts, back-off, coalescing or removal.

## 5. `assets/js/plan/sync.ts` (observation + public retry)

```ts
export type Activity = "sending" | "idle" | "failed"
SyncOptions.onActivity?: (activity: Activity) => void
SyncQueue.retryNow(): void          // was private; now public, same body
SyncQueue.isUnsaved(): boolean      // true between signalUnsaved and the queue emptying (pending-form gate)
```

`onStatus` and its `#plan-status` text writes are removed from `Board`; no change to send order,
timeouts, back-off, dependents dropping or notes debouncing.

## 6. `assets/js/clip_player/clip_model.ts`

```ts
export type Failure = "offline" | "removed" | "embedding" | "load"
export function failureOf(errorCode: number, online?: boolean): Failure
```

## 7. Hooks

| Hook | Change |
|---|---|
| `ExerciseEditor` (`assets/js/exercise_editor.ts`) | owns `#exercise-save-indicator`; handles `exercise:save_result`; 10 s timeout; offline submit → Not saved; Try again → `requestSubmit()` |
| `ExerciseList` (new, `assets/js/exercise_list.ts`) | `LoadState` on `#exercises-region`; starts on filter input/change and `reconnected()`; resolves on `exercises:loaded` |
| `PlanBoard` | `LoadState` around `load()`; `SaveIndicator` on `#plan-save-indicator`; pending form; registers pending source |
| `PracticeEngine` | `LoadState` around `load()`; `SaveIndicator` for the tempo log; pending form on rows and tokens |
| `ThemeControl` | renders through `renderIndicator`; behavior unchanged |
