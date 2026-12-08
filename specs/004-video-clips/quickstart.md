# Quickstart: validating Video Clips in the Exercise (004-video-clips)

A run guide proving the feature works end to end. Contracts:
[exercises-context.md](./contracts/exercises-context.md),
[youtube-lookup.md](./contracts/youtube-lookup.md), [http-routes.md](./contracts/http-routes.md),
[ui-clips.md](./contracts/ui-clips.md), [observability.md](./contracts/observability.md).
Data: [data-model.md](./data-model.md). Decisions: [research.md](./research.md).

## Prerequisites

- Toolchains from `mise.toml` (`mise install`): Erlang 28.5.0.9, Elixir 1.20.5-otp-28, Node 24.23.0.
- Database: `docker compose up -d --wait db` (PostgreSQL 18 on `localhost:5432`, returns once
  `pg_isready` passes).
- Dependencies: `mix deps.get`, `npm --prefix assets ci`, `npm --prefix e2e ci` (Playwright
  1.65.2 browsers come from the image). No network access to YouTube is needed for any automated
  check (R-11).

## 1. Full automated gate

```bash
scripts/check.sh   # format, warnings-as-errors, gettext up to date, ExUnit, tsc, Vitest, Playwright
mix precommit      # before handover
```

Expected: every step exits 0.

## 2. Server checks (ExUnit)

```bash
mix test test/guitar_ritual/exercises/youtube_link_test.exs   # every accepted form → same id; every counter-example refused (SC-002)
mix test test/guitar_ritual/exercises/clip_time_test.exs      # grammar table, 720:00 boundary, format
mix test test/guitar_ritual/exercises/clip_input_test.exs     # all-errors-at-once, end-after-start only when both valid, name limit
mix test test/guitar_ritual/exercises_test.exs                # clips create/replace/order/loop, >20 refused, cascade delete, default-name rule, clip_count, ownership, stale on clip-only change
mix test test/guitar_ritual/youtube_test.exs                  # Req.Test: 200/401/403/404/400/500/timeout/transport/malformed mapping
mix test test/guitar_ritual_web/live/exercise_editor_live_test.exs   # add/refuse/remove/toggle, focus pushes, limit, lookups, recover, save/reload/overwrite with clips
mix test test/guitar_ritual_web/live/exercises_live_test.exs  # "Instructions only" / "1 video" / "3 videos", pt-BR plurals
mix test test/guitar_ritual_web/exercises_logging_test.exs    # SENTINEL clip name / id never logged
mix test test/guitar_ritual/production_build_test.exs         # /__test__/youtube/* absent in prod
```

Outcomes to look for:
- `#clip-form` submit with url `https://example.com`, start `2:7x`, end `` → three
  `.field-error`s (`#clip_url_error`, `#clip_start_error`, `#clip_end_error`), `#clip-list` unchanged,
  typed values still in the inputs, and `#exercise-status` empty (the exercise was not saved).
- Add with `youtu.be/dQw4w9WgXcQ`, end `1:00` → `#clip-list .clip-row` count 1, name "Clip 1",
  text "0:00–1:00" and "1:00"; `#clip_url` value empty.
- With 20 rows, `#add-clip[disabled]` and `#clip-limit` present; a forged `add_clip` is refused.
- Save, then `Repo.all(VideoClip)` shows positions 0..n-1, `loop` as toggled; no `url` column exists.
- Second editor saves clip-only change → first editor's save opens `#stale-exercise-dialog`.
- Lookup stub answering after `lookup_timeout` → row `data-status="unknown"`, no `.clip-unavailable`.

## 3. Client checks (Vitest)

```bash
npm --prefix assets test -- exercise_editor   # dirty on add/remove/toggle and clean after toggling back; material count text from data-material-counts; clip-form offline interception
npm --prefix assets test -- video_clips       # clip:focus / clip:focus_invalid handling
npm --prefix assets run typecheck
```

## 4. Browser scenarios (Playwright, `e2e/tests/clips-*.spec.ts`)

```bash
npm --prefix e2e test -- clips
```

| Spec | Proves |
|---|---|
| `clips-add.spec.ts` | US1 1–7: add with each link form, default names, typed name, same video twice, form cleared; Enter in the link field adds and does **not** save the exercise; save + reload keeps everything (SC-006); add under 1 s (SC-004) |
| `clips-errors.spec.ts` | US2 1–7: each message next to its field, several at once, values kept, focus on first invalid |
| `clips-loop-remove.spec.ts` | US3 1–5: loop off by default, toggled state persisted, remove keeps order, focus after remove, number not reused while shown |
| `clips-availability.spec.ts` | US4 1–4 with ids `unavail0001`, `missing0001`, `slowvid0001`, `brokenx0001`: clip added immediately, "Unavailable" + Open on YouTube (new tab, editor intact) + Remove; slow → unknown within 3 s, add not delayed |
| `clips-summary.spec.ts` | US5 1–6: summary updates on add/remove before save; library "2 videos" / "Instructions only"; PT and EN |
| `clips-leave.spec.ts` | add/remove/toggle triggers the leave dialog; typing in clip fields only does not; other-tab stale + Overwrite replaces clip list; offline add shows `#clip-alert` message and keeps typing |
| `clips-a11y.spec.ts` | ui-clips § 5: axe at 320/1920 px on all states, keyboard-only walk, 44 px targets, forced-colors "Unavailable" |

## 5. Manual smoke (dev server, real YouTube)

```bash
docker compose up -d --wait db && mix ecto.migrate && mix phx.server
```

Sign in (simulated Google), open an exercise, add a public video link with 2:15–3:00 →
thumbnail, title and "Clip 1"; add a private/removed video → "Unavailable" with both actions;
disconnect the network, add → clip appears in the unknown state within 3 s. Save, reopen, check
the library reads "2 videos".

## 6. Database checks

```bash
docker compose exec db psql -U postgres -d guitar_ritual_dev -c '\d video_clips'
```

Expected: the six constraints of data-model § 1 and `ON DELETE CASCADE` on `exercise_id`.
Inserting a 21st clip (`position = 20`) or `end_seconds <= start_seconds` by hand fails.
Backup/restore scripts are unchanged; a `pg_dump`/`pg_restore` round trip (via
`docker compose exec db`) carries the new table.
