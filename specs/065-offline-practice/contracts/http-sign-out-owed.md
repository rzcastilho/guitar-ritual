# Contract: `POST /sign-out/device` (owed sign-out)

Completes at the server a sign-out made while offline (FR-019, research R-09). Called only by the
service worker (`assets/js/sw.ts`) before it forwards the first navigation after the device signed out
offline. Not a page; no registry row.

Router: its own pipeline (`:accepts ["json"]`, `:fetch_session`, `:fetch_current_scope`, no
`:protect_from_forgery`); controller `FretmonkWeb.SessionController.owed_sign_out/2`.

## Request

```
POST /sign-out/device
X-Fretmonk-Sign-Out: owed
Sec-Fetch-Site: same-origin
Cookie: <session>
```

CSRF protection is replaced by two checks, both required, else `403`: the custom header
`X-Fretmonk-Sign-Out: owed` (a cross-site form cannot set it, and a cross-site `fetch` with it needs a
preflight the server never grants) and `Sec-Fetch-Site` equal to `same-origin` when the header is
present.

## Responses

| Status | When | Effect |
|---|---|---|
| `204` | session present | the session token is deleted exactly as `DELETE /sign-out` does (`UserAuth.log_out_user` path, live sockets disconnected); the session cookie is cleared. |
| `204` | no session (already expired) | nothing to delete; idempotent. |
| `403` | header missing or cross-site | nothing changes. |

The worker deletes the `sign_out_owed` marker on `204`; on network error it keeps the marker and
serves the cached shell (signed-out notice).

## Tests

- ExUnit: `204` deletes the token and later requests are signed out; `204` twice; `403` without the
  header and with `Sec-Fetch-Site: cross-site`.
- Playwright (`account-sign-out-offline.spec.ts`): sign out offline, go online, open `/practice` →
  the sign-in screen.
