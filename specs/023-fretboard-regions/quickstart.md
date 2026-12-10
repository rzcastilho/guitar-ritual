# Quickstart: validate fretboard regions

How to prove the feature works end to end. Companion documents:

- Region controls and display ids: [contracts/ui-region.md](./contracts/ui-region.md).
- Theory/model functions and their case tables: [contracts/theory-and-model.md](./contracts/theory-and-model.md).
- Form value, server acceptance, payload: [contracts/stored-config.md](./contracts/stored-config.md).
- Storage, validation and transitions: [data-model.md](./data-model.md).

## 1. Prerequisites

- **Toolchain.** `mise install` (Erlang 28.5.0.9, Elixir 1.20.5-otp-28, Node 24.23.0 from
  `mise.toml`).
- **Database.** PostgreSQL 18 as compose service `db` on `localhost:5432`:
  `docker compose up -d --wait db` returns once the `pg_isready` healthcheck passes. `psql`,
  `pg_dump` and `pg_restore` run via `docker compose exec db …`.
- **Dependencies.** `mix deps.get`, `npm --prefix assets ci`, `npm --prefix e2e ci`
  (`@playwright/test` pinned to the image's 1.65.2). No new Hex or npm package.
- **Migration.** `mix ecto.migrate` runs `add_region_to_exercise_fretboards`. Every existing
  diagram now has the Whole neck region:

  ```bash
  docker compose exec db psql -U postgres fretmonk_dev -c \
    "SELECT count(*) FILTER (WHERE fretboard IS NOT NULL AND NOT fretboard ? 'region') FROM exercises;"
  # 0
  ```

  Rollback check: `mix ecto.rollback --step 1` removes the key; `mix ecto.migrate` restores it.

## 2. Automated checks

```bash
scripts/check.sh   # format, compile --warnings-as-errors, gettext check, mix test, tsc, vitest, playwright
mix precommit      # before handing over
```

Focused runs while iterating:

| Command | Proves |
|---|---|
| `mix test test/fretmonk/exercises/fretboard_test.exs` | Every refusal of stored-config § 2; absent region → default; non-applicable values stored as given; `manual` still refused |
| `mix test test/fretmonk/migrations_test.exs` | Backfill adds the default region only to non-NULL diagrams; `lock_version` untouched; rollback removes it |
| `mix test test/fretmonk_web/live/exercise_editor_live_test.exs` | Save with a region → reopen restores it; forged invalid region → `#fretboard-error` |
| `mix test test/fretmonk/plans_test.exs` | Copy carries the region; editing the copy leaves the source unchanged; `day_blocks` payload includes `region` |
| `npm --prefix assets test -- music_theory` | CAGED and NPS fixed cases and both SC-001 sweeps |
| `npm --prefix assets test -- fretboard_model` | Fret bound rule, position clamp, every fallback row, dirty after fallback |
| `npm --prefix assets test -- fretboard_view fretboard_editor` | `data-outside`, status suffix, hint, notice, NPS `aria-disabled` name, typed-input clamping |
| `npm --prefix assets test -- practice_engine catalog` | Session crop of a region; empty-region notice; EN/PT key parity |
| `npm --prefix e2e test -- fretboard-region` | User stories 1–4 in a real browser |
| `npm --prefix e2e test -- fretboard-a11y fretboard-layout` | Keyboard walk and axe with each region; 320 pt no page overflow; 44-pt targets |

## 3. Scenario walk-through (what the browser specs automate)

Start the app (`mix phx.server`), sign in, open an exercise, set the fretboard mode to Scale.

1. **Fret range (US1).** Root C, Major. Pick *Fret range*: inputs read 0 and 17, the board is
   unchanged. Set first 5, last 8: only frets 5–8 hold notes, frets outside are dimmed, the status
   line ends "· Frets 5–8". Set first 10 then last 7: both read 7. Type 25 in last: it becomes 17;
   type 3.5: it reverts.
2. **CAGED (US2).** Root G, Major, *CAGED*, shape E: "Frets 3–7". Change root to A: "Frets 5–9".
   Switch the tablature tuning to Half-step down (confirm the warning): root G shape E → "Frets 4–8".
   In Chord mode, CAGED follows the chord root.
3. **Notes per string (US3).** A natural minor, *3 notes per string*, position 1: each string has
   three notes. F melodic minor position 7: pattern starts at fret 12, status "Frets 11–17". Minor
   pentatonic at position 4 → switch to Blues: region becomes Whole neck and the notice appears.
   In Chord mode the option reads as unavailable with its reason.
4. **Save and practice (US4).** Save CAGED shape A on A minor, reload: region restored. Change the
   region and navigate away: the unsaved-changes confirmation appears. Add the exercise to a day's
   session, open practice, turn on *Fretboard & scales*: the board is cropped and states
   "Frets {from}–{to}"; go offline (devtools) and switch blocks: the diagram still draws.
5. **Keyboard (US5).** Tab through region segmented → steppers or shape chips → strings with
   visible focus; a screen reader announces the hint and the fallback notice.

## 4. Pre-merge manual verification (operator, not tasks)

- Compare the region block of the exercise editor with `docs/system-design/screens/exercise-editor.png`
  at 1440 pt and check it at 320 pt (Principle VIII); record the result in the PR description.
- Judge that dimmed out-of-region frets stay distinguishable in grayscale and in the light theme.
- SC-002 with a person: first-time crop of a scale to a CAGED shape in under 30 seconds.
- Screen reader spot check (VoiceOver or NVDA) of the fallback notice and the unavailable option.
