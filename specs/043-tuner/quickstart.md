# Quickstart: validate the tuner (043)

A run guide that proves the feature end to end. Interfaces are in [contracts/](contracts/), state
rules in [data-model.md](data-model.md), decisions in [research.md](research.md).

## Prerequisites

- Toolchain from `mise.toml` (Erlang 28, Elixir 1.20, Node 24): `mise install`.
- PostgreSQL 18 as the Compose service `db`: `docker compose up -d --wait db`
  (`pg_isready` healthcheck; listens on `localhost:5432`).
- Dependencies: `mix deps.get`, `npm --prefix assets ci`, `npm --prefix e2e ci`
  (`@playwright/test` 1.65.2, the image's browser version).
- Database: `mix ecto.setup` (dev) — the test env creates its own database on `mix test`.

## 1. Automated checks

| Command | Proves |
|---|---|
| `MIX_ENV=test mix test test/fretmonk/plans_test.exs` | the `load` reply carries `tuning` for an exercise with no tablature and no fretboard ([practice-payload.md](contracts/practice-payload.md)) |
| `npm --prefix assets test -- music_theory` | string targets, flat/sharp spelling, `midiFrequency`/`nearestMidi` |
| `npm --prefix assets test -- tuner_pitch` | SC-001/FR-009: 18 targets × {0, ±10, ±25} cents × 44.1/48 kHz, error < 3 cents; 1-cent resolution; SC-006 noise ≥ 95 % rejected; 70–1,000 Hz range |
| `npm --prefix assets test -- tuner_latency` | SC-002/FR-010: first reading from ≤ 200 ms of audio after onset |
| `npm --prefix assets test -- tuner_model` | US1-1…7, US3-1…6: note, cents, status text, needle clamp, string toggle, 1 s clear |
| `npm --prefix assets test -- tuner_controller` | US2, US4: explanation flag, no mic request before a press, error classification, disconnection, ambient notice, stop on focus change |
| `npm --prefix assets test -- practice_session practice_render practice_engine` | tuner well order and presence (US5), engine wiring |
| `npm --prefix assets run typecheck` | types |
| `scripts/e2e/start_prod.sh` then `npm --prefix e2e test -- practice-tuner` | browser flows with the fake microphone (`e2e/support/microphone.ts`) |
| `npm --prefix e2e test -- design-conformance-layout practice-a11y` | `/practice` with a tuner block: tokens, 44-point targets, no overflow at 320, axe clean, accent-fill count per recorded deviation |
| `mix precommit` | compile without warnings, gettext up to date, format, full ExUnit suite |
| `scripts/check.sh` | everything above in order |

Expected outcome: all green.

## 2. Manual walkthrough (real microphone)

1. `docker compose up -d --wait db && mix phx.server`; sign in; open `/plan`, edit a block, turn on
   the **Tuner** chip (and the Metronome); use an exercise in **Drop D** for a second block.
2. Clear site data (or remove `localStorage["fretmonk:tuner:explained"]`), open `/practice`.
   **Expect:** the tuner well after the metronome, explanation + "Allow microphone", and no browser
   microphone prompt yet (US2-1).
3. Press "Allow microphone", accept the prompt, play nothing. **Expect:** "—" and "Play one string at
   a time" (US1-5). Pluck the low E: note, frequency, needle and status appear almost immediately;
   after the sound decays for 1 s the display clears (US1-6).
4. Tune a string to center: check icon + "In tune" in the success color (US1-2).
5. Choose string 6 on the Drop D block: chip reads D; playing the open A string shows note A with
   the needle pinned right and the full amount in text (US3-1, edge case). Press the chip again:
   chromatic mode (US3-4).
6. Start the metronome while the tuner listens: ambient notice appears; stop it: notice goes
   (US4-6).
7. Move to the next block: listening stops, the browser's recording indicator turns off (US2-4).
8. Reload: "Start tuner" shows, no explanation (US2-3). Block the microphone in site settings and
   press it: denied message + "Try again"; the timer and metronome still work (US4-1).
9. Unplug a USB microphone while listening: start state with the disconnection message; no restart
   (US4-7).
10. DevTools → Network offline after the session loaded: the tuner still starts and reads
    (FR-016). The Network panel shows no request while tuning (SC-005).

## 3. Pre-merge manual verification (operator)

- Real-device latency: pluck → visible reading under 200 ms, filmed at 240 fps on one desktop and
  one phone; record in the PR description.
- Real-guitar accuracy spot check against a reference tuner on all six strings in standard tuning.
- Picture comparison of `/practice` with a tuner block at 1440 and 320 points against
  `session.png` and `states.png`, both themes.
