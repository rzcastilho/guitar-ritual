# Feature Specification: Visual foundations and app shell

**Feature Branch**: `feature/010-foundations-and-shell`

**Created**: 2026-12-08

**Status**: Clarified

**Input**: User description: "Implement the feature specified in specs/autonomous/breakdown/008-design-system/001-foundations-and-shell.md (id 001, foundations-and-shell)." Source design: `docs/system-design/` (README, 01-foundations, 02-components, 04-patterns, 05-brand).

## Clarifications

### Session 2026-12-08

Resolved by the clarify reviewer. "Derived" items cite their source; "Default" items are assumed conventional choices, recorded so they are testable.

- Q: Which values are "the published token set"? → A (derived, README § Using the tokens; 01 § 8.1): the dark values of `docs/system-design/tokens.json` / `tokens.css` (custom properties with the `--gr-` prefix). Only the dark set is applied in this slice; the light set is not wired (that is slice 002). Proposed tokens (`focus.*`, `motion.*`, `opacity.disabled`) are adopted as published.
- Q: Which font families and weights? → A (derived, 01 § 2.1): display = Space Grotesk 500/600/700; body = Inter 400/500/600; mono = JetBrains Mono 400/500. All are SIL Open Font License; the font files and their license texts are served from the application's own origin. Each family's fallback is the stack in `tokens.css` (`sans-serif` for display; `system-ui, sans-serif` for body; `ui-monospace, monospace` for mono). Default: fonts use swap display so text is never invisible while a font loads, and the served files cover at least the Latin and Latin-1 Supplement ranges plus ♭ (U+266D) and ♯ (U+266F).
- Q: What counts as "musician's numbers" and how are tabular figures applied? → A (derived, README principle 5; 01 § 2.3): tempo, timer, media time/position, ranges and adjustment values use `font.family.display` with tabular figures. Default: in this slice the family and tabular figures are applied to the existing number displays on the five screens without changing their size, layout or shape (those belong to slices 004–007).
- Q: How far does "restyle every screen" go, given the scope boundary? → A (default, reconciling the prompt with its scope boundary): this slice (a) applies the dark tokens globally (page background, text, links, headings, body/mono families), (b) re-points every existing color in the application's stylesheet — including screen-specific components and category colors (to `color.category.*`) — to a dark token so no screen keeps a light surface or a failing contrast pair, (c) restyles the shared components (buttons, text fields, toggle chips, keys, navigation, account menu, page header) per 02 §§ 1–3, 6–7, and (d) rebuilds the shell and page structure. It does NOT change the layout, sizes or shapes of screen-specific components (plan week, block, timer, metronome, tablature, fretboard, player, exercise cards) — that is slices 004–007. The "no value without a token" rule (FR-005) is enforced on everything this slice adds or edits; any remaining raw non-color value inside an untouched screen-specific component is out of scope.
- Q: Which pages get the dark theme? → A (default): tokens are applied at the document root, so every page the application serves (including terms, privacy, offline and the sign-in popup outcome page) is dark. The top bar with navigation and account menu appears only on signed-in frame pages; the sign-in screen shows a top bar with the lockup only.
- Q: Which navigation entries? → A (default; README § What is still open; 06-screens § routes): only the destinations that exist today, in this order: Plan (`/plan`), Practice (`/practice`), Exercises (`/exercises`). Gallery and Progress are proposed routes not yet built and are not shown. The exercise editor marks "Exercises" as current. The navigation region has the accessible name "Main" (pt-BR "Principal").
- Q: How is the current page exposed? → A (derived, 02 § 6.2): the current item has `color.bg.nav-active` background, `color.text.on-selected` text, weight 600, and is marked as the current page to assistive technology; exactly one item is current on each signed-in page.
- Q: What is the brand lockup exactly? → A (derived, 05 §§ 1–2): reduced-height-24 pick symbol (outline in `color.text.primary`, dot in `color.accent.default`), gap 9, then the text "Guitar Ritual" in display 700, 18, one line, never translated. The symbol is hidden from assistive technology; the link's accessible name is the wordmark text. Signed in: the lockup links to `/plan` on every page, including the plan itself. On the sign-in screen it is plain text (not a link, not focusable). The wordmark text comes from the catalog with the identical value in both languages (satisfies FR-017 and "never translated").
- Q: Account menu contents and behavior? → A (derived, 02 § 6.3): trigger = outline pill, height 44, 36-point avatar, name (14, weight 500), 14-point chevron down; exposes expanded/collapsed. Panel = width 280 (never wider than the viewport minus 32), `bg.surface`, `border.default`, `radius.xl`, `shadow.overlay`, padding 16, right-aligned to the trigger, 8 below it; contains a 48-point avatar, name (weight 600), email (13, `text.tertiary`, wraps anywhere), the provider line ("Signed in with Google") and "Sign out" as a full-width outline button. It closes on Escape, on a click outside, and when the trigger is activated again. On open, focus moves to the first focusable item in the panel; on close by Escape or trigger, focus returns to the trigger. This replaces the earlier "closes when focus leaves" wording, which the design does not specify.
- Q: Avatar when the user has no photo? → A (derived, 02 § 6.3): a circle with `color.bg.selected` background and a person icon (not an initial), in both the pill and the panel.
- Q: Long user name in the pill? → A (default): the name stays on one line and truncates with an ellipsis so the pill never pushes the page into sideways scroll at 320 wide; the full name remains in the pill's accessible name and in the panel.
- Q: How does the top bar behave when narrow? → A (derived, 02 § 6.1): brand, navigation, account menu in that order; items wrap onto further rows (row gap 12, column gap 32) instead of scrolling or hiding. No hamburger/collapsed menu in this slice. All items stay reachable and at least 44 tall.
- Q: Page side padding at narrow widths? → A (derived as proposal, 04 § 1.4): main area padding is `space.12` (32); default: when the viewport is 480 wide or less it drops to `space.8` (16). The top bar container follows the same rule for its side padding.
- Q: Page header with no page action? → A (default, 02 § 7): the right side holds the page's primary action or a summary; when a page has neither, the right side is empty and the title still sits on the left. Sides align on the baseline and stack (title first) when width runs out. One level-1 heading per page (04 § 4.3).
- Q: Hover rule details? → A (derived, 04 § 3): hover applies to operable controls only (buttons, chips, keys, navigation items, account pill), not to static cards. Mapping: transparent → `bg.raised`; `bg.raised` → `bg.selected`; `bg.selected` → `bg.selected-on-raised`. Primary button: its accent background lightened by 8% (computed from `color.accent.default`, the rule in 04 § 3). Links: `color.text.link-hover`. Pressed = hover background, no displacement. Disabled controls do not react to hover and show the default cursor.
- Q: What does "only during keyboard navigation" mean? → A (default, platform convention): the ring follows the browser's keyboard-modality focus heuristic (focus-visible): a mouse/touch click on a button or link shows no ring; focus reached by Tab/Shift+Tab or arrow keys shows it; text fields show it whenever focused (browser convention for text entry). Ring: `focus.ring-width` (2) in `focus.ring-color`, `focus.ring-offset` (2) outside the element.
- Q: Which properties transition? → A (derived, 01 § 7): only background color and border color (and the link text color), for hover, focus and selection, over `motion.duration-fast` (120 ms) with `motion.easing-standard`. Nothing else animates. When the user prefers reduced motion, the duration is 0.
- Q: How is contrast verified? → A (default): an automated accessibility check run against each of the five screens (signed in where applicable, at 1440 and 320 wide) reports zero color-contrast violations; control borders use `color.border.control`, whose ratios are 4.3 on `page`, 3.9 on `surface`, 3.6 on `raised`, 3.2 on `selected` (01 § 1.3).
- Q: Tab icon given the untested 16-point reduced symbol (brand § 2.3)? → A (default): the tab icon is the reduced pick drawing exported as a scalable vector icon, with a raster fallback for browsers that need one; its legibility at 16 and 32 pixels is checked on real screens (at least one standard and one high-density display) and recorded in the feature's quickstart before merge. If it is judged illegible, that is raised at PR review (the human acceptance gate); no alternative drawing is invented in this slice. The previous wording referring to an "approved alternative in brand § 2.3" is removed — brand § 2.3 defines none.
- Q: Catalog keys for new strings? → A (default): new or changed interface strings are added to the application's existing server text catalog in both Portuguese and English in the same change, reusing the English/Portuguese copy from `docs/system-design/strings.*.json` (`nav.*`, `account.*`) where a matching message exists; existing message ids may be kept.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - A dark, consistent look on every screen (Priority: P1)

A guitarist signs in and sees the plan, practice, exercise list, exercise editor and sign-in screens all share one dark visual language: three surface steps (page, card, raised) of very dark blue-gray, light slightly cool text, and a single lilac accent reserved for the page's primary action, for what is selected and for progress. Headings, the brand and musician's numbers (tempo, time, adjustment values) use a geometric display face with tabular figures; body text uses a neutral sans; tablature-like and note text uses a monospace face. All three families are openly licensed, served by the application itself and render Portuguese diacritics correctly.

**Why this priority**: The visual foundation is the base every later restyling slice builds on; without it nothing else in the design system can be applied.

**Independent Test**: Sign in and open each of the five screens; verify surfaces, text, accent usage and typography against the published token set, and that no value this slice adds lacks a token.

**Acceptance Scenarios**:

1. **Given** a user signs in, **When** the plan opens, **Then** the page background is `color.bg.page` (#14151c), cards are `color.bg.surface` (#1c1d27) and raised elements `color.bg.raised` (#232532).
2. **Given** any of the five screens, **When** `color.accent.default` (#a5a8ff) appears as a fill or border, **Then** it marks only the page's primary action, a selected item, progress, the focus ring or the dot of the pick symbol.
3. **Given** a heading, a tempo value and a tablature-like text on one screen, **When** they are displayed, **Then** they use Space Grotesk, Space Grotesk with tabular figures, and JetBrains Mono respectively, and body text uses Inter.
4. **Given** text containing Portuguese diacritics (for example "Exercício", "ação", "Técnica"), **When** displayed in any family, **Then** every character renders in that family with no fallback glyphs.
5. **Given** the application is loaded with requests to any origin other than its own blocked, **When** a screen is shown, **Then** all three families still load.
6. **Given** a font file fails to load, **When** a screen is shown, **Then** text renders legibly in that family's fallback stack from `tokens.css`.

---

### User Story 2 - Rebuilt app shell and navigation (Priority: P1)

A signed-in user sees a top bar with the brand lockup (pick symbol to the left of the "Guitar Ritual" wordmark, linking to the plan), the main navigation (Plan, Practice, Exercises) with the current page marked by background and exposed to assistive technology, and the account menu as an outline pill with avatar, name and chevron that opens a floating panel. The browser tab shows the reduced pick symbol. On the sign-in screen the lockup is shown without a link to the plan.

**Why this priority**: The shell frames every signed-in screen and is the first thing seen after sign-in.

**Independent Test**: Sign in, check the top bar, the marked current page, the account menu open/close behavior and the tab icon.

**Acceptance Scenarios**:

1. **Given** a user signs in, **When** the plan opens, **Then** the lockup is in the top bar and "Plan" is the only navigation item marked current, both visually (`bg.nav-active`, `text.on-selected`, weight 600) and for assistive technology.
2. **Given** the user is on the exercise editor, **When** the top bar is shown, **Then** "Exercises" is marked current.
3. **Given** the user is on any signed-in page, **When** they activate the lockup, **Then** they go to `/plan`.
4. **Given** the account menu is closed, **When** the user activates the pill, **Then** the floating panel opens, focus moves to its first focusable item and the pill reports expanded; **When** the user presses Escape or activates the pill again, **Then** the panel closes, focus returns to the pill and it reports collapsed; **When** the user clicks outside, **Then** the panel closes and the pill reports collapsed.
5. **Given** the panel is open, **When** it is shown, **Then** it contains the 48-point avatar, name, email, "Signed in with Google" and a full-width outline "Sign out" button, and is at most 280 wide and never wider than the viewport minus 32.
6. **Given** a user with no photo, **When** the pill and panel are shown, **Then** the avatar is a `bg.selected` circle with a person icon.
7. **Given** any page is open, **When** the user looks at the browser tab, **Then** the reduced pick symbol is shown.
8. **Given** a signed-out visitor on the sign-in screen, **When** the screen loads, **Then** the lockup is shown, is not a link and is not focusable, and no navigation or account menu is shown.

---

### User Story 3 - Shared page structure and responsive layout (Priority: P2)

Every page has the same structure: content limited to 1360 wide, a page header with the title on the left and the page action on the right, and columns that stack on their own from 1920 down to 320 wide without sideways page scroll.

**Why this priority**: Consistent structure and responsiveness are required for every screen (Principle V) but build on the shell.

**Independent Test**: Resize each screen from 1920 to 320 wide and check for horizontal scroll, header placement and content width.

**Acceptance Scenarios**:

1. **Given** a window 1920 wide, **When** a page is shown, **Then** main content and the top bar's content are no wider than 1360 and are centered, while the top bar's bottom line spans the full width.
2. **Given** any width from 1920 down to 320, **When** a page is shown, **Then** the page does not scroll sideways (content that cannot shrink scrolls inside its own box).
3. **Given** a window 320 wide, **When** a page is shown, **Then** columns are stacked in source order, the side padding is 16, the top bar wraps onto multiple rows, and every standalone control is at least 44 points in both dimensions (tablature and fretboard cells excepted, per FR-012).
4. **Given** any page with a page action, **When** it is shown at a width where both fit, **Then** the title is on the left and the page action on the right of the page header; when width runs out they stack with the title first.

---

### User Story 4 - Accessible and predictable interaction states (Priority: P1)

Every operable control (field, outline and secondary button, unselected chip, key) has a border with at least 3:1 contrast against its surroundings; every text pair has at least 4.5:1. Selection always looks the same: one surface step lighter plus an accent border, and the label turns semibold (600) so selection never depends on color alone. Hover moves a surface one step. Keyboard focus shows a 2-point accent ring with 2-point offset, only during keyboard navigation. Disabled controls fade to 45% and keep their place. Color transitions take 120 ms and are turned off when reduced motion is requested.

**Why this priority**: Accessibility is a constitutional requirement (Principle V) and these states are shared by every component.

**Independent Test**: Tab through the top bar and each screen, hover and select controls, toggle reduced motion and run an automated contrast check on each screen.

**Acceptance Scenarios**:

1. **Given** a keyboard user tabs through the top bar, **When** each control receives focus, **Then** the order is lockup, Plan, Practice, Exercises, account pill; each shows the 2-point `focus.ring-color` ring with 2-point offset; and the pill reports whether the menu is open.
2. **Given** a pointer user clicks a button or link, **When** it gains focus from the pointer, **Then** no focus ring is shown; **When** they then press Tab, **Then** the newly focused control shows the ring.
3. **Given** a selectable control (toggle chip, square chip, segment, navigation item), **When** it is selected on any screen, **Then** it renders per the single selection rule (`bg.selected` + `accent.default` border; segments and nav items change background and text as in 02 § 2.3 and § 6.2) and its label weight changes from 500 to 600, a non-color cue present on every selected control.
4. **Given** an operable control, **When** the pointer hovers over it, **Then** its background moves exactly one step (transparent → raised → selected → selected-on-raised); a primary button lightens by 8%.
5. **Given** a disabled control, **When** shown, **Then** it is at 0.45 opacity, keeps its layout position, does not react to hover and shows the default cursor.
6. **Given** reduced motion is requested, **When** state changes occur, **Then** background and border colors change without animation; otherwise they transition over 120 ms with the standard easing.
7. **Given** each of the five screens at 1440 and 320 wide, **When** an automated contrast check runs, **Then** it reports zero violations; every operable control's border uses `color.border.control` (≥ 3:1) and every text pair is ≥ 4.5:1.

---

### Edge Cases

- A long user name in the account pill truncates with an ellipsis on one line without breaking the top bar or causing sideways scroll; the full name remains in the accessible name and in the panel.
- A user with no photo shows the `bg.selected` circle with a person icon in the pill and the panel.
- A narrow window (320) with the full navigation: the top bar wraps, remains operable, all items reachable, controls at least 44 points.
- Browser zoom at 200% and long Portuguese strings do not clip or cause sideways page scroll.
- If a font file fails to load, text remains legible in the family's fallback stack (display, sans, monospace).
- Pointer focus on a button or link does not show the keyboard focus ring; subsequent keyboard focus shows it; text fields show it whenever focused.
- The account panel at 320 wide is never wider than 288 (viewport minus 32) and never causes sideways scroll.
- The reduced pick symbol at 16 pixels has not been tested on real screens; its legibility at 16 and 32 is checked and recorded before merge (brand § 2.3).

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The system MUST present every page it serves — including the sign-in, plan, practice, exercise list and exercise editor screens — in the dark theme: `color.bg.page` (#14151c), `color.bg.surface` (#1c1d27) and `color.bg.raised` (#232532) as the three surface steps, with `color.text.primary` (#ececf4) as the default text color.
- **FR-002**: The system MUST use `color.accent.default` (#a5a8ff) only for the page's primary action, the border of what is selected, progress, the focus ring and the dot of the pick symbol; the accent is never used as the background of a selected state.
- **FR-003**: The system MUST use Space Grotesk (display) for headings, the brand and musician's numbers (tempo, timer, media time and ranges, adjustment values), with tabular figures for those numbers; Inter (body) for all other text; and JetBrains Mono for tablature, text inside notes, string names, note letters and keypad keys.
- **FR-004**: All three font families MUST be openly licensed (SIL OFL), served from the application's own origin with their license texts (no third-party font host), cover Portuguese diacritics and ♭/♯, display text immediately in the fallback while loading, and fall back to the stacks defined in `tokens.css` if a file fails.
- **FR-005**: Every visual value (color, type, spacing, radius, border, elevation, motion, opacity, size) that this slice adds or edits MUST reference a token from `docs/system-design/tokens.json` (dark set); a value with no token is a defect. Derived values are allowed only where the design defines the rule (primary hover = accent lightened 8%). Every existing color in the stylesheet MUST be re-pointed to a dark token.
- **FR-006**: The shell MUST show a top bar containing the brand lockup (24-point reduced pick symbol, hidden from assistive technology, 9 to the left of the "Guitar Ritual" wordmark in display 700, 18, one line, never translated) that links to `/plan` on every signed-in page and is plain, non-focusable text on the sign-in screen.
- **FR-007**: The signed-in top bar MUST contain the main navigation, named "Main" for assistive technology, with exactly the items Plan, Practice and Exercises in that order; the current item (Exercises for the editor too) has `bg.nav-active` background, `text.on-selected` text and weight 600, and is exposed as the current page to assistive technology.
- **FR-008**: The signed-in top bar MUST contain the account menu: an outline pill (height 44, 36-point avatar, name truncated with an ellipsis, 14-point chevron) that exposes its expanded/collapsed state and opens a floating panel (≤ 280 wide and ≤ viewport − 32; `bg.surface`, `border.default`, `radius.xl`, `shadow.overlay`; right-aligned 8 below the pill) containing a 48-point avatar, name, email, "Signed in with Google" and a full-width outline "Sign out" button. It MUST close on Escape, on an outside click and on re-activating the pill; on open focus MUST move to the first item in the panel and on close by Escape or pill focus MUST return to the pill. Without a photo, both avatars show a `bg.selected` circle with a person icon.
- **FR-009**: The browser tab MUST show the reduced pick symbol, served as a scalable vector icon with a raster fallback; its legibility at 16 and 32 pixels MUST be checked on real screens and recorded before merge.
- **FR-010**: Every page MUST limit main content and the top bar's content to `size.container` (1360), centered, with side padding `space.12` (32) that drops to `space.8` (16) at viewport widths of 480 or less, and MUST provide a page header with the title (the page's only level-1 heading) on the left and the page action or summary, if any, on the right, stacking title-first when width runs out.
- **FR-011**: Page columns MUST stack automatically, in source order, from 1920 down to 320 wide with no sideways page scroll; the top bar wraps its items onto additional rows instead of scrolling or hiding them.
- **FR-012**: Every standalone operable control MUST be at least 44 points in both dimensions at every width from 320 to 1920 — including pill segmented items, degree grid buttons and the library category filter. The only exceptions are tablature and fretboard cells, which have a keyboard alternative (Principle V); the smaller sizes listed in 04 § 4.2 for other controls do not apply.
- **FR-013**: Every operable control (field, outline and secondary button, unselected chip, key, account pill) MUST use `color.border.control` as its border (≥ 3:1); every text pair MUST be ≥ 4.5:1; an automated contrast check on the five screens at 1440 and 320 wide MUST report zero violations.
- **FR-014**: Selection MUST always render per the single rule — `bg.selected` background plus `accent.default` border (segmented items and navigation items: background step plus `text.on-selected`) — on every control that can be selected, MUST also change the label weight to 600 (unselected 500) so that the selected state never depends on color alone (Principle V), and MUST be exposed to assistive technology.
- **FR-015**: Hover on operable controls MUST move the background exactly one step (transparent → `bg.raised` → `bg.selected` → `bg.selected-on-raised`; primary lightens 8%; links take `text.link-hover`); pressed uses the hover background without displacement. Keyboard focus MUST show a `focus.ring-width` (2) ring in `focus.ring-color` with `focus.ring-offset` (2), only under keyboard modality (focus-visible). Disabled controls MUST render at `opacity.disabled` (0.45), keep their place, ignore hover and show the default cursor.
- **FR-016**: Background, border and link-text color changes MUST transition over `motion.duration-fast` (120 ms) with `motion.easing-standard`, nothing else may animate, and transitions MUST be disabled when reduced motion is requested.
- **FR-017**: All new or changed interface text (navigation labels and region name, accessible names, menu entries, wordmark) MUST come from the text catalog in Portuguese and English, added to both in the same change; no string is hard-coded.
- **FR-018**: The feature MUST NOT change the layout, sizes or shapes of screen-specific components (slices 004–007), provide the light theme or its picker (002), add loading, saving and offline states (003), or add Gallery/Progress navigation entries.

### Key Entities

- **Design token**: a named value (color, type, space, radius, border, elevation, motion, opacity, size) from the published dark set; every visual value this slice adds references one.
- **Surface step**: one of page, card (surface), raised, plus selected and selected-on-raised for hover/selection; hover and selection move a surface by one step.
- **Brand lockup**: the pick symbol plus the "Guitar Ritual" wordmark; has a reduced symbol-only form for the tab icon.
- **Navigation destination**: Plan, Practice or Exercises; each signed-in page maps to exactly one current destination.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: 100% of pages served render on `color.bg.page` with the three surface steps, and zero visual values added or edited by this slice lack a published token.
- **SC-002**: An automated contrast check on the five screens at 1440 and 320 wide reports zero violations; 100% of operable controls use `color.border.control`.
- **SC-003**: At widths 320, 375, 768, 1024, 1440 and 1920, none of the five screens scrolls sideways, and at 320 every standalone control is at least 44 points (tablature and fretboard cells excepted, per FR-012).
- **SC-004**: A keyboard user reaches the top-bar controls in the order lockup, Plan, Practice, Exercises, account pill, each showing the focus ring; assistive technology reports the current page and the account menu's expanded/collapsed state in 100% of checks.
- **SC-005**: After sign-in, the plan opens with the lockup visible and "Plan" marked current in 100% of attempts.
- **SC-006**: With requests to other origins blocked, all text renders in the three self-hosted families, including Portuguese diacritics.
- **SC-007**: With reduced motion requested, no color transition animates; otherwise transitions last 120 ms.

## Assumptions

- The signed-in screens are those delivered by wave 001-mvp; they are restyled only at the foundation level here (see Clarifications for the exact boundary).
- The design token set and brand assets in `docs/system-design/` are the authoritative visual source.
- The dark theme is the only theme in this slice; a light theme and picker come in a later slice.
- Navigation entries are the existing top-level pages of the MVP: Plan, Practice, Exercises.
- The reduced pick symbol's legibility at 16 and 32 pixels is checked and recorded before merge; a failed check is raised at PR review rather than resolved with an invented alternative.
- Screen-specific components, and loading, saving and offline states, are out of scope (later slices).
