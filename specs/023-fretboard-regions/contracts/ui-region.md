# Contract: region controls (editor) and region display (editor, session)

Extends [022 ui-fretboard](../../022-fretboard-scales-and-chords/contracts/ui-fretboard.md).
Stable DOM ids used by Vitest and Playwright. Visual rules: `docs/system-design/02-components.md`
§ 2.3 (segmented control), the chip rule (CAGED shape), and `03-domain-components.md` § 11 (updated
in this PR). Layout reference: the region block of `docs/system-design/screens/source/Exercicio.dc.html`.

## 1. Editor controls (inside `#fretboard-editor`, between the pickers and `#fretboard-strings`)

Shown for every non-Blank mode. Blank shows none of them.

| Id | Element | Rules |
|---|---|---|
| `#fretboard-region` | segmented group `role="group"`, labelled "Neck region" | four buttons `#fretboard-region-<whole\|frets\|caged\|nps>` with `aria-pressed` |
| `#fretboard-region-nps` | button | when unavailable: `aria-disabled="true"`, stays focusable, click does nothing; accessible name "Notes per string, not available for {chords \| scale + chord \| the blues scale}"; available: text "3 notes per string" (7-note) or "2 notes per string" (pentatonic) |
| `#fretboard-fret-from`, `#fretboard-fret-to` | stepper wells (Fret range only) | each: `−` button `#fretboard-fret-<from\|to>-dec`, `<input type="number" inputmode="numeric" min="0" max="17" step="1">` `#fretboard-fret-<from\|to>-input` with a visible label "First fret" / "Last fret", `+` button `#fretboard-fret-<from\|to>-inc`; buttons 44 × 44, disabled at 0/17 with the reason in their name |
| `#fretboard-shape` | chip group (CAGED only), labelled "CAGED shape" | five buttons `#fretboard-shape-<C\|A\|G\|E\|D>`, 48 × 44, `aria-pressed`, name "Shape {X}" |
| `#fretboard-position` | stepper well (Notes per string only) | `#fretboard-position-dec`, value text `#fretboard-position-value` ("Position {n} of {count}"), `#fretboard-position-inc`; disabled at 1/count with the reason in their name |
| `#fretboard-region-hint` | p `aria-live="polite"` | Whole neck: "Shows the notes on every fret, 0 to 17."; otherwise "Frets {from}–{to}" |
| `#fretboard-region-notice` | p `role="status"` | present only after a fallback; text from `fretboard.region.notice.<reason>`; removed when the region changes or the editor unmounts |

### Input behavior

- Typing in a fret input applies on `change` (blur or Enter): empty, decimal or non-numeric text is
  reverted to the current value; integers are clamped to 0–17; then the other bound moves if
  needed so `from ≤ to` (FR-003, US1-4/5). ArrowUp/ArrowDown step by one fret.
- Region changes never send a server event; the hidden `exercise[fretboard]` value is updated and
  `fm:fretboard-change` fires as in 022 (dirty tracking, summary).

### Keyboard order

Region segmented → (fret steppers | shape chips | position stepper) → strings. Every control is a
native button or input with visible focus (`:focus-visible` ring token from 022).

## 2. Editor board (`#fretboard-board`)

- Frets 0–17 always drawn (FR: editor shows the whole neck).
- Cells outside the region: `data-outside="true"`, styled with `--fm-opacity-fret-outside`, no
  note; accessible name `fretboard.position_outside` ("String {string}, fret {fret}, outside the
  region").
- For Notes per string "outside" means outside the min–max frets of the pattern; inside that span a
  cell that is not a pattern note is simply empty.
- `#fretboard-status` text (FR-009):
  - Whole neck: `fretboard.preview` / `fretboard.preview_empty` (022, unchanged).
  - Other: `fretboard.preview_frets` ("In the session it shows as: {name} · {count} notes · Frets
    {from}–{to}", plural on count) / `fretboard.preview_empty_frets` ("In the session it shows as:
    no notes marked · Frets {from}–{to}").
- `#fretboard-legend` lists only mark types present inside the region (FR-007).

## 3. Session panel

Unchanged ids from 022 (`#practice-fretboard`, `#practice-fretboard-legend`,
`#practice-fretboard-frets`, `#practice-fretboard-empty`). The board is drawn from region-filtered
positions; the window is the 022 crop of those positions (≥ 5 frets, within 0–17), and
`#practice-fretboard-frets` states it. No marked note → the 022 empty notice.

## 4. Catalog keys (client, `en.json` and `pt-BR.json`)

`fretboard.region.title`, `fretboard.region.kind.{whole,frets,caged,nps}`,
`fretboard.region.nps_count` (plural on per-string count), `fretboard.region.unavailable.{chord,both,blues}`,
`fretboard.region.from`, `fretboard.region.to`, `fretboard.region.dec`, `fretboard.region.inc`,
`fretboard.region.at_min`, `fretboard.region.at_max`, `fretboard.region.shape_title`,
`fretboard.region.shape`, `fretboard.region.position`, `fretboard.region.position_prev`,
`fretboard.region.position_next`, `fretboard.region.hint_whole`, `fretboard.region.hint_frets`,
`fretboard.region.notice.{chord,both,blues}`, `fretboard.position_outside`,
`fretboard.preview_frets`, `fretboard.preview_empty_frets`.

Example EN notice texts: chord → "Notes per string is not available for chords. The region is now
the whole neck."; both → "… for scale + chord. …"; blues → "… for the blues scale. …".
