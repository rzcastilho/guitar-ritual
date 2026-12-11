# Quickstart: validate the fretboard diagram

How to prove the feature works end to end. Companion documents:

- Ids and states: [contracts/ui-fretboard.md](./contracts/ui-fretboard.md).
- Form value, events and tuning: [contracts/editor-form.md](./contracts/editor-form.md).
- Practice reply and tool tab: [contracts/practice-payload.md](./contracts/practice-payload.md).
- Theory and model tables: [contracts/theory-and-model.md](./contracts/theory-and-model.md).
- Server functions: [contracts/exercises-context.md](./contracts/exercises-context.md).
- Storage and validation: [data-model.md](./data-model.md).

## 1. Prerequisites

- **Toolchain.** `mise install` (Erlang 28.5.0.9, Elixir 1.20.5-otp-28, Node 24.23.0 from
  `mise.toml`).
- **Database.** PostgreSQL 18 as compose service `db` on `localhost:5432`:
  `docker compose up -d --wait db` returns once `pg_isready` passes. `psql`, `pg_dump`,
  `pg_restore` run via `docker compose exec db …`.
- **Dependencies.** `mix deps.get`, `npm --prefix assets ci`, `npm --prefix e2e ci`
  (`@playwright/test` pinned to 1.65.2).
- **Migration.** `mix ecto.migrate` adds `exercises.fretboard`. Check existing rows are Blank:

  ```bash
  docker compose exec db psql -U postgres fretmonk_dev -c \
    "SELECT count(*) FILTER (WHERE fretboard IS NOT NULL) FROM exercises;"
  # 0
  ```

## 2. Automated checks

```bash
scripts/check.sh   # format, compile --warnings-as-errors, gettext check, mix test, tsc, vitest, playwright
mix precommit      # before handing over
```

Focused runs while iterating:

| Command | Proves |
|---|---|
| `mix test test/fretmonk/exercises/fretboard_test.exs` | Unknown mode/root/scale/chord/interval/label, 5 or 7 strings, `region`/`caged`/`manual` keys and a `"none"` label are refused; normalization (extras in base dropped, hidden highlights dropped, root added) and idempotence; ids match `formulas.json` |
| `mix test test/fretmonk/exercises_test.exs` | Diagram-only save bumps `lock_version` and goes stale in a second tab; invalid diagram stores nothing; `"blank"` removes it; `has_fretboard` in the list; foreign exercise not found |
| `mix test test/fretmonk/plans_test.exs test/fretmonk/gallery_test.exs` | `day_blocks` gives `fretboard` nil or map with `tuning`; copy carries the full configuration and stays independent; `set_tool` accepts `fretboard_scales`, still refuses `tuner` |
| `mix test test/fretmonk_web/live/exercise_editor_live_test.exs test/fretmonk_web/live/exercises_live_test.exs` | Section renders with `#fretboard-editor`; save persists and pushes `fretboard:stored`; forged value shows `#fretboard-error`; recovery; material text "· fretboard" |
| `npm --prefix assets test -- music_theory fretboard` | The tables in contracts/theory-and-model.md, including the exhaustive SC-001 sweep (12×12 scales + 12×16 chords × 3 tunings) |
| `npm --prefix assets test -- tablature_editor exercise_editor practice_session practice_engine` | Tuning confirm with fretboard only/both; dirty by value; `toolTabs` offers the fretboard; panel and notice |
| `npm --prefix e2e test -- fretboard` | The scenarios of § 3 in a real browser, plus axe and 320/1440 layout |

## 3. End-to-end scenarios (Playwright specs `e2e/tests/fretboard-*.spec.ts`)

1. **US1 / US2 (`fretboard-editor`).** Open `/exercises/new`, name it, pick **Scale** in
   `#fretboard-mode`: C major appears, status "In the session it shows as: C Major (Ionian) · N
   notes". Pick root A and Minor pentatonic, press `#quick-thirds`: every C position shows "♭3" with
   `data-family="third"`. Pick Chord → Diminished: `#quick-add-seventh` adds ♭7. Pick dim7:
   no add-seventh chip. Pick **Scale + chord**: scale-only positions have `data-kind="scale"`.
2. **US3.** Turn strings off one by one: count drops; with all off, status "no notes marked" and the
   empty board stays. Switch `#fretboard-label` to Note name: texts are sharps (C♯ never D♭).
   Toggle `#fretboard-mirror`: fret 0 is rightmost.
3. **US4 (`fretboard-save`).** Configure layers + extras + highlights + 2 strings off + note names +
   mirror; Save; reload: every control restored (the spec starts with the layers controls in US4;
   extras, highlights, strings, note text and mirror are added once US2 and US3 exist, T063). Change something and navigate away: leave guard.
   Set Blank, Save: library row no longer says "fretboard".
4. **Tuning.** With a diagram and no tablature notes, choose Drop D: the warning names the
   fretboard; Cancel keeps Standard; Continue recomputes (string 6 open = D).
5. **US5 (`fretboard-practice`).** On the Plan screen, select a block and press `#block-fretboard`;
   reload: still pressed. Start the session: the "Fretboard & scales" tab shows
   `#practice-fretboard` with "Frets 0–17". Switch the diagram to chord C major with only string 1 on (frets 0, 3, 8, 12, 15; added once the US3 string toggle exists, T063): it states
   "Frets 0–15" (the widening cases 5–8 → 5–9 and 15–16 → 13–17 are unreachable from a real
   diagram and are covered by the `crop` Vitest table). Go offline (`context.setOffline(true)`), switch blocks and back: diagram unchanged,
   no request. A block whose exercise is Blank shows `#practice-fretboard-empty` with the edit link.
6. **US6 (`fretboard-a11y`).** Keyboard only: Tab reaches every control; arrows on
   `#fretboard-board` move the focus and `aria-activedescendant` names "String G, fret 2, A, root";
   axe has no violations in editor and session; at 320 wide the page has no horizontal overflow and
   the board and grid scroll in their boxes; targets ≥ 44 (grid buttons included, positions exempt).
7. **Copy.** Covered at domain level (team templates carry no diagram): ExUnit copy test with a
   source given a diagram.

## 4. Pre-merge manual verification (operator, not a task)

- Compare the editor fretboard section and the session tool panel with
  `docs/system-design/screens/exercise-editor.png` and `session.png` at 1440 wide, and check at
  320 wide; record the result in the PR description.
- Grayscale legibility check of a layers diagram (SC-004) by eye.
- SC-002 (pentatonic with thirds in under a minute on first use) with one person, recorded in the PR.
