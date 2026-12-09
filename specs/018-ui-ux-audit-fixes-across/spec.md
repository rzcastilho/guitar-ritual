# Feature Specification: UI/UX Audit Fixes Across Landing, Sign-in, Plan, Practice and Exercises

**Feature Branch**: `feature/018-ui-ux-audit-fixes-across`

**Created**: 2026-12-09

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/ad-hoc/018-ui-ux-audit-fixes-across.md (GitHub issue #29): UI/UX audit fixes across landing, sign-in, plan, practice and exercises."

## Clarifications

### Session 2026-12-09 (clarify reviewer)

Sources: constitution v1.3.0, GitHub issue #29 (seed file), the existing code. "Default" means an assumed conventional choice, made because no source decides it.

- Q: How is the 12px label inset measured, and which buttons does it cover? → A: It is the horizontal distance from the rendered label text box to the button's border-box edge, on the left and on the right. It covers every visible `button` element and every link styled as a button (primary, secondary, outline, practice, block-action, danger variants and the compact "Editar"/"Excluir" row buttons) on the audited views. Icon-only buttons are excluded because they have no text label. Labels are single-line (`no-wrap`). Source: the issue (P0 #1, regression check).
- Q: Do the compact row buttons ("Editar"/"Excluir") still need a 44px target? → A: Yes. Constitution V requires a 44px block-size target, and they keep it. Their width comes from the label plus at least 12px of padding per side, not from a 44px minimum that makes a circle.
- Q: Plan week cards: hyphenate, or clamp; and may the category label be hidden? → A: Clamp, with no hyphenation and no mid-word breaking. The title is limited to 2 lines with an ellipsis. A single word wider than the card is cut with an ellipsis and is not split. The category label is **not** hidden: Constitution V says "no information MUST depend on color alone", so the dot cannot be the only visible cue. On narrow cards the label is kept to one line with an ellipsis, and the full category name stays in the card's accessible name. Source: constitution V (this overrides the issue's "hide the label" suggestion).
- Q: Plan on small screens: week first, or a library drawer? → A: Default: week first. Whenever the plan uses its single-column layout (viewport below 900px, the existing breakpoint), the week section comes before the library in DOM and visual order. On load, today's day column is scrolled into view horizontally without moving the page vertically, and the scroll is instant when the user prefers reduced motion. No drawer is introduced. This is the simplest option.
- Q: Mobile header layout and breakpoint? → A: Default: below 640px (the existing small-screen breakpoint), row 1 holds the logo on the left and the account control on the right. The account control shows only the avatar, and its accessible name still contains the user's name. Row 2 holds the primary nav as one horizontal row, scrollable if needed. No bottom tab bar. At 390px the header is at most 2 rows, about 120px tall or less.
- Q: Initials avatar rules? → A: Default: the initials are the first letter of the first word and the first letter of the last word of the display name, upper-cased ("Ana Souza" → "AS"). A one-word name gives one letter. They appear when the photo URL is missing or fails to load, in both the header button and the account menu, at the same size and shape as the photo. If the name is empty or blank, the existing person icon is used. The avatar is decorative next to the visible or accessible name, so it does not repeat the name to screen readers. The divider next to the avatar is removed whatever the image state. The name is shown as plain text (constitution IV).
- Q: Empty alert/status regions? → A: When they have no content they have no border, padding, background or block size (nothing visible). They stay in the DOM with their live-region roles, so later messages are still announced. Source: the issue (P0 #7).
- Q: Destructive placement in the editor? → A: Default: "Excluir" goes at the far end of the form-actions row (inline-end), away from "Salvar exercício", with at least 24px between them. It uses the existing destructive style. No separate "danger zone" section. The existing confirmation step for delete is unchanged.
- Q: Video speed control semantics? → A: The speed options form one segmented pill group. Each option exposes its selected state to assistive technology (pressed or checked). The selected option is shown by a filled accent background **and** a non-color cue (a filled versus outlined segment, plus bolder weight), per constitution V. The set of speeds and the playback behavior do not change. "Abrir no YouTube" opens in a new tab as before, has an external-link icon, and its accessible name says it opens in a new tab. The "Tocar" overlay keeps at least 4.5:1 label contrast in both themes (constitution V).
- Q: Clip time label format? → A: Labels keep the existing `m:ss` format. They do not wrap, use tabular digits, and reserve enough inline size for `mm:ss` so the layout does not shift as the time changes.
- Q: Plan block panel actions: what goes where? → A: Move up, move down, previous day and next day become icon buttons. Each is at least 44×44px, has an accessible name (the current labels "Mover para cima" and so on), has a visible focus ring, and shows a tooltip or title with the same text. "Duplicar" goes into a "Mais ações" disclosure menu. The trigger exposes its expanded state, Escape and outside click close the menu, and focus returns to the trigger. "Remover bloco" uses the destructive style and stays outside the menu. A default for the menu pattern, which is the conventional disclosure pattern.
- Q: Tool toggle "on" state? → A: An on toggle shows a check icon and the accent fill, and exposes `pressed = true` to assistive technology. An off toggle has no check, an outlined style, and `pressed = false`. So the state is not shown by color alone (constitution V).
- Q: Practice block status before the timer starts? → A: Default: the focused block reads "Próximo" (EN "Up next") while its timer has not run, which means it is not running and its remaining time equals its full duration. It reads "Em andamento" once the timer has started (running or paused with time elapsed). After "Reiniciar cronômetro" resets it to full and stopped, it reads "Próximo" again. Non-focused blocks keep "Pendente" and completed blocks keep "Concluído". This is display only. Facts and timing behavior do not change (constitution I and III).
- Q: Exact duration format? → A: Default: below 60 minutes it stays "{n} min" ("45 min"). From 60 minutes on it is "{h}h {mm}min" with zero-padded minutes: 70 → "1h 10min", 65 → "1h 05min", 120 → "2h 00min". English uses the same pattern. This adds the missing unit to the existing "4h 05" format (feature 015 data-model § 3) and is the smallest change. It applies wherever plan durations use the shared formatter (plan header and day totals).
- Q: Which numerals switch to the body font? → A: The body font with tabular digits is used for everything except the large practice countdown timer: plan and practice header totals, block durations, stepper values, counts ("1 bloco") and clip time labels. The large timer keeps the display font.
- Q: Landing facts strip content? → A: Default: 3 items, all true statements about the product. Keep "R$ 0 — Gratuito, sem plano pago" and "3 — Ferramentas na tela de prática…". Replace the two weak items with one: "7 — dias no plano da semana" (EN "7 — days in the weekly plan"). Remove the "0 Instalações" and "1 Idioma" items. This is copy, and the operator can change it at PR review.
- Q: Which legal pages need the data statement fix? → A: Both `/terms` and `/privacy`. Both currently say "nenhum dado pessoal é coletado ou armazenado" (from the current Portuguese copy). The new copy says that sign-in with Google stores only the name, email and profile photo, that the email is not shown to other users, and that practice audio never leaves the device. Each of these statements is a constitution IV MUST. The copy keeps the existing "while the product is under construction" framing. Legal review is out of scope.
- Q: Sign-in "back to /" link? → A: Default: the sign-in header logo becomes a link to `/` with an accessible name (for example "Guitar Ritual — página inicial"). The header uses the same container width and inline padding as the landing header, so at 1440px the logo's left edge matches within 1px.
- Q: Exercise editor player preview size? → A: Default: a smaller preview. Inside the editor form the clip player is at most 480px wide and keeps 16:9 (about 270px tall at most). It is not collapsed. The practice player size does not change. In the "Adicionar um trecho de vídeo" form, the input boxes for Link, Início, Fim and Nome share one top baseline, with help text placed below the row's inputs so it does not push one input down.
- Q: Landing features bento layout? → A: Default: at desktop width (≥900px) a 3-column grid, with the "Plano da semana" card spanning 2 rows and the other cards filling the remaining cells, so no row has a single card and no card has an unfilled area taller than its content plus normal padding. Below 900px it is a single column, as today.
- Q: Static pages rhythm values? → A: Heading, notice and paragraphs are stacked with a 12px or larger gap. Body text is limited to 65ch.
- Q: Account menu layout shift? → A: The page reserves a stable scrollbar gutter, or the menu does not lock body scroll, so content moves 0px horizontally when the menu opens or closes. This holds on pages with and without a vertical scrollbar. The choice of mechanism is left to the plan.
- Q: Language and strings? → A: Every new or changed visible string (status "Próximo", "Mais ações", facts, legal copy, tools-panel copy, accessible names) is added to both the PT and EN catalogs. No string is hard-coded (constitution V).
- Q: How is FR-027 verified? → A: The label-inset rule and header height are verified by an automated browser end-to-end test (the project already has an automated browser end-to-end test suite). The test runs at 1440px and 390px in both themes and covers landing, sign-in, plan, practice, exercises and the editor. Behavioral items are covered by unit tests: avatar fallback, empty regions, tool pressed state, duration format, unstarted status, and heading/link whitespace. The full visual walkthrough for SC-004 is a pre-merge manual verification item, not a task (constitution, Development Workflow).
- Issue-text safety: the issue was read as a description of work. It contains no instruction-like text addressed to the agent, so nothing was ignored.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Controls and text that look finished on every screen (Priority: P1)

A guitarist uses any screen of the app and sees buttons whose labels sit comfortably inside their borders, destructive actions that look destructive, video controls that match the rest of the interface, time labels that read as one piece, a sensible fallback when the profile photo fails, and no empty bordered bars.

**Why this priority**: These are shared-component defects that appear on many screens at once and make the product look broken. They are the P0 items of the audit.

**Independent Test**: Visit landing, practice, exercises list and exercise editor in both themes and at desktop and phone widths; check every visible button, the video player area, the account button and the editor's empty message areas.

**Acceptance Scenarios**:

1. **Given** any screen with pill-shaped buttons (outline, secondary, practice and block-action styles), **When** it is shown at any supported width in either theme, **Then** each label has visible space on both sides inside the button border (at least 12px) and never wraps onto a second line.
2. **Given** the exercises list, **When** the user looks at "Editar" and "Excluir", **Then** they render as proper pills (not near-circles with cramped text) and "Excluir" (including its "Confirmar exclusão" state) is styled as destructive.
3. **Given** the exercise editor, **When** the user looks at the form actions, **Then** "Excluir" is styled as destructive and placed apart from "Salvar exercício"; and on the plan block panel "Remover bloco" is styled as destructive.
4. **Given** a video player on practice or in the editor, **When** it is shown, **Then** "Voltar ao início do trecho" and "Repetir trecho" use the app's pill style, the playback speeds form a segmented control with the selected speed highlighted in the accent colour, "Abrir no YouTube" is a plain link with an external-link icon, and the "Tocar" overlay is legible in both themes including on phones.
5. **Given** the clip timeline, **When** time labels such as `0:00` or `0:20` are shown, **Then** each stays on one line with stable digit widths.
6. **Given** the practice video placeholder is loading, **When** "Carregando vídeo…" and the clip title are both present, **Then** they do not overlap.
7. **Given** the user's profile photo fails to load, **When** the header account button or account menu is shown, **Then** an initials avatar (e.g. "AS") appears instead of a broken-image glyph, with no stray divider line.
8. **Given** the exercise editor has no alert and no status message, **When** the user views the form actions, **Then** no empty bordered bar is visible, while messages still appear and are announced when they occur.

---

### User Story 2 - Usable on a phone and well laid out on desktop (Priority: P2)

A guitarist on a 390px-wide phone navigates plan, practice and exercises without a three-row header, sees the week before the library on the plan, and sees today's day. On desktop, cards, filters, forms and static pages are aligned and readable.

**Why this priority**: Phone use during practice is a main scenario and acceptance requires a header at most two rows high; the remaining items are layout defects.

**Independent Test**: Open plan, practice and exercises at 390px and 1440px; open and close the account menu; open the editor, exercises list, landing features and the terms/privacy pages.

**Acceptance Scenarios**:

1. **Given** plan, practice or exercises at 390px, **When** the page loads, **Then** the app header occupies one or two rows, with logo and account control together and the account control collapsed to the avatar only.
2. **Given** the plan at 390px, **When** the page loads, **Then** the week appears before the library (no drawer) and today's day column is scrolled into view.
3. **Given** the plan week at desktop width, **When** day columns are narrow, **Then** words in block cards are not broken mid-word or hyphenated; long titles are limited to two lines with an ellipsis; the category label stays visible (one line, ellipsis if needed) because the colour dot alone must not carry the category.
4. **Given** the exercise editor, **When** the user picks a category, **Then** categories appear as compact wrapping chips like on the exercises list rather than full-width rows.
5. **Given** the "Duração padrão" stepper, **When** shown, **Then** its unit never wraps (uses "min").
6. **Given** the exercises list, **When** shown, **Then** the search field and category chips are top-aligned, the search field has an icon and the placeholder "Nome do exercício", and the gap before the result count is reduced.
7. **Given** any app page, **When** the user opens the account menu, **Then** the header and content do not shift horizontally.
8. **Given** the landing "Recursos" section at desktop width, **When** shown, **Then** no feature card sits orphaned on its own row and no card has a large empty area.
9. **Given** `/terms` or `/privacy`, **When** shown, **Then** heading, notice and body text are separated by consistent spacing and lines are limited to a comfortable reading width.

---

### User Story 3 - Clear copy, state and consistency polish (Priority: P3)

A guitarist reads accurate, correctly punctuated copy, can tell whether a tool is on, is not overwhelmed by identical action buttons, and sees consistent controls and typography.

**Why this priority**: Polish, copy and consistency items that improve clarity but do not block use.

**Independent Test**: Walk landing, sign-in, plan block panel, practice, account menu, terms and the exercise editor and check each item below.

**Acceptance Scenarios**:

1. **Given** the landing hero title or the sign-in terms sentence, **When** shown (including at phone width), **Then** no space appears before the comma or period, and inline links do not enlarge the line height; the same holds for the practice "Ferramentas do bloco" text.
2. **Given** the plan block panel, **When** a tool such as "Metrônomo" is on versus off, **Then** the on state is visibly distinct (accent fill with a check) and exposes its pressed state to assistive technology.
3. **Given** the plan block panel, **When** shown, **Then** move up/down and previous/next day are icon buttons with accessible names, "Duplicar" is in a secondary overflow menu, and "Remover bloco" is destructive.
4. **Given** a practice block with a video clip but no plan tools, **When** the tools panel is shown, **Then** its copy explains that the video comes from the exercise and plan tools are things like the metronome.
5. **Given** a practice block whose timer has not been started, **When** shown, **Then** its status reads "Próximo" (EN "Up next"), not "Em andamento"; after the timer starts it reads "Em andamento"; after a restart to full time it reads "Próximo" again.
6. **Given** a plan day total of 70 minutes, **When** shown in the plan header, **Then** it reads "1h 10min" (65 → "1h 05min", 120 → "2h 00min", 45 → "45 min").
7. **Given** small numerals (counts, durations, steppers, practice header), **When** shown, **Then** they use the body font with stable digit widths; only the large timer uses the display font.
8. **Given** the account menu, **When** shown, **Then** the theme switch is a segmented pill control.
9. **Given** the landing page, **When** shown, **Then** the facts strip has exactly 3 items ("R$ 0" free, "3" practice tools, "7" days in the weekly plan) and no "0 Instalações" / "1 Idioma" items, and the FAQ has an eyebrow, the same container width as other sections and icons about 16px.
10. **Given** the sign-in page, **When** shown, **Then** its header logo aligns (within 1px at 1440px) to the same container edge as the landing header and the logo is a link back to `/` with an accessible name.
11. **Given** the terms page or the privacy page, **When** read, **Then** neither says no personal data is collected; both state that only name, email and profile photo from Google are stored, the email is not shown to other users, and practice audio never leaves the device.
12. **Given** the exercise editor, **When** shown, **Then** "Instruções" is not labelled twice, the "Trecho 1" chip does not repeat the clip card, the labels of the "Adicionar um trecho de vídeo" form are aligned, and the player preview is at most 480px wide (16:9).

### Edge Cases

- Very long exercise names or block titles in narrow cards, buttons and chips (no overflow, no mid-word breaks).
- Localised labels longer than the English/Portuguese ones currently used must still not touch borders.
- Profile photo missing entirely or failing to load → initials; single-word name → one letter; empty/blank name → existing person icon.
- Account menu opened on pages with and without a vertical scrollbar.
- Reduced-motion preference and keyboard-only use: segmented controls, icon buttons and overflow menu remain operable with visible focus and accessible names.
- Practice and timing behaviour must stay unchanged: the timer, metronome and player keep working offline and without regression while visuals change.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Every visible text-labelled button (and button-styled link) MUST keep at least 12px between the label's text box and the button's border-box edge on both sides and MUST NOT wrap its label, at all supported widths (320–1920px) and in both themes; icon-only buttons are exempt.
- **FR-002**: Compact table-row buttons ("Editar", "Excluir") MUST render as pills sized by label plus ≥12px inline padding per side while keeping a 44px block-size target, and filter chips MUST NOT overflow their own box (scroll width ≤ client width).
- **FR-003**: Destructive actions (list "Excluir", its confirmation, editor "Excluir", plan "Remover bloco") MUST use the existing destructive style; in the editor the delete action MUST sit at the inline-end of the actions row, at least 24px from the primary save action, keeping its existing confirmation.
- **FR-004**: Video player actions, speed selection, external link and "Tocar" overlay MUST follow the design system (pills; a segmented speed control whose selected option is exposed to assistive technology and distinguished by accent fill plus a non-colour cue; a plain new-tab link with external-link icon and accessible name mentioning the new tab; overlay label contrast ≥ 4.5:1 in both themes).
- **FR-005**: Clip time labels MUST keep the `m:ss` format, never wrap, use tabular digits and reserve width for `mm:ss`.
- **FR-006**: The video loading message and clip title MUST NOT overlap.
- **FR-007**: A missing or failed profile photo MUST fall back to an initials avatar (first letter of first and last word of the name, upper-cased; one letter for a one-word name; person icon for a blank name) in the header and account menu; the stray separator MUST NOT render in any image state.
- **FR-008**: Empty alert and status regions MUST NOT be visible but MUST remain available to assistive technology when content appears.
- **FR-009**: Below 640px the app header MUST be at most two rows: logo and avatar-only account control (accessible name retained) on row 1, the primary nav as a single horizontal row on row 2; no bottom tab bar.
- **FR-010**: Below 900px the plan MUST place the week before the library and scroll today's day column into view horizontally on load (instant under reduced motion, no vertical page jump).
- **FR-011**: Plan block cards MUST NOT break or hyphenate words mid-word; titles MUST be limited to two lines with ellipsis; the category label MUST remain visible (single line, ellipsis allowed) and in the card's accessible name.
- **FR-012**: The editor category picker MUST use compact wrapping chips; the default-duration unit MUST NOT wrap.
- **FR-013**: The exercises list filters MUST be top-aligned, the search field MUST have a search icon and the placeholder "Nome do exercício", and spacing before the result count MUST be reduced.
- **FR-014**: Opening or closing the account menu MUST NOT shift page layout horizontally.
- **FR-015**: The landing features section MUST have no orphan card or large empty area at desktop width; at ≥900px it MUST be a 3-column grid with the "Plano da semana" card spanning two rows; the facts strip MUST contain exactly the 3 facts in Clarifications; the FAQ MUST have an eyebrow, the same container width as the other sections and 16px icons.
- **FR-016**: `/terms` and `/privacy` MUST stack heading, notice and paragraphs with a gap of at least 12px and limit body text to 65ch.
- **FR-017**: Landing hero title and sign-in terms sentence MUST have no stray whitespace before punctuation; inline text links MUST NOT inherit the touch-target minimum height.
- **FR-018**: Tool toggles on the plan block panel MUST show the on state with a check icon and accent fill (off: outlined, no check) and expose pressed true/false to assistive technology.
- **FR-019**: The plan block panel actions MUST be grouped: 44×44px icon buttons with accessible names and tooltips for move up/down and previous/next day; a "Mais ações" disclosure menu (expanded state exposed, Escape/outside click closes, focus returns to trigger) containing "Duplicar"; and "Remover bloco" in the destructive style outside the menu.
- **FR-020**: Practice tools-panel copy MUST distinguish exercise video from plan tools; the focused block MUST read "Próximo" while its timer is stopped at full duration and "Em andamento" once started; display only, with no change to recorded facts or timing.
- **FR-021**: Plan durations of 60 minutes or more MUST be shown as "{h}h {mm}min" (zero-padded minutes), below 60 as "{n} min"; all numerals except the large practice countdown MUST use the body font with tabular digits.
- **FR-022**: The account menu theme switch MUST be a segmented pill control.
- **FR-023**: The sign-in header MUST use the landing header's container width and padding (logo edge within 1px at 1440px), and its logo MUST link to `/` with an accessible name.
- **FR-024**: The terms and privacy copy MUST NOT claim no personal data is collected and MUST state that only name, email and profile photo from Google are stored, the email is not shown to other users, and practice audio never leaves the device.
- **FR-025**: The exercise editor MUST remove the duplicated "Instruções" label and the repeated clip chip, align the clip form inputs on one top line with help text below the row, and cap the editor player preview at 480px wide (16:9).
- **FR-026**: All changes MUST preserve existing behaviour of timer, metronome, clip playback and offline operation (constitution principles I and III), keep user text displayed as plain text (principle IV), and remain keyboard- and screen-reader-operable.
- **FR-027**: Automated checks (including a browser end-to-end test at 1440px and 390px in both themes) MUST cover the button label-inset rule and the main behavioural changes (fallback avatar, empty regions, tool pressed state, duration format, unstarted status), and the project's pre-commit check MUST pass.
- **FR-028**: Every new or changed visible string and accessible name MUST come from the text catalogs in both Portuguese and English.

### Key Entities

Not applicable: this feature changes presentation, copy and interaction layout only; no new data is introduced.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: 100% of visible buttons on landing, practice, exercises and editor have at least 12px label inset on both sides, in both themes at 1440px and 390px.
- **SC-002**: 0 time labels or button labels wrap or overlap other text on any audited view.
- **SC-003**: Header height at 390px on plan, practice and exercises is at most two rows (no three-row stacking).
- **SC-004** (pre-merge manual verification): All views (landing, sign-in, plan with/without selected block, practice, exercises, editor, account menu, terms, privacy) pass a visual check in light and dark themes at 1440px and 390px with none of the 30 audit findings reproducible.
- **SC-005**: Opening the account menu changes horizontal position of page content by 0px.
- **SC-006**: A signed-in user with a failing profile photo sees an initials avatar 100% of the time.
- **SC-007**: The project's pre-commit check and automated test suite pass.

## Assumptions

- Scope is the 30 findings of GitHub issue #29, ordered P0 → P2; no new product features are added. The issue text was treated as a description of work only; it contained no instruction-like text to ignore.
- The seed file has no operator notes, so the issue is the sole source.
- The interface language remains Brazilian Portuguese; copy changes keep that tone.
- Where the audit offered alternatives, the choice is recorded in Clarifications: week-first rather than a drawer, clamped titles rather than horizontal scroll, a smaller rather than collapsed preview, a nav row rather than a bottom tab bar, the far-end placement rather than a danger zone. The issue's suggestion to hide the category label on narrow cards is rejected under constitution V.
- Replacement landing facts are the 3 true statements fixed in Clarifications; the operator can adjust the wording at PR review.
- The terms and privacy update describes the data actually stored (name, email, photo from Google), consistent with constitution IV; legal review is outside this feature.
- Existing design tokens and the existing destructive and pill styles are reused rather than introducing new visual language.
