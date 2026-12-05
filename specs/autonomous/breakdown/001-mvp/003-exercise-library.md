# 001-mvp / 003 — Exercise library

**Source:** [§ FR-2 Exercise library](../../guitar-ritual/03-functional-requirements.md#fr-2-exercise-library), [§ FR-3 Exercise editor: general information](../../guitar-ritual/03-functional-requirements.md#fr-3-exercise-editor-general-information), [§ J-3 Create a complete exercise](../../guitar-ritual/02-user-journeys.md#j-3-create-a-complete-exercise), [§ DM-2 Exercise](../../guitar-ritual/04-data-model.md#dm-2-exercise), [§ 2 Exercises](../../guitar-ritual/08-edge-cases-and-error-handling.md#2-exercises)

**Prerequisites:** 001-mvp/002-google-sign-in.

## Prompt

> The guitarist keeps a personal library of exercises, the unit of study that later goes into the plan. Under Exercises, they see the list of their exercises; each item shows name, category, default duration, starting and target tempo, and a summary of attached material or "Instructions only". Categories are fixed — Warm-up, Technique, Theory, Repertoire, Improvisation, Ear training — and each has its own color, always shown together with its name. They search by name as they type and filter by category; the list says how many it is showing out of the total (for example "3 of 11 exercises").
>
> "New exercise" opens an empty editor; selecting one of their exercises opens the editor with its data. An exercise has a required name, exactly one category, a default duration from 5 to 120 minutes in steps of 5, a starting and a target tempo from 40 to 240 bpm, and free text for instructions and points of attention. All material (video, audio, tablature, fretboard) is optional; an exercise with only a name and instructions is valid. A side summary panel shows how the exercise appears in the plan and what material it has. "Save" stores it, confirms, and offers a way back to the list. Repeated names are allowed, with a warning. Deleting takes two steps: "Delete" and confirm. The library supports at least 500 exercises per user.
>
> Scenarios: when the user saves without a name, the system refuses with a message next to the field. When they try to leave the editor with unsaved changes, the system asks for confirmation. When a search finds nothing, the list suggests clearing the filter or creating an exercise. When saving fails, the editor keeps everything typed and allows retrying; if the same exercise was saved in another tab, the stale tab is warned and chooses to reload or overwrite.

## Scope boundary

Does not include template exercises and "Customize" (001-mvp/009), the rule for deleting an exercise used in the plan (001-mvp/005), or material other than video clips (001-mvp/004 and wave 003).
