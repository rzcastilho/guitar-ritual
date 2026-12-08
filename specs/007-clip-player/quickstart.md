# Quickstart: validating the Video Clip Player (007-clip-player)

A run guide proving the feature works end to end. Contracts:
[practice-protocol-delta.md](./contracts/practice-protocol-delta.md),
[clip-player-module.md](./contracts/clip-player-module.md),
[ui-clip-player.md](./contracts/ui-clip-player.md). Data: [data-model.md](./data-model.md).
Decisions: [research.md](./research.md).

## Prerequisites

- Toolchains from `mise.toml` (`mise install`): Erlang 28.5.0.9, Elixir 1.20.5-otp-28, Node 24.23.0.
- Database: `docker compose up -d --wait db` (PostgreSQL 18 on `localhost:5432`; returns once
  `pg_isready` passes). Inspect clips with
  `docker compose exec db psql -U postgres guitar_ritual_dev -c 'select name, video_id, start_seconds, end_seconds, loop from video_clips order by exercise_id, position'`.
- Dependencies: `mix deps.get`, `npm --prefix assets ci`, `npm --prefix e2e ci` (Playwright 1.65.2
  browsers come from the image). No new packages, no migration (R-18).

## 1. Full automated gate

```bash
scripts/check.sh   # format, warnings-as-errors, gettext up to date, ExUnit, tsc, Vitest, Playwright
mix precommit      # before handover (`MIX_ENV=test mix precommit` if MIX_ENV is set to dev and port 4000 is busy)
```

Expected: every step exits 0.

## 2. Server checks (ExUnit)

```bash
mix test test/guitar_ritual/plans_test.exs                       # day_blocks returns clips in position order, [] when none, keys exact
mix test test/guitar_ritual/plans/ownership_test.exs             # no foreign clips in day_blocks
mix test test/guitar_ritual_web/live/practice_live_test.exs      # load / load_day replies carry clips
mix test test/guitar_ritual_web/live/exercise_editor_live_test.exs  # #clip-preview-<key> per row, #clip-preview phx-update=ignore, no server event
mix test test/guitar_ritual_web/catalog_coverage_test.exs        # clip.preview* Gettext + clip_player.* client keys present
```

Expected: pass; the payload never includes another user's clips.

## 3. Client checks (Vitest, simulated player + clock — FR-018)

```bash
npm --prefix assets test -- clip_model clip_controller youtube_api practice_material clip_preview practice_engine
```

Expected outcomes (all limits ≤ 1 s):

- `clip_model`: the acceptance table of clip-player-module.md (2:15–2:45 → `0:12 / 0:30`;
  `watchUrl` → `…&t=135s`).
- `clip_controller` with `FakeVideo`: start within 1 s; loop at 2:45 returns to 2:15 ±1 s and keeps
  playing; loop off pauses ≤ 1 s after the end in `finished` with "Play again"; 1:00–20:00 on a
  3:30 video ends at 3:30; seek past end / before start; hidden tab then visible past end → end
  behavior at once; error 100/101/150/2 → unavailable, 5 / script error / offline / 10 s → load
  failure; Try again reloads; unavailable speeds disabled; loop override reset on re-select; rate
  kept across clips, reset per block; no `fetch`/`pushEvent` calls.
- `practice_material` / `practice_engine`: section only for blocks with clips; first clip cued
  paused; timer start/pause does not re-create the player host; block switch and summary stop
  playback; no `io.push` on focus change.
- `clip_preview`: values read from the row (including unchecked loop and unsaved clip); removing
  the row closes the player; `isDirty()` stays false.

## 4. Browser checks (Playwright, `MIX_ENV=e2e`, fake IFrame API via `page.route`)

```bash
npm --prefix e2e test -- practice-clips practice-clips-failures practice-clips-reopen practice-clips-a11y clips-preview
```

| Spec | Proves |
|---|---|
| `practice-clips.spec.ts` | US1, US2, US3: list, first clip cued, play, pick → plays, loop 2:15–2:45, speed, back to start, `0:12 / 0:30`, Open on YouTube popup URL + session paused; block switch stops; summary hides |
| `practice-clips-failures.spec.ts` | US5: `removed0001`/`noembed0001` unavailable message; `route.abort()` and never-fulfilled script → couldn't load ≤ 10 s with Try again; timer runs and block completes meanwhile (SC-003, SC-004); short video end |
| `practice-clips-reopen.spec.ts` | US6: edit/remove clips in a second page, reload Practice → updated; no `live` event on focus change |
| `practice-clips-a11y.spec.ts` | axe at 320/1280/1920 px, PT + EN (shipped catalogs), keyboard-only walk, 44 px targets, 20 clips at 320 px, reduced motion |
| `clips-preview.spec.ts` | US4: no player request before Preview; preview unsaved clip and toggled loop; controls don't mark unsaved; remove closes; exercise loop still stored value (SC-005) |

## 5. Real-platform timing measurement (Principle III, FR-018 — before merge)

Needs internet access to YouTube; run on a developer machine (not in CI):

```bash
mix phx.server   # dev, http://localhost:4000
REAL_YOUTUBE=1 npm --prefix e2e test -- clip-player-real   # 10 starts, 10 stops, 10 loops at 1× and 0.5×
```

Manual equivalent: create an exercise with a clip on a public embeddable video, 2:15–2:45, loop
on; add it to today's plan; in the browser console run
`localStorage["clip-player:measure"]="1"` and reload Practice; play 10 times (start), let it loop
10 times, turn loop off and let it finish 10 times; read `window.__clipPlayerSamples`.

Expected: every `|position − limit| ≤ 1.0 s`. Record date, browser, video id and max deviation
for start/stop/loop in `docs/operations/performance-log.md`.

## 6. Manual walkthrough (5 minutes)

1. Exercises → open an exercise → add clip `https://youtu.be/dQw4w9WgXcQ` 2:15–2:45, loop on →
   press **Preview** → plays 2:15–2:45 and loops; toggle the player's loop → the editor's
   "Loop clip" checkbox is unchanged and the preview itself flags no unsaved change. Save.
2. Plan → put the exercise on today → Practice → the block shows "Videos" with the clip cued at
   `0:00 / 0:30`; timer starts immediately even before the video shows.
3. Play → loops at 2:45; 0.5× → slower; loop off → stops at 2:45 with **Play again**.
4. **Open on YouTube** → new tab at `&t=135s`; session paused, same block.
5. Go offline (devtools) → reload is not needed; select another block with clips → "couldn't
   load" with **Try again**; timer and **Complete** still work.
