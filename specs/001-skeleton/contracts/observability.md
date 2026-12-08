# Contract: Health check and blocking-error log (FR-007, FR-009)

## Health check — `GET /health`

Machine-facing; exempt from the text catalog. Served over HTTPS only (see [http-routes.md](./http-routes.md)); no sign-in.

| Condition | Status | Body | Headers |
|---|---|---|---|
| App serving requests **and** `SELECT 1` succeeds within 2 s | `200` | `up` | `content-type: text/plain; charset=utf-8`, `cache-control: no-store` |
| Query fails, raises, pool cannot connect, or no answer within the 3 s budget | `503` | `down` | same |

Guarantees:
- Total response time ≤ 5 s in the `down` case (budget: 3 s check + request overhead).
- Body is exactly `up` or `down` (no trailing data, no version, no configuration, no secrets, no personal data).
- `HEAD /health` returns the same status with no body.

Usage examples (production): `curl -fsS https://<host>/health` → `up`; a load balancer probe must use HTTPS or send `X-Forwarded-Proto: https` when `TRUST_FORWARDED_PROTO=true`, otherwise it receives `301`.

## Blocking-error log entry

Emitted once per unhandled server error of an HTTP request or LiveView callback (`mount`, `handle_params`, `handle_event`, live component `handle_event`). `404 Not Found` is not a blocking error and is not emitted.

Format: one `:error`-level Logger event, message `blocking_error`, with exactly these metadata keys (the production formatter prints only allow-listed metadata):

```text
2026-12-07T12:00:00.000Z [error] blocking_error request_id=F7x... route=/plan action=handle_event:save error_kind=error:RuntimeError message="boom" params=%{"title" => "x", "token" => "[FILTERED]"} user_id=nil
<formatted stacktrace lines>
```

| Key | Present | Value |
|---|---|---|
| `request_id` | always | HTTP `x-request-id` value, or LiveView correlation id |
| `route` | always | path pattern (`/terms`) or LiveView module |
| `action` | always | controller action or `mount` / `handle_params` / `handle_event:<event>` |
| `error_kind` | always | `<kind>:<exception module>` |
| `message` | always | exception message |
| `stacktrace` | always | formatted stacktrace (in the message body) |
| `params` | always | filtered map; keys matching `password token secret code state email name photo picture cookie authorization` → `"[FILTERED]"` |
| `user_id` | always | `nil` in this slice |

**MUST NOT appear anywhere in the entry**: remote IP, any request header, cookies, session contents, CSRF token, name, email, photo. Verified by ExUnit capture tests that send a request with a cookie, an `x-forwarded-for` header and `email`/`name` params to a route that raises, and assert none of those values appear in the captured log.

User-facing counterpart: HTTP → `500` page (`errors.server_error.*` + `errors.back_to_start`); LiveView → the layout's server-error message with the same catalog texts and a link to `/`. No error codes shown.
