# Quickstart: validate manual fretboard drawing

How to prove the feature works end to end. Companion documents:

- Manual toolbar, board, announcements and session ids: [contracts/ui-manual.md](./contracts/ui-manual.md).
- Theory/model functions and their case tables: [contracts/theory-and-model.md](./contracts/theory-and-model.md).
- Form value, server acceptance, payload, copies: [contracts/stored-config.md](./contracts/stored-config.md).
- Storage, validation and transitions: [data-model.md](./data-model.md).

## 1. Prerequisites

- **Toolchain.** `mise install` (Erlang 28.5.0.9, Elixir 1.20.5-otp-28, Node 24.23.0 from
  `mise.toml`).
- **Database.** PostgreSQL 18 as compose service `db` on `localhost:5432`:
  `docker compose up -d --wait db` returns once the `pg_isready` healthcheck passes. `psql`,
  `pg_dump` and `pg_restore` run via `docker compose exec db …`.
- **Dependencies.** `mix deps.get`, `npm --prefix assets ci`, `npm --prefix e2e ci`
  (`@playwright/test` pinned to the image's 1.65.2). No new Hex or npm package; Oban unchanged.
- **Migration.** `mix ecto.migrate` runs `add_marks_to_exercise_fretboards`. Every existing diagram
  now has empty marks and name:

  ```bash
  docker compose exec db psql -U postgres fretmonk_dev -c \
    "SELECT count(*) FILTER (WHERE fretboard IS NOT NULL AND NOT (fretboard ? 'marks' AND fretboard ? 'name')) FROM exercises;"
  # 0
  ```

  Rollback check: `mix ecto.rollback --step 1` removes both keys; `mix ecto.migrate` restores them.

## 2. Automated checks

```bash
scripts/check.sh   # format, compile --warnings-as-errors, gettext check, mix test, tsc, vitest, playwright
mix precommit      # before handing over
```

Focused runs while iterating:

| Command | Proves |
|---|---|
| `mix test test/fretmonk/exercises/fretboard_test.exs` | Every row of stored-config § 1 (refusals, defaults, sort, trim, grapheme limit, automatic fields kept as given in Manual) |
| `mix test test/fretmonk/migrations_test.exs` | Backfill adds `marks`/`name` only to non-NULL diagrams; `lock_version` untouched; rollback removes them |
| `mix test test/fretmonk_web/live/exercise_editor_live_test.exs` | Save a manual drawing → reopen restores mode, marks, name, root, strings, label, mirror; forged mark → `#fretboard-error` |
| `mix test test/fretmonk/plans_test.exs` | Copy carries marks and name, independent of the source; session payload includes them |
| `mix test test/fretmonk_web/live/exercises_live_test.exs` | A manual drawing with no marks still lists as "fretboard" |
| `npm --prefix assets test -- music_theory` | Manual positions, labels (♯5, ♭♭7), tuning recompute, name fallback, crop of marks |
| `npm --prefix assets test -- fretboard_model` | Toggle/replace/remove table, mode round trips, `autoSource`, Start mapping + SC-004 sweep, Clear, `affectsTuning` |
| `npm --prefix assets test -- fretboard_view fretboard_editor` | `data-mark` shapes, legend, position names, status, click/Enter/Space, announcements, Start confirmation, name cut at 60 graphemes |
| `npm --prefix assets test -- tablature_editor practice_engine catalog` | Tuning warning rules; session crop, name caption, empty notice; EN/PT key parity |
| `npm --prefix e2e test -- fretboard-manual` | User stories 1–5 in a real browser |
| `npm --prefix e2e test -- fretboard-a11y fretboard-layout fretboard-save fretboard-practice` | Keyboard-only walk + axe in Manual; 320 pt no page overflow and 44-pt targets; leave guard; offline session |

## 3. Scenario walk-through (what the browser specs automate)

Start the app (`mix phx.server`), sign in, open an exercise, find the Fretboard section.

1. **Draw (US1).** Choose *Manual*: "Note" is pressed, Start is unavailable with "Choose a scale or
   chord first", Clear is disabled. Pick *Root*, click string 6 fret 5; pick *Third*, click string 5
   fret 4: two marks whose texts are the intervals from the default root C (`6` and `♭2`); set the
   root to A and they read `1` and `3`. Legend lists Root
   and Third. Click the root again with *Third* selected: it becomes a third. Click it once more:
   removed, the count drops.
2. **Strings and mirror (US1-6/7).** Turn string 6 off: its row fades, the mark disappears, the count
   drops; turn it on: the mark returns. Mirror: fret 0 is on the right and Left/Right arrows swap.
3. **Name and save (US2).** Type "Lick 1 — Am": status "In the session it shows as: Lick 1 — Am ·
   2 notes". Paste 70 characters: the field keeps 60. Leave without saving: the unsaved-changes
   confirmation appears. Save, reload: Manual, both marks and the name are back.
4. **Start (US3).** Choose *Scale*, A, Minor pentatonic, then *Manual*, then *Start from current
   scale/chord*: the confirmation states the number of marks; confirm. Every scale position is
   marked, every A as root, the root is A, and the name is kept (or "A Minor pentatonic" when it was
   empty). Pick *Highlight*, click string 3 fret 7: the count is the scale count (the position was
   already marked, so it is replaced) and the scale marks remain. Change to *Chord or arpeggio*,
   back to *Manual*, Start again: the chord's positions are converted.
5. **Clear (US4).** Press *Clear the fretboard*: empty board, "no notes marked", empty legend; the
   name and root are kept; the action is announced; Clear is disabled.
6. **Tuning (US5).** With marks, change the tuning to Half-step down: the warning mentions the
   fretboard; Cancel keeps everything; confirm keeps every mark on its string and fret, string names
   and note texts change. With no marks and no tablature notes: no warning.
7. **Practice (US2-4/6).** Add the exercise to today's plan with the "Fretboard & scales" tool on and
   open the session: the panel shows "Lick 1 — Am · N notes", the cropped frets (at least five) and
   "Frets {from}–{to}"; go offline and move between blocks: it still draws. With no marks: the
   no-diagram notice.
8. **Copy (US2-7).** Copy a plan containing the exercise: the copy has the same marks and name;
   editing one leaves the other unchanged.

## 4. Pre-merge manual verification (operator, not tasks)

Recorded in the PR description; these need a person and are not checkbox tasks:

- Compare the Manual block with `docs/system-design/screens/exercise-editor.png` at 1440 points and
  check it at 320 points (Principle VIII); deviations recorded in `06-screens.md`.
- Compare the practice session panel with a manual drawing and its name caption with
  `docs/system-design/screens/session.png` at 1440 points and check it at 320 points with a
  60-character name (Principle VIII); deviations recorded in `06-screens.md`.
- Grayscale and light-theme check that the six mark shapes are told apart without color.
- SC-001 with a person: draw a five-mark lick, name it and save it in under 2 minutes on first use.
- Screen-reader spot check (VoiceOver or NVDA): position names and action announcements.
