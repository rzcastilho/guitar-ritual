# Contract: Client feature-use module

**Feature**: `058-feature-use-signals` | Decisions: [research.md](../research.md) R-04, R-05, R-06, R-08
| Data: [data-model.md](../data-model.md) § 3

Module `assets/js/feature_use.ts`. The only client entry point the trigger sites call.

## API

```ts
export type FeatureName =
  | "speed_trainer" | "note_reader" | "recorder" | "backing_audio" | "speed_control"
  | "tab_variation_switching" | "fretboard_editing" | "multiple_active_plans" | "older_history"

/** Fire and forget. Never throws, never returns a promise, never touches the DOM. */
export function recordFeatureUse(feature: FeatureName): void

/** Called once per page from app.ts: prunes, discards other owners' records, sends what waits. */
export function startFeatureUse(): void

/** Called by discardOwnerData (account deletion): deletes the owner's records. */
export function discardFeatureUse(ownerId: string): Promise<void>

/** Test seam: an instance with injected store, fetch, clock, zone, owner and locks. */
export class FeatureUseQueue { /* … */ }
```

## Guarantees

| # | Guarantee | Requirement |
|---|---|---|
| G1 | `recordFeatureUse` returns synchronously; all I/O runs in a detached promise whose every rejection is caught. A caller's behavior, timing and DOM are identical whether the call succeeds, fails or throws inside. | FR-006 |
| G2 | No owner signed in (`currentOwnerId() === null`) → nothing is stored or sent. | FR-005 |
| G3 | One record per `owner|feature|date`; a second call with the same key does nothing (no queue growth in a burst). | FR-003 |
| G4 | The date is `localDateFor(now, deviceZone).date` at call time and is never rewritten. | FR-004 |
| G5 | Records are sent oldest first, one request at a time, by one tab (Web Lock `fretmonk-feature-use`; without Web Locks the visible tab sends). | FR-007 |
| G6 | Only records whose `owner` equals the signed-in owner are sent; on start, records of any other owner (or all records when signed out) are deleted. | FR-018 |
| G7 | Status handling as in [feature-use-api.md](./feature-use-api.md) § Responses; retry steps = `BACKOFF_SECONDS` of `assets/js/plan/sync.ts`; `online` and `visibilitychange` trigger a send. | FR-007 |
| G8 | IndexedDB unavailable or a write fails (quota): the record lives in memory for the page, or is dropped; no message. | FR-007 |
| G9 | Nothing is registered with `registerPendingSource`; no banner, marker, toast or disabled state. | FR-006 |
| G10 | The request body is exactly `{"feature", "date"}`. | FR-002 |

## Trigger sites

| Feature | Call site | Fires |
|---|---|---|
| `speed_trainer` | `assets/js/practice/engine.ts` | when a run starts with the speed trainer program enabled |
| `note_reader` | `assets/js/practice/note_reader.ts` `start()` | once listening begins |
| `recorder` | `assets/js/practice/recorder_capture.ts` | after `MediaRecorder.start` succeeds |
| `backing_audio` | `assets/js/audio_player/controller.ts` `startPlayback()` | when playback starts |
| `speed_control` | `assets/js/audio_player/controller.ts`, `assets/js/clip_player/controller.ts` | playing and rate ≠ 1 (on play start or `setRate` while playing) |
| `tab_variation_switching` | `assets/js/tablature/switcher.ts` `choose(index)` | user picks a different index; initial render and `variation_memory` restore excluded |
| `fretboard_editing` | `assets/js/fretboard/editor.ts` `apply(next)` | `next` differs from the current state through a user edit |
| `multiple_active_plans` | `assets/js/practice/engine.ts` | session start when the loaded session has `plans.length > 1` |

`older_history` has no client call site (server-side, see [feature-use-api.md](./feature-use-api.md)).
`app.ts` calls `startFeatureUse()` on every page (it prunes even when signed out);
`assets/js/account_delete.ts` `discardOwnerData` adds `discardFeatureUse(ownerId)` as a third
best-effort step.
