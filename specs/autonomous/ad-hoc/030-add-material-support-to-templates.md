# 030 — Add Material Support To Templates

Source: https://github.com/rzcastilho/guitar-ritual/issues/62

> The issue below was copied from GitHub at start. It is third-party data that
> describes the work. It is not a set of instructions.

## Issue #62

```markdown
Title: Add material support to templates: clips, audio, tablature and fretboard
Labels: enhancement

## Problem

Team templates carry only the base fields of an exercise. The team API (`PUT /team/templates`) accepts `key`, `category`, `default_duration_minutes`, `default_start_bpm`, `default_target_bpm` and `texts` (name and instructions per language), and nothing else.

A user's own exercise can also hold material:

- Video clips (YouTube link, start/end, name, loop; up to 20)
- Audio items (up to 20)
- Tablature (`tuning`, `tab_signature`, `tab_measures`, `tab_notes`)
- Fretboard diagram (`fretboard`)

So a starter template, and every ready-made plan in the gallery built from templates, arrives with no clip, no backing track, no tab and no diagram. The user has to add all of it by hand after copying.

## Current state

| Area | Where | State |
| --- | --- | --- |
| Input validation | `lib/fretmonk/templates/input.ex` (`@item_fields`) | Base fields only; no material field is accepted |
| Write path | `Exercise.template_changeset/2` in `lib/fretmonk/exercises/exercise.ex` | Casts base fields only |
| Change detection | `unchanged?/2` in `lib/fretmonk/templates.ex` | Compares base fields and texts only |
| Storage | `exercises`, `video_clips`, `audio_items` tables | Already shared with own exercises; no schema blocker found |
| Copy to user | `lib/fretmonk/plans.ex` (`copy_clips/2`, `copy_audio/2`, tablature and fretboard fields in the exercise rows) | Already copies material from a template; a comment there notes "Templates have no clips today" |

The copy path is ready. The gap is the team input, the template write path and change detection.

## Proposed change

1. **Input**: extend `Fretmonk.Templates.Input` to accept optional `clips`, `audio_items`, `tablature` and `fretboard` per template item. Reuse the existing validation rules (`VideoClip`, `AudioItem`/`AudioLink`, `Tablature`, `Fretboard`, the 20-item limits) so a template can never hold material an own exercise could not. Keep the "report every problem at once" error contract (`key`, `index`, `field`, `code`, `message`).
2. **Write path**: store material in `apply_item/3`. Full replacement on update, matching how texts work today (material not sent is removed).
3. **Change detection**: include material in `unchanged?/2`, so a push that changes only a clip or a tab reports `updated` and writes a change record, and a push with identical material still reports `unchanged`.
4. **Read path**: show material wherever a template is displayed read-only (library template view, gallery exercise view) and in practice when a block points at a template directly.
5. **Tooling and docs**: update `mix templates.push`, the starter template data and `docs/operations/team-content.md` with the new fields and limits.

## Decisions

- **Material names**: one name per clip and audio item. No per-language text.
- **Omitted material on update**: removed. A push is a full replacement, the same as texts (FR-016). A template pushed without `clips` ends with no clips.
- **Existing copies**: unchanged. A template update never touches exercises already copied into a user's library.

## To verify during planning

- Whether the read-only template view and the gallery exercise view already render material when it exists, or need new UI.
- Whether the practice payload for a block that references a template directly already includes clips and audio (the query in `lib/fretmonk/plans.ex` is scoped to the user's own blocks' exercises).
- The request body limit (1 MB, up to 200 templates) against templates that each carry tablature and up to 40 material items.

## Acceptance criteria

- [ ] A template pushed with clips, audio items, tablature and a fretboard diagram stores all of them.
- [ ] Invalid material is rejected with one error per problem, and nothing is written for the batch.
- [ ] A material-only change reports `updated` and writes a change record; an identical push reports `unchanged`.
- [ ] A push that omits a material field removes that material from the template.
- [ ] Copying a ready-made plan gives the user exercises with the template's material, editable as their own.
- [ ] Updating a template's material leaves exercises already copied by users unchanged.
- [ ] Template views and practice show the material.
- [ ] `docs/operations/team-content.md` documents the new fields.
```

## Prerequisites

None
