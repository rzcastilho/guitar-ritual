# Contract: routes and screen states (067)

All pages: `cache-control: no-store`; pages that carry or follow a token also send
`referrer-policy: no-referrer` and `x-robots-tag: noindex` (as 066). No address, token, Google id or
name appears in any URL, log line or flash key — only in the owner's own page body.

## 1. New page route

### `GET /account/sign-in-methods` — `FretmonkWeb.SignInMethodsLive` (`live_session :frame`)

Signed-in rules (FR-001): visitor → `/sign-in?return_to=/account/sign-in-methods` with the
restricted-area notice; account with a pending display name → `/account/name` first.

DOM contract (ids used by tests):

| Element | Id / attributes |
|---|---|
| Back link to the Plan, above the `h1` | `#sign-in-methods-back` |
| Level 1 heading "Sign-in methods" | `#sign-in-methods-title` |
| Result region (polite) | `#sign-in-methods-status` `role="status"` (added, removed, connected, already connected, not connected, add cancelled) |
| Error region | `#sign-in-methods-error` `role="alert"` (refusals, last method, throttled, offline) |
| Google row | `#sign-in-method-google` `data-connected="true|false"` |
| Email row | `#sign-in-method-email` `data-connected="true|false"` |
| Row address | `#sign-in-method-<kind>-address` (`data-user-data`; absent when not connected) |
| Row date | `#sign-in-method-<kind>-added` (date in the account's language) |
| "Not connected" text | `#sign-in-method-<kind>-missing` |
| Remove | `#sign-in-method-<kind>-remove` (button; `aria-disabled="true"` + `aria-describedby="sign-in-methods-last-hint"` when it is the only method — focusable, never `disabled`) |
| Last-method explanation | `#sign-in-methods-last-hint` (text, always visible when one method) |
| Add Google | `#sign-in-method-google-add` — the Google button of 03 §19 (popup, `GoogleSignIn` hook) to `/auth/google?intent=add` |
| Add email | `#sign-in-method-email-add` opens the form in place |
| Add email form | `#add-email-form` (`phx-submit="request_email"`), field `#add-email-address` (labelled, `type="email"`, `autocomplete="email"`), submit `#add-email-submit` |
| Neutral answer | `#add-email-sent` `role="status"` (066 FR-006 text, the same for every address) |
| Remove dialog | `<dialog id="remove-method-dialog">` (02 §12): title `#remove-method-title` naming the method, text, confirm `#remove-method-confirm`, cancel `#remove-method-cancel` |

LiveView events:

| Event | Params | Server answer |
|---|---|---|
| `request_email` | `%{"add_email" => %{"address" => a}}` | invalid → field error, nothing sent; `{:ok, :queued}` → neutral answer; throttled → 066 FR-026 refusal; the field keeps `a` in every case. |
| `remove` | `%{"kind" => "google" | "email"}` | `:ok` → list re-read, status "…removed", other sessions disconnected; `{:error, :last_method}` → alert, nothing changed; `{:error, :not_connected}` (stale) → list re-read + status "already removed". |

Flash keys set by controllers before redirecting here: `sign_in_methods` with values
`google_added`, `google_taken`, `google_cancelled`, `google_already`, `email_added`, `email_taken`,
`email_taken_google`, `email_already` — the LiveView maps each to a catalog text in the matching
region. A value outside the list is ignored.

Offline (LiveView disconnected): `#sign-in-methods-offline` notice "You need a connection to change
sign-in methods." and every submit is inert; typed text stays.

## 2. Changed routes

### `GET /auth/google` (AuthController.request)

New optional `intent`:

| `intent` | Condition | Effect |
|---|---|---|
| absent | — | unchanged (002). |
| `add` | browser signed in | insert `add_google` proof (user, session, 15 min); attempt gets `proof`, `intent: "add"`, `return_to: "/account/sign-in-methods"`. An attempt with a proof is aged against `proof_ttl` (15 min), not the 10-minute `attempt_ttl` (R-07, FR-009). |
| `add` | signed out | ignored → usual sign-in. |
| `connect` | session holds `connect_proof` | attempt gets that token, `intent: "connect"`; `return_to` is the link's saved destination. |
| `connect` | no `connect_proof` | ignored → usual sign-in. |

### `GET /auth/google/callback` (AuthController.callback)

After state/attempt checks and the code exchange (unchanged):

| Attempt | Outcome |
|---|---|
| no proof | unchanged: resolve identity, sign in, outcome page. |
| `intent=add`, proof valid for this session | `SignInMethods.add_google(proof_token, identity)`: `{:ok, _}` → flash `google_added`; `{:error, :taken}` → flash `google_taken` (browser stays signed in as A, B untouched); `{:error, :already_connected}` → `google_already`. **No `log_in_user`.** Outcome page → opener goes to `/account/sign-in-methods`. |
| `intent=add`, provider answered `access_denied` | flash `google_cancelled`, opener → `/account/sign-in-methods`. |
| `intent=add`, proof invalid/expired/other session | usual sign-in (FR-009). |
| `intent=connect` | usual sign-in of the identity, then `SignInMethods.connect_email(proof_token, user)`: `{:ok, _}` → flash `connected`; `{:error, reason}` → flash `not_connected_<reason>` (`other_account`, `has_email`, `taken`, `expired`). Session's `connect_proof` dropped. Destination: saved `return_to` or `/plan`. |

### `GET /auth/email/open` / `POST /auth/email/open` (EmailLinkController)

`peek/1` now returns `purpose` and `user_id`.

| Link | Browser | Result |
|---|---|---|
| `sign_in` | any | unchanged 066 behaviour, except the Google-account page (below). |
| `add_method` | signed in as `link.user_id` | consume + `SignInMethods.add_email/2` → redirect `/account/sign-in-methods` with flash `email_added` / `email_taken` / `email_taken_google` / `email_already`. The link is used up in every one of these. |
| `add_method` | signed out, or signed in as another account | **not consumed**; page "Open this link where you asked for it" (state 3 below). |
| `add_method` | expired/used/unknown | 066 "expired or already used" page. |
| any, `POST` | — | `add_method` links are never consumed by POST: same page as the row above. |

States of `/auth/email/open` (registry row extended, `06-screens.md`):

1. Confirmation "Sign in on this device?" — unchanged.
2. Expired or already used — unchanged.
3. **New** "Open this link where you asked for it": `#email-link-wrong-account`, `h1`
   `#email-link-wrong-account-title`, one sentence ("Sign in to the account you asked from, then open
   the link again."), outline link `#email-link-wrong-account-sign-in` to `/sign-in` (or, when
   signed in to another account, the sentence only plus the same link text "Go to sign-in"). Shows no
   address, name or account data.
4. **Changed** Address that signs in with Google: keeps "Continue with Google"
   (`#google-sign-in`), adds "Connect this address to that account" (`#email-link-connect`, secondary
   button, popup to `/auth/google?intent=connect`) and one sentence explaining it. The page still uses
   up the link, creates nothing, signs nobody in; it now also writes the `connect_email` proof and
   the `connect_proof` session key. One accent fill: the Google button keeps its documented brand
   deviation; "Connect" is secondary.
5. Neutral failure page — unchanged.

### Account menu (component, every signed-in page)

- `#account-provider` lists every connected method in row order ("Google · Email").
- New outline link `#account-sign-in-methods-link` "Sign-in methods" → `/account/sign-in-methods`,
  right after `#account-reminders-link`.
- `#account-email` shows `users.email` (the own address, FR-006).

### `POST /account/export`

JSON `account` object: `sign_in_provider` replaced by
`sign_in_methods: [{"kind": "google"|"email", "email": "...", "added_at": "<ISO 8601>"}]`, in row
order (FR-036).

## 3. Revoked sessions

A browser whose `user_sessions` row was deleted by a removal: next HTTP request → `/sign-in` (no
restricted-area notice unless the URL was a restricted page opened as a visitor — existing rule);
live sockets receive `"disconnect"` and their reconnect resolves no scope (FR-022).

## 4. Test-only routes (compiled into dev/test/e2e only, `/__test__` scope)

| Route | Purpose |
|---|---|
| `POST /__test__/sign-in-methods/age-proofs` | moves every proof's `expires_at` into the past (Story 5 scenario 5, FR-009). |
| `POST /__test__/sign-in-methods/fail-notices` | makes `FakeMailbox` refuse the next notices (Story 6 scenario 5) — reuses the existing mailbox fault seam if present. |
| existing 066 capture routes | read captured messages and their links. |
| existing simulated Google | supplies `sub`/email/name/picture for add and connect. |
