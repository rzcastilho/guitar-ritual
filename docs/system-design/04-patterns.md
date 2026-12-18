# Patterns

## 1. Layout

### 1.1 Page structure

1. Top bar, edge to edge, with its content limited to `size.container` (1360).
2. Main area: maximum width `size.container`, centered, padding `space.12` (32), stacked with `space.11` (28) between sections.
3. Page header.
4. Content in columns spaced `space.10` (24).

Page background: `color.bg.page`, for the full height of the window.

### 1.2 Columns

The design uses no fixed breakpoints. Columns have a base width and a growth priority, and they stack on their own when they no longer fit.

| Screen | Columns (base width) | Which one grows |
|---|---|---|
| Plan | Library (260); week and block editor (560) | Week |
| Session | Block list (260); main column (440) holding timer, tools, material and tempo log | Main column |
| Create exercise | Form (600); summary (300) | Form |
| Progress | Minutes per day (420); tempo per exercise (520) | Both, in a 1 to 2 ratio |
| Sign in | Introduction (380); sign-in card (360, maximum 440) | Both |
| Exercise list | One column | |

Rules:

- The main column has a much higher growth priority than the side columns, so the side columns stay at their base width while there is room.
- Every column can shrink to zero without overflowing the container.
- The side column does not stick while scrolling.
- When stacked, reading order is source order: in the session, block list, current block, tools.

### 1.3 Areas that scroll internally

Content that cannot shrink scrolls horizontally inside its own box, without making the page scroll sideways.

| Area | Minimum width |
|---|---|
| Plan week | 920 |
| Tablature, editor | 860 |
| Tablature, session | 600 |
| Fretboard, editor | 780 |
| Degree grid | 720 |

### 1.4 Reference widths

The design was made at 1440. The implementation must work from 320 to 1920. At 320, the page side margin may drop from 32 to 16 (proposed; the design keeps 32).

### 1.5 Inner grids

- Control groups: a wrapping flex row, spaced `space.3` to `space.4`.
- Stepper groups: a wrapping flex row, basis of 200 to 240, spaced `space.8`.
- Stats: a grid with automatic columns of at least 220.
- Grids with a fixed number of columns: week (7), metronome fine adjustment (4), tuner strings (6), degree grid (label plus 12).

## 2. Action hierarchy

| Level | Where it sits | Component |
|---|---|---|
| Page action | Right side of the page header | Primary button |
| Action of the moment in the session | Center of the timer card | Large primary button |
| Section action | In the card header or at the end of the inline form | Secondary button |
| Item action | Right side of the row | Outline or icon-only button |
| Exit or cancel | Before the primary action, on the same row | Outline button |

The top navigation only navigates. No action sits in it other than the account menu.

## 3. Interaction states

The design defines rest, selected and, in some cases, error. The other states below are **proposed**.

| State | Rule | Origin |
|---|---|---|
| Rest | As described in each component. | Design |
| Selected or on | The single selection rule (`02-components.md`, section 2). | Design |
| Hover | Background moves up one surface step: transparent → `bg.raised`; `bg.raised` → `bg.selected`; `bg.selected` → `bg.selected-on-raised`. Primary button: lightens by 8%. Link: `text.link-hover`. | Proposed, except the link |
| Keyboard focus | A ring of `focus.ring-width` (2) in `focus.ring-color`, offset `focus.ring-offset` (2) from the element. It appears only during keyboard navigation. On tablature and fretboard cells, the ring is inset. | Proposed |
| Pressed | Same background as hover, with no displacement. | Proposed |
| Disabled | Opacity `opacity.disabled` (0.45), no hover response, default cursor. The control stays visible so the layout does not shift. | Proposed |
| Field error | `border.danger` border on the field and a message below. The design shows only the message. | Partial |
| Loading, saving, offline | Sections 3.1 and 3.2. | Design ("States" board) |

The focus ring in `#a5a8ff` has a contrast of 8.4 on `bg.page` and 7.7 on `bg.surface`. On the primary button, which has the same color, the 2-point offset makes the ring show against the surrounding background.

### 3.1 Loading and saving

Drawn on the "States" board.

**Skeleton.** While content loads, its place is held by blocks with the same outer shape as the content.

- List: rows with the real row's padding, border and radius; inside, a 12-point circle and two bars (14 and 10 high, `radius.xs`) in `bg.selected` and `bg.raised`. Bar widths vary between rows.
- Card: a heading bar (18 high), a text bar and field-height blocks (44, `radius.md`).
- The container is marked busy and has an accessible name ("Loading exercises"). Skeleton shapes are hidden from assistive technology.
- No shimmer by default. If one is added, it is disabled when reduced motion is requested.
- Show the skeleton only after 300 ms, so fast loads do not flash. This delay is a proposal.

**Save indicator.** A line of 14 next to the thing being saved, announced politely:

| State | Appearance |
|---|---|
| Saving | A 14-point ring spinner (2-point `border.default` ring with an accent arc) and "Saving…" in `text.secondary`. |
| Saved | Check icon and "Saved" in `text.success`. Stays for 3 seconds, then leaves. |
| Not saved | Warning icon and "Not saved. Your changes are still on screen." in `text.danger`, with an outline "Try again" button in danger. Announced immediately. It stays until the save succeeds. |

Nothing the user typed is discarded on a failed save.

**Load failure.** In place of the content: a short sentence in weight 600 naming what failed, a sentence in `text.secondary` saying what to do, and a secondary "Try again" button. Never a blank area.

### 3.2 Offline

Drawn on the "States" board.

**Banner.** Directly below the top bar, full container width, while there is no connection.

- `bg.surface`, `border.neutral-emphasis`, `radius.md`, padding 12 × 16, text 14, with an offline icon.
- Text: "You're offline." in weight 600, then what keeps working and what comes back later. In the session: timer, metronome, tablature and fretboard keep working; videos and audio return with the connection.
- On the right, a tag counts what is waiting: "2 entries waiting to sync". It disappears at zero.
- Announced politely when it appears. It leaves on its own when the connection returns; there is no close button.

**Pending item.** Something changed while offline keeps its shape and takes a 2-point dashed `border.neutral-emphasis` border, with "not saved yet" added to its metadata line. Dashed means "not on the server yet" everywhere and nothing else.

**Video unavailable.** The player area keeps its 16:9 shape on `bg.media` with an icon, "This video can't be played here." in weight 600, the likely reason in `text.secondary`, and a link "Open on YouTube". This covers removed videos, embedding disabled by the owner, and no connection.

**Audio that does not play.** The audio row stays; its metadata line is replaced by "Couldn't play it here" in `text.danger`, and an outline pill link "Open in a new tab" appears. Since audio is always an external link, some hosts will refuse playback inside the page; this is an expected state, not an exception.

**What works offline** is a product decision recorded in the macro specification. The design only fixes how each case looks.

## 4. Accessibility

### 4.1 Contrast

- All text in the design exceeds 4.5 to 1; the lowest ratio is 6.2 (`text.tertiary` on `bg.raised`).
- Text on the accent color and on data colors always uses `text.on-accent`; the lowest ratio is 8.4.
- Field and control borders use `border.control`, which meets 3 to 1; see `01-foundations.md`, section 1.3. The older open item is closed.
- The string line (`#5a5d75`, 2.8 on `bg.page`) is decorative: the notes and numbers carry the information.

### 4.2 Targets

- A minimum of 44 on any standalone control.
- Exceptions with an alternative: pill segmented items (36), category filter in the side library (36), tablature cells (32) and fretboard cells (36). Tablature has full keyboard entry and the on-screen numeric keypad.

### 4.3 Semantics

- One level 1 heading per page. Cards use level 2; groups inside cards use level 3.
- Each page region has a name: main navigation, session blocks, current block, tools, exercise library.
- An action is a button; navigation is a link. No element without a function receives a click.
- Toggles expose their pressed state. Tabs expose which one is selected. The account menu trigger exposes whether it is open.
- Control groups have a label ("Root", "Filter by category").
- Every field has an associated visible label.
- Progress bars expose minimum, maximum and value.

### 4.4 Announcements

| Event | Announcement |
|---|---|
| Validation error, sign-in failure | Immediate |
| Block time is up, sign-in canceled, saved, filtered list count, tablature selection | Polite, without interrupting |
| Running timer, metronome indicator | None |
| Note Reader reading | Polite, once when a note becomes stable and differs from the last announced one: the note with octave, plus the solfege line in pt-BR. Never the frequency, the cents or a cleared reading (`#note-reader-announce`; the display itself is not a live region). |

### 4.5 Not relying on color

| Information | Beyond color |
|---|---|
| Category | The category name next to the dot. |
| Fretboard degree | Text inside the note, filled or hollow note, legend. |
| Block state | A word; a check mark in place of the number. |
| Selection | Border and background change; state exposed to assistive technology. |
| Error | Icon and text. |
| Current day | The word "today"; the label weight in the chart. |
| Recording | The indicator's shape and the button text. |
| Tuner reading | The needle position and a sentence with direction and amount. |
| Not saved yet | Dashed border and the words "not saved yet". |

There is no exception. The fretboard mode that hid the text inside notes was removed for this reason (`01-foundations.md`, section 1.7).

### 4.6 Sound

- Every sound has a visual equivalent: the metronome click and the beat indicator; the end-of-block alert and the message.
- No sound plays without a prior user action.

## 5. Copy

### 5.1 Voice

Direct, one musician to another. It says what to do and what happens. No exclamation marks, no forced enthusiasm, no software jargon.

| Instead of | Write |
|---|---|
| "Oops! Something went wrong." | "We couldn't sign you in. Check your connection and try again in a moment." |
| "OK" | "Log 96 bpm clean" |
| "No data" | "No tempo logged for this block yet." |
| "Success!" | "Saved." |

### 5.2 Rules

- **Capitalization:** sentence case on headings, buttons and labels: only the first word and proper nouns. The focused block's overline is the only all-caps text.
- **Buttons:** verb first. "Add clip", "Complete block", "Back to clip start".
- **Empty states:** say what is missing and the next step, in one sentence.
- **Errors:** say what happened and how to fix it. They never blame the user.
- **Second person:** "you", "your exercise", "your notes".
- **Fixed terms:** an "exercise" is the library item; a "block" is an exercise placed on a day; a "clean tempo" is what the user logs; a "clip" is a range of a video.

### 5.3 Formats

| Data | Format | en-US | pt-BR |
|---|---|---|---|
| Block duration | number and "min" | 15 min | 15 min |
| Total hours | hours, "h", two-digit minutes | 3h 05 | 3h 05 |
| Tempo | number and "bpm" | 96 bpm | 96 bpm |
| Tempo range | start, arrow, target | 96→120 bpm | 96→120 bpm |
| Media time | minutes, colon, two-digit seconds | 2:15 | 2:15 |
| Media range | start, spaced en dash, end | 2:15 – 3:40 | 2:15 – 3:40 |
| Timer | two digits, colon, two digits | 07:42 | 07:42 |
| Speed | decimal number and multiplication sign | 0.75× | 0,75× |
| Metadata separator | spaced middle dot | Technique · 15 min · Pending | Técnica · 15 min · Pendente |
| String and degree ordinal | ordinal | 3rd, 6th | 3ª, 6ª |
| Musical interval | number preceded by flat or sharp | ♭3, ♯5 | ♭3, ♯5 |
| Frequency | one decimal and "Hz" (client only: `formatFrequency`, no server twin) | 82.4 Hz | 82,4 Hz |
| Recorded date and time | medium date, spaced middle dot, short time (client only: `formatRecordedAt`, no server twin) | Dec 14, 2026 · 7:42 PM | 14 de dez. de 2026 · 19:42 |
| Note | letter name | C, F♯ | C, F♯ |
| Note with octave | letter name and scientific octave (client only: `formatNoteName`, no server twin) | E2, D♯3 | E2, D♯3 |
| Solfege note | syllable, accidental, space, octave; shown in pt-BR only (client only: `formatSolfegeName`, no server twin) | — | Mi 2, Ré♯ 3 |
| Cents deviation | whole cents with `+` or `−` (U+2212), no sign at 0 (client only: `formatCents`, no server twin) | +20 cents, −20 cents, 0 cents | +20 cents, −20 cents, 0 cents |
| String | letter name; the first string in lowercase | e B G D A E | e B G D A E |

Only the decimal separator, ordinals, day names and running text differ between the two languages.

## 6. Language

The interface ships in Brazilian Portuguese and US English. The design is drawn in Portuguese.

### 6.1 Catalogs

| File | Content |
|---|---|
| `strings.pt-BR.json` | The copy as it appears in the design. |
| `strings.en-US.json` | The English copy. It was written for this documentation and has not been reviewed by a native editor or tested with users. |

Both files have the same 582 keys. Each is a flat object of `"key": "message"`.

- **Keys** follow `area.element` or `area.group.element`: `plan.block.remove`, `tuner.inTune`, `plans.publish.error.title`. Shared words live under `common`, `nav`, `day`, `category`, `level`, `tool`, `note`, `scale`, `chord`, `technique`, `tuning`.
- **Values with data** use named placeholders in braces: `"Tap to add to {day}"`.
- **Plurals** use the ICU message format: `"{count, plural, one {# exercise} other {# exercises}}"`. The design builds some sentences by joining fragments; the catalog replaces those with whole sentences, so the implementation must not concatenate.
- Musical terms kept in English in both languages: backing track, bend, slide, hammer-on, pull-off, vibrato, drop D, CAGED, tap.
- Note names are letter names (C, F♯, B♭) in both languages; sharps use ♯ and flats ♭. Scale and chord names (Major, Dorian, …) come from the catalog.

### 6.2 What the catalogs do not contain

- **Seed content:** the names and instructions of the starter exercises, and the titles and descriptions of the team's ready-made plans. They are content, stored and translated as data.
- **Content written by users.** It is shown as written.
- **Sample data** on the canvas (plan names, dates, placeholder author names).
- **Legal text** (terms of use, privacy policy).

### 6.3 Rules

- No text is hard-coded; all of it comes from the catalog.
- Components accommodate text up to 40% longer: buttons grow with their content, chips wrap, segmented controls wrap to two rows before truncating.
- Dates, times and numbers are formatted for the language: "Hoje, 14:32" and "Today, 2:32 PM"; "81,5 Hz" and "81.5 Hz".
- The language follows the browser on first visit and is a preference of the account after that. The control is the first preference of the account menu (02 § 6.3).
- A new string is added to both files in the same change. A key missing in one language is a build error.

## 7. Checklist for a new component

1. It uses only existing tokens.
2. It follows the single selection rule, if it represents a choice.
3. It has a 44-point target or a documented alternative.
4. It has rest, hover, focus, pressed and disabled states and, where applicable, selected and error.
5. It does not rely on color alone.
6. It has an accessible name and exposes its state.
7. It works from 320 to 1920 without sideways page scroll.
8. Its text is in the catalog, in both languages.
