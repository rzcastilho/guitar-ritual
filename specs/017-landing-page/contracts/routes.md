# Contract: Routes and redirects

**Feature**: `017-landing-page` | Implements FR-001, FR-002, US2.

All routes use the existing `:browser` pipeline (session, flash, CSRF, root layout,
`fetch_current_scope`).

## 1. Route table (changes only)

| Method | Path | Pipelines | Action | Was |
|---|---|---|---|---|
| GET | `/` | `:browser`, `:redirect_if_authenticated` | `PageController.landing` | `PageController.sign_in` |
| GET | `/sign-in` | `:browser`, `:redirect_if_authenticated` | `PageController.sign_in` | — (new) |

Unchanged: `/terms`, `/privacy`, `/offline`, `/plan`, `/practice`, `/exercises*`,
`DELETE /sign-out`, `/auth/google`, `/auth/google/callback`, `/auth/status`.

## 2. Responses

| Request | State | Response |
|---|---|---|
| `GET /` | signed in | `302 Location: /plan` |
| `GET /` | signed out (incl. stale/expired token) | `200 text/html` landing page; no `:restricted` notice; no `data-theme` on `<html>` |
| `GET /?return_to=/practice` | signed out | `302 Location: /sign-in?return_to=%2Fpractice` |
| `GET /?return_to=https://evil.example` | signed out | `302 Location: /sign-in` |
| `GET /?return_to=/sign-in` or `/` | signed out | `302 Location: /sign-in` (excluded destinations) |
| `GET /?outcome=failed` | signed out | `200` landing page (param ignored) |
| `GET /sign-in` | signed in | `302 Location: /plan` |
| `GET /sign-in[?return_to=…][&outcome=…]` | signed out | `200` sign-in screen exactly as before at `/` (same assigns, `cross-origin-opener-policy: same-origin-allow-popups`) |
| `GET /plan` (any gated GET) | signed out | `302 Location: /sign-in?return_to=%2Fplan` + `:restricted` flash |
| gated non-GET | signed out | `302 Location: /sign-in` + `:restricted` flash |
| LiveView mount/event with expired session | — | redirect to `/sign-in?return_to=<current path>` + `:restricted` flash |
| `DELETE /sign-out` | any | `302 Location: /sign-in`, no flash |
| popup outcome page "continue" link | canceled/failed | `href="/sign-in?outcome=canceled|failed"` |

## 3. Destination rules (`ReturnTo.sanitize/1` and `isSafeInternalPath`)

Never accepted as a post-sign-in destination: `/`, `/sign-in`, `/sign-out`, `/auth`, `/auth/*`,
`/__simulated_google/*`, `/__test__/*` (with or without trailing slash, percent-encoded or not).
The server and client lists MUST stay identical (one Vitest and one ExUnit case per entry).

## 4. Links that keep pointing at `/`

`#back-link` on terms, privacy, 404 and 500; the root layout's `#server-error` link. Signed out
they now show the landing page (sign-in one click away via its "Sign in"); signed in they reach
`/plan` through the redirect.

## 5. Client navigations

| Source | Target |
|---|---|
| `sign_in.ts` popup fallback (canceled/failed) | `/sign-in?outcome=<outcome>` |
| `practice/engine.ts` `#practice-sign-in-link` | `/sign-in` |
| `sign_in.ts` success | sanitized destination or `/plan` (unchanged) |
