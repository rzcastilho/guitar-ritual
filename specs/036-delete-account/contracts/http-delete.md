# Contract: HTTP routes for account deletion

**Feature**: `036-delete-account` | Research: R-01, R-02, R-03, R-05, R-06, R-13

## 1. `GET /account/delete` (LiveView page)

- Router: `live "/account/delete", AccountDeleteLive` inside `live_session :frame`, in the
  `[:browser, :require_authenticated]` scope.
- Signed out: `302` to `/sign-in?return_to=%2Faccount%2Fdelete` with the restricted notice
  (existing `UserAuth` behavior).
- Signed in: `200`, the screen of [ui-delete-screen.md](ui-delete-screen.md). Opening the page
  writes nothing.
- Responses carry `cache-control: no-store, private` (existing gate).

## 2. `POST /account/delete` (the deletion)

Pipeline `:account_delete`: `accepts ["json"]`, `fetch_session`, `fetch_flash`,
`protect_from_forgery`, `fetch_current_scope`, `put_locale`.

**Request**

| Part | Value |
|---|---|
| Cookie | the session cookie (`credentials: "same-origin"`) |
| Header `x-csrf-token` | the page's CSRF token (or the `_csrf_token` form field) |
| Header `accept` | `application/json` |
| Body (`application/x-www-form-urlencoded` from `FormData`) | `confirmation=<typed text>` |

The request carries no account identifier. Any `id`, `user_id` or other parameter is
ignored (FR-013).

**Processing order**

1. No `current_scope` → `401`. Nothing is written.
2. `AccountDeletion.confirmation_matches?(params["confirmation"], scope.user.locale)` is false,
   or the parameter is missing → `422`. Nothing is written.
3. `Accounts.delete_own_account(scope)`:
   - `{:ok, %{locale: l, socket_ids: ids}}` → broadcast `"disconnect"` to every id except the
     requester's own `live_socket_id`, log `account_deleted` (user_id only), then
     `configure_session(renew: true)` + `clear_session()` → `200`, with a marker signed by
     `AccountDeletion.sign_notice(l)` in `redirect`.
   - `{:error, :not_found}` (deleted by a concurrent request) → `401`, session untouched
     (no marker, FR-016).
   - `{:error, :failed}` → `503`. The session row and every data row are unchanged (FR-012).

**Responses** (JSON, never cached)

| Status | Body | Client action |
|---|---|---|
| `200` | `{"status": "deleted", "redirect": "/sign-in?deleted=<marker>"}` | discard device data, then `location.assign(redirect)` |
| `401` | `{"status": "unauthorized", "redirect": "/sign-in"}` | `location.assign("/sign-in")`, no notice |
| `403` | Phoenix CSRF error (invalid token) | treated as failure → `failed` state |
| `422` | `{"status": "confirmation_mismatch"}` | back to `idle`, field marked invalid |
| `503` | `{"status": "failed"}` | `failed` state with "Try again" |

Bodies never contain the email, name or any data of the account.

## 3. `GET /sign-in` (changed)

- When `?deleted=` holds a valid marker whose `<code>` is a supported language, the page renders `#notice-account-deleted` (`kind: :info`, `lang=<code>`) inside the polite
  live region `#sign-in-notice`. The text comes from the catalog in that language. It
  replaces the restricted notice for this request.
- The marker is signed, expires after 5 minutes and holds only the language. It is not in the
  session, because all tabs share that cookie and a second tab could show the notice too.
- The client removes the marker from the address, so a reload or a second visit shows no notice
  (FR-008, FR-016).
- An unsupported, tampered or expired marker renders no notice.

## 4. Test seams (test and e2e builds only, `/__test__` scope, `:browser` pipeline)

| Route | Effect |
|---|---|
| `POST /__test__/account/fail-next-delete` | the next `delete_own_account/1` of the signed-in user raises *after* the cascade, inside the transaction → rollback → `503` |
| `POST /__test__/account/delay-next-delete?ms=N` (`0..@max_delay_ms`) | the next deletion of the signed-in user waits `N` ms inside the transaction (busy state, double submit); invalid `ms` → `422` |

Both use `FaultInjection` with the key `:account_delete` scoped to the user id, the same
pattern as `fail_next_export`/`delay_next_export`. They are not page routes and get no
registry row.

## 5. Routes not changed

- `POST /practice/facts` answers `401` once the session is gone. No change (research R-09).
- `DELETE /sign-out` stays idempotent.
