# Contract: Stylesheet — tokens, shared components and interaction states

**Feature**: `010-foundations-and-shell` | Data: [data-model.md](../data-model.md) § 1–2 |
Decisions: [research.md](../research.md) R-01, R-02, R-05, R-09, R-10, R-11, R-12

## 1. Files

| File | Role |
|---|---|
| `assets/css/tokens.css` | Verbatim copy of `docs/system-design/tokens.css`. Never edited by hand. |
| `assets/css/fonts.css` | `@font-face` rules (see [static-assets.md](./static-assets.md)). |
| `assets/css/app.css` | Imports in this order: `tailwindcss`, colocated CSS, `./tokens.css`, `./fonts.css`; then base, layout, shell, shared components, states, screen sections. Legacy `:root` palette removed. |

## 2. Token rules (enforced by `test/guitar_ritual_web/stylesheet_tokens_test.exs`)

1. No color literal anywhere in `app.css` / `fonts.css` (`#…`, `rgb[a](`, `hsl[a](`, named colors).
   Allowed keywords: `transparent`, `currentColor`, `inherit`, `initial`, `unset`; system colors
   inside `@media (forced-colors: active)`; the literal `white` only inside the primary-hover
   `color-mix(in srgb, var(--gr-color-accent-default), white 8%)`.
2. Inside every `/* @tokens-only begin <name> */ … /* @tokens-only end <name> */` section (all
   sections this slice adds or edits), no raw `px`, `rem`, `em`, `ms`, `s` value except: `0`,
   percentages, unitless line-heights from tokens, `calc()`/`min()`/`max()` whose operands are
   tokens, `100vw`/`100dvh`, and the media query `(max-width: 480px)`.
3. `assets/css/tokens.css` is byte-identical to `docs/system-design/tokens.css`.
4. Every legacy `var(--color-*)`, `--focus-*`, `--target-size`, `--container-width`, `--gutter` is
   gone (mapping in R-11).

## 3. Base

| Selector | Properties |
|---|---|
| `body` | `--gr-color-bg-page` background, `--gr-color-text-primary`, `--gr-font-family-body`, `--gr-font-size-body`, `--gr-font-line-height-body`, `min-block-size: 100dvh`. |
| `h1` | display, `--gr-font-size-h1`, weight bold, `--gr-font-line-height-heading`. |
| `h2` | display, `--gr-font-size-h2`, weight semibold. |
| `h3` | display, `--gr-font-size-h3`, weight semibold. |
| `a` | `--gr-color-text-link`; hover `--gr-color-text-link-hover`; color transition (§ 6). |
| `code, kbd, pre, samp`, tablature/note/keypad classes | `--gr-font-family-mono`. |
| `.gr-numeral` | display family, `font-variant-numeric: tabular-nums`; no size/weight change. |
| `p, li` and paragraph text | `max-inline-size: var(--gr-size-text-measure)` where they are prose (sign-in, terms, privacy). |

## 4. Layout classes

| Class | Rule |
|---|---|
| `.gr-container` | `max-inline-size: var(--gr-size-container)`, centered, `padding-inline: var(--gr-space-12)`; `≤ 480px` → `var(--gr-space-8)`. |
| `.top-bar` / `.top-bar-inner` | See [ui-shell.md](./ui-shell.md) § 2. |
| `.page-main` | column flex, gap `--gr-space-11`, block padding `--gr-space-12`. |
| `.page-header` | flex wrap, `align-items: baseline`, `justify-content: space-between`, gap `--gr-space-6` `--gr-space-10`; `.page-header-main` max `--gr-size-text-measure`, inner gap `--gr-space-3`. |
| column containers on the five screens | children get `min-inline-size: 0`; columns gap `--gr-space-10`; stacking stays source-ordered. |

No `overflow-x: hidden` on `html` or `body`.

## 5. Shared components (02 §§ 1–3, 6)

All text buttons: `border-radius: var(--gr-radius-pill)`, `min-block-size: var(--gr-size-target-min)`,
`font-size: var(--gr-font-size-body-small)`, `border: var(--gr-border-width-default) solid …`.

| Variant | Classes | Rest | Hover |
|---|---|---|---|
| Primary | `.primary-button`, `.practice-primary`, page-action `.action-link` | bg `accent-default`, no border (transparent), text `text-on-accent`, 600, padding 10 × 22 = `var(--gr-space-5)` × `calc(var(--gr-space-10) - var(--gr-space-1))` | accent + 8 % white |
| Secondary | `.secondary-button`, `.practice-button`, `.library-add` | bg `bg-raised`, border `border-control`, text `text-primary`, 500 | bg `bg-selected` |
| Outline | `.outline-button` (new), `.block-action` | transparent, border `border-control`, text `text-primary`, 500 | bg `bg-raised` |
| Danger (confirmation) | `.block-action-danger`, confirm-dialog confirm | transparent, border `border-danger`, text `text-danger` | bg `bg-raised` |
| Light (provider) | `.google-button` | bg `bg-inverse`, text `text-on-accent`, 600, text 16, height 52 = `calc(var(--gr-size-control-large) + var(--gr-space-2))` (02 § 1.1) | bg unchanged, border ring only on focus |
| Text field | form inputs, `textarea`, `select`, `.block-input`, `.clip-loop-input` | bg `bg-page` inside cards / `bg-surface` on page, border `border-control`, `radius-md`, padding `space-5` × `space-7`, min height 44, text 15 `text-primary`; label 13 `text-tertiary`, gap `space-4`; error border `border-danger`, message `text-danger` 14 | — (focus ring only) |
| Toggle chip | `.category-option`, `.block-toggle`, `.clip-loop-switch` | pill, transparent bg, border `border-control`, text 14 / 500 | bg `bg-raised`; selected per § 6 |
| Key / square chip | key and square-chip classes in the practice/clip views | bg `bg-raised`, border `border-control`, `radius-md`, mono | bg `bg-selected` |
| Nav item | `.nav-item` | [ui-shell.md](./ui-shell.md) § 2.2 | bg `bg-raised` |

Screen-specific classes (plan week/day/block, practice timer/blocks, metronome, clip player,
tempo log, exercise list rows, library items) change **color properties only** (R-11).

## 6. Interaction states (04 § 3)

| State | Selector pattern | Rule |
|---|---|---|
| Focus (keyboard) | `:focus-visible` | `outline: var(--gr-focus-ring-width) solid var(--gr-focus-ring-color); outline-offset: var(--gr-focus-ring-offset)` |
| Focus (pointer) | `:focus:not(:focus-visible)` | `outline: none` |
| Hover | `<control>:hover:not(:disabled, [aria-disabled="true"])` | one surface step (§ 5 table) |
| Pressed | `<control>:active` | hover background, no `transform` |
| Selected (chips, keys) | `[aria-pressed="true"]`, `[aria-checked="true"]`, `:has(> input:checked)`, `[aria-selected="true"]` on chip/key classes | bg `bg-selected`, border `accent-default`, `font-weight: 600`; text color unchanged |
| Selected (segments, nav) | `[aria-current="page"]`, `[aria-selected="true"]` on segment items | bg step (`bg-nav-active` / `bg-selected`), text `text-on-selected`, `font-weight: 600` |
| Disabled | `:disabled, [aria-disabled="true"]` | `opacity: var(--gr-opacity-disabled); cursor: default`; hover rules excluded |
| Transition | all control classes + `a` | `transition-property: background-color, border-color, color; transition-duration: var(--gr-motion-duration-fast); transition-timing-function: var(--gr-motion-easing-standard)` |
| Reduced motion | `@media (prefers-reduced-motion: reduce)` | same selectors: `transition-duration: 0s` |

Accent usage limits (FR-002): `--gr-color-accent-default` may appear only as primary-button
background, selected border, progress fill, focus ring, and the pick-symbol dot. The Playwright
`theme.spec.ts` samples computed styles on the five screens to assert no other element uses it as
`background-color` or `border-color`.

## 7. Contrast

Text pairs come from tokens whose ratios are published (01 § 1, 04 § 4.1, lowest 6.2). Control
borders use `--gr-color-border-control` (≥ 3:1 on page, surface, raised, selected). Axe
`color-contrast` (WCAG 2 AA) must report zero violations on the five screens at 1440 and 320.
