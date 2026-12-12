# Contract: read-only material in template views, Customize and practice (033)

No new route. Two screens change; the editor's Customize path and the practice payload are
verified.

## 1. Component `ExerciseComponents.material_view/1`

```text
attr :id, :string, default: "template-material"
attr :clips, :list          # VideoClip structs/maps in position order
attr :audio_items, :list    # AudioItem structs/maps in position order
attr :tablature, :map       # Tablature.to_payload/1 or nil (nil when no notes)
attr :fretboard, :map       # Fretboard.to_payload/2 or nil
```

Renders nothing when all four are empty/nil (FR-009). Otherwise a `<section id={@id}>` with
an `h2` per present kind, in this order:

| Kind | Ids | Content |
|---|---|---|
| Videos | `#template-material-clips`, list `#template-clip-list`, rows `#clip-row-{id}`, preview `#clip-preview` (`phx-hook="ClipPreview"`, `phx-update="ignore"`) | `clip_row/1` with `read_only={true}`: thumbnail opens the preview; name, interval and duration via the existing server formatters; YouTube link; loop shown as static text when on; no loop toggle, no remove, no hidden inputs |
| Audio | `#template-material-audio`, list `#template-audio-list`, rows `#audio-row-{id}`, preview `#audio-preview` (`phx-hook="AudioPreview"`) | `audio_row/1` with `read_only={true}`: play button opens the preview; name, source, range, kind as static text, loop as static text; no toggles, no remove, no hidden inputs |
| Tablature | `#template-material-tablature`, host `#template-tablature` (`phx-hook="MaterialView"`, `phx-update="ignore"`, `data-tablature` JSON) | `renderReadOnly(tab, "session")`: image with a text description (03 § 13.6) |
| Fretboard | `#template-material-fretboard`, host `#template-fretboard` (`phx-hook="MaterialView"`, `phx-update="ignore"`, `data-fretboard` JSON) | `renderSession(config, tuning)` plus its legend |

Names, links and diagram names are rendered as text (`data-user-data`), never as HTML
(Principle IV). The `MaterialView` hook catches render errors and leaves the section's heading
with a plain "could not be shown" line from the catalog (no error code, Principle I spirit).

## 2. Library template view — `/exercises/:id` (template)

`ExerciseComponents.template_view/1` gains `material_view` between the instructions and the
actions. Data: `Exercises.get_library_item/2` returns the template with `clips` and
`audio_items` preloaded.

## 3. Gallery exercise — `/gallery/plans/:key/exercises/:template_key`

`GalleryComponents.exercise_view/1` gains `material_view` as a full-width card below the
summary and instructions columns; the summary card's material line stays. Data:
`Gallery.get_plan_exercise/3` also returns `tuning`, tab columns, `fretboard`, `clips`,
`audio_items` of the template (two grouped queries, no N+1).

## 4. Customize — `/exercises/new?template=<id>`

The unsaved draft holds the template's clips (rows with remove and loop controls, as an own
draft), audio items, tuning, tablature and diagram. Save stores them on the new own exercise
with `template_id` set; Cancel stores nothing (unchanged rule).

## 5. Practice of a block that references a template

Payload unchanged (`specs/021-tablature/contracts/practice-payload.md`,
`specs/022-fretboard-scales-and-chords/contracts/practice-payload.md`): `clips`,
`audio`, `tablature` (nil without notes) and `fretboard` come from the template row the block
points at, read at load time; the offline/failure behavior is the own-exercise one.

## 6. Catalog keys (PT and EN, server Gettext)

New: `exercise.template.material_heading` ("Material"), `material.loop_on` ("Loops"),
`material.unavailable` ("This material could not be shown."). Reused: `editor.video.title`,
`editor.audio.title`, `tablature.title`, `fretboard.title`, kind labels, interval texts. The
client catalog gains `material.unavailable` for the hook.
