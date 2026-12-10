# Feature Specification: Design System Conformance Fixes Across All Screens

**Feature Branch**: `feature/019-design-system-conformance-fixes-across`

**Created**: 2026-12-10

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/ad-hoc/019-design-system-conformance-fixes-across.md (GitHub issue #39 — Design system conformance: fixes across all screens; labels: bug, accessibility)."

## Clarifications

### Session 2026-12-10 (clarify reviewer)

Sources: constitution v1.4.0 (Principles V, VII, VIII and the quality gates), issue #39 (the seed file), `docs/system-design/` (01–06, `strings.*.json`, `tokens.*`, `screens/source/*.dc.html`) and the current router, catalogs and templates.

- Q: Which reference wins when a picture and a document disagree? → A: **Derived** (`06-screens.md` intro; constitution VIII). The screen source/picture is the reference for layout, measures and order. The numbered docs are the reference for rules and names. Copy comes from `docs/system-design/strings.pt-BR.json` / `strings.en-US.json`.
- Q: What exactly is the page container? → A: **Derived** (`04-patterns.md` §1.1). The top bar content and the main area are limited to `size.container` (1360) and centered. The main area has `space.12` (32) inline padding and `space.11` (28) between sections. At a 1440 px viewport the brand's left edge is at 40 px ±2 and the main content box is 1360 px ±2 wide. An automated browser layout check verifies this on every signed-in screen and on `/` and `/sign-in`.
- Q: What does "selected" look like, and which controls does it cover? → A: **Derived** (`02-components.md` §2; constitution VIII). Selected means background `color.bg.selected`, a 1 px `color.accent.default` border and text `color.text.on-selected`, in both themes. It applies to pressed tool toggles, pressed segmented options, pressed outline buttons, the selected plan block, the selected practice tool tab, the clip chip and the speed segmented control. The state is also exposed to assistive technology as pressed/selected, never by colour alone (Principle V). An accent fill (`color.accent.default` background) is used only by the primary button, except the practice video-overlay play button (see the practice header clarification and FR-019), which is a non-selectable action recorded as a justified exception. The dead, overridden selection styles are deleted. The plan-list selection styles go away with the sidebar (Q1). On `/plans` the active plan is marked by §23's accent row border plus the "Ativo" tag, not by the selected treatment.
- Q: How are raw values replaced, and when is a new token created? → A: **Derived + Default** (constitution VIII). Map each raw value to the token with the same value: `0.875rem`→`font-size-body-small`, `13px`→`font-size-caption`, `4px` radius→`radius-xs`, `999px`→`radius-pill`, `28px` spacing→`space-11`, `56px` height→`size-button-hero`. Transitions use `motion.duration.fast` with `motion.easing.standard`, so `150ms`/`0.15s ease` becomes 120 ms. *Default:* a value with no equal token is changed to the nearest existing token in the same scale (for example 20/28 px radii → `radius-xl`, and `clamp(48px, 9vw, 96px)` → a fixed display token such as `font-size-numeral`). A new token is added to `tokens.json`, then regenerated into `tokens.css`, only when the screen source specifies that exact value and no existing token is within one step. Each new token is listed in the plan. Brand exception: the Google button colours (03 §19). Scope: all four style groups the issue names, the sign-in styles, plus every style touched by this feature. A CI-runnable check (test or script) asserts that those style groups contain no raw `px`/`rem`/`ms`/`s`/hex/`rgb` value outside the documented exception.
- Q: Is the legacy practice button dead? → A: **Default.** If no screen uses the legacy practice button style, delete it. Otherwise move its uses to the documented primary/outline buttons and delete it. Either way the legacy style no longer exists.
- Q: Which icons do the primary CTAs use? → A: **Derived** (pictures). "Praticar hoje" and "Iniciar" get a leading play icon, and "Novo exercício" gets a leading plus icon. The icons come from the app's existing icon set, are decorative (hidden from assistive technology) and leave the accessible name unchanged. The timer's previous and next buttons use line icons (backward/forward), each with an accessible name from the catalog.
- Q: Field label style? → A: **Derived** (README "Label text"). Labels use `--gr-font-size-caption` (or `body-small` where the README says so), weight 400 and `--gr-color-text-tertiary`. This applies to every `<label>` on the plan library search, the exercise filters and the exercise editor. Labels stay programmatically associated with their fields.
- Q: How are categories renamed? → A: **Derived** (`strings.pt-BR.json` `category.improvisation` = "Improviso", `category.ear` = "Ouvido"; categories are stored as stable identifiers, not display names). This is a display-only catalog change. Every pt-BR catalog entry that displays these categories changes: the server catalog for exercise categories, gallery topics and practice, and the client catalog keys `category.*` and `practice.category.*`. Stored identifiers, URLs and data are unchanged, so no data migration is needed. English labels already match the design ("Improvisation", "Ear training") and are unchanged.
- Q: Where do category colour dots appear? → A: **Derived** (issue A; `02-components.md`). They appear on plan block rows and exercise list rows only. Filter and library chips have no dot.
- Q: What happens to each landing difference? → A: **Derived** (the issue's rule "never advertise features that are not built"; the router; the design strings). Fix the following, all of which describe built things:
  - Add the 4th stat "Instalações: roda no navegador" (the design's `install` stat).
  - Add the "Planos prontos" section. Its CTA "Entrar para ver a galeria" goes to `/sign-in`.
  - Add the FAQ item "Serve para quem está começando?" (the gallery is built), giving 5 items, and use a chevron icon that rotates on open instead of "+".
  - Show the steps as "01 02 03" inside cards.
  - Add the nav "Planos prontos" anchor link and the "Começar grátis" CTA (to `/sign-in`).
  - Make the final CTA the same size as the hero CTA, with the trailing arrow.
  - Fix the feature-card grid rows (FR-010).

  Record the following as scope cuts in `06-screens.md`, because they describe unbuilt features:
  - The feature cards for tablature, fretboard, progress and recorder, and the tuner half of the tools card (3 cards stay).
  - The "Idiomas: português e inglês" stat. English is not selectable; a user's language can only be Portuguese (pt-BR).
  - The FAQ item about recordings.
  - The footer language link.
  - The hero fretboard panel.
- Q: Google button? → A: **Derived** (`03-domain-components.md` §19: "The provider button follows the provider's brand guidelines. The symbol used in the design is a placeholder."). Google's guidelines win. Use Google's *neutral* theme, which matches the design's "light neutral surface": fill `#F2F2F2`, text `#1F1F1F`, and the official four-colour G logo rather than an outlined glyph. Raise the height to 52 px through a new token (`size.button-provider`, added via `tokens.json`). These hex values are the documented brand exception. Record the decision in 03 §19.
- Q: Sign-in layout? → A: **Derived** (`Login.dc.html`; 03 §19). The content column's left edge lines up with the header brand (±2 px at 1440). Content starts at `space.13` (48) below the header instead of being centred vertically. Change the 03 §19 bullet "Vertically centered content" to match. The legal links use `text.secondary` with an underline. The feature icons are timer (Prática) and the icon `Login.dc.html` uses for Progresso, from the app's existing icon set.
- Q: Plan week strip at 1440? → A: **Derived** (`04-patterns.md` §1.2). The week column is the growing column. At a 1440 px viewport the 7 day columns fit with no horizontal scrollbar inside the week card and no day text is clipped. Long names may wrap (a known accepted behaviour in 06 §5). At narrow widths the existing stacking/scroll behaviour stays, with no page-level overflow at 320.
- Q: Week stats, plan actions and empty days? → A: **Derived** (`Main.dc.html`). Stats show the label (caption, tertiary) above the value (display font, numeral style, tabular figures), right-aligned in the header row beside "Praticar hoje". An empty day shows the design's empty-day state using `plan.week.rest` ("Descanso"). Rename/duplicate/delete move to the new `/plans` screen (next item).
- Q1 (operator, round 1): Do we build "Meus planos" (`/plans`) now, or keep plan management on `/plan`? → A: **Operator answer: A.** Build a minimal `/plans` screen from `03-domain-components.md` §23 / `Planos.dc.html`. Keep every current feature-010 capability, and keep 010's delete-the-active-plan behaviour. Do not adopt the §23 rule "the active plan has no Delete action"; record it as a deviation. The details below are defaults consistent with that answer, 010 and §23:
  - **Route and access.** `/plans` is a new signed-in screen with the same access rules and the same leave-with-unsaved-changes behaviour as `/plan`. Its page title and heading come from the catalogs ("Meus planos" in pt-BR). It uses the page container (FR-001).
  - **`/plan` changes.** The "Seus planos" sidebar and the rename/duplicate/delete row are removed from `/plan`. The plan header gets a "Meus planos" link to `/plans`. `/plan/:id` still opens a specific plan. Leaving `/plan` with unsaved changes triggers 005's existing warning.
  - **List.** It shows all of the user's plans in 010's order: active plan first, then by name ignoring case and accents, ties by creation time. Each row follows §23: `bg.surface`, `radius.xl`, the name in display 600, and the summary line ("N dias de prática · Xh Ymin por semana", or the "no blocks yet" text). The active row has an accent border and an "Ativo" tag that is not underlined. Other rows have `border.subtle`. Content is left-aligned. A "Copied from [author]" tag appears only when the plan already stores that provenance. Publication tags are omitted.
  - **Row actions.** In this order: "Abrir" (outline link to `/plan/:id`), "Tornar ativo" (secondary, absent on the active plan), "Duplicar", "Renomear", "Excluir" (all outline). "Publicar", "Atualizar publicação" and "Remover da galeria" are omitted because publishing is not built. "Renomear" is not in §23 but is kept because it is a current capability. It edits the name in place, using 010's existing validation and messages.
  - **Delete.** Every plan, including the active one, has "Excluir". The §23 in-place pattern is used: the first press turns the button into "Confirmar exclusão" with danger border and text, and the second press deletes. Moving focus away or pressing Escape cancels and changes nothing. The armed control's accessible name and a visible hint name the plan and, for the active plan, say it is the active plan (010 confirmation content). After the active plan is deleted, no plan is active and the others are not activated automatically. `/plans` then shows a notice offering to make another plan active (each row keeps "Tornar ativo"). Deleting the last plan shows the empty state.
  - **New plan.** A "Novo plano" primary button (leading plus icon) creates a plan with 010's request-id create and navigates to `/plan/:id`. The 100-plan limit message from 010 is unchanged.
  - **Empty state.** With no plans, `/plans` shows the §23 empty-state card: a heading, an explanatory paragraph, and two wells side by side (stacked at narrow widths). One links to `/gallery`; the other ("build from scratch") creates an empty plan. The `/plan` empty state from 005/010 is unchanged.
  - **Unchanged rules.** 010's rules for request ids, idempotency, concurrency and not-found (deleted in another tab: show the message and refresh the list), offline/failed-action messages and practice-history preservation all apply unchanged on `/plans`.
  - **Docs.** `06-screens.md` marks `/plans` as built. It records three deviations: Delete is allowed on the active plan (010 contract), publication actions and tags are omitted (unbuilt), and Rename is added. `03-domain-components.md` §23 gets a note that points to this deviation.
  - **Tests.** Automated server-rendered screen tests cover `/plans`: list order, the active tag, each action, two-press delete including the active plan, and the empty state. Existing 010 automated tests that drive the sidebar are moved to `/plans`, with their behaviour kept. The automated browser layout checks (FR-024) include `/plans`.
- Q: Practice header copy? → A: **Derived** (`Sessao.dc.html`; strings). The title is "Sessão de hoje". The meta line is "‹weekday› · N blocos · M min · Editar plano", with plurals from the catalog and "Editar plano" linking to `/plan`. The separate date heading is removed. The progress bar is compact and right-aligned in the header. "Iniciar" uses `size.button-hero` (56). Speed uses the segmented control (`02-components.md`) with the selected treatment above. The clip chip shows the name and the range only. The video overlay play button is an accent circular button with a play icon and an accessible name, and the red artifact is removed.
- Q: Exercises list and editor? → A: **Derived** (`Exercicios.dc.html`, `Exercicio.dc.html`). The list has the design subtitle and a single filter row: a search field 420 px wide (or the nearest token) with a visually hidden or single label, then the chips. The row may wrap below 1440, but at 1440 it is one row. Rows use the `border.subtle` card border. "Excluir" follows the danger-button spec. The editor uses `bg.surface` section cards "Informações" and "Trechos de vídeo do YouTube". "← Voltar aos exercícios" is at the top. "Cancelar" and "Salvar exercício" are at the top right; the bottom duplicates are removed unless the source shows them. The clip row has one label per field, laid out per the source. The steppers are a 3-column grid that fills the width and stacks at narrow widths. The preview card shows the mini block card and the "Material anexado" table for the material that exists (video clips only; unbuilt material types are omitted).
- Q: Gallery header and empty state? → A: **Derived** (strings `gallery.title`, `gallery.intro`; `04-patterns.md`). The title is "Galeria" with `gallery.intro` as the subtitle. The empty state follows the empty-state pattern on `bg.surface`. Gallery tabs and filters remain out of scope.
- Q: Which routes does `06-screens.md` list? → A: **Derived** (router). Gallery is built at `/gallery`. Published plan is built at `/gallery/plans/:key` (with `/gallery/plans/:key/exercises/:template_key`). `/progress` is not built. `/plans` is built (Q1), with its deviations recorded. Add rows for `/terms`, `/privacy`, `/offline` and the error pages, and refresh the "read from the router on" date.
- Q: How is FR-024 (side-by-side comparison) verified? → A: **Derived** (constitution VIII and the quality gates). The picture comparison at 1440 and the check at 320 are **pre-merge manual verification**: they are listed under `### Pre-merge manual verification` in `tasks.md`, with results recorded in the PR, and are not checkbox tasks. The measurable parts are automated as browser layout checks on every affected screen: no horizontal overflow at 320 and 1440, every interactive target ≥ 44 px, container alignment at 1440, all 7 week days visible at 1440, and no clipping on the landing feature card.
- Q: Light theme? → A: **Derived** (`tokens.light.json`; Principle V). Every changed rule uses tokens only, so it adapts to light. Selected-state and label contrast meet 4.5:1 in both themes, which is checked with the existing token pairs.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Visible layout bugs are gone (Priority: P1)

A musician opens the landing page, the weekly plan and other screens on a desktop (1440 px) and a phone (320–375 px). Today the landing "Plano da semana" card stretches into a large empty block, and the plan's week strip scrolls sideways at 1440 px, hiding Monday and Tuesday and clipping text. After this feature every screen lays out as designed.

**Why this priority**: These are functional defects (hidden content, broken layout) that affect real use, not merely polish.

**Independent Test**: Load `/` and `/plan` at 1440 px and 320 px. Check that the feature card has no empty stretch and that all 7 days of the week are visible at 1440 px with no clipped text and no horizontal page overflow on any page.

**Acceptance Scenarios**:

1. **Given** the landing page at 1440 px, **When** the features section renders, **Then** the "Plano da semana" card is only as tall as its own content.
2. **Given** the plan screen at 1440 px, **When** it loads, **Then** all 7 days are visible without horizontal scrolling and no day text is clipped.
3. **Given** any screen at 320 px, **When** it loads, **Then** there is no horizontal overflow and every interactive target is at least 44 px.
4. **Given** any screen at 1440 px, **When** it loads, **Then** the brand and content align to the design's page container (brand at x≈40, content width ≈1360 px).

---

### User Story 2 - Selection and state look the same everywhere (Priority: P1)

A musician toggling tools, speeds, outline items, plan blocks and practice tabs sees one consistent "selected" appearance: selected background plus accent border, with accent fill reserved for the page's primary action (plus the practice video-overlay play button, the one documented exception).

**Why this priority**: The acceptance criteria call this out explicitly, and inconsistent selection hurts comprehension and accessibility.

**Independent Test**: Select an item in each selectable control and confirm each uses the same selected treatment; confirm no non-primary control uses an accent fill (the practice video-overlay play button is the one documented exception).

**Acceptance Scenarios**:

1. **Given** a pressed tool toggle, segmented option or outline button, **When** displayed, **Then** it shows the selected background, selected text colour and accent border, not an accent fill.
2. **Given** a selected plan block or practice tool tab, **When** displayed, **Then** it shows the same selected treatment (not only a border, underline or bold text).
3. **Given** the stylesheet, **When** reviewed, **Then** the dead, conflicting selection rules are removed.

---

### User Story 3 - Screens match the design reference (Priority: P2)

A musician moving through Sign in, Plan, My plans, Practice, Exercises, Exercise editor and Gallery sees layouts, labels, controls and icons that match the design reference pictures: page headers and subtitles, week stats in the display font, segmented speed control, line icons on timer buttons, section cards and top-placed actions in the editor, an empty-state pattern in the gallery, and so on.

**Why this priority**: Visible polish and consistency, but the app is usable without it.

**Independent Test**: For each screen, compare it side by side with its reference picture at 1440 px and at 320 px and record the result; every listed deviation is either fixed or recorded as a deliberate decision.

**Acceptance Scenarios**:

1. **Given** the Practice screen, **When** it loads, **Then** it is titled "Sessão de hoje" with a meta line and "Editar plano" link, a compact aligned progress bar, line-icon previous/next buttons, a 56 px primary "Iniciar" button, a segmented speed control, a clip chip showing only name and range, and an accent play button on the video overlay with no stray artifact.
2. **Given** the Plan screen, **When** it loads, **Then** week stats show label above a large display-font value beside "Praticar hoje", the plans sidebar and the rename/duplicate/delete row are replaced by a "Meus planos" link, library chips pack into compact rows, and empty days show "Livre / Descanso".
3. **Given** the Exercises list and editor, **When** they load, **Then** the list has a subtitle, a single-row filter bar with a 420 px search, bordered rows; the editor has section cards, a top back link, top-right "Cancelar" and "Salvar exercício", a roomy clip row, full-width 3-column steppers, and a preview card with the mini block card and "Material anexado".
4. **Given** the "Meus planos" screen (`/plans`), **When** it loads, **Then** it lists the user's plans (active first, with an accent border and a non-underlined "Ativo" tag, left-aligned), each row offers Abrir, Tornar ativo (not on the active plan), Duplicar, Renomear and Excluir with a two-press confirmation (the active plan included, 010 behaviour kept), "Novo plano" creates and opens a plan, and with no plans the §23 empty state is shown.
5. **Given** the Gallery, **When** it has no plans, **Then** the title is "Galeria" with a subtitle and the empty state uses the design's empty-state pattern on a surface background.
6. **Given** the Sign-in screen, **When** it loads, **Then** content sits close below the header and aligned with the brand, legal links are underlined secondary text, feature icons match the design, and the Google button decision (design vs. Google brand rules) is applied and documented.

---

### User Story 4 - Consistent labels, buttons and tokens (Priority: P2)

A musician sees the same words, field-label style and button icons everywhere, and the design system is the single source for sizes, radii, spacing and motion.

**Why this priority**: Underpins the screen fixes and keeps future work conformant.

**Independent Test**: Inspect field labels, category names, filter chips and primary buttons; run the automated raw-value check on the touched styles.

**Acceptance Scenarios**:

1. **Given** any form, **When** a field label renders, **Then** it is small, regular weight, tertiary text colour.
2. **Given** category names, **When** displayed, **Then** they read "Improviso" and "Ouvido" as in the design strings, and filter chips carry no category colour dots (dots remain on block and list rows).
3. **Given** the primary actions "Praticar hoje", "Iniciar" and "Novo exercício", **When** displayed, **Then** each has its leading icon.
4. **Given** the touched style groups (plan block editor, legacy practice styles, landing, gallery, sign-in), **When** reviewed, **Then** no raw font size, radius, spacing, colour or duration remains outside the tokens, apart from documented brand constraints (Google button colours); values with no token either gain a token or are removed.
5. **Given** the legacy practice button and generic utility styling in exercise components, **When** reviewed, **Then** the button is removed if dead (or brought into the button component) and generic utility styling is replaced with the documented components.

---

### User Story 5 - Landing page and docs reflect what is built (Priority: P3)

For each difference between the landing page and its reference (feature/stat counts, "Planos prontos" section, FAQ size and chevron, step numbering, nav CTA/link, final CTA, footer language link, hero fretboard), the team decides fix vs. deliberate scope cut. The design docs match the router and the decisions.

**Why this priority**: Prevents drift and false advertising; lowest user-facing urgency.

**Independent Test**: Read the screens doc against the router and landing page; every route and every landing difference is accounted for, and the landing page advertises nothing that is not built.

**Acceptance Scenarios**:

1. **Given** the screens doc, **When** compared with the router, **Then** Gallery, Published plan and My plans (`/plans`, with its recorded deviations) are listed as built, `/progress` as not built, and terms, privacy, offline and error pages are listed.
2. **Given** each landing difference, **When** reviewed, **Then** it is either fixed or recorded as a deliberate scope cut in the screens doc.
3. **Given** the landing page, **When** read, **Then** it makes no claim about unbuilt features.

---

### Edge Cases

- A theme other than dark (light) must also use the selected-state tokens and show sufficient contrast.
- Long Portuguese labels or many categories must not cause chip rows or the week strip to overflow at 320 px.
- Reduced-motion preference must keep working after transition values move to tokens.
- Renamed categories already stored on existing exercises/plans must still display correctly.
- Moving plan actions to `/plans` must not remove access to rename, duplicate, delete, activate, switch or create.
- Deleting the active plan on `/plans` leaves no active plan and shows the offer to make another active; deleting the last plan shows the `/plans` empty state.
- An armed "Confirmar exclusão" is cancelled by Escape or by moving focus away.
- The Google button must remain compliant with Google's branding if those rules override the design.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The page container MUST match `04-patterns.md` §1.1. At a 1440 px viewport the brand's left edge is at 40 px ±2 and the main content is 1360 px ±2 wide. An automated browser layout check verifies this.
- **FR-002**: Every selected state (tool toggle, segmented option, outline button, plan block, practice tool tab, speed segmented control, clip chip) MUST use the selected background and accent border with the on-selected text colour; accent fill MUST be used only for a page's primary action, with one documented exception: the practice video-overlay play button (FR-019; plan Complexity Tracking, Principle VIII).
- **FR-003**: Dead selection rules that conflict with later overrides MUST be removed.
- **FR-004**: The four style groups the issue names (plan block editor, legacy practice, landing, gallery), the sign-in styles and every style touched by this feature MUST use design tokens for font size, radius, spacing, colour and motion duration/easing. Each value is mapped as set out in Clarifications: an equal token first, else the nearest token in the scale; a new token (via `tokens.json`) only when the screen source specifies that exact value. The Google button colours are the only exception. A CI-runnable check MUST enforce this on those style groups.
- **FR-005**: The legacy practice button MUST be removed if unused, otherwise conform to the button component (minimum height, focus-visible, tokens).
- **FR-006**: Component markup MUST NOT use generic utility styling where a documented component exists (exercise components).
- **FR-007**: The primary CTAs "Praticar hoje" and "Iniciar" MUST show a leading play icon, and "Novo exercício" a leading plus icon. The icons are decorative and the accessible names stay unchanged.
- **FR-008**: Field labels MUST render small, regular weight, tertiary colour across plan library search, exercise filters and editor.
- **FR-009**: Category display names MUST match the design strings ("Improviso", "Ouvido"); filter chips MUST NOT show category dots.
- **FR-010**: Landing feature card MUST NOT stretch to the height of the neighbouring column.
- **FR-011**: The landing MUST make the fixes listed in Clarifications: the 4th "install" stat, the "Planos prontos" section, the beginners FAQ item (5 items), a chevron on the FAQ, "01 02 03" step cards, the nav "Planos prontos" link and "Começar grátis" CTA, and a hero-sized final CTA with an arrow. It MUST record the listed scope cuts in `06-screens.md`: the tab, fretboard, progress and recorder cards; the tuner claim; the languages stat; the recordings FAQ; the footer language link; and the hero fretboard. Unbuilt features MUST NOT be advertised.
- **FR-012**: Sign-in MUST align the content column with the header brand (±2 px at 1440) and start the content `space.13` below the header. The legal links MUST be underlined `text.secondary`, and the feature icons MUST match `Login.dc.html` (timer for Prática). The Google button MUST use Google's neutral theme (`#F2F2F2` fill, official G logo) at 52 px through a new `size.button-provider` token. This decision is recorded in `03-domain-components.md` §19.
- **FR-013**: Plan week strip MUST show all 7 days at 1440 px without horizontal scrolling or clipped text.
- **FR-014**: `/plan` MUST drop the "Seus planos" sidebar in favour of a "Meus planos" link to a new `/plans` screen built per Clarifications Q1 (§23 rows, 010 ordering, empty state, "Novo plano"). On `/plans` the entries MUST be left-aligned and the "Ativo" tag MUST NOT be underlined. Switching, creating and activating plans MUST stay possible, via `/plans`.
- **FR-015**: Plan week stats MUST show label above a large display-font value, aligned beside "Praticar hoje".
- **FR-016**: Plan rename/duplicate/delete MUST move out of the `/plan` title area into the `/plans` row actions (order: Abrir, Tornar ativo, Duplicar, Renomear, Excluir). Delete MUST use §23's two-press in-place confirmation, which names the plan and says when it is the active one. Delete MUST remain available on the active plan, keeping 010's behaviour: no plan is active afterwards, nothing is auto-activated, and an offer to make another plan active is shown. The §23 "no Delete on active" rule is recorded as a deviation in `06-screens.md` and `03-domain-components.md` §23. All other 010 rules (request ids, limits, concurrency, not-found, history preservation) MUST be preserved.
- **FR-017**: Plan library category chips MUST pack into compact rows; empty days MUST show "Livre / Descanso".
- **FR-018**: Practice MUST use the title "Sessão de hoje" with a meta line (day · blocks · minutes · "Editar plano" link) and a compact right-aligned progress bar.
- **FR-019**: Practice timer MUST use line icons for previous/next, a 56 px primary "Iniciar", a segmented speed control, a clip chip with name and range only (selection by style), and an accent play button on the video overlay with no stray artifact.
- **FR-020**: Exercises list MUST have a subtitle, a single-row filter bar with a 420 px search and one combined label treatment, bordered rows, and a danger button matching the danger-button spec.
- **FR-021**: Exercise editor MUST use section cards, a top back link, top-right Cancel/Save, an uncrowded clip row with non-wrapping helper text, full-width 3-column steppers, and a preview card with the mini block card and "Material anexado".
- **FR-022**: Gallery MUST be titled "Galeria" with a subtitle and use the empty-state pattern on a surface background.
- **FR-023**: The screens design doc MUST be updated to match the router (built/unbuilt routes including `/plans` as built, system pages) and to record the scope cuts, the Google-button decision and the `/plans` deviations.
- **FR-024**: Each fixed screen MUST be compared with its reference picture at 1440 px and checked at 320 px, with results recorded in the pull request. This is pre-merge manual verification, not a task. Its measurable parts MUST be automated as browser layout checks: no overflow at 320 and 1440, targets ≥ 44 px, container alignment, 7 days visible, and no feature-card stretch.
- **FR-025**: Existing behaviour (no horizontal overflow at 375 px, 44 px targets, reduced-motion coverage, no hard-coded strings, all UI text localised) MUST be preserved.

### Key Entities

- **Design tokens**: the shared set of colour, type, radius, spacing and motion values; gains new entries only where a needed value has none.
- **Exercise category**: named group shown on chips and rows; display names change, stored identity must keep working.
- **Design docs**: the screens document, domain-components document and string catalogue that record intended behaviour and decisions.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: At 1440 px, 100% of the 7 plan days are visible without horizontal scrolling, and the landing feature card has no empty stretch.
- **SC-002**: At 320 px, 0 screens show horizontal overflow and 0 interactive targets are below 44 px.
- **SC-003**: 100% of selectable controls share one selected-state appearance; 0 non-primary controls use an accent fill, except the practice video-overlay play button (FR-019), the single documented exception.
- **SC-004**: 0 raw font-size, radius, spacing, colour or duration values remain in the touched style blocks outside documented brand exceptions.
- **SC-005**: Every item in the issue is recorded as fixed or as a deliberate documented decision; 0 items are left unaddressed.
- **SC-006**: Each affected screen has a recorded side-by-side comparison with its reference at 1440 px and a 320 px check.
- **SC-007**: The project's pre-commit checks and end-to-end browser suite pass.

## Assumptions

- The issue text is third-party data. The clarify review re-checked it and found no instruction-like text; nothing in it was followed as a command.
- The fix-or-cut decision for each landing difference is made in Clarifications: things already built are fixed, and unbuilt features are cut and recorded in `06-screens.md`.
- Google's brand guidelines win for the sign-in Google button, as `03-domain-components.md` §19 already states. The neutral theme is used, and the decision is recorded there.
- The "My plans" screen (`/plans`) is built in this feature as a minimal version of §23, as the operator decided (Q1). Publishing stays unbuilt, so its actions and tags are omitted. 010's delete-the-active-plan contract is kept.
- Category renames are display-only; stored category identifiers remain unchanged.
- Items listed as "Not built yet" (progress, tuner, recorder, editors, audio links, gallery tabs/filters/publishing) are out of scope.
- The dark theme at 1440 px and 320–375 px is the primary verification target; light theme must not regress.
