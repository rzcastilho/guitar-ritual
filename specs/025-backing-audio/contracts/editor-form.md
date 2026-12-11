# Contract: exercise editor — Audio section (LiveView events and DOM)

Owner: `FretmonkWeb.ExerciseEditorLive` + `FretmonkWeb.ExerciseComponents.audio_section/1`
+ `assets/js/exercise_editor.ts`. Pattern identical to the 004 clip section (research R-04).

## 1. DOM ids (stable, used by tests)

| Id | Element |
|---|---|
| `audio-section` | `<section class="card">` labelled by `audio-heading` |
| `audio-list` / `audio-empty` | `<ol>` of rows / empty text "No audio added yet." |
| `audio-row-{key}` | one `<li class="audio-row">` |
| `audio-name-{key}` | name or domain (plain text, `data-user-data`) |
| `audio-source-{key}` | domain text |
| `audio-interval-{key}` | `1:00–2:30` / "from 1:00" / "until 2:30" / "whole audio" |
| `audio-kind-{key}` | toggle `<button type="button">`; visible text = current type; `aria-describedby="audio-name-{key}"`; `phx-click="toggle_audio_kind"` |
| `audio-remove-{key}` | remove `<button>`; `aria-label` "Remove {name}" |
| `audio-form` | `<form phx-change="validate_audio" phx-submit="add_audio" novalidate>` placed **outside** `#exercise-form` |
| `audio_url`, `audio_start`, `audio_end`, `audio_name` | inputs with `form="audio-form"`, labels, `aria-describedby` hint/error, `aria-invalid` |
| `audio_{field}_error` | field error text |
| `add-audio` | submit button; `disabled` at 20 items |
| `audio-limit` | visible note when 20 items exist |
| `audio-alert` | `role="alert"` (sr-only) summary of a refused add |
| `audio-status` | `role="status"`: "Audio added" / "Audio removed: {name}" / "Type changed to {type}" |
| `summary-material-line` | in `#exercise-summary`: the material line, updated client-side |
| `summary-audio` | rows (name or domain + interval) in the summary material table |

Hidden inputs per row inside `#exercise-form`:
`exercise[audio_items][{i}][key|url|start_seconds|end_seconds|name|kind]`.

## 2. Events (client → server)

| Event | Params | Result |
|---|---|---|
| `validate_audio` | `%{"audio" => %{url,start,end,name}}` | re-renders field errors only after the first failed add |
| `add_audio` | same | valid → append item (`kind: :backing`), clear form, `audio_announcement: :added`, `push_event("audio:focus", %{id: "audio_url"})`; invalid → keep values, all field errors, `push_event("audio:focus_invalid", %{})`; ≥ 20 items → refused with `audio.error.limit` |
| `toggle_audio_kind` | `%{"key" => key}` | flips `kind` of that row; announcement `{:kind, type}`; unknown key ignored |
| `remove_audio` | `%{"key" => key}` | removes row; announcement `{:removed, display_name}`; `push_event("audio:focus", %{id: next})` where next is the following row's remove button, else previous, else `audio_url` |
| `save` / `overwrite` / `reload` | existing | `audio_items` saved/replaced with the exercise (`Map.put_new(params, "audio_items", %{})`) |

## 3. Unsaved-changes check (`exercise_editor.ts`)

- `audioTuples(form)` reads `.audio-row` hidden inputs →
  `[url, start|null, end|null, name|null, kind]`, compared with `baseline.audio_items`.
- Typing in `#audio-form` never marks the exercise dirty (it is a separate form).
- The summary line recomputes on every `phx:update`/input from row counts:
  `tn("exercise.material.part.videos", clips)`, `tn("exercise.material.part.audio", audio)`,
  `t("exercise.material.part.tablature")`, `t("exercise.material.part.fretboard")`, joined by
  `t("exercise.material.separator")`, else `t("exercise.material.instructions_only")`.

## 4. Messages (catalog keys; EN reference text)

| Key | EN |
|---|---|
| `audio.error.link_required` | link is required |
| `audio.error.link_invalid` | enter a complete, secure link |
| `audio.error.link_too_long` | link cannot exceed 2,048 characters |
| `audio.error.time_format` | the expected format is minutes:seconds |
| `audio.error.time_too_long` | time cannot exceed 720:00 |
| `audio.error.end_after_start` | the end must come after the start |
| `audio.error.name_too_long` | name cannot exceed 100 characters |
| `audio.error.limit` | limit of 20 audio items reached; remove one first |
| `audio.kind.backing` / `audio.kind.reference` | Backing track / Reference |
| `audio.interval.range` / `.from` / `.until` / `.whole` | {start}–{end} / from {start} / until {end} / whole audio |
| `exercise.material.part.audio` (plural) | {count} audio / {count} audio |

Portuguese texts in `priv/gettext/pt_BR` and `assets/js/i18n/locales/pt-BR.json`.
