# Contract: tuner well (UI)

Screen: Practice session (`/practice`), picture `docs/system-design/screens/session.png` (tools
card) and `docs/system-design/screens/states.png` (tuner states, source `Estados.dc.html`).
Builds from `03-domain-components.md` §9 (Tuner), §27 (Session tools row), §29 (Material and
tools); `02-components.md` buttons (primary, outline), chip, notice; `04-patterns.md` §4.5
(reduced motion), §5.3 (formats), grids ("tuner strings (6)").

## 1. Placement

Inside `#practice-tool-wells`, the well `#practice-tool-tuner` (`data-tool="tuner"`), after
`#practice-tool-metronome` and before any recorder well. Heading `h3#practice-tool-tuner-heading`
= `practice.tool.tuner`. The panel `section#tuner` keeps one fixed minimum height across all states
(the height of the listening state) so neighbouring wells do not jump.

## 2. Elements and ids

| Id | Element | Shown in | Content / behavior |
|---|---|---|---|
| `tuner` | `section`, `aria-labelledby="practice-tool-tuner-heading"`, `data-phase`, `data-status` | always | `data-phase` ∈ explain/start/starting/listening/error; `data-status` ∈ none/in_tune/flat/sharp |
| `tuner-mic-icon` | `.hero-microphone` 40, `text.tertiary`, `aria-hidden` | explain | |
| `tuner-explanation` | `p` 14 `text.secondary` | explain | `tuner.permission.text` |
| `tuner-allow` | `button.primary-button` full width, height 48 | explain | `tuner.permission.allow` → `Tuner.allow()` |
| `tuner-start` | `button.primary-button` | start | `tuner.start` ("Start tuner") → `Tuner.start()` |
| `tuner-stop` | `button.outline-button` | starting, listening | `tuner.stop` ("Stop tuner") → `Tuner.stop()` |
| `tuner-error` | notice, `role="alert"` | error | `tuner.{denied,missing,in_use,unsupported}.title` + `.text` |
| `tuner-retry` | `button.outline-button` | error | `tuner.retry` ("Try again") → `Tuner.start()` |
| `tuner-disconnected` | notice, `role="status"` | start with notice | `tuner.disconnected.text` |
| `tuner-dial` | `div`, `aria-hidden="true"`, 72 high | start, starting, listening | baseline + ticks (center 1×24 `instrument.barline`; quarter marks 1×14 `border.strong`) |
| `tuner-needle` | `div` 3×64 radius 2 | listening with reading | `transform: translateX(needle × half dial width)`; accent when flat/sharp, `text.success` in tune; transition `--fm-motion-duration-fast`, none under reduced motion |
| `tuner-note` | `output` numeral 72 display 700 | start, starting, listening | note name, or "—" in `text.tertiary` with no reading |
| `tuner-frequency` | `output.fm-numeral` tabular, `text.tertiary` | listening with reading | `formatFrequency(hz)` |
| `tuner-status` | `p`, `role="status"`, `aria-live="polite"`, weight 500 | starting, listening | `tuner.listening` / `tuner.flat` / `tuner.sharp` / `tuner.in_tune` with `.hero-check` before it; text replaced only when it changes |
| `tuner-ambient` | notice `p` | listening ∧ ambient | `tuner.ambient` |
| `tuner-strings` | `div role="group"`, 6-column grid, `aria-label` = `tuner.strings_label` | start, starting, listening | six chips, string 6 → 1 |
| `tuner-string-{n}` | `button.chip`, `aria-pressed`, 44×44 minimum | as above | visible text = note name; `aria-label` = `tuner.string` ("String {number}, {note}"); selected = `color.bg.selected` + `color.accent.default` border |
| `tuner-help` | `p` 13 `text.tertiary` | start, starting, listening | `tuner.help.{standard,drop_d,half_step_down}` |

Exactly one of `tuner-allow`, `tuner-start`, `tuner-stop`, `tuner-retry` is present at a time.

## 3. States → acceptance scenarios

| Spec | `data-phase` / `data-status` | Visible |
|---|---|---|
| US2-1 (no flag) | explain / none | icon, explanation, Allow; no dial, no chips |
| US2-3 (flag) | start / none | dial without needle, "—", chips, help, Start |
| US1-5, US4-5 | listening / none | dial without needle, "—", `tuner.listening`, Stop |
| US1-1 | listening / flat | needle left, note, frequency, "30 cents flat · tighten the string" |
| US1-2 | listening / in_tune | needle center, check icon, "In tune", success color |
| US1-3 | listening / sharp | needle right, "N cents sharp · loosen the string" |
| US1-7 | listening / flat or sharp | needle at ±1 (edge), full amount in text |
| US4-1…4 | error / none | error notice (cause + fix), Try again |
| US4-6 | listening / * | + `tuner-ambient` |
| US4-7 | start / none | + `tuner-disconnected` |

## 4. Catalog keys (en-US / pt-BR, `assets/js/i18n/locales/*.json` and `docs/system-design/strings.*.json`)

Existing in the design catalog, added to the app catalog: `tuner.string`, `tuner.frequency`,
`tuner.permission.text`, `tuner.permission.allow`, `tuner.denied.title`, `tuner.denied.text`,
`tuner.listening`, `tuner.flat`, `tuner.in_tune`, `tuner.sharp`.

Replaced: `tuner.help` → `tuner.help.standard` (existing text), `tuner.help.drop_d`,
`tuner.help.half_step_down` ("Drop D tuning. …", "Half-step down tuning. …").

New: `tuner.start`, `tuner.stop`, `tuner.retry`, `tuner.strings_label`, `tuner.missing.title`,
`tuner.missing.text`, `tuner.in_use.title`, `tuner.in_use.text`, `tuner.unsupported.title`,
`tuner.unsupported.text`, `tuner.disconnected.text`, `tuner.ambient`, `fretboard.note.db`,
`fretboard.note.eb`, `fretboard.note.gb`, `fretboard.note.ab`, `fretboard.note.bb`.

`tuner.flat`/`tuner.sharp` take `{cents}` as a plain integer; plural forms are not needed because
the amount is always > 5 in those states.

## 5. Keyboard and accessibility

- Tab order: primary action → string chips (6 → 1) → (Stop) ; every control is a native `button`.
- Focus is kept on the pressed control across re-renders (engine `pendingFocus`), and moves to
  `tuner-retry` when an error appears, to `tuner-start` when listening stops.
- Status text always states direction, amount and action (needle color is never the only signal).
- No information depends on color: the in-tune state also has the check icon and the words.

## 6. Layout

- Width 320: the well is one column; chips grid stays 6 columns with 44-point targets (fits in
  320 − card and well padding); no horizontal overflow (Playwright layout spec).
- Width 1440: the tuner well sits beside the metronome well in the tools row (§27).
