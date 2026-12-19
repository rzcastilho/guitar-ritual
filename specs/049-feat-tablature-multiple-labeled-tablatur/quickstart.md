# Quickstart: Multiple Labeled Tablatures per Exercise

This guide proves that the feature works end to end. Rules and formats are in
[data-model.md](./data-model.md) and [contracts/](./contracts/). This file only lists how to run
and what to expect.

## Prerequisites

- The toolchain comes from `mise.toml`: Erlang 28, Elixir 1.20, Node 24. Run `mise install` once.
- PostgreSQL 18 runs as the Docker Compose service `db`: `docker compose up --wait db`, which
  returns once `pg_isready` passes.
- Install dependencies with `mix deps.get`, `npm --prefix assets ci` and `npm --prefix e2e ci`.
  Playwright 1.65.2 comes from the image.
- Database: `mix ecto.migrate`, which runs `replace_tab_columns_with_tablatures`.
  `MIX_ENV=test mix ecto.reset` prepares the test database.

## 1. Migration preserves existing exercises (US3, FR-015, SC-001)

1. Before migrating, on a database with exercises that have a written tablature, a blank one, and
   each tuning, record:
   `docker compose exec db psql -U postgres -d fretmonk_dev -c "SELECT id, tuning, tab_signature, tab_measures, tab_notes FROM exercises ORDER BY id"`.
2. Run `mix ecto.migrate`.
3. Run `docker compose exec db psql -U postgres -d fretmonk_dev -c "SELECT id, tuning, tablatures->0 FROM exercises ORDER BY id"`.

**Expected**: each row has `jsonb_array_length(tablatures) = 1`. `tablatures->0` has the same
signature, measures and notes, with `label` null and `tempo_hint` null. The library still says
"Tablature" only for the written ones.

**Rollback check**: `mix ecto.rollback --step 1` restores the three columns with the same values,
and `mix ecto.migrate` again leaves the same data.

## 2. Author variations (US2)

1. Run `mix phx.server` and sign in through the local fake Google provider.
2. Open an exercise with a written tablature (`/exercises/:id`).
3. Choose **Add tablature** and then **Copy of current**. **Expected**: two tabs, "Variation 1"
   and "Variation 2", with the second selected and showing the same notes.
4. Rename the second to "Legato", set Tempo to 96, then add a **Blank** one. **Expected**: a tab
   "Variation 2", because 2 is the lowest free number once "Variation 2" became "Legato". It has
   4/4, 2 measures and an empty staff.
5. Rename "Variation 2" to "legato". **Expected**: an inline "already used" message, and Save
   refused with a message naming the tablature.
6. Fix the name, move "Legato" earlier with the keyboard, remove the blank one (no confirmation),
   try to remove one with notes (the confirmation appears, then Cancel), and Save.
7. Reload. **Expected**: the order, labels, tempo hint and notes are as they were left. The first
   tab is selected.

## 3. Practice switch with tempo hint, offline (US1)

1. Add the exercise to today's plan with the metronome tool and block tempos 60–80.
2. Open `/practice`. **Expected**: the switcher shows both labels with the first selected, and the
   metronome opens at the block's usual tempo (start or last-logged origin).
3. Start the metronome and select "Legato". **Expected**: the staff changes, the tempo reads
   96 BPM with "Variation tempo", the metronome keeps running, and a screen reader announces
   "Legato, 2 of 2".
4. Move to another block and come back. **Expected**: "Legato" is still selected. Reload the page,
   and it is still selected. Finish the session and start again: the block opens on the first
   tablature.
5. In DevTools, set Network to offline and switch variations. **Expected**: every staff renders.

## 4. Copies, gallery and export (US4)

1. Publish the plan, then copy it from the gallery with a second account. **Expected**: the copied
   exercise has every tablature with its label, order, tempo hint and notes. Editing the copy
   leaves the original unchanged.
2. Open the gallery exercise view. **Expected**: a read-only switcher. A plan whose exercise has a
   single tablature shows no switcher.
3. `/account/export`. **Expected**: each exercise has a `"tablatures"` array (with position, label,
   tempo hint and content) and `"tablature"` equal to the first tablature.

## Automated checks

| What | Command | Expected |
|---|---|---|
| Server rules, migration, copies, snapshot, templates, export, LiveView | `mix test test/fretmonk/exercises/tablature_test.exs test/fretmonk/exercises_test.exs test/fretmonk/publications/snapshot_test.exs test/fretmonk/templates/material_input_test.exs test/fretmonk/templates/material_test.exs test/fretmonk/data_export_test.exs test/fretmonk_web/live/exercise_editor_live_test.exs` | All pass, including each SC-006 refusal and the 40/240 boundaries |
| Migration backfill | `mix test test/fretmonk/exercises/tablatures_migration_test.exs` | Old values equal `tablatures->0` |
| Client state, editor, switcher, memory, metronome | `npm --prefix assets test -- variations tablature_editor tablature_staff variation_memory practice_material practice_metronome material_view language_rerender_editors language_rerender_practice` | All pass |
| Existing 021 browser specs (regression) | `npm --prefix e2e run test:only -- tablature-editor tablature-techniques tablature-practice tablature-warnings tablature-a11y` | Pass unchanged |
| New variations browser spec | `npm --prefix e2e run test:only -- tablature-variations` | Authoring, practice switch, offline, keyboard, 320/1440 without horizontal overflow |
| Metronome timing across a switch (Principle III) | `npm --prefix e2e run test:only -- practice-metronome-timing` | Interval within 5 ms, no drift of one click or more |
| Template material (both shapes) | `npm --prefix e2e run test:only -- templates-material` | Pass |
| Conformance audit of touched routes | `npm --prefix e2e run test:only -- gallery-conformance-audit` | Pass in both themes at 1440 and 320 |
| Group membership | `npm --prefix e2e run check:groups` | Every spec in exactly one project and group |
| Precommit | `mix precommit` | Clean |
| Final gate (full suite, once) | `scripts/check.sh` | All green |
