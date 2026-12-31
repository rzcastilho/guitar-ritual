# Contract: HTTP routes (066)

All routes are in `lib/fretmonk_web/router.ex`, pipeline `:browser` (session, CSRF, locale) unless
noted. Every response below carries `cache-control: no-store, private`; the `/auth/email/*` pages also
carry `referrer-policy: no-referrer` and `x-robots-tag: noindex`. No response body, header or log line
contains the address, the token, the name or the client address (FR-031), except the owner's own
address in the account menu and export.

## `GET /sign-in` (changed, `PageController.sign_in`)

Unchanged Google part (FR-001, FR-037). New query parameters:

| Param | Effect |
|---|---|
| `email=focus` | The email field gets `autofocus` ("Use another address"). |
| `link=expired` | Info notice "That link no longer works. Ask for a new one below." in `#sign-in-notice`, and the email field gets `autofocus` (US3-4). |
| `return_to` | As today; also written as a hidden `return_to` field of the email form (FR-004). |

New elements: `#sign-in-divider` ("or"), `#email-sign-in-form` (`POST /sign-in/email`) with
`#email-sign-in-address` (`type="email"`, `autocomplete="email"`, visible label), the explanation
`#email-sign-in-explain` (no password, once, 15 minutes, never shown to others), the button
`#email-sign-in-submit` ("Send me a link"), hidden notices `#notice-email-offline`
(`role="alert"` region) and, when rendered after a refusal, `#notice-email-throttled`.

## `POST /sign-in/email` (new, `EmailSignInController.create`)

Pipelines: `:browser`, `:redirect_if_authenticated`.

Params: `email` (string), `return_to` (optional), `resend` (`"true"`: the address comes from the
session's `"email_request"`, the `email` param is ignored).

Order (clarify): format → limits → queue.

| Case | Response |
|---|---|
| Malformed / > 254 bytes / missing | `422`, `/sign-in` re-rendered: field error "Enter a valid email address", value kept, nothing written. |
| Refused by a limit | `429`, `/sign-in` (or the sent state when `resend=true`) re-rendered with `#notice-email-throttled` in `#sign-in-alert`: "Too many links were asked for. You can ask again in %{count} minute(s)." / "…in %{count} second(s)."; value kept; nothing written. Identical for any address. |
| Accepted | Link row upserted, two request rows, Oban job (one transaction); session gets `"email_link_device"` and `"email_request"`; `303` → `/sign-in/email/sent`. |
| `resend=true` without `"email_request"` in session | `303` → `/sign-in?email=focus`. |

## `GET /sign-in/email/sent` (new, `EmailSignInController.sent`)

Pipelines: `:browser`, `:redirect_if_authenticated`. Without `"email_request"` in the session: `303` →
`/sign-in`. Otherwise `200`: the sign-in layout with the card replaced by `#email-sent` (`role="status"`
heading region): "Check your email", "If this address can receive mail, a message with a sign-in link
is on its way. The link works once, for 15 minutes.", `#email-use-another` (link to
`/sign-in?email=focus`, keeps `return_to`), and `#email-send-again` (form `POST /sign-in/email`,
`resend=true`) — disabled with `data-wait-seconds` and a visible "Send again in %{count} s" while the
60-second rule applies. No address on the page (SC-004).

## `GET /auth/email/open?token=…` (new, `EmailLinkController.open`)

Pipeline `:browser` (no `:redirect_if_authenticated`; FR-018 is handled here).

| Case | Response |
|---|---|
| Signed-in browser | `302` → peeked `return_to` (re-sanitized) or `/plan`; link untouched (FR-018). |
| Token not live (unknown, malformed, used, replaced, expired) | `200` expired page `#email-link-expired` (h1 "This link has expired or was already used", action `#email-link-send-another` → `/sign-in?link=expired`). |
| Live, same device (R-05) | Consume (R-02) and resolve the account (R-06): see "Resolution" below. |
| Live, other device | `200` confirmation page `#email-link-confirm`: h1 "Sign in on this device?", form `#email-link-confirm-form` (`POST /auth/email/open`, hidden `token`) with `#email-link-confirm-submit` ("Sign in on this device") and the link `#email-link-leave` ("Not now", → `/`). Nothing consumed, no account looked up (FR-016). |

## `POST /auth/email/open` (new, `EmailLinkController.confirm`)

Params: `token`. Signed-in browser → as in the GET. Otherwise consume; not live → expired page;
live → "Resolution". The requesting browser is never signed in by this (its session is not involved).

### Resolution (after consumption)

| Account state for the address | Response |
|---|---|
| An `:email` account exists (FR-020, wins over Google) | Session created (`UserAuth.log_in_user/2`, 14-day rule), `last_access_at` updated, `302` → destination or `/plan`; if its name is still pending → `/account/name?return_to=…`. |
| No `:email` account, a `:google` account's stored email matches (FR-021) | `200` page `#email-link-google-account`: h1 "This address signs in with Google", text, Google button `#google-sign-in` labelled "Continue with Google" with `data-return-to`; header `cross-origin-opener-policy: same-origin-allow-popups`. Nobody signed in, nothing created. |
| No account (FR-019) | Account created (R-06), counted, session created, `302` → `/account/name?return_to=…`. |
| Database error | `200` page with the generic sign-in failure notice (`login.failed.*`) and a link to `/sign-in`; outcome logged as `account_error`. |

## `GET /account/name` (new, `DisplayNameLive`)

`live_session :name_step`, `on_mount: [{UserAuth, :require_authenticated}]`, pipeline
`[:browser, :require_authenticated]` with the name gate skipped for this route. Param `return_to`.
A user whose name is not pending is sent to the destination or `/plan`. Form `#display-name-form`
(`phx-change="validate"`, `phx-submit="save"`), field `#display-name-input` (label "Display name",
hint "Other people see it on plans you publish. Your email is never shown."), submit
`#display-name-save`. The frame shows only the brand and `#sign-out` (existing `DELETE /sign-out`).

## Name gate (changed `UserAuth`)

| Entry point | Pending account behavior |
|---|---|
| `require_authenticated/2` plug (HTML pipelines incl. `export_download`, `account_delete`) | `302` → `/account/name?return_to=<sanitized GET path>` |
| `on_mount(:require_authenticated)` | `{:halt, redirect(to: /account/name?return_to=…)}` |
| `on_mount(:mount_current_scope)`, public controllers | Rendered as a visitor (`current_scope: nil`) |
| JSON pipelines that resolve a scope (`practice_json`, `auth_json` except `/auth/status`) | `403 {"error":"name_required"}` |
| `redirect_if_authenticated` (`/sign-in`) | `302` → `/plan` → name step |

## `ReturnTo` (changed)

Also excluded: `/sign-in/…` (prefix), `/account/name`.

## Test-only (compiled only with `:test_routes`; 404 in prod)

| Route | Purpose |
|---|---|
| `GET /__test__/reminders/mailbox` | Existing: every captured message (sign-in links included). |
| `DELETE /__test__/reminders/mailbox` | Existing: clear. |
| `POST /__test__/reminders/mailbox/fail` / `recover` | Existing: temporary sending failure seam. |
| `POST /__test__/sign-in/links/age` | New, `:health_json` pipeline. Body `{"seconds": n}`: moves `inserted_at` / `expires_at` of every link row and `inserted_at` of every request row back by `n` seconds; with `"only": "requests"` the links stay and only the request rows move; with `"email": a` only the link of that address moves. |
