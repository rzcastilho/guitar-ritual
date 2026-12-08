# Contract: Sign-in observability (002-google-sign-in)

Extends [001-skeleton contracts/observability.md](../../001-skeleton/contracts/observability.md). Decisions R-10, R-14 in [../research.md](../research.md).

## Allowed fields (FR-021)

Sign-in log entries carry **only** these metadata keys, added to the prod formatter allow-list in `config/prod.exs`:

| Key | Values |
|---|---|
| `event` | `sign_in` \| `sign_in_failure_spike` \| `google_credentials_missing` \| `sign_out` \| `session_expired` |
| `outcome` | `success` \| `canceled` \| `provider_error` \| `rejected` \| `account_error` |
| `user_id` | internal UUID or absent (absent for every non-success outcome) |
| `alert` | `true` (only on `sign_in_failure_spike`) |
| `count`, `window_seconds` | integers (only on `sign_in_failure_spike`) |

Never logged: email, name, photo URL, provider identifier (`sub`), `code`, `state`, `nonce`, PKCE verifier, any provider token, cookies, session contents, IP address. The 001 param filter list (`code state email name photo picture token …`) already covers `/auth/google/callback` params in blocking-error reports. A CaptureLog test drives every outcome and asserts none of the persona's email/name/sub/picture strings appear in captured logs.

## Events

| Event | Level | When | Message |
|---|---|---|---|
| `sign_in` | info | every attempt resolved on the server | `"sign_in"` with `outcome` (+ `user_id` on success) |
| `sign_out` | info | `DELETE /sign-out` with a session | `"sign_out"` with `user_id` |
| `session_expired` | info | an expired session is detected | `"session_expired"` with `user_id` |
| `sign_in_failure_spike` | **error** | counted failures in the rolling window exceed the threshold while armed | `"sign_in_failure_spike"` with `alert=true`, `count`, `window_seconds` |
| `google_credentials_missing` | **error** | once at boot in a prod build when `GOOGLE_CLIENT_ID` or `GOOGLE_CLIENT_SECRET` is unset | `"google_credentials_missing"` |

## Alert semantics (FR-018, SC-008)

- Counted: `provider_error`, `rejected`, `account_error`. Not counted: `canceled`, client-only `blocked`.
- Window 15 min rolling, threshold 10 (alert when count **> 10**), both configurable.
- Exactly one `sign_in_failure_spike` per spike; re-armed only after the count stays ≤ threshold for one full window.
- Monitoring rule (operations runbook): alert on any log line with `event=sign_in_failure_spike`. Channel undefined (Q-1).
