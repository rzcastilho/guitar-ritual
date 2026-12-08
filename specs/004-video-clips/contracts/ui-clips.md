# Contract: clip UI in the exercise editor and library list

Extends `specs/003-exercise-library/contracts/ui-screens.md`. DOM ids below are the test contract
(LiveViewTest `element/2`, Playwright locators). All visible text comes from Gettext (default
domain unless marked `errors`), PT and EN.

## 1. Editor — "Videos" section (inside `#exercise-form`, after Instructions, before the actions)

```text
<section id="clips-section" aria-labelledby="clips-heading">
  <h2 id="clips-heading">                         clip.section.heading            "Videos"
  <ol id="clip-list">                             (absent items → #clips-empty paragraph)
    <li id="clip-row-KEY" class="clip-row" data-status="available|unavailable|unknown">
      hidden inputs exercise[clips][i][key|video_id|start_seconds|end_seconds|name]
      <img class="clip-thumb" alt="" …> | <span class="clip-thumb clip-thumb-placeholder" aria-hidden="true">
      <p class="clip-name" id="clip-name-KEY">    name (plain text)
      <p class="clip-title">                      oEmbed title, available only (plain text)
      <p class="clip-times">                      clip.interval_label + "2:15–3:00", clip.duration_label + "0:45"
      <span class="clip-unavailable">             clip.unavailable  "Unavailable" (icon + text), unavailable only
      <a id="clip-open-KEY" target="_blank" rel="noopener noreferrer"
         href="https://www.youtube.com/watch?v=ID">  clip.open_on_youtube (+ clip.new_tab_hint, sr-only), unavailable only
      <input type="checkbox" id="clip-loop-KEY" name="exercise[clips][i][loop]"
             aria-describedby="clip-name-KEY">    label clip.loop  "Loop clip"
      <button type="button" id="clip-remove-KEY" phx-click="remove_clip" phx-value-key=KEY
              aria-label=clip.remove_named(name)>  clip.remove  "Remove"
  <p id="clips-empty">                            clip.empty  "No videos yet."
  <p id="clip-limit" role="note">                 clip.limit_reached (only at 20)
  <fieldset id="clip-fields">                     legend clip.form.legend  "Add a clip"
    inputs with form="clip-form":
      #clip_url    clip.field.url    hint clip.field.url_hint
      #clip_start  clip.field.start  hint clip.field.time_hint ("minutes:seconds, e.g. 2:15")
      #clip_end    clip.field.end
      #clip_name   clip.field.name   hint clip.field.name_hint ("Optional")
    each with <p id="clip_<field>_error" class="field-error"> after an add attempt,
    aria-invalid + aria-describedby as 003's text_field
    <button type="submit" form="clip-form" id="add-clip" disabled={20 clips}>  clip.add  "Add clip"
  <div id="clip-alert" role="alert">              offline message (R-16)
  <div id="clip-status" role="status">            clip.added "Clip added" | clip.removed(name) "Clip removed: NAME"
</section>
<form id="clip-form" phx-change="validate_clip" phx-submit="add_clip" novalidate></form>   (after #exercise-form)
<template id="clip-offline-message">              clip.offline
```

Rules:
- Rows in insertion order; no edit or reorder controls (FR-007).
- Thumbnail box has a fixed 16:9 aspect ratio; the image is decorative (`alt=""`); the
  placeholder makes no network request.
- New clips: "Loop clip" unchecked (FR-008). Toggling it is an unsaved change (FR-010).
- After add: clip fields empty, focus `#clip_url`. After remove: focus next row's
  `clip-remove-*`, else previous, else `#clip_url`. Refused add: focus first invalid clip field.
- `#add-clip` disabled and `#clip-limit` visible with 20 clips; removing one re-enables (FR-020).

## 2. Editor summary (`#exercise-summary`, `phx-update="ignore"`)

- New attribute `data-material-counts` = JSON `{"0": "Instructions only", "1": "1 video", …,
  "20": "20 videos"}` from `exercise.material.instructions_only` and
  `ngettext("exercise.material.videos.one", "exercise.material.videos.other", n)`.
- The `ExerciseEditor` hook writes `#summary-material` from the count of `#exercise-form
  .clip-row` on mount and every `updated()` (FR-014, US5-4).

## 3. Library list (`/exercises`)

- `.exercise-material` of each item: `exercise.material.instructions_only` when `clip_count == 0`,
  else `ngettext("exercise.material.videos.one", "exercise.material.videos.other", clip_count)`.
  No availability lookup on the list.

## 4. Messages (`errors` domain)

| Key | EN text |
|---|---|
| `clip.error.link_required` | Paste a YouTube video link. |
| `clip.error.link_not_recognized` | Link not recognized. Use a YouTube video link, like youtube.com/watch?v=… or youtu.be/…. |
| `clip.error.time_format` | Expected format is minutes:seconds, like 2:15. |
| `clip.error.time_too_long` | Time cannot exceed 720:00. |
| `clip.error.end_required` | End is required. |
| `clip.error.end_after_start` | The end must come after the start. |
| `clip.error.name_too_long` | Name cannot exceed 100 characters. |
| `clip.error.limit` | An exercise can have at most 20 clips. |

Default domain keys: `clip.section.heading`, `clip.empty`, `clip.form.legend`, `clip.field.url`,
`clip.field.url_hint`, `clip.field.start`, `clip.field.end`, `clip.field.time_hint`,
`clip.field.name`, `clip.field.name_hint`, `clip.add`, `clip.adding`, `clip.added`,
`clip.removed` (`%{name}`), `clip.remove`, `clip.remove_named` (`%{name}`), `clip.loop`,
`clip.unavailable`, `clip.open_on_youtube`, `clip.open_on_youtube_named` (`%{name}`),
`clip.new_tab_hint`, `clip.interval_label`, `clip.duration_label`, `clip.limit_reached`,
`clip.offline`, `clip.default_name` (`%{n}`; EN "Clip %{n}", PT "Trecho %{n}"),
`exercise.material.videos.one` / `.other` (`%{count}`; EN "1 video" / "%{count} videos",
PT "1 vídeo" / "%{count} vídeos").

## 5. Accessibility checks (FR-017, SC-008)

- axe (`@axe-core/playwright`) with zero violations on: editor with 0 clips, with available +
  unavailable + unknown clips, with clip errors shown, at the 20-clip limit; library with counts —
  at 320 px and 1920 px widths.
- Keyboard-only walk: paste link → Tab through start/end/name → `Enter` adds; `Space` toggles
  Loop; `Enter` on Remove; focus lands as in § 1; visible focus ring on every control.
- Every interactive clip control ≥ 44 × 44 CSS px (Playwright bounding-box check).
- "Unavailable" readable as text with colors disabled (forced-colors emulation).
