# Foundations

## 1. Color

The default theme is dark, and sections 1.1 to 1.6 give its values. Surfaces are very dark blue-grays in closely spaced steps; text is light and slightly cool; there is a single accent color, a lilac. A light theme with the same token names is in section 8.

### 1.1 Surfaces

| Token | Value | Use |
|---|---|---|
| `color.bg.page` | `#14151c` | Page background. Also the background of anything recessed inside a card: fields, wells, list rows, segmented control tracks. |
| `color.bg.surface` | `#1c1d27` | Cards and panels. |
| `color.bg.raised` | `#232532` | Secondary buttons, keys, circular buttons, plan block. |
| `color.bg.selected` | `#2c2e3d` | Selected state of chips, tabs and segments. Also the progress bar track and the avatar background. |
| `color.bg.selected-on-raised` | `#3a3d50` | Selected segment when the track is already `raised`. |
| `color.bg.nav-active` | `#25273a` | Current item in the main navigation. |
| `color.bg.day-selected` | `#20212e` | Selected day in the plan; focused block in the session. |
| `color.bg.media` | `#0c0d12` | Video area. |
| `color.bg.meter-track` | `#33355a` | Track of the per-exercise tempo meter. |
| `color.bg.inverse` | `#ececf4` | Light sign-in provider button. |

**Stacking rule.** Page, card, raised element: `page` → `surface` → `raised`. Inside a card, anything that holds user content or groups controls goes back to `page`. A `surface` card never sits inside another.

### 1.2 Text

| Token | Value | Use | Contrast on `page` / `surface` / `raised` |
|---|---|---|---|
| `color.text.primary` | `#ececf4` | Headings, values, button text. | 15.5 / 14.3 / 12.9 |
| `color.text.secondary` | `#b9bbcc` | Supporting paragraphs, inactive navigation, unselected segment. | 9.6 / 8.8 / 8.0 |
| `color.text.tertiary` | `#a3a5b8` | Field labels, captions, metadata. | 7.5 / 6.9 / 6.2 |
| `color.text.on-selected` | `#ffffff` | Text of the selected segment or navigation item. | 13.4 on `selected` |
| `color.text.on-accent` | `#14151c` | Text on the accent and on data colors. | 8.4 on the accent |
| `color.text.link` | `#c9cbff` | Inline links. Becomes `#ffffff` on hover. | 11.7 / 10.7 |
| `color.text.danger` | `#ffb4a8` | Error messages, delete confirmation. | 10.7 / 9.8 |
| `color.text.success` | `#7fd6c8` | Saved confirmation. | 10.7 on `page` |

Every text pair exceeds 4.5 to 1.

### 1.3 Borders

| Token | Value | Use | Contrast on `page` / `surface` |
|---|---|---|---|
| `color.border.subtle` | `#2c2e3d` | Cards, wells, dividers, top bar. | 1.4 / 1.3 |
| `color.border.default` | `#3a3d50` | Account menu panel, dial and chart baselines, fret dividers, spinner ring. Decorative only. | 1.7 / 1.6 |
| `color.border.strong` | `#4a4d63` | Tags, order numbers, metronome beat outlines, dial tick marks. Decorative only. | 2.2 / 2.0 |
| `color.border.control` | `#767993` | Every control that is identified by its border: fields, secondary and outline buttons, unselected chips, keys, circular buttons. | 4.3 / 3.9 |
| `color.border.neutral-emphasis` | `#6a6d85` | Neutral notice. | 3.6 / 3.3 |
| `color.border.danger` | `#ffb4a8` | Error notice, delete confirmation. | 10.7 / 9.8 |

**Control borders.** The first version of the design drew fields with `default` and outline buttons and chips with `strong`. Both fall below 3 to 1 on every surface, which does not meet the contrast requirement for user interface components. `color.border.control` replaced them on December 8, 2026, in every screen of the canvas: 4.3 on `page`, 3.9 on `surface`, 3.6 on `raised` and 3.2 on `selected`.

The split is now by function. If the border is what tells the user "this can be operated", it is `control`. If it only separates or decorates, it is `subtle`, `default` or `strong`.

### 1.4 Accent

| Token | Value | Use |
|---|---|---|
| `color.accent.default` | `#a5a8ff` | Primary button background; border of the selected state; progress bar fill; root note on the fretboard; metronome beat indicator; informational notice border. |

Contrast: 8.4 on `page`, 7.7 on `surface`, 6.2 on `selected`, 5.4 on `meter-track`.

At most one accent-filled button per visible area.

### 1.5 Data colors

Six light hues, all carrying `on-accent` text (contrast from 8.4 to 12.5).

| Hue | Value | Category | Fretboard degree |
|---|---|---|---|
| Orange | `#f2b36b` | Warm-up | Thirds |
| Lilac | `#a5a8ff` | Technique | Root |
| Teal | `#6fd3c7` | Theory | Fifths |
| Pink | `#f39ab8` | Repertoire | Sevenths |
| Blue | `#8ec5ff` | Improvisation | |
| Yellow | `#e0da74` | Ear training | Any other highlighted degree |

The two readings never appear in the same component: categories live in lists and in the plan; degrees live on the fretboard. In both cases the color accompanies text.

`color.status.recording` (`#ff8a7a`) is reserved for the recording indicator.

### 1.6 Instrument colors

| Token | Value | Use |
|---|---|---|
| `color.instrument.string` | `#5a5d75` | String line. |
| `color.instrument.fret` | `#3a3d50` | Fret divider. |
| `color.instrument.nut` | `#ececf4` | Nut, at fret 0. |
| `color.instrument.barline` | `#8a8da6` | Bar line. |

### 1.7 Palette check

The six data colors were run through a palette validator that simulates color vision deficiencies. Neither theme passes when every pair is compared.

| Theme | Result |
|---|---|
| Dark | Fails separation under simulated deuteranopia: pink (`#f39ab8`) and teal (`#6fd3c7`) come out almost identical (difference 2.4, where 8 is the target). |
| Light | Fails separation under simulated protanopia: orange (`#b35c00`) and olive (`#6f6800`) come out almost identical (1.1). It also fails for full color vision: blue (`#006fa3`) and indigo (`#4f52c9`) differ by 11.3, where 15 is the floor. |

Six hues of similar lightness cannot all stay apart, so this is not fixed by picking other hues; a search over alternatives for the light theme found nothing that passed. The consequence is a rule, not a recommendation: **a data color always comes with text.** A category shows its name; a fretboard degree shows its interval or note name.

The fretboard used to offer a "No text" label mode, which left degrees identified by color alone. It was removed on December 8, 2026. A note on the fretboard always carries its interval or its note name.

## 2. Typography

### 2.1 Families

| Token | Family | Weights | Use |
|---|---|---|---|
| `font.family.display` | Space Grotesk | 500, 600, 700 | Brand, headings, large numbers, adjustment values. |
| `font.family.body` | Inter | 400, 500, 600 | Everything else. |
| `font.family.mono` | JetBrains Mono | 400, 500 | Tablature, text inside notes, string names, note letters, numeric keypad. |

All three are openly licensed and cover Portuguese diacritics.

### 2.2 Scale

Sizes in points.

| Token | Size | Family and weight | Line height | Use |
|---|---|---|---|---|
| `font.size.timer` | 96 | display 700 | 1 | Block timer. |
| `font.size.numeral` | 72 | display 700 | 1 | Metronome tempo, tuner note. |
| `font.size.hero` | 44 | display 700 | 1.1 | Sign-in screen headline. |
| `font.size.h1` | 36 | display 700 | 1.15 | Page title; stat number (weight 600). |
| `font.size.title` | 26 | display 600 | default | Focused block name; adjustment value; sign-in card title. |
| `font.size.stat-inline` | 24 | display 600 | 1 | Inline stat value in the plan header (02 §10). |
| `font.size.h2-large` | 22 | display 600 | default | Selected block title in the plan; session summary. |
| `font.size.h2` | 20 | display 600 | default | Section heading in a card. |
| `font.size.h3` | 18 | display 600 or 700 | default | Brand; side panel heading; list value. |
| `font.size.body-large` | 17 | body 400 to 600 | 1.45 | Sign-in paragraph; name field; large primary button. |
| `font.size.body` | 15 | body 400 | 1.45 | Base text. |
| `font.size.body-small` | 14 | body 400 or 500 | 1.45 | Buttons, chips, supporting text in cards. |
| `font.size.caption` | 13 | body 400 or 500 | 1.45 | Field labels, metadata, captions. The most used size. |
| `font.size.micro` | 12 | body 400 | default | Category and metadata lines of a plan block. |
| `font.size.diagram` | 11 | body 400 | default | Fret numbers, beat counts. |
| `font.size.diagram-small` | 10 | mono 500 | default | Text inside notes; technique mark. |

The session fretboard uses 9-point text inside notes. It is the only use below 10 and should move up to 10, with 22-point notes instead of 20.

### 2.3 Rules

- Numbers that change in real time (timer, tempo, video position, ranges) use tabular figures.
- Overline (category and duration above the block name): 13, uppercase, `font.letter-spacing.overline`. It is the only use of all caps.
- Headings in sentence case: only the first word is capitalized.
- Maximum paragraph width: `size.text-measure` (640).

## 3. Spacing

Scale in points. The design uses multiples of 4 plus the half steps 2, 6, 10 and 14.

| Token | Value | Typical use |
|---|---|---|
| `space.1` | 2 | Between an item's title and subtitle. |
| `space.2` | 4 | Between a section heading and its description; inner padding of a segmented control. |
| `space.3` | 6 | Between small chips; between keys. |
| `space.4` | 8 | Between label and field; between buttons; between list items. The most used value. |
| `space.5` | 10 | Between day columns; between larger list rows. |
| `space.6` | 12 | Between icon and text; between fields of an inline form. |
| `space.7` | 14 | Inner padding of wells and steppers; between account menu items. |
| `space.8` | 16 | Between steppers; inner padding of larger wells. |
| `space.9` | 20 | Between blocks inside a card; side panel padding. |
| `space.10` | 24 | Card padding; between page columns. |
| `space.11` | 28 | Between page sections; timer card padding. |
| `space.12` | 32 | Page side margin; sign-in card padding. |
| `space.13` | 48 | Between rows when the sign-in columns stack. |
| `space.14` | 64 | Between columns and vertical margin on the sign-in screen. |

Grouping is done with `gap` on flex or grid containers, never with margins on the children.

Media-query breakpoints are the one structural literal in the stylesheet. CSS cannot read a custom property inside a media condition, so the widths in `@media (min-width: ...)` stay as numbers and are not tokens.

## 4. Radii

| Token | Value | Use |
|---|---|---|
| `radius.xs` | 4 | Top of chart bars; number background in tablature. |
| `radius.sm` | 8 | Main navigation item; degree grid buttons; segment inside a segmented control. |
| `radius.md` | 10 | Fields, square keys, list rows, notices, plan block. |
| `radius.lg` | 12 | Wells, segmented control track, day column, session block item. |
| `radius.xl` | 14 | Cards and panels. |
| `radius.pill` | 999 | Text buttons, chips, progress bars. |
| `radius.circle` | 50% | Icon-only buttons, notes, category dots, avatar. |

Normalizations relative to the design: segments use 9 (they become `sm`, 8) and the sign-in card uses 16 (it becomes `xl`, 14).

**Rule.** Shape signals function: a pill is an action or a toggle with text; a circle is an icon-only action or a data point; a rounded rectangle is a container or a field.

## 5. Borders and elevation

- Default width: `border-width.default` (1). The `emphasis` width (2) is used only on large selectable items (plan block, session block item) and on fretboard notes.
- Items with a 2-point border reserve the border even when not selected (transparent or `subtle`), so selection does not shift the content.
- Depth comes from the surface steps, not from shadow.
- There is a single shadow, `shadow.overlay`, for anything that floats above the page. Today that is only the account menu panel.
- There are no gradients, except the string line, which is drawn as the background of its own string segment.

## 6. Icons

- Stroked, unfilled, drawn on a 24 grid, with round caps and joins.
- Stroke width: 1.8 on illustrative icons (20 or larger); 2 on small action icons (12 to 18).
- Exception: play and pause are filled.
- Sizes in use: 12 and 14 inside buttons with text; 16 and 18 in icon-only buttons; 22 to 26 in feature lists and in the media area.
- An icon takes the color of the text beside it. Icons never carry a data color.
- A decorative icon is hidden from assistive technology; an icon-only button has a text label.
- No emoji.

Icons present: plus, close, play, pause, previous block, next block, arrow left, arrow right, chevron down, person, calendar, stopwatch, bar chart, music note, notice in a circle, warning triangle. A completed block uses the check mark character as text.

## 7. Motion

The design defines no animation. Every state change is instantaneous.

**Proposal.** A `motion.duration-fast` (120 ms) transition with `motion.easing-standard` on background color and border color for hover, focus and selection. Nothing else moves: the timer, the metronome beat indicator and the video bar change without interpolation because they must coincide with sound. When the system prefers reduced motion, transitions are turned off.

## 8. Themes

Dark is the default theme and the one every screen is drawn in. A light theme is defined as a **proposal**: it has a full set of color values and a specimen on the design canvas (the "Themes" board) showing the same components in both themes, but no screen has been drawn in it.

Only color changes between themes. Typography, spacing, radii, sizes and motion are shared.

### 8.1 How a theme is applied

- `tokens.json` holds the dark values. `tokens.light.json` holds the light values under the same names.
- In `tokens.css`, dark is on `:root`. Light applies when the root element carries `data-theme="light"`, or when the system asks for a light scheme and the root has no `data-theme`.
- The user's choice (system, dark, light) is a preference of the account. Where that control lives is not designed.
- Components never branch on the theme. They read tokens.

### 8.2 Light values

| Token | Dark | Light |
|---|---|---|
| `color.bg.page` | `#14151c` | `#f4f4f8` |
| `color.bg.surface` | `#1c1d27` | `#ffffff` |
| `color.bg.raised` | `#232532` | `#ececf2` |
| `color.bg.selected` | `#2c2e3d` | `#e0e1ec` |
| `color.bg.selected-on-raised` | `#3a3d50` | `#d2d4e2` |
| `color.bg.nav-active` | `#25273a` | `#e6e7f3` |
| `color.bg.day-selected` | `#20212e` | `#eeeefa` |
| `color.bg.media` | `#0c0d12` | `#0c0d12` |
| `color.bg.meter-track` | `#33355a` | `#d9daf5` |
| `color.bg.inverse` | `#ececf4` | `#14151c` |
| `color.text.primary` | `#ececf4` | `#14151c` |
| `color.text.secondary` | `#b9bbcc` | `#44475a` |
| `color.text.tertiary` | `#a3a5b8` | `#5b5e73` |
| `color.text.on-selected` | `#ffffff` | `#14151c` |
| `color.text.on-accent` | `#14151c` | `#ffffff` |
| `color.text.on-inverse` | `#14151c` | `#ffffff` |
| `color.text.link` / hover | `#c9cbff` / `#ffffff` | `#3d40b8` / `#14151c` |
| `color.text.danger`, `color.border.danger` | `#ffb4a8` | `#b3261e` |
| `color.text.success` | `#7fd6c8` | `#0b6b61` |
| `color.border.subtle` | `#2c2e3d` | `#dcdde8` |
| `color.border.default` | `#3a3d50` | `#c4c6d6` |
| `color.border.strong` | `#4a4d63` | `#a9acc0` |
| `color.border.neutral-emphasis` | `#6a6d85` | `#6a6d85` |
| `color.border.control` | `#767993` | `#7c7f99` |
| `color.accent.default`, `focus.ring-color` | `#a5a8ff` | `#4f52c9` |
| `color.status.recording` | `#ff8a7a` | `#c8321f` |
| Warm-up, thirds | `#f2b36b` | `#b35c00` |
| Technique, root | `#a5a8ff` | `#4f52c9` |
| Theory, fifths | `#6fd3c7` | `#008573` |
| Repertoire, sevenths | `#f39ab8` | `#c2255c` |
| Improvisation | `#8ec5ff` | `#006fa3` |
| Ear training, other degree | `#e0da74` | `#6f6800` |
| `color.degree.note-fill` / `note-border` | `#14151c` / `#ececf4` | `#ffffff` / `#14151c` |
| `color.degree.layer-border` / `layer-text` | `#6a6d85` / `#b9bbcc` | `#6a6d85` / `#44475a` |
| `color.degree.layer-fill` | `#3b3d4b` | `#b6b7c4` |
| `color.instrument.string` | `#5a5d75` | `#8a8da6` |
| `color.instrument.fret` | `#3a3d50` | `#c4c6d6` |
| `color.instrument.nut` | `#ececf4` | `#14151c` |
| `color.instrument.barline` | `#8a8da6` | `#5b5e73` |
| `shadow.overlay` color | `#00000073` | `#14151c29` |

`color.text.on-inverse` is new in both themes. In the dark design the sign-in provider button uses the page color for its text; the light theme needs a separate name because there the button is dark with white text.

### 8.3 Light contrast

Calculated from the values. Ratios are to 1.

| Foreground | On `page` | On `surface` | On `raised` | On `selected` |
|---|---|---|---|---|
| `text.primary` | 16.6 | 18.2 | 15.5 | 14.0 |
| `text.secondary` | 8.3 | 9.2 | 7.8 | 7.0 |
| `text.tertiary` | 5.8 | 6.4 | 5.4 | 4.9 |
| `text.link` | 7.3 | 8.0 | 6.8 | 6.2 |
| `text.danger` | 6.0 | 6.5 | 5.6 | 5.0 |
| `text.success` | 5.8 | 6.4 | 5.4 | 4.9 |
| `accent.default` | 5.7 | 6.2 | 5.3 | 4.8 |
| `border.control` | 3.6 | 3.9 | 3.3 | 3.0 |
| `status.recording` | 4.9 | 5.3 | 4.5 | 4.1 |

- White text on the accent: 6.2. White text on the six data colors: 4.6 (teal) to 6.2 (indigo).
- Accent fill on `meter-track`: 4.5.
- String line on `page`: 3.0; on `surface`: 3.3.

**Two limits.**

1. `text.tertiary`, `text.success` and the accent used as text fall to 4.2–4.4 on `bg.selected-on-raised`. Do not put them there; on that surface use `text.primary` or `text.secondary`.
2. `border.subtle`, `border.default` and `border.strong` are decorative in the light theme (1.2 to 2.2). Anything that must be seen to be operated uses `border.control`. In the light theme `border.control` is not optional: it is the border of fields, outline buttons and unselected chips.

### 8.4 What does not change

- The video area stays dark in both themes.
- The single selection rule is the same: a background one step away from its container plus an accent border. In the light theme "one step" is darker, not lighter.
- Elevation is still one level, for floating menus only; the shadow is lighter.
