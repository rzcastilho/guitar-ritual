# Data Model: Material Support in Templates (033)

**No migration.** Every column and table below already exists (features 004, 009, 021, 022,
025, 032). This feature only writes them for template rows and reads them in more places.

## 1. Template exercise (`exercises` row with `team_key`, `user_id IS NULL`)

| Field | Type | Written by this feature | Rule |
|---|---|---|---|
| `tuning` | enum `standard` \| `drop_d` \| `half_step_down` | yes | absent/`null` → `standard` |
| `tab_signature` | string `4/4` \| `3/4` \| `6/8` | yes | from `tablature.signature`; blank default `4/4` |
| `tab_measures` | integer 1–16 | yes | from `tablature.measures`; blank default `2` |
| `tab_notes` | jsonb array of `TabNote` (≤ 1 536) | yes | from `tablature.notes`, sorted by (position, string); blank `[]` |
| `fretboard` | jsonb object \| NULL | yes | `Fretboard.normalize/1` of the decoded value; absent/`null` → NULL |
| `lock_version` | integer | yes (existing) | +1 on every `updated` |
| other columns | — | unchanged | base fields and display texts as in 009 |

Relationships: has many `video_clips` (≤ 20, by `position` 0–19), has many `audio_items`
(≤ 20, by `position` 0–19), has many `exercise_template_texts` (unchanged).

## 2. Clip (`video_clips`)

| Field | Type | From API field | Rule (shared with own exercises: `VideoClip.changeset/3`) |
|---|---|---|---|
| `video_id` | string, 11 chars `[A-Za-z0-9_-]` | `url` | `YouTubeLink.video_id/1`; only the id is stored |
| `start_seconds` | integer \| NULL | `start_seconds` | JSON integer 0–43 200 |
| `end_seconds` | integer \| NULL | `end_seconds` | JSON integer ≤ 43 200, > start (missing start = 0) |
| `name` | string \| NULL | `name` | trimmed; blank → NULL; ≤ 100 code points |
| `loop` | boolean | `loop` | JSON boolean; absent/`null` → false |
| `position` | integer 0–19 | list index | never sent |

## 3. Audio item (`audio_items`)

Same as Clip for `start_seconds`, `end_seconds`, `name`, `loop`, `position`, plus:

| Field | Type | From API field | Rule (`AudioItem.changeset/3`, `AudioLink.validate/1`) |
|---|---|---|---|
| `url` | string | `url` | trimmed, complete `https` link, ≤ 2 048 chars |
| `kind` | enum `backing` \| `reference` | `kind` | absent/`null` → `backing` |

## 4. Validated template input (`Fretmonk.Templates.Input`, embedded, not persisted)

Gains five fields, filled by `Fretmonk.Templates.MaterialInput`:

```text
clips        :: [%{video_id, start_seconds, end_seconds, name, loop}]            # [] when none
audio_items  :: [%{url, start_seconds, end_seconds, name, kind, loop}]           # [] when none
tablature    :: %{signature, measures, notes :: [Tablature.note()]}               # Tablature.default() when none
fretboard    :: map() | nil                                                       # normalized
tuning       :: :standard | :drop_d | :half_step_down
```

`@item_fields` becomes
`key category default_duration_minutes default_start_bpm default_target_bpm texts clips audio_items tablature fretboard tuning`.

## 5. Comparable material (`Fretmonk.Templates.Material`, pure)

Built from a stored template (`from_exercise/1`, with `clips` and `audio_items` preloaded) and
from a validated item (`from_input/1`); equal values mean "no material change" (FR-005):

```text
%{
  tuning:    atom,
  tablature: {signature, measures, [{string, position, fret, muted, technique}] sorted},
  fretboard: normalized map | nil,
  clips:     [{video_id, start_seconds, end_seconds, name, loop}]            # position order
  audio:     [{url, start_seconds, end_seconds, name, kind, loop}]           # position order
}
```

## 6. Change record (`template_changes`)

Unchanged schema. A push whose only difference is material writes one `update` record; an
identical (after normalization) push writes none.

## 7. State transitions of a template's material on a push

```text
stored S, pushed P (validated, normalized)
  P invalid anywhere in the batch      → nothing written (whole batch)
  Material(S) == Material(P) and base+texts equal → unchanged (no write, no record)
  otherwise                            → update row, replace texts, replace clips+audio,
                                         lock_version+1, record "update"
new key                                → insert row, insert texts, insert clips+audio, record "load"
```

User exercises copied earlier hold their own rows (`video_clips`/`audio_items` with their own
`exercise_id`, their own tab/diagram columns) and are never touched (FR-008). Plan blocks that
reference the template row read its current material at practice time.

## 8. Validation summary (API codes)

| Field path | Code | When |
|---|---|---|
| `clips` / `audio_items` | `clips_invalid` / `audio_items_invalid` | not a list (and not `null`), or more than 20 entries |
| `clips.N` / `audio_items.N` | `item_invalid` | entry is not an object |
| `clips.N.<key>` / `audio_items.N.<key>` | `field_unknown` | key not in the entry's allowed set |
| `clips.N.url` / `audio_items.N.url` | `link_invalid` | missing, not a string, not recognized / not `https` / too long |
| `….start_seconds` / `….end_seconds` | `time_invalid` | not a JSON integer, or out of 0–43 200 |
| `….end_seconds` | `end_after_start` | end ≤ start (missing start = 0) |
| `….name` | `item_invalid` / `name_too_long` | not a string / over 100 characters after trim |
| `….loop` | `loop_invalid` | not a boolean |
| `audio_items.N.kind` | `kind_invalid` | not `backing` or `reference` |
| `tablature` | `tablature_invalid` | not an object, or any rule of `Tablature.decode/1` fails |
| `fretboard` | `fretboard_invalid` | not an object, or `Fretboard.decode/1` fails |
| `tuning` | `tuning_invalid` | not one of the three values |
