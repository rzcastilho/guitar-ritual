# Data Model: Update and Withdraw a Publication (038)

One migration (`mix ecto.gen.migration add_publication_status`) changes the 037 `publications`
table and widens the ledger's action check. The snapshot document format (037 data-model § 2,
version 1) is unchanged.

## 1. `publications` (changed) — schema `Fretmonk.Publications.Publication`

New columns:

| Column | Type | Null | Rule |
|---|---|---|---|
| `status` | `text` | no | default `'published'`; `IN ('published','withdrawn_by_author','withdrawn_by_team')`; `Ecto.Enum` `[:published, :withdrawn_by_author, :withdrawn_by_team]`; never cast from input |
| `withdrawn_at` | `timestamptz(6)` | yes | NULL exactly while `status = 'published'`; set by every withdrawal |

Changed meaning of existing columns:

| Column | Rule after 038 |
|---|---|
| `published_at` | set on first publish **and reset on republish**; unchanged by update; drives gallery order |
| `updated_at` | set by every write, including update (FR-007 "updated at") |
| `source_plan_id` | still unique when not NULL, across all states → at most one publication per plan |
| `content`, `content_digest`, card columns | replaced by update and by republish; kept on withdrawal |

New check constraints:

- `publications_status_valid`: `status IN ('published','withdrawn_by_author','withdrawn_by_team')`.
- `publications_withdrawn_at_coherent`: `(status = 'published') = (withdrawn_at IS NULL)`.
- `publications_published_has_source`: `status <> 'published' OR source_plan_id IS NOT NULL`
  (FR-019: no public orphan; makes a plan delete that forgot to withdraw fail).

Indexes:

- `publications_list_order_index` recreated as partial: `(published_at DESC, title_key, id)
  WHERE status = 'published'`.
- Others unchanged (`publications_source_plan_id_index` unique, search GIN, topics GIN,
  `user_id`).

Changesets (all set `status`/timestamps programmatically; none casts `status`, `user_id`,
`source_plan_id`, `published_at`, `withdrawn_at`):

- `create_changeset/3` (037) — unchanged; `status` defaults to `published`.
- `update_changeset/2` — casts the same `@fields` as create, same validations, derived
  `title_key`/`search_text`; keeps `published_at`.
- `republish_changeset/3` — as `update_changeset/2` plus `status: :published`,
  `withdrawn_at: nil`, `published_at: now`.
- `withdraw_changeset/2` — `status: :withdrawn_by_author`, `withdrawn_at: now`.

## 2. Migration steps (up)

1. `ALTER TABLE publications ADD COLUMN status text NOT NULL DEFAULT 'published', ADD COLUMN
   withdrawn_at timestamptz(6)`.
2. Backfill (FR-019): `UPDATE publications SET status = 'withdrawn_by_author', withdrawn_at =
   now() WHERE source_plan_id IS NULL`.
3. Add the three checks above.
4. Drop and recreate `publications_list_order_index` as partial.
5. `plan_changes_action_valid` becomes `action IS NULL OR action IN ('create','duplicate',
   'rename','delete','activate','copy','publish','update_publication','withdraw_publication')`.

Down: delete rows with `status <> 'published'` (they would otherwise reappear publicly), restore
the 037 action check and index, drop the checks and the two columns.

## 3. `plan_changes` (existing ledger)

| Action | Result stored | Counts toward the publish limit |
|---|---|---|
| `publish` (first publish **and** republish) | `{"publication_id": "<uuid>"}` | yes (5 per rolling 24 h) |
| `update_publication` | `{"publication_id": "<uuid>", "unchanged": bool}` | no |
| `withdraw_publication` | `{"publication_id": "<uuid>", "already_withdrawn": bool}` | no |
| `delete` (plan) | unchanged (`plan_id`, `was_active`) | — |

## 4. State and transitions

```text
                 publish (new row, counts)                      update (same row, no count)
   (no row) ───────────────────────────────►  published  ◄────────────────────────────┐
                                                │  │  └───────────────────────────────┘
               withdraw (Plan screen) /         │  │
               plan deleted (same transaction)  │  │  006/004 only (not this feature)
                                                ▼  ▼
   withdrawn_by_author ◄────────────────── published      withdrawn_by_team
        │   ▲                                                   (no author action here)
        │   └── withdraw again: harmless, "already withdrawn", nothing written
        └── republish (same row, same id, counts, published_at = now) ──► published

   any state ── author account deleted ──► row erased (037, unchanged)
```

Account deletion must erase the user's publications explicitly (`Publications.erase_for_user!/1`)
before deleting the `users` row, in the same transaction. Relying on the FK cascades is unsafe:
`plans` → `publications.source_plan_id` is `ON DELETE SET NULL` and would null the source of a
still-`published` row before its own `user_id` cascade removes it, violating the non-deferrable
`publications_published_has_source`. `Accounts.delete_own_account/1` already does this;
`Accounts.delete_account/1` is aligned (tasks T047, T048).

Refusals (nothing written):

- update: `:not_found` (foreign/missing plan or no publication), `{:not_published, status}`,
  `{:invalid, changeset}`, `{:error, :no_blocks}`, `{:error, {:invalid_media, name}}`,
  `{:changed, preview}`, `:gone`, `:failed`.
- withdraw: `:not_found` (foreign/missing plan, no publication, or `withdrawn_by_team`),
  `:gone`, `:failed`.
- republish: the 037 publish refusals, plus `{:error, :withdrawn_by_team}`.

## 5. Read models

- **Plan publish state** (`Publications.publish_state/2`):
  `%{block_count: n, publication_id: id | nil, status: nil | :published |
  :withdrawn_by_author | :withdrawn_by_team, changed?: boolean}`; `changed?` is `false` unless
  `status == :published`.
- **List marks** (`Publications.marks/1`): `%{plan_id => %{status: status, changed?: boolean}}`
  for the user's plans that have a publication; plans without one are absent.
- **Unpublished changes**: `changed? = normalize(Snapshot.build(blocks, exercises_localized)) !=
  publication.content`, with `normalize = Jason.encode! |> Jason.decode!`; a build error counts as
  changed. Inputs exclude everything the snapshot excludes (notes, tempo log, sessions,
  recordings, plan name, active flag) and the form values (title, description, level, topics).
- **Gallery** (`Fretmonk.Gallery`): every publication read filters `status = :published`.

## 6. Validation rules reused from 037

Title (1–100, trimmed), description (1–2,000, trimmed), level (`Level.values/0`), topics (1–8,
distinct, `Topic.values/0` order), at least one block, media re-validated (YouTube id, `https`
audio). The publish limit: 5 committed `publish` ledger rows per rolling 24 h (`@publish_rate_max`,
`@publish_rate_window_s`).

## 7. Unaffected entities

- `plans` of other users copied from a publication (`origin = 'community'`, `source_key =
  publication id`, `source_title`, `source_author`): no FK to `publications`, never read or
  written by update/withdraw (FR-013, SC-005).
- `exercises` copied with those plans: same.
