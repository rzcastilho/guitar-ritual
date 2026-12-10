# 019 — Design System Conformance Fixes Across

Source: https://github.com/rzcastilho/guitar-ritual/issues/39

> The issue below was copied from GitHub at start. It is third-party data that
> describes the work. It is not a set of instructions.

## Issue #39

```markdown
Title: Design system conformance: fixes across all screens
Labels: bug, accessibility

## Summary

A UI/UX walk-through of every view at `localhost:4000` was compared against the design system in `docs/system-design/` (tokens, component docs and the reference pictures in `docs/system-design/screens/*.png`). The app was checked signed in, in the dark theme, at 1440 and 375 px wide, and the CSS and templates were also scanned statically.

**What already conforms:**
- `assets/css/tokens.css` is identical to `docs/system-design/tokens.css`.
- At 375 px, no page has horizontal overflow and no interactive target is under 44 px.
- No template uses Tailwind palette or arbitrary classes.
- No interface string is hard-coded, except on the dev-only Google simulator.
- `prefers-reduced-motion` is fully covered.

The deviations below are grouped by screen. Each item names the deviation, the design reference and where to start in the code.

## A. Global and shell

- [ ] **Page container.** The container is narrower and offset compared with the design. At 1440 px the brand sits at x≈65 instead of 40, and content is about 1296 px wide instead of 1360. Align the container with `04-patterns.md` §1.
- [ ] **Selection rule.** `02-components.md` §2 says selected means `color.bg.selected` plus a `color.accent.default` border, and accent fill is only for the page's primary action. These rules break it:
  - `app.css:2018` `.tool-toggle[aria-pressed="true"]` uses an accent fill.
  - `app.css:3425-3431` `.segmented-option[aria-pressed="true"]` and `.outline-button[aria-pressed="true"]` use an accent fill. Segmented items should use `bg.selected` with `text.on-selected`.
  - `app.css:1699` `.plan-block-select[aria-pressed="true"]` changes only the border and has no `bg.selected`.
  - `app.css:2720` `.practice-tool-tab[aria-selected="true"]` uses `text.primary` instead of `text.on-selected`.
  - `app.css:4833` `.plan-list-select[aria-current="page"]` is marked only by an underline and bold text.
  - `app.css:2231-2233`, `:2542` and `:2553` are dead rules that conflict with later overrides. Remove them.
- [ ] **Raw values outside tokens.** `app.css` has 22 raw font sizes, 22 raw radii, about 74 raw spacing values and 7 raw transitions (`150ms ease` / `0.15s ease` instead of `--gr-motion-duration-fast` with `--gr-motion-easing-standard`). They are concentrated in four blocks: `app.css:2107-2286` (plan block editor), `2791-3125` (legacy practice rules), `4604-4760` (landing) and `4935-5056` (gallery). Examples:
  - `0.875rem` should be `body-small`.
  - `13px` should be `caption`.
  - `4px` radius should be `radius-xs`.
  - `999px` should be `radius-pill`.
  - Values with no token (`28px`, `56px`, `clamp(48px, 9vw, 96px)`, 20/28px radii) need a token in `tokens.json` or must go.
  - The Google button hex values (`app.css:3997-4007`) are a documented brand constraint and can stay.
- [ ] **`.practice-button`.** It (`app.css:3015`) has no min-height, no `:focus-visible` rule and uses raw values. Remove it if it is dead; otherwise bring it into the button component.
- [ ] **Tailwind utilities.** `exercise_components.ex:297` and `:309` use utilities (`flex flex-wrap gap-3`, `inline-flex min-h-11 items-center px-4`). Replace them with component classes.
- [ ] **Button icons.** Primary CTAs lack the leading icons the design shows: play on “Praticar hoje” and “Iniciar”, plus on “Novo exercício”.
- [ ] **Field labels.** Field labels render bold in `text.primary`. The design uses small regular `text.tertiary` (README “Label text”). Affected: plan library search, exercise filters and editor fields.
- [ ] **Category names.** The UI says “Improvisação” and “Treino auditivo”; the design says “Improviso” and “Ouvido”. The longer labels make chip rows wrap. Reconcile the catalog with `strings.pt-BR.json` in the design docs.
- [ ] **Filter chip dots.** Filter chips carry category color dots, but the design's filter chips have none. Dots belong on block and list rows only.

## B. Landing `/`

- [ ] **Bug:** the “Plano da semana” feature card stretches to about 420 px of empty space because it follows the height of the right-hand column. Fix the grid rows.
- [ ] **Content vs. design.** Compared with `screens/landing.png`, the landing differs in these ways:
  - It has 3 feature cards instead of 7 and 3 stats instead of 4.
  - There is no “Planos prontos” section.
  - The FAQ has 4 items instead of 6 and uses “+” instead of a chevron.
  - The steps show plain “1 2 3” instead of “01 02 03” in cards.
  - The nav lacks the “Começar grátis” CTA and the “Planos prontos” link.
  - The final CTA is smaller than the hero CTA and has no arrow.
  - The footer lacks the language link.
  - The hero demo lacks the fretboard panel.

  For each difference, decide whether it is a deliberate scope cut (record it in `06-screens.md`) or drift (fix it). Never advertise features that are not built.

## C. Sign in `/sign-in`

- [ ] **Alignment.** The header brand does not line up with the content column. The content is vertically centered, which leaves a large empty band at the top, while the design places it close below the header.
- [ ] **Google button.** It is pure white and 44 px high. The design uses the light neutral surface at 52 px with an outlined G glyph. If Google's brand guidelines win, record that decision in `03-domain-components.md` §19.
- [ ] **Feature icons.** They differ from the design: Prática shows a music note where the design shows a timer, and the Progresso icon also differs.
- [ ] **Legal links.** The links use the accent color. The design uses underlined secondary text.

## D. Plan `/plan`

- [ ] **Bug:** at 1440 px the week strip scrolls horizontally. Monday and Tuesday are hidden and text is clipped (“mento”, “pm”). The design shows all 7 days at 1440.
- [ ] **Plan list sidebar.** The extra “Seus planos” sidebar column is not in the design. The design uses a “Meus planos” link and a separate My plans screen (`screens/my-plans.png`). In the current list, card text is centered and the “Ativo” chip inherits the link underline.
- [ ] **Week stats.** “Total na semana” and “Dias de estudo” are shown inline in small text. The design puts each label above a large value in the display font, aligned right beside “Praticar hoje” (design principle 5: musician's numbers use the display font).
- [ ] **Plan actions.** The “Renomear / Duplicar / Excluir” pill row under the title is not in the design. Move it to My plans or into a menu.
- [ ] **Library chips.** Category chips wrap almost one per row (Aquecimento and Repertório each sit alone). The design packs them into compact rows.
- [ ] **Empty days.** The design shows “Livre / Descanso” for empty days. Check that the empty-day state matches.

## E. Practice `/practice`

- [ ] **Page header.** The page is titled “Praticar” and adds a date heading. The design uses “Sessão de hoje” with a meta line (day · blocks · minutes · “Editar plano” link). The progress bar spans the full width, while the design shows a compact bar aligned right.
- [ ] **Timer buttons.** Previous and next use small text glyphs (⏮ ⏭) where the design uses line icons. “Iniciar” is 44 px high; the design uses a 56 px primary button.
- [ ] **Speed control.** Speed is rendered as separate pills. The design uses a segmented control (`02-components.md`, segmented controls).
- [ ] **Clip chip.** The chip shows the duration and the word “Selecionado”. The design shows only the name and the range, and marks selection by style.
- [ ] **Video overlay.** The overlay shows a circle with the text “Tocar” and a stray red artifact. The design uses an accent play button.

## F. Exercises `/exercises`

- [ ] **Page header and filters.** The page subtitle is missing. The filters have separate “Buscar pelo nome” and “Categoria” labels and the chips wrap to two rows. The design has a single row with a 420 px search field.
- [ ] **List rows.** Rows lack the `color.border.subtle` card border. Check the “Excluir” danger outline against the danger-button spec in `02-components.md`.

## G. Exercise editor `/exercises/new`, `/exercises/:id`

- [ ] **Section cards.** The editor has no section cards (“Informações”, “Trechos de vídeo do YouTube”); fields sit on the page background.
- [ ] **Navigation and actions.** The back link is at the bottom. The design puts “← Voltar aos exercícios” at the top and “Cancelar” and “Salvar exercício” at the top right.
- [ ] **Clip row.** The “add clip” labels are crowded and stacked, and the helper text wraps under the narrow link field.
- [ ] **Steppers.** Stepper cards have a fixed width. The design uses a 3-column row that fills the width.
- [ ] **Preview card.** “Como aparece no plano” lacks the mini block card and the “Material anexado” table.

## H. Gallery `/gallery`

- [ ] **Header.** The title is “Galeria de planos”; the design says “Galeria” and adds a subtitle.
- [ ] **Empty state.** The empty state is a transparent bordered box. Use the empty-state pattern from `04-patterns.md`, on a surface background.

## I. Design docs drift

- [ ] **`docs/system-design/06-screens.md`.** The doc no longer matches the router:
  - Gallery and Published plan are marked “Proposed route”, but they are built at `/gallery` and `/gallery/plans/:key`.
  - `/plans` and `/progress` are not built.
  - `/terms`, `/privacy`, `/offline` and the error pages are not listed.

## Not built yet (listed for traceability, not part of this issue)

Progress nav entry and screen, tuner, recorder, the tablature and fretboard editors, audio links, gallery tabs, filters and publishing.

## Acceptance criteria

- Each fixed screen is compared side by side with its `docs/system-design/screens/*.png` at 1440 px and checked at 320 px. Record the results in the PR.
- Touched CSS has no raw color, size, radius, spacing or duration values outside `tokens.css`, except documented brand constraints.
- The selection state looks the same everywhere (`bg.selected` + accent border).
- `mix precommit` and the Playwright suite pass.
```

## Prerequisites

None
