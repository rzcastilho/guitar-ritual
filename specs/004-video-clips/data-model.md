# Data Model: Video Clips in the Exercise (004-video-clips)

Extends the 003 model (`specs/003-exercise-library/data-model.md`). Decisions: [research.md](./research.md).

## 1. `video_clips` — schema `GuitarRitual.Exercises.VideoClip` (new table)

| Column | Type | Null | Default | Rule (changeset message key, `errors` domain) |
|---|---|---|---|---|
| `id` | `uuid` (binary_id) | no | generated | — |
| `exercise_id` | `uuid` FK → `exercises.id` `ON DELETE CASCADE` | no | — | set by `cast_assoc`, never cast from params |
| `position` | `integer` | no | — | 0-based index in the list, set from the `cast_assoc` index, never cast (R-03) |
| `video_id` | `text` | no | — | `^[A-Za-z0-9_-]{11}$` (`clip.error.link_not_recognized`) |
| `start_seconds` | `integer` | no | `0` | 0 ≤ s ≤ 43 200 (`clip.error.time_too_long`) |
| `end_seconds` | `integer` | no | — | `start_seconds < end_seconds ≤ 43 200` (`clip.error.end_after_start` / `clip.error.time_too_long`) |
| `name` | `text` | no | — | trimmed, 1–100 codepoints (`clip.error.name_too_long`); always present (default name filled at add time) |
| `loop` | `boolean` | no | `false` | — |
| `inserted_at`, `updated_at` | `timestamptz` (usec) | no | — | — |

Not stored (FR-011, FR-012): the typed link, thumbnail, title, availability.

### Constraints and indexes (migration `create_video_clips`)

| Name | Definition |
|---|---|
| `video_clips_exercise_position_index` | `UNIQUE (exercise_id, position) DEFERRABLE INITIALLY DEFERRED` — order, and lookup by exercise |
| `video_clips_position_range` | `CHECK (position BETWEEN 0 AND 19)` — with the unique index: ≤ 20 clips per exercise (FR-020) |
| `video_clips_video_id_format` | `CHECK (video_id ~ '^[A-Za-z0-9_-]{11}$')` |
| `video_clips_start_range` | `CHECK (start_seconds BETWEEN 0 AND 43200)` |
| `video_clips_end_range` | `CHECK (end_seconds > start_seconds AND end_seconds <= 43200)` |
| `video_clips_name_length` | `CHECK (char_length(name) BETWEEN 1 AND 100 AND name = btrim(name))` |

Each `CHECK` is mapped with `check_constraint/3` in the changeset to the same message key
(003 convention). Exceeding the position range maps to `clip.error.limit`.

### Changeset: `VideoClip.changeset(clip, attrs, position)`

Called by `cast_assoc(:clips, with: &VideoClip.changeset/3)`. Casts `video_id`,
`start_seconds`, `end_seconds`, `name`, `loop`; trims `name`; `put_change(:position, position)`;
validates required fields, the formats and ranges above, and adds the check-constraint mappings.
It trusts nothing from the client: values come from hidden inputs and are re-validated on every
save even though `ClipInput` already validated them at add time.

## 2. `exercises` (changed)

- `has_many :clips, VideoClip, preload_order: [asc: :position], on_replace: :delete`.
- `field :clip_count, :integer, virtual: true` — filled by `list_exercises/2` only.
- `Exercise.changeset/2`: when attrs contain `clips`, `cast_assoc(:clips, with:
  &VideoClip.changeset/3)` then `validate_length(:clips, max: 20, message: "clip.error.limit")`.
  When attrs lack `clips`, the stored list is untouched.
- `lock_version` semantics unchanged: every save increments it (optimistic lock), so clip-only
  changes participate in the other-tab check.

## 3. Add-clip input — `GuitarRitual.Exercises.ClipInput` (schemaless, not persisted)

| Field | Input | Result | Errors (all reported at once) |
|---|---|---|---|
| `url` | string | `video_id` via `YouTubeLink.video_id/1` | empty → `clip.error.link_required`; else unrecognized → `clip.error.link_not_recognized` |
| `start` | string | seconds; empty → 0 | bad grammar → `clip.error.time_format`; > 720:00 → `clip.error.time_too_long` |
| `end` | string | seconds | empty → `clip.error.end_required`; grammar/too long as above |
| `name` | string | trimmed; `""` → `nil` (default name later) | > 100 codepoints → `clip.error.name_too_long` |
| (cross) | — | — | both times valid and `end <= start` → `clip.error.end_after_start` on `end` |

### Validation examples

| Input | Outcome |
|---|---|
| url `https://youtu.be/dQw4w9WgXcQ?t=90`, start `2:15`, end `3:00` | ok, `video_id = dQw4w9WgXcQ`, 135–180 |
| url `youtube.com/watch?feature=share&v=dQw4w9WgXcQ#t=5` | ok |
| url `https://music.youtube.com/watch?v=dQw4w9WgXcQ`, `m.`, `www.youtube-nocookie.com/embed/…`, `/shorts/…`, `/live/…`, `HTTP://WWW.YOUTUBE.COM/watch?v=…` | ok, same id |
| url `dQw4w9WgXcQ` / `https://youtube.com.evil.example/watch?v=dQw4w9WgXcQ` / `https://youtube.com@evil.example/watch?v=dQw4w9WgXcQ` / `https://www.youtube.com/@channel` / `https://www.youtube.com/playlist?list=PL…` / `https://www.youtube.com/watch?v=short` | `clip.error.link_not_recognized` |
| url `   ` | `clip.error.link_required` |
| start `` end `1:00` | ok, 0–60 |
| start `2:7x` / `2:5` / `2:60` / `:30` / `90` / `1:02:03` / `1:30.5` / `-1:00` | `clip.error.time_format` on start |
| end `` | `clip.error.end_required` |
| end `720:00` / `720:01` | ok / `clip.error.time_too_long` |
| start `1:30` end `1:00`; start = end | `clip.error.end_after_start` on end |
| bad url + start `2:7x` + end `` | three messages at once |
| name 101 codepoints after trim / name `"   "` | `clip.error.name_too_long` / default name |

### Default name — `Exercises.next_default_clip_name(names, namer)`

Smallest `n ≥ 1` such that `namer.(n)` (catalog `clip.default_name`, current locale) is not
exactly in `names` (names of clips currently in the draft list).

| Current names | Result (EN) |
|---|---|
| `[]` | `Clip 1` |
| `["Clip 1", "Clip 2"]` minus `Clip 1` | `Clip 1` |
| `["Clip 1"]` (typed) | `Clip 2` |
| `["Riff", "Clip 1"]` | `Clip 2` |

## 4. Editor draft (LiveView assigns, not persisted)

| Assign | Content |
|---|---|
| `@clips` | ordered list of `%{key, video_id, start_seconds, end_seconds, name, loop, status, title}`; `key` = `"c-" <> UUID` (DOM ids, async matching, recovery) |
| `status` | `:pending` → `:available` \| `:unavailable` \| `:unknown` (pending and unknown render the same) |
| `@clip_form` | `to_form(ClipInput changeset, as: :clip, id: "clip-#{n}")` |
| `@clip_attempted?` | show clip errors only after an add attempt |
| `@clip_announcement` | `nil` \| `{:added}` \| `{:removed, name}` for `#clip-status` |

### Clip display state transitions

```text
added / editor opened / recovered ─► pending ─(200 + title)──────────► available
                                        ├──(400/401/403/404)──────────► unavailable
                                        └──(timeout 3 s, error, 5xx)──► unknown
any state ─(Remove)─► gone from draft     (never removed automatically)
```

Draft vs stored: Save persists `@clips` (via the form's hidden inputs) all-or-nothing; leaving
without saving discards it; Reload replaces it with the stored list; Overwrite stores it over a
newer version.

## 5. Relationships

```text
users 1 ──< exercises 1 ──< video_clips (0..20, ordered by position)
```

Deleting a user cascades to exercises (003) and from there to clips.
