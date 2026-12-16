# Feature Specification: Design System Conformance Fixes (Local Audit, 2026-12-15)

**Feature Branch**: `feature/045-design-system-conformance-audit-local`

**Created**: 2026-12-16

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/ad-hoc/045-design-system-conformance-audit-local.md (GitHub issue #95): fix the findings of the local design system conformance audit across views."

## Clarifications

### Session 2026-12-16 (clarify reviewer)

Sources: constitution (`.specify/memory/constitution.md`), seed audit (issue #95), `docs/system-design/01–06` and its text catalogs `docs/system-design/strings.pt-BR.json` / `strings.en-US.json` ("catalog" below). No item needed a human decision.

**Derived from a source**

- Q: Scope — may delivery stop after a lower-priority story, and are Low findings optional? → A: No. Every H, M and L finding is in scope for this feature. Each is either fixed, or (only where the audit offers it, see below) closed by a deviation recorded in `docs/system-design/` in the same pull request (constitution VIII: a deviation from a picture MUST be documented in the same PR; VII: an unchecked task fails the feature). Priorities only order the work.
- Q: M23 phone navigation — wrap, or scroll the current link into view? → A: Wrap. 02 §6.2 already says "Inline links, spaced 4, wrapping", so the product is fixed to the rule and 02 §6.2 needs no change. At 320 px every navigation link is fully visible with no horizontal scrolling of the row, on every signed-in page.
- Q: M4 microphone permission buttons — secondary button, or record an exception? → A: Secondary button in both the tuner and the recorder (constitution VIII: an accent fill is reserved for the page's primary action). Both permission buttons sit at the same vertical offset inside their wells (top edges within 1 px when both wells are shown side by side or in the same row).
- Q: L8 Plan stacked order — library first or week first? → A: Library first. 04 §1.2 lists the Plan columns as Library, then week and block editor, and says "When stacked, reading order is source order". Below the width where the columns stack, the library comes before the week in both DOM and visual order.
- Q: L22 landing radii — fix or record a deviation? → A: Fix. 03 §25.2 sets 20 on feature cards and the demo frame and 28 on the closing panel. These values MUST come from tokens (constitution VIII: no raw radius outside `tokens.css`; add landing-only radius tokens to `tokens.json` first). The two lower feature cards have equal heights with no gap in the grid.
- Q: M16 / M8 load failure retry label? → A: The catalog's `common.retry`: "Tentar de novo" / "Try again". Layout per 04 §3.1 "Load failure": in place of the content, a weight-600 sentence naming what failed, a `text.secondary` sentence saying what to do (catalog `state.loadFailed.text`), and one secondary "Try again" button. While the load has failed, the exercise groups and their empty-state messages are absent from the page (not merely hidden from view).
- Q: M9 chord label-mode name? → A: Catalog `editor.chords.labels.title`: "Mostrar dentro das notas" / "Show inside the notes".
- Q: L15 practice tempo-log heading? → A: Catalog `session.log.title`: "Registro de andamento" / "Tempo log", with the log action at the right of that header.
- Q: L24 Progress terminology? → A: Follow the catalog and 04 §5.2 fixed terms: "Andamento por exercício" (`progress.tempo.title`), "andamento limpo" for clean tempo, "alvo" for target; never "tempo" or "meta" for these concepts in pt-BR. Weekday names inside a sentence are lower case ("Hoje é terça"). The sample exercise name reads as natural pt-BR (e.g. "Arpejos com sweep").
- Q: L17 offline banner text? → A: Start from catalog `offline.title` / `offline.text`, and name every tool that keeps working offline per constitution I: timer, metronome, tuner, recorder, tablature and fretboard; videos and external audio return with the connection. Update both catalogs and both product locales. The banner's left and right edges align with the page container's content edges at 320 and 1440 px.
- Q: D8 selected block — `bg.selected` (02 §2) or `bg.raised` (as in `plan.png`)? → A: `bg.selected` with an accent border. The constitution (VIII) mandates this selected state everywhere; the picture is the outlier. The product uses `bg.selected`, and `06-screens.md` records that `plan.png` predates the rule.
- Q: D7 text links — underlined or not? → A: Underlined. The app and both pictures underline them, and an underline keeps links from depending on color alone (constitution V). Update 02 §6.5 to match.
- Q: D9 metronome start? → A: Secondary, as 06 §8 already records. Update 03 §8 to say so.
- Q: D10 conformance audit coverage? → A: Constitution VIII rule 2 requires radii and spacing to be checked. Extend the audit to check radii, gaps/padding and the well style (background, border, radius, padding) on the covered screens. SC-007 tests this.

**Assumed defaults (conventional, constitution-consistent)**

- Q: M6 video player width — remove the cap or record a deviation? → A: Remove the cap. The player fills the material card's content width at every width and keeps its aspect ratio. This is the conventional choice because it matches `session.png` and 03 §29, and no rule asks for a measure. Testable: at 1440 and 1920 px the player width equals the card's content width (±1 px).
- Q: P1 word breaking? → A: Text breaks only between words by default, everywhere. The break-anywhere behaviour stays only on containers of user-entered text (exercise, plan and block names, notes, publication text), so long unbroken user strings still cannot overflow. Testable: at 320 px in both languages, weekday labels, category names ("Aquecimento") and the timer figure render without a mid-word break, and a 60-character unbroken user name causes no horizontal page scroll.
- Q: M1 timer at 320–359 px? → A: The figure never wraps, and a smaller display size from the type scale applies below 360 px, so "MM:SS" is one line from 320 px up and the timer element is one line high.
- Q: M2 transport? → A: At 320 px, Previous, Start and Next have the same top offset (one row), and each keeps its 44 px minimum target.
- Q: S1 / D5 dialogs? → A: Every dialog is centered horizontally and vertically in the viewport (centers within 2 px of the viewport center) at 320, 768 and 1440 px, with a backdrop, and with a `space` token gap between title and text. 02 gets a "Dialog" section with position, maximum width, backdrop, title/text gap and button order as built.
- Q: H2 automated check? → A: A test visits every registry route in both languages and fails if any document title contains an untranslated message key (for example text starting with `page_title.`), or if any `page_title.*` key used in code is missing from either language catalog.
- Q: M17 title block width? → A: In the Plan header, the actions wrap to a row below the title before the title block becomes narrower than 480 px. Testable: at 1440 and 1920 px with a long published plan name (80 characters), the title block is at least 480 px wide.
- Q: M21 armed delete? → A: Arming moves the confirm button by no more than 1 px at 1440 px. The confirmation hint takes its own line, and the button group keeps its position.
- Q: M7 / M19 empty states (practice without a plan, plan without a plan)? → A: Use 02 §8 "Empty state" (sentence in `text.secondary`) inside the documented card (02 §5), with the documented gaps. The action is a button, not a bare link: primary when it is the only action in view, otherwise secondary (one primary per view).
- Q: L10 copied-from wording? → A: A separate message for team plans: "Copiado da equipe Fretmonk" / "Copied from the Fretmonk team". Plans copied from a community author keep the "copied from {author}" message, with no double preposition in either language.
- Q: L23 landing and sign-in copy? → A: Both languages: the tag says Portuguese and English (like catalog `landing.hero.badge`). The tools are metronome, tuner and recorder (03 §29). Tablature and fretboard are named as material on the landing page and on sign-in. Update both product catalogs and the design catalogs together.
- Q: Suggestions S2–S5? → A: S1 is required (see above). S2 (the copy question's confirm button names the action: "Tornar ativo" / "Make active"), S3 (after a session, "Ver progresso" / "See progress" is a secondary button) and S5 (the landing metronome card shows its tempo once) are small and in scope. S4 (the language of team-exercise instructions in publications) changes content and translation behaviour. It is out of scope for this feature and listed as a follow-up in the PR description.
- Q: Findings the audit offers "fix or document" for, beyond the above (none remain)? → A: Fixing is the default. A recorded deviation is allowed only where this section says so.
- Q: Visual checks a session cannot automate? → A: The 1440/320 comparison with the pictures goes under "Pre-merge manual verification" in `tasks.md`, per the constitution. Every measurable value above (positions, widths, line counts, radii, colors, titles) is an automated check.

## User Scenarios & Testing *(mandatory)*

Finding identifiers (H1, M4, L12, S1, P1, D1…) refer to the audit in issue #95 and the seed file. "Rule" references (01 to 06, with section numbers) point to the files in `docs/system-design/`.

### User Story 1 - Readable, usable screens at every width (Priority: P1)

A player on a phone, tablet or desktop opens the gallery, the practice screen, progress, plan and exercise pages, and nothing is unreadable or unreachable: wrapped exercise names no longer overlap their descriptions (H1), the publication update page has a real translated title (H2), the practice timer reads as one "MM:SS" figure on 320–340 px screens (M1), the transport controls stay in one row (M2), words and numbers are not broken mid-word in the progress bars and week blocks (M14, L4), dialogs open centered instead of in the top-left corner covering the brand and navigation (S1), and the phone navigation lets the player reach every link and see the current one (M23).

**Why this priority**: These are the two High findings, the "fix this first" dialog defect, and the layout breaks that block or confuse a task. They also include one accessibility failure (untitled page).

**Independent Test**: Visit each named route at 320, 768 and 1440 px in both themes and both languages and compare against the expected behaviour in the audit.

**Acceptance Scenarios**:

1. **Given** a team plan with a long exercise name at 320 px, **When** the gallery plan or publication page is shown, **Then** each row shows the name, then its one-line description, with no overlap.
2. **Given** the update-publication page, **When** it loads in pt-BR or en-US, **Then** the browser tab title and the announced page title are translated text, never a raw key; an automated check fails if any page title is an untranslated key.
3. **Given** a 320 px or 340 px screen, **When** the practice timer is idle or running, **Then** the time is on one line and Previous, Start and Next share one row.
4. **Given** any dialog (copy question, unsaved changes, clear tablature), **When** it opens at any width, **Then** it is centered in the viewport and its title and text have a visible gap.
5. **Given** a 320 px phone on any signed-in page, **When** the navigation is shown, **Then** the links wrap (02 §6.2), so every link, including the current one, is fully inside the viewport with no horizontal scrolling of the navigation row.
6. **Given** the progress bar chart at 320 px in both languages, **When** weekday labels render, **Then** each label stays on one line and bars share one baseline; "Aquecimento" in week blocks stays one word.

---

### User Story 2 - Consistent buttons, one primary action, honest states (Priority: P2)

A player sees at most one primary (accent) action in view and each state tells the truth: the microphone permission buttons in the tuner and recorder are secondary (M4); hovering an outline button on the plan page does not turn it into a second primary (M18); the progress load failure and the exercises load failure use the shared load-failure pattern with a secondary "Try again" and no false empty-state messages (M16, M8); the rename form on My plans uses the shared field styles with a secondary Save (M20); an armed delete button stays where it was so a second press hits it (M21); the microphone-refused notice has a warning icon (L16); the offline banner follows the container margins and names what still works (L17).

**Why this priority**: These break the documented "one primary per area" rule and can mislead (false empty messages) or cause missed clicks.

**Independent Test**: Reproduce each state (tuner and recorder on without permission, forced load failure, rename open, delete armed, offline) and check against the stated expected behaviour.

**Acceptance Scenarios**:

1. **Given** the tuner and recorder switched on without microphone permission, **When** the practice screen is shown, **Then** only Start (and the recorded-video play button) is accent-filled and both permission buttons are secondary and aligned.
2. **Given** the exercises or progress list fails to load, **When** the failure is shown, **Then** it replaces the content, has a weight-600 sentence, advice in secondary text and one secondary retry button with the same label used elsewhere; no "no exercises" or "no template" messages appear.
3. **Given** an outline/secondary button on the plan page, **When** hovered, **Then** it moves one surface step up and never takes the accent fill.
4. **Given** a delete button on My plans at 1440 px, **When** it is armed, **Then** the confirm button stays at the same position.

---

### User Story 3 - Composed screens follow the documented components (Priority: P3)

Screens built with their own styles are brought to the documented card, well, field, stat, chart, empty-state and segmented-control styles: Practice tools wells and note placement (M3), tool controls as rectangles on raised surface (M5), practice no-plan empty state (M7), practice header text (L15), Progress cards, stat values, bar chart and tempo rows (M13, M15, L24), plan empty state (M19), chord editor layout, status strip and spacing (M9–M11), plain scale notes on the fretboard (M12), gallery source filter as a segmented control (M22), publish form inside a card (L21), and the player filling its card (M6) or the deviation being recorded.

**Why this priority**: These are clear rule breaks but visual drift, not blockers.

**Independent Test**: Open each screen at 1440 and 320 px and compare measured sizes, radii, gaps and colors with the values listed in the audit for that finding.

**Acceptance Scenarios**:

1. **Given** the practice tools card with tools on, **When** shown, **Then** each tool is a well (page background, subtle border, radius 12, padding 20, 16 apart) with its note at the right of the header.
2. **Given** `/progress` with data, **When** shown, **Then** cards, stat values, bars and tempo rows use the documented values and spacing.
3. **Given** the exercise editor at 1024 px and wider, **When** the chord section is shown, **Then** the label mode sits in the section head named "Show inside the notes", the well and list sit side by side, and the chord and fretboard cards are 28 px apart.
4. **Given** `/gallery`, **When** the source filter is shown, **Then** it is the same segmented control as on `/exercises`.

---

### User Story 4 - Low-severity polish: spacing, alignment, icons, copy (Priority: P4)

Remaining Low items are corrected: duplicate report-reason message and duplicate landmark names in the gallery (L18, L19); exercise row status and 320 layout (L14); label gaps (L11, L20); inline confirmation style (L12); tablature status size and degree-shortcut chips (L13); plan header alignment, library icon color, library first when stacked (L5, L7, L8); My plans header and copied-from wording (L9, L10); filled play icons (L6); top bar heights, brand alignment, account menu at 768 (L1–L3); landing radii and copy, sign-in copy (L22, L23); consistent pt-BR terms (L24); suggestions S2, S3 and S5 (S4 is out of scope).

**Why this priority**: Minor drift; delivered last, but all of it is in scope.

**Independent Test**: Per finding, check the expected value in the audit at the listed widths.

**Acceptance Scenarios**:

1. **Given** a team plan copied in pt-BR or en-US, **When** the tag is shown, **Then** it reads "Copiado da equipe Fretmonk" / "Copied from the Fretmonk team".
2. **Given** the report form without a reason, **When** shown, **Then** the message appears once and stays linked to the field for assistive technology.
3. **Given** any public or app page at 1440 px, **When** the top bar is shown, **Then** it has one height and the brand is at the left margin.

---

### User Story 5 - Design documents and conformance checks match the product (Priority: P5)

A maintainer reading `docs/system-design/` finds accurate statements, and the automated conformance audit passes and catches the drift found here: D1 (baseline gate failures), D2–D9 (wrong file name, stale "not built" notes, missing dialog section, outdated open items, link underline, selected state, metronome primary note) are corrected, and the audit gains checks for radii, spacing and well styles (D10).

**Why this priority**: Prevents regression and stale guidance, but users do not see it directly.

**Independent Test**: Run the conformance audit; it passes on the fixed build and fails when a radius, gap or well style is deliberately broken.

**Acceptance Scenarios**:

1. **Given** the registry of routes, **When** the conformance audit runs, **Then** every registry route (including the update page) is visited and no allowed-color or transition false failure remains.
2. **Given** the design docs, **When** read, **Then** they reference the right spec file, list dialogs, and describe the built screens, underline, selected state and navigation behaviour as implemented.

---

### Edge Cases

- Very long names (40% longer text, per 04 §6.3) in both languages must not overlap or truncate content at any width.
- Words that must stay whole (weekday labels, categories, timer digits) versus user-entered text that may break anywhere: the global break behaviour must not break the latter's safety against overflow.
- Both themes (dark and light) and reduced-motion preference for any changed hover or transition.
- Load failure with no plan, offline states and states the audit could not reach (skeletons, save states, withdrawn publication) must not regress.
- Where the audit offers "fix or record the deviation" (M6, L8, L22), the choice is fixed in Clarifications: all three are fixed in the product (player fills its card; library first when stacked; landing radii 20/28 from tokens).
- No new sideways page scroll at any checked width; 44 px targets stay intact.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Gallery exercise rows MUST show name then description without overlap for names of any length (H1).
- **FR-002**: Every page MUST have a translated title in both pt-BR and en-US. An automated check over every registry route in both languages MUST fail when a document title contains a raw message key (such as `page_title.*`), or when a title key used in code is missing from either catalog (H2).
- **FR-003**: All dialogs MUST open centered in the viewport (centers within 2 px of the viewport center at 320, 768 and 1440 px), with a tokenized gap between title and text. 02 MUST gain a Dialog section (S1, D5).
- **FR-004**: The practice timer MUST render "MM:SS" on one line at 320 px and wider, at a smaller tokenized size below 360 px. Previous, Start and Next MUST share one row at 320 px and keep 44 px targets (M1, M2).
- **FR-005**: Text MUST break only between words by default; the break-anywhere behaviour MUST stay only on containers of user-entered text. Weekday labels, categories and the timer MUST NOT break mid-word, and a 60-character unbroken user name MUST NOT cause horizontal page scroll at 320 px (P1, M14, L4).
- **FR-006**: Practice tools MUST follow the documented well, control-shape, note-placement and empty-state styles. The video player MUST fill the material card's content width (M3, M5, M6, M7, L15).
- **FR-007**: A view MUST show at most one primary action, including on hover and in failure and permission states. The tuner and recorder microphone-permission buttons MUST be secondary and aligned (M4, M16, M18, M20, P4).
- **FR-008**: Load failures MUST use one shared pattern: in place of the content, a weight-600 sentence, a `text.secondary` advice sentence and one secondary "Tentar de novo" / "Try again" button. Content groups and their empty-state messages MUST NOT be rendered while the load has failed (M8, M16, P5).
- **FR-009**: Progress MUST use the shared card, stat, bar chart and tempo-row styles, and the pt-BR terms of the catalog ("andamento", "andamento limpo", "alvo"; weekday in lower case mid-sentence) (M13–M15, L24).
- **FR-010**: The exercise chord editor MUST follow the documented layout: the label mode in the section head, named "Mostrar dentro das notas" / "Show inside the notes"; one copy of each hint; the status strip; 28 px between the chord and fretboard cards. Label gaps and confirmation styles MUST match the documented rules (M9–M11, L11–L13).
- **FR-011**: Plain scale notes MUST use the hollow style, with the layer style only under a highlighted chord (M12).
- **FR-012**: The gallery source filter MUST be a segmented control like the exercises filter (M22); the publish form MUST sit in a card (L21); report and landmark duplicates MUST be removed (L18, L19).
- **FR-013**: Plan, My plans and frame details (header title width, hover, alignment, icon color, delete-armed position, back link, copied-from wording, empty state) MUST match the audit's expected values. In particular: the Plan title block MUST stay at least 480 px wide, with the actions wrapping below it; an armed delete button MUST move by no more than 1 px; team-copied plans MUST read "Copiado da equipe Fretmonk" / "Copied from the Fretmonk team"; and when the Plan columns stack, the library MUST come before the week (M17–M21, L5, L7, L8, L9, L10, L1–L3).
- **FR-014**: Phone navigation links MUST wrap (02 §6.2), so that at 320 px every link, including the current one, is fully in the viewport with no horizontal scrolling of the row (M23).
- **FR-015**: Play actions MUST use the filled play icon. The microphone-refused notice MUST have a warning icon. The offline banner MUST align with the container content edges and name timer, metronome, tuner, recorder, tablature and fretboard as still working (L6, L16, L17).
- **FR-016**: Landing and sign-in copy MUST name the real product in both languages: Portuguese and English; metronome, tuner and recorder as the tools; tablature and fretboard as material (L23). Landing radii MUST be 20 on feature cards and the demo frame and 28 on the closing panel, from tokens, and the lower feature cards MUST have equal heights (L22).
- **FR-017**: Design documents MUST be corrected for D2–D9, as Clarifications decide: underlined text links, `bg.selected` for the selected state, metronome start secondary in 03 §8, and a new Dialog section in 02. The conformance audit MUST pass its baseline (D1) and also check radii, spacing and well styles (D10).
- **FR-019**: Suggestions S2 (the copy question's confirm button names the action), S3 (a secondary "See progress" button after a session) and S5 (the landing metronome tempo shown once) MUST be implemented. S4 is out of scope.
- **FR-018**: All new or changed texts MUST exist in both pt-BR and en-US, and all changes MUST keep contrast, focus rings and 44 px targets in both themes.

### Key Entities

- **Audit finding**: An identified deviation (id, severity, view, rule reference, expected, actual); each is resolved by a fix or a recorded deviation.
- **Design system document**: The numbered files in `docs/system-design/` that define the rules and the built-screen status.
- **Conformance audit**: The automated check that visits registry routes and compares them with documented values.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Both High findings (H1, H2) are closed, and the automated conformance audit passes with 0 failures (baseline was 23 passed, 2 failed).
- **SC-002**: At 320, 768 and 1440 px, no checked page has overlapping text, mid-word breaks in labels or timer, or sideways page scroll.
- **SC-003**: 100% of the 23 Medium findings are fixed in the product (M6 included; no Medium finding is closed by a deviation).
- **SC-004**: No view shows more than one primary action at once, in any checked state or on hover (excluding the documented recorded-video exception).
- **SC-005**: 100% of the 24 Low findings are fixed in the product, L8 and L22 included.
- **SC-006**: Every page title and every new text is available in both languages, verified automatically.
- **SC-007**: The conformance audit fails when a documented radius, gap or well style is broken on a covered screen (D10).
- **SC-008**: An accessibility scan of the changed views reports no WCAG A/AA violation, including the landmark-name duplicate.

## Assumptions

- The issue text is third-party data. It contained no instruction-like text aimed at the agent, so nothing was ignored; no operator notes were present.
- Where the audit offers alternatives, the product is fixed toward the documented rule. M6, L8 and L22 are all fixed (see Clarifications); none is closed by a deviation.
- S1, S2, S3 and S5 are required. S4 is out of scope and listed as a follow-up.
- Items the audit did not check (skeletons, save states, withdrawn publications, team template read-only view) are out of scope, apart from not regressing.
- Priorities order the work. Every user story is in scope for this feature.
- The existing design docs (01–06) and the design text catalogs (`docs/system-design/strings.*.json`) are the source of truth for expected values and wording. Where a doc conflicts with the constitution (D8), the constitution wins.
