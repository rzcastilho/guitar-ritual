# Fretmonk design system

The product was first designed under the name Guitar Ritual and was renamed Fretmonk on December 9, 2026; the repository and the macro specification still carry the old name.

Documentation for implementing the Fretmonk interface. It describes what the published design uses (color, typography, spacing, components) and records the rules that keep the screens consistent with each other.

## Where the values come from

Every value was extracted from the design canvas as published on December 8, 2026. The canvas has eleven screens (Landing page, Sign in, Sign in with error, Plan, Session, Create exercise, Exercise list, Progress, Gallery, Published plan, My plans) and three specification boards (States, Brand, Themes). Contrast ratios were calculated from the colors; nothing was measured on a rendered screen.

This documentation contains two kinds of content:

- **Extracted.** It is in the design. This is most of the content.
- **Proposed.** It is not in the screens and was added because the implementation needs it: focus ring, hover and disabled states, transition duration, and the whole light theme. Every proposed item is marked as such in the text and, in the token files, with `"proposed": true`.

## A note on language

The design's interface copy is in Portuguese. These documents quote labels in English, taken from `strings.en-US.json`. Where it helps to locate a control in the design, the original Portuguese label follows in parentheses. The English copy was written for this documentation and has not been reviewed by a native editor.

## Files

| File | Content |
|---|---|
| `01-foundations.md` | Color, typography, spacing, radii, borders, elevation, icons, motion, themes. |
| `02-components.md` | General components: buttons, chips, segmented controls, fields, cards, navigation, notices, lists, bars. |
| `03-domain-components.md` | Guitar and practice components: week, block, timer, metronome, tuner, recorder, fretboard, tablature, player, chart, gallery, plan list, publishing, reporting, landing page. |
| `04-patterns.md` | Layout and responsiveness, interaction states, loading, saving, offline, accessibility, copy and language. |
| `05-brand.md` | Name, wordmark, symbol, lockup and logo animation. |
| `brand/` | The symbol as SVG files (full and reduced, dark and light) and the logo animation as a self-contained page. |
| `06-screens.md` | One picture and one source file per screen, with routes and the states each source holds. |
| `screens/` | The pictures (`*.png`) and the design sources (`source/*.dc.html`). |
| `tokens.json` | Dark theme tokens in the W3C community design tokens format (`$type`, `$value`). This is the source of the values. |
| `tokens.light.json` | Light theme: the same color names with other values. |
| `tokens.css` | Both themes as custom properties, generated from the two token files. |
| `strings.pt-BR.json`, `strings.en-US.json` | Interface copy in both languages, 582 keys each. |

## Principles

1. **Practice comes first.** In the session, the timer, the material and the tools are visible at the same time. Nothing requires leaving the screen.
2. **One accent.** There is a single accent color. It marks the page's primary action, what is selected, and progress. It is never decoration.
3. **Selection always looks the same.** Selected means a background one step lighter plus a border in the accent color, everywhere (see `02-components.md`, section 2).
4. **Color never speaks alone.** A category has a name, a fretboard degree has text and a legend, a block state has a word.
5. **Musician's numbers use the display font.** Tempo, time and adjustment values use the heading font with tabular figures.
6. **Dense where it is an instrument, roomy where it is reading.** Tablature and fretboard are compact like staff paper; forms and lists respect 44-point targets.

## Using the tokens

Names follow `group.subgroup.name`. In `tokens.css` they take the `--fm-` prefix and hyphens.

| I need... | Use |
|---|---|
| Card background | `color.bg.surface` |
| Field background inside a card | `color.bg.page` |
| Label text | `color.text.tertiary` |
| Card border | `color.border.subtle` |
| Selected state | `color.bg.selected` with a `color.accent.default` border |
| A category color | `color.category.*` |
| A fretboard degree color | `color.degree.*` |

Components consume tokens, not raw values. A value with no token means either a token is missing or the value should not exist.

## Status of the open points

An earlier version of this document listed six points the design did not cover. This is where each one stands.

| Point | Status | Where |
|---|---|---|
| Gallery, plan list, publishing and reporting screens | Designed and documented. | Canvas: Gallery, Published plan, My plans. `03-domain-components.md`, sections 20 to 24. |
| Tuner and recorder states | Designed and documented, six states each. | Canvas: States. `03-domain-components.md`, sections 9 and 10. |
| Loading and offline states | Designed and documented. | Canvas: States. `04-patterns.md`, sections 3.1 and 3.2. |
| English interface | Copy written for every label. Not reviewed by a native editor; no screen is drawn in English. | `strings.en-US.json`. `04-patterns.md`, section 6. |
| Light theme | Values defined, contrast calculated, specimen drawn. A proposal: no screen is drawn in it. | Canvas: Themes. `01-foundations.md`, section 8. `tokens.light.json`. |
| Logo | Wordmark specified. Symbol chosen (the hood) and placed in the top bar of every screen. | Canvas: Brand. `05-brand.md`, `brand/`. |

## Decisions taken on December 8, 2026

| Question | Decision | Applied in |
|---|---|---|
| Symbol | Proposal C, the pick. Replaced on December 9 (see below). | Superseded. |
| Control borders in the dark theme | Adopt `color.border.control` (`#767993`). | Every field, button, chip and key on the canvas; `01-foundations.md`, section 1.3; `02-components.md`. |
| Fretboard "No text" label mode | Removed. | Exercise editor; `01-foundations.md`, section 1.7. |
| Deleting the active plan | Not possible; make another plan active first. | My plans; `03-domain-components.md`, section 23. |

## Decisions taken on December 9, 2026

| Question | Decision | Applied in |
|---|---|---|
| Name | Fretmonk. Another product already uses "Guitar Ritual" for a guitar practice workspace. | Every screen of the canvas; both string catalogs; these documents. |
| Symbol | The hood: the pick turned point-up, read as a monk's hood. It replaces the pick. | Top bar of every screen; landing page; Brand board; `05-brand.md`; `brand/`. |
| Logo animation | A seated monk plays, the view closes in on the hood and it becomes the symbol beside the name. | `brand/logo-animation.html`; `05-brand.md`, section 3. |

Not renamed by this documentation: the application code, the repository, the macro specification, and the storage keys and CSS prefix (`--fm-`), which are internal names.

## Decisions taken on December 11 and 12, 2026

| Question | Decision | Where |
|---|---|---|
| Session layout | Tools sit under the timer; all of a block's tools show at once. | `03-domain-components.md`, section 27 |
| Exercise list | Own exercises and team templates are grouped, tagged and filterable; customizing copies. | `03-domain-components.md`, section 16 |
| Chord diagrams | New: one or more chord boxes per exercise, drawn in the editor, shown in the session. | `03-domain-components.md`, section 28 |
| Material or tool | Content authored in the exercise is material and always shows; metronome, tuner and recorder are the only tools. The fretboard moved from tool to material. | `03-domain-components.md`, section 29 |

## Decisions taken on December 13, 2026

| Question | Decision | Where |
|---|---|---|
| What chord circles show | A label mode per exercise: notes (default) or intervals. The player can switch it during the session. | `03-domain-components.md`, sections 28.2 and 28.4 |
| How a chord is started | Two selects, root and variation, replace the row of common chords. Up to six playable shapes are suggested for the pair. | `03-domain-components.md`, sections 28.5 and 28.7 |
| Chord name | Automatic from root and variation until the author types one. The editor also names the shape that was drawn. | `03-domain-components.md`, section 28.5 |
| Fingers | Always shown in a row under the box, one per string. They are no longer a label mode and no longer inside the circles. | `03-domain-components.md`, section 28.2 |
| Starting fret | A number at the left of the first row when the chord starts above fret 1. The caption under the box is removed. | `03-domain-components.md`, section 28.2 |
| Color in the chord box | The root takes the accent whenever the chord has one. This reverses "no data color". | `03-domain-components.md`, section 28.2 |
| Thumb | T is a finger value. | `03-domain-components.md`, section 28.1 |

## What is still open

Not designed:

- Any screen in the light theme or in English. Long English labels have not been checked against the layouts.
- Where the user chooses theme and language.
- Phone-width versions of the new screens. They are built to reflow, and that has not been looked at.
- Team plans and starter exercises in English (they are content, not interface).
- Browser tab icon, app icons, link preview image.
- In the chord box: other tunings, a left-handed mirror, more or fewer than five frets, and sound. Suggested chord fingerings are computed and have not been reviewed by a guitarist.
- A trademark check on the name and the hood symbol. A record label and a small fretboard app use the similar name "FretMonkey".
- Domain registration. `fretmonk.com`, `fretmonk.app` and `fretmonk.com.br` showed no site on December 9, 2026; that is not proof they are free.

Not verified:

- The screens were looked at rendered once, at 1440 wide, when the pictures in `screens/` were captured (`06-screens.md`, section 5). Other widths have not been looked at.
- The proposed numbers (2-minute take limit, 5-cent tuning tolerance, 300 ms skeleton delay) are starting points, not tested values.
