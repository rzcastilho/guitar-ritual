# Quickstart: validating Metronome and Clean Tempo (008)

Run guide proving the feature end to end. Contracts:
[practice-protocol-delta.md](./contracts/practice-protocol-delta.md),
[practice-context-delta.md](./contracts/practice-context-delta.md),
[metronome-module.md](./contracts/metronome-module.md),
[ui-metronome.md](./contracts/ui-metronome.md). Data: [data-model.md](./data-model.md).
Decisions: [research.md](./research.md).

## Prerequisites

- Toolchains from `mise.toml` (`mise install`): Erlang 28.5.0.9, Elixir 1.20.5-otp-28, Node 24.23.0.
- Database: `docker compose up -d --wait db` (PostgreSQL 18 on `localhost:5432`, returns once
  `pg_isready` passes), then `mix ecto.migrate` (one new migration). Inspect entries with
  `docker compose exec db psql -U postgres guitar_ritual_dev -c 'select exercise_name, bpm, logged_at, deleted_at, exercise_id is null as unlinked from practice_tempo_entries order by logged_at'`.
- Dependencies: `mix deps.get`, `npm --prefix assets ci`, `npm --prefix e2e ci` (Playwright 1.65.2
  browsers from the image). No new packages.

## 1. Full automated gate

```bash
scripts/check.sh   # format, warnings-as-errors, gettext, ExUnit, tsc, Vitest, Playwright
mix precommit      # before handover
```

Expected: every step exits 0.

## 2. Server checks (ExUnit)

```bash
mix test test/guitar_ritual/practice/tempo_entries_test.exs   # log/delete idempotency, tombstone, late log, window, ordering
mix test test/guitar_ritual/practice/ownership_test.exs       # foreign exercise → unlinked; foreign entry delete → ok (same as unknown id); reads scoped
mix test test/guitar_ritual/practice/constraints_test.exs     # bpm range, logged_at floor, name length
mix test test/guitar_ritual/exercises_test.exs                # delete_exercise freezes name, unlinks, keeps entries
mix test test/guitar_ritual/plans_test.exs                    # day_blocks has start_bpm/target_bpm
mix test test/guitar_ritual_web/controllers/practice_fact_controller_test.exs  # 200 ok/duplicate, 422 entry, 503
mix test test/guitar_ritual_web/live/practice_live_test.exs   # load/load_day carry tempo_entries
mix test test/guitar_ritual_web/practice_logging_test.exs     # no entry payload in logs
```

Expected: sending the same `tempo_logged` twice stores one row; `tempo_deleted` before
`tempo_logged` leaves one deleted row; a 23:59 log the day before is outside `ofDay` but inside the
window.

## 3. Client checks (Vitest, simulated audio clock)

```bash
npm --prefix assets test -- practice_metronome practice_tempo practice_tempo_log practice_outbox practice_engine practice_mute
```

| Suite | Proves |
|---|---|
| `practice_metronome.test.ts` | 40/120/240 bpm × 600 s: every interval within 5 ms, drift < 1 click, hidden period (75 s horizon, 60 s driver gaps), tempo change at next click, signature at next measure, accent on beat 1, mute keeps grid, blocked audio → visual clock (FR-005–FR-009, FR-012, SC-001, SC-003) |
| `practice_tempo.test.ts` | steps and clamps (238+5=240, 42−5=40), tap 500 ms → 120, single tap → none, > 2 s gap resets, clamp outside range (FR-002, FR-003) |
| `practice_tempo_log.test.ts` | last entry by `logged_at` + local seq, pending included, above-target used as is, delete makes the previous last, `ofDay` by zone, guard 1 s (FR-010, FR-017, FR-019, FR-020) |
| `practice_outbox.test.ts` | `tempo_*` never coalesced, `withdraw` removes unsent log under the lock, queues delete when in flight, `pendingEntryIds` (FR-018, FR-019) |
| `practice_engine.test.ts` | first block off, kept on across metronome blocks, stops on non-metronome block, re-derives tempo on focus only, origin/target text, list/summary rendering, focus after delete, mute on clip `playing` (US1–US4) |
| `practice_mute.test.ts` | preference per owner, default off, storage failure tolerated (FR-013) |

## 4. Browser checks (Playwright against the `MIX_ENV=e2e` build)

```bash
npm --prefix e2e test -- tests/practice-metronome.spec.ts          # US1: controls, steps, tap, signature, timer independence, indicator text
npm --prefix e2e test -- tests/practice-tempo-origin.spec.ts       # US2: 92 from last entry + date + target; 80 from block; switch blocks on/off
npm --prefix e2e test -- tests/practice-tempo-log.spec.ts          # US3: log 80/85/90 from two blocks, delete 85, reload, summary lines
npm --prefix e2e test -- tests/practice-metronome-mute.spec.ts     # US4: fake YouTube player plays → clicks muted, indicator continues; pause → resume
npm --prefix e2e test -- tests/practice-tempo-offline.spec.ts      # US5: setOffline, log 2 + delete 1 (pending text), reconnect → server list exact
npm --prefix e2e test -- tests/practice-tempo-two-tabs.spec.ts     # US5-4: two pages, each logs, one deletes, reload both → each once
npm --prefix e2e test -- tests/practice-metronome-a11y.spec.ts     # axe at 320 and 1920 px, keyboard-only walk, reduced motion, PT and EN
npm --prefix e2e test -- tests/practice-metronome-timing.spec.ts   # @timing: 60 s at 120 bpm, part hidden, ≤ 5 ms intervals, indicator ≤ 20 ms
```

(`e2e/playwright.config.ts` starts the `MIX_ENV=e2e` server through `scripts/e2e/start_prod.sh`.)

Expected: all pass; `/__test__/practice/tempo-entries` shows every entry exactly once.

## 5. Manual walkthrough (dev server, `mix phx.server`)

1. Seed a plan with a block whose tools include the metronome (Plan screen → block → tools →
   Metronome), start 80, target 120. Open `/practice`.
2. Metronome shows "Block's starting tempo", 80 bpm, "Target: 120 bpm", state off. Press Turn on →
   clicks with an accented first beat, indicator marks 1–4.
3. Press +5, −1, Tap ×4 at a steady pace, pick 3/4 → changes at next click / next measure.
4. Press Log clean tempo → entry appears at the end with date/time; press it twice quickly → one entry.
5. Delete it → gone, focus on Log button; reload → still gone.
6. DevTools offline → log two, delete one → "pending" text; online → markers clear;
   `psql` query above shows one active + one deleted row.
7. Turn on "Mute while a video plays", play a clip → silence, indicator continues; pause → clicks
   resume on the beat.

## 6. Documented timing measurement (Principle III, before merge)

1. Build and run the production release locally (`scripts/e2e/start_prod.sh`, as in 006 § 5) on a real
   laptop; open a metronome block, 120 bpm, 4/4, Turn on.
2. Record the device audio output for 10 minutes (OS loopback, e.g. BlackHole/PipeWire monitor, or
   an external recorder near the speaker), with: minutes 0–3 tab visible; 3–8 another tab in front
   (tab hidden); 8–10 a clip playing in the block (mute option off).
3. Run `node e2e/support/onsets.ts <recording.wav> --bpm 120` (onset detection by energy threshold):
   prints max |interval − 500 ms| and total drift vs. the ideal grid.
4. Pass: max deviation ≤ 5 ms (excluding recorder jitter, documented), drift < 500 ms. Repeat at 40
   and 240 bpm (2 minutes each). Append one row per run to `docs/operations/performance-log.md`
   (date UTC, build sha, browser/OS, bpm, max deviation, drift, indicator check outcome).
5. Indicator ≤ 20 ms: record the screen at 240 fps with sound (phone slow-motion) for 30 s; count
   frames between mark change and click onset; record the max in the same row.
