# Quickstart: validate the tablature

This guide shows how to prove the feature works end to end. These documents go with it:

- Ids and states: [contracts/ui-tablature.md](./contracts/ui-tablature.md).
- Form values and events: [contracts/editor-form.md](./contracts/editor-form.md).
- Practice reply: [contracts/practice-payload.md](./contracts/practice-payload.md).
- Model rules: [contracts/tablature-model.md](./contracts/tablature-model.md).
- Storage and validation: [data-model.md](./data-model.md).

## 1. Prerequisites

- **Toolchain.** Run `mise install` to get the versions in `mise.toml`: Erlang 28.5.0.9,
  Elixir 1.20.5-otp-28 and Node 24.23.0.
- **Database.**
  - PostgreSQL 18 runs as the compose service `db` on `localhost:5432`.
  - Start it with `docker compose up -d --wait db`. The command returns once `pg_isready` passes.
  - `psql`, `pg_dump` and `pg_restore` run through
    `docker compose exec db …`.
- **Dependencies.** Run `mix deps.get`, `npm --prefix assets ci` and `npm --prefix e2e ci`.
  `@playwright/test` is pinned to 1.65.2, the image's browser version.
- **Migration.** Run `mix ecto.migrate`, which adds four columns to `exercises`.
  To check the defaults on existing rows:

  ```bash
  docker compose exec db psql -U postgres fretmonk_dev -c \
    "SELECT tuning, tab_signature, tab_measures, tab_notes FROM exercises LIMIT 3;"
  # every row: standard | 4/4 | 2 | []
  ```

## 2. Automated checks

```bash
scripts/check.sh   # format, compile --warnings-as-errors, gettext check, mix test, tsc, vitest, playwright
mix precommit      # before handing over
```

These are the focused runs while iterating:

| Command | Proves |
|---|---|
| `mix test test/fretmonk/exercises/tablature_test.exs` | Every invalid class is refused: fret 25, position past the staff, 0 or 17 measures, a duplicate (string, position), a technique on a muted note, an unknown signature or tuning, and unknown keys. Valid input round-trips. |
| `mix test test/fretmonk/exercises_test.exs` | A tablature-only save increases `lock_version` and goes stale in a second tab. An invalid tablature stores no field at all. Another user's exercise gives not found. `has_tablature` is correct in the list. |
| `mix test test/fretmonk/plans_test.exs test/fretmonk/gallery_test.exs` | `day_blocks` gives `tablature` as nil or a map. The copy carries the tuning, signature, measures and notes, and stays independent of the template. |
| `mix test test/fretmonk_web/live/exercise_editor_live_test.exs` | The section renders. Saving the hidden value persists it and pushes `tablature:stored`. A forged value shows `#tablature-error` and stores nothing. `validate` ignores the tablature. |
| `npm --prefix assets test -- tablature` | The model table in contracts/tablature-model.md, the staff renderer, the editor hook, and `music/theory` string names. |
| `npm --prefix assets test -- exercise_editor practice_material` | Dirty tracking compares by value, and the material section shows or hides the tablature. |
| `npm --prefix e2e test -- tablature` | The end-to-end scenarios in § 3. |

## 3. Manual walkthrough (`mix phx.server`, then sign in with the simulated Google provider)

1. **US1.**
   1. Open `/exercises/new`. The Tablature section shows 2 measures of 4/4, string names e B G D A E
      from the top, and "1 2 3 4" above positions 1, 5, 9 and 13. Nothing is selected.
   2. Give the exercise a name. Click string G (row 3), measure 1, position 1, then type `1` `2`.
      The cell shows 12, the selection stays put, and the status line reads "Selected: string G ·
      measure 1 · position 1 · fret 12".
   3. Save, then reload the page. 12 is still in the same place, and the summary reads
      "Tablature: Written".
2. **Digits and keys.**
   - On an empty cell, `2` `5` gives 5, and `3` `4` gives 4.
   - The arrow keys move between cells and stop at the edges.
   - Backspace erases the note.
   - The on-screen pad does the same as the keyboard.
3. **Measures.**
   - "New measure" up to 16 disables the button and shows the limit message.
   - "Remove measure" down to 1 disables that button.
   - "Clear" with notes asks for confirmation. With no notes it does nothing.
4. **US2.**
   - Mark a note Hammer-on: "h" appears. Mark Hammer-on again and it is removed. Mark Slide and
     it replaces the previous technique.
   - Mark a note Muted: "x" appears. Mark Muted again: the note is erased.
   - On an empty cell the technique chips are disabled.
5. **US3.**
   1. Write notes in measure 2, positions 9–16, and one at measure 1, position 14. Pick 3/4.
      A dialog says how many notes will be hidden.
   2. Cancel: nothing changes.
   3. Pick 3/4 again and Continue. The position-14 note now shows at measure 2, position 2.
   4. Pick 4/4 again: everything is back.
   5. Pick 3/4, Continue, then Save and reload: the hidden notes are gone.
   6. With notes present, pick Drop D. A warning appears. Continue: the bottom string reads D and
      the frets are unchanged.
6. **US4.**
   1. Put the exercise in today's plan block.
   2. Open `/practice`. The Material section shows the read-only staff at session density, with
      its signature, tuning, string names, beat count, frets, "x" and technique marks.
   3. In DevTools, set the network to offline. The staff is still visible.
   4. A block whose exercise has no notes shows no staff.
7. **US5.**
   - Using Tab and the arrow keys only, every move is announced.
   - A screen reader reads the practice staff as one image with a description.
8. **Layout.** At 320 wide the page does not scroll sideways. The staff scrolls inside its well,
   and each line holds two measures.
9. **Ownership.** Open `/exercises/<another user's id>`. The result is the same not-found as for
   any other exercise data.

## 4. Pre-merge manual verification (operator, not a task checkbox)

- Compare the editor section with `docs/system-design/screens/exercise-editor.png` at 1440 wide,
  and the session staff with `session.png`. Check both at 320 wide (Principle VIII).
- § 3 steps 6.3 (offline in DevTools), 7 (screen reader) and 8 (visual layout at 320 wide) need a
  person; they are listed under "Pre-merge manual verification" at the end of `tasks.md`.
- Record the result in the PR description.
