# Quickstart: validate the clip recorder (044)

This guide proves the feature works end to end. The interfaces are in [contracts/](contracts/), the
state rules in [data-model.md](data-model.md), and the decisions in [research.md](research.md).

## Prerequisites

- Toolchain from `mise.toml` (Erlang 28.5, Elixir 1.20.5, Node 24.23): `mise install`.
- PostgreSQL 18 as the Compose service `db`: `docker compose up -d --wait db`. It has a `pg_isready`
  healthcheck and listens on `localhost:5432`. Use `docker compose exec db psql -U postgres` for any
  inspection.
- Dependencies: `mix deps.get`, `npm --prefix assets ci` and `npm --prefix e2e ci`
  (`@playwright/test` 1.65.2, the image's browser version).
- Database: `mix ecto.setup` (dev). The test env creates its own database.

## 1. Automated checks

| Command | Proves |
|---|---|
| `npm --prefix assets test -- recorder_model` | media-time texts ("0:42", "of 2:00", "0:00" under 1 s), limit fraction, codec choice |
| `npm --prefix assets test -- recorder_controller` | US1 (start, stop, review, keep, discard, focus change holds the take), US2 (explanation first, shared flag, Allow starts at once, no mic request without a press), US5 (limit stop with injected clock and `limitMs = 3000`, duration within 1 s: SC-006; no space, Start disabled, delete then Keep again), US6 (four errors, disconnection keeps captured audio), FR-014 interrupt, FR-007 (no pushEvent, outbox or fetch) |
| `npm --prefix assets test -- recorder_store recorder_playback` | newest first, owner and exercise scoping (FR-014c, FR-016), quota → `no_space`, one playback at a time, unplayable rows |
| `npm --prefix assets test -- format` | `formatRecordedAt` in en-US and pt-BR (FR-014d) |
| `npm --prefix assets test -- practice_session practice_render practice_engine` | well order metronome → tuner → recorder (US7), arbitration with the tuner, material paused on start, metronome notice |
| `npm --prefix assets run typecheck` | types |
| `scripts/e2e/start_prod.sh`, then `npm --prefix e2e test -- practice-recorder` | browser flows with the fake microphone (`e2e/support/microphone.ts`) and a real MediaRecorder and IndexedDB: keep two, reload, a second plan with the same exercise, delete with confirm, Escape disarm, a different account on the same browser sees nothing, shortened limit, forced quota failure |
| `npm --prefix e2e test -- practice-recorder-privacy practice-offline` | no request or socket frame carries recorder data (SC-003); record, keep, play and delete work offline |
| `npm --prefix e2e test -- practice-recorder-a11y practice-recorder-layout design-conformance-layout practice-a11y` | axe clean, `aria-pressed`, live region, focus moves, 44-point targets, 320/1440 with no overflow, stable well height, tokens only, accent-fill count per recorded deviation |
| `mix precommit` | compiles without warnings, format, full ExUnit suite (no server change expected) |
| `scripts/check.sh` | everything above in order |

Expected outcome: everything is green.

## 2. Manual walkthrough (real microphone)

1. Start the app with `docker compose up -d --wait db && mix phx.server` and sign in. In `/plan`,
   turn on the **Recorder** chip for a block, and also the Metronome and Tuner. Put the same
   exercise in a block of a second plan.
2. Clear the site data and open `/practice`. **Expect:** the recorder well after the tuner, the
   explanation and "Allow microphone", and no browser prompt yet. The tuner shows its explanation
   too.
3. Press "Allow microphone" in the recorder and grant access. **Expect:** recording starts at once,
   with "Recording", the square indicator and "0:01 of 2:00" with the bar filling. The tuner no
   longer shows its explanation.
4. Start the metronome. **Expect:** the click notice. Stop it. **Expect:** the notice goes away.
5. Press "Stop recording". **Expect:** the review player has focus. Play, pause and play again, then
   Keep. **Expect:** the row shows "Dec 14, 2026 · 7:42 PM" and "0:12", and focus is on "Start
   recording".
6. Record again, then press "Start tuner". **Expect:** the recording stops, the take is in review and
   the tuner listens. Press "Start recording" from review after Discard. **Expect:** the tuner
   returns to its compact start.
7. Play a clip, then start recording. **Expect:** the clip pauses and does not resume.
8. Reload, then open the second plan's block. **Expect:** the same list.
9. Turn off the network (DevTools → Offline), then record, keep, play and delete. **Expect:** all of
   them work.

## 3. Pre-merge manual verification (operator, before merging)

These steps are listed in `tasks.md` under "Pre-merge manual verification". Results are recorded in
the PR description.

- **Full 2:00 take on a real device** (desktop Chrome and iOS Safari). Leave a recording running.
  **Expect:** it stops by itself with "The recording stopped at 2:00", and the take plays back about
  2:00 long (within 1 s, SC-006).
- **Unplug a USB microphone mid-recording.** **Expect:** the disconnection notice, and the captured
  audio is playable.
- **Fill the storage** (DevTools → Application → Storage → simulate custom quota). **Expect:** the
  no-space alert on Keep, then delete, then Keep succeeds.
- **Compare with the picture.** Compare the recorder states with `docs/system-design/screens/states.png`
  at 1440 points and check them at 320 points, in both themes.
