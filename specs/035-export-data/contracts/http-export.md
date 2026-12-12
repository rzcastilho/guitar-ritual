# Contract: HTTP routes

## 1. `GET /account/export` — export screen (LiveView)

- Router: `scope "/", FretmonkWeb`, `pipe_through [:browser, :require_authenticated]`,
  `live_session :frame` → `live "/account/export", DataExportLive`.
- Signed out: `302` to `/sign-in?return_to=%2Faccount%2Fexport` with the `restricted` flash
  (existing `UserAuth.require_authenticated/2`).
- Opening the screen generates nothing (FR-003).
- Response headers: `cache-control: no-store, private` (existing gate behavior).

## 2. `POST /account/export` — generate and download

- Router: a new pipeline:

  ```text
  pipeline :export_download do
    plug :accepts, ["json"]
    plug :fetch_session
    plug :protect_from_forgery
    plug :fetch_current_scope
    plug :put_locale
  end
  ```

  `scope "/", FretmonkWeb` → `post "/account/export", DataExportController, :create`.

- Request: no body is needed and no parameter is read. Any params, query string or path
  segment are ignored. The owner is only `conn.assigns.current_scope.user` (FR-011).
  - Hook: `fetch("/account/export", {method: "POST", headers: {"x-csrf-token": token, "accept": "application/json"}, credentials: "same-origin"})`.
  - No-JS fallback: a form post with `_csrf_token` in the body.

| Case | Status | Headers | Body |
|---|---|---|---|
| Signed in, generated | `200` | `content-type: application/json; charset=utf-8`; `content-disposition: attachment; filename="fretmonk-data-YYYY-MM-DD.json"`; `cache-control: no-store, private`; `x-content-type-options: nosniff` | the document ([export-file.md](export-file.md)) |
| Signed out or expired session | `401` | `cache-control: no-store` | `{"status":"unauthorized"}` |
| Missing or invalid CSRF token | `403` (`Plug.CSRFProtection.InvalidCSRFTokenError`, existing handling) | | no data |
| Generation failed (DB error, injected failure) | `500` | `cache-control: no-store` | `{"status":"unavailable"}` |

- `GET /account/export` never returns the file (it is the LiveView). There is no other route
  that serves an export, and no URL holds an identifier.
- Logging: `Logger.info` with `user_id`, byte size and duration on success, and with the
  reason on failure. The body is never logged. The router entry uses the default logging; the
  request params are empty.

## 3. Test-only seam

Compiled only when `:test_routes` is enabled (test and e2e builds), next to the existing
seams in `scope "/__test__"` with `pipe_through :browser`:

| Route | Effect |
|---|---|
| `POST /__test__/account/fail-next-export` | The signed-in user's next `POST /account/export` answers `500` (`FaultInjection.fail_next!(:data_export, user_id)`). |
| `POST /__test__/account/delay-next-export?ms=N` | The next export waits `N` ms before building, so the e2e test can observe the busy state and the double click (`FaultInjection.delay_next!(:data_export, user_id, ms)`). |
