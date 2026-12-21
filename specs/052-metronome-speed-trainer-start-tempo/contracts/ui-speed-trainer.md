# Contract: speed trainer in the practice metronome panel (UI)

Extends `specs/008-metronome-and-clean-tempo/contracts/ui-metronome.md`. Route: `/practice`
(screen registry row "Practice session", picture `docs/system-design/screens/session.png`). The
panel is drawn by `renderMetronomePanel` in `assets/js/practice/render.ts` and wired by
`PracticeEngine` (`assets/js/practice/engine.ts`). Every element id below is stable and used by
tests.

## 1. Structure (in `#metronome`, after the time signature)

| Element | Id / selector | Notes |
|---|---|---|
| Mode control | `fieldset#metronome-mode` with legend `practice.metronome.trainer.mode_legend` | Pill segmented control (02 §2.3), two native radios `name="metronome-mode"`: `#metronome-mode-fixed` (value `fixed`, checked by default) and `#metronome-mode-trainer` (value `trainer`). |
| Trainer form | `#metronome-trainer` (`div`, `hidden` unless mode is `trainer`) | Not a `<form>` submit: the metronome toggle starts the run (FR-022). |
| Start BPM | `input#metronome-trainer-start` | Text field (02 §3), `type="text"`, `inputmode="numeric"`, `autocomplete="off"`, visible `<label>`. |
| Target BPM | `input#metronome-trainer-target` | Same. |
| Increment | `input#metronome-trainer-increment` | Same; label includes "bpm per step". |
| Bars per step | `input#metronome-trainer-bars` | Same. |
| Field error | `p#metronome-trainer-<field>-error` | Below its field, `text.danger`, icon + text; field gets `aria-invalid="true"` and `aria-describedby` → the error. Empty and removed from `aria-describedby` when valid. |
| End of run | `fieldset#metronome-trainer-at-target` | Toggle chips as a radio group (02 §2.1): `#metronome-trainer-hold` (default) and `#metronome-trainer-stop`, `name="metronome-trainer-at-target"`. |
| Progress | `p#metronome-trainer-progress` | Visible only during a run: `formatTempoRange(bpm, target)` and `trainer.step_of` ("step 3 of 5"), or `trainer.reached` when holding/last step. Not a live region. |

`#metronome-bpm` (`data-bpm`) shows the current step's BPM during a run (FR-024). `#metronome-toggle`
keeps its id and labels. The fixed controls (steps, tap, signature, mute) stay in both modes.

Root data attributes on `#practice-engine` (test hooks): `data-metronome-mode="fixed|trainer"`,
`data-trainer="idle|climbing|holding"`, `data-trainer-step="<n>"` (1-based, only during a run).

## 2. Behavior

| Action | Result |
|---|---|
| Choose "Speed trainer" | Form shown, prefilled for the focused block (FR-004); a playing metronome keeps playing at its tempo. |
| `#metronome-toggle` in trainer mode, valid draft | Run starts at step 1 on a downbeat (FR-006, FR-022); `trainer.started` announced. |
| `#metronome-toggle` in trainer mode, invalid draft | No sound, no run; every error shown; focus moves to the first invalid field; `trainer.invalid` written to the alert region (FR-005). |
| Step change heard | `#metronome-bpm`, `#tempo-log-add` and `#metronome-trainer-progress` updated in place; `trainer.step` announced once (FR-014, FR-015). |
| Last step heard | Progress shows `trainer.reached`; `trainer.reached_announce` announced once. |
| "Stop at target" end | Playback stops after the last step's bars; `#metronome-bpm` = target; `trainer.finished` announced; mode stays `trainer`. |
| `#metronome-toggle` during a run | Stops; tempo stays at the heard step (FR-011, FR-024). |
| Tempo step / tap during a run | Run ends, `trainer.ended` announced, then today's "Tempo N bpm"; metronome plays at the chosen tempo (FR-012). |
| "Fixed" during a run | Run ends; plays on at the heard tempo; form hidden (FR-013). |
| Focus another block / pick another variation during a run | Run ends; today's behavior for that action; form prefilled from the new block (FR-025). |
| Edit a field during a run | Draft changes; the run does not (FR-021). |
| Time signature during a run | Not a tempo change; the run continues (Edge cases). |
| "Log N bpm" during a run | Logs the heard step's BPM; the trainer itself never logs (FR-023). |

## 3. Accessibility and layout (FR-016)

- Every control is reachable with Tab; radios move with the arrow keys; visible focus ring
  (`--fm-*` focus tokens).
- Every field and fieldset has a visible label or legend from the catalog.
- 44-point minimum targets for the radios' chips/segments and the fields.
- No horizontal overflow from 320 to 1920 points; at 320 the four fields stack two per row, then one
  per row below the container query breakpoint used by the panel.
- Reduced motion: no transitions added beyond the documented components'.

## 4. Catalog keys (en-US / pt-BR, both required, `catalog.test.ts`)

| Key | en-US |
|---|---|
| `practice.metronome.trainer.mode_legend` | Mode |
| `practice.metronome.trainer.mode_fixed` | Fixed |
| `practice.metronome.trainer.mode_trainer` | Speed trainer |
| `practice.metronome.trainer.start` | Start tempo (bpm) |
| `practice.metronome.trainer.target` | Target tempo (bpm) |
| `practice.metronome.trainer.increment` | Increase per step (bpm) |
| `practice.metronome.trainer.bars` | Step length (bars) |
| `practice.metronome.trainer.at_target_legend` | At the target |
| `practice.metronome.trainer.hold` | Hold at target |
| `practice.metronome.trainer.stop` | Stop at target |
| `practice.metronome.trainer.error.whole` | Enter a whole number. |
| `practice.metronome.trainer.error.bpm_range` | Enter a tempo from 40 to 240 bpm. |
| `practice.metronome.trainer.error.target_above_start` | The target must be higher than the start tempo. |
| `practice.metronome.trainer.error.increment_range` | Enter an increase from 1 to 200 bpm. |
| `practice.metronome.trainer.error.bars_range` | Enter a step length from 1 to 64 bars. |
| `practice.metronome.trainer.invalid` | The speed trainer did not start. Fix the highlighted fields. |
| `practice.metronome.trainer.step_of` | Step {n} of {m} |
| `practice.metronome.trainer.reached` | Target reached · holding |
| `practice.metronome.trainer.summary` | plural: one `+{increment} bpm every bar`, other `+{increment} bpm every {count} bars` |
| `practice.metronome.trainer.started` | Speed trainer: {range}, {steps} steps |
| `practice.metronome.trainer.step` | {bpm} bpm · step {n} of {m} |
| `practice.metronome.trainer.reached_announce` | Target reached: {bpm} bpm |
| `practice.metronome.trainer.finished` | Speed trainer finished at {bpm} bpm |
| `practice.metronome.trainer.ended` | Speed trainer ended |
| `format.tempo_range` | {start}→{target} bpm |

pt-BR texts are written in the locale file by the implementation (Principle V); this table is the
key list, not translations.

## 5. Design system (Principle VIII)

- Picture: `docs/system-design/screens/session.png` (the metronome well); no new screen and no new
  route.
- Builds from: `02-components.md` §2 (selection rule), §2.1 (toggle chip as radio), §2.3 (pill
  segmented control), §3 (text field and error), §5 (well); `03-domain-components.md` §8
  (Metronome), §27 (Session tools row); `04-patterns.md` §4.2 (targets), §4.4 (announcements),
  §4.5 (not relying on color: errors use icon + text), §5.3 (Tempo range format).
- `03-domain-components.md` §8 gains item 6 "Speed trainer" describing the mode control, the form,
  the progress line and their states; `06-screens.md` "Practice session" row lists the new states
  (Fixed, trainer idle, trainer invalid, climbing, holding, finished). No new token is expected; any
  missing value is added to `tokens.json` first.
