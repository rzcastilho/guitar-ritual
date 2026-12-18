# Bug Fix: Plan exercise picker mislabels team template vs. own copy

- **Slug**: 048-plan-exercise-picker-team-template
- **Fixed**: 2026-12-18
- **Assessment**: ./assessment.md
- **Status**: applied

## Summary

The plan exercise picker now tags every item with the library page's ownership tag (`Modelo`/`Seu`,
`Template`/`Yours`), so a team template is no longer the untagged item. One provenance helper
(`Exercise.provenance/1`) now drives the library row, the picker note and the editor note. The note on a
copy reads "Sua cópia de um modelo do time" / "Your copy of a team template", a community copy reads
"Copiado da galeria · {author}" / "Copied from the gallery · {author}" (no longer "criado por você"), and
pt-BR calls the team "time" everywhere.

## Changes

| File | Change | Notes |
|------|--------|-------|
| `lib/fretmonk/exercises/exercise.ex` | added `from_community?/1`, `provenance/1` | `provenance/1` → `:template \| :team_copy \| :community_copy \| :created`. `source_author: nil` (legacy rows) is never a community copy. |
| `lib/fretmonk_web/components/exercise_components.ex` | modified | `team_origin/1` replaced by `origin_note/1` (data-role `origin-note`, `data-provenance`); `row_origin_text/2` uses `provenance/1` and names the gallery and author for community copies. |
| `lib/fretmonk_web/components/plan_components.ex` | modified | Each `#library-items` item renders `<.origin_tag id="library-origin-<id>">` next to the name, and the provenance note below. |
| `lib/fretmonk_web/live/exercise_editor_live.ex` | modified | Subtitle `#exercise-team-origin` → `#exercise-origin`, shown for team and community copies. |
| `assets/css/app.css` | modified | `.library-item-team-origin` → `.library-item-origin-note`; new `.library-item-title` (name + tag, wraps on narrow rows). |
| `priv/gettext/default.pot`, `en/…/default.po`, `pt_BR/…/default.po` | modified | `exercise.origin.from_team` reworded; new `exercise.origin.from_community`; every pt-BR "equipe" msgstr changed to "time" with gender fixes (da→do, a→o, pela→pelo, "Equipe Fretmonk"→"Time Fretmonk"). |
| `test/fretmonk/exercises/exercise_test.exs` | added test | Unit tests for `from_community?/1` and `provenance/1`. |
| `test/fretmonk_web/live/plan_live_test.exs` | modified, added tests | Picker tags and notes. |
| `test/fretmonk_web/live/exercise_editor_live_test.exs` | modified, added tests | `#exercise-origin` for team, community and legacy copies. |
| `test/fretmonk_web/exercise_components_test.exs` | modified, added test | Community row text; "Time Fretmonk" wording. |
| `test/fretmonk_web/catalog_test.exs` | modified, added test | New msgstr values; pt-BR catalogue has no "equipe". |
| `test/fretmonk_web/live/plans_live_test.exs`, `exercises_live_test.exs` | modified | Wording ("Copiado do time Fretmonk", "Time Fretmonk"). |
| `e2e/tests/templates-origin.spec.ts`, `templates-library.spec.ts`, `gallery-copy-flow.spec.ts`, `gallery-copy-clash.spec.ts` | modified | Wording ("Modelos do time", "Time Fretmonk", "Copiado do time Fretmonk", "(do time)"). |

## Diff Highlights

```elixir
# Exercise
def provenance(%__MODULE__{} = exercise) do
  cond do
    origin(exercise) == :template -> :template
    customized?(exercise) -> :team_copy
    from_community?(exercise) -> :community_copy
    true -> :created
  end
end
```

```heex
<%!-- plan_components.ex, each picker item --%>
<span class="library-item-title">
  <span class="library-item-name" data-user-data>{exercise.name}</span>
  <.origin_tag origin={Exercise.origin(exercise)} id={"library-origin-#{exercise.id}"} />
</span>
...
<.origin_note exercise={exercise} class="library-item-origin-note" />
```

## Tests Added or Updated

- `test/fretmonk/exercises/exercise_test.exs` — `from_community?/1` (author / `"team"` / nil) and every `provenance/1` class.
- `plan_live_test.exs` "a team template and the user's copy of it are told apart in the picker" — template item has the template tag and no note; the copy has the own tag and the `team_copy` note (the reported bug).
- `plan_live_test.exs` "a copy from a community plan is tagged own and names the gallery and author" — also pins that the author name is escaped (`<b>Ana</b>` renders as text) and that a self-created exercise has no note.
- `plan_live_test.exs` "the picker lists templates (tagged Modelo)…" — template tag now asserted.
- `exercise_editor_live_test.exs` — `#exercise-origin` for a team copy (kept after an edit), a community copy ("Copiado da galeria · Ana Souza"), and none for own and legacy (`source_author: nil`) exercises.
- `exercise_components_test.exs` — a community copy's library row no longer says "criado por você".
- `catalog_test.exs` — new strings in pt-BR and en; no pt-BR msgstr contains "equipe".

## Local Verification

- `mix test` (full suite) → 2494 passed, 0 failed, 1 skipped.
- `mix format --check-formatted` → ok; `mix compile --warnings-as-errors` → ok; `MIX_ENV=test mix gettext.extract --check-up-to-date` → ok.
- `npm --prefix e2e run test:only -- templates-origin gallery-copy-flow templates-library gallery-copy-clash` → 9 passed.
- `npm --prefix e2e run test:only -- templates-plan plan-library plan-a11y audit-045-layout audit-label-inset` → 113 passed (picker layout, axe and label-inset audits unchanged).
- Not run: the full Playwright suite (final gate for the pipeline), `npm --prefix assets run typecheck`/`test` (no TypeScript changed; `tsc` is not installed in `assets/`, `npm ci` there was not run).
- `scripts/check_old_name.sh` flagged the source issue URL in `.specify/bugs/…/assessment.md` (the GitHub repository slug still carries the old name). The script now allows source-issue URLs in bug records (exception 6d), as it already did for seed files (6c).

## Deviations from Assessment

None in substance. Choices the assessment left open:

- Optional item 5 (own copy first in the picker) was skipped, as recommended.
- The provenance note also shows for a copy that was customized in the editor (`template_id` set, `source_author: nil`), because that is also "your copy of a team template". The library row keeps "personalizado a partir de um modelo" for team copies.
- The picker uses `origin_tag/1` (the library page's pill) rather than `origin_badge/1`, with ids `library-origin-<id>`.
- Editor subtitle id renamed to the generic `#exercise-origin`.

## Follow-ups

- Existing copies keep their stored names; only new copies get the " (do time)" suffix.
- Run the full Playwright suite once as the final gate; no other spec asserts the old wording (grep for "equipe" in `test/` and `e2e/` is clean).
- Optional: collapse or order a template after the user's copy of the same name in the picker (issue item 3), if confusion persists.
