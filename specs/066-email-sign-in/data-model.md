# Data Model: Sign in with Email (066)

PostgreSQL 18 (`compose.yaml` service `db`). Two new tables, one changed table, one new index.
Migrations are generated with `mix ecto.gen.migration`. Decisions are explained in
[research.md](./research.md) (R-01, R-02, R-07).

## 1. `users` (changed)

| Column | Change | Notes |
|---|---|---|
| `provider` | `Ecto.Enum` values become `[:google, :email]` | Stored as string; no DB change (no check constraint exists on it). |
| `provider_uid` | none | For `:email` it is the normalized address (trimmed, lower case, ≤ 254 bytes). |
| `email` | none (`varchar(320) NOT NULL`) | For `:email` it equals `provider_uid`. Private: shown only in the owner's menu and export (FR-024). |
| `name` | none (`varchar(200)`, nullable) | `NULL` for a new email account until the name step saves 1–60 graphemes (FR-023). Google accounts are unchanged. |
| `locale` | none | For a new email account: the interface language detected when the link is used; set on insert only. |
| `photo_url` | none | Always `NULL` for email accounts. |
| `tier` | none | Struct default; never cast (Principle IX). |

New index (migration `add_email_sign_in`):

- `users_google_email_lower_index` on `(lower(btrim(email)))` `WHERE provider = 'google'` — the
  FR-021 lookup.

Existing `users_provider_provider_uid_index` (unique `(provider, provider_uid)`) enforces one email
account per address (FR-022).

**Derived state** (no column): `Accounts.display_name_pending?(user)` is
`user.provider == :email and is_nil(user.name)`.

**Validation** — `User.email_account_changeset/2` (new): sets `provider`, `provider_uid`, `email`,
`locale`, `last_access_at` on the struct (none cast, per AGENTS.md). `User.display_name_changeset/2`
(new): casts only `:name`; trims; required; `validate_length(:name, min: 1, max: 60)` (graphemes);
refuses values matching `~r/@[^@]*\./` (shaped like an email). Rendered as plain text everywhere
(HEEx escaping; Principle IV).

**State transitions** (email account):

```text
(none) --link used, no account of any method--> created, name pending
created, name pending --name step saved--> active
active --link used--> active (last_access_at updated)
any --account deleted--> (none)   (a later link starts a new account)
```

## 2. `email_sign_in_links` (new)

One live credential per address.

| Column | Type | Notes |
|---|---|---|
| `id` | `uuid` PK | `binary_id`. Only this goes into the Oban job args. |
| `email` | `varchar(254) NOT NULL` | Normalized address. **Unique** (`email_sign_in_links_email_index`): a new request replaces the row (FR-009). Needed to create the account; erased on use, expiry prune or account deletion. |
| `token_hash` | `bytea NULL` | `SHA-256(raw token)`; `NULL` until the delivery job generates the token (R-03). **Unique** where not null. |
| `device_hash` | `bytea NOT NULL` | `SHA-256(device nonce)` kept in the requesting browser's session (R-05). |
| `return_to` | `varchar(2048) NULL` | `ReturnTo.sanitize/1` output; re-sanitized when used (FR-008). |
| `locale` | `varchar(16) NOT NULL` | Language of the message (FR-011): the request's detected interface language. |
| `inserted_at` | `utc_datetime NOT NULL` | Request time. |
| `expires_at` | `utc_datetime NOT NULL` | `inserted_at + link_ttl` (15 min). Index for the prune. |

**Lifecycle**:

```text
requested (token_hash NULL) --job attempt--> sent (token_hash set; a retry replaces it)
requested|sent --newer request for the address--> replaced (row overwritten: old token unknown)
sent --used (DELETE … RETURNING, expires_at > now)--> gone
any --expires_at passed--> dead (refused on open; deleted by the 15-minute prune)
any --account with that email deleted--> gone
```

A row is never updated to "used": use deletes it, so a second use, an expired, a replaced and an
invented token all find nothing and get the same page (FR-017).

## 3. `email_sign_in_requests` (new)

Counts for the limits only (FR-025 to FR-027). No address, no IP.

| Column | Type | Notes |
|---|---|---|
| `id` | `bigserial` PK | |
| `kind` | `varchar(8) NOT NULL` | `address` or `place`; check constraint. |
| `key_hash` | `bytea NOT NULL` | `HMAC-SHA256(limiter_key, kind <> ":" <> value)`, `limiter_key` derived from `secret_key_base` (R-07). Not reversible without the server secret. |
| `inserted_at` | `utc_datetime NOT NULL` | Time of an **accepted** request (refused and malformed requests write nothing). |

Index: `(key_hash, inserted_at)`.

**Rules**: a request is refused when, for its address key, there are ≥ 5 rows in the last hour or the
latest row is < 60 s old, or, for its place key, ≥ 20 rows in the last hour. Values are configuration
(`config :fretmonk, Fretmonk.Accounts.EmailSignIn`). Rows older than one hour are deleted by
`PruneSignInRecords` every 15 minutes (so within one hour of the window's end). Account deletion
deletes the `address` rows of its own address.

## 4. Session cookie keys (not tables)

| Key | Value | Lifetime |
|---|---|---|
| `"email_link_device"` | `%{"nonce" => base64(16 bytes), "at" => unix}` | Overwritten by each request; ignored after 15 min; dropped when sign-in renews the session. |
| `"email_request"` | `%{"email" => address, "sent_at" => unix}` | Backs "Send again", the 60 s countdown and keeping the typed address; dropped on sign-in. |

Both live in the existing encrypted, `SameSite=Lax` Phoenix session cookie.

## 5. Oban

| Queue | Worker | Args | Unique | Retry |
|---|---|---|---|---|
| `sign_in` (5) | `Fretmonk.Accounts.Workers.DeliverSignInLink` | `%{"link_id" => uuid}` | `keys: [:link_id]` while available/scheduled/executing/retryable | `max_attempts: 20`, backoff `min(5·2^(n-1), 60)` s; cancelled when the link is gone or past `expires_at` |
| `default` (cron `*/15 * * * *`) | `Fretmonk.Accounts.Workers.PruneSignInRecords` | `%{}` | — | default |

## 6. Usage measurement

`Metrics.record(user_id, :account_created, date)` when an email account is inserted (feature 029,
no method recorded). Nothing else in this flow is measured (FR-033).

## 7. Entity ↔ spec map

| Spec entity | Storage |
|---|---|
| Account | `users` (§1) |
| Sign-in link | `email_sign_in_links` (§2) + device nonce in session (§4) |
| Link request record | `email_sign_in_requests` (§3) |
| Session | existing `user_sessions` (unchanged; 14-day inactivity, hourly renewal) |
