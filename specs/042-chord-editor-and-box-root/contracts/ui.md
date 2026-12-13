# Contract: UI (DOM ids, hook events, strings)

**Feature**: 042-chord-editor-and-box-root. Extends
`specs/041-add-chord-diagrams-and-move/contracts/ui.md`; ids not listed keep their 041 contract.
Design: 03 §28.2–28.5; pictures `screens/exercise-editor.png`, `screens/session.png`.

## 1. Exercise editor (`/exercises/new`, `/exercises/:id`)

### 1.1 Server-rendered shell (`chord_section/1`)

| Id | Element | Change |
|---|---|---|
| `#chords-intro` | p | reworded `editor.chords.intro` |
| `#chord-editor` | div, `phx-hook="ChordEditor"`, `phx-update="ignore"` | gains `data-label-mode` |
| `#exercise_chord_label_mode` | `input type=hidden name="exercise[chord_label_mode]"` | **new**, inside `#chord-editor`, written by the hook |

### 1.2 Section head (client-rendered, inside `#chord-editor`)

| Id | Element | Notes |
|---|---|---|
| `#chord-labels` | `role="group"`, labelled by `#chord-labels-label` (`editor.chords.labels.title`) | segmented control, pressed-button form (02 segmented control) |
| `#chord-labels-notes` / `#chord-labels-intervals` | buttons, `aria-pressed` | `editor.chords.labels.note` / `.labels.interval`; switching updates `#exercise_chord_label_mode`, the box and every card at once |

### 1.3 The chord being drawn (`#chord-draw`, well ≤ 440 wide)

Order top to bottom (03 §28.5): heading, root/variation, suggestions, name + starting fret, box,
status line, fingers, barre, error, actions.

| Id | Element | Notes |
|---|---|---|
| `#chord-presets`, `#chord-preset-*` | — | **removed** (FR-012) |
| `#chord-root` | native `select` with `<label for>` `editor.chords.root` | 12 options C … B, values `C`, `C#`, …, text with `♯` |
| `#chord-variation` | native `select` with label `editor.chords.quality`; twice the root's width | 16 options in §28.7 order; text `editor.chords.quality.option {name} ({symbol})`, or the name alone for `maj` |
| `#chord-shapes` | `role="group"` labelled by `#chord-shapes-label` | `editor.chords.shapes {chord}` with the auto name |
| `#chord-shape-{0..5}` | button 120 wide, `aria-pressed` | mini box (`aria-hidden`) + caption `editor.chords.shape.open` / `.shape.fret {fret}` / `.shape.barre {fret}`; accessible name "{chord}, {caption}"; pressed = `color.bg.selected` fill and `color.accent.default` border |
| `#chord-shapes-empty` | p, `text.tertiary` | `editor.chords.shapes.empty`, only when no shape |
| `#chord-name` | text input | typing sets the name custom |
| `#chord-name-auto` | button styled as link | `editor.chords.name.auto {name}`; shown when the name differs from the automatic name and is custom |
| `#chord-fret-*` | stepper | unchanged |
| `#chord-box` | interactive box | fret number at the left when > 1 (`.chord-box__fret-number`), circles labelled in the section's mode, root circles `.chord-box__note--root`; open markers show note/interval (`.chord-box__marker--root` on an open root); **no caption** |
| `#chord-box-fingers` | div, 6 columns, 24 high, `aria-hidden` | finger under each fretted string (1–4 or T) |
| `#chord-orientation` | p, 12 `text.tertiary` | `editor.chords.caption.orientation` |
| `#chord-heard` | p, `role="status"`, `aria-live="polite"` | `editor.chords.heard {notes, name}` / `.heard.unknown {notes}` / `.heard.none`; notes joined by " · ", always note names |
| `#chord-heard-use` | button styled as link, outside the live region | `editor.chords.heard.use {name}`; shown when the recognized chord differs from root, variation or name |
| `#chord-finger-none`, `#chord-finger-{1..4}`, **`#chord-finger-T`** | chips, `aria-pressed` | `#chord-finger-T` text "T", `aria-label` `editor.chords.finger.thumb`; 1–4 `aria-label` `editor.chords.finger.number {finger}` |
| `#chord-reset` | outline button | Clear / Cancel editing keep root and variation |

### 1.4 List cards

`#chord-card-{i}` render the small box in the section's current label mode, with the fingers row
(18 high) and the fret number; no caption.

### 1.5 Hook events

| Event | Direction | Payload | Change |
|---|---|---|---|
| `fm:chords-change` | hook → `ExerciseEditor` (DOM) | `{draftTouched}` | also dispatched on label mode change |
| `chords:stored` | server → hook | `{value, label_mode}` | hook adopts both |

`exercise_editor.ts` adds `chord_label_mode` to the dirty comparison (hidden input vs baseline).

## 2. Chord box (all sizes, `assets/js/chords/view.ts`)

| Class | Mini | Small | Session | Editor |
|---|---|---|---|---|
| width | 92 | 150 | 190 | ≤ 300 |
| row / note | 16 / 10 | 30 / 22 | 38 / 26 | 44 / 28 |
| `.chord-box__name` | — | ✓ | ✓ | ✓ |
| circle text | — | ✓ | ✓ | ✓ |
| root accent | — | ✓ | ✓ | ✓ |
| open marker | `○` | note/interval | note/interval | note/interval |
| muted marker | `×` | `×` | `×` | `×` |
| `.chord-box__fret-number` (start > 1) | — | ✓ | ✓ | ✓ (14) |
| `.chord-box__fingers` | — | 18 high | 18 high | 24 high |
| `.chord-box__caption` | — | removed | removed | removed |

Each read-only box remains one `figure role="img"` whose `aria-label` is the text alternative
(FR-011); the drawing, fingers row and fret number are `aria-hidden`.

## 3. Read-only template and gallery material

`#template-chords` gains `data-chord-label-mode`; `material_view.ts` renders with it (FR-030). No
control.

## 4. Practice session (`/practice`)

| Id | Element | Notes |
|---|---|---|
| `#practice-material-chords-head` | row | title `practice.material.chords` left, control right; always shown when the block has chords |
| `#practice-chords-labels` | `role="group"` named `practice.material.chords.labels` | segmented control, 36-point options in a `bg.page` track |
| `#practice-chords-labels-notes` / `-intervals` | buttons, `aria-pressed` | start on the block's `chord_label_mode`; switching re-renders `#practice-chords` only; nothing persisted |

## 5. Strings: design key → app key (client catalog)

| Design key | App key | Status |
|---|---|---|
| `editor.chords.labels.title` | `editor.chords.labels.title` | new |
| `editor.chords.labels.note` | `editor.chords.labels.note` | new |
| `editor.chords.labels.interval` | `editor.chords.labels.interval` | new |
| `editor.chords.root` | `editor.chords.root` | new |
| `editor.chords.quality` | `editor.chords.quality` | new |
| `editor.chords.quality.option` | `editor.chords.quality.option` | new |
| `editor.chords.shapes` | `editor.chords.shapes` | new |
| `editor.chords.shapes.empty` | `editor.chords.shapes.empty` | new |
| `editor.chords.shape.open` / `.fret` / `.barre` | same | new |
| `editor.chords.name.auto` | `editor.chords.name.auto` | new |
| `editor.chords.heard`, `.heard.none`, `.heard.unknown`, `.heard.use` | same | new |
| `editor.chords.finger.number` | `editor.chords.finger.number` | new |
| `editor.chords.finger.thumb` | `editor.chords.finger.thumb` | new |
| `chord.alt.string.thumb` | `chord.alt.string.thumb` | new |
| `chord.power` | `fretboard.chord.power` | new |
| (session group name) | `practice.material.chords.labels` | new, same text as `editor.chords.labels.title` |
| `editor.chords.presets` | — | removed |
| `editor.chords.caption.first` / `.from` | — | removed |
| `editor.chords.error.empty` | same | reworded |
| `editor.chords.caption.orientation` | same | reworded |
| `chord.alt.string.open` / `.fretted` / `.finger` | same | reworded, take `{label}` |
| `editor.chords.intro` | Gettext `editor.chords.intro` | reworded |

Texts are copied from `docs/system-design/strings.en-US.json` and `strings.pt-BR.json`.
