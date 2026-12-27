# Contract: Team Metrics API, feature-use extension

**Feature**: `058-feature-use-signals` | Decisions: [research.md](../research.md) R-10

Extends `specs/029-usage-metrics/contracts/team-metrics-api.md`. Route, pipeline (`:team_api`,
`FretmonkWeb.TeamAuth`), authentication, `log: false`, `cache-control: no-store` and the four
existing members (`as_of`, `consistency`, `tempo_progress`, `retention`, `growth`) are
**unchanged**, byte for byte for the same data. One member is added.

## `GET /team/metrics`

Missing / non-Bearer / unknown / revoked / expired Team identity, or only a user's session cookie
→ `401 {"error": "unauthorized"}` and no figures (unchanged).

### 200 OK, new member `feature_use`

```json
{
  "as_of": "2026-12-27",
  "consistency": {"weeks": ["... unchanged ..."]},
  "tempo_progress": {"...": "unchanged"},
  "retention": {"cohorts": ["... unchanged ..."]},
  "growth": {"months": ["... unchanged ..."]},
  "feature_use": {
    "weeks": [
      {
        "week_start": "2026-12-21",
        "active_accounts": 20,
        "features": [
          {"feature": "speed_trainer", "accounts": 4, "share_percent": 20.0},
          {"feature": "note_reader", "accounts": 1, "share_percent": 5.0},
          {"feature": "recorder", "accounts": 0, "share_percent": 0.0},
          {"feature": "backing_audio", "accounts": 7, "share_percent": 35.0},
          {"feature": "speed_control", "accounts": 2, "share_percent": 10.0},
          {"feature": "tab_variation_switching", "accounts": 3, "share_percent": 15.0},
          {"feature": "fretboard_editing", "accounts": 0, "share_percent": 0.0},
          {"feature": "multiple_active_plans", "accounts": 1, "share_percent": 5.0},
          {"feature": "older_history", "accounts": 0, "share_percent": 0.0}
        ]
      },
      {
        "week_start": "2026-12-14",
        "active_accounts": 0,
        "features": [
          {"feature": "speed_trainer", "accounts": 0, "share_percent": null},
          "... the other eight, accounts 0, share_percent null ..."
        ]
      }
    ]
  }
}
```

### Rules

| Rule | Source |
|---|---|
| `weeks`: exactly 12, Mondays, newest first, first = Monday of the server's UTC `as_of` week | FR-009 |
| `features`: exactly 9 per week, always in the order above | FR-011 |
| `active_accounts`: distinct accounts with a completed session or any feature-use event that week | FR-010 |
| `share_percent`: `accounts × 100 / active_accounts`, half up, 1 decimal, JSON number; `null` only when `active_accounts = 0` | FR-009, FR-011 |
| No identifier (real or random), name, email or content anywhere | FR-012, FR-017 |
| Reading writes nothing | edge case |

View: `FretmonkWeb.TeamMetricsJSON.index/1` maps `signals.feature_use.weeks`, converting `Decimal`
with the existing `number/1` and dates with `Date.to_iso8601/1`.
