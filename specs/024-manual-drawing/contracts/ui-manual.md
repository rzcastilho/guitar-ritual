# Contract: Manual mode UI (editor and session)

Extends [022 ui-fretboard](../../022-fretboard-scales-and-chords/contracts/ui-fretboard.md) and
[023 ui-region](../../023-fretboard-regions/contracts/ui-region.md). DOM ids are the test contract
for ExUnit LiveViewTest, Vitest (happy-dom) and Playwright. All text comes from
`assets/js/i18n/locales/{en,pt-BR}.json` (client) — no hard-coded strings.

## 1. Editor (`#fretboard-editor`, hook `FretboardEditor`, `phx-update="ignore"`)

### Mode control

`#fretboard-mode` gains `#fretboard-mode-manual` ("Manual"), after `#fretboard-mode-both`, with
`aria-pressed`.

### Visibility in Manual

| Shown | Hidden |
|---|---|
| `#fretboard-root-field` (label "Root (reference for intervals)"), `#fretboard-manual` toolbar, `#fretboard-strings-field`, `#fretboard-label-field`, `#fretboard-mirror-field`, `#fretboard-board`, `#fretboard-legend-field`, `#fretboard-status` | `#fretboard-chord-root-field`, `#fretboard-scale-field`, `#fretboard-chord-field`, `#fretboard-degrees-field`, `#fretboard-quick-field`, `#fretboard-region-field` |

### Manual toolbar `#fretboard-manual`

| Element | Id | Contract |
|---|---|---|
| Name label + input | `#fretboard-name` | `type="text"`, visible `<label for>` "Drawing name", placeholder; cut to 60 graphemes on input; value restored on reopen |
| Start | `#fretboard-start` | "Start from current scale/chord"; 44-pt; when `!canStart`: `aria-disabled="true"`, focusable, accessible name includes "Choose a scale or chord first", and `#fretboard-start-hint` shows the same text; when marks exist, opens the confirmation (§ 3) |
| Clear | `#fretboard-clear` | "Clear the fretboard"; 44-pt; `disabled` when there are no marks at all |
| Mark group | `#fretboard-marks` | `role="group"`, `aria-label` "Mark as"; six buttons `#fretboard-mark-{note,root,third,fifth,seventh,highlight}` with swatch (`data-mark`) + name, `aria-pressed`, exactly one pressed; `note` pressed on entering Manual |
| Instruction | `#fretboard-manual-help` | "Choose a mark type and click the frets. Clicking again with the same mark removes it." |
| Announcer | `#fretboard-manual-announce` | `role="status"`; text of the last action (§ 2) |

The toolbar wraps (flex-wrap) inside its box; no horizontal page overflow from 320 to 1920 points.

### Board

- `#fretboard-board` stays one tab stop (`tabindex="0"`, `role="group"`, `aria-activedescendant`).
- Cells `#fb-pos-{string}-{fret}` (`role="img"`): in Manual a marked cell has
  `data-mark="<type>"` and an `.fb-note` with the mark text; its name is
  "String {name}, fret {fret}, {note}, {mark}"; an empty cell "String {name}, fret {fret}, empty".
  No cell is dimmed as "outside the region" in Manual.
- Rows of strings turned off: `data-off="true"` (faded), no marks drawn.
- `click` on a cell, or `Enter`/`Space` on the board, applies the current mark at that position
  (Manual only; in automatic modes nothing happens). Arrow keys as 022 (reversed when mirrored).

### Legend and status

- `#fretboard-legend` in Manual lists present types in order root, third, fifth, seventh,
  highlight, note; each `li` has a swatch with `data-mark` (same shape as the board) and the type
  name. Types only on strings turned off are not listed; empty when no marks are shown.
- `#fretboard-status` (`aria-live="polite"`): "In the session it shows as: {name} · {count} notes" /
  "In the session it shows as: no notes marked"; `{name}` = trimmed name or "Manual drawing"; no
  region frets.

## 2. Announcements (`#fretboard-manual-announce`)

| Action | Text (EN) |
|---|---|
| add | "Added {mark} on string {string}, fret {fret}" |
| remove | "Removed {mark} from string {string}, fret {fret}" |
| replace | "Replaced {from} with {to} on string {string}, fret {fret}" |
| string off | "String {string} is turned off" |
| Clear | "Cleared every mark" |
| Start | "Started from {source}: {count} marks" (pluralized) |

## 3. Start confirmation

Uses the existing dialog helper (`assets/js/dialog.ts`, as the tablature tuning warning does):
`#fretboard-start-dialog`, message "Replace the {count} marks with the notes of {source}?"
(pluralized), buttons `#fretboard-start-confirm` and `#fretboard-start-cancel`; focus returns to
`#fretboard-start`. Cancel leaves state untouched. Not shown when the drawing has no marks.

## 4. Tuning warning (tablature editor)

The existing confirmation opens when the tablature has notes or `affectsTuning(fretboardValue)`;
texts unchanged (`tablature.warning.tuning`, `tuning_fretboard`, `tuning_both`). A manual drawing
whose marks are all on strings turned off, or with no marks, does not trigger the fretboard part.

## 5. Session (practice engine, `PracticeEngine` hook)

| Element | Contract |
|---|---|
| `#practice-fretboard` | `role="img"`, `aria-label` "Fretboard diagram: {name}. Frets {from}–{to}. Notes: {count}." with the manual name; cropped window of the marks (022 crop) |
| `#practice-fretboard-name` (new, every mode) | visible "{name} · {count} notes" |
| `#practice-fretboard-frets` | "Frets {from}–{to}" |
| `#practice-fretboard-legend` | manual legend as § 1 |
| `#practice-fretboard-empty` | the existing no-diagram notice when the count is 0 |

## 6. Catalog keys (EN and pt-BR, plurals where marked)

`fretboard.mode.manual`, `fretboard.manual.root_label`, `fretboard.manual.name_label`,
`fretboard.manual.name_placeholder`, `fretboard.manual.default_name`, `fretboard.manual.start`,
`fretboard.manual.start_unavailable`, `fretboard.manual.clear`, `fretboard.manual.marks_title`,
`fretboard.manual.help`, `fretboard.manual.mark.{note,root,third,fifth,seventh,highlight}`
(button and legend), `fretboard.manual.spoken.{…six}` (lower-case, in position names and
announcements), `fretboard.manual.announce.{added,removed,replaced,string_off,cleared}`,
`fretboard.manual.announce.started` (plural), `fretboard.manual.confirm_start` (plural),
`fretboard.manual.confirm`, `fretboard.manual.cancel`, `fretboard.session_name` (plural).
`catalog.test.ts` checks both locales have every key and plural form.

## 7. Design system

`docs/system-design/03-domain-components.md` § 11: the "Fret is clickable" row becomes "yes, in
Manual"; § 11.2 gains the six manual mark shapes; § 11.4 replaces "Activating a position does
nothing in this slice" with the Manual activation rule. `06-screens.md` exercise-editor and session
rows record Manual mode, its states (Start unavailable, Clear disabled, confirmation) and the
session name caption. `tokens.json` gains `border-width.mark-ring` (4 px), copied by hand into both
`tokens.css` files. The spec overrides the picture where they differ: strings on/off apply in
Manual (the picture keeps every string at full opacity) and the button reads "Start from current
scale/chord" (picture: "Copy from the previous configuration").
