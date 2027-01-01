# Quickstart: Pro tools and copied material

## Prerequisites

- Toolchain from `mise.toml` (Elixir 1.20 / OTP 28, Node 24); `mise install`.
- Database: `docker compose up --wait` (service `db`, PostgreSQL 18 on localhost:5432).
- `mix setup`; `npm --prefix assets ci`; `npm --prefix e2e ci`.
- Free accounts exist only through the test seam: `POST /__test__/tier` (068), available in the test
  and e2e environments only. Every real account stays on Pro (FR-022, constitution IX).

## Automated checks

| What | Command |
|---|---|
| Entitlements `locked_tools/1`, `ProMaterial` rules | `mix test test/fretmonk/entitlements_test.exs test/fretmonk/exercises/pro_material_test.exs` |
| Exercise create/update on Free and Pro, template customize, copies carry material | `mix test test/fretmonk/exercises_pro_material_test.exs` |
| Note Reader `set_tool` rule | `mix test test/fretmonk/plans_pro_tools_test.exs` |
| Week body `locked_tools`, LiveView attributes and refusal notice | `mix test test/fretmonk_web/controllers/practice_week_controller_test.exs test/fretmonk_web/live/exercise_editor_pro_test.exs` |
| Client: parse, explanation, metronome/players/Note Reader on a locked list | `npm --prefix assets test -- pro_tools` |
| Browser: speed trainer explanation keeps timer and tempo | `npm --prefix e2e run test:only -- practice-metronome-pro` |
| Browser: clip/audio speed, Note Reader well, copied plan practiced whole | `npm --prefix e2e run test:only -- practice-pro-tools` |
| Browser: audio entries on Free (keep, remove, refuse change) | `npm --prefix e2e run test:only -- exercises-pro-material` |
| Browser: region, CAGED, drawing on Free | `npm --prefix e2e run test:only -- fretboard-pro-material` |
| Browser: Note Reader chip on the Plan board | `npm --prefix e2e run test:only -- plan-pro-note-reader` |
| Browser: conformance of the Free states | `npm --prefix e2e run test:only -- design-conformance-free-limits` |
| Final gate | `scripts/check.sh fast` |

The full browser suite is not run in a session; CI runs it when the `e2e` label is added.

## Validation scenarios

1. **Copied plan works whole (US1)**: put a seeded account on Free, copy a gallery plan whose
   exercise has backing audio, a CAGED E shape at position 2, a fret-range region, marks and 3
   tablatures. Open `/practice`: the diagram shows the shape and marks, every tablature tab
   switches, audio plays at 1×; the audio speed control shows "Pro".
2. **Save keeps Pro material (US2)**: on Free, edit only the instructions of that exercise and
   save: instructions changed; audio list and diagram identical (compare the
   [projection](./data-model.md#3-pro-material-projection-of-stored-data-fretmonkexercisespromaterial)).
   Remove the CAGED region (Whole neck) and save: removed, marks unchanged. Submit a save with a
   changed audio title: refused with `pro.error.audio_changed`, nothing stored, typed text kept.
3. **Explanation never interrupts (US3)**: on Free, start a block with the metronome at 80 BPM,
   timer running; choose "Speed trainer": `#pro-explanation` appears inside the metronome well, the
   timer keeps counting and stays visible, `data-metronome-mode` stays `fixed`, tempo 80; Escape
   closes it.
4. **No creation by any route (US4)**: on Free, send an update adding an audio entry, a region or a
   mark, and a `set_tool` turning Note Reader on: each refused per
   [server-write-rules.md](./contracts/server-write-rules.md), stored rows unchanged.
5. **Daily loop untouched (US5)**: on Free, timer, Fixed metronome, tuner, clip loop at 1×, tempo
   log, scale/chord diagram edits and publishing: no `.tag` with "Pro", no `#pro-explanation`.
6. **Tier round trip (US6)**: Pro account with material → Free (material shown, marked) → Pro (all
   editable, identical, no marks). A device with no `locked_tools` shows no marks.
