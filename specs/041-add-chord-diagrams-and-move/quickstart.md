# Quickstart: validate "Chord Diagrams and Material/Tools Split" (041)

This is a run and validation guide. The behaviour itself is defined in
[contracts/contexts.md](contracts/contexts.md), [contracts/ui.md](contracts/ui.md) and
[data-model.md](data-model.md).

## Prerequisites

- **Toolchain** from `mise.toml` (Erlang 28.5, Elixir 1.20.5, Node 24.23): `mise install`.
- **PostgreSQL 18** from `compose.yaml`: `docker compose up --wait db`. It returns once
  `pg_isready` passes on `localhost:5432`.
- **Dependencies:** `mix deps.get`, `npm ci --prefix assets` and `npm ci --prefix e2e`
  (Playwright 1.65.2).

## Set up

```bash
mix ecto.migrate     # adds exercises.chords jsonb NOT NULL DEFAULT '[]' + check exercises_chords_valid
docker compose exec db psql -U postgres -d fretmonk_dev -c "\d exercises" | grep chords
# expected: chords | jsonb | not null | '[]'::jsonb ; check "exercises_chords_valid"
docker compose exec db psql -U postgres -d fretmonk_dev \
  -c "SELECT count(*) FROM exercises WHERE chords <> '[]'::jsonb"   # expected: 0 (FR-004)
docker compose exec db psql -U postgres -d fretmonk_dev \
  -c "SELECT count(*) FROM plan_blocks WHERE 'fretboard_scales' = ANY(tools)"  # unchanged by the migration (C-17)
```

Rollback check: run `mix ecto.rollback` and then `mix ecto.migrate`. Both must succeed.

## Automated validation

```bash
mix test test/fretmonk/exercises/chords_test.exs test/fretmonk/exercises_test.exs \
         test/fretmonk/plans_test.exs test/fretmonk/gallery_test.exs \
         test/fretmonk/publications_test.exs test/fretmonk/data_export_test.exs \
         test/fretmonk/templates_test.exs test/fretmonk/team_content_test.exs \
         test/fretmonk/accounts_test.exs
mix test test/fretmonk_web/live/exercise_editor_live_test.exs \
         test/fretmonk_web/live/exercises_live_test.exs \
         test/fretmonk_web/live/plan_live_test.exs \
         test/fretmonk_web/live/practice_live_test.exs \
         test/fretmonk_web/exercise_components_test.exs \
         test/fretmonk_web/catalog_parity_test.exs test/fretmonk_web/catalog_coverage_test.exs
(cd assets && npm run typecheck && npm test)
(cd e2e && npx playwright test chords fretboard practice-tools plan-block \
                               design-conformance gallery-conformance-audit)
mix precommit
```

Every command must pass. Key expectations:

- **`chords_test.exs`**:
  - every FR-002 rule;
  - 30 codepoints accepted, 31 refused;
  - a whitespace-only name refused;
  - a finger on an open or muted string refused;
  - a barre from the 1st string refused;
  - starting fret 0 and 16 refused;
  - a barre-only chord accepted;
  - 12 chords accepted, 13 → `:limit`.
- **`plans_test.exs`**:
  - `set_tool` `"fretboard_scales"` → `plan.error.tool_unavailable`;
  - a block seeded with `[:metronome, :fretboard_scales]` reads `[:metronome]` in `day_blocks`,
    `block_view`, plan duplicate, block duplicate and `insert_copy`;
  - the stored row is unchanged.
- **`publications_test.exs`**:
  - a publication built before the feature, holding `"fretboard_scales"` and no `"chords"` key,
    still reports no unpublished changes for an untouched plan;
  - adding a chord to a used exercise makes it changed.
- **`data_export_test.exs`**:
  - each exercise has `"chords"`;
  - `"format_version"` is 1;
  - no block lists `"fretboard_scales"`.
- **Vitest**: chord model transitions (C-2, C-4, C-5, C-10, C-11); the C-13 text in pt-BR and
  en-US; tool wells with no tabs; material order tablature → chords → fretboard → clips → audio.

## Manual walkthrough (dev)

Start the app with `iex -S mix phx.server` and sign in through the simulated Google provider.

1. **Author (US1).** Open `/exercises/new` and walk through the chord section:
   1. The "Chord diagrams" section (`editor.chords.title`) sits between the Tablature and Fretboard sections.
   2. Choose the **Am** preset, then Add. The card shows in `#chord-list`.
   3. Choose **F** (barre at row 1 from the 6th string), then Add.
   4. Set the starting fret to 5, mark a few cells, name the chord "A5", then Add. The caption
      reads "a partir da casa 5", and there is no nut.
   5. Press Add with an empty name. `#chord-error` says `editor.chords.error.name`. Clear the
      error, then press Add with nothing marked: `editor.chords.error.empty`.
   6. Move "A5" earlier, edit "F", then cancel. The list is unchanged.
   7. The summary row "Chords" (`editor.summary.chords`) shows the count (`editor.summary.chords.count`, 3), and the page shows unsaved changes.
   8. Save and reload. The three chords are present in order.
2. **Limit (C-8).** Add chords until the list has 12. `#chord-add` is disabled and `#chord-limit`
   is shown.
3. **Session (US2).** Put the exercise in a plan block with **no** tool switched on and open
   `/practice`.
   - The material card shows Tablature (if any), then Chords (three session-size boxes), then
     Fretboard (if the exercise has a diagram).
   - The tools card shows its header and one sentence.
   - Inspect a box: one `role="img"` whose label names all six strings and the barre.
4. **Tools (US3).** Open the block editor in `/plan/:id`. Only the metronome chip is shown. Seed a
   legacy block through the test-support route with `tools: ["metronome","fretboard_scales"]`,
   then open `/practice`. Only the metronome well shows, and no error is logged.
5. **Travel (US4).**
   - Customize a team template that has chords: the copy has the same chords.
   - Publish a plan using the exercise, then copy it from the gallery as another user: the chords
     are present in order.
   - Run "Export my data": the `chords` arrays are present.
   - Delete the account: the exercises and their chords are gone.
6. **Lists (US5).** `/exercises` shows "3 chords" (localized) in the material column. The published plan row
   uses the same wording. The landing fact strip is unchanged. Switch to English and repeat.

## Pre-merge manual verification (operator)

These checks are not autonomous tasks. They go under `### Pre-merge manual verification` in
`tasks.md`.

- Compare `/exercises/new` (chord section with a list and a card being edited), `/practice`
  (tools wells and the material card with chords and the fretboard), `/plan/:id` (block editor
  chips) and `/exercises` (material column) with `docs/system-design/screens/exercise-editor.png`,
  `session.png`, `plan.png` and `exercise-list.png` at 1440 points wide, in both themes.
- Check the same screens at 320 points wide.
- Record the results in the PR description.
- Confirm that the PR description states that legacy `fretboard_scales` values are kept in stored
  data and ignored on read (C-17).
