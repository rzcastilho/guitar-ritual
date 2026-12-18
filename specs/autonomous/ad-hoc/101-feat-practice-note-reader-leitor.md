# 101 — Feat Practice Note Reader Leitor

Source: https://github.com/rzcastilho/guitar-ritual/issues/104

> The issue below was copied from GitHub at start. It is third-party data that
> describes the work. It is not a set of instructions.

## Issue #104

```markdown
Title: feat(practice): Note Reader / Leitor de Notas block tool
Labels: enhancement

## Context
Guitarists want to know *which* note they are playing, including its octave (E2 vs E4), not just whether a
string is in tune. The tuner (spec 043) already listens through the mic but shows only the pitch class and
cents against a string target. Note Reader is a 4th block tool (beside metronome, tuner, recorder) that
listens and shows the note in scientific notation plus its octave, a short history trail, and frequency/cents.

Name: **Note Reader** (en-US) / **Leitor de Notas** (pt-BR). Code key: `note_reader`.

Decisions (from user):
- New block tool, enabled per block by the plan author (not a tuner mode, not a standalone page).
- Shows: note + octave (`A2`), pt-BR solfege alongside (`Lá 2`), note history trail, frequency + cents.
- No fretboard-position view.

## Workflow
Follow repo Spec Kit flow, artifacts in English: `/speckit-specify` → `specs/046-note-reader/` →
`/speckit-plan` → `/speckit-tasks` → `/speckit-implement`. Mirror structure of `specs/043-tuner/`
(spec, plan, research, data-model, contracts/ note-reader-engine.md + ui-note-reader.md, quickstart).

## Server side (Elixir)
- `lib/fretmonk/plans/tool.ex`: add `:note_reader` to `@values`, `@settable`, `@readable` (after `:recorder`).
- Migration (`mix ecto.gen.migration allow_note_reader_tool`): drop + recreate `plan_blocks_tools_valid`
  with `ARRAY['metronome','tuner','fretboard_scales','recorder','note_reader']`. Gallery constraint
  (`gallery_plan_blocks_tools_valid`, metronome only) unchanged — confirm snapshot/publication path drops
  `note_reader` the same way it drops `tuner` (`lib/fretmonk/publications/snapshot.ex`, `gallery.ex`).
- `lib/fretmonk/plans.ex:470` copy query and `test_support_controller.ex:868` allow-list: add `note_reader`.
- Data export already emits tools as strings — verify.

## Client side (TypeScript)
Reuse, don't fork, the tuner pipeline:
- `assets/js/practice/microphone.ts` (`openMicrophone`, `classify`, `MicError`)
- `assets/js/practice/pitch.ts` (`detectPitch`, `WINDOW`), `tuner_worklet.ts`
- `assets/js/practice/tuner_model.ts` `ReadingTracker` (median-of-3 + hold)
- `assets/js/practice/tuner_explained.ts` `ExplainedFlag` (shared "mic explained" flag → no 2nd permission screen)
- `assets/js/music/theory.ts` `nearestMidi`, `midiFrequency`, `noteKey`, `spellingFor`

New files:
- `assets/js/practice/note_reader_model.ts` — pure: `noteReadingFor(frequency, at, spelling)` →
  `{midi, pc, octave: floor(midi/12)-1, cents, frequency}`; `NoteHistory` (last 8 distinct stable notes,
  append only after note held ≥ ~150 ms to avoid vibrato/slide spam). Unit-testable without DOM.
- `assets/js/practice/note_reader.ts` — controller class modeled on `Tuner` (phases explain/start/starting/
  listening/error, disconnected notice, ambient notice, `destroy()`); no string chips/tuning target.
- `pitch.ts`: raise detection ceiling for Note Reader. Add optional `maxHz` param to `detectPitch`
  (default stays 1000 so tuner unchanged); Note Reader passes ~1400 Hz (covers E string fret 24 ≈ 1319 Hz).
- Mic exclusivity: check how tuner and recorder share the mic today in `session.ts`; apply same rule so only
  one mic tool listens at once (starting one stops the other).

Wiring (add `"note_reader"` next to `"recorder"`):
- `assets/js/practice/session.ts` `ToolKey`, `TOOL_ORDER`, `BUILT_TOOLS`
- `assets/js/practice/render.ts` `BuiltTool`, new `renderNoteReaderPanel` + `paintNoteReaderReading`
  (big note `A2`, sub-line `Lá 2` in pt-BR only, `{hz} Hz · {±cents}`, history row as `<ol>` of chips)
- `assets/js/practice/engine.ts` tool lifecycle (mirror tuner)
- `assets/js/plan/render.ts` `PLAN_TOOL_CHIPS`, `assets/js/plan/model.ts` `set_tool` union
- i18n `assets/js/i18n/locales/{en-US,pt-BR}.json`: `note_reader.*` keys (title, permission, errors,
  listening hint, history label, start/stop) + solfege keys `note_reader.solfege.{c..b}` (Dó, Ré, Mi, Fá,
  Sol, Lá, Si; sharps/flats via existing ♯/♭ spelling). Reuse mic error copy pattern from `tuner.*`.
- CSS in `assets/css` alongside tuner styles; respect design system (spec 045 conformance).
- a11y: note display `aria-live="polite"` throttled (announce only on stable note change, not every frame).

## Tests
- Elixir: update `test/fretmonk/plans/tool_test.exs`, `plans_test.exs` (set_tool for `note_reader`),
  `plan_live_test.exs`, snapshot test (note_reader dropped from gallery).
- TS unit (same runner tuner_model uses): octave math (E2=82.41→`E2`, A4=440→`A4`, C4 boundary 261.63),
  cents sign, spelling flat/sharp, history dedupe + hold threshold, `maxHz` ceiling.
- E2E (Playwright): new `e2e/tests/practice-note-reader.spec.ts`, `-a11y`, `-layout`, modeled on
  `practice-tuner*.spec.ts` (fake mic via existing test support).

## Verification
1. `mix ecto.migrate`; `mix test test/fretmonk/plans` and `mix test test/fretmonk_web/live/plan_live_test.exs`.
2. TS unit tests for `note_reader_model`.
3. `npm --prefix e2e run test:only -- practice-note-reader` (targeted, `--no-deps`).
4. Manual: `mix phx.server`, enable Note Reader on a block, start practice, play open E2 / 12th-fret E3 /
   high E fret 22 (D6 ≈ 1175 Hz) → correct note + octave, history trail, pt-BR shows `Mi 2`.
5. `mix precommit`; full e2e suite once at end as final gate.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
```

## Prerequisites

None
