# Contract: streak in the practice protocol

Extends the `PracticeLive` ↔ `PracticeEngine` hook protocol (spec 007 practice-protocol.md § 1).
No new HTTP route. `POST /practice/facts` is unchanged.

## 1. `load` reply gains `streak`

Event `load` `{date, weekday}` (unchanged). When the reply has `status: "ok"`, it also carries:

```json
{
  "status": "ok",
  "...": "existing fields unchanged",
  "streak": {"week": "2026-12-28", "practiced": [1], "run_before": 4, "longest": 9, "last_run": 5, "ever": true}
}
```

- Added by `PracticeLive.opening_reply` (not by `Practice.open/3`, so the Practice context does not
  depend on Progress) from `Progress.streak_snapshot(scope, date)` for the date the hook sent.
- If computing the streak fails (database error), `streak` is `null` and the rest of the reply is
  unchanged (FR-021): the day still opens. The hook keeps any stored snapshot.
- `no_plan`, `invalid` and `retry` replies have no `streak`.

## 2. New event `streak`

Hook → server: `pushEvent("streak", {date: "YYYY-MM-DD"})`.

| Reply | When |
|---|---|
| `{status: "ok", streak: <snapshot>}` | date valid and inside `Practice.date_in_window?/1` |
| `{status: "invalid"}` | missing or malformed date, or outside the window |
| `{status: "retry"}` | database error (the hook keeps its projection, no message shown) |

Sent by the hook when:

1. the outbox confirms a `session_completed` fact (status `ok` or `duplicate`) while the socket is
   connected and the summary for that session is showing or was just shown; and
2. on `reconnected` while the summary is showing.

The reply replaces the stored snapshot and redraws `#practice-summary-streak` in place, without
moving focus (FR-023).

## 3. Device store

IndexedDB database `guitar-ritual`, `DB_VERSION` 2, new object store `streaks` (out-of-line key =
`owner_id`). Methods on `PracticeStore` (both IndexedDB and memory implementations):

```ts
getStreak(ownerId: string): Promise<StreakSnapshot | null>
putStreak(ownerId: string, snapshot: StreakSnapshot): Promise<void>
removeOwner(ownerId: string): Promise<void> // now also deletes the `streaks` row
```

A store that cannot open (private mode, quota) falls back to memory; the summary then uses the
snapshot of the current page only, or shows the "saved" message.

## 4. Client module `assets/js/practice/streak.ts`

```ts
export type StreakSnapshot = {week: string; practiced: number[]; run_before: number; longest: number; last_run: number; ever: boolean}
export type StreakView =
  | {kind: "figures"; current: number; longest: number; days: {weekday: number; practiced: boolean; today: boolean}[]}
  | {kind: "saved"}
export function projectStreak(snapshot: StreakSnapshot | null, today: string, localDates: string[]): StreakView
export function renderStreak(view: StreakView, density: "compact"): HTMLElement
```

Pure `projectStreak` implements data-model.md § 3.1. Covered by `assets/test/practice_streak.test.ts`
(three FR-012 cases, Sunday 23:59 vs Monday 00:01, year turn, device clock behind the snapshot).

## 5. Privacy

The snapshot holds only counts and weekdays. It is never sent in a fact, a measurement event, a
publication or a plan copy (FR-020). No log line includes it (`PracticeLive` already never logs
payloads).
