# Data Model: Delete my account

**Feature**: `036-delete-account` | **Date**: 2026-12-12 | **Plan**: [plan.md](plan.md)

There is **no migration and no new table**. The feature removes existing rows through the FK
graph that is already in the schema. This document records what is erased, what is kept,
and the invariants the tests pin.

## 1. Erasure set (one transaction, FR-007)

The root is `users` (`id = scope.user.id`, taken from the session and never from input,
FR-013). `DELETE FROM users WHERE id = $1` removes these rows:

| Table | Path from `users` | On delete | Spec item |
|---|---|---|---|
| `users` | root | deleted | account record: name, email, photo, `provider_uid`, locale, theme, animation, `welcomed_at` |
| `user_sessions` | `user_id` | cascade | every sign-in session (FR-008) |
| `exercises` (owned, `user_id = id`) | `user_id` | cascade | exercises |
| `video_clips` | `exercise_id` → exercises | cascade | clips |
| `audio_items` | `exercise_id` → exercises | cascade | audio items |
| tablature / fretboard (incl. region, marks) | columns of `exercises` | removed with the row | tablature, fretboard |
| `plans` | `user_id` | cascade | plans (own and gallery copies) |
| `plan_blocks` | `plan_id` → plans; `exercise_id` → exercises | cascade | blocks |
| `plan_changes` | `user_id` | cascade | plan change records |
| `practice_tempo_entries` | `user_id` | cascade | tempo log entries |
| `practice_sessions` | `user_id` | cascade | practice sessions |
| `practice_day_states` | `user_id` | cascade | day states |
| user-owned gallery publications | none exist yet (wave 006) | n/a | FR-011; see § 4 |

Order is irrelevant. PostgreSQL resolves the cascade graph within the single statement. The
statement runs inside `Repo.transaction` with a `SELECT … FOR UPDATE` on the user row first,
and a test fault point after the delete (research R-03). Any error rolls the whole set back
(FR-012).

## 2. Kept, but no longer traceable

| Table | What happens | Why |
|---|---|---|
| `usage_events` | Trigger `usage_events_anonymize` (`BEFORE DELETE ON users`) sets `account_id` to one new `gen_random_uuid()` for all the user's events, in the same transaction | FR-007: not personal data (id, type, date only), and not traceable to the deleted account or any later one |
| Oban `metrics` jobs already queued for the account | `RecordEvent` finds no user row (`FOR KEY SHARE`) and writes nothing | stricter than FR-007's allowance |
| Team content (`exercises` with `user_id IS NULL`, `exercise_template_texts`, `gallery_plans*`, `template_changes`, `gallery_plan_changes`) | untouched | FR-010 |
| Other users' rows | untouched | FR-010; see § 3 |

Nothing in the database identifies the person after commit. The email, name, photo and
`provider_uid` exist only in the deleted `users` row. Application logs record only the
event `account_deleted` with the (now dead) `user_id`, and never the email or name.

## 3. Invariants (pinned by tests)

- **I-1 Ownership scope.** The deleted id comes only from `conn.assigns.current_scope.user.id`.
  Any `user_id`/`id` parameter in the request is ignored (FR-013).
- **I-2 No cross-user nilify.** The `on_delete: :nilify_all` FKs never point from another
  user's row to the deleted user's rows:
  - `practice_tempo_entries.exercise_id` points only at the same user's exercises.
  - `practice_sessions.plan_id` and `practice_day_states.plan_id` point only at the same user's
    plans.
  - `exercises.template_id` points only at Team templates (`user_id IS NULL`).

  The test captures another user's full row set before deletion and asserts equality after it
  (FR-010, SC-003).
- **I-3 Copies are independent.** A copy of a gallery plan is a separate set of `plans`,
  `plan_blocks` and `exercises` rows owned by the copier. Its origin is held as text
  (`source_key`, `source_title`, `source_author`), not as a FK to the author, so deleting
  any other account cannot change it.
- **I-4 Idempotence.** A second deletion for the same scope finds no user row and returns
  `{:error, :not_found}` with zero writes (FR-016).
- **I-5 Late facts.** After commit, no practice table can gain a row for the deleted id
  (FK to `users`). `Practice.record_fact/2` with the stale scope writes nothing (FR-017).
- **I-6 Fresh identity.** Signing in again with the same `provider_uid` inserts a new `users`
  row with a new `id`, default preferences, `welcomed_at = nil` and no owned rows (FR-009).

## 4. Gallery publications and wave 006

There is no user-owned publication row today (`gallery_plans.team_key NOT NULL`). When wave
006 adds them, it must:

1. Withdraw (delete) the author's publications inside `Accounts.delete_own_account/1`'s
   transaction, *before* the `users` delete.
2. Mind `gallery_plan_blocks.exercise_id … on_delete: :restrict`. A publication block that
   references the author's own exercise would otherwise make the delete fail.
3. Keep copies intact. Copies already store the author name as text at copy time (I-3).

## 5. Device-side data (client, not database)

| Store | Key | Action on success | Spec |
|---|---|---|---|
| IndexedDB `guitar-ritual` outbox records | `owner_id` | remove records of the deleted owner (`Outbox.discardOwner`) | FR-017 |
| IndexedDB `guitar-ritual` day states | `owner|date|weekday` | remove records of the deleted owner (`PracticeStore.removeOwner`) | FR-017 |
| `localStorage["fretmonk-owner"]` | value | remove if it equals the deleted owner | FR-009 (next account starts clean) |
| Recordings (MediaRecorder blobs in IndexedDB) | n/a | **never touched** | FR-004, Principle IV |
| Other owners' records | n/a | kept | shared device |

## 6. Screen state (client)

`idle → armed` when the word matches, and `armed → idle` when it no longer does.
`armed → busy` on submit. From `busy`:

- `200` → navigate to `/sign-in`;
- `401` → navigate to `/sign-in` with no notice;
- `422` → `idle`, with the field marked invalid;
- `503`/network error → `failed`.

`failed → busy` on "Try again" (only while the word still matches). Any state goes to
`offline` when the connection drops, and returns to its previous state when it comes back
(`busy` becomes `failed`). See [contracts/ui-delete-screen.md](contracts/ui-delete-screen.md)
§ 3.
