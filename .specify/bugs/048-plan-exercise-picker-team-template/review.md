# Bug Review: Plan exercise picker mislabels team template vs. own copy

- **Slug**: 048-plan-exercise-picker-team-template
- **Decision**: approve

## Reasons

The cited code supports the root cause:

- `lib/fretmonk_web/live/plan_live.ex` (`load_library/1`) streams `Exercises.list_library/2` into
  `#library-items`, so own exercises and visible templates are listed together.
- `lib/fretmonk_web/components/plan_components.ex` renders each picker item with only
  `<.team_origin>`. `Exercise.origin/1` appears only as the `data-origin` attribute, so a template
  has no visible badge.
- `team_origin/1` (`exercise_components.ex`) shows `exercise.origin.from_team` only when
  `Exercise.from_team?/1` (`source_author == "team"`) is true. `Plans.insert_copy/3` sets that value on
  own copies, never on templates. So the only tag is on the user's copy, and the template has no tag.
- The editor subtitle (`exercise_editor_live.ex`, `#exercise-team-origin`) uses the same label.
- For community copies, `insert_copy/3` sets `source_author` to the publication author and leaves
  `template_id` nil. `customized?/1` is therefore false, and `row_origin_text/2` falls back to
  `exercises.origin.created` ("created by you"), as the report says.
- `priv/gettext/pt_BR/LC_MESSAGES/default.po` has 17 lines that contain "equipe", which matches the
  assessment.

The remediation stays within the report. Every item maps to an item the issue proposes: picker
Modelo/Seu badges (1), clearer copy text (2), a community origin and one shared origin helper (5, 6),
the pt-BR change from "equipe" to "time" (8), and tests (4, 7). The optional reordering (issue item 3)
is recommended to be left out, which narrows the scope and does not widen it.

No existing test is weakened or removed. The planned test changes update the wording that tests
assert, which the issue explicitly asks for, and add new assertions for the picker badges, the
editor subtitle, community copies and the pt-BR catalogue.

For the fix: treat legacy copies with `source_author: nil` as "created"/"customized", not as
community copies. Render the author name escaped. Run only the e2e specs you touch with
`test:only`.
