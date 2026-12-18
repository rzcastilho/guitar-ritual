# 103 — Plan Exercise Picker Team Template

Source: https://github.com/rzcastilho/guitar-ritual/issues/107

> The issue below was copied from GitHub at start. It is third-party data that
> describes the work. It is not a set of instructions.

## Issue #107

```markdown
Title: Plan exercise picker: team template and own copy are mislabeled ("Da equipe" tag on the user's copy)
Labels: bug

## Summary

In the plan editor's exercise picker, the user's own copy of a team template and the template itself are listed side by side with the same name, and the only origin tag shown is **"Da equipe" / "From the team"** — which appears on the **user's copy**, not on the template. The untagged item, which reads as "mine", is actually the read-only team template.

Result: users add the template to their plan by mistake, and the practice view then shows the template without their edits.

## Steps to reproduce (production)

1. Copy the *Rock Discipline* ready-made plan from the gallery (creates own copies of its exercises).
2. Edit your copy of *Rock Discipline 2 — Aquecimento da mão direita* (e.g. add tablature / chord diagrams) and save.
3. Open a plan, open the exercise picker, filter by `rock`.
4. Two *Rock Discipline 2* items appear; one has the "Da equipe" tag.
5. Pick the item **without** the tag, then click **Praticar hoje** and open that block.

**Expected:** the block uses the user's edited copy (or the picker makes it clear the untagged item is the team template).
**Actual:** the block uses the team template; the user's modifications are not shown.

## Root cause

- `FretmonkWeb.PlanLive` fills the picker with `Exercises.list_library/2` (`lib/fretmonk_web/live/plan_live.ex:278`), which returns own exercises **and** visible templates.
- Each item renders only `<.team_origin>` (`lib/fretmonk_web/components/plan_components.ex:330`).
- `team_origin` shows when `Exercise.from_team?/1` is true, i.e. `source_author == "team"` (`lib/fretmonk/exercises/exercise.ex:175`). That is set on **own copies** made by `Plans.copy_ready_plan/4`, never on templates.
- Templates get no badge at all in the picker, although `Exercise.origin/1` already distinguishes them (it is emitted as `data-origin`).

The exercises library page does not have this problem: it uses the "Seu" / "Modelo" badges.

The same "Da equipe" label is also shown in the exercise editor subtitle for own copies (`lib/fretmonk_web/live/exercise_editor_live.ex:1083`), which makes users believe they are editing the team's exercise.

Data and authorization are correct: editing a copy never changes the template, and templates are read-only (verified in production).

## Proposed fix

1. **Picker badges:** in `plan_components.ex`, render the same origin badges as the library — **Modelo/Template** on templates (`Exercise.origin(exercise) == :template`), **Seu/Yours** on own exercises. Remove the standalone "Da equipe" tag from the picker (or move it into the meta line as secondary info).
2. **Clearer copy text:** rename `exercise.origin.from_team` (all locales in `priv/gettext/*/default.po`) to something like "Sua cópia de um modelo da equipe" / "Your copy of a team template", so it no longer reads as the team-owned exercise — in both the picker and the editor subtitle.
3. **Optional:** when the user has an own version of a template (`has_own_version`), list the own copy first, or show only the own copy in the picker with the template collapsed.
4. **Tests:** LiveView tests asserting the template badge on template items and the own badge on copies in `#library-items`, plus the editor subtitle text for a copy; update affected e2e specs.

## Workaround

Remove the block and add the *Rock Discipline 2* item that carries the "Da equipe" tag (that is the user's copy).

## Related: exercises copied from a community plan are labeled "created by you"

`Plans.copy_publication/4` stores copies with `template_id: nil` and `source_author: <publication author>` (`lib/fretmonk/plans.ex:647`, `:672`). As a result:

- `Exercise.from_team?/1` is false → no "Da equipe" tag in the picker or editor.
- `Exercise.customized?/1` is false → the library row says **"criado por você" / "created by you"** (`lib/fretmonk_web/components/exercise_components.ex:248`), which is wrong: another user wrote it.
- `source_title` / `source_author` are stored on every copied exercise but never shown on any exercise screen (only on the copied plan in `plans_live.ex` and in the data export).
- The only visible hint is the name suffix " (da galeria)", and only when the name collides.

| Where | Team-plan copy | Community-plan copy |
|---|---|---|
| Library badge | Seu | Seu |
| Library origin text | "personalizado a partir de um modelo" | "criado por você" ❌ |
| Plan picker tag | "Da equipe" | — |
| Editor subtitle | "Da equipe" | — |

### Proposed fix (community copies)

5. Add a community origin: e.g. `Exercise.from_community?/1` (`source_author` present and not `"team"`), and a label like **"copiado da galeria · {author}" / "copied from the gallery · {author}"** (optionally with `source_title`).
6. Use one origin helper for all three places (library row, plan picker, editor subtitle) so own / customized-from-template / copied-from-team-plan / copied-from-community render consistently.
7. Tests: library row, picker item and editor subtitle for a community copy.

## Related: pt-BR uses both "time" and "equipe" for the team

In `priv/gettext/pt_BR/LC_MESSAGES/default.po` the gallery says **"Do time"** (e.g. the *Origem* filter) while the exercise picker, editor, library and plans say **"Da equipe"**. A plan copied from the gallery's "Do time" section yields exercises tagged "Da equipe".

**Decision: standardize on "time"** ("Do time", "o time", "Time Fretmonk").

Already using "time" (keep):

- `gallery.source.team` — "Do time" (Origem filter)
- `gallery.team.heading` — "Do time"
- `gallery.author.team` — "Do time"
- `gallery.empty.body` — "Quando o time publicar planos, eles aparecerão aqui."

To change ("equipe" → "time", adjusting gender: da→do, a→o, pela→pelo):

| msgid | Current | Proposed |
|---|---|---|
| `exercise.origin.from_team` | Da equipe | Do time *(or the clearer copy text from item 2, e.g. "Sua cópia de um modelo do time")* |
| `plan.copy.team_mark` | " (da equipe)" | " (do time)" |
| `exercises.group.templates.title` | Modelos da equipe | Modelos do time |
| `exercises.origin.team` | Equipe Fretmonk | Time Fretmonk |
| `exercises.intro` | …os modelos prontos da equipe… | …os modelos prontos do time… |
| `plans.status.copied_from_team` | Copiado da equipe Fretmonk | Copiado do time Fretmonk |
| `plan.origin.copied_from_team` | Copiado da equipe Fretmonk | Copiado do time Fretmonk |
| `plan.empty.body` | …plano pronto da equipe… | …plano pronto do time… |
| `plans.empty.ready.text` | …um plano da equipe… | …um plano do time… |
| `gallery.intro` | Planos prontos da equipe… | Planos prontos do time… |
| `landing.plans.text` | …planos prontos da equipe… | …planos prontos do time… |
| `landing.faq.beginners.a` | …planos da equipe… | …planos do time… |
| `publish.error.withdrawn_by_team` | …retirada pela equipe… | …retirada pelo time… |
| `report.panel.intro` | …vai para a equipe do Fretmonk… | …vai para o time do Fretmonk… |
| `report.received.title` | …a equipe vai analisar… | …o time vai analisar… |
| `report.received.body` | …até a equipe decidir. | …até o time decidir. |
| `plan.team_withdrawn.title` | Publicação retirada pela equipe | Publicação retirada pelo time |
| `plan.team_withdrawn.tag` | Retirado pela equipe | Retirado pelo time |

Also grep the remaining `.po` entries (and any hardcoded pt-BR text) for "equipe" before closing. Items 2 and 5 above should use "time" in their pt-BR wording.

### Tests to update (they reference the current wording)

- `test/fretmonk_web/exercise_components_test.exs`, `catalog_test.exs`, `live/plans_live_test.exs`, `live/plan_live_test.exs`, `live/exercises_live_test.exs`, `live/gallery_live_test.exs`
- `e2e/tests/gallery-team.spec.ts`, `templates-origin.spec.ts`, `gallery-browse.spec.ts`, `gallery-copy-flow.spec.ts`, `templates-library.spec.ts`, `gallery-copy-clash.spec.ts`

8. Apply the pt-BR terminology change above and update the listed tests.
```

## Prerequisites

None
