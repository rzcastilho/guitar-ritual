# Data model: Practice week streak (062)

No table, column, index or migration is added (FR-014, FR-020). Everything below is derived at read
time from `practice_sessions` (spec 007/008 data model), or is a device cache of a derived value.

## 1. Inputs (existing)

| Source | Fields used | Notes |
|---|---|---|
| `practice_sessions` | `user_id`, `date` | One row per completed session (idempotent by client `id`). `date` is the device's local practice date. `plan_id` is ignored (nilified on plan delete: deleting a plan never removes sessions, FR-022). `minutes`, `block_count`, `weekday` are ignored (FR-022). Index `practice_sessions_user_id_date_index` serves both queries. |
| Base week (`Progress.resolve_week/3`) | `zone`, `today`, `monday`, `sunday`, `today_weekday` | The current week in the device zone (fallback `America/Sao_Paulo`). |
| Tempo entries, sample week | — | Never used (FR-026). |

## 2. Derived entities

### 2.1 Practice week (counted week)

- Identity: its Monday, `monday = date - (isodow(date) - 1)` in calendar days.
- Counted when at least one `practice_sessions` row of the user has `date` in `[monday, monday + 6]`.
- Only weeks with `monday <= base.monday` are considered (FR-025).
- Two counted weeks are consecutive iff `Date.diff(b, a) == 7` (FR-024).

### 2.2 Streak figures (server, `Fretmonk.Progress.Streak`)

Input: `mondays :: [Date.t()]` sorted ascending, unique, all `<= current_monday`; `current_monday`.

| Field | Type | Rule |
|---|---|---|
| `current_counts?` | boolean | `current_monday in mondays` |
| `run_before` | non_neg_integer | Length of the run ending at `current_monday - 7`; 0 when that week is not counted |
| `current` | non_neg_integer | `run_before + 1` if `current_counts?`, else `run_before` (FR-002, FR-003) |
| `longest` | non_neg_integer | Longest run over all `mondays` (FR-004); `>= current` always |
| `last_run` | non_neg_integer | Length of the run with the latest Monday (FR-007); equals `current` when `current > 0` |
| `ever?` | boolean | `mondays != []` |

### 2.3 Streak state (what the block says)

| State | Condition | Shows |
|---|---|---|
| `:none` | `not ever?` | Invitation sentence only; no number, no zero, no days grid (FR-008, FR-026) |
| `:running` | `current_counts?` | Current, longest, days grid |
| `:pending` | `not current_counts? and current > 0` | Current, longest, keep note (no deadline), days grid (FR-005) |
| `:ended` | `ever? and current == 0` | Statement "Your last streak was N weeks. A session this week starts a new one.", longest, days grid (all neutral but today); never "0 weeks" (FR-006, FR-007) |

### 2.4 Week days

Seven entries, Monday (1) to Sunday (7) of the current week: `%{weekday, date, practiced?, today?}`.
`practiced?` when a session has that `date`. No "missed" state exists (FR-009).

### 2.5 Progress view model (`Progress.streak/2` result)

```elixir
%{
  state: :none | :running | :pending | :ended,
  current: non_neg_integer(),
  longest: non_neg_integer(),
  last_run: non_neg_integer(),
  days: [%{weekday: 1..7, date: Date.t(), practiced?: boolean(), today?: boolean()}]
}
```

## 3. Streak snapshot (server → device, device cache)

Sent in the practice `load` reply and the `streak` reply (contracts/practice-streak-protocol.md);
stored by the engine in IndexedDB store `streaks`, key = `owner_id`.

| Field | JSON type | Meaning |
|---|---|---|
| `owner_id` | string (UUID) | Store key; added by the device, not sent by the server |
| `week` | string ISO date | Monday of the week the snapshot was computed for |
| `practiced` | int[] | Weekdays (1–7) of `week` with a session |
| `run_before` | int | Run ending the week before `week` |
| `longest` | int | Longest run, as of the snapshot |
| `last_run` | int | Most recent run, as of the snapshot |
| `ever` | boolean | Any completed session at all |
| `received_at` | string ISO datetime | Device time it was stored (diagnostics only) |

Contains no names, notes, minutes or plan data (Principle IV). Removed by
`PracticeStore.removeOwner/1`.

### 3.1 Projection on the device (`projectStreak`, FR-012)

Inputs: snapshot `s` (or none), `today` (device date), `local` (dates of pending
`session_completed` facts in the outbox for today's week, plus today). Let `W` = Monday of `today`.

| Case | Result |
|---|---|
| No snapshot, or `s.week < W - 7` | `{kind: "saved"}`: "Session saved. Your streak appears when the connection returns." No number, no error |
| `s.week == W` | `current = s.run_before + 1` (the finished session makes W count whether or not it counted before, so the streak is unchanged when W already counted and grows by one otherwise); `longest = max(s.longest, current)`; days = `s.practiced ∪ weekdays(local)` |
| `s.week == W - 7` | `prev = s.practiced != [] ? s.run_before + 1 : 0`; `current = prev + 1`; `longest = max(s.longest, current)`; days = `weekdays(local)` |
| `s.week > W` (device clock moved back) | treated as "saved" (never guess) |

After the projection the summary is in state `running` (W counts because of the session just
finished). Once the server answers `streak`, the stored snapshot is replaced and the summary is
redrawn from it with `practiced` containing today, giving the server figures (FR-023).

## 4. State transitions

```text
none ──(first completed session)──▶ running
running ──(Monday of next week, no session yet)──▶ pending
pending ──(session this week)──▶ running
pending ──(Monday after the empty week)──▶ ended        (longest unchanged)
ended ──(session this week)──▶ running (current = 1)
```

`longest` only grows; `none` is never re-entered (sessions are immutable and survive plan or
exercise deletion; account deletion removes the account itself).
