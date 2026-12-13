# Quickstart: validate "Chord Editor and Box Root" (042)

This is a run and validation guide. The behavior is defined in
[contracts/contexts.md](contracts/contexts.md), [contracts/ui.md](contracts/ui.md),
[contracts/chord-theory.md](contracts/chord-theory.md) and [data-model.md](data-model.md).

## Prerequisites

- **Toolchain** from `mise.toml` (Erlang/OTP 28, Elixir 1.20, Node 24): `mise install`.
- **PostgreSQL 18** from `compose.yaml`: `docker compose up --wait db` (returns once `pg_isready`
  passes on `localhost:5432`).
- **Dependencies**: `mix deps.get`, `npm ci --prefix assets`, `npm ci --prefix e2e`
  (`@playwright/test` 1.65.2, matching the image).

## Set up

```bash
mix ecto.migrate     # adds exercises.chord_label_mode text NOT NULL DEFAULT 'notes' + check
docker compose exec db psql -U postgres -d fretmonk_dev -c "\d exercises" | grep chord_label_mode
# expected: chord_label_mode | text | not null | 'notes'::text ; check "exercises_chord_label_mode_valid"
docker compose exec db psql -U postgres -d fretmonk_dev \
  -c "SELECT chord_label_mode, count(*) FROM exercises GROUP BY 1"   # expected: only 'notes' right after migrating
docker compose exec db psql -U postgres -d fretmonk_dev \
  -c "UPDATE exercises SET chord_label_mode = 'fingers'"            # expected: ERROR, violates the check
```

Rollback check: `mix ecto.rollback` then `mix ecto.migrate`; both must succeed and stored
`chords` must be unchanged.

## Automated validation

```bash
mix test test/fretmonk/exercises/chords_test.exs test/fretmonk/exercises_test.exs \
         test/fretmonk/templates_test.exs test/fretmonk/plans_test.exs \
         test/fretmonk/plans/copy_ready_plan_test.exs test/fretmonk/publications_test.exs \
         test/fretmonk/publications/snapshot_test.exs test/fretmonk/data_export_test.exs
mix test test/fretmonk_web/live/exercise_editor_live_test.exs \
         test/fretmonk_web/live/practice_live_test.exs \
         test/fretmonk_web/exercise_components_test.exs \
         test/fretmonk_web/catalog_test.exs test/fretmonk_web/catalog_coverage_test.exs
(cd assets && npm run typecheck && npm test)
(cd e2e && npx playwright test chords templates-chords-copy design-conformance \
                               gallery-conformance-audit)
mix precommit
```

Key expectations:

- **`chords_test.exs`**: `root`+`variation` accepted for all 12 × 16 pairs; root alone, variation
  alone, `"Db"`, `"C♯"`, `"min"`, finger `"t"`, `5`, `"1"` → `:invalid`; a 041 chord without the keys
  still valid; finger `"T"` accepted.
- **`exercises_test.exs`**: default `:notes`; `"intervals"` saved; `"fingers"` submitted →
  `chords.error.label_mode`; a row loaded with an unknown raw value reads `:notes` (type `load/1`).
- **Copy paths** (templates, plans copy, gallery copy, snapshot, export): a chord with root `A`,
  variation `m7`, a `"T"` finger, and the exercise mode `intervals` arrive unchanged (FR-004).
- **Snapshot**: a publication of an exercise in `notes` mode built before this feature still
  reports no unpublished changes.
- **Vitest `music_chords.test.ts`**: every row of the acceptance table in
  [contracts/chord-theory.md](contracts/chord-theory.md) (FR-025, SC-002).
- **Vitest chord model/view/alt/editor**: auto name follows selects until typed; restore link;
  Clear keeps root and variation; notes/intervals labels with "9" for add9/9; no-root chord shows
  notes; mini size has no text; fingers row blank under open/muted; alt text with "thumb".
- **Vitest practice material**: the session control switches all boxes, starts on the block's
  mode, resets when the block is shown again, and writes nothing to storage.

## Manual walkthrough (dev)

Start the app with `iex -S mix phx.server` and sign in through the simulated Google provider.

1. **Build a chord (US1).** `/exercises/new` → Chord diagrams. Root shows C, Variation Major,
   name "C". Choose A and "Minor 7th (m7)": name becomes "Am7", up to six shapes appear. Choose the
   shape captioned "fret 5" (barre): the box fills, "5" shows left of the first row, fingers show
   under the strings, the shape button is pressed.
2. **Names.** Type "A minor seven" in the name: changing the variation no longer changes it, and
   "Back to the automatic name (Am…)" appears; choosing it restores the automatic name.
3. **Recognition (US4).** Clear (root/variation stay). Set root C / Major, draw `332010` by hand:
   the status line reads "Notes: G · C · E · recognized as C/G." and offers "Use C/G"; choosing it
   sets the name "C/G" with the automatic-name link shown.
4. **Label mode (US3).** Switch "Show inside the notes" to Intervals: the box and every card show
   1, ♭3, 5, ♭7, roots in the accent; the exercise shows unsaved changes. Save.
5. **Session (US3).** Practice the exercise: the Chords head shows the control on Intervals.
   Switch to Notes: all boxes change at once. Reload: back to Intervals. The exercise editor still
   shows Intervals (nothing written).
6. **Legacy data (US5).** Seed an exercise with a 041 chord (no root, numeric fingers) via the test
   support endpoint or `iex`; open it: it displays in notes mode with its fingers below; Edit opens
   on C major and the status line offers the recognized chord; Save succeeds.
7. **Copies (US5).** Publish the plan and copy it from the gallery as another user: the copy's
   chords keep root, variation and T; the exercise keeps Intervals.

## Pre-merge manual verification (operator, not tasks)

- Compare `/exercises/new` (chord section) with `docs/system-design/screens/exercise-editor.png`
  and `/practice` with `screens/session.png` at 1440 points; check both at 320 points, in both
  themes. Record the result in the PR description.
- Screen-reader pass (VoiceOver or NVDA) over the selects, shape buttons, label control, status
  line announcement and the box text alternative in pt-BR and en-US.
