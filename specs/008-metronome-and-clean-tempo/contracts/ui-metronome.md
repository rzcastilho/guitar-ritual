# Contract: Metronome and clean tempo UI (Practice screen)

Extends [006 ui-practice-screen.md](../../006-daily-session/contracts/ui-practice-screen.md). Rendered
by the `PracticeEngine` hook inside `#practice-engine` (`phx-update="ignore"`); all text via the
client catalog `t`/`tn` (keys below exist in `pt-BR.json` and `en.json`); user text with
`textContent`. Example wording is illustrative English.

## 1. Where it appears

`#practice-tools` of the focused block:

- Block with `metronome` in `tools` (and `start_bpm`/`target_bpm` present) → `#metronome` section
  (§ 2) and `#tempo-log` section (§ 4) replace the metronome line of the tools list; other tools
  keep their 006 "coming soon" line.
- Otherwise → 006 panel unchanged (`#practice-tools-list` / `#practice-tools-none`).

## 2. `#metronome` (section, `aria-labelledby="metronome-heading"`)

| Element | id | Behavior |
|---|---|---|
| Heading | `metronome-heading` | `practice.metronome.heading` ("Metronome") |
| Origin notice | `metronome-origin` | `practice.metronome.origin_last` "From your last clean tempo ({date})" or `practice.metronome.origin_start` "Block's starting tempo"; date = `Intl.DateTimeFormat(locale, {dateStyle: "medium"})` |
| Target | `metronome-target` | `practice.metronome.target` "Target: {bpm} bpm" |
| Tempo value | `metronome-bpm` (`<output>`) | number + `practice.metronome.bpm_unit`; `data-bpm` attribute |
| Step buttons | `metronome-step-m5`, `metronome-step-m1`, `metronome-step-p1`, `metronome-step-p5` | `aria-label` `practice.metronome.step_down`/`step_up` with `{n}`; at a limit `aria-disabled="true"` and press is a no-op (FR-002) |
| Tap | `metronome-tap` | `practice.metronome.tap`; on Enter/Space/pointer down applies R-11; result announced (debounced) |
| On/off | `metronome-toggle` | `aria-pressed`; label `practice.metronome.turn_on` / `turn_off`; visible state text `practice.metronome.state_on`/`state_off` |
| Signature | `metronome-signature` (`<fieldset>` with `<legend>`) | radios `metronome-signature-2-4`, `-3-4`, `-4-4`, `-6-8`; 4/4 checked at screen open; change announced |
| Indicator | `metronome-indicator` (`<ol aria-hidden="true">`) | one `<li class="metronome-mark" data-beat="n">` per beat; `data-current` on the lit mark; first mark has class `metronome-mark--accent` (larger shape) |
| Beat text | `metronome-beat-text` | visually hidden "beat {n} of {m}" (`practice.metronome.beat_of`), not live; referenced by `aria-describedby` on the toggle |
| Mute option | `metronome-mute-video` | `role="switch"` + `aria-checked`; label `practice.metronome.mute_video` |
| Sound message | `metronome-sound-message` (`role="status"`) | empty, or `practice.metronome.sound_blocked` ("Sound could not start. Check that the device is not muted and press Turn on again.") |

`#practice-engine` publishes `data-metronome="on|off"` and `data-metronome-sound="idle|running|blocked"`
for tests.

## 3. Keyboard and announcements

- Tab order: steps, tap, toggle, signature group (arrow keys inside), mute switch, log button, list.
- Visible focus ring (existing focus token), all targets ≥ 44 × 44 px; layout wraps at 320 px
  (controls in two rows), single row from 768 px.
- Polite region (existing `#practice-status`): toggle state, signature chosen, tempo after a
  step/tap (500 ms debounce), entry logged (`practice.tempo_log.logged` "Logged {bpm} bpm"), entry
  deleted (`practice.tempo_log.deleted`), pending (`practice.tempo_log.pending_announce`). Beats are
  never announced.
- Reduced motion: marks change fill/size instantly; otherwise a 80 ms scale transition.

## 4. `#tempo-log` (section, `aria-labelledby="tempo-log-heading"`)

| Element | id | Behavior |
|---|---|---|
| Heading | `tempo-log-heading` | `practice.tempo_log.heading` + count `tn("practice.tempo_log.count", n)` ("1 entry", "3 entries") |
| Log button | `tempo-log-add` | `practice.tempo_log.add` ("Log clean tempo {bpm} bpm"); presses within 1 s of the previous accepted one are ignored |
| Empty state | `tempo-log-empty` | `practice.tempo_log.empty` ("No entries yet. Press Log clean tempo when you play it cleanly.") |
| List | `tempo-log-list` (`<ol>`) | items `tempo-entry-<id>` oldest → newest: "{bpm} bpm — {date time}" (`Intl.DateTimeFormat`, `dateStyle: "medium", timeStyle: "short"`), pending text `practice.tempo_log.pending` with the 006 pending icon |
| Delete | `tempo-entry-delete-<id>` | `aria-label` `practice.tempo_log.delete` ("Delete {bpm} bpm entry from {date}"); no dialog; focus → next item's delete button, else previous, else `#tempo-log-add` |

## 5. Summary addition (`#practice-summary`)

`#practice-summary-tempos` after `#practice-summary-line`:

- With entries: `<p id="practice-summary-tempos-count">` `tn("practice.summary.tempos", n)`
  ("1 tempo logged" / "3 tempos logged") + `<ul id="practice-summary-tempos-list">` items
  "{exercise} — {bpm} bpm" (+ pending text) oldest → newest.
- With none: `<p id="practice-summary-no-tempos">` `practice.summary.no_tempos`.
- Re-rendered on every log/delete while visible. No Progress link (out of scope).

## 6. Catalog keys (client `pt-BR.json` and `en.json`)

`practice.metronome.{heading, origin_last, origin_start, target, bpm_unit, step_down, step_up, tap,
turn_on, turn_off, state_on, state_off, signature_legend, signature_changed, beat_of, mute_video,
sound_blocked, tempo_changed}`, `practice.tempo_log.{heading, count (plural), add, empty, pending,
pending_announce, logged, deleted, delete}`, `practice.summary.{tempos (plural), no_tempos}`.
Server Gettext gains no visible strings (the shell is unchanged); catalog coverage test extended to
the client keys in both locales.

## 7. Visual design notes

Metronome card follows the 006 practice tokens: large tabular-numeral tempo (`font-variant-numeric:
tabular-nums`), step buttons as a segmented group, toggle as the primary action, indicator marks as
circles (accent mark larger with a ring); current mark filled + scaled. Contrast ≥ 4.5:1 for text
and ≥ 3:1 for mark outlines in light and dark themes. CSS in `assets/css/app.css` under a
`/* Metronome (008) */` section; no `@apply`, no daisyUI.
