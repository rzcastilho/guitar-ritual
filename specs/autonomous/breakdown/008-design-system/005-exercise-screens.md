# 008-design-system / 005 — Exercise list and editor

**Source:** [03 § 16 Exercise row](../../../../docs/system-design/03-domain-components.md#16-exercise-row), [03 § 14 Video clip player](../../../../docs/system-design/03-domain-components.md#14-video-clip-player), [03 § 15 Clip and audio lists (editor)](../../../../docs/system-design/03-domain-components.md#15-clip-and-audio-lists-editor), [02 § 3 Text field](../../../../docs/system-design/02-components.md#3-text-field), [02 § 4 Stepper](../../../../docs/system-design/02-components.md#4-stepper), [02 § 5 Card and well](../../../../docs/system-design/02-components.md#5-card-and-well), [02 § 11 Small marks](../../../../docs/system-design/02-components.md#11-small-marks), [04 § 1 Layout](../../../../docs/system-design/04-patterns.md#1-layout), [04 § 5 Copy](../../../../docs/system-design/04-patterns.md#5-copy)

**Prerequisites:** 008-design-system/001-foundations-and-shell, 008-design-system/003-system-states.

## Prompt

> The exercise library is where guitarists keep their material, and it should read like a tidy shelf. The exercise list becomes a column of page list rows, each with four columns that wrap: a category dot with the exercise name and, below, category and origin ("your exercise" or "template"); default duration and tempos ("15 min · 96→120 bpm"); attached material as words ("1 video" or "Instructions only"); and the actions "Edit" (or "Customize" on a team template) and "Delete". Delete takes two presses on the same button: the first turns it into "Confirm deletion" in the danger style. Search and the category filter use the toggle chips of the design; with no result, a single sentence says what to change. The page action "New exercise" is the only primary button.
>
> The exercise editor uses two columns that stack: the form (name as the prominent field, category chips with color dots, instructions, default duration and tempos as steppers with −/+ buttons and display-face values) and a summary card listing attached material as a definition list. Video clips appear as list rows with a thumbnail, name, range in "2:15 – 3:40" format with duration, the address as a link, a "Loop clip" chip and a remove button; the add-clip form is an inline form with visible labels and time fields in tabular figures. The clip preview uses the design's player: clip selector, 16:9 video area, a position bar that represents only the clip, "Back to clip start", "Loop clip", speed 0.5×/0.75×/1× and "Open on YouTube". "Save exercise" is primary; success shows "Saved. View exercises" inline.
>
> Copy follows the design catalog in Portuguese, with English kept in step. Every category keeps its name next to its color.
>
> Scenarios: when a user presses "Delete" on an exercise, the button becomes "Confirm deletion" and only the second press deletes. When a clip address is invalid, the message appears right below the field, says how to fix it and is announced immediately. When the window is 390 wide, each exercise row wraps to stacked columns with no sideways scroll.

## Scope boundary

Does not add the audio, tablature or fretboard sections of the editor; they arrive with wave 003-exercise-material and follow the same design.
