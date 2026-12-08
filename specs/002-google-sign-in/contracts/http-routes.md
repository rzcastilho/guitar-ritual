# Contract: HTTP routes (002-google-sign-in)

Delta over [001-skeleton contracts/http-routes.md](../../001-skeleton/contracts/http-routes.md). Transport rules (HTTPS, HSTS) are unchanged and apply to every route below. Decisions R-xx are in [../research.md](../research.md).

## Pipelines

| Pipeline | Plugs (in order) | Used by |
|---|---|---|
| `:browser` | existing plugs + `fetch_current_scope` (reads `"user_token"`, validates, renews ≤ 1/h, R-07/R-08) | every HTML route |
| `:redirect_if_authenticated` | signed in → `302` to `/plan` | `GET /` |
| `:require_authenticated` | signed out → flash `:restricted` + `302` to `/?return_to=<path?query>` (GET only); always sets `cache-control: no-store, private` and `pragma: no-cache` | frame LiveViews, `DELETE /sign-out` is exempt from `return_to` |
| `:auth_json` | `accepts ["json"]`, `fetch_session`, `fetch_current_scope` | `GET /auth/status` |

## Route table (new or changed)

| Method & path | Auth | Rendering | Status | Behaviour |
|---|---|---|---|---|
| `GET /` | public; signed in → `302 /plan` | controller HTML | 200 | Sign-in screen ([ui-screens.md](./ui-screens.md) § 1). Accepts `return_to` (sanitised, R-09) and `outcome=canceled\|failed` (popup-as-tab fallback). Header `cross-origin-opener-policy: same-origin-allow-popups`. |
| `GET /plan`, `/practice`, `/exercises` | **required** | LiveView in frame | 200 / 302 | Signed out → `302 /?return_to=/plan` (etc.) with flash `restricted`. `cache-control: no-store, private`. |
| `GET /auth/google` | public | controller | 302 / 200 | Opened in the popup. Creates the attempt (overwrites any previous one), stores it in the session, `302` to the provider's authorize URL with `response_type=code`, `client_id`, `redirect_uri`, `scope=openid email profile`, `state`, `nonce`, `code_challenge`, `code_challenge_method=S256`, `prompt=select_account`. Query: `return_to` (optional). If the provider is not configured → `200` outcome page with `failed` (counted `provider_error`). `cache-control: no-store`. |
| `GET /auth/google/callback` | public | controller | 200 | Provider redirect target. Query from provider: `code`+`state`, or `error`+`state`. Resolves the outcome per [data-model.md § 3](../data-model.md) and renders the outcome page ([ui-screens.md](./ui-screens.md) § 2). On success: upsert user, insert session row, `configure_session(renew: true)`, put `"user_token"` and `"live_socket_id"`. Never redirects to an external URL. `cache-control: no-store`; `cross-origin-opener-policy: same-origin-allow-popups`. |
| `GET /auth/status` | public | JSON | 200 | `{"signed_in": true\|false}` — nothing else. `cache-control: no-store`. Counts as activity when signed in. |
| `DELETE /sign-out` | session optional | controller | 302 | Deletes this browser's session row (if any), broadcasts `"disconnect"` on `live_socket_id`, drops the cookie session, `302 /` **without** flash. CSRF-protected (`phoenix_html` `data-method="delete"` link). Idempotent: signed out → same redirect. |
| `GET /terms`, `/privacy`, `/offline`, `/health` | public | unchanged | unchanged | Reachable signed in or out (FR-008). |
| `GET /live/websocket` | — | LiveView socket | 101 | Frame LiveViews re-validate on mount, every reconnect and every event (R-08). |

## Dev/test/e2e-only routes (absent in `MIX_ENV=prod` builds → 404)

Compiled only when `Application.compile_env(:guitar_ritual, :simulated_google)` is `true` (R-02, R-13).

| Method & path | Behaviour |
|---|---|
| `GET /__simulated_google/authorize` | Simulator consent screen. Requires the query an authorize request carries (`client_id`, `redirect_uri`, `state`, `nonce`, `code_challenge`); renders identity fields and the actions **Continue**, **Decline**, **Fail** ([ui-screens.md](./ui-screens.md) § 4). |
| `POST /__simulated_google/authorize` | Applies the chosen action: Continue → stores `{code ⇒ identity, nonce, code_challenge}` in the simulator store and `302` to `redirect_uri?code=…&state=…`; Decline → `302 redirect_uri?error=access_denied&state=…`; Fail → `302 redirect_uri?error=temporarily_unavailable&state=…`. Test knobs: `tamper_state=1` (sends a different state), `reuse_code=<code>` (sends an already-redeemed code). |

Compiled only when `test_routes` is true (`test`, `e2e`):

| Method & path | Behaviour |
|---|---|
| `POST /__test__/session/age` | Body `minutes=<int>`: subtracts that many minutes from the current browser session's `last_active_at` (and the user's `last_access_at`). `204`. Used by Playwright US5. |
| `POST /__test__/sign-in-failures` | Body `count=<int>&category=<provider_error\|rejected\|account_error>`: records that many failures in `SignInMonitor` (SC-008 smoke in e2e). `204`. |

## Response headers on internal and auth responses

| Response | `cache-control` | Other |
|---|---|---|
| Frame LiveViews (dead render) | `no-store, private` | `pragma: no-cache` |
| `/auth/google`, `/auth/google/callback`, `/auth/status` | `no-store` | |
| `GET /` (sign-in) | default (`max-age=0, private, must-revalidate`) | COOP `same-origin-allow-popups` |
