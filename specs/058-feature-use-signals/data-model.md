# Data Model: Feature-use signals for the team

Decisions: [research.md](./research.md) R-01 to R-03, R-05, R-08, R-10.

## 1. `feature_use_events` (PostgreSQL, new table)

One row = "this account used this feature on this calendar day". Nothing else.

| Column | Type | Null | Notes |
|---|---|---|---|
| `account_id` | `uuid` | no | `users.id` of the signed-in account at write time; a random id after the account is removed. **No foreign key** (the row outlives the account under the random id). |
| `feature` | `text` | no | One of the names of `Fretmonk.Metrics.features/0`. No check constraint (R-02). |
| `date` | `date` | no | The user's local calendar date of the use (FR-004). No time of day. |

- **Primary key**: `(account_id, feature, date)`: at most one row per account, feature and day
  (FR-003). Writes use `ON CONFLICT DO NOTHING`.
- **Index**: `feature_use_events_date_index` on `(date)` for the 12-week scan.
- **No** id, timestamps, tier, device, session, exercise, plan, clip, variation, tempo or speed
  column (FR-002). Rows are never updated except by the anonymization trigger, never deleted.
- **Not exported** by the personal data export (`Fretmonk.DataExport`), the same as `usage_events`.

### Schema

`Fretmonk.Metrics.FeatureUse` (`lib/fretmonk/metrics/feature_use.ex`): `@primary_key false`,
`field :account_id, :binary_id, primary_key: true`, `field :feature, Ecto.Enum,
values: Fretmonk.Metrics.features(), primary_key: true`, `field :date, :date, primary_key: true`.

### Validation rules (on write, `Fretmonk.Metrics.record_feature_use/4`)

| Rule | Outcome |
|---|---|
| `feature` is a string equal to one of the nine names | otherwise `:ignored` (FR-008) |
| `date` parses as ISO 8601 `YYYY-MM-DD` | otherwise `:ignored` |
| `today − 30 ≤ date ≤ today + 1`, `today` = server UTC date (`Fretmonk.Clock`) | otherwise `:ignored` (FR-008) |
| the `users` row of `account_id` exists (locked `FOR KEY SHARE` in the insert transaction) | otherwise `:ignored` (no row survives a concurrent deletion with the real id) |
| `(account_id, feature, date)` already stored | `:duplicate`, nothing written |
| all of the above pass | `:stored`, one row |

`account_id` is always taken from the server's scope (`current_scope.user.id`), never from input
(FR-005).

### Anonymization (FR-013)

Migration replaces `usage_events_anonymize()`:

```text
new_id := gen_random_uuid()
UPDATE usage_events        SET account_id = new_id WHERE account_id = OLD.id
UPDATE feature_use_events  SET account_id = new_id WHERE account_id = OLD.id
```

The `BEFORE DELETE ON users` trigger is unchanged, so `Fretmonk.Accounts.delete_user/1` and the
account-deletion screen need no change. Features and dates are untouched; past figures do not
change (count of distinct ids per week is the same before and after).

## 2. Feature (closed list, code only)

| Name (stable, English) | Trigger (spec Clarifications) | Fired on |
|---|---|---|
| `speed_trainer` | a speed-trainer run starts | device |
| `note_reader` | Note Reader starts listening | device |
| `recorder` | a recording starts | device |
| `backing_audio` | an exercise's backing audio starts playing | device |
| `speed_control` | a clip or backing audio plays at a speed ≠ normal | device |
| `tab_variation_switching` | the user switches to another tablature variation | device |
| `fretboard_editing` | a change in the fretboard region / manual drawing editor | device |
| `multiple_active_plans` | a session made from more than one active plan starts | device |
| `older_history` | a progress week on or before `current Monday − 28 days` is viewed | server (`ProgressLive`) |

Order of this table = order of `Fretmonk.Metrics.features/0` = order of the metrics answer.
Adding a name: append to `features/0` and to the TypeScript `FeatureName` union; no migration.

## 3. Device record (IndexedDB `fretmonk-feature-use` v1, store `events`)

| Field | Type | Notes |
|---|---|---|
| `key` | string (keyPath) | `owner|feature|date` |
| `owner` | string | `currentOwnerId()` at the moment of use |
| `feature` | `FeatureName` | |
| `date` | `YYYY-MM-DD` | `localDateFor(now, deviceZone).date` |
| `state` | `"pending" \| "sent"` | |
| `createdAt` | number (ms) | send order |

### State transitions

```text
(absent) --recordFeatureUse, key absent, owner signed in--> pending
pending  --204 / 4xx other than 401,403,408,429 / 413--> sent   (record kept as a "done today" marker)
pending  --401 / 403--> pending (held until a page load under the same owner)
pending  --5xx / 408 / 429 / network--> pending (backoff BACKOFF_SECONDS, retried)
pending  --date older than device today − 31--> (deleted)
sent     --date older than device today − 2--> (deleted)
any      --page load where owner ≠ currentOwnerId() (incl. signed out)--> (deleted)
any      --discardOwnerData(owner) (account deleted)--> (deleted)
put fails (quota, IndexedDB unavailable) --> in-memory record for this page only, or dropped
```

Nothing in this store feeds the connection banner, pending markers or any UI (FR-006).

## 4. Weekly feature figure (derived, never stored)

Computed by `Fretmonk.Metrics.signals/1` → `feature_use.weeks`, 12 entries, newest first:

| Field | Definition |
|---|---|
| `week_start` | Monday; the 12 Mondays from `date_trunc('week', today)` back (same series as `consistency`) |
| `active_accounts` | distinct `account_id` with a `session_completed` row in `usage_events` **or** any row in `feature_use_events` dated in `[week_start, week_start + 7)` (FR-010) |
| `features[]` | 9 entries in `features/0` order: `feature`, `accounts` (distinct `account_id` in `feature_use_events` for that feature and week), `share_percent` = `accounts × 100 / active_accounts` rounded half up to 1 decimal, `nil` when `active_accounts = 0` (FR-011) |

Invariants: 12 × 9 = 108 cells always present; `0 ≤ accounts ≤ active_accounts`;
`share_percent ∈ [0, 100]` or `nil` only when `active_accounts = 0`. The four existing signals are
computed exactly as before and never read `feature_use_events`.
