# General components

Each component lists anatomy, variants, measurements in tokens, states and accessibility requirements. Measurements are in points.

Hover, focus and disabled states are not in the design. The general rules proposed for them are in `04-patterns.md`, section 3, and apply to every component below.

## 1. Button

A button is an action. Navigation between screens uses a link, even when it looks like a button.

### 1.1 Variants with text

All of them: pill shape (`radius.pill`), minimum height `size.target-min` (44), text at `font.size.body-small` (14) or 15.

| Variant | Background | Border | Text | Weight | Padding | Use |
|---|---|---|---|---|---|---|
| Primary | `accent.default` | none | `text.on-accent` | 600 | 10 × 22 | The most important action on the page: "Practice today" (Praticar hoje), "Save exercise" (Salvar exercício), "New exercise" (Novo exercício). |
| Secondary | `bg.raised` | `border.control` | `text.primary` | 500 | 8 × 16 to 18 | Supporting actions that change something: "Add clip" (Adicionar trecho), "Duplicate" (Duplicar), "Complete block" (Concluir bloco). |
| Outline | transparent | `border.control` | `text.primary` | 500 | 8 × 16 to 18 | Exit or lower-weight actions: "Cancel" (Cancelar), "Clear" (Limpar), "Remove block" (Remover bloco), "Sign out" (Sair). |
| Danger, on confirmation | transparent | `border.danger` | `text.danger` | 500 | 8 × 16 | Second step of a deletion: "Confirm deletion" (Confirmar exclusão). |
| Light | `bg.inverse` | none | `text.on-accent` | 600 | 12 × 20 | Only the provider button on the sign-in screen. Height 52, text 16. |

**Large primary.** On the timer: height `size.button-hero` (56), minimum width 160, padding 12 × 28, text 17, 16-point icon.

**With icon.** Icon before the text, 12 to 16, spaced `space.4` (8).

**Full width.** In narrow panels the button takes the whole row (for example "Start metronome" (Ligar metrônomo), height 48).

### 1.2 Icon-only button

| Variant | Size | Shape | Background | Border | Use |
|---|---|---|---|---|---|
| Circular | 44 | circle | `bg.raised` | `border.control` | Minus and plus on steppers. |
| Large circular | 48 | circle | `bg.raised` | `border.control` | Previous and next block. |
| Circular outline | 44 | circle | transparent | `border.control` | Remove a list item. |
| Square | 44 | `radius.md` | `bg.raised` | `border.control` | Position arrows in tablature. |
| Media | 72 | circle | `accent.default` | none | Play and pause over the video. 26-point icon in `text.on-accent`. |

Every icon-only button has a text label for assistive technology.

### 1.3 Key

Used in the tablature numeric keypad.

- 44 × 44, `radius.md`, background `bg.raised`, border `border.control`.
- Text in `font.family.mono`, 16.
- Spacing between keys: `space.3` (6).

### 1.4 Rules

- One primary button per visible area.
- Button text starts with a verb and says what happens: "Log 96 bpm clean" (Registrar 96 bpm limpo), not "OK".
- A destructive action takes two steps on the same button: the first press changes the text and color to the danger variant; the second executes.
- Buttons that toggle a state expose that state to assistive technology (pressed or not).

## 2. Selection: the single rule

Four components represent a choice. All follow the same visual rule.

> **Selected** = `bg.selected` background + `accent.default` border.
> **Not selected** = transparent background (or `bg.raised` on keys) + `border.control` border (or `border.control` on keys).
> Text does not change color in chips. In segmented controls, which have no per-item border, text goes from `text.secondary` to `text.on-selected`.

The accent color as a background is reserved for actions (the primary button), never for a selected state.

### 2.1 Toggle chip

Turns an option on and off, or picks one of several.

- Pill, minimum height 44, padding 8 × 14 to 16, text 14, weight 500.
- **Compact:** height 40, padding 6 × 14 (long lists of scales and chords). **Minimum:** height 36, padding 4 × 12, text 13 (category filter in the side library).
- With a color dot before the text when it represents a category or a mark type (dot of 10 to 14).
- Spacing between chips: `space.3` to `space.4` (6 to 8), wrapping.

Uses: block tools, exercise category, category filter, scales and chords, "Loop clip" (Repetir trecho), "Mirror for left-handed" (Espelhar para canhoto), mark type on the manual fretboard, the reason of a report (a radio group, above).

**As a radio.** When the chips pick exactly one of several, each chip is a `<label>` around a native radio input in a `fieldset` with a `legend`. The radio is visually hidden but stays focusable, so arrow keys move the choice and the checked state is exposed natively; the selected chip takes the single rule above, and a keyboard focus ring shows on the chip. The 44-point target is the chip.

### 2.2 Square chip

For short values in the mono font.

- 48 × 44, `radius.md`, mono text 14.
- Not selected: `bg.raised` background, `border.control` border. Selected: the single rule.

Uses: root note (twelve notes), CAGED shape, tuner string, strings in use (minimum width 64).

### 2.3 Segmented control

One choice among two to four options that switches content or mode.

**Rectangular.**

- Track: `bg.page` background, `radius.lg`, padding `space.2` (4), spacing between items `space.2`.
- Item: minimum height 44, padding 6 × 16, `radius.sm`, text 14, weight 500.
- Selected: `bg.selected` background, `text.on-selected` text. Others: transparent, `text.secondary`.
- The track hugs its content; it does not span the full width, except for the tool tabs.

Uses: what to show on the fretboard, fretboard region, note text, tablature time signature and tuning, tool tabs in the session.

**Pill**, for use inside `raised` areas or next to other controls.

- Track: `bg.raised` background, `radius.pill`, padding 4.
- Item: height 36, minimum width 52 to 56, padding 4 × 10, text 13, weight 500.
- Selected: `bg.selected-on-raised` background, `text.on-selected` text.

Uses: video speed, metronome time signature.

In the app the rectangular control is the class `.segmented` and the pill control is `.segmented .segmented-pill`. The theme choice in the account menu uses the rectangular control, with its three items sharing the menu's width on one row.

When a segmented control switches a content panel, it is exposed as a tab set to assistive technology. When it only picks a value, each item is a button that reports whether it is pressed.

### 2.4 Tab strip

One choice among two to eight named panels of the same kind, where the names are user text (the labels of an exercise's tablatures). It is a tab set: `role="tablist"` with the accessible name "Tablatures" (editor) or "Variations" (read-only views), and `role="tab"` items with `aria-selected`.

- Row of tabs that never wraps. It scrolls horizontally inside its own container (04 §1.3), so the page never overflows from 320 to 1920 points; spacing between tabs `space.3` (6).
- Tab: minimum height and width 44, padding `space.3` × `space.8`, `radius.sm`, text 14, weight 500, no wrapping.
- Not selected: transparent background, `border.default` border, `text.secondary` text (`text.primary` on hover).
- Selected: the single rule above (`bg.selected` background + `accent.default` border), and the weight rises to bold, so the state is never carried by color alone (04 §4.5).
- The text of a tab is a text node, never HTML. A tab with no label shows the placeholder "Tablature" / "Tablatura".
- Editor variant: the strip sits in a row with its "Add tablature" outline button, which keeps its place while the tabs scroll. The controls of the selected panel follow the strip: a text field (§ 3) for the label, a numeric field for the optional tempo, and icon-only buttons (§ 1.2) to move it earlier or later, duplicate and remove. Tabs are draggable for pointer reorder; the buttons are the keyboard path.
- Read-only variant (practice, library template view, gallery exercise): the same markup without the editing controls. It appears only with two or more panels; with one, no strip, label or announcement is drawn.
- Keyboard: Arrow Left and Right move focus with wrap-around, Home and End go to the ends, Enter or Space selects. A polite live region announces "{label}, {position} of {total}" after a selection, add, move or remove.
- Reduced motion: the color and background transitions drop to zero. Forced colors: the selected tab keeps its border.

Uses: the tablature variations of an exercise (03 §13.7).

## 3. Text field

- Label above the field: `font.size.caption` (13), `text.tertiary`, spaced `space.4` (8). Every field has a visible label.
- Field: `bg.page` background inside a card, `bg.surface` directly on the page; 1-point `border.control` border; `radius.md`; padding 10 × 14; minimum height 44; text 15 in `text.primary`.
- **Prominent field** (exercise name): height 48, padding 12 × 14, text 17.
- **Text area:** padding 12 × 14, three initial rows, resizable vertically only.
- **Time field** (start and end): tabular figures, with "0:00" as placeholder.
- **Select variant** (Reminders time, 063): a native `<select>` drawn with the field's own classes: same background, border, radius, padding, minimum height 44 and text size; the platform arrow stays (`appearance` is left to the browser so the list opens natively on every device). Visible label above, focus ring as the field's. Values are fixed options (quarter hours 00:00 to 23:45, 24-hour), never free text.
- Placeholder text describes the format ("https://…", "e.g. slow demonstration"); it never replaces the label.

**Error.** The message appears right below the field or the form, in `text.danger`, 14, and is announced to assistive technology. It says what is wrong and how to fix it.

**Inline form.** Fields side by side, wrapping, bottom-aligned, spaced `space.6` (12); the add button is the last item. Proportions used: address 3, each time 1, name 2.

## 4. Stepper

For integer values with a fixed step: duration, tempos, frets, position.

- Container: `bg.page` background, `border.subtle` border, `radius.lg`, padding `space.7` (14), inner spacing `space.4`.
- Label: 13, `text.tertiary`.
- Row: circular "−" button (44), value, circular "+" button (44), pushed to the ends.
- Value: `font.family.display`, 26, weight 600. Unit beside it: 14, weight 500, `text.tertiary`.
- Several steppers side by side: flex basis of 200 to 240, spaced `space.8` (16), wrapping.
- The buttons have an accessible label that includes the stepper's name ("Increase Duration").
- At a limit the value stops; the corresponding button becomes disabled.

## 5. Card and well

**Card.** Groups a section.

- `bg.surface` background, 1-point `border.subtle` border, `radius.xl`.
- Padding `space.10` (24). Side panels: `space.9` (20). Timer card: `space.11` (28). Sign-in card: `space.12` (32).
- Spacing between inner blocks: `space.9` (20); in simple cards, `space.8` (16).
- Header: `h2` heading and, optionally, one description line in 14 `text.tertiary`, spaced `space.2`. Header actions sit on the right and drop below when width runs out.
- **Emphasis card:** `accent.default` border instead of `subtle`. Single use: completed session summary.

**Well.** A recessed area inside a card.

- `bg.page` background, 1-point `border.subtle` border, `radius.lg`, padding `space.9` (20), the same in the stepper, the publish lists and the practice tool wells.
- Uses: stepper, degree grid, fretboard and tablature container, block notes.

**List row.** A list item inside a card.

- `bg.page` background, 1-point `border.subtle` border, `radius.lg` (or `md` for single-line items), padding 10 to 12.
- Content: main text in weight 500 and, below, metadata in 13 `text.tertiary`; actions on the right.

**Page list row.** An exercise list item, directly on the page: `bg.surface` background, `radius.xl`, padding 16 × 20, columns that wrap.

**"Or" divider (spec 066).** Separates two ways of doing one thing inside a card (sign-in: Google, then email). A one-word label in 13 `text.secondary`, centred between two 1-point `border.subtle` rules that fill the row, gap `space.6` (12); `role="separator"`, no interaction.

## 6. Navigation

### 6.1 Top bar

- 1-point bottom line in `border.subtle`. No background of its own.
- Container: maximum width `size.container`, padding 14 × 32, items vertically centered, spacing 12 × 32, wrapping.
- Order: brand, main navigation (takes the free space), account menu.
- **Phone and tablet header (below 1024).** Two rows: the brand and the account menu on the first, the main navigation on the second, wrapping onto more lines instead of scrolling sideways. From 1024 the bar is one row. Every top bar is 73 high at desktop width, whether it holds the navigation or only the brand.
- **Brand:** the lockup from `05-brand.md`: the reduced symbol at 24 and the text "Fretmonk" in display 700, 18, with a gap of `space.4` (8).

### 6.2 Main navigation

- Inline links, spaced `space.2` (4), wrapping.
- Item: padding 12 × 14, `radius.sm`, weight 500, `text.secondary`, no underline.
- Current item: `bg.nav-active` background, `text.on-selected`, weight 600, and marked as the current page for assistive technology.

### 6.3 Account menu

- **Trigger:** outline pill, height 44, padding 4 × 14 × 4 × 4, with a 36-point avatar, name in 14 weight 500 and a 14-point chevron down. It reports whether the panel is open.
- **Panel:** width `size.menu-width` (280), never wider than the screen minus 32; `bg.surface` background, `border.default` border, `radius.xl`, `shadow.overlay`, padding 16, inner spacing 14; right-aligned to the trigger, 8 below it.
- Content: 48-point avatar with name (weight 600) and email (13, `text.tertiary`, breaking anywhere); provider in 13 `text.secondary`; actions as full-width outline buttons: "Reminders" (opens the reminders screen), then "Install app" (variant below), then "Export my data" (opens the export screen), then "Delete account" (opens the delete screen), then "Sign out".
- Preferences: the language (one option per supported language, each in its own language, first in the list), the theme (System / Dark / Light) and the session-end animation (On / Off, 05 §3), each a full-width segmented control (§2.3) under a 13 `text.secondary` label. A choice applies at once; if it cannot be saved, the previous choice comes back and a status message says so.
- **Avatar:** a circle with the photo; without a photo, `bg.selected` background with a person icon.
- **"Install app" variant (064):** a full-width outline button (`#account-install-button`, 44-point target) between "Reminders" and "Export my data", in a container (`#account-install`) that is hidden until the page decides. Three states: *hidden* when the page already runs as an installed window (`display-mode: standalone`, iOS `navigator.standalone`) or after the install finished in this page load; *prompt* when the browser offered installation, where the button starts the browser's own dialog and carries no `aria-expanded`; *manual* when it did not, where the button toggles an explanation panel (`#account-install-help`) and reports it with `aria-expanded`. A dismissed dialog falls back to *manual*; the entry stays. The panel sits under the button: `bg.page` background, `border.default` border, `radius.md`, padding 10, 13 `text.secondary`, an ordered list of three steps and one sentence about other browsers, breaking anywhere so it never overflows at 320 wide. It collapses when the menu closes. The entry is identical for Free and Pro and stores nothing.
- It closes with Esc, on an outside click, and when the trigger is activated again. On open, focus moves to the first item; on close, it returns to the trigger.

### 6.4 Back link

Above the page title, in 13, no underline, with an arrow: "← Back to exercises" (← Voltar aos exercícios).

- It is the first item of the page header's left side, directly above the `h1` and aligned with its left edge. In the app it is the `back_link` component in the page header's `back` slot.
- Colour `text.link`; the arrow is an icon hidden from assistive technology, so the catalog text has no arrow.
- The 44-point target extends above and below the text with an absolutely positioned `::before` (inset `space.7`), so the link adds no space of its own between the header and the title.

### 6.5 Text link

A link that navigates to another screen from inside a header or a card, such as "Meus planos" on the Plan screen: `text.link`, weight 500, underlined at rest, 44-point target; the hover changes the colour to `text.link-hover`. Inline links inside running text (`.inline-link`) are underlined too and keep the 44-point target through vertical padding. It is not a button: it has no border and no fill (`.text-link`).

## 7. Page header

- On the left: back link (optional), `h1` title, subtitle in `text.secondary`, stacked with `space.3` (6) spacing and a maximum width of `size.text-measure`.
- On the right: the page's primary action or a summary (stats, progress bar).
- The two sides align on the baseline and stack when width runs out.

## 8. Notices

A strip inside a card or form. Padding 12 × 14, `radius.md`, `bg.page` background, text 14.

| Type | Border | Icon | Announcement | Use |
|---|---|---|---|---|
| Informational | `accent.default` | none | polite | Restricted area; block time is up. |
| Neutral | `border.neutral-emphasis` | notice in a circle, `text.secondary` | polite | Sign-in canceled. |
| Error | `border.danger` | warning triangle, `text.danger` | immediate | Sign-in failed. |

The text starts with a short phrase in weight 600 that names the situation, followed by the explanation and what to do.

**Inline confirmation.** Plain text in `text.success`, 14, next to the action: "Saved. View exercises" (Salvo. Ver exercícios).

**Confirmation of a destructive action in place.** A neutral notice that opens below the action instead of a dialog, for example withdrawing a publication on the Plan screen: a heading that names the item, one sentence on the consequence, then "Cancel" (outline) and the confirm button (outline, armed in `text.danger` and `border.danger`). It takes focus when it opens, and Cancel returns focus to the button that opened it. The danger colour on the confirm button is allowed because it is a confirmation (`06-screens.md` section 2).

**Tag.** Outline pill, padding 4 × 12, text 13 `text.secondary`. Use: "Sample data" (Dados de exemplo); "Read-only" (Somente leitura), on an exercise or plan kept above the Free limit (spec 068, `read_only_tag/1`).

**Limit (Neutral notice, spec 068).** The Neutral notice also explains a refused action on the Free tier (`limit_notice/1`, `role="alert"` and `tabindex="-1"`, focus moved to it when it appears, so the refusal is announced at once). The lead phrase in weight 600 names the limit and its number, then one sentence says what to do now, then the line "Pro raises this limit". The notice has an icon and text, never colour alone, no price and no purchase control. Every number is read from `Fretmonk.Entitlements`.

**Pro tag (spec 069).** The Tag variant that marks a control of a Pro tool on a Free account, beside the control: the text "Pro" (same in both languages), never colour or an icon alone. It follows the Tag measurements above and is linked to the control it marks through `aria-describedby`; the control stays focusable and keeps its name. A Pro account never sees it. Hooks: `pro.tag`; element ids `pro-tag-<tool>` or `<control-id>-pro-tag`.

**Pro explanation (Informational notice, spec 069).** Choosing a Pro tool on Free does not open a dialog and does not block: the Informational notice (`accent.default` border, no icon) opens in the flow right after the control's row (`#pro-explanation`, `role="status"`, polite). The lead phrase in weight 600 is "Part of Pro." (Parte do Pro.), then one sentence saying what the tool does (`pro.explain.<capability>`); no price, no purchase control, no trial wording. It has a close button (icon-only, `aria-label` "Close") and closes on Escape or on the next activation of another control. Focus stays on the control; nothing is trapped, and it never covers the timer or any running tool. At most one is open. The refusal of a save that carries Pro material is the Limit notice above (Neutral, `role="alert"`, `pro_notice/1`), not this notice.

**Empty state.** A paragraph in `text.secondary` in place of the list, saying what is missing and how to resolve it. No illustration.

## 9. Bars

| Bar | Height | Track | Fill | Use |
|---|---|---|---|---|
| Progress | 8 | `bg.selected` | `accent.default` | Session progress. |
| Thin progress | 6 | `bg.selected` | `accent.default` | Position within the video clip. |
| Tempo meter | 8 | `bg.meter-track` | `accent.default` | The path from the first logged tempo to the target. |

All are pills, with the value exposed to assistive technology and a text beside them carrying the numbers.

## 10. Stat

A card with one prominent number.

- Padding `space.9` (20), inner spacing `space.3` (6).
- Label: 13 `text.tertiary`. Value: display 600, 36, line height 1.1, tabular figures. Note below: 13 `text.tertiary`.
- Laid out in an auto-fitting grid with a minimum column of 220.

**Inline stat** (plan header): label in 13 and value in display 600, 24, with no card.

## 11. Small marks

| Mark | Measurements | Use |
|---|---|---|
| Category dot | circle of 8 (block), 10 (library) or 12 (list) | Always followed by the category name. |
| Order number | 28-point circle, text 13 weight 600, `border.strong` border | Block position in the session. Completed: `accent.default` background, `text.on-accent` text, check mark. |
| Inline definition list | label on the left, value in `text.secondary` on the right, 1-point `border.subtle` line below | Summary of attached material. |
| Note trail entry | `bg.raised` surface, 1-point `border.subtle` border, `radius.md`, padding `space.2` (4) by `space.5` (10), text 13 weight 600 with tabular figures in `text.primary`; non-interactive | One note just played in the Note Reader trail (`03-domain-components.md`, section 30). Entries wrap with `space.4` (8) between them; the newest is not color-coded, because order carries the meaning. |

## 12. Dialog

A modal confirmation or question, opened with the browser's modal dialog, so focus is held inside and Escape closes it.

- **Position.** Centered in the viewport on both axes. When the content is taller than the viewport minus `space.10` on each side, the dialog scrolls inside itself.
- **Width.** At most `min(600, viewport − 48)`.
- **Surface.** `bg.raised`, 1-point `border.control` border, `radius.lg`, padding `space.10` (24).
- **Backdrop.** `bg.scrim`: `#0b0c12` at 72 % in the dark theme, `#1c1d27` at 40 % in the light theme.
- **Title and text.** The title is a level 2 heading. The text below it is in `text.secondary`, with `space.4` (8) between title and text.
- **Actions.** `space.10` (24) below the text, spaced `space.6` (12), wrapping. The confirming action comes first, then the secondary or outline one that cancels.
