# Data Model: Ready-made Plans Gallery

**Feature**: `011-ready-made-plans-gallery` | Decisions: [research.md](./research.md) R-01 – R-10

One migration, `create_gallery_plans` (generated with `mix ecto.gen.migration create_gallery_plans`),
creates the four tables below. No existing table is altered. All ids are `binary_id` (UUID), all
timestamps `utc_datetime_usec`, as in 001–010.

## 1. `gallery_plans` — ready-made plan (schema `GuitarRitual.Gallery.ReadyPlan`)

| Column | Type | Rules |
|---|---|---|
| `id` | uuid PK | |
| `team_key` | text, not null | unique index `gallery_plans_team_key_index`; check `team_key ~ '^[a-z0-9][a-z0-9-]{0,63}$'`; immutable |
| `level` | text, not null | check `level IN ('beginner','intermediate','advanced')` |
| `topics` | text[], not null | check `cardinality(topics) >= 1 AND topics <@ ARRAY['technique','scales','chords','rhythm','improvisation','music-theory','ear-training','repertoire']`; stored distinct, in fixed-list order |
| `listed` | boolean, not null, default false | true only while a `pt` text exists (R-02) |
| `title` | text, not null | display copy: the `pt` title when listed, else the first stored language's title (never shown) |
| `title_key` | text, not null | `NameKey.normalize(title)`; tie-break of the order |
| `description` | text, not null, default `''` | display copy of the `pt` description |
| `search_text` | text, not null | `NameKey.normalize(title <> " " <> description)` of the display copy |
| `search_document` | tsvector, generated stored | `to_tsvector('simple', search_text)` |
| `study_days` | smallint, not null | check `BETWEEN 1 AND 7`; days with ≥ 1 block (FR-004) |
| `weekly_minutes` | integer, not null | check `BETWEEN 5 AND 25200`; sum of block durations (FR-004) |
| `content_digest` | bytea, not null | SHA-256 of the canonical content (R-06) |
| `published_at` | timestamptz, not null | first successful load; never changed |
| `inserted_at` / `updated_at` | timestamptz, not null | `updated_at` set on each update |

Indexes: `gallery_plans_listed_order_index` btree `(published_at DESC, title_key, id) WHERE listed`;
`gallery_plans_search_index` GIN `(search_document)`; `gallery_plans_topics_index` GIN `(topics)`.

Author is not stored: it is always "the team" (catalog label `gallery.author.team`).

## 2. `gallery_plan_texts` — per-language text (schema `GuitarRitual.Gallery.ReadyPlanText`)

| Column | Type | Rules |
|---|---|---|
| `id` | uuid PK | |
| `gallery_plan_id` | uuid FK → `gallery_plans`, `ON DELETE CASCADE`, not null | |
| `language` | varchar(5), not null | check `language IN ('pt','en')`; unique `(gallery_plan_id, language)` |
| `title` | text, not null | check `char_length(title) BETWEEN 1 AND 100`; trimmed at input |
| `description` | text, not null, default `''` | check `char_length(description) <= 10000`; stored as written |
| `inserted_at` / `updated_at` | timestamptz | |

Full replacement on update: languages not sent are deleted (FR-018).

## 3. `gallery_plan_blocks` — the week (schema `GuitarRitual.Gallery.ReadyBlock`)

| Column | Type | Rules |
|---|---|---|
| `id` | uuid PK | regenerated on every update (blocks are replaced in full) |
| `gallery_plan_id` | uuid FK → `gallery_plans`, `ON DELETE CASCADE`, not null | |
| `exercise_id` | uuid FK → `exercises`, `ON DELETE RESTRICT`, not null | always a template row (`user_id IS NULL`), enforced by the context at write time |
| `day` | smallint, not null | check `day BETWEEN 1 AND 7` (Monday = 1, `Plans.Day`) |
| `position` | smallint, not null | check `position BETWEEN 1 AND 30`; unique `(gallery_plan_id, day, position)` |
| `duration_minutes` | smallint, not null | check `BETWEEN 5 AND 120 AND duration_minutes % 5 = 0` |
| `start_bpm` | smallint, not null | check `BETWEEN 40 AND 240` |
| `target_bpm` | smallint, not null | check `BETWEEN 40 AND 240` |
| `tools` | text[], not null, default `'{}'` | check `tools <@ ARRAY['metronome']::text[]` |
| `inserted_at` / `updated_at` | timestamptz | |

No `notes` column (FR-016). Index: `(gallery_plan_id, day, position)` (the unique index) and
`(exercise_id)` for the restrict check. At most 30 blocks per day follows from the unique position
range 1–30.

Read join for display: `gallery_plan_blocks ⋈ exercises` (name, category, instructions,
default duration/tempos of the template, as currently stored — R-05).

## 4. `gallery_plan_changes` — permanent record (schema `GuitarRitual.Gallery.PlanChange`)

| Column | Type | Rules |
|---|---|---|
| `id` | uuid PK | |
| `team_identity_id` | uuid FK → `team_identities`, `ON DELETE RESTRICT`, not null | |
| `identity_label` | text, not null | copied at write time |
| `action` | varchar(10), not null | check `action IN ('load','update')` |
| `plan_key` | text, not null | |
| `inserted_at` | timestamptz, not null | UTC time of the change |

Index `(plan_key, inserted_at DESC)`. Append-only: trigger `gallery_plan_changes_append_only`
(`BEFORE UPDATE OR DELETE … EXECUTE FUNCTION gallery_plan_changes_refuse_change()`), which raises.
No user data, no plan text.

## 5. Lifecycle / state transitions (per plan key)

```text
(absent) ──load (valid, pt present)──▶ listed      [record: load; published_at = now]
(absent) ──load (valid, en only)─────▶ unlisted    [record: load; published_at = now]
listed/unlisted ──same digest─────────▶ unchanged   [no write, no record]
listed/unlisted ──different, pt present▶ listed     [record: update; full replace; updated_at = now]
listed/unlisted ──different, en only──▶ unlisted    [record: update; full replace]
any ──invalid request────────────────▶ unchanged   [no write, no record; 422]
```

There is no delete or withdraw transition in this wave. The test-only reset route deletes rows
directly (never compiled into production).

Effects outside the gallery tables: **none**. No transition writes `plans`, `plan_blocks`,
`plan_changes`, `exercises` (other than the templates of the same request, through `Templates`),
practice tables or users (FR-019).

## 6. Team input validation (`GuitarRitual.Gallery.PlanInput`)

Request item (string keys from JSON; atom keys accepted for in-process callers):

```json
{
  "key": "pentatonic-starter",
  "level": "beginner",
  "topics": ["scales", "improvisation"],
  "texts": {
    "pt": {"title": "Pentatônica para iniciantes", "description": "…"},
    "en": {"title": "Pentatonic for beginners", "description": "…"}
  },
  "blocks": [
    {"template": "chromatic-1-2-3-4", "day": 1, "position": 1,
     "duration_minutes": 5, "start_bpm": 60, "target_bpm": 80, "tools": ["metronome"]}
  ]
}
```

| Field (error `field`) | Rule | Error `code` |
|---|---|---|
| `plans` | non-empty list, ≤ 100 items | `plans_required`, `batch_too_large` |
| `key` | format `^[a-z0-9][a-z0-9-]{0,63}$`; unique within the request | `key_invalid`, `key_duplicate` |
| any other item field | not allowed | `field_unknown` |
| `level` | `beginner` \| `intermediate` \| `advanced` | `level_invalid` |
| `topics` | non-empty list of fixed-list values | `topics_required`, `topic_invalid` (`topics[i]`) |
| `topics[i]` | no repeats | `topic_duplicate` |
| `texts` | object with ≥ 1 entry | `texts_required` |
| `texts.<lang>` | `pt` or `en` only | `language_unsupported` |
| `texts.<lang>.title` | string, trimmed, 1–100 code points | `title_required`, `title_too_long` |
| `texts.<lang>.description` | absent, or string ≤ 10,000 code points | `description_invalid`, `description_too_long` |
| `blocks` | non-empty list | `blocks_required` |
| `blocks[i]` unknown field | not allowed | `field_unknown` |
| `blocks[i].template` | key of a template visible after the request's templates are applied (has `pt` name) | `template_unknown` |
| `blocks[i].day` | integer 1–7 | `day_invalid` |
| `blocks[i].position` | integer 1–30, unique within its day | `position_invalid`, `position_duplicate` |
| `blocks[i].duration_minutes` | integer in {5, 10, …, 120} | `duration_invalid` |
| `blocks[i].start_bpm` / `.target_bpm` | integer 40–240, each independently | `tempo_invalid` |
| `blocks[i].tools` | absent or list ⊆ `["metronome"]`, no repeats | `tool_invalid` |
| `blocks` per day | ≤ 30 blocks on any one day | `day_full` (`blocks`, message names the day) |

Every problem of every item is reported (not only the first). Messages are English and
team-facing; they never contain submitted titles or descriptions. The examples refused by the
spec map to: duration 7 → `duration_invalid`; tempo 241 → `tempo_invalid`; tool "tuner" →
`tool_invalid`; 31 blocks on Monday → `day_full` (and `position_invalid` for the 31st position);
empty week → `blocks_required`; duplicate position → `position_duplicate`.

## 7. Read models (returned by `Gallery`, never Ecto structs with texts to templates)

- **Card** (`Gallery.list_plans/2`): `%{id, key, title, description, level, topics, study_days,
  weekly_minutes, published_at}`.
- **Plan view** (`Gallery.get_plan/2`): card fields + `blocks: [%{day, position, duration_minutes,
  start_bpm, target_bpm, tools, template: %{key, name, category}}]` ordered by `(day, position)`.
- **Exercise view** (`Gallery.get_plan_exercise/3`): `%{plan: %{key, title}, template: %{key,
  name, category, default_duration_minutes, default_start_bpm, default_target_bpm,
  instructions}}`.

## 8. Fixed vocabularies

- `GuitarRitual.Gallery.Level`: `beginner`, `intermediate`, `advanced` → catalog
  `gallery.level.<value>`.
- `GuitarRitual.Gallery.Topic`: `technique`, `scales`, `chords`, `rhythm`, `improvisation`,
  `music-theory`, `ear-training`, `repertoire` → catalog `gallery.topic.<value with _>`
  (e.g. `gallery.topic.music_theory`). Adding a topic later is one list entry, one check-constraint
  change and one catalog key; filtering code is unchanged.
