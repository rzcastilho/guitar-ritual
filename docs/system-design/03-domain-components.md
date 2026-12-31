# Domain components

Components specific to guitar study. They reuse the general components in `02-components.md` and the tokens in `01-foundations.md`.

## 1. Plan week

Seven columns, Monday to Sunday.

- Container: a card with `space.9` (20) padding. The inner grid has a minimum width of 920 and scrolls horizontally inside the card on narrower screens.
- Grid: seven equal columns, spaced `space.5` (10).
- **Day column:** padding `space.4` (8), `radius.lg`, 1-point border, stacked with `space.4` spacing.
  - Selected day: `accent.default` border, `bg.day-selected` background.
  - Others: `border.subtle` border, no background.
- **Day header:** a frameless button, minimum height 52. Day name in display 600, 16; below it, the day total in 13 `text.tertiary`. The current day appends "· today" (· hoje) to the total.
- **Empty day:** the text "Rest" (Descanso) in 13 `text.tertiary`.

The selected day and the current day are different things: selection is a frame, today is text.

## 2. Plan block

A compact card inside the day column. It is a button: pressing it selects the block.

- `bg.raised` background, `radius.md`, padding `space.5` (10), minimum height 64, 2-point border (transparent; `accent.default` when selected).
- Three lines, spaced `space.2`:
  1. Category dot (8) and category name, 12 `text.secondary`.
  2. Exercise name, 14 weight 500, line height 1.3.
  3. Metadata, 12 `text.tertiary`: "15 min · 96→120 bpm".

Fixed metadata format: duration, middle dot, starting tempo, arrow, target tempo, unit.

## 3. Side library item

A button that adds the exercise to the selected day.

- `bg.page` background, `border.subtle` border, `radius.md`, padding 8 × 12, minimum height 56.
- Category dot (10), name (weight 500) with category and duration below (13 `text.tertiary`), plus icon on the right.
- The library header says where the exercise goes: "Tap to add to **Friday**" (Toque para adicionar em **Sexta**).

## 4. Selected block editor

A card below the week.

- Header: category and day in 13 `text.tertiary`; name in `h2-large`. On the right, a group of actions as secondary buttons with 14 text: move up, move down, previous day, next day, duplicate; "Remove block" as outline, last.
- Explanatory text for the tempo rule, 14 `text.tertiary`.
- Three steppers: duration, starting tempo, target tempo.
- Two columns: tool chips; block notes in a text area. The tools are four: metronome, tuner, recorder, Note Reader (section 29).
- With no block selected, the card shows a single sentence asking the user to select one.

## 5. Session block list

A side column with one item per block. Each item is a button.

- `bg.surface` background (focused: `bg.day-selected`), `radius.lg`, padding 10 × 14, minimum height 68, 2-point `border.subtle` border (focused: `accent.default`).
- Order number (28) on the left; name in weight 500; below, 13 `text.tertiary`: category, duration and state.
- States, always as a word: "Pending" (Pendente), "In progress" (Em andamento), "Completed" (Concluído). A completed block also swaps the number for a check mark on the accent background.
- With two or three active plans the list is one combined session grouped by plan: a heading with the plan's name above each plan's blocks, groups in plan order (name order until the user saves an order on My plans, 054), blocks inside a group in their plan's order. With one active plan there is no heading.

## 6. Block timer

The central card, centered content, padding `space.11` (28), spacing `space.9` (20).

1. Overline: category and duration.
2. Block name in `title` (26).
3. Instructions in `text.secondary`, maximum width 520.
4. Block notes, if any: a well labeled "Your notes for this block" (Suas notas para este bloco), left-aligned, preserving line breaks.
5. **Time:** `font.size.timer` (96), display 700, line height 1, tabular figures, "MM:SS" format.
6. **Transport:** previous block (circular 48), large primary button "Start" (Iniciar) or "Pause" (Pausar) with icon, next block (circular 48). Spaced `space.8` (16).
7. Informational notice when time runs out.
8. A row with "Restart timer" (Reiniciar cronômetro, outline) and "Complete block" (secondary).

The time is not announced every second to assistive technology; the end of the time is.

## 7. Tempo log

A card below the material.

- Header: `h3` heading and, in 13 `text.tertiary`, where the metronome tempo came from and what the target is.
- Action: a secondary button whose text carries the value, "Log 96 bpm clean".
- History: tokens in a wrapping row. Each token: `bg.page` background, `border.subtle` border, `radius.md`, padding 8 × 14; date in 13 `text.tertiary`; value in display 600 with "bpm".
- No history: a sentence in `text.secondary`.

## 8. Metronome

A tool panel, centered content, spacing `space.9` (20).

1. **Beat indicators:** one 18-point circle per beat of the bar, `border.strong` border, spaced `space.6` (12). The current beat is filled with `accent.default`.
2. **Tempo:** `font.size.numeral` (72), display 700, tabular figures; "bpm" beside it in `text.tertiary`.
3. **Fine adjustment:** four buttons in a four-column grid, spaced `space.4`: −5, −1, +1, +5. Height 44, `radius.md`, `bg.raised` background, `border.control` border.
4. **Actions:** "Start metronome" or "Stop metronome" (Parar metrônomo) as secondary, height 48, taking two thirds (the session's own start is the page's primary action, so a tool's start is never an accent fill); "Tap" as outline, one third.
5. **Time signature:** label in 13 and a pill segmented control with 2/4, 3/4, 4/4, 6/8.
6. **Speed trainer (052):** below the time signature, after the metronome's own controls, which stay in both modes.
   - **Mode control:** label "Mode" in 13 and a pill segmented control (02 §2.3) of two native radios, "Fixed" (default on every load) and "Speed trainer". The options are 44 high; the arrow keys move between them.
   - **Form** (shown only in Speed trainer mode): four text fields (02 §3) with a visible label above each: start tempo, target tempo, increase per step, step length in bars. Each is a numeric text field, height 44, `radius.md`, `border.control` border, tabular figures. Two fields per row while the panel is wide enough for a 120-point field, one per row below. A refused field shows `border.danger` and, below it, its message in `text.danger` with an icon (never color alone); the field points at the message with `aria-describedby` and carries `aria-invalid`. Below the fields, "At the target" is a radio group of two toggle chips (02 §2.1), "Hold at target" (default) and "Stop at target"; a 13-point note states the rule ("+5 bpm every 2 bars").
   - **Progress line:** visible only during a run, `text.primary`, 13, semibold, tabular figures: "60→80 bpm · Step 3 of 5", then "Target reached · holding". It is not a live region: each tempo change is announced once through the session's polite status region, the refusal of a start through the alert region.
   - **States:** Fixed (form hidden); trainer idle (form shown, prefilled from the focused block's tempo range); trainer invalid (errors shown, focus on the first invalid field, no sound); climbing (progress line shows the step, the tempo above shows the heard step's BPM); holding (progress line shows the target reached, the metronome keeps playing); finished ("Stop at target": playback stopped on the target's tempo, the form keeps its settings). Any manual change of tempo or a switch to Fixed ends the run and keeps the metronome at the chosen or heard tempo.

The indicator changes at the same instant as the click, with no transition. A trainer step changes the tempo only on the first beat of a bar, at the click, with the same absence of transition.

## 9. Tuner

Six states, drawn on the "States" board of the design canvas. The panel keeps the same height in all of them so the cards beside it in the tools row do not jump.

**Parts**

- **Dial:** a 72-point-high strip with a baseline in `border.default`. Tick marks rise from the baseline: center 1 × 24 in `instrument.barline`, quarter and three-quarter marks 1 × 14 in `border.strong`. The **needle** is 3 × 64 with radius 2 and moves horizontally: center means in tune, left means flat, right means sharp. The dial spans 50 cents to each side (proposed).
- **Note:** `font.size.numeral` (72), display 700; frequency beside it in `text.tertiary` with tabular figures.
- **Status line:** weight 500, announced politely. It always says in words what the needle shows.
- **Strings:** six square chips in a six-column grid, from the sixth string to the first; the chosen one follows the selection rule.

**States**

| State | What shows |
|---|---|
| 1. Before permission | Microphone icon (40, `text.tertiary`), an explanation in 14 `text.secondary` that the sound is analyzed on the device and not recorded or sent, and a full-width primary button "Allow microphone", height 48. No dial. |
| 2. Microphone denied or missing | Error notice with what to do in the browser, and an outline button "Try again". The rest of the session keeps working. |
| 3. Listening, no note | Dial without needle; a dash in place of the note, in `text.tertiary`; status "Play one string at a time". |
| 4. Flat | Needle left of center in the accent; status "18 cents flat · tighten the string". |
| 5. In tune | Needle on the center in `text.success`; status "In tune" in `text.success`, preceded by a check icon. |
| 6. Sharp | Needle right of center in the accent; status "12 cents sharp · loosen the string". |

**Rules**

- "In tune" means within 5 cents of the target. The tolerance is a proposal; the design shows only the state.
- The needle color is never the only signal: the status line states direction, amount and what to do.
- The microphone is requested only when the user presses "Allow microphone", never when the session opens.
- Needle movement is smoothed; with reduced motion requested, the needle jumps and the status text carries the reading.

**Built variants and states (043)**

The six states above are drawn; the app adds the ones the picture leaves out. The well is `#tuner` with `data-phase` (`explain`, `start`, `starting`, `listening`, `error`) and `data-status` (`none`, `flat`, `in_tune`, `sharp`), and keeps one minimum height (`--tuner-panel-measure`, 440) in every phase, so the well does not jump when the phase changes.

| State | What shows |
|---|---|
| Compact start | After the first use the explanation is gone (the flag `fretmonk:tuner:explained` in local storage). The string chips, the dial without a needle, the dash, the help sentence for the tuning, and a full-width primary "Start tuner", height 48. No microphone request until it is pressed. |
| Stop | While starting or listening the primary button becomes an outline "Stop tuner". Pressing it releases the microphone and returns to the compact start, with focus on "Start tuner". |
| Four errors | Error notice (`role="alert"`) with a title and a sentence, and an outline "Try again": denied, missing, in use, unsupported. The rest of the session keeps working. |
| Disconnection | The microphone is unplugged while listening: back to the compact start with a neutral notice (`role="status"`) above the strings. It is not restarted by itself. |
| Ambient notice | While listening, and the metronome or a playback is sounding, a neutral notice says the sound may interfere with the reading. It goes away when the sound stops. |
| String toggle | Six chips, string 6 to 1, named in the exercise's tuning (D on string 6 in Drop D). A press sets `aria-pressed="true"` and measures the reading against that string; a second press clears it and the tuner reads chromatically. |

- The reading is announced through one polite live region (`#tuner-status`); the dial is hidden from assistive technology.
- Under reduced motion the needle has no transition.
- Every chip and button is at least 44 × 44.

## 10. Recorder

Six states, drawn on the "States" board.

**Parts**

- **Record button:** full width, height 56, pill, `bg.raised`, `border.control` border, weight 600. A 14-point indicator in `color.status.recording` precedes the text: a circle when idle, a square with radius 3 while recording. While recording the border also takes `color.status.recording` and the button exposes its pressed state.
- **Elapsed time:** display 600, 36, tabular figures, followed by "of 2:00" in 13 `text.tertiary`. Below it a 6-point bar on a `bg.selected` track, filled in `color.status.recording`.
- **Review player:** a well (`bg.page`, `radius.lg`, padding 12) with a 44-point circular play button filled with the accent, a 6-point position bar and "0:00 of 0:12" in 13 `text.tertiary`.
- **Take row:** a well with a 44-point play button (`bg.raised`), date in weight 500 over duration in 13 `text.tertiary`, and a 44-point outline delete button.

**States**

| State | What shows |
|---|---|
| 1. Ready | Record button and supporting text. |
| 2. Recording | "Stop recording", elapsed time and limit bar. |
| 3. Listen and decide | Review player, then two equal buttons: "Discard" (outline) and "Keep" (secondary). Nothing is stored until "Keep". |
| 4. With saved takes | Record button, list of takes newest first, and a note that recordings stay on this device. |
| 5. Time limit reached | Informational notice "The recording stopped at 2:00", then Discard and Keep. |
| 6. No space on the device | Error notice saying to delete old recordings; the record button is disabled. |

**Rules**

- A take is at most 2 minutes. The limit is a proposal that follows from keeping recordings on the device.
- Recordings stay on the device and are never uploaded. The note in state 4 is always visible when there is at least one take.
- Proposed, not drawn: deleting a take asks for confirmation in place, with the pattern used for deleting an exercise; recording and the metronome can run together; starting a recording pauses video and audio playback.

**As built (044)**

The recorder is the third built tool well in the plan block's tools (`#recorder`, `data-phase` = `explain`, `ready`, `recording`, `review`, `error`). Every phase keeps the same minimum height (`--recorder-panel-measure`), so the well never jumps, and one polite live region (`#recorder-status`) announces changes. The build adds these variants and states to the six above:

- **Explanation:** shown before the first request for the microphone (a microphone icon, the reason and "Allow"); once accepted it is not repeated.
- **Compact start:** after the explanation, the well opens on the Record button alone, with the empty state below.
- **Four errors:** denied, missing, busy and unsupported, each a `notice-error` with `role="alert"`, `data-cause` and "Try again"; focus moves to "Try again". Kept recordings stay playable.
- **Disconnection:** the microphone unplugged while recording ends the take and opens the review with a neutral notice; what was captured can be kept.
- **Metronome notice:** a neutral notice while recording with the metronome running, saying the click is not part of the take.
- **Save failure:** "Keep" that cannot write shows an error notice (`#recorder-storage-error`, `data-cause`); the take stays in the review. When the device is full the Record button is disabled until a take is deleted.
- **Empty state:** "No recordings yet" followed by the sentence that recordings made on other devices do not show here.
- **Take row:** play button, "recorded at" label, duration and an armed-on-first-press delete button (Escape disarms; focus lands on the next play button, or on Record when the list empties).

## 11. Guitar fretboard

The most product-specific component. It exists in two densities: editor and session.

The fretboard diagram is exercise material, not a tool (section 29): it is drawn in the exercise editor and shown in the session's material card whenever the exercise has one. An exercise without a diagram shows no fretboard.

### 11.1 Structure

- Six rows, one per string, from the first (high) at the top to the sixth (low) at the bottom.
- Each row is a sequence of equal-width frets. Fret 0 is the open string.
- The string line is a 1-point horizontal stroke in `color.instrument.string`, at mid-height of the fret.
- Each fret has a 1-point divider on its right in `color.instrument.fret`. The divider of fret 0 uses `color.instrument.nut`.
- Below the strings, fret numbers 3, 5, 7, 9, 12, 15 and 17, in `font.size.diagram` (11) `text.tertiary`. When the visible range has nine frets or fewer, every fret is numbered.
- In the editor, each string's name appears on the left (mono 13, `text.secondary`, a 28-point column).
- Container: a well.

| Measurement | Editor | Session |
|---|---|---|
| Frets shown | 0 to 17, always | only the region in use, at least five frets |
| Fret height | 36 | 26 |
| Note diameter | 24 | 20 |
| Layer note diameter | 18 | 20 |
| Note text | mono 500, 10 | mono 500, 9 (see the note in `01-foundations.md`, 2.2) |
| Minimum width | 780, with horizontal scroll | the panel's width |
| Fret is clickable | yes, in Manual mode (each click applies the chosen mark) | no |

### 11.2 Notes

A circle with a 2-point border, centered in the fret, covering the string line.

| Type | Background | Border | Text |
|---|---|---|---|
| Root | `degree.root` | same as background | `text.on-accent` |
| Highlighted third (legend: Third) | `degree.third` | same as background | `text.on-accent` |
| Highlighted fifth (legend: Fifth) | `degree.fifth` | same as background | `text.on-accent` |
| Highlighted seventh (legend: Seventh) | `degree.seventh` | same as background | `text.on-accent` |
| Other highlighted degree | `degree.other` | same as background | `text.on-accent` |
| Plain note | `degree.note-fill` | `degree.note-border` | `text.primary` |
| Layer note (scale under a chord) | `degree.note-fill` | `degree.layer-border` | `degree.layer-text` |

The text inside a note is the interval (1, ♭3, 5...), the note letter, or nothing, according to the exercise's setting.

A highlighted note is filled; a plain note is hollow. The difference does not depend on hue.

**Manual marks.** In Manual mode each mark type also has its own silhouette, so no type depends on hue. The colors reuse the tokens above; the ring width is `border-width.mark-ring` (4 px). The legend swatch has the same shape as the mark.

| Mark | Shape | Fill / border |
|---|---|---|
| Note | hollow circle, 2-point border | `degree.note-fill` / `degree.note-border` |
| Root | filled square (radius `radius.xs`) | `degree.root` |
| Third | filled circle | `degree.third` |
| Fifth | filled circle with an outer ring (gap ring) | `degree.fifth` |
| Seventh | filled circle with a dashed outer ring | `degree.seventh` |
| Highlight | hollow circle with a double border | `degree.other` |

### 11.3 Variations

- **Disabled string:** the whole row takes `opacity.string-off` (0.35) and has no notes.
- **Left-handed:** the fret order is reversed; fret 0 is on the right. The numbering follows.
- **Legend:** an inline list below the fretboard, with only the types present. Each item: a note swatch (12 to 14) and a name. Text 13 `text.secondary`.
- **Status line** (editor): "Shown in the session as: **drawing name** · N notes marked · Frets A–B" (the frets are stated whenever the region is not the whole neck).
- **Region** (editor and session): the exercise keeps one region: whole neck (frets 0 to 17), a fret range, a CAGED shape or a notes-per-string position. The region only crops which notes are marked; out-of-region frets stay on the board, dimmed, in the editor, and the session shows only the region, at least five frets, and states the frets shown.
  - **Fret range:** two typeable steppers (from, to) clamped to 0–17; each bound pushes the other so from never exceeds to.
  - **CAGED:** the shape (C, A, G, E, D) follows the root and the tuning, and the window it covers is stated ("Frets 3–7"). Available in scale and chord modes.
  - **Notes per string:** a position stepper (1 to 7, or 1 to 5 for pentatonics) marking two or three notes per string. Not available for blues or chords; the option is shown unavailable, and a scale change that makes it unavailable falls back to the whole neck with a visible notice.
  - **Rules over the picture:** the CAGED and notes-per-string rules are specified by the feature spec (computed from root, scale and tuning), not by the reference picture; the picture only fixes the look of the block.

### 11.4 Accessibility

- In the editor, the fretboard is one tab stop: a focusable group whose arrow keys move a visible focus between positions (Up toward string 1, Down toward string 6, Left and Right by fret, swapped when mirrored). Each position has a full name: string, fret, note and mark type ("String B, fret 13, C, third"). In Manual mode, activating a position (click, or Enter or Space on the focused board) applies the current mark type there, and applying the same mark again removes it; in the automatic modes activating a position does nothing. The last action is announced in a status region (`#fretboard-manual-announce`), and every fret stays reachable by keyboard.
- In the session, the whole fretboard is an image with a text description that includes the drawing name.
- The legend is required whenever more than one note type is present.

**Label modes.** Text inside the notes is either the interval or the note name. There is no mode without text (see `01-foundations.md`, section 1.7).

## 12. Degree grid

A twelve-column table for showing, adding and highlighting intervals.

- Container: a well with a 15-point weight 600 heading and one explanation line in 13.
- Above the grid, shortcut chips: "Highlight 3rds", "Highlight 5ths", "Highlight 7ths" (or "Add and highlight 7th"), "Highlight all", "Clear extras and highlights".
- Grid: an 84-point label column and twelve equal columns, spaced `space.3` (6), minimum width 720 with horizontal scroll.
- **"Degree" row:** the interval in mono 13.
- **"Show" row:** a button of height 44 (Principle V), `radius.sm`, text 12. States: "scale" or "chord" (part of the base; `bg.selected` background, `border.control` border, not toggleable), "extra" (added; `bg.selected` background, `accent.default` border), "+" (not shown; transparent).
- **"Highlight" row:** a button of height 44 (Principle V), `radius.sm`, with a 16-point circular swatch. On: `accent.default` border and the swatch filled with the degree's color. Off: hollow swatch. Unavailable when the degree is not shown, and on the root, which is always highlighted.

## 13. Tablature

A graphic six-string staff. It exists in two densities.

### 13.1 Structure

- Rows as on the fretboard: a 1-point string stroke in `color.instrument.string`, string name on the left in mono 13.
- Each bar has 16 positions (4/4) or 12 (3/4 and 6/8). Each position takes 1/32 of the row width, so two 4/4 bars fill a row.
- Bar line: a 1-point divider in `color.instrument.barline` to the left of the first position of each bar and to the right of the last position of the staff.
- Above the staff, the beat count in `font.size.diagram` (11) `text.tertiary`, over the position where each beat falls.
- Every two bars the staff continues on a new row, spaced 28 (editor) or 22 (session).
- Container: a well, with a minimum width of 860 (editor) or 600 (session) and horizontal scroll.

| Measurement | Editor | Session |
|---|---|---|
| Position height | 32 | 26 |
| Fret number | mono 500, 14 | mono 500, 13 |
| Position is clickable | yes | no |

### 13.2 Note

- The number sits on a `bg.page` background with `radius.xs` and 2 points of side padding, which interrupts the string line.
- The technique mark comes right after the number, in 10, in `accent.default`: h, p, /, b, ~.
- Muted note: "x" in place of the number.

### 13.3 Selection (editor)

- The selected position has a 2-point inner ring in `accent.default`.
- A status line in 14 `text.secondary` describes the selection: "Selected: string e · bar 1 · position 6 · fret 17".

### 13.4 Editor controls

- Header: heading, a line with the current time signature and tuning, and the actions "New bar", "Remove bar" (secondary) and "Clear" (outline).
- Segmented controls for time signature and tuning.
- **Fret:** numeric keypad from 0 to 9 and "Erase".
- **Position:** arrows for the previous and next position.
- **Technique on the note:** toggle chips with the full name.

### 13.5 States built

- **Ids.** Editor: `#exercise-tablature` section, `#tablature-editor` (hook container), `#tablature-well` (the only horizontal scroll), `#tablature-staff`, cells `#tab-cell-{string}-{position}`, `#tablature-status`, `#tablature-pad` with `#tablature-digit-0`…`-9` and `#tablature-erase`, `#tablature-prev` / `#tablature-next`, `#tablature-techniques` and `#tablature-muted`. Session: `#practice-tablature`.
- **Roving focus.** Exactly one cell has `tabindex="0"` (the selected one, else the first); the others are `-1`. Tab leaves the staff; arrows, digits and Backspace work on the focused cell. The selected cell has `aria-pressed`.
- **Three warnings,** each a confirmation dialog with "Continue" and "Cancel": changing the time signature when notes would fall past the last measure (count of hidden notes, discarded on save); changing the tuning (fret numbers stay, sounding notes change); "Clear" when there are notes (no dialog on an empty staff).
- **Limit message.** At 16 measures "New measure" is disabled and `#tablature-limit` shows "You've reached the limit of 16 measures." in text. "Remove measure" is disabled at 1.
- **Empty-selection hint.** With no cell selected, `#tablature-status` reads "Select a position on the staff first." and the keypad and technique chips do nothing. Techniques are disabled on an empty or muted position.
- **Summary row and library line.** The editor summary shows "Tablature: Written" or "Blank"; the exercise list shows "Tablature" or "N videos · tablature".

### 13.6 Accessibility

- Each editor position is a button with a name: string, bar, position and content.
- Cells are 32 high, below the minimum target. The compensation is full keyboard entry (arrows, digits, Backspace) and the on-screen numeric keypad.
- In the session, the staff is an image with a text description.
- The strip and the switcher follow the tab set pattern (02 §2.4): arrows, Home, End, Enter and Space, a name for each tab, and a polite announcement of the selection.

### 13.7 Variations (049)

An exercise holds one to eight tablatures, each with an optional label (up to 40 characters, unique ignoring case and surrounding spaces) and an optional tempo hint (a whole number of BPM from 40 to 240). The order is meaningful: the first tablature is the one that opens, and it is the one the old single-tablature readers see.

- **Editor strip.** Inside `#exercise-tablature`, above the staff: the tab strip of 02 §2.4 (`#tablature-tabs`, tabs `#tablature-tab-<i>`), `#tablature-add` ("Add tablature", opens `#tablature-add-dialog` with "Blank", "Copy of current" and Cancel; disabled at 8, where `#tablature-variation-limit` explains it). New names are "Variation N", taking the lowest free number.
- **Controls of the selected tablature.** `#tablature-label` (text field with `#tablature-label-error`: over 40 characters, empty when there are two or more, or already used), `#tablature-tempo-hint` ("Tempo (BPM)", optional, `#tablature-tempo-hint-error`), then icon-only `#tablature-move-earlier`, `#tablature-move-later`, `#tablature-duplicate` and `#tablature-remove`. Removing a tablature with notes (visible or hidden) asks for confirmation in `#tablature-remove-dialog` (Continue / Cancel); a blank one is removed at once. The remove button is disabled with one tablature.
- **Announcement.** `#tablature-variations-announce` reads "{label}, {position} of {total}".
- **Warnings.** The tuning warning (13.5) counts the notes of every tablature, not only the selected one. Save is refused with a message that names the tablature when a label or tempo is invalid.
- **Switcher (read-only and practice).** `#practice-tablature-switcher` above `#practice-tablature` in the Material card (§ 29), and `#template-tablature-switcher` above `#template-tablature` in the library template view and the gallery exercise. It is the strip of 02 §2.4 without the editing controls, drawn only with two or more tablatures, with its live region (`#practice-tablature-announce`, `#template-tablature-announce`). Switching redraws the staff in place, needs no server call and works offline.
- **Practice memory.** The tablature chosen in a block is remembered on the device for the rest of that session (a reload keeps it); a new session opens on the first. The editor and the read-only views always open on the first.
- **Tempo hint in practice.** With a metronome in the block, selecting a tablature that has a tempo hint sets the metronome to it without stopping it, and the origin line reads "Variation tempo" ("Tempo da variação"). A tablature with no hint leaves the tempo of the block as it was (last logged, else start).
- **Library line and summary.** Unchanged: "Tablature" appears when any tablature has a note.

## 14. Video clip player

- **Clip selector:** inline buttons above the player. Each one: `radius.md`, minimum height 48, padding 6 × 14, name in 14 weight 500 and range in 12 `text.tertiary`. Selection follows the single rule.
- **Frame:** a well with no padding, clipping the content at the corners.
- **Video area:** 16 by 9 ratio, `bg.media` background. While the video is not playing: clip name in the top left corner (13 `text.secondary`) and the media button (72) in the center.
- **Position bar:** current time, thin progress bar, clip end time. Times in display 14 with tabular figures; the end time in `text.tertiary`. The bar represents only the clip, not the whole video.
- **Controls:** "Back to clip start" (secondary), "Loop clip" (chip), speed (pill segmented control: 0.5×, 0.75×, 1×) and, on the right, the link "Open on YouTube" in 13.

The video platform's embedded player brings its own controls. The controls above belong to the product and sit outside the video area.

A clip's start, end and name are optional (#70). Without a start it plays from 0; without an end it plays to the end of the video, and the end time reads "–" until the platform reports the length. Without a name the clip shows its video title, else "Clip n" by its place in the list (the session, which has no title, always uses "Clip n").

### 14.1 Session audio player (#70)

The audio player follows the clip player: same controls, same order, same components.

- **Track:** above the controls. When the audio host lets the page read the file (CORS), a waveform drawn on a canvas (`aria-hidden`, height `size.target-min`): the whole file in `border.subtle`, the played interval in `text.tertiary`, the part already played in `accent.default`, and a playhead in `accent.default`. Otherwise, and until the waveform is ready, the thin progress bar of the clip player (`bg.selected` track, `accent.default` value), representing only the interval. The waveform is requested only after the user presses play and never changes the player state; there is no draw-in animation.
- **Controls:** play/pause (secondary), "Back to interval start" (secondary), "Loop audio" (secondary, `aria-pressed`), speed (the clip player's pill segmented control: 0.5×, 0.75×, 1×) and the position "0:12 / 0:30" in display 14 with tabular figures.
- **Loop:** starts from the item's stored flag; the button flips it for the current play only. At the end of the interval (or of the file, without an end) a looping item goes back to its start and keeps playing.
- **Speed:** kept across items of a block; a new block goes back to 1×.

## 15. Clip and audio lists (editor)

List rows with:

- **Video clip:** 112 × 64 thumbnail with `radius.sm`; name; range in display with the duration beside it; address as a link in 13; "Loop clip" chip; remove.
- **Audio:** play button (circular outline icon button, 44, opens the preview); name; source and range in 13 `text.tertiary`; a secondary button that toggles the type ("Backing track" or "Reference"); "Loop audio" chip with `aria-pressed`, the same chip as the video row's "Loop clip"; remove.

Both rows state the range the same way (#70): "2:15–3:00", "from 0:30", "until 1:00", or "whole video" / "whole audio" when neither bound is set. The video row shows the duration only when the clip has an end.

**Audio preview (#70):** the row's play button opens the session audio player (§ 14.1) below the list, without its own Loop button (the row's chip holds that setting) and without the list. Opening the editor requests nothing; pressing the row's button again, or changing or removing the row, closes it. It mirrors the video preview opened from a thumbnail.

In the session, audio appears as a list row with a music note icon, name, type and range. Choosing a row plays it in an embedded player below the list (selected row on `bg.selected` with `accent.default`).

Built audio states: editor row (default, type toggled, loop on, preview open, removed, inline add form with validation errors, limit reached); session list (nothing selected, selected and playing, "Audio that does not play" with the metadata line replaced by a `text.danger` notice and an outline pill link "Open in a new tab").

Two documented deviations from the original drawing: (1) the editor row has no "Open link"; (2) the session row plays in an embedded player instead of an "Open" / "Open at 0:30" button.

**Read-only variant (033):** the same two rows, used by the template views (`material_view/1`), without the controls. The row carries no hidden inputs, no remove button and no toggles; the thumbnail and the play button still open the preview, which reads the row's `data-*` values. The loop is shown as the static text "Repete" when it is on, and the audio type as static text. Everything else (thumbnail, name, range, duration, source, link) is the editor row's. Below the rows, a template's tablature and diagram appear as the session's read-only renderings (§ 13.6 and the session diagram), each under its own heading; a render error leaves one plain line "Este material não pôde ser exibido." and never an error code.

## 16. Exercise list and row

The exercise list holds two kinds of item: the user's own exercises and the team's templates. They are told apart in five ways at once, so no single cue carries it.

### 16.1 Origin filter

A segmented control labelled "Show", above the search field: "All", "My exercises", "Templates". Each option carries a count in a small pill (`bg.page`, 12, tabular figures). The counts follow the search text and the category chips. It combines with both.

The status line under the filters states the split: "13 exercises: 2 yours, 11 templates". With one origin chosen it states only that one.

### 16.2 Groups

With "All" chosen the list is two sections, each with an `h2` (display 600, 20) and one sentence in 14 `text.tertiary`:

1. **My exercises**, first. "Created by you or customized from a template. Only you can see and change them."
2. **Team templates.** "Ready-made exercises you can use in your plan as they are. Customizing creates your own copy; the template stays the same."

With one origin chosen, only that section shows, heading included. An empty section keeps its heading and shows a sentence in a card: for "My exercises" with nothing created yet, "You don't have exercises of your own yet. Create a new one or customize a template."

### 16.3 Row

A page list row with four columns that wrap:

1. Category dot (12); name in display 600, 17, followed by the origin tag; below, category and origin in words.
2. Duration and tempos; below, "Default duration and tempo".
3. Attached material as text ("1 video · tablature · fretboard"); below, "Attached material".
4. Actions.

| | Own exercise | Template |
|---|---|---|
| Row background | `bg.surface` | `bg.page` |
| Tag | "Yours": pill with `accent.default` border, `text.primary`, 12, weight 500 | "Template": pill with `border.strong` border, `text.secondary`, preceded by a 12-point copy icon |
| Origin in words | "created by you" or "customized from a template" | "Fretmonk team"; adds "you have your own version" when a copy exists |
| Actions | "Edit" (outline link), "Delete" (outline; danger on confirmation) | "Customize" (outline link) only |

### 16.4 Rule: customizing copies

"Customize" on a template opens the editor with a copy. Saving it adds an exercise under "My exercises"; the template stays in the list, unchanged, and its row notes that a copy exists. A template is never edited or deleted by a user.

The plan screen's side library (section 3) must follow the same rule. In the design canvas it still hides a template once a copy with the same name exists; that is a leftover, not the intended behavior.

### 16.5 Strings

New keys are under `exercises.filter.origin.*`, `exercises.group.*`, `exercises.tag.*`, `exercises.origin.created`, `exercises.origin.customized`, `exercises.origin.hasOwnVersion` and `exercises.countSplit`. `exercises.origin.own`, `exercises.origin.template`, `exercises.count` and `exercises.empty` are superseded by them and stay in the catalogs until the app stops using them.

## 17. Minutes per day chart

Simple columns, one series.

- A 180-point-high area, 1-point baseline in `border.default`.
- Seven columns spaced `space.4`. Each bar: width 24, top with `radius.xs`, `accent.default` color, height proportional to the largest value (maximum 140, minimum 4 when the value is not zero).
- The value is written above the bar only on the largest day and on the current day, in 13 `text.primary`.
- Day labels below, 13 `text.tertiary`; the current day in `text.primary` weight 600.
- Each column shows the exact value on hover or focus.
- The chart has a text description with every value.
- No axes, no grid, no legend: it is a single series, and the card heading says what it is.

## 18. Per-exercise tempo row

- Exercise name in weight 500 on the left; on the right, the latest tempo in display 600, 18, followed by "of 120" in 13 `text.tertiary`.
- Tempo meter.
- Below, 13 `text.tertiary`: "Started at 88 bpm · 3 entries · 24 bpm to go" or "· target reached".
- Spacing between rows: 18.

## 19. Sign-in screen

- Top bar with the brand only.
- Content top-aligned, starting at `space.13` below the top bar and at the same left edge as the brand, maximum width `size.container-narrow`, two columns that stack. (The design centers the content vertically; the build aligns it with the brand and the rest of the app.)
- **Introduction column:** `hero` headline, paragraph in 17 `text.secondary`, a list of three items with a 22-point icon in the accent color, title in weight 600 and description in `text.secondary`.
- **Sign-in card:** maximum width 440, padding 32. Notice (optional), heading "Sign in" (Entrar) in 26, explanation, light provider button, privacy note in 13, the email option (spec 066: an "or" divider, a labelled address field with a one-line hint and the primary button "Send me a link"), and a final line separated by a divider with the links to the terms.
- The provider button follows the provider's brand guidelines. The symbol used in the design is a placeholder; the build uses the official four-colour "G".
- **Email option (spec 066).** Below the provider button and its note: the "or" divider (02 §5), the address field (02 §3), the hint in 13 `text.secondary` and one primary button. The card's notices (restricted, link expired, refusal, too many requests, offline) are 02 §8 notices in the `role="status"` and `role="alert"` regions above the heading. The pages that follow ("Check your email", confirmation, expired, Google account, failure) use the same card width, centred, with one `h1`.
- **Provider button.** Google's neutral theme: background `#f2f2f2`, text `#1f1f1f`, no border, hover a mix of 8 % text over the background. Height `size.button-provider` (52). The colour literals are a documented brand exception to the token rule.
- **Feature list icons.** Plan: `hero-calendar-days`; Practice: `hero-clock`; Progress: `hero-chart-bar` (the nearest Heroicon to the design's glyph).

## 20. Gallery plan card

Used in the gallery grid (`repeat(auto-fill, minmax(320px, 1fr))`, gap 16).

- Card: `bg.surface`, `border.subtle`, `radius.xl`, padding 20, column with gap 14.
- Title in display 600, 18; author below in 13 `text.tertiary` ("by [author]" or "Fretmonk team").
- Description in 14 `text.secondary`.
- Tags: level first, then topics. Each is the outline tag from `02-components.md`, section 8.
- Footer pinned to the bottom, separated by a `border.subtle` divider: load on the left ("5 days · 225 min", 14, tabular figures) and an outline pill link "View plan" on the right.
- The whole card is not a link; only "View plan" is. This keeps one target per card.

Above the grid: a segmented control for the source ("Team plans", "Community plans"), a search field, and two groups of toggle chips (level, topic). A status line under the filters states how many plans are shown. With no result, a card-sized empty state says to clear the search or change level and topic.

## 21. Published plan view

Read-only page for one gallery plan.

- **Header:** back link, title in `h1`, "by [author] · load" in `text.tertiary`, tags, description limited to `size.text-measure`. Actions on the right: primary "Copy to my account", an outline "Report" and, last, "Share".
- **Share (061):** a secondary button (02-components.md §1 Button) with a share icon, the last control of the header's actions, so the page keeps one accent fill. It is shown on every readable plan, for a visitor and a signed-in reader, and not on the exercise page nor on the not-available, sign-in-required and too-many-requests states. Where the device has a share menu it opens it with the plan title and the preferred address; otherwise it copies that address. A status line (`role="status"`, 02-components.md §8 Notices) under the button reads "Link copied" and clears after four seconds. When copying is refused, a labelled read-only field (02-components.md §3 Text field) with the address replaces the status, selected so it can be copied by hand. Closing the share menu shows nothing.
- **Copied panel:** appears after copying. A card with an accent border, heading "Plan copied to your account", a sentence asking whether to practice from it starting today, and two buttons: "Not now" (outline) and "Make this the active plan" (primary). After the answer the panel states the outcome and offers "Open the plan". The primary button in the header becomes "Copy again" in the secondary style.
- **Week:** the plan week from section 1 with no selection, no editing and no day totals emphasis. It scrolls sideways inside its card below 920.
- **Exercises:** a list of wells, each with the category dot, name, a one-line description, and what it carries ("1 video · tablature · fretboard" or "Instructions only").
- **What the copy includes:** a side card listing what comes with the copy and stating that the copy is independent of the original.

Copying never changes the active plan by itself; the question is always asked.

## 22. Report panel

Opens below the published plan header when "Report" is pressed.

- Card with heading "Report this plan" and a sentence saying the report goes to the team and the author is not told who reported.
- **Reason:** a group of four toggle chips of which one is chosen (inappropriate content, copyright violation, broken or malicious link, other). Choosing one releases the previous one.
- **Comment:** optional multi-line field.
- Actions: "Cancel" (outline) and "Send report" (secondary, not primary: reporting is not the page's main action).
- Sending with no reason shows a message in `text.danger` above the actions, announced immediately. After sending, the panel is replaced by a neutral notice saying the plan stays visible until the team decides, and the header button reads "Report sent".

## 23. Plan list row

Used on "My plans".

- Row: `bg.surface`, `radius.xl`, padding 16 × 20, wraps. Every active plan's row has an accent border (up to three plans can be active at once); the others `border.subtle`.
- Left: name in display 600, 18; summary below in 13 `text.tertiary` ("5 practice days · 3h 55 a week" or "No blocks yet"); then the tags.
- Tags: "Active" (accent border, primary text; on every active row), "Published in the gallery" and "Copied from [author]" (outline), "Removed from the gallery by the team" (danger border and text).
- Actions on the right, in this order: "Open" (outline link), "Activate" (secondary; on an inactive plan) or "Deactivate" (outline; on an active plan), "Publish" or "Update publication" (secondary), "Remove from gallery" (outline; only when published), "Duplicate" (outline), "Delete" (outline).
- With two or more active plans, each active row also has "Move up" and "Move down" (secondary text buttons, 44-point targets) that save the order of the active plans (054). The first row's Move up and the last row's Move down are `aria-disabled` with a hint. Without a saved order the plans are in name order; the first move saves the whole arrangement.
- Delete asks for confirmation in place: the first press turns the button into "Confirm deletion" with danger border and text; the second press deletes.
- Activating a fourth plan is refused with a notice that names the limit of 3 and says to deactivate one. Activating an active plan and deactivating an inactive one change nothing.

**Built deviations.** `/plans` is built (see `06-screens.md`). Delete is offered on an active plan too (the confirmation says the plan is active and whether other active plans stay active), Rename is added. Publishing is built (`03 §24`): the tags "Published in the gallery", "Unpublished changes" and "Withdrawn by the team" are shown, while the publish, update and withdraw actions are on the Plan screen and not in the row. The armed delete button reads "Confirmar exclusão".

**Empty state.** With no plans, the list is replaced by a card with a heading, a paragraph explaining what a plan is, and two choices side by side as wells: start from a ready-made plan (link to the gallery) or build from scratch.

## 24. Publish panel

Opens below the list for one plan.

- Heading names the plan: "Publish "[name]" to the gallery" or "Update the publication of "[name]"".
- Fields: title (large field, height 48, text 17), description (multi-line, with a hint on what to write), level (single choice chips), topics (multiple choice chips).
- **Two lists side by side**, each a well: "Becomes public" (the week, the full exercises, video and audio links, display name) and "Stays private" (block notes, tempo history and sessions, recordings, email). The lists are always visible; they are the consent text.
- Actions: "Cancel" and the primary "Publish to the gallery".
- One error message at a time appears above the actions: no title, no blocks, or no topic.

## 25. Landing page

The public entry page, for visitors who are not signed in. It is the only marketing surface and the only page that uses the effects listed in 25.2. Signed-in users who open the root address go straight to their plan.

### 25.1 Sections, in order

| Section | Content |
|---|---|
| Top bar | Sticky, translucent `bg.page` at 82% with a 14-point background blur and a `border.subtle` line below. Lockup on the left; anchor links to the sections in the middle; "Sign in" (outline) and "Start free" (primary) on the right. Container 1240. |
| Hero | Centered. A status tag ("Free · in the browser · in Portuguese and English") with a `text.success` dot; the headline; a paragraph in `text.secondary` up to 640 wide; the primary action "Start with Google" (height 56, text 17, arrow icon) and the outline "See how it works"; a one-line note in 13 `text.tertiary`. |
| Product demo | A framed, non-interactive reduction of the practice screen, 1120 wide: session block list, block timer, metronome and a fretboard box. Below it, one button to pause or resume the motion. |
| Facts strip | Four facts on a `#181922` band between `border.subtle` lines: value in display 600, 36; label in 14 `text.tertiary`. Only facts about the product (price, tools, installs, languages). No usage numbers until there are real ones. |
| Features | Eyebrow, heading and paragraph, then seven cards in a wrapping row: two wide ones (weekly plan, fretboard) and five narrow ones (metronome and tuner, tablature, video, progress, recorder). Each card has a title (display 600, 22), two sentences, and a small static illustration made from the real components. |
| How it works | Three numbered steps on the `#181922` band. |
| Ready-made plans | Heading with an outline action "Sign in to see the gallery", and three team plans as gallery cards without the "View plan" link. |
| Questions | Six questions as native disclosure elements, 880 wide. |
| Closing call | A rounded panel (radius 28) with the full symbol at 56, a headline, a sentence and the primary action. |
| Footer | Lockup, terms, privacy and the language switch. |

Every call to action leads to sign-in. There are three primary buttons on the page (top bar, hero, closing), never two in the same view.

### 25.2 Effects reserved for this page

These do not appear inside the product.

| Effect | Value |
|---|---|
| Hero background | Three layers: an accent radial glow at the top center (`accent.default` at 20% opacity, fading to nothing), a fainter `text.success` glow on the right, and vertical 1-point lines every 104 points at 3% white, recalling frets. |
| Gradient word | One word of the headline ("ritual") is filled with a left-to-right gradient from `accent.default` to `text.success`. One word, once on the page. |
| Glow shadow | The hero's primary button and the demo frame cast an accent-tinted shadow (`0 12px 40px -8px` at 50% and `0 60px 140px -40px` at 35%). |
| Feature card gradient | The two wide cards have a faint diagonal gradient from `#1f2030` to `bg.surface`. |
| Outlined numerals | Step numbers are display 700, 56, drawn as a 1.5-point accent outline with no fill. Decorative and hidden from assistive technology. |
| Large radii | `radius.landing-card` (20) on feature cards and the demo frame, `radius.landing-panel` (28) on the closing panel. Inside the product the largest radius stays `radius.xl` (14). |

`#181922` (band background) and `#1f2030` (gradient start) are not tokens. If the landing page is built with the product's token set, add them as `color.bg.band` and `color.bg.surface-tint`; they are proposed, not yet in `tokens.json`.

### 25.3 Type

- Headline: display 700, fluid from 40 to 84 (`clamp(40px, 6.2vw, 84px)`), line height 1.02, letter spacing −0.02em, balanced wrapping.
- Section headings: display 700, fluid from 30 to 48, line height 1.08, letter spacing −0.01em.
- Eyebrow: 13, weight 600, uppercase, `font.letter-spacing.overline`, in the accent.
- Body in sections: 17 `text.secondary`.

These sizes are above the product scale in `01-foundations.md` and are used only here.

### 25.4 The demo

- It is a picture of the product, not the product: it is exposed to assistive technology as a single image with a description, and nothing inside it takes focus.
- Two things move: the timer counts down and the metronome's beat indicator advances at 104 bpm, with a glow on the current beat. There is no sound.
- The "Pause demo" button below the frame stops both. With reduced motion requested, the demo starts paused.
- The fretboard and tablature in the demo and in the feature cards show real music (the A minor pentatonic), not random dots. Keep it that way; guitarists will check.

### 25.5 Copy rules

- Claims are limited to what the product does: free, runs in the browser, Google sign-in, two languages, recordings stay on the device, media by link.
- No testimonials, user counts, ratings or press logos until real ones exist.
- The answers under "Questions" restate product decisions from the macro specification. When a decision changes, the answer changes with it.

### 25.6 Not designed

- Phone-width layout. Sections wrap, and that has not been looked at.
- The English version (the copy exists in `strings.en-US.json`).
- The light theme version.
- Terms and privacy pages, and the behavior of the language switch.
- Link preview image and page description for search engines.

## 26. Tool and system states

The "States" board also defines loading, saving and offline states. They are described in `04-patterns.md`, sections 3.1 and 3.2.

### 26.1 Offline practice (065)

The practice screen can start with no connection from the plan kept on the device. It uses the same components as the live session; only these states are added.

- **Plan from line.** `#practice-plan-from`: one line in `text.secondary`, 13, directly below the offline banner (04 §3.2), reading "Plan from {when}" with the time the plan was last confirmed by the server, written in the user's language and time zone. No accent colour, no live region (it is static). It exists only while the kept plan is shown; when the live plan replaces it, the line is removed and `#practice-status` announces "Plan updated." politely.
- **Media notice.** In the place of the video and the audio list of each block, `#practice-media-offline-<block_id>`: the neutral notice of 02 §8, "Videos and linked audio need a connection. They come back when you are online." Replaced in place by the player when the connection returns.
- **Entry not kept.** `#practice-alert` shows once either "This entry could not be kept on this device. Free some space or reconnect before closing the page." or "An entry could not be saved."
- **Back to practice.** On the offline notice page, when a kept plan covers today and the path is not `/practice`, a primary button "Back to today's practice" (`#offline-notice-back-to-practice`) is the only accent fill of the page. No link when there is no usable plan.
- **Sign-out warning.** In the account menu, pressing "Sign out" with entries not yet sent opens `#sign-out-warning` in place of the button: a plural sentence ("{count} entry is not saved yet. It will be lost if you sign out now. Wait for the connection, or sign out anyway." / "{count} entries are not saved yet…"), the danger-outline "Sign out anyway" (`#sign-out-confirm`) and the secondary "Stay signed in" (`#sign-out-cancel`). Focus moves to the sentence; Escape or "Stay signed in" restores the button. With nothing pending, sign-out stays one step.

All targets are at least 44 px and nothing overflows from 320 to 1920 px. The texts are in the client catalog and in `strings.*.json` (`practice.offline.*`, `offline.notice.backToPractice`, `account.signOut.*`).

## 27. Session tools row

In the practice session, the tools chosen for the current block sit in one card directly under the timer card, in the main column. There is no separate tools column.

- **Four tools:** metronome, tuner, recorder and Note Reader. The fretboard and the chord diagrams are not tools; they are exercise material (section 29).
- **Card:** `bg.surface`, `border.subtle`, `radius.xl`, padding 24. Header: "Block tools" (`h2`, display 600, 20) on the left and "Set in the plan for this block" in 13 `text.tertiary` on the right.
- **All tools at once.** Every tool chosen for the block is visible; there are no tabs. Each tool is its own well: `bg.page`, `border.subtle`, `radius.lg`, padding 20, with the tool's name as `h3` (display 600, 16) and the tool content from sections 8 to 10 below it.
- **Row.** The wells wrap in a row with a 16 gap and stretch to equal height. Each takes a base width of 300, one share of the remaining space, and a maximum width of 520, so a single tool does not stretch across the card.
- **Order:** metronome, tuner, recorder, Note Reader.
- **No tools:** the card keeps its header and shows one sentence in `text.secondary`.
- **Page order in the main column:** timer, tools, exercise material, tempo log.

On a phone the wells stack one per row in the same order, so the metronome is directly under the timer.

## 28. Chord diagram

A chord box: one chord as a grid of six strings and five frets, with the name above it. An exercise holds zero or more chords, in an order the author sets. Since December 13, 2026 a chord also knows its root and variation, which lets the box show intervals and lets the editor suggest shapes. The same day the box changed: fingers moved under the box, the circles show notes or intervals, and the starting fret is a number at the left.

### 28.1 Data

| Field | Meaning |
|---|---|
| Name | Free text, required: "Am7", "F", "Lá menor". |
| Root | One of the twelve notes. Optional in stored data: chords saved before December 13 have none. |
| Variation | One of the sixteen chord types of section 28.7. Optional, like the root. |
| Starting fret | 1 to 15. The fret that the top row of the box stands for. |
| Per string, 6th to 1st | Muted, open, or fretted on one of the five rows; a fretted string may carry a finger: 1 to 4, or T for the thumb. One note per string. |
| Barre | Optional: the row it is on and the string it starts from; it always runs to the 1st string. |

The exercise also stores one **label mode** for all its chords: notes (the default) or intervals. It decides the text inside the circles. Fingers are not a mode: they always show under the box.

An exercise holds at most 12 chords; at the limit the add action is disabled and the hint `editor.chords.limit` is shown. The name is limited to 30 characters (the design sets no maximum). A chord must have a name and at least one fretted note or a barre. Shapes wider than five frets cannot be drawn. Tuning is assumed standard, and there is no left-handed mirror yet.

### 28.2 Box

- **Orientation:** strings are vertical, the 6th (low) on the left and the 1st on the right; frets run top to bottom.
- **Grid:** six equal columns, one per string, with the string line at the center of its column; five equal rows. Lines are 2 points in `color.border.neutral-emphasis`. Fret lines run only between the two outer strings.
- **Top edge:** when the starting fret is 1, the nut: a 5-point line in `color.text.primary`. Otherwise an ordinary fret line, and the starting fret is shown at the left.
- **Starting fret number:** only when the starting fret is above 1. The bare number ("5") in the mono typeface, 12, weight 500, `text.secondary`, to the left of the box, vertically centered on the first row, ending 2 points before the box's left edge (4 points inside it in the editor size, where the outer string sits further in). It replaces the caption "first position" / "from fret 5", which no longer exists.
- **Note:** a filled circle centered on the string, in the middle of its row, with the note name or the interval inside it, in the mono typeface, weight 500, `color.bg.page`.
- **Barre:** a pill in `color.text.primary`, as tall as 62% of a note, from the starting string's center to the 1st string's center, drawn under the notes.
- **Name:** display 600, 17, centered above.
- **Fingers row:** below the box, six equal columns aligned with the strings, 18 high. Under each fretted string, its finger (1 to 4, or T) in the mono typeface, 13, `text.secondary`. Blank under open and muted strings and under a fretted string with no finger set. The row keeps its height when empty, so boxes side by side stay aligned.

**Label mode.** One setting changes the text in every circle and above every open string:

| Mode | Text in a circle | Marker above an open string |
|---|---|---|
| Notes (default) | The note name: "A", "C♯". Sharps only. | The note name |
| Intervals | The interval from the root: 1, ♭2, 2, ♭3, 3, 4, ♭5, 5, ♯5, 6, ♭7, 7. The second reads "9" in the variations that also have a third (add9, 9). | The interval |

- A muted string shows `×`; a fretted string shows nothing above the box. Markers are in the mono typeface, 12, `text.secondary`. `○` is used only in the mini size.
- **Root color.** When the chord has a root, every circle that is the root is filled with `color.accent.default` instead of `color.text.primary`, and an open root's marker takes the accent too. This is the one data color in the box, and it never carries meaning alone: the text in the circle says the same thing.
- A chord with no root cannot show intervals; it shows notes, with nothing highlighted.

| Size | Width | Row height | Note | Use |
|---|---|---|---|---|
| Mini | 92 | 16 | 10, no text | Suggested shapes in the editor |
| Small | 150 | 30 | 22 | Chord cards in the editor's list |
| Session | 190 | 38 | 26 | Exercise material in the session |
| Editor | up to 300 | 44 | 28 | The box being drawn |

The mini box has 1-point lines, a 3-point nut, 8-point markers (`○` for open strings), plain circles with no text and no root color, and no name, fingers row or fret number of its own.

### 28.3 Text alternative

The box is exposed as one image with a sentence that states everything it shows, string by string: the state of the string, then the note or interval of the current mode, then the finger when one is set. "Am: 6th string muted; 5th string open, A; 4th string at fret 2, E, finger 2; …; barre at fret 1". The thumb reads "thumb". The drawing, the fingers row and the fret number are hidden from assistive technology. Keys: `chord.alt.*`.

### 28.4 In the session

A block inside "Exercise material", after the tablature and before the fretboard. Its head is one row: the title "Chords" (13 `text.tertiary`, like the other material subheads) on the left and, on the right, the label mode as a segmented control: "Notes", "Intervals" (36-point options in a `bg.page` track, group name "Show inside the notes").

- The control starts on the mode the exercise's author chose.
- Changing it affects only what the player sees in this session. It does not change the exercise and is not remembered.
- The boxes sit in a wrapping row with gaps of 20 by 32, inside a well (`bg.page`, `border.subtle`, `radius.lg`, padding 20), in the author's order. Read-only.

### 28.5 In the editor

A section "Chord diagrams" between the tablature and the fretboard.

**Section head.** Title and one sentence on the left; on the right the label mode control, labelled "Show inside the notes": "Notes", "Intervals". The sentence also says that fingers appear below each string. It sets the mode stored with the exercise and applies at once to the box being drawn and to the chord cards. Changing it marks the exercise as unsaved.

Below the head, two parts side by side that stack when narrow.

**The chord being drawn** (a well, at most 440 wide), top to bottom:

1. Heading: "New chord" or "Editing [name]".
2. **Root and Variation:** two native selects side by side, the variation twice as wide. Root lists the twelve notes, C to B, with sharps. Variation lists the sixteen types of section 28.7, each as its name followed by its symbol in parentheses when it has one. A new chord starts on C major. These replace the row of common-chord chips.
3. **Suggested shapes for [chord]:** up to six buttons, 120 wide, in a wrapping row. Each holds a mini box and a caption saying where it is played: "open strings", "fret 5", "fret 5 · barre". The list follows the two selects (section 28.7). Choosing a shape copies its notes, fingers, barre and starting fret into the box; the name is not touched. The button whose shape equals the box is pressed: `color.bg.selected` fill and `color.accent.default` border. With no shape to suggest, one sentence in `text.tertiary` says so and points to the box.
4. **Name** field and a **Starting fret** stepper (two 44-point round buttons around the value). The name is automatic, the root plus the variation's symbol ("Am7"), and follows the selects until the author types in the field. From then on it is the author's, and a link under the field, "Back to the automatic name (Am7)", restores it.
5. **The box**, interactive. Every cell is a 44-point button: pressing an empty cell puts that string's note there; pressing the note removes it and leaves the string open. Every marker above the box is a 44-point button that switches the string between open and muted. The last note placed carries a 2-point accent ring. A new chord starts with all six strings muted. The starting fret number sits at the left as in every size (14 here). Under the box, the fingers row (24 high, 15) and then one line in 12 `text.tertiary`: "Fingers below each string · 6th string on the left".
6. **What was drawn** (a status line in a bordered strip, 14, announced politely): "Notes: A · E · G · C · recognized as Am7." It reads "No note marked yet." when the box is empty and "no recognized name" when the notes match none of the sixteen types. When the recognized chord differs from the selects or from the name, a link "Use [name]" sets root, variation and name from it. Recognition is described in section 28.7.
7. **Finger:** chips "No number", 1, 2, 3, 4 and T (thumb) for the ringed note. The choice appears at once in the fingers row, not in the circle; disabled, with a hint, when no note is ringed.
8. **Barre:** a toggle chip. When on, two segmented controls appear: "At fret" (the five frets of the box, by their real numbers) and "From string" (6th to 2nd).
9. One error message at a time, in `text.danger`, announced immediately: no name, or nothing marked.
10. Actions: "Add chord" or "Save chord" (secondary); "Clear" or "Cancel editing" (outline). Clear keeps the root and variation and empties the rest.

Changing root or variation never moves the notes already in the box: it changes the suggestions, the automatic name, which circles take the root color, and what intervals mode shows.

**Chords in this exercise:** cards 200 wide in a wrapping row, each a well with the small box, in the section's label mode, and four controls: move earlier, move later (44-point round buttons; the unavailable one is disabled at 40% opacity), "Edit" and "Remove". The card being edited takes the selected state (`color.bg.selected` background, `color.accent.default` border). An exercise holds at most 12 chords; at the limit "Add chord" is disabled and a hint says so. An exercise saved with the earlier "fingers" mode opens in notes. Editing a chord saved without a root opens it on C major, and the status line then offers the recognized chord. With no chords, one sentence in `text.tertiary`.

Adding, editing, reordering or removing a chord marks the exercise as unsaved; chords and the label mode are stored when the exercise is saved.

### 28.6 Elsewhere

- Exercise list: the material column counts them ("3 chords").
- Editor summary card: a row "Chords" with the number of diagrams or "None".

### 28.7 Chord theory: variations, suggested shapes, recognition

**Variations.** Intervals are in semitones above the root. A tone in the last column may be left out of a shape.

| Variation | Symbol after the root | Intervals | Semitones | May omit |
|---|---|---|---|---|
| Major | (none) | 1 3 5 | 0 4 7 | |
| Minor | m | 1 ♭3 5 | 0 3 7 | |
| Dominant 7th | 7 | 1 3 5 ♭7 | 0 4 7 10 | 5 |
| Major 7th | maj7 | 1 3 5 7 | 0 4 7 11 | 5 |
| Minor 7th | m7 | 1 ♭3 5 ♭7 | 0 3 7 10 | 5 |
| Sus2 | sus2 | 1 2 5 | 0 2 7 | |
| Sus4 | sus4 | 1 4 5 | 0 5 7 | |
| Major 6th | 6 | 1 3 5 6 | 0 4 7 9 | 5 |
| Minor 6th | m6 | 1 ♭3 5 6 | 0 3 7 9 | 5 |
| Add 9 | add9 | 1 3 5 9 | 0 4 7 2 | |
| Dominant 9th | 9 | 1 3 5 ♭7 9 | 0 4 7 10 2 | 5 |
| Diminished | dim | 1 ♭3 ♭5 | 0 3 6 | |
| Half-diminished | m7♭5 | 1 ♭3 ♭5 ♭7 | 0 3 6 10 | |
| Diminished 7th | dim7 | 1 ♭3 ♭5 6 | 0 3 6 9 | |
| Augmented | + | 1 3 ♯5 | 0 4 8 | |
| Fifth (power chord) | 5 | 1 5 | 0 7 | |

Names come from the `chord.*` keys, which the fretboard already uses; "Minor major 7th" exists there and is not offered here. Standard tuning: the open strings, 6th to 1st, are E A D G B E.

**Suggested shapes.** The shapes are computed, not taken from a hand-made chord dictionary. A shape qualifies when all of this holds:

- It sits in a window of four frets, with the window starting anywhere from the nut to fret 10. Open strings are used only in the two lowest windows.
- The lowest sounding string is the 6th, 5th or 4th and plays the root. Strings below it are muted. Strings above the shape may be muted too.
- Every sounding string plays a tone of the chord, and every tone is present except those that may be omitted.
- It sounds at least four strings; a power chord needs only three. The shape always reaches the 3rd string or higher.
- The fretted notes span at most four frets, and a shape with open strings does not go above fret 4.
- It needs at most four fingers. A barre is assumed when two or more notes share the lowest fret, the barre would reach the last sounding string, and the shape has four or more fretted notes.

Qualifying shapes are ranked: lower on the neck, fewer fingers, smaller span, more strings and more open strings rank higher; muted strings above the shape and omitted tones rank lower. Up to six are shown, and the first picks are one per combination of bass string and open or closed position, so the list spreads over the neck instead of showing six near-copies. Finger numbers are assigned automatically.

The common shapes come out as expected (open C, G, D, Am, Em; barre F and Bm; open Am7, E7, Cmaj7). Suggestions further up the neck can carry finger numbers a teacher would write differently. They are a starting point, which is why choosing one only fills the box.

**Recognition.** The notes sounding in the box are reduced to their distinct pitch classes. Each is tried as the root, the bass note first, against the sixteen variations; a match needs every sounding note to be a tone of the variation and no required tone missing. When the match's root is not the bass note, the name is a slash chord: "C/G". Nothing matched means no name is offered.

**Found in other chord editors and not designed here:** a variable number of frets in the box, other tunings and string counts, more than one mark on a string, and hearing the chord played back.

## 29. Material and tools

Everything shown beside the timer is one of two kinds. The kind decides where it lives in the session and who decides whether it shows.

| | Material | Tool |
|---|---|---|
| What it is | Content that belongs to the exercise | An instrument that works the same for any exercise |
| Who makes it | The exercise's author, in the editor | Nobody; it ships with the product |
| During practice | Read, watched or listened to | Operated |
| When it shows | Whenever the exercise has it | When switched on for the block in the plan |
| Where | "Exercise material" card | "Block tools" card |

| Resource | Kind |
|---|---|
| Instructions, tablature, chord diagrams, fretboard diagram, video clips, audio | Material |
| Metronome, tuner, recorder, Note Reader | Tool |

Rules that follow:

- Material never has a switch. If an author draws it, the player sees it.
- The plan's block editor offers exactly the four tools.
- Order inside the material card: tablature, chords, fretboard, video clips, audio.
- A new kind of resource is classified with the three questions in the first table before it is designed.

Until December 12, 2026 the fretboard was a tool, switched on per block, and showed a generic scale for exercises that had no diagram. Blocks saved with that switch on need no migration beyond ignoring it: the diagram now shows on its own. A free fretboard reference, not tied to an exercise, would be a real tool; it does not exist and is not planned here.

## 30. Note Reader

A tool well that listens to the guitar through the microphone and shows the note being played, with its octave, its frequency and how far it is from the note in cents, plus a short trail of the notes just played (issue #104, feature 046). It needs no exercise, no owner and no tuning choice: it reads any pitch from about 70 Hz to 1,400 Hz and names it, sharp or flat by the block's tuning. The analysis runs on the device; nothing it hears or reads is recorded, stored or sent (`04-patterns.md`, section 4.4).

It is the fourth built tool well, after the recorder (section 27). It is the tuner's sibling: the same microphone, the same one-time explanation flag, the same four microphone errors. Where the tuner answers "is this string in tune?", Note Reader answers "which note is this?".

**Composition**

- **Root:** `<section id="note-reader" class="note-reader" aria-labelledby="practice-tool-note_reader-heading" data-phase>`. The well heading is the `h3` `practice.tool.note_reader`. `data-has-reading` is `"true"` or `"false"`. Every phase keeps one minimum height (`--note-reader-panel-measure`, 320), so the well does not jump when the phase changes.
- **Display block**, painted in place on every frame and never announced: the note with octave (`output#note-reader-note`, display 700 at `font-size.numeral`, tabular figures, `text.primary`; the dash `—` in `text.tertiary` when there is no reading); the solfege line (`p#note-reader-solfege`, 16 weight 500, `text.secondary`, pt-BR only); the detail line (`p#note-reader-detail`, 13 `text.tertiary`, tabular figures) with the frequency and the cents, or "Play a note" with no reading.
- **Trail:** `ol#note-reader-trail`, labeled "Notes just played", the last eight stable notes oldest first, each a note trail entry (`02-components.md`, section 11); the entries wrap. It stays on screen after a reading clears and is emptied on Stop and on a block change.
- **Announcement:** `p#note-reader-announce` (visually hidden, `role="status"`, polite). It changes once when a note becomes stable and differs from the last announced one; frequency, cents and clearing are never written to it.
- **Start button:** `button#note-reader-start`, a full-width **secondary** button, height 48, not the accent fill, so a session with a tuner block keeps two accent fills and the conformance allowance for `/practice` stays at two. While starting or listening it becomes the outline `button#note-reader-stop`. Under `prefers-reduced-motion` no transition applies.

**Phases** (`data-phase`)

| Phase | What shows |
|---|---|
| `explain` | Microphone icon, the explanation sentence (`#note-reader-explanation`) and a secondary "Allow microphone" (`#note-reader-allow`). Shown until the shared flag `fretmonk:tuner:explained` is set by the tuner, the recorder or Note Reader. |
| `start` | The display block with the dash, the empty trail and "Start Note Reader". A neutral notice (`#note-reader-disconnected`) first when the microphone was unplugged. No microphone request until the button is pressed. |
| `starting`, `listening` | The display block, the trail, "Stop Note Reader", and in `listening` the neutral ambient notice (`#note-reader-ambient`) while the metronome or playback sounds. |
| `error` | `div#note-reader-error` (`notice-error`, `role="alert"`, `data-cause` = `denied`, `missing`, `in_use` or `unsupported`) with the tuner's wording, and "Try again" (`#note-reader-retry`). |

**Focus**

| Action | Focus after |
|---|---|
| Allow, Start, Try again | `#note-reader-stop` |
| Stop | `#note-reader-start` |
| A new error | `#note-reader-retry` |
| Displaced by the tuner or the recorder | unchanged |

**One microphone at a time.** Starting the tuner or the recorder stops Note Reader, which returns to its start state with an empty trail; starting Note Reader stops the tuner and, during a recording, ends the take into its review.

No sound is made and nothing is written to the device apart from the shared flag. The plan chip is `button#block-note_reader` (`02-components.md`, section 2.1).

## 31. Week streak

How many weeks in a row the user has practiced, shown where the user looks for progress: the Progress screen (feature 062) and the session summary. A week counts when it holds at least one completed session; weeks run Monday to Sunday in the user's own time zone (the device date for the summary, the dates already stored for the Progress screen). It is a quiet record, not a game: no points, no levels, no notification, no loss language. It is private to the owner and never leaves the account: it is not in a publication, a plan copy, an export or a measurement event, and no tier gates it.

It is built from three parts: the Card (`02-components.md`, section 5) for the Progress block, the Stat (section 10) for the two figures, and the Small marks (section 11) for the seven days.

**Figures**

| Figure | Meaning |
|---|---|
| Current | Consecutive counted weeks ending this week, or ending last week while this week has no session yet |
| Longest | The longest run of counted weeks in the whole history; never smaller than the current one |

**States** (`data-state` on the Progress block; the summary has only `figures` and `saved`)

| State | When | What shows |
|---|---|---|
| `none` | No completed session ever | The invitation "Finish your first session to start a streak." and nothing else |
| `running` | This week already has a session | Current, Longest, the seven days |
| `pending` | Last week counted, this week has no session yet | Current (still the earned number), the note "One session this week keeps it going.", Longest, the seven days |
| `ended` | Earlier weeks counted, but not last week and not this one | The statement "Your last streak was N weeks. A session this week starts a new one.", Longest, the seven days |
| `failed` | The figures could not be loaded | "Your streak could not be loaded. Reload the page to try again." in the same block; the rest of the screen is unaffected |
| `saved` (summary only) | The device has no snapshot yet (first visit offline) | "Session saved. Your streak appears when the connection returns." |

**Composition: Progress** (`/progress`)

- **Root:** `<section id="progress-streak" class="week-streak week-streak-card" aria-labelledby="progress-streak-heading" data-state>`, a Card (`bg.surface`, `border.subtle`, radius `xl`), placed after the page header and before the week bar `#progress-week-nav`. It describes the current week and the whole history, so browsing weeks never changes it. It is drawn only on the connected mount.
- **Heading:** `h2#progress-streak-heading`, fixed text "Your practice streak", `font-size.h3`, weight 600.
- **Stats:** `#progress-streak-current` and `#progress-streak-longest`, each a label (`text.secondary`, caption) over a value (`font-size.h3`, weight 600, with the plural unit). Side by side from the `sm` breakpoint (`04-patterns.md`, section 1.4), stacked below it. `#progress-streak-keep` (pending) and `#progress-streak-ended` (ended) are caption lines in `text.secondary`.
- **Days:** `ol#progress-streak-days`, accessible name "This week", seven items `#progress-streak-day-1` to `-7` (Monday to Sunday), each with `data-practiced` and `data-today`. It is a keyboard stop (`tabindex="0"`) with the focus ring.

**Composition: session summary** (`/practice`)

- **Root:** `div#practice-summary-streak` (`data-kind="figures"` or `"saved"`), inside `#practice-summary`, after `#practice-summary-line` and before `#practice-summary-tempos`, drawn by the practice hook in compact density (no card, no heading).
- **Figures:** `#practice-summary-streak-current` (`font-size.h3`, weight 600, "N weeks in a row"), `#practice-summary-streak-longest` (`text.secondary`, "Longest streak: N weeks"), `ol#practice-summary-streak-days` with items `#practice-summary-streak-day-1` to `-7`.
- **Offline:** the figures are projected on the device from the last snapshot the server sent plus the sessions waiting in the outbox, so the session just finished counts. When the server confirms the fact, the block is redrawn in place with the server's figures. The redraw does not move focus and is not announced; the summary heading already took focus when the summary opened.

**The seven days.** Each day is a mark with a short label under it; the three states differ by shape, never by color alone:

| State | Mark | Label |
|---|---|---|
| Practiced | Check on an `accent.default` disc | Weekday abbreviation |
| Neutral (no session, or not yet reached) | Small dot (`border.neutral.emphasis`) | Weekday abbreviation |
| Today | Ring in `accent.default` around the mark (a practiced today is the disc plus the ring) | The word "Today", `text.primary`, weight 600 |

A neutral day is a day, not a miss: no red, no amber, no cross, no struck-through text. Each item carries visually hidden text for assistive technology: the weekday name, then "practiced", "today" or "today, practiced"; a neutral day announces only its name. The marks are not interactive, so the 44-point target rule does not apply; each item is at least 36 points wide and the seven always fit one row from 320 to 1920 points. Under `prefers-reduced-motion` no transition applies, and nothing animates in either case.

**Copy rules.** The copy states what is true and what the next session does. It never uses a word of loss or pressure and never an exclamation mark. Banned in both languages, checked by `test/fretmonk_web/streak_copy_test.exs`: English "lost", "lose", "broken", "break", "failed", "fail", "reset", "behind", "risk"; Portuguese "perdeu", "perdida", "perder", "quebrou", "quebrada", "falhou", "zerou", "zerada", "atrasado", "risco". The `failed` state is about loading the figures, not about the user.

**Tokens.** Only tokens: `bg.surface`, `border.subtle`, `text.primary`, `text.secondary`, `accent.default`, `bg.page`, `border.neutral.emphasis`, `font.size.h3`, `font.size.caption`, the `space` scale, radius `xl` and the circle radius. The CSS lives between `@tokens-only begin week-streak` and `end week-streak` in `assets/css/app.css`. No danger or warning color is used.

**Where the strings live.** Server (Gettext): `progress.streak.*`. Device (`assets/js/i18n/locales`): `practice.summary.streak.*`. Weekday names reuse the existing plan-day entries.

## 32. Sign-in method row

One way to sign in, shown on the Sign-in methods screen (`06-screens.md`, section 8, spec 067). It is the Card (`02-components.md`, section 5) as a row: text on the left, one action on the right, wrapping the action under the text when the row is narrow (from 320 points). It is not a list row of the plan or the gallery: it has no drag handle, no selection and no link.

| Part | Content | Style |
|---|---|---|
| Name | "Google" or "Email" (`h2`) | `font.size.h3`, weight 600 |
| Address | The method's address, user data (`data-user-data`) | `text.primary`, wraps anywhere |
| Added | "Added on <date>" in the account's language | `text.secondary` |
| Missing | "Not connected", instead of address and added | `text.secondary` |
| Action | Outline "Remove", outline "Add", or the Google button of the provider (`google-button`) | 44-point target |

**States** (`data-connected` on the row)

| State | Action | Notes |
|---|---|---|
| `true`, two methods | "Remove" | Opens the removal dialog |
| `true`, one method | "Remove", `aria-disabled="true"`, `aria-describedby="sign-in-methods-last-hint"` | Focusable, inert, 60% opacity; the hint sentence says why |
| `false` | "Add" (Email) or "Add with Google" (Google) | Email opens the address form under the row |

The rows come in the fixed order Google, Email. Tokens only: `bg.surface`, `border.subtle`, `text.primary`, `text.secondary`, `font.size.h3`, the `space` scale and radius `xl`. No accent fill belongs to the row; the form's submit is the one accent fill of the page while it is open. The CSS is the `.sign-in-method-*` block of `assets/css/app.css`.
