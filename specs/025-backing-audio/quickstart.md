# Quickstart: validate backing audio by link

How to prove the feature works end to end. Companion documents:

- Server functions and link grammar table: [contracts/exercises-context.md](./contracts/exercises-context.md).
- Editor ids, events and messages: [contracts/editor-form.md](./contracts/editor-form.md).
- Session player behavior table (P1–P12): [contracts/practice-audio.md](./contracts/practice-audio.md).
- Layout and accessibility: [contracts/ui-audio.md](./contracts/ui-audio.md).
- Storage and validation: [data-model.md](./data-model.md).

## 1. Prerequisites

- **Toolchain.** `mise install` (Erlang 28.5.0.9, Elixir 1.20.5-otp-28, Node 24.23.0 from
  `mise.toml`).
- **Database.** PostgreSQL 18 as compose service `db` on `localhost:5432`:
  `docker compose up -d --wait db` returns once `pg_isready` passes. `psql`, `pg_dump`,
  `pg_restore` run via `docker compose exec db …`.
- **Dependencies.** `mix deps.get`, `npm --prefix assets ci`, `npm --prefix e2e ci`
  (`@playwright/test` pinned to 1.65.2). No new Hex or npm package.
- **Migration.** `mix ecto.migrate` creates `audio_items`. Check it is empty and constrained:

  ```bash
  docker compose exec db psql -U postgres fretmonk_dev -c "\d audio_items"
  # shows audio_items_url_format, audio_items_end_range, audio_items_kind_valid, …
  ```

## 2. Automated checks

```bash
scripts/check.sh   # format, compile --warnings-as-errors, gettext check, mix test, tsc, vitest, playwright
mix precommit      # before handing over
```

Focused runs while iterating:

| Command | Proves |
|---|---|
| `mix test test/fretmonk/exercises/audio_link_test.exs` | Every row of the link table (accepted, required, invalid, too long) and `domain/1` |
| `mix test test/fretmonk/exercises/audio_input_test.exs` | Time grammar, empty start/end, explicit `0:00`, 720:00 cap, end-after-start (incl. equal and empty start + `0:00`), name 100 limit, all errors at once |
| `mix test test/fretmonk/exercises_test.exs` | Save/reopen keeps url, times, name, kind, order (SC-003); audio-only change bumps `lock_version` and goes stale; 21 items refused; forged `http:` refused; foreign exercise not found; delete cascades; `audio_count` in lists |
| `mix test test/fretmonk/plans_test.exs test/fretmonk/plans/copy_ready_plan_test.exs` | `day_blocks` carries `audio` with `domain`; ready-plan copy copies every item, independent of the source; duplicate keeps the same exercises |
| `mix test test/fretmonk/migrations_test.exs` | Database `CHECK`s refuse bad url/kind/end/name/position rows inserted directly |
| `mix test test/fretmonk_web/live/exercise_editor_live_test.exs test/fretmonk_web/live/exercises_live_test.exs` | Add, errors, toggle, remove, limit, Save, Overwrite, recovery; material line "1 audio" / "3 audio" in EN and PT |
| `npm --prefix assets test -- audio_model audio_controller practice_material practice_mute practice_engine exercise_editor catalog` | P1–P12, summary line updates before Save, dirty check, catalog keys present in both locales |
| `npm --prefix e2e test -- audio` | Scenarios of § 3 in a real browser, plus axe and 320/1440 layout |

## 3. End-to-end scenarios (Playwright specs `e2e/tests/audio-*.spec.ts`)

Playable and failing hosts are simulated with `page.route("https://audio.fretmonk.test/**")`
(`e2e/support/audio.ts` serves a generated WAV; HTML page, 404 and abort for failures).

1. **US1 (`audio-add`).** Open an exercise, type `https://audio.fretmonk.test/track.wav`, start
   `0:30`, add: `#audio-list` has one row named "audio.fretmonk.test", type "Backing track",
   interval "from 0:30"; the form is cleared and focus is on `#audio_url`. Add with start `1:00`
   end `2:30` and a name: interval `1:00–2:30`, the name is shown. Save, reload: both rows
   identical and in order.
2. **US2 (`audio-errors`).** Submit `www.site.com/track.mp3`, then `http://site.com/a.mp3`:
   "enter a complete, secure link" under the link; valid link with start `1:30` end `0:45`:
   "the end must come after the start" under end; `2:7x` → minutes:seconds message; empty link →
   "link is required". Every time the list is unchanged and typed values stay.
3. **US3 (`audio-manage`).** Two items; toggle the first to "Reference"; Save; reload: first
   "Reference", second "Backing track". Remove the first: focus moves to the next remove button,
   status announces removal. Leaving with unsaved audio changes shows the leave dialog. With 20
   items `#add-audio` is disabled and `#audio-limit` visible.
4. **US4 (`audio-practice`).** Plan a block for today with an exercise whose audio is the WAV with
   start `0:01` end `0:03`. Open Practice: the row is selected, paused, and **no request** to the
   audio host was made. Play: it plays and pauses at the end with "Play again". Turn on the mute
   switch, play again: `data-metronome-muted="true"` while playing, `false` after. An item pointing
   at an HTML page, a 404 and an aborted request each show "Couldn't play here" and
   `#practice-audio-open` with `target="_blank"` and `rel` containing `noopener` and `noreferrer`;
   the timer keeps counting. Starting a video clip pauses the audio.
5. **US5 (`audio-summary`).** The library row and the editor summary read "2 audio" with two items
   (and "videos · audio · tablature" ordering when combined); switching the UI to Portuguese shows
   the Portuguese plural. Copy a ready-made plan whose template has two audio items (fixture): the
   copied exercise lists both.
6. **Accessibility and layout (`audio-a11y`, `audio-layout`).** axe has no violations on the editor
   and session; keyboard walk completes add/toggle/remove/play; at 320 and 1440 no horizontal
   overflow and every control ≥ 44 points.

## 4. Pre-merge manual verification (operator, not tasks)

These need a person or a real third-party host; results are recorded in the PR description.

- **Real-host timing (Principle III, SC-004).** In Chrome and Firefox, use a real public `https`
  MP3 that allows hotlinking. Set start `0:10` end `0:40`. With `localStorage["audio-player:measure"]
  = "1"` (the audio counterpart of 007's `clip-player:measure` switch, which logs
  `{event, position}` samples to the console), run 10 plays:
  record for each the position at first `playing` and at the forced pause. Pass: ≥ 95% within 1 s
  of 0:10 and 0:40. Repeat 3 runs with the tab in the background during playback.
- **Real refusals.** A web page URL, a host that refuses cross-site playback and a deleted file
  each show the notice and open in a new tab.
- **Design pictures.** Compare the editor Audio section and the session audio list with
  `docs/system-design/screens/exercise-editor.png` and `session.png` (sources
  `screens/source/Exercicio.dc.html`, `Sessao.dc.html`) at 1440 and check 320, noting the two
  documented deviations.
- **Screen reader pass.** VoiceOver or NVDA announces add, remove, type change, selection,
  playing/paused, finished and the failure notice.
