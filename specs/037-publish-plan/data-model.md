# Data Model: Publish a Plan to the Gallery (037)

One migration (`mix ecto.gen.migration create_publications`) adds one table and widens three
existing constraints. No data backfill: every existing row already satisfies the new checks.

## 1. `publications` (new) — schema `Fretmonk.Publications.Publication`

| Column | Type | Null | Rule |
|---|---|---|---|
| `id` | `uuid` PK | no | generated |
| `user_id` | `uuid` → `users(id)` `ON DELETE CASCADE` | no | the author; set from `Scope`, never cast |
| `source_plan_id` | `uuid` → `plans(id)` `ON DELETE SET NULL` | yes | the published plan; never cast |
| `title` | `text` | no | trimmed; `char_length BETWEEN 1 AND 100` |
| `title_key` | `text` | no | `NameKey.normalize(title)`; tie-break in ordering |
| `description` | `text` | no | trimmed; `char_length BETWEEN 1 AND 2000` |
| `level` | `text` | no | `IN ('beginner','intermediate','advanced')` |
| `topics` | `text[]` | no | `cardinality BETWEEN 1 AND 8 AND topics <@ ARRAY[<the 8 topics>]`; distinct and in `Topic.values/0` order (enforced by the form) |
| `search_text` | `text` | no | `NameKey.normalize(title <> " " <> description)` |
| `search_document` | `tsvector` generated `to_tsvector('simple', search_text)` stored | — | GIN index |
| `study_days` | `smallint` | no | `BETWEEN 1 AND 7`; days with ≥ 1 block |
| `weekly_minutes` | `integer` | no | `BETWEEN 5 AND 25200`; sum of block minutes |
| `content` | `jsonb` | no | the snapshot document, § 2 |
| `content_digest` | `bytea` | no | SHA-256 of the canonical snapshot + form values (research R-03) |
| `published_at` | `timestamptz(6)` | no | commit time |
| `inserted_at`, `updated_at` | `timestamptz(6)` | no | |

Indexes:

- `publications_source_plan_id_index` UNIQUE on `(source_plan_id) WHERE source_plan_id IS NOT NULL`
  — at most one live publication per plan (FR-014).
- `publications_list_order_index` on `(published_at DESC, title_key, id)`.
- `publications_search_index` GIN on `search_document`.
- `publications_topics_index` GIN on `topics`.
- `publications_user_id_index` on `(user_id)` (account deletion, "Yours").

Changesets: one `create_changeset/3` (`user_id`, `source_plan_id` and `published_at` set on the
struct; the derived attributes from `Publications` cast and validated with the same rules and
`check_constraint`/`unique_constraint` mapped to messages). There is no update changeset in this
feature (updating is 006/002).

## 2. Snapshot document (`publications.content`, version 1)

```text
{
  "v": 1,
  "blocks": [            # ordered by (day, position); positions dense per day from 0
    { "day": 1..7, "position": 0.., "duration_minutes": 5..120, "start_bpm": 40..240,
      "target_bpm": 40..240, "tools": ["metronome"]?, "exercise": "<ref>" }
  ],
  "exercises": [         # each distinct exercise once, in first-use order; ref = "1", "2", …
    { "ref": "1", "name": "…", "category": "<Category>",
      "default_duration_minutes": …, "default_start_bpm": …, "default_target_bpm": …,
      "instructions": "…", "tuning": "standard|drop_d|half_step_down",
      "tab_signature": "4/4", "tab_measures": n, "tab_notes": [<TabNote>…],
      "fretboard": <Fretboard map> | null,
      "clips": [ { "video_id": "…", "start_seconds": …, "end_seconds": …, "name": "…", "loop": bool } ],
      "audio": [ { "url": "https://…", "start_seconds": …, "end_seconds": …, "name": "…",
                   "kind": "…", "loop": bool } ] }
  ]
}
```

Never present, by construction (allow-list select, research R-04): block `notes`, block and
exercise ids, `user_id`, tempo log entries, sessions, day states, recordings, `email`,
`template_id`, `team_key`, `source_*`, `lock_version`.

Validation when building (`Fretmonk.Publications.Snapshot`):

- At least one block, else `{:error, :no_blocks}` (FR-002).
- Every clip `video_id` re-validated as a YouTube video, every audio `url` as `https`; the first
  failure is `{:error, {:invalid_media, exercise_name}}` (FR-012).
- Team templates are rendered in the author's content language (as they see them); the author's
  own customized copies are their own rows.

Derived values: `study_days = |distinct day|`, `weekly_minutes = Σ duration_minutes` — the same
definitions as `Gallery.plan_attrs/1` and `Plans.totals/1`.

## 3. `plans` (existing) — widened origin

- `origin` (`Ecto.Enum`): values `[:own, :gallery, :community]`.
- `plans_origin_valid`: `origin IN ('own','gallery','community')`.
- `plans_source_consistent` becomes:
  - `own` ⇒ all `source_*` NULL;
  - `gallery` ⇒ `source_key`, `source_title` NOT NULL and `source_author = 'team'` (unchanged);
  - `community` ⇒ `source_key` (publication id as text), `source_title` NOT NULL and
    `char_length(source_author) BETWEEN 1 AND 200` (author's display name at copy time).
- `Plan.copy_changeset/3` takes the origin kind; no `source_*` field is ever cast from input.
- `source_key` of a community copy has no FK: the copy survives deletion of the publication or of
  the author's account (FR-016, EC-8.7).

## 4. `exercises` (existing) — widened origin

`exercises_source_consistent` becomes: all `source_*` NULL, or (`user_id IS NOT NULL` and
`source_key`, `source_title` NOT NULL and `char_length(source_author) BETWEEN 1 AND 200`).
Exercises copied from a publication have `template_id = NULL`.

## 5. `plan_changes` (existing ledger)

`plan_changes_action_valid` adds `'publish'`. A `publish` row's `result` is
`{"publication_id": "<uuid>"}`. Rows are pruned after seven days (`PruneChanges`), which exceeds
the 24-hour publication window.

## 6. In-memory form — `Fretmonk.Publications.PublishForm` (embedded schema, not persisted)

| Field | Type | Rule | Message key |
|---|---|---|---|
| `title` | string | trim; required; ≤ 100 code points | `publish.error.title_required`, `publish.error.title_too_long` |
| `description` | string | trim; required; ≤ 2,000 code points | `publish.error.description_required`, `publish.error.description_too_long` |
| `level` | string | `Level.cast/1` | `publish.error.level_invalid` |
| `topics` | `{:array, :string}` | each `Topic.cast/1`; deduplicated; 1–8; reordered to `Topic.values/0` | `publish.error.topics_required`, `publish.error.topics_invalid` |

The form's title is prefilled with the plan name.

## 7. State and transitions

```text
Plan (no live publication)
  ── publish(request_id, form, digest) ──►  Publication (live)  +  Plan shows "Published"
        refusals (nothing written): :no_blocks | {:invalid, errors} | {:invalid_media, name}
                                    | {:changed, preview} | {:rate_limited, wait}
                                    | {:already_published, id} | :not_found
Publication (live)
  ── source plan deleted ──►  Publication (live, source_plan_id = NULL)
  ── author account deleted ──►  (row erased in the same transaction)
```

Withdraw and update transitions belong to 006/002.

## 8. Read models

- **Gallery card** (`Gallery.card`) gains `kind: :team | :community`, `id` (publication) or `key`
  (team), `author_name` (community: current display name; team: `nil`, rendered as the team label),
  `own?` (community and `user_id == scope.user.id`). No email field exists in any read model.
- **Publication detail**: the map shape of `Gallery.get_plan/2` (`title`, `description`, `level`,
  `topics`, `study_days`, `weekly_minutes`, `blocks`, `exercises`, `totals`) built from the
  document, plus `kind: :community`, `id`, `author_name`, `own?`.
