# Data Model: Visual foundations and app shell

**Feature**: `010-foundations-and-shell` | **Date**: 2026-12-08 | **Plan**: [plan.md](./plan.md)

This feature has **no persistent data**: no migration, no schema, no context function, no change
to what the server stores or exposes. The entities in the spec's *Key Entities* are presentation
entities. They are modelled here because the tests and the contracts depend on their exact
values and rules.

## 1. Design token

A named visual value from `docs/system-design/tokens.css` (dark set), consumed as a CSS custom
property `--gr-<group>-<name>` (research R-01).

| Field | Rule |
|---|---|
| name | `--gr-` + dotted token path with `.` → `-` (e.g. `color.bg.page` → `--gr-color-bg-page`). |
| group | color, font, space, radius, border-width, size, shadow, focus, motion, opacity. |
| value | The dark value in `tokens.css`; never redefined in `app.css`. |
| status | published or proposed (`focus.*`, `motion.*`, `opacity.disabled`); both are used as published (clarification). |

Validation:

- `assets/css/tokens.css` is byte-identical to `docs/system-design/tokens.css` (test).
- `assets/css/app.css` contains no color literal and, inside `@tokens-only` sections, no raw
  length/time value (test; R-11).
- The only derived value is the primary-button hover: accent mixed with 8 % white (04 § 3).
- The inline `<style>` of the offline page redeclares the subset of `--gr-*` properties it uses
  with values equal to `tokens.css` (test), because it renders without network.

## 2. Surface step

The ordered surfaces that hover and selection move along.

```text
transparent → bg.raised (#232532) → bg.selected (#2c2e3d) → bg.selected-on-raised (#3a3d50)
page  bg.page (#14151c)   card  bg.surface (#1c1d27)   raised  bg.raised (#232532)
```

| Rule | Source |
|---|---|
| Hover moves a control's background exactly one step to the right; pressed = hover; no displacement. | 04 § 3, FR-015 |
| Selected = `bg.selected` + `accent.default` border (chips, keys); segments and nav items: background step + `text.on-selected`. Every selected control also takes label weight 600 (non-color cue; unselected 500). | 02 § 2, FR-014 |
| The accent is never a selected-state background. | 02 § 2, FR-002 |
| Disabled = `opacity.disabled` (0.45), default cursor, no hover. | 04 § 3, FR-015 |

State transitions of an operable control:

```text
rest ──pointer enter──▶ hover ──pointer down──▶ pressed(=hover bg) ──up──▶ hover ──leave──▶ rest
rest ──keyboard focus──▶ focus-visible (ring 2 / offset 2, accent)        (pointer focus: no ring)
rest ◀──toggle──▶ selected        any ──disabled──▶ disabled (no hover, opacity 0.45)
```

Color changes in these transitions animate background, border and link-text color over
`motion.duration-fast` with `motion.easing-standard`; 0 s when reduced motion is requested.

## 3. Font family

| Token | Family | Weights served | Files (`priv/static/fonts/`) | Fallback (from `tokens.css`) | Used for |
|---|---|---|---|---|---|
| `font.family.display` | Space Grotesk | 500–700 (variable) | `space-grotesk/space-grotesk-latin-wght-normal.woff2`, `…-latin-ext-…` | `sans-serif` | headings, wordmark, musician's numbers (`.gr-numeral`, tabular figures) |
| `font.family.body` | Inter | 400–600 (variable) | `inter/inter-latin-wght-normal.woff2`, `…-latin-ext-…` | `system-ui, sans-serif` | all other text |
| `font.family.mono` | JetBrains Mono | 400–500 (variable) | `jetbrains-mono/jetbrains-mono-latin-wght-normal.woff2`, `…-latin-ext-…` | `ui-monospace, monospace` | tablature, note text, string names, note letters, keypad keys |
| (supplement) | Noto Music, declared under each family above for `U+266D, U+266F` only | 400 | `noto-music/noto-music-music-400-normal.woff2` | — | ♭ and ♯ in every family (R-04) |

Rules: same origin only; `font-display: swap`; each directory has `OFL.txt`;
`priv/static/fonts/SOURCES.md` lists package, version and SHA-256 per file. Coverage required:
U+0000–00FF and U+266D, U+266F in every family.

## 4. Brand lockup

| Field | Value |
|---|---|
| symbol | Reduced pick, view box `0 0 64 64`, outline path `M32 7c13 0 22 7 22 18 0 13-13 26-22 32-9-6-22-19-22-32C10 14 19 7 32 7z`, stroke 5, round caps/joins, dot r 6 at (32, 28). Rendered at 24 (1.33 × 18). |
| symbol colors | outline `color.text.primary`; dot `color.accent.default`. |
| symbol a11y | `aria-hidden="true"`, `focusable="false"`. |
| wordmark | catalog `app.name` = "Guitar Ritual" in pt-BR and en; display 700, 18, line height 1, `white-space: nowrap`. |
| gap | 9 (half of 18) — expressed as `calc(var(--gr-font-size-h3) / 2)`. |
| mode | `:link` (signed-in frame, every page, `href="/plan"`) or `:text` (public layout, error pages; not a link, not focusable). |

Tab icon: the same reduced drawing as a standalone SVG (`/images/icon.svg`) with a
light-scheme color switch, plus the raster `/favicon.ico` (16 + 32). See R-13.

## 5. Navigation destination

Existing `GuitarRitualWeb.Navigation` data, unchanged in shape:

| id | path | label id (pt-BR / en) | LiveViews that mark it current |
|---|---|---|---|
| `:plan` | `/plan` | `menu.plan` (Plano / Plan) | `PlanLive` |
| `:practice` | `/practice` | `menu.practice` (Praticar / Practice) | `PracticeLive` |
| `:exercises` | `/exercises` | `menu.exercises` (Exercícios / Exercises) | `ExercisesLive`, `ExerciseEditorLive` |

Rules: order is fixed; exactly one destination is current on each signed-in page
(`aria-current="page"`); the region name is `menu.label` (Principal / Main); Gallery and Progress
are not listed (FR-018).

## 6. Account menu state

| Field | Values | Exposed as |
|---|---|---|
| expanded | `false` (initial) / `true` | `aria-expanded` on `#account-menu-trigger`; `hidden` on `#account-menu-panel` |
| user display | name (`Accounts.display_name/1`), email, photo URL or nil | text; `<img alt="">` or person-icon placeholder |

Transitions:

```text
collapsed ──activate trigger──▶ expanded  (focus → first focusable in panel)
expanded  ──activate trigger──▶ collapsed (focus stays on trigger)
expanded  ──Escape──────────────▶ collapsed (focus → trigger)
expanded  ──click outside───────▶ collapsed (focus where the user clicked)
```

Data exposure is unchanged from feature 002: the email is rendered only inside this panel, for the
signed-in user themself.
