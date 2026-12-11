# Contract: fretboard UI (editor, session, Plan screen)

Stable DOM ids used by LiveViewTest, Vitest and Playwright. Visual rules:
`docs/system-design/03-domain-components.md` § 11–12; tokens in research R-15.

## 1. Editor section (`#exercise-fretboard`, card after the Tablature section)

| Id | Element | Notes |
|---|---|---|
| `#fretboard-heading` | h2 | "Fretboard" |
| `#fretboard-error` | p `role="alert"` | only on server refusal |
| `#fretboard-editor` | div hook, `phx-update="ignore"` | holds everything below |
| `#fretboard-mode` | segmented group | buttons `[data-value=blank|scale|chord|both]`, `aria-pressed` |
| `#fretboard-root`, `#fretboard-chord-root` | chip groups (12 buttons) | labelled "Root"/"Scale root", "Chord root"; `aria-pressed` |
| `#fretboard-scale`, `#fretboard-chord` | `<select>` (12 / 16 options) | catalog names |
| `#fretboard-degrees` | well with grid | rows Degree / Show / Highlight; cells `#degree-show-<0..11>`, `#degree-highlight-<0..11>` |
| `#fretboard-quick` | shortcut chips | `#quick-thirds`, `#quick-fifths`, `#quick-sevenths` or `#quick-add-seventh`, `#quick-all`, `#quick-reset` |
| `#fretboard-strings` | 6 chips `#fretboard-string-<1..6>` | `aria-pressed`, named by string name |
| `#fretboard-label` | segmented | `interval`, `note` |
| `#fretboard-mirror` | toggle button | `aria-pressed` |
| `#fretboard-board` | focusable container (`tabindex=0`) | `aria-activedescendant` → `#fb-pos-<s>-<f>` |
| `#fretboard-legend` | list | only mark types present |
| `#fretboard-status` | p `aria-live="polite"` | "In the session it shows as: {name} · {count} notes" / "no notes marked" |

- Blank: only `#fretboard-mode` is shown; no board, grid, legend or status.
- Mode visibility: scale → root + scale; chord → root + chord; both → scale root + scale + chord
  root + chord.
- Show button states: base `aria-disabled`/`disabled` with name "♭3, in the scale (always shown)";
  extra `aria-pressed=true`; "+" `aria-pressed=false`.
- Highlight button: disabled for the root ("always highlighted") and for hidden intervals
  ("not shown"); otherwise `aria-pressed`.
- Grid and board scroll horizontally in their own box at narrow widths (no page overflow at 320).
- Positions carry `data-kind`, `data-family`, `data-highlighted`, and text = label or note name.

## 2. Session panel

See [practice-payload.md](./practice-payload.md) § 3. Same classes as the editor at session
density; not focusable; no per-position names.

## 3. Plan screen

`#block-fretboard` chip button next to `#block-metronome` inside `#block-tools`, text
`plan.block.fretboard` ("Fretboard & scales"), `aria-pressed` from `block.tools`. Click enqueues
`set_tool` (exercises-context § 5).

## 4. Library and summary

- Exercise row material text includes "fretboard" (exercises-context § 2).
- `#summary-fretboard` in the editor summary card.

## 5. Catalog keys (both locales)

Client: `fretboard.mode.{blank,scale,chord,both}`, `fretboard.root`, `fretboard.scale_root`,
`fretboard.chord_root`, `fretboard.scale_label`, `fretboard.chord_label`,
`fretboard.scale.<12 ids>`, `fretboard.chord.<16 ids>`, `fretboard.note.{c,cs,d,ds,e,f,fs,g,gs,a,as,b}`,
`fretboard.degrees.{title,intro,degree,show,highlight,state_scale,state_chord,state_extra,
always_shown,always_highlighted,not_shown}`, `fretboard.quick.{thirds,fifths,sevenths,add_seventh,
all,reset}`, `fretboard.strings`, `fretboard.label.{title,interval,note}`, `fretboard.mirror`,
`fretboard.legend.{title,root,third,fifth,seventh,other,note,scale_layer}`,
`fretboard.family.{root,third,fifth,seventh,other}`, `fretboard.position`,
`fretboard.position_empty`, `fretboard.preview.{one,other}`, `fretboard.preview_empty`,
`fretboard.name.{over}`, `fretboard.diagram`, `fretboard.frets`, `fretboard.empty`,
`fretboard.edit_link`, `tablature.warning.{tuning_fretboard,tuning_both}`; changed text
`practice.tool.fretboard_scales`.

Server (Gettext): `fretboard.heading`, `fretboard.hint`, `fretboard.error.invalid`,
`fretboard.summary`, `fretboard.summary.blank`, `exercise.material.*` variants with fretboard,
`plan.block.fretboard`.
