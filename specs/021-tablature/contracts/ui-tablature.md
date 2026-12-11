# Contract: tablature UI (editor section, practice view, library line)

This contract gives the DOM ids and states that tests rely on. It follows design 13
(`docs/system-design/03-domain-components.md` § 13) and the prototype
`docs/system-design/screens/source/Exercicio.dc.html`. Styles use only `--fm-*` tokens
(research.md R-13).

## 1. Editor section: `#exercise-tablature` (inside `#exercise-form`, after `#exercise-info` and before the clip section)

The server renders these parts, outside the ignored container:

- `<section id="exercise-tablature" class="card" aria-labelledby="tablature-heading">`
- `<h2 id="tablature-heading">`: "Tablature" / "Tablatura"
- `#tablature-error`: a server field error (editor-form.md § 5). It is empty unless the save was
  refused.
- `#tablature-signature-dialog`, `#tablature-tuning-dialog` and `#tablature-clear-dialog` are
  `.confirm_dialog`s. They are rendered outside `#exercise-form` next to the other dialogs. Their
  buttons are:
  - `#tablature-signature-continue` and `#tablature-signature-cancel`;
  - `#tablature-tuning-continue` and `#tablature-tuning-cancel`;
  - `#tablature-clear-continue` and `#tablature-clear-cancel`.

The hook owns this container: `<div id="tablature-editor" phx-hook="TablatureEditor"
phx-update="ignore" data-initial=…>`. It holds:

| Id / selector | What | Notes |
|---|---|---|
| `#tablature-meta` | "4/4 · Standard tuning (E A D G B e)" | Updated on every signature or tuning change. |
| `#tablature-add-measure` | secondary button "New measure" | `disabled` at 16. |
| `#tablature-limit` | "You've reached the limit of 16 measures." | Visible only at 16. Text, not colour alone. |
| `#tablature-remove-measure` | secondary button "Remove measure" | `disabled` at 1. |
| `#tablature-clear` | outline button "Clear" | No dialog when there are no notes. |
| `#tablature-signature` | `role="group"` + label; buttons `#tablature-signature-4-4`, `-3-4`, `-6-8` | `aria-pressed`. Selected style is `bg.selected` with an accent border. |
| `#tablature-tuning` | `role="group"` + label; buttons `#tablature-tuning-standard`, `-drop_d`, `-half_step_down` | `aria-pressed` |
| `#tablature-hint` | the instructions line from the prototype | |
| `#tablature-well` | the scroll container, `overflow-x: auto` | Only this scrolls horizontally. |
| `#tablature-staff` | the inner staff, min-width 860 | Two measures per line. |
| `.tab-line` | one staff line | `.tab-beats` (`aria-hidden`); six `.tab-row`s, each with `.tab-string-name` (`aria-hidden`) and cells |
| `#tab-cell-{string}-{position}` | `<button type="button" class="tab-cell">` | Has `aria-label` (§ 3) and `aria-pressed` for the selected cell. Roving `tabindex` (0 on the selected cell, else on `#tab-cell-1-1`; −1 on all others). `data-bar-start` and `data-bar-end` mark the bar lines. |
| `#tablature-status` | `role="status"` (polite) | Text such as "Selected: string e · measure 1 · position 6 · fret 17", or "Select a position on the staff first." |
| `#tablature-pad` | `role="group"` "Fret"; `#tablature-digit-0` … `#tablature-digit-9`, `#tablature-erase` | 44 × 44 targets. |
| `#tablature-prev`, `#tablature-next` | position arrows | 44 × 44; `aria-label` "Previous position" / "Next position" |
| `#tablature-techniques` | `role="group"` "Technique"; `#tablature-technique-h`, `-p`, `-slide`, `-b`, `-vibrato`, `#tablature-muted` | `aria-pressed`; techniques are `disabled` on an empty or muted position. |
| `#exercise_tuning`, `#exercise_tablature` | hidden inputs | editor-form.md § 1 |

### Keyboard (focus on a staff cell)

| Key | Action |
|---|---|
| `0`–`9` | `digit` |
| Backspace, Delete | `erase` |
| ArrowLeft / ArrowRight | previous / next position, moving focus with it |
| ArrowUp / ArrowDown | towards string 1 / towards string 6 |
| Tab | leaves the staff, using the roving tabindex |

Every other function is reachable as a focusable button (FR-015, SC-006). Arrow keys call
`preventDefault`, so the well does not scroll by itself. The hook scrolls the focused cell into
view.

### Visual states

- **Selected cell.** A 2-pt inner ring in `--fm-color-accent-default` and a `--fm-color-bg-selected`
  fill. The ring makes it visible without relying on colour alone.
- **Note.** Mono 500 at 14 on `--fm-color-bg-page`, with `--fm-radius-xs` and 2-pt side padding.
- **Technique mark.** In `--fm-font-size-diagram-small` (10) with `--fm-color-accent-default`. Each
  mark is a distinct glyph (h, p, /, b, ~) and the full name is in the cell's `aria-label`.
- **Muted.** "x".

## 2. Editor summary panel (`#exercise-summary`)

There is a new row `#summary-tablature`: "Tablature: Written" or "Tablature: Blank". The
server renders it from the stored value. `renderSummary` updates it from `#exercise_tablature`
(`notes.length > 0`).

## 3. Accessible names (client catalog keys, EN and pt-BR)

| Key | EN | PT |
|---|---|---|
| `tablature.cell` | "String {string}, measure {measure}, position {position}, {content}" | "Corda {string}, compasso {measure}, posição {position}, {content}" |
| `tablature.content.empty` / `.muted` / `.fret` | "empty" / "muted" / "fret {fret}" | "vazia" / "abafada" / "casa {fret}" |
| `tablature.technique.h` / `.p` / `.slide` / `.b` / `.vibrato` | Hammer-on / Pull-off / Slide / Bend / Vibrato | Ligado ascendente / Ligado descendente / Slide / Bend / Vibrato |
| `tablature.status.selected` | "Selected: {description}" | "Selecionado: {description}" |
| `tablature.status.select_first` | "Select a position on the staff first." | "Selecione uma posição na pauta primeiro." |
| `tablature.limit` | "You've reached the limit of 16 measures." | "Você chegou ao limite de 16 compassos." |
| `tablature.warning.signature` (plural) | "{count} note will be hidden because it falls past the last measure. Hidden notes are discarded when you save." / "{count} notes will be hidden…" | "{count} nota ficará oculta…" / "{count} notas ficarão ocultas…" |
| `tablature.warning.tuning` | "Changing the tuning changes the notes that sound. Fret numbers stay the same." | "Mudar a afinação muda as notas que soam. Os números das casas continuam iguais." |
| `tablature.warning.clear` | "Erase every note in this tablature?" | "Apagar todas as notas desta tablatura?" |
| `tablature.description` (plural for measures and notes) | "Tablature in {signature}, {tuning} tuning, {measures} measures, {notes} notes" | "Tablatura em {signature}, afinação {tuning}, {measures} compassos, {notes} notas" |
| `tablature.tuning.standard` / `.drop_d` / `.half_step_down` | Standard / Drop D / Half-step down | Padrão / Drop D / Meio tom abaixo |

The server Gettext keys are the section heading, the button and dialog labels, the
`tablature.error.invalid` and `tablature.error.tuning_invalid` messages, the summary row, and the
library material texts `exercise.material.tablature` and `exercise.material.videos_and_tablature`
(plural). They are kept up to date with `mix gettext.extract --check-up-to-date`. The
`catalog_coverage_test.exs` check is extended to the new client keys in both locales.

## 4. Practice

The `#practice-material` section can hold `#practice-tablature`, as described in
[practice-payload.md](./practice-payload.md). That element:

- uses the session density: 26-pt positions, mono 13 and 22-pt line spacing;
- has a min-width of 600 with its own horizontal scroll, and a scrollbar styled for the dark
  surface (06-screens § 5, defect 2);
- is not interactive.

## 5. Library row (`/exercises`)

The material column shows one of:

- "Instructions only", when there are no clips and no tablature;
- "Tablature";
- "N videos";
- "N videos · tablature".

## 6. Layout guarantees (Playwright)

At 320 and 1440 wide:

- `document.scrollingElement.scrollWidth <= innerWidth`;
- the `#tablature-well` scrollWidth is greater than its clientWidth at 320;
- every `.tab-line` holds exactly two measures, except the last line with an odd count;
- the pad, arrow, measure, segmented and technique controls are at least 44 × 44;
- staff cells are exempt from the 44-point rule (Principle V);
- the last cell of a 16-measure staff becomes visible after scrolling the well.
