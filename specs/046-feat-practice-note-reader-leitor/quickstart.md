# Quickstart: Note Reader validation

Runnable scenarios that prove the feature end to end. Interfaces: [contracts/](contracts/). Data and
rules: [data-model.md](data-model.md).

## 1. Prerequisites

```bash
mise install                      # Elixir 1.20 / OTP 28, Node 24 (mise.toml)
docker compose up --wait db       # PostgreSQL 18 on localhost:5432, healthy
mix setup                         # deps, database, migrations (includes allow_note_reader_tool)
npm --prefix assets ci
npm --prefix e2e ci               # @playwright/test 1.65.2
```

Check the migration applied:

```bash
docker compose exec db psql -U postgres -d fretmonk_dev -c \
  "SELECT pg_get_constraintdef(oid) FROM pg_constraint WHERE conname = 'plan_blocks_tools_valid';"
# expected: CHECK ((tools <@ ARRAY['metronome', 'tuner', 'fretboard_scales', 'recorder', 'note_reader']...))
```

## 2. Automated checks

| What | Command | Expected |
|---|---|---|
| Tool value, set_tool, copy, duplicate, export, publication drop | `mix test test/fretmonk/plans/tool_test.exs test/fretmonk/plans_test.exs test/fretmonk/publications/snapshot_test.exs test/fretmonk/data_export_test.exs` | green; `note_reader` settable, copied, exported, absent from snapshots; tuner/recorder snapshot tests unchanged |
| Model: octave, cents, spelling, stability, trail (SC-001, SC-003) | `npm --prefix assets test -- note_reader_model` | green |
| Detector ceiling (tuner default unchanged, 1,400 Hz for Note Reader) | `npm --prefix assets test -- tuner_pitch` | green |
| Controller: phases, shared flag, errors, disconnection, ambient, privacy (SC-004, SC-005, SC-007) | `npm --prefix assets test -- note_reader_controller` | green |
| Latency under 200 ms of audio time (SC-002) | `npm --prefix assets test -- note_reader_latency` | green |
| Formatters, all solfege names in every octave (SC-008) | `npm --prefix assets test -- format` | green |
| Session order, render, engine arbitration (SC-006) | `npm --prefix assets test -- practice_session practice_render practice_engine recorder_controller` | green |
| Plan toggle | `npm --prefix assets test -- plan_render plan_model` | green |
| Catalog parity | `npm --prefix assets test -- catalog` | green |
| Types | `npm --prefix assets run typecheck` | no errors |
| Browser flows US1–US6 | `npm --prefix e2e run test:only -- practice-note-reader` | green (covers the -a11y, -layout and -privacy specs by name) |
| Plan chip in the browser | `npm --prefix e2e run test:only -- plan-block` | green |
| Offline use | `npm --prefix e2e run test:only -- practice-offline` | green |
| Tuner and recorder unchanged | `npm --prefix e2e run test:only -- practice-tuner practice-recorder` | green |
| Runtime conformance audit of `/practice` with a Note Reader block (seed in `e2e/support/conformance.ts`) | `npm --prefix e2e run test:only -- gallery-conformance-audit` | green |
| Precommit | `mix precommit` | green |
| **Final gate (once, last)** | `scripts/check.sh` | green (runs the full Playwright suite once) |

## 3. Manual walkthrough (local)

```bash
mix phx.server     # http://localhost:4000
```

1. Sign in (dev fake provider), open **Plan**, select a block, switch on **Note Reader**
   (`#block-note_reader`, `aria-pressed="true"`). Reload: still on.
2. Open **Practice** on that block. The "Block tools" card shows the Note Reader well after the
   recorder. On a fresh browser profile the explanation and "Allow microphone" show; no microphone
   prompt has appeared yet.
3. Press **Allow microphone**. Play the open sixth string: `E2`, about `82.4 Hz`, cents near 0.
   Play its 12th fret: `E3`. Play fret 22 of the first string: `D6`.
4. Switch the language to Portuguese: the second line reads `Mi 2`; the frequency uses a comma.
5. Play a short phrase `A2 B2 A2`, holding each note: the trail reads `A2 B2 A2`. Slide across
   several frets: passing notes do not enter it. Play more than eight notes: eight remain.
6. Stop playing for a second: the note clears, the trail stays.
7. Start the metronome: the ambient notice shows; stop it: the notice goes.
8. Press **Start tuner**: Note Reader returns to its start state with an empty trail. Press
   **Start Note Reader**: the tuner stops. Start a recording: Note Reader stops; start Note Reader
   during a recording: the take goes to the review.
9. Open the tuner on another plan block in a fresh profile after accepting in Note Reader: no
   explanation.

## 4. Pre-merge manual verification (operator, real device)

These need a person or real hardware and are listed in `tasks.md` under "Pre-merge manual
verification", not as tasks. Results are recorded in the pull request description.

- Real guitar on a laptop microphone and on a phone: open strings in standard, drop D (D2) and
  half-step down (flats), fret 12 of the sixth string, fret 22 and fret 24 of the first string;
  note and octave correct, deviation consistent with a reference tuner within 3 cents.
- Pluck-to-reading delay under 200 ms, measured from a screen recording at 60 fps or more.
- Vibrato and slides on a real guitar: the trail does not fill with passing notes.
- Screen reader (VoiceOver and NVDA): a stable note is announced once; frequency, cents and clearing
  are not.
- Visual comparison of the `/practice` well with the composition recorded in `06-screens.md` and
  `03-domain-components.md` §30 at 1440 and 320 points, in both themes.
- Unplug a USB microphone while listening: the disconnection message shows and nothing restarts.
