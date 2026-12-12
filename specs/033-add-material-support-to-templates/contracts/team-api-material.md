# Contract: template material in the team API (033)

Delta to `specs/009-template-exercises/contracts/team-api.md` (`PUT /team/templates`) and
`specs/011-ready-made-plans-gallery/contracts/team-api.md` (`PUT /team/content`, section
`templates`). Authentication, batch limits (200 templates, 100 plans), all-or-nothing and the
`200` result shape are unchanged.

## 1. Template item: new optional fields

```json
{
  "key": "major-scale-caged-shapes",
  "category": "theory",
  "default_duration_minutes": 15,
  "default_start_bpm": 50,
  "default_target_bpm": 90,
  "texts": { "pt": { "name": "Escala maior em 5 formas", "instructions": "…" } },

  "tuning": "standard",
  "clips": [
    { "url": "https://youtu.be/dQw4w9WgXcQ", "start_seconds": 30, "end_seconds": 95,
      "name": "Shape E", "loop": true }
  ],
  "audio_items": [
    { "url": "https://example.com/backing-a-major-90.mp3", "start_seconds": 0,
      "end_seconds": 120, "name": "Backing in A", "kind": "backing", "loop": false }
  ],
  "tablature": {
    "signature": "4/4",
    "measures": 1,
    "notes": [[6, 1, 5, null], [6, 3, 7, "h"], [5, 5, 4, null], [5, 7, "x", null]]
  },
  "fretboard": {
    "mode": "scale", "root": 9, "scale": "major", "chord": null, "chord_root": null,
    "extras": [], "highlights": [0], "strings": 6, "label": "interval", "mirrored": false,
    "region": { "kind": "caged", "from": 0, "to": 17, "shape": "E", "position": 1 }
  }
}
```

The `fretboard` object accepts exactly the keys and values an own exercise's diagram accepts
(`Fretboard.decode/1`; `region`, `marks` and `name` may be omitted and take their defaults).
The example values above are illustrative; the implementation test uses a value produced by the
fretboard editor.

| Field | Shape | Absent / `null` / `[]` |
|---|---|---|
| `tuning` | `"standard"` \| `"drop_d"` \| `"half_step_down"` | stores `standard` |
| `clips` | list ≤ 20 of clip objects | no clips (stored ones removed) |
| `audio_items` | list ≤ 20 of audio objects | no audio items (stored ones removed) |
| `tablature` | object with exactly `signature`, `measures`, `notes` | blank tablature (no notes) |
| `fretboard` | diagram object | no diagram |

Clip keys: `url` (required), `start_seconds`, `end_seconds`, `name`, `loop`.
Audio keys: `url` (required), `start_seconds`, `end_seconds`, `name`, `kind`, `loop`.
Times are JSON integers (whole seconds). A note is `[string 1–6, position ≥ 1, fret 0–24 or
"x", technique "h"|"p"|"/"|"b"|"~" or null]`, one per (string, position) cell; a muted note
(`"x"`) has no technique.

## 2. `422` errors

Same body as today. Each material problem is one entry:

```json
{ "errors": [
  { "key": "major-scale-caged-shapes", "field": "clips", "code": "clips_invalid",
    "message": "send a list of at most 20 clips" },
  { "key": "major-scale-caged-shapes", "field": "clips.3.end_seconds", "code": "end_after_start",
    "message": "end must be after start" },
  { "key": "major-scale-caged-shapes", "field": "tablature", "code": "tablature_invalid",
    "message": "tablature is not valid" }
] }
```

In `PUT /team/content` every entry also carries `"section": "templates"`. Items whose `key` is
invalid carry `"key": null` and `"index"`, as today. Codes and paths: see
[data-model.md § 8](../data-model.md). Messages are fixed English texts:

| Code | Message |
|---|---|
| `clips_invalid` | send a list of at most 20 clips |
| `audio_items_invalid` | send a list of at most 20 audio items |
| `item_invalid` | must be an object (entry) / must be text (name) |
| `link_invalid` | not a recognized YouTube link (clip) / must be a complete https link of at most 2,048 characters (audio) |
| `time_invalid` | must be a whole number of seconds 0–43,200 |
| `end_after_start` | end must be after start |
| `name_too_long` | name exceeds 100 characters |
| `kind_invalid` | must be backing or reference |
| `loop_invalid` | must be true or false |
| `tablature_invalid` | tablature is not valid |
| `fretboard_invalid` | fretboard diagram is not valid |
| `tuning_invalid` | must be one of standard, drop_d, half_step_down |
| `field_unknown` | unknown field |

## 3. `200` results

Unchanged shape. A push differing from the stored template only in normalized material →
`"updated"` and one `update` change record; normalization-only differences (another YouTube link
form of the same video, surrounding spaces in a name, notes in another order) → `"unchanged"`.

## 4. `413` (body over 1 000 000 bytes)

With `accept: application/json` (sent by both Mix tasks):

```json
{ "error": "body_too_large", "limit_bytes": 1000000,
  "message": "request body exceeds 1,000,000 bytes; split the file into smaller requests" }
```

Nothing is written. `mix templates.push` and `mix content.push` print `message` and exit
non-zero (`Mix.raise`). They never split the file.

## 5. Mix tasks

`mix templates.push` / `mix content.push` send the file body unchanged (material included) with
`accept: application/json`; output on `200`/`422` is unchanged.
