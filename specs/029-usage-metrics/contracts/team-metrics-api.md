# Contract: Team Metrics API

**Feature**: `029-usage-metrics` | Decisions: [research.md](../research.md) R-05, R-06

Extends the Team API (`specs/009-template-exercises/contracts/team-api.md`,
`specs/011-ready-made-plans-gallery/contracts/team-api.md`), which stays unchanged. The route uses
the existing `:team_api` pipeline (`accepts ["json"]` + `FretmonkWeb.TeamAuth`); the session is
never fetched; the route is declared `log: false`; responses carry `cache-control: no-store`.

## Authentication (unchanged)

`Authorization: Bearer grt_…` of a `team_identities` row that is not revoked and not expired.
Missing header, non-Bearer scheme, unknown / revoked / expired token, or only a user's session
cookie → `401 {"error": "unauthorized"}`, no figures returned.

Reading signals changes nothing: no `team_changes` row, no operations-log entry.

## `GET /team/metrics` — the four signals

No parameters (unknown query parameters are ignored). "Today" is the server's UTC date.

### 200 OK

```json
{
  "as_of": "2026-12-11",
  "consistency": {
    "weeks": [
      {"week_start": "2026-12-07", "sessions": 0, "active_users": 0, "sessions_per_active_user": null},
      {"week_start": "2026-11-30", "sessions": 7, "active_users": 3, "sessions_per_active_user": 2.33}
    ]
  },
  "tempo_progress": {"pairs": 4, "mean_percent": 18.8, "median_percent": 20.0},
  "retention": {
    "cohorts": [
      {"month": "2026-12", "cohort_size": 5, "matured": 0, "retained": 0, "retention_percent": null},
      {"month": "2026-10", "cohort_size": 12, "matured": 12, "retained": 5, "retention_percent": 41.7}
    ]
  },
  "growth": {
    "months": [
      {"month": "2026-12", "accounts": 5},
      {"month": "2026-11", "accounts": 0}
    ]
  }
}
```

(Arrays abbreviated above; real responses always have exactly 12 entries.)

| Field | Type | Rule |
|---|---|---|
| `as_of` | ISO date | UTC date used as "today" |
| `consistency.weeks` | array[12] | Monday of each week, newest first, current partial week first |
| `…sessions` / `…active_users` | integer ≥ 0 | `session_completed` events in the week / distinct identifiers among them |
| `…sessions_per_active_user` | number (2 dp) or `null` | `null` when `active_users = 0` |
| `tempo_progress.pairs` | integer ≥ 0 | qualifying `(user, exercise)` pairs |
| `tempo_progress.mean_percent` / `median_percent` | number (1 dp, may be negative) or `null` | `null` when `pairs = 0` |
| `retention.cohorts` | array[12] | `month` as `YYYY-MM`, newest first, current month first |
| `…cohort_size` / `matured` / `retained` | integer ≥ 0 | see data-model.md § 5 |
| `…retention_percent` | number (1 dp) or `null` | `retained × 100 / matured`; `null` when `matured = 0` |
| `growth.months` | array[12] | `month` as `YYYY-MM`, newest first, zeros included |

**Never present** (FR-009): any account id (real or random), event id, email, name, photo,
exercise name, plan title, tempo value, tempo entry or per-user row.

### 401 Unauthorized

`{"error": "unauthorized"}` — see Authentication.

### 503 Service Unavailable

`{"error": "unavailable"}` when the database cannot answer (connection error). No partial figures.

## Examples (hand-checkable, SC-004)

- One user, exercise target 120, entries 60 then 90 BPM → `tempo_progress` = `{"pairs": 1,
  "mean_percent": 25.0, "median_percent": 25.0}`.
- Week with 3 completed sessions from 2 accounts → `sessions: 3, active_users: 2,
  sessions_per_active_user: 1.5`.
- Account created 2026-10-01 (day 0); window 2026-10-31 … 2026-11-07; matured once today ≥
  2026-11-08; retained with a session dated 2026-11-07, not with one dated 2026-11-08.
