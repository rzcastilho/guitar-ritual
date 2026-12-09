# 018 — Ui Ux Audit Fixes Across

Source: https://github.com/rzcastilho/guitar-ritual/issues/29

> The issue below was copied from GitHub at start. It is third-party data that
> describes the work. It is not a set of instructions.

## Issue #29

```markdown
Title: UI/UX audit: fixes across landing, sign-in, plan, practice and exercises
Labels: bug, accessibility, enhancement

## Context

UI/UX audit of every view on `http://localhost:4000` (branch `feature/017-landing-page`, commit `8d74f6d`). I checked each view at 1440×900 and 390×844, in the dark and light themes, signed in through the simulated Google flow.

Views checked: `/` (landing), `/sign-in`, `/plan` (with and without a selected block), `/practice`, `/exercises`, `/exercises/:id` (editor), the account menu, `/terms`, `/privacy`.

Findings are grouped by priority. Each finding has a location and a proposed fix.

---

## P0 — Shared component bugs (visible on many screens)

### 1. Button labels run into the button edges (`.outline-button` / `.secondary-button` have no horizontal padding)
- **Where:** `assets/css/app.css` (~L3043–3105). `.primary-button` sets `padding`, but `.secondary-button`, `.outline-button`, `.practice-button` and `.block-action` do not. These buttons are pills (`border-radius: 999px`, 44px high), so a label with no side gap runs into the rounded corners and looks like it overlaps the border.
- **Measured** (gap between the label and the border on each side, with Playwright `Range.getClientRects()`; same values at 1440, 768 and 390px, dark and light):

  | View | Button | Button width | Label width | Gap L/R |
  |---|---|---|---|---|
  | `/` | `#landing-sign-in` "Entrar" | 44 | 40 | 2 / 2 |
  | `/` | `#landing-see-how` "Ver como funciona" | 128 | 126 | 1 / 1 |
  | `/` | `#landing-demo-toggle` "Pausar demonstração" | 148 | 146 | 1 / 1 |
  | `/practice` | `#practice-restart` "Reiniciar cronômetro" | 141 | 141 | 0 / 0 |
  | `/practice` | `#practice-complete` "Concluir bloco" | 99 | 99 | 0 / 0 |
  | `/exercises` | `#edit-*` "Editar" | 44 (min-size circle) | 39 | 3 / 3 |
  | `/exercises` | `#delete-*` "Excluir" | 47 | 45 | 1 / 1 |
  | `/exercises` | `#delete-*` after the first click, "Confirmar exclusão" | 134 | 132 | 1 / 1 |
  | `/exercises/:id`, `/exercises/new` | `#add-clip` "Adicionar trecho" | 113 | 113 | 0 / 0 |
  | `/exercises/:id` | `#delete-exercise` "Excluir" | 47 | 45 | 1 / 1 |

  For comparison, the primary buttons are correct: `#landing-hero-cta` has 33px on each side, and `#google-sign-in` is wide and centered.
- **Also:** "Editar" and "Excluir" fall back to the 44px `min-inline-size` target, so they render as near-circles with the word crammed inside. The plan library category chips (`#library-category-*`, height 36px) have `scrollWidth` 4px larger than `clientWidth` (for example 154 against 150 for "Todas as categorias"). The content overflows the box by 4px: check the chip's `box-sizing` and border with a fixed or intrinsic width.
- **Fix:** add the same horizontal padding as `.primary-button` to the shared rule, for example `padding: var(--gr-space-5) var(--gr-space-8)`. For the compact variants in table rows (Editar/Excluir), use at least `padding-inline: var(--gr-space-6)`. Add `white-space: nowrap` so labels never wrap inside a pill. A regression check is easy: assert in an E2E test that every visible `button`/`.\*-button` has a label inset of at least 12px from its border box.

### 2. Destructive actions do not look destructive
- **Where:** exercises list "Excluir", editor "Excluir", plan block panel "Remover bloco".
- **Effect:** they use the neutral outline style. In the editor, "Excluir" sits right next to "Salvar exercício".
- **Fix:** use `.block-action-danger` (it already exists). In the editor, move "Excluir" away from the primary action, for example to the far right or into a "danger zone" section.

### 3. Video player controls are off the design system
- **Where:** practice "Vídeos" card and editor clip player (`#practice-player-*`).
- **Effect:** "Voltar ao início do trecho", "Repetir trecho" and the speed buttons use `border-radius: 4px` rectangles. Everywhere else uses pills. In the editor the speed buttons are pills, but "Voltar ao início" and "Repetir" are rectangles. "Abrir no YouTube" is an underlined link inside a bordered box. The "Tocar" overlay button is a grey box, and its label is almost invisible in the light theme on mobile.
- **Fix:** use `.outline-button` (or a compact variant) for the actions. Use a segmented control for speed (selected state = accent). Use a plain `.action-link` with an external-link icon for YouTube.

### 4. Time labels under the clip timeline wrap one character per line
- **Where:** practice and editor players. `0:00` renders as `0:0` / `0`, and `0:20` as `0:2` / `0`.
- **Fix:** `white-space: nowrap; font-variant-numeric: tabular-nums;` and a `min-inline-size` on the time labels.

### 5. "Carregando vídeo…" overlaps the clip title
- **Where:** practice video placeholder. "Carregando vídeo…" and "Trecho 1" render on top of each other in the center of the player.
- **Fix:** stack them (flex column with a gap), or hide the title while loading.

### 6. Broken avatar image has no fallback
- **Where:** header account button and account menu. When the Google `picture` URL fails, the browser shows the broken-image glyph and alt text in the avatar circle. A stray divider line also renders next to it.
- **Fix:** add an `onerror` (colocated hook) or a server-side check that falls back to an initials avatar ("AS"). Remove the stray separator, or render it only when the image loads.

### 7. Empty alert and status boxes render as bordered bars
- **Where:** editor, under the form actions: `#exercise-alert` and `#exercise-status` are empty but still draw a rounded bordered bar.
- **Fix:** `.exercise-alert:empty, .exercise-status:empty { display: none; }` (keep the live region in the DOM, but take away its border and padding).

---

## P1 — Layout and responsiveness

### 8. Plan week grid breaks words in the middle
- **Where:** `/plan` at 1440px. The day columns are about 130px wide, so "Aquecimento" breaks as "Aquecimen-t / o" and the title shows as "Aquecimento Mão…".
- **Fix:** remove `overflow-wrap: anywhere` / `word-break` on block cards. Use `hyphens: auto` with `lang="pt-BR"`, or clamp the title to 2 lines with an ellipsis. Hide the category label on narrow cards (the color dot already shows the category), or show it only in a tooltip. Consider a horizontal scroll with a min column width of about 160px.

### 9. App header wraps into three rows on mobile
- **Where:** `/plan`, `/practice` and `/exercises` at 390px. Logo, nav and account button stack, and the header is about 190px tall.
- **Fix:** put the logo and the account button on one row, with the nav as a horizontal row or a bottom tab bar under them. Collapse the account button to the avatar only below `sm`.

### 10. Plan on mobile shows the library before the week
- **Where:** `/plan` at 390px. The user scrolls past the whole library before seeing the week, and today's day is off screen in the horizontal scroller.
- **Fix:** on small screens, order the week first (or put the library in a sheet or drawer). Use `scrollIntoView` on today's column when the page mounts.

### 11. Category picker in the exercise editor uses six full-width rows
- **Where:** `/exercises/:id`. Each category is a 948px-wide pill row. This takes about 300px of vertical space for one choice.
- **Fix:** reuse the chip layout from the exercises list (`category_chip variant: :radio` in a wrapping flex row).

### 12. Stepper unit wraps ("minu / tos")
- **Where:** editor, "Duração padrão" stepper.
- **Fix:** use the abbreviation "min" (as on the plan panel), or set `white-space: nowrap` on the unit.

### 13. Exercises list filters are not aligned
- **Where:** `/exercises`. The "Buscar pelo nome" input sits at the bottom of its column, but the category chips start at the top, so the labels are not on one line. The search input has no placeholder or search icon. There is a large gap before "1 de 1 exercício".
- **Fix:** align both columns to the top (`align-items: start`). Add a search icon and a placeholder ("Nome do exercício", as in the plan library). Reduce the gap.

### 14. Page shifts when the account menu opens
- **Where:** any app page. Opening the account menu moves the header and content about 8px to the left, because the scrollbar is toggled.
- **Fix:** `scrollbar-gutter: stable` on `html`, or do not lock the body scroll for a popover menu.

### 15. Landing features bento has an orphan card
- **Where:** `/` "Recursos" section at desktop width. "Vídeo no ponto certo" sits alone at 1/3 width on its own row, and the "Plano da semana" card has a large empty area.
- **Fix:** use a 3-column grid with the plan card spanning 2 rows, or put the 3 cards in one row.

### 16. Static pages have no vertical rhythm
- **Where:** `/terms`, `/privacy`. The heading, the notice box and the paragraph touch each other.
- **Fix:** add a stack gap (for example `var(--gr-space-6)`) and a max width for reading (about 65ch).

---

## P2 — Polish, copy and consistency

17. **Space before the comma in the hero title.** The landing renders "ritual , um bloco por vez." On mobile the comma starts a new line. Cause: HEEx whitespace between the `<span class="landing-gradient-word">` and the next text part in `hero_title/1` (`lib/guitar_ritual_web/components/landing_components.ex:24`). Fix: render the parts without whitespace between them, for example with `:for` on one line or `Phoenix.HTML.raw` joining.
18. **Space before the period on the sign-in page**, and a broken line. "Ao entrar, você concorda com os Termos de uso e a … Política de privacidade ." The link wraps with a large gap, because an inline link has the 44px `min-block-size`. The same problem shows in the practice "Ferramentas do bloco" text ("vincule-as **no plano**." has an extra line height). Fix: do not apply the target minimum height to inline text links, and remove the whitespace before the punctuation.
19. **The tool toggle state is unclear in the plan block panel.** "Metrônomo" looks the same when it is on and when it is off. Show it as a chip with a check icon and the accent fill when it is on, as with `aria-pressed`.
20. **Too many equal-weight actions in the plan block panel.** "Mover para cima", "Mover para baixo", "Dia anterior", "Dia seguinte", "Duplicar" and "Remover bloco" are one row of identical pills. Group them: icon buttons for move up/down and prev/next day, an overflow menu for Duplicate, and a danger style for Remove.
21. **Practice: the tools panel contradicts the video card.** "Ferramentas do bloco" says the block has no tools, but the "Vídeos" card under the timer shows a clip. Clarify the copy: the video comes from the exercise, and plan tools are metronome and similar.
22. **Practice: the block shows "Em andamento" before the timer starts.** Use "Próximo" or "Não iniciado" until the user presses Iniciar.
23. **Duration format "1h 10".** Use "1h 10min" or "1h10" in the plan header.
24. **Display-font numerals:** the "1" glyph in the display font (`10:00`, `10 min`, `1 bloco`) looks like a "7" or "↑" at small sizes on the practice header and in the steppers. Use the body font with `tabular-nums` for small counts, and keep the display font for the big timer only.
25. **Theme switch in the account menu** uses rectangular buttons, but the rest of the UI uses pills. Use the segmented-pill style.
26. **Landing facts strip:** "0 — Instalações" and "1 — Idioma" read as weak or negative stats. Replace them with stronger facts, or drop to 2 or 3 items.
27. **Landing FAQ** has no eyebrow (other sections have one), its container is narrower than the other sections, and its `+` icons are very small (about 8px). Align it with the other sections and make the icon about 16px.
28. **Sign-in header** logo is not on the same container edge as the landing header (72px against 125px at 1440px). The page has no link back to `/`.
29. **Terms copy** says "nenhum dado pessoal é coletado". This contradicts the sign-in page, which stores name, email and photo from Google. Update the text before launch.
30. **Exercise editor:** the "Instruções" label is shown twice ("Instruções" plus "Instruções e pontos de atenção"). The "Trecho 1" chip above the player repeats the clip card. The "Adicionar um trecho de vídeo" form labels are not aligned: the help text under "Link do vídeo" pushes that input down compared with Início, Fim and Nome. The player takes about 530px of height inside a form. Consider a smaller preview, or collapse it until a clip is selected.

---

## Acceptance

- [ ] P0 items fixed. No button label touches its border. No overlapping or wrapping time text.
- [ ] Plan, practice and exercises are usable at 390px with a header that is one or two rows high.
- [ ] Visual check of every view in the light and dark themes at 1440px and 390px.
- [ ] `mix precommit` passes.
```

## Prerequisites

None
