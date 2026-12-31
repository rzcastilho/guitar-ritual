# Contract: the export file (format_version 1)

The file is one JSON document, encoded as UTF-8 with no BOM and pretty-printed with 2-space
indentation. Keys appear in the order shown here. All keys are always present; a value may
be `null` only where this contract says so. Timestamps are ISO 8601 UTC with second
precision (`2026-12-12T14:03:22Z`). Dates are `YYYY-MM-DD`. Sources for each field are in
[../data-model.md](../data-model.md).

File name: `fretmonk-data-YYYY-MM-DD.json` (UTC date of `generated_at`).

## Example (abridged)

```json
{
  "format_version": 1,
  "generated_at": "2026-12-12T14:03:22Z",
  "account": {
    "name": "Ana Souza",
    "email": "ana@example.com",
    "photo_url": "https://lh3.googleusercontent.com/a/xyz",
    "language": "pt-BR",
    "theme": "system",
    "session_end_animation": true,
    "sign_in_methods": [
      { "kind": "google", "email": "ana@example.com", "added_at": "2026-12-08T10:00:00Z" }
    ],
    "created_at": "2026-12-08T10:00:00Z"
  },
  "exercises": [
    {
      "id": "2f6c…",
      "name": "Escala menor pentatônica — posição 1 🎸",
      "category": "technique",
      "default_duration_minutes": 10,
      "default_start_bpm": 60,
      "default_target_bpm": 90,
      "instructions": "Alternar palhetada…",
      "tuning": "standard",
      "tablature": {
        "time_signature": "4/4",
        "measures": 2,
        "notes": [
          { "string": 6, "position": 1, "fret": 5, "muted": false, "technique": null }
        ]
      },
      "tablatures": [
        {
          "position": 1, "label": null, "tempo_hint": null, "time_signature": "4/4", "measures": 2,
          "notes": [
            { "string": 6, "position": 1, "fret": 5, "muted": false, "technique": null }
          ]
        },
        { "position": 2, "label": "Legato", "tempo_hint": 96, "time_signature": "3/4", "measures": 1, "notes": [] }
      ],
      "fretboard": { "mode": "scale", "root": "A", "scale": "minor_pentatonic", "region": { "kind": "caged", "shape": "E" } },
      "video_clips": [
        { "position": 1, "name": "Intro", "video_url": "https://www.youtube.com/watch?v=abc123DEF45", "start_seconds": 12, "end_seconds": 40, "loop": true }
      ],
      "audio_links": [
        { "position": 1, "name": "Backing in A", "url": "https://example.com/a.mp3", "kind": "backing", "start_seconds": null, "end_seconds": null, "loop": false }
      ],
      "origin": { "title": "Pentatônica do zero", "author": "Time Fretmonk" },
      "created_at": "2026-12-09T18:00:00Z",
      "updated_at": "2026-12-10T08:30:00Z"
    }
  ],
  "plans": [
    {
      "id": "8a1e…",
      "name": "Rotina rock",
      "active": true,
      "origin_kind": "gallery",
      "origin": { "title": "Rock Discipline", "author": "Time Fretmonk" },
      "created_at": "2026-12-09T19:00:00Z",
      "blocks": [
        {
          "weekday": 1,
          "weekday_name": "monday",
          "position": 1,
          "exercise_name": "Escala menor pentatônica — posição 1 🎸",
          "exercise_id": "2f6c…",
          "duration_minutes": 10,
          "start_bpm": 60,
          "target_bpm": 90,
          "tools": ["metronome", "fretboard_scales"],
          "notes": "Foco no polegar"
        }
      ]
    }
  ],
  "tempo_log": [
    { "exercise_name": "Escala menor pentatônica — posição 1 🎸", "exercise_id": "2f6c…", "bpm": 72, "logged_at": "2026-12-10T21:15:00Z" }
  ],
  "sessions": [
    { "date": "2026-12-10", "weekday": 4, "weekday_name": "thursday", "minutes": 45, "block_count": 3, "plan_name": "Rotina rock" }
  ]
}
```

## Field rules

| Path | Type | Nullable | Rule |
|---|---|---|---|
| `format_version` | integer | no | `1` |
| `generated_at` | string | no | ISO 8601 UTC |
| `account.name` | string | yes | verbatim |
| `account.email` | string | no | |
| `account.photo_url` | string | yes | stored https address |
| `account.language` | string | no | `pt-BR` \| `en-US` |
| `account.theme` | string | no | `system` \| `dark` \| `light` |
| `account.session_end_animation` | boolean | no | |
| `account.sign_in_methods[]` | object | no | spec 067: `{kind: google \| email, email, added_at}` in the order Google, Email; replaces `sign_in_provider` |
| `account.sign_in_methods[].added_at` | string | no | ISO 8601 UTC |
| `account.created_at` | string | no | ISO 8601 UTC |
| `exercises[].category` | string | no | `warm_up` \| `technique` \| `theory` \| `repertoire` \| `improvisation` \| `ear_training` |
| `exercises[].default_start_bpm` / `default_target_bpm` | integer | yes | |
| `exercises[].tuning` | string | no | `standard` \| `drop_d` \| `half_step_down` |
| `exercises[].tablature` | object | no | the **first** tablature (feature 049), kept for existing readers |
| `exercises[].tablatures` | array | no | additive (feature 049): every tablature in order, 1 to 8 elements; `format_version` stays 1 |
| `exercises[].tablatures[].position` | integer | no | 1-based |
| `exercises[].tablatures[].label` | string | yes | `null` when the exercise has one unlabeled tablature |
| `exercises[].tablatures[].tempo_hint` | integer | yes | 40 to 240, `null` when not set |
| `exercises[].tablature.time_signature` / `exercises[].tablatures[].time_signature` | string | no | `4/4` \| `3/4` \| `6/8` |
| `exercises[].tablature.notes[].fret` | integer | yes | `null` when muted |
| `exercises[].tablature.notes[].technique` | string | yes | `h` \| `p` \| `/` \| `b` \| `~` |
| `exercises[].fretboard` | object | yes | stored configuration, unchanged |
| `exercises[].video_clips[].start_seconds` / `end_seconds` | integer | yes | `null` = start / end of the video |
| `exercises[].audio_links[].kind` | string | no | `backing` \| `reference` |
| `exercises[].origin` | object | yes | `null` for own content |
| `plans[].origin_kind` | string | no | `own` \| `gallery` |
| `plans[].origin` | object | yes | `null` for own plans |
| `plans[].blocks[].weekday` | integer | no | 1 = Monday … 7 = Sunday |
| `plans[].blocks[].weekday_name` | string | no | `monday` … `sunday` |
| `plans[].blocks[].exercise_id` | string | yes | `null` when the exercise is not the user's own (no material exported) |
| `plans[].blocks[].tools[]` | string | no | `metronome` \| `tuner` \| `fretboard_scales` \| `recorder` |
| `tempo_log[].exercise_id` | string | yes | `null` when the exercise was deleted or is not the user's own |
| `sessions[].plan_name` | string | yes | `null` when the plan was deleted |

## Never present

Anywhere in the document: `provider_uid`, any other user's id, email or content, sign-in
session tokens, plan change journal entries, usage events, the in-progress day state,
recordings or audio data, `lock_version`, `name_key`, `team_key`, `source_key`.

## Empty account

```json
{
  "format_version": 1,
  "generated_at": "2026-12-12T14:03:22Z",
  "account": { "name": "…", "email": "…", "photo_url": null, "language": "en-US", "theme": "system", "session_end_animation": true, "sign_in_methods": [], "created_at": "…" },
  "exercises": [],
  "plans": [],
  "tempo_log": [],
  "sessions": []
}
```
