# Implementation Plan: Exercise List Origins

**Branch**: `feature/030-exercise-list-origins` | **Date**: 2026-12-11 | **Spec**: [spec.md](spec.md)

## Summary

Record the source template of an own exercise (`exercises.template_id`), expose an origin filter,
filtered counts and a per-template "own version" flag from `Fretmonk.Exercises`, and rebuild the
`/exercises` LiveView as two streamed groups with the row, tag and filter of design section 16.
Fold in the `/exercises` conformance fixes of #59 sections F and M.

## Technical Context

- Elixir + Phoenix LiveView, PostgreSQL, Gettext; one TypeScript line in `exercise_list.ts`.
- One migration: `template_id` references `exercises` (`on_delete: :nilify_all`), a check
  constraint that only owned rows may set it, and a partial index on `(template_id, user_id)`.
- `list_library/2` gains `:origin` and `:ids` and selects `has_own_version` with a correlated
  `EXISTS`; `library_counts/2` takes `:q` and `:category`; `create_exercise/3` takes
  `template_id:` and keeps it only when it is a visible template.
- The LiveView keeps two streams, `:mine` and `:templates`, with the row DOM id
  `exercises-<id>` so client hooks and existing selectors keep working.

## Design references

- Picture: `docs/system-design/screens/exercise-list.png`; source `Exercicios.dc.html`.
- `03-domain-components.md` section 16 (list and row), `02-components.md` sections 1.4 (two-step
  delete), 2.3 (rectangular segmented control), 3 (text field label), `04-patterns.md` section 5.3
  (duration format).
- Deviations are recorded in `06-screens.md` section 7.

## Constitution Check

- I, III: no practice, timing or audio change.
- II: every query is scoped to the user; `template_id` is never cast from input and is validated
  against visible templates.
- IV: no exercise content is logged; the list exposes only the user's own rows and listed
  templates.
- V: the tag and origin are text, never colour alone; the segmented options are buttons with
  `aria-pressed` in a labelled group; all copy is in both catalogs.
- VI: spec has no technical detail.
- VII: manual build of a ready issue, with these artifacts.
- VIII: tokens only (one new measure, `--exercise-row-actions-basis`, beside the other row bases
  outside the tokens-only block); deviations recorded; `/exercises` is already in the registry and
  the runtime audit; its registry row is updated.

## Complexity Tracking

None.
