# Data Model: Linked Sign-in Methods (067)

One migration, generated with `mix ecto.gen.migration add_linked_sign_in_methods`. PostgreSQL 18.
All times `utc_datetime` (seconds). Decisions referenced as R-nn are in [research.md](./research.md).

## 1. `users` (changed)

| Column | Change | Meaning after 067 |
|---|---|---|
| `provider` | kept, unchanged values `google` / `email` | **Created with** (immutable). Read only by the name step rule and the Google name refresh (R-02). Never shown as "the" method. |
| `provider_uid` | **dropped** (after backfill) | Moved to `user_sign_in_methods.identifier`. |
| `email` | kept | **Own address**: copy of the `email` of the oldest connected method, rewritten in the transaction of every add, remove and Google sign-in (FR-006). Read by reminders, export, account menu. |
| `photo_url` | kept | Set from Google on Google sign-in and on add Google; set to `NULL` when Google is removed (FR-021). |
| `name` | kept | Never written by add/remove/connect (FR-010, FR-018). A Google sign-in refreshes it only when `provider = 'google'`. |

Indexes dropped: `users_provider_provider_uid_index` (unique), `users_google_email_lower_index`.

## 2. `user_sign_in_methods` (new) — schema `Fretmonk.Accounts.SignInMethod`

| Column | Type | Rules |
|---|---|---|
| `id` | uuid PK | |
| `user_id` | uuid, FK `users(id) ON DELETE CASCADE`, not null | Never cast. |
| `kind` | varchar(8), not null | `CHECK (kind IN ('google','email'))`; Ecto.Enum `[:google, :email]`. |
| `identifier` | varchar(255), not null | Google: the `sub`. Email: the address normalized by `EmailAddress.normalize/1` (trimmed, lower case). |
| `email` | varchar(320), not null | Google: the email from Google's latest sign-in (FR-003). Email: equal to `identifier`. |
| `inserted_at` | utc_datetime, not null | "Date added" (FR-002); backfilled rows take `users.inserted_at` (FR-005). |
| `updated_at` | utc_datetime, not null | Changed when a Google sign-in refreshes `email`. |

Indexes:

- `user_sign_in_methods_kind_identifier_index` UNIQUE `(kind, identifier)` — each method belongs to
  at most one account (FR-034).
- `user_sign_in_methods_user_id_kind_index` UNIQUE `(user_id, kind)` — at most one of each kind.
- `user_sign_in_methods_google_email_lower_index` on `lower(btrim(email)) WHERE kind = 'google'` —
  "held as another account's Google email" (R-04).

Invariant (enforced by `SignInMethods.remove/2` under `FOR UPDATE` on the user row, R-09): every
account has **one or two** rows. The own address is `email` of the row with the smallest
`(inserted_at, id)`.

Backfill (in the migration, before dropping `provider_uid`):

```sql
INSERT INTO user_sign_in_methods (id, user_id, kind, identifier, email, inserted_at, updated_at)
SELECT gen_random_uuid(), id, provider, provider_uid, email, inserted_at, inserted_at FROM users;
```

`down`: re-add `provider_uid`, fill it from each user's method of kind `provider`, recreate the two
dropped indexes, drop the new tables and columns.

## 3. `email_sign_in_links` (changed)

| Column | Change | Rules |
|---|---|---|
| `purpose` | **new** varchar(12), not null, default `'sign_in'` | `CHECK (purpose IN ('sign_in','add_method'))`. |
| `user_id` | **new** uuid, nullable, FK `users(id) ON DELETE CASCADE` | The account that asked to add the address. |
| `device_hash` | now **nullable** | |

New check `email_sign_in_links_purpose_fields`:
`(purpose = 'sign_in' AND device_hash IS NOT NULL) OR (purpose = 'add_method' AND user_id IS NOT NULL)`.

Unchanged: one row per `email` (unique), so a newer link of either purpose replaces the older one
(FR-012); `token_hash` written by the delivery job; `expires_at = inserted_at + 15 min`.

States of a row: *queued* (`token_hash` NULL) → *sent* (`token_hash` set) → deleted on use, on
replacement (row replaced), on expiry (pruner), on removal of that address's method (R-09) or on
account deletion (cascade / `erase_for_address/1`).

## 4. `email_sign_in_requests` (unchanged)

The limit records are shared by both purposes: same `address` and `place` keys (FR-014).

## 5. `sign_in_method_proofs` (new) — schema `Fretmonk.Accounts.SignInMethodProof`

The "Pending addition" entity: a short-lived, single-use step held between two requests.

| Column | Type | Rules |
|---|---|---|
| `id` | uuid PK | |
| `kind` | varchar(16), not null | `CHECK (kind IN ('add_google','connect_email'))`. |
| `token_hash` | bytea, not null, UNIQUE | SHA-256 of a 32-byte random token; the raw token lives only in the encrypted session cookie. |
| `user_id` | uuid, not null, FK `users ON DELETE CASCADE` | `add_google`: the account adding. `connect_email`: the account that held the address as its Google email when the link was opened. |
| `session_id` | uuid, nullable, FK `user_sessions ON DELETE CASCADE` | Required for `add_google` (bound to the browser's session); NULL for `connect_email` (that browser is signed out). |
| `email` | varchar(320), nullable | Required for `connect_email`: the normalized address whose link was opened. |
| `expires_at` | utc_datetime, not null | `now + 15 min` (Clarifications). |
| `inserted_at` | utc_datetime, not null | |

Checks: `add_google` ⇒ `session_id IS NOT NULL`; `connect_email` ⇒ `email IS NOT NULL`.
Index on `expires_at` (pruned by the existing `PruneSignInRecords` cron worker).

Lifecycle: inserted → consumed by `DELETE … WHERE token_hash = ? AND expires_at > now RETURNING *`
(single use) → or deleted by expiry, session revocation (cascade), account deletion (cascade) or a
removal of a method (R-09 deletes the account's proofs).

## 6. `sign_in_method_notices` (new) — schema `Fretmonk.Accounts.SignInMethodNotice`

One pending "Change notice" to one recipient.

| Column | Type | Rules |
|---|---|---|
| `id` | uuid PK | Job args hold only this id. |
| `user_id` | uuid, not null, FK `users ON DELETE CASCADE` | |
| `recipient` | varchar(320), not null | One of the account's own distinct addresses (trimmed, lower case) just before the change (FR-029, FR-032). |
| `event` | varchar(8), not null | `CHECK (event IN ('added','removed'))`; a connection is `added`. |
| `method_kind` | varchar(8), not null | `google` / `email`. |
| `method_email` | varchar(320), not null | The address of the method added or removed (FR-030). |
| `locale` | varchar(16), not null | The account's language at the change. |
| `occurred_at` | utc_datetime, not null | Written in the message in UTC with the label "UTC". |

Recipient rule (pure function `SignInMethods.notice_recipients/3`):
`distinct(normalize(m.email) for m in methods_before) − {normalize(added_address)}`. For a removal
`methods_before` includes the removed method. Empty set ⇒ no row (FR-029, Story 6 scenario 4).

Lifecycle: inserted in the change's transaction → `DeliverMethodNotice` sends → row deleted on
success, on permanent refusal, or when `occurred_at` is older than 15 minutes (dropped, FR-031).

## 7. Session keys (encrypted cookie)

| Key | Holder | Content |
|---|---|---|
| `sign_in_attempt` (existing) | Google popup | gains optional `"proof"` (raw proof token) and `"intent"` (`"add"` / `"connect"`). Still deleted before the code exchange. |
| `connect_proof` (new) | the browser that opened a Google-held address's link | raw token of a `connect_email` proof; dropped after use or on sign-out. |

## 8. Oban

| Worker | Queue | Args | Unique |
|---|---|---|---|
| `Accounts.Workers.DeliverSignInLink` (changed) | `sign_in` | `link_id` | unchanged; builds the message by `purpose` |
| `Accounts.Workers.DeliverMethodNotice` (new) | `sign_in` | `notice_id` | `keys: [:notice_id]`, period infinity |
| `Accounts.Workers.PruneSignInRecords` (changed) | cron | — | also deletes expired proofs and notices older than 15 minutes |

## 9. Entity → spec mapping

| Spec entity | Storage |
|---|---|
| Account | `users` (own address = `users.email`, R-02) |
| Sign-in method | `user_sign_in_methods` |
| Pending addition | `sign_in_method_proofs` (`add_google`, `connect_email`) and `email_sign_in_links` with `purpose = add_method` |
| Sign-in link | `email_sign_in_links` (+ `purpose`) |
| Change notice | `sign_in_method_notices` + `DeliverMethodNotice` job |
| Session | `user_sessions` (unchanged; bulk-deleted except the current one on removal) |

## 10. Validation rules

- Address: `EmailAddress.normalize/1` (066 FR-005), max 254 for links, 320 for stored emails.
- Add email accepted iff: link `purpose = add_method`, `user_id = scope.user.id`, unexpired; account
  has no `email` method; no other account has `(email, address)`; no other account has a Google method
  with `lower(btrim(email)) = address`. The account's own Google email never blocks (FR-017).
- Add Google accepted iff: proof valid for this session; no account has `(google, sub)`; the account has
  no Google method.
- Connect accepted iff: proof valid; signed-in account is `proof.user_id`; its Google method's email
  normalized equals `proof.email`; it has no email method; no account has `(email, proof.email)`.
- Remove accepted iff: the account has two methods (checked under the row lock).
