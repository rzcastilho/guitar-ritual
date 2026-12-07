# Data Model: Google Sign-In (002-google-sign-in)

Phase 1 output for [plan.md](./plan.md). Decisions referenced as R-xx are in [research.md](./research.md). Primary keys are `binary_id` (UUID), timestamps `utc_datetime`, as fixed by 001-skeleton.

Two new tables: `users` and `user_sessions`. The sign-in attempt is a session-cookie value, not a table (R-04). Migrations are generated with `mix ecto.gen.migration create_users` and `mix ecto.gen.migration create_user_sessions`.

---

## 1. `users` — schema `GuitarRitual.Accounts.User`

| Column | Type | Null | Default | Notes |
|---|---|---|---|---|
| `id` | `uuid` | no | generated | Internal user identifier. The only user datum allowed in logs (FR-021). |
| `provider` | `varchar` | no | — | Ecto: `Ecto.Enum, values: [:google]`. Single value today; ready for a second provider. |
| `provider_uid` | `varchar(255)` | no | — | Google `sub`. Never logged, never rendered. |
| `name` | `varchar(200)` | yes | — | Provider display name, trimmed, truncated to 200. `NULL` → catalog `account.default_name` at render (R-06). |
| `email` | `varchar(320)` | no | — | Private to the owner (FR-006). Not unique, not an identity key. |
| `photo_url` | `varchar(2048)` | yes | — | Only `https` URLs; otherwise `NULL` (R-06). |
| `locale` | `varchar(10)` | no | `'pt-BR'` | BCP 47 tag. App validation: inclusion in `["pt-BR"]` (EN added by wave 005 without migration). |
| `last_access_at` | `utc_datetime` | no | — | Set on every successful sign-in and on session renewal (≤ 1 write/hour). |
| `inserted_at` | `utc_datetime` | no | — | Creation time. |
| `updated_at` | `utc_datetime` | no | — | |

**Indexes / constraints**

- `UNIQUE (provider, provider_uid)` — `users_provider_provider_uid_index`; conflict target of the upsert (R-05); guarantees exactly one account under concurrent first sign-ins (FR-005, SC-004).
- `CHECK (photo_url IS NULL OR photo_url LIKE 'https://%')` — `users_photo_url_https` (defence in depth for Principle IV).

**Changeset rules** (`User.identity_changeset/2`, the only changeset; nothing is user-editable in this feature)

- Cast from the normalised identity: `name`, `email`, `photo_url`. `provider`, `provider_uid`, `locale`, `last_access_at` are set programmatically on the struct, never cast (AGENTS.md).
- `validate_required([:email])`, `validate_length(:email, max: 320)`, `validate_length(:name, max: 200)`, `validate_length(:photo_url, max: 2048)`, `validate_format(:photo_url, ~r/^https:\/\//)`.
- `unique_constraint([:provider, :provider_uid])`, `check_constraint(:photo_url, name: :users_photo_url_https)`.

**Not stored**: provider access/ID/refresh tokens, `email_verified`, locale from Google, any other claim (FR-004, Principle IV). The active-plan reference belongs to the plan features.

**Upsert on sign-in** (R-05): insert with `on_conflict: {:replace, [:name, :email, :photo_url, :last_access_at, :updated_at]}`, `conflict_target: [:provider, :provider_uid]`. `inserted_at`, `locale` and `id` of an existing row are preserved.

## 2. `user_sessions` — schema `GuitarRitual.Accounts.UserSession`

One row per signed-in browser (FR-011).

| Column | Type | Null | Notes |
|---|---|---|---|
| `id` | `uuid` | no | |
| `user_id` | `uuid` | no | `REFERENCES users(id) ON DELETE CASCADE` |
| `token_hash` | `bytea` | no | SHA-256 of the 32-byte random token held in the encrypted cookie. The raw token is never stored. |
| `last_active_at` | `utc_datetime` | no | Activity clock for the 14-day inactivity limit (FR-012). |
| `inserted_at` | `utc_datetime` | no | Sign-in time. No `updated_at`. |

**Indexes**: `UNIQUE (token_hash)`; `(user_id)`; `(last_active_at)` for the daily prune job.

**Validity** (evaluated with `now` from `GuitarRitual.Clock`):

```text
valid(row, now)  ⇔  row exists ∧ row.last_active_at > now − session_inactivity   (default 14 days)
renew(row, now)  ⇔  valid(row, now) ∧ now − row.last_active_at ≥ 1 hour
```

Testable examples (spec clarification): last active 14 days + 1 minute ago → invalid (row deleted); 13 days ago → valid and renewed.

### State transitions

```text
                 sign-in success
   (none) ───────────────────────────▶ ACTIVE
                                        │  │
        any request/event (≥1h since    │  │  sign-out on this browser
        last write → last_active_at=now)│  └──────────────────────────▶ (row deleted) — REVOKED
                                        │
        next interaction after          ▼
        last_active_at + 14 days ──▶ EXPIRED (row deleted on sight, or by daily prune)
```

Sign-out on another device deletes a different row; this one stays ACTIVE (US3-5).

## 3. Sign-in attempt (`SignInAttempt`) — session-cookie value (not persisted)

Stored under session key `"sign_in_attempt"` in the encrypted Phoenix session cookie (R-04).

| Field | Type | Notes |
|---|---|---|
| `state` | string (43 chars, url-safe base64 of 32 bytes) | Compared in constant time with the callback's `state`. |
| `verifier` | string (86 chars, url-safe base64 of 64 bytes) | PKCE `code_verifier`; challenge = `base64url(sha256(verifier))`, method `S256`. |
| `nonce` | string (43 chars) | Must equal the ID token's `nonce`. |
| `return_to` | string \| nil | Output of `ReturnTo.sanitize/1` (R-09). |
| `started_at` | integer (unix seconds) | Expires after 600 s (configurable `attempt_ttl`). |

### Outcome mapping

| Situation at callback | Outcome shown | Monitor category | DB writes |
|---|---|---|---|
| Valid state, code exchanged, identity normalised | `success` | — (logged as `success`) | upsert user, insert session |
| `error=access_denied` (decline) with valid state | `canceled` | not counted | none |
| Popup closed before callback (client-detected) | `canceled` | not counted (never reaches server) | none |
| Popup blocked (client-detected) | `blocked` | not counted | none |
| Other `error=…` from provider; token endpoint 4xx/5xx/timeout; adapter not configured | `failed` | `provider_error` | none |
| No attempt in session; state mismatch; attempt older than 10 min; replayed (attempt already consumed); ID-token `iss`/`aud`/`exp`/`nonce` invalid | `failed` | `rejected` | none |
| Missing email; missing `sub`; DB error during upsert/session insert | `failed` | `account_error` | none (transaction rolled back) |

The attempt is removed from the session before any exchange, so every attempt resolves at most once.

## 4. Scope — `GuitarRitual.Accounts.Scope` (in-memory)

`%Scope{user: %User{}, session_id: uuid}` assigned as `current_scope` on connections and sockets (Phoenix 1.8 convention). `nil` when signed out. Future contexts receive the scope and filter by `scope.user.id` (Principle II owner checks).

## 5. Sign-in failure monitor state — `GuitarRitual.Accounts.SignInMonitor` (in-memory, R-10)

| Field | Type | Notes |
|---|---|---|
| `failures` | `:queue` of `DateTime` | Counted failures within the current window. |
| `armed?` | boolean | `true` initially; `false` after an alert. |
| `last_above_at` | `DateTime` \| nil | Last moment the count exceeded the threshold. |
| `threshold` | integer | Config, default 10 (alert when count > threshold). |
| `window` | seconds | Config, default 900. |

Transitions: `armed? ∧ count > threshold` → emit one alert, `armed? := false`. `¬armed? ∧ count ≤ threshold ∧ now − last_above_at ≥ window` → `armed? := true`. Examples (SC-008): 11 counted failures within 15 min → exactly one alert; 10 → none; any number of cancels → none.

## 6. Configuration values

| Key | Default | Where |
|---|---|---|
| `GuitarRitual.Accounts` `:session_inactivity` | `{14, :day}` | `config/config.exs` |
| `GuitarRitual.Accounts` `:session_renew_after` | `{1, :hour}` | `config/config.exs` |
| `GuitarRitual.Accounts` `:attempt_ttl` | `{10, :minute}` | `config/config.exs` |
| `GuitarRitual.Accounts.SignInMonitor` `:threshold`, `:window` | `10`, `{15, :minute}` | `config/config.exs` |
| `GuitarRitual.Accounts.Google` `:client_id`, `:client_secret` | unset | `config/runtime.exs` from `GOOGLE_CLIENT_ID`, `GOOGLE_CLIENT_SECRET` |
| `:identity_provider`, `:simulated_google` | `Google`, `false` | compile-time; `dev.exs`, `test.exs`, `e2e.exs` only override (R-02, R-13) |
| Endpoint session `encryption_salt` | new constant | `lib/guitar_ritual_web/endpoint.ex` (R-04) |
