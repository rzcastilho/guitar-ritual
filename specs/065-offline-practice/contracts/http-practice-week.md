# Contract: `GET /practice/week` (kept week refresh)

Session-authenticated JSON read used by `assets/js/practice/kept_week.ts` (research R-01, R-06).
Router: a new scope piped through `:auth_json` plus `put_no_store`; controller
`FretmonkWeb.PracticeWeekController.show/2`; context `Fretmonk.Practice.open_week/3`.

## Request

```
GET /practice/week?date=2026-12-30&tz=America%2FSao_Paulo
Accept: application/json
Cookie: <session>
```

| Param | Rule |
|---|---|
| `date` | ISO date, the device's today. MUST be inside `Practice.date_in_window?/1`, else `422`. |
| `tz` | IANA zone the device uses; echoed back; invalid → `America/Sao_Paulo`. |

## Responses

`200` (always `cache-control: no-store`; body never logged):

```json
{
  "status": "ok",
  "schema": 1,
  "owner_id": "4b1c…",
  "week_start": "2026-12-28",
  "week_end": "2027-01-03",
  "confirmed_at": "2026-12-30T13:42:05Z",
  "locale": "pt-BR",
  "time_zone": "America/Sao_Paulo",
  "csrf_token": "…",
  "streak": { "...": "StreakSnapshot as in practice-streak-protocol (062), or null" },
  "days": [
    { "date": "2026-12-28", "weekday": 1, "status": "ok", "opening": { "...": "same shape as the PracticeLive load reply, minus streak" } },
    { "date": "2026-12-29", "weekday": 2, "status": "empty", "opening": null }
  ]
}
```

- `days` has exactly 7 entries, Monday to Sunday, `status` in `ok | empty | no_plan`.
- `opening` is built by the same functions as `load`/`load_day`, so content, order and entitlements
  are identical to online (US1 AS1, FR-024).
- Only the signed-in user's own plans and exercises; no email, photo or other account data (FR-025).

| Status | When | Client action |
|---|---|---|
| `401` `{"status":"signed_out"}` | no session | keep the previous kept week; outbox stays held (FR-021). |
| `422` `{"status":"invalid"}` | bad or out-of-window `date` | keep the previous kept week. |
| `503` `{"status":"retry"}` | database failure | keep the previous kept week; retry at next trigger. |

## Tests (ExUnit)

- signed-in user gets 7 days of their own plan; another user's plan never appears.
- `opening` for today equals the `load` reply for today (minus `streak`).
- `401` without session, `422` for bad date, `cache-control: no-store` on `200`.
