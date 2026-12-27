# Contract: Feature-use event endpoint

**Feature**: `058-feature-use-signals` | Decisions: [research.md](../research.md) R-06, R-07, R-09

## `POST /metrics/feature-use`

Route in the existing `:practice_json` pipeline (session cookie, `x-csrf-token` header, JSON in
and out), next to `POST /practice/facts`. Declared `log: false`; the body is never logged.
Controller: `FretmonkWeb.FeatureUseController.create/2`.

### Request

```json
{"feature": "speed_trainer", "date": "2026-12-27"}
```

| Field | Rule |
|---|---|
| `feature` | one of `speed_trainer`, `note_reader`, `recorder`, `backing_audio`, `speed_control`, `tab_variation_switching`, `fretboard_editing`, `multiple_active_plans`, `older_history` |
| `date` | `YYYY-MM-DD`, the user's local date of use; accepted when `server UTC date − 30 ≤ date ≤ server UTC date + 1` |

Any other field (an account id, an exercise id, a tempo...) is ignored and never stored. The
account is always `current_scope.user.id`.

### Responses

| Status | Body | When | Device action |
|---|---|---|---|
| `204` | empty | stored, already stored (duplicate), or ignored (unknown feature, bad or implausible date, account removed) | mark `sent` |
| `401` | `{"status": "unauthorized"}` | no signed-in session | keep, hold until next page load |
| `403` | Phoenix CSRF rejection | stale CSRF token | keep, hold until next page load |
| `413` | `{"status": "invalid"}` | `content-length` over 1024 bytes | drop |
| `503` | `{"status": "unavailable"}` | database unavailable or the `:feature_use_write` fault seam | retry with backoff |

The answer never tells "stored" from "ignored" and never carries any figure or identifier.
No user-facing message exists for any status (FR-006, FR-008).

## Test-support routes (test and e2e builds only, under `/__test__`)

| Route | Effect |
|---|---|
| `GET /__test__/metrics/feature-use` | `[{"feature": "...", "date": "...", "mine": true}]`: the rows of the signed-in account (`mine` is always `true`; no id is returned) |
| `POST /__test__/metrics/fail-next-feature-use` | the next write answers `503` once |

## Server-side trigger (no HTTP)

`FretmonkWeb.ProgressLive`, after a week is loaded: when `monday ≤ base.monday − 28` and the
assign `older_history_recorded_on` is not `base.today`, it calls
`Fretmonk.Metrics.record_feature_use_later(user_id, :older_history, base.today)`, which inserts an
Oban job `Fretmonk.Metrics.Workers.RecordFeatureUse` (queue `metrics`, `unique` on
`account_id + feature + date` for 24 h, capped backoff) and always returns `:ok`. The job calls
`record_feature_use/4`. No UI change, no wait.
