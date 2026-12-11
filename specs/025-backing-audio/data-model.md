# Data Model: Backing Audio by Link

**Feature**: `025-backing-audio` | **Date**: 2026-12-10 | Decisions in [research.md](./research.md)

## 1. Table `audio_items` (new) — R-01

One row per audio item of an exercise. Created by migration
`priv/repo/migrations/<timestamp>_create_audio_items.exs` (generated with
`mix ecto.gen.migration create_audio_items`).

| Column | Type | Null | Default | Rule |
|---|---|---|---|---|
| `id` | `uuid` (binary_id) | no | generated | primary key |
| `exercise_id` | `uuid` → `exercises.id` | no | — | `ON DELETE CASCADE`; owner comes from the exercise |
| `position` | `integer` | no | — | `CHECK (position BETWEEN 0 AND 19)`; deferrable `UNIQUE (exercise_id, position)` named `audio_items_exercise_position_index` |
| `url` | `text` | no | — | `CHECK (char_length(url) BETWEEN 9 AND 2048 AND url ~* '^https://[^/?#@[:space:]]+' AND url !~ '[[:space:]]')` named `audio_items_url_format` |
| `start_seconds` | `integer` | yes | `NULL` | `CHECK (start_seconds IS NULL OR start_seconds BETWEEN 0 AND 43200)` named `audio_items_start_range` |
| `end_seconds` | `integer` | yes | `NULL` | `CHECK (end_seconds IS NULL OR (end_seconds > COALESCE(start_seconds, 0) AND end_seconds <= 43200))` named `audio_items_end_range` |
| `name` | `text` | yes | `NULL` | `CHECK (name IS NULL OR (char_length(name) BETWEEN 1 AND 100 AND name = btrim(name)))` named `audio_items_name_length` |
| `kind` | `text` | no | `'backing'` | `CHECK (kind IN ('backing', 'reference'))` named `audio_items_kind_valid` |
| `inserted_at`, `updated_at` | `timestamp(6)` UTC | no | — | |

Index: the unique constraint's index covers `exercise_id` lookups (list counts, payload, copy).

The database checks are the last line of defense; the full grammar (no userinfo, ASCII host,
`URI.new/1` validity) is enforced by `AudioLink` in the changeset (§ 2).

## 2. Schema `Fretmonk.Exercises.AudioItem` (new)

```text
schema "audio_items"
  belongs_to :exercise, Exercise
  field :position, :integer
  field :url, :string
  field :start_seconds, :integer
  field :end_seconds, :integer
  field :name, :string
  field :kind, Ecto.Enum, values: [:backing, :reference], default: :backing
  timestamps(type: :utc_datetime_usec)
```

`changeset(item, attrs, position)` — called by `cast_assoc` with the list index:

- casts `url, start_seconds, end_seconds, name, kind` (never `exercise_id`/`position`);
- trims `url`; trims `name` and turns `""` into `nil`;
- `url` required and `AudioLink.validate/1` ok → else `audio.error.link_required`,
  `audio.error.link_invalid` or `audio.error.link_too_long`;
- `start_seconds` 0..43200, `end_seconds` ≤ 43200 → `audio.error.time_too_long`;
- `end_seconds > (start_seconds || 0)` when present → `audio.error.end_after_start`;
- `name` ≤ 100 codepoints → `audio.error.name_too_long`;
- `kind` cast failure → `audio.error.kind_invalid`;
- `put_change(:position, position)` with 0..19 → `audio.error.limit`;
- `check_constraint` mapping for every named constraint in § 1.

## 3. `Exercise` changes

- `has_many :audio_items, AudioItem, preload_order: [asc: :position], on_replace: :delete`.
- virtual `field :audio_count, :integer`.
- `put_audio_items(changeset, attrs)`: absent `"audio_items"` leaves the stored list untouched;
  present → `cast_assoc(:audio_items, with: &AudioItem.changeset/3, sort_param: nil)` and
  `validate_length(:audio_items, max: 20, message: "audio.error.limit")`.
- `optimistic_lock(:lock_version)` (unchanged) bumps the version on every update, including an
  audio-only change, so another tab becomes stale.
- `Exercises.get_exercise/2` and `create_exercise/2` preload `[:clips, :audio_items]`;
  `list_exercises/2` and `list_library/2` select `audio_count` with a correlated subquery.

## 4. Add-form input `Fretmonk.Exercises.AudioInput` (new, schemaless, never stored)

| Field | Type | Rule | Error key |
|---|---|---|---|
| `url` | string | `AudioLink.validate/1` | `audio.error.link_required`, `audio.error.link_invalid`, `audio.error.link_too_long` |
| `start` | string | empty → `nil`; else `ClipTime.parse/1` | `audio.error.time_format`, `audio.error.time_too_long` |
| `end` | string | empty → `nil`; else `ClipTime.parse/1` | same |
| `name` | string | trimmed; empty → `nil`; ≤ 100 codepoints | `audio.error.name_too_long` |
| (order) | — | when start and end parse and end present: `end > (start or 0)` | `audio.error.end_after_start` on `end` |

`apply/1` returns `{:ok, %{url, start_seconds, end_seconds, name}}` or the changeset with every
field error at once. New items get `kind: :backing`.

## 5. `Fretmonk.Exercises.AudioLink` (new, pure)

| Function | Result |
|---|---|
| `validate(input)` | `{:ok, trimmed}` or `{:error, :required \| :invalid \| :too_long}` (rules in research R-02) |
| `domain(url)` | host lowercased, without port, one leading `www.` removed (`https://WWW.Site.com:8443/a.mp3` → `site.com`) |

## 6. Editor draft item (LiveView assign, not stored)

`%{key: "a-<uuid>", url, start_seconds | nil, end_seconds | nil, name | nil, kind: :backing | :reference}`

- Order = order added; new items appended; no reorder, no in-place edit.
- Toggle flips `kind` for the matching `key`; unknown keys are ignored.
- Rendered as hidden inputs `exercise[audio_items][i][key|url|start_seconds|end_seconds|name|kind]`.
- Baseline tuple for dirty check: `[url, start_seconds, end_seconds, name, kind]`.

State transitions of the list: `add` (≤ 20) · `toggle kind` · `remove` · `Save` (all or
nothing with the exercise) · `Reload` (draft replaced by stored) · `Overwrite` (stored replaced by
draft).

## 7. Practice payload item (per block, `audio` list) — R-06

```json
{"id": "uuid", "url": "https://…", "start_seconds": 30, "end_seconds": null,
 "name": null, "kind": "backing", "domain": "site.com"}
```

Ordered by `position`. `name: null` → the client shows `domain`. Blocks without audio carry `[]`.

## 8. Client player state (device only, never sent) — R-07

`AudioController` status: `cued` (selected, no `src`) → `loading` (play pressed) →
`playing` ⇄ `paused` → `finished` (interval end or file end; "Play again") · any of
`loading`/`playing` → `failed` (error event, rejected `play()`, offline, or 10 s without
`playing`). Selecting an item resets to `loading` (autoplay) or `cued` (first item on block
focus). Block change, leaving Practice or the summary → stop and release the source.

## 9. Relationships and ownership

`users 1—* exercises 1—* audio_items` (0..20). Every read and write goes through
`Exercises` functions scoped by `%Scope{}` or through `Plans.day_blocks/2` (only the scope's own
plan blocks) and `Plans.insert_copy/2` (only rows of the copied templates). `AudioItem` has no
context function addressed by its own id.
