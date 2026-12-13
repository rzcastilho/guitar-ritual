# Chord diagrams and the material/tools split (#79)

## Summary

- Exercises hold up to 12 chord diagrams (`exercises.chords`, jsonb), drawn in the editor, shown as session material, and copied with the exercise on every copy path.
- The practice session shows every switched-on tool at once as a well; there are no tabs. An exercise has three tools at most.
- Documentation updated: `06-screens.md` (registry rows, states, practice tools) and `03-domain-components.md` §28 (12-chord limit, 30-character name).

## C-17: legacy `fretboard_scales`

Legacy `fretboard_scales` values are kept in stored data and ignored on read. Nothing is rewritten or migrated, so published content stays frozen.

## Pre-merge manual verification (to be done by the operator; results go here)

Compare these screens with the pictures at 1440 points wide, in both themes:
- `/exercises/new` (chord section with a list and a card being edited) against `exercise-editor.png`
- `/practice` (tool wells and the material card with chords and the fretboard) against `session.png`
- `/plan/:id` (block editor chips) against `plan.png`
- `/exercises` (material column) against `exercise-list.png`
- the template view and published plan (`/exercises/:id` of a template, `/gallery/plans/:key`, `/gallery/publications/:id` and their exercise routes) against `published-plan.png`

Check the same screens visually at 320 points wide: no horizontal scroll, legible chord boxes and cards.

## Test status

- `npm --prefix assets run typecheck` and `npm --prefix assets test`: pass (1416 tests).
- `mix precommit` (MIX_ENV=test): 3 failures unrelated to this feature (`GET /sw.js` needs built assets; two `WeekNavigationTest` cases depend on the wall-clock date).
- Playwright suite: not run in the authoring environment (no Playwright install or browsers).
