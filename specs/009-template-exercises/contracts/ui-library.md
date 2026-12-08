# Contract: Library UI with Templates

**Feature**: `009-template-exercises` | Decisions: research R-07, R-08, R-10 | Extends 003
`contracts/ui-screens.md` and 005 Plan library.

All text from the Gettext catalog (PT-BR and EN); interpolated values escaped; every element below
keyboard operable with visible focus, ≥ 44 px targets, 4.5:1 contrast, 320–1920 px.

## 1. Exercises list (`/exercises`, `ExercisesLive`)

| Element | DOM id / selector | Rule |
|---|---|---|
| Row | `#exercises-<id>` (stream) | own and templates in one stream, 003 order |
| Origin badge | `[data-role=origin-badge][data-origin=template\|own]` | text `exercise.origin.template` / `exercise.origin.own` |
| Material summary | existing | templates: `exercise.material.instructions_only` |
| Count | `#exercises-count` | `exercises.count` with N shown, M = own + visible templates |
| Invitation | `#exercises-invitation` | only when `own == 0 && templates > 0`; title, body, `#invitation-new-exercise` link, Customize hint |
| Empty library | `#exercises-empty` | only when `own == 0 && templates == 0` (003 unchanged) |
| No results | existing 003 | `0 of M`, "Clear filters", "New exercise" |

Row link: own → `/exercises/:id?<list query>` (editor); template → same address (read-only view).

## 2. Template read-only view (`/exercises/:id` when id is a visible template)

`ExerciseEditorLive`, template mode. Region `#template-view`:

| Element | DOM id | Content |
|---|---|---|
| Origin badge | `#template-origin` | `exercise.origin.template` |
| Name | `#template-name` (`h1`) | `pt` display name |
| Category | `#template-category` | 003 `category_badge` (name + color) |
| Duration | `#template-duration` | `exercise.duration_minutes` |
| Tempos | `#template-tempos` | `exercise.tempo_range` |
| Instructions | `#template-instructions` | plain text, line breaks kept (`whitespace-pre-line`), no links |
| Customize | `#template-customize` (link) | `/exercises/new?template=<id>&<list query>` |
| Back | `#template-back` (link) | `/exercises?<list query>` |

Absent: form, inputs, Save, Edit, Delete, clip list, clip player. Any mutating LiveView event in
this mode → no change + flash `exercise.template.read_only` ("Modelos não podem ser alterados. Use
Personalizar para criar sua cópia." / "Templates can't be changed. Use Customize to make your own
copy.").

Hidden/unknown/malformed id → existing not-found handling (404 page).

## 3. Customize (`/exercises/new?template=<id>`)

New-exercise editor (003) with the template's name, category, duration, tempos and instructions as
initial values; title `page_title.exercise_new`; no Delete; no clips. Leaving unchanged asks
nothing; leaving changed → 003 unsaved-changes dialog. Save → own exercise created, editor patches
to `/exercises/<new id>`. Unknown/hidden template id → not found.

## 4. Plan screen library (`/plan`, `PlanLive`)

Same badge, count, invitation and empty rules as § 1 (invitation's "New exercise" goes to
`/exercises/new?from=plan`). Templates can be added to a day like own exercises. Blocks referencing
a template show the template's current name and category and carry the origin badge.

## 5. Daily session (`/practice`)

No visual change: a template block runs like any block (name, instructions, duration, tempos,
metronome, tempo log). Tempo entries for templates are listed under the template's current name.

## 6. Catalog keys (new; PT-BR and EN)

`exercise.origin.template`, `exercise.origin.own`, `exercises.invitation.title`,
`exercises.invitation.body`, `exercises.invitation.new_exercise`,
`exercises.invitation.customize_hint`, `exercise.template.customize`,
`exercise.template.customize_named` (accessible name with the template name),
`exercise.template.back`, `exercise.template.instructions_heading`,
`exercise.template.no_instructions`, `exercise.template.read_only`, `page_title.template`.
The catalog coverage test (`test/guitar_ritual_web/catalog_coverage_test.exs`) must pass for both
locales.
