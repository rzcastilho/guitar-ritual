# UI Contract: UI/UX Audit Fixes (018)

This is the interface the tests bind to: DOM ids, classes, ARIA, and measurable layout rules. Ids
that exist today and are listed as **kept** MUST NOT be renamed, because existing ExUnit, Vitest
and Playwright suites use them. "New" marks additions. Rationale is in
[../research.md](../research.md) (R-xx).

## 1. Shared buttons (FR-001, FR-002; R-01, R-02)

| Selector | Contract |
|---|---|
| `.primary-button, .practice-primary, .action-link, .secondary-button, .practice-button, .outline-button, .block-action, .block-action-danger, .google-button` | `white-space: nowrap`; inline padding ≥ `--gr-space-8` (compact `.button-compact`: `--gr-space-6`); `min-block-size` 44 px |
| `.chip` / `.chip-compact` | label inset ≥ 12 px; `scrollWidth ≤ clientWidth`; border box ≥ 44 px tall (compact pill drawn at 36 px on an inner `::before`) |
| `.block-action-danger` | danger border and text tokens; used by `#block-remove`, `.delete-button` (list rows, `#delete-exercise`, armed state included) |

**Measurable rule (Playwright, `e2e/support/inset.ts`):**

- **Scope:** every visible element matching `button, a.primary-button, a.secondary-button,
  a.outline-button, a.action-link, a.practice-button`.
- **Label:** the element's visible text, from its text nodes, excluding `.sr-only` descendants.
- **Exemption:** elements whose visible label is empty (icon-only buttons).
- **Assertion:** `min(textRect.left) − box.left ≥ 12` and `box.right − max(textRect.right) ≥ 12`,
  and every text rect shares the same `top`, so the label sits on one line.
- **Runs at:** 1440×900 and 390×844, dark and light.

## 2. App header (FR-009, FR-014; R-07, R-14)

- Kept: `header#top-bar`, `.top-bar-inner`, `#brand-lockup`, `nav#main-nav`, `#account-menu`,
  `#account-menu-trigger` (accessible name "Menu da conta de {name}").
- At `< 640px`:
  - Row 1 holds `#brand-lockup` (start) and `#account-menu-trigger` (end).
  - `.account-menu-name` and `.account-menu-chevron` are not rendered visibly.
  - Row 2 holds `#main-nav` as one horizontal row, which scrolls horizontally on overflow.
  - `#top-bar` height ≤ 120 px at 390 px.
- `html` has `scrollbar-gutter: stable`. Toggling `#account-menu-panel` moves no element of
  `main` horizontally (Δx = 0).

## 3. Avatar (FR-007; R-05)

| Element | Contract |
|---|---|
| `span#{id}-frame.avatar-frame` (new) | `phx-hook="AvatarFallback"`, `phx-update="ignore"` |
| `img#{id}.avatar` (kept ids `account-menu-avatar`, `account-photo`) | present iff `photo_url`; `alt=""`, `referrerpolicy="no-referrer"`; gets `hidden` on load failure |
| `span#{id}-initials.avatar.avatar-initials` (new) | `aria-hidden="true"`; `data-initials` = `initials(name)`, drawn by CSS `::before` (no text node, so the trigger's visible text still matches its accessible name); `hidden` while a photo is present and not failed |
| `#{placeholder_id}.avatar-placeholder` (kept) | only when `photo_url` is nil **and** the name is blank |

- No `hr`, `[role=separator]` or border element is rendered next to the avatar.
- The initials are plain text.

## 4. Empty live regions (FR-008; R-06)

`#exercise-alert[role=alert]`, `#exercise-status[role=status]`, `#plan-alert[role=alert]` and
`#clip-status[role=status]` stay in the DOM at all times. While they have no element child,
their computed `block-size`, `padding`, `border-width` and `background` are 0 / none.

## 5. Clip player (FR-004, FR-005, FR-006; R-04), prefix `p` ∈ {`practice-player`, `clip-preview-player`}

| Element | Contract |
|---|---|
| `#{p}-restart` (kept) | `outline-button button-compact` |
| `#{p}-loop` (kept) | `outline-button button-compact`, `aria-pressed` |
| `#{p}-speeds` (kept) | `role="group"`, class `segmented`; children `#{p}-speed-{0.5,0.75,1}` (kept ids) with class `segmented-option`, `aria-pressed`, `aria-disabled` as today |
| `#{p}-open` (kept) | class `external-link`; `target="_blank"`, `rel="noopener noreferrer"`; contains `span.hero-arrow-top-right-on-square[aria-hidden]` and the sr-only "(abre em uma nova aba)" |
| `#{p}-play.clip-media-button` (kept) | label contrast ≥ 4.5:1 against its own background in both themes |
| `#{p}-loading` (kept) | class `clip-player-loading` (new); its box does not intersect `#{p}-title` |
| `#{p}-elapsed`, `#{p}-length` (kept) | one line, `tabular-nums`, body font, `min-inline-size: 5ch`; format `m:ss` |
| `#clip-preview .clip-player` | inline size ≤ 480 px; video 16:9 |

No `border-radius: 4px` rule remains on any `.clip-player` descendant.

## 6. Plan (FR-010, FR-011, FR-018, FR-019, FR-021; R-08 – R-11, R-13)

- **DOM order:** `.plan-layout > #plan-main` comes before `.plan-layout > #plan-library`.
- **Layout:**
  - `< 900px`: week above library.
  - `≥ 900px`: library in the start column, week in the main column.
- **Today scroll:** on mount, today's `section.plan-day` is within the
  `#plan-week-card` scrollport, and `window.scrollY` is unchanged.
- **Block card:**
  - `.plan-block-name` has no `overflow-wrap: anywhere`, no `hyphens: auto`, and is clamped to
    2 lines with an ellipsis.
  - The `.plan-block-category` label is one line with an ellipsis.
  - The button has no `aria-label`; its accessible name contains the category, the name and the
    meta.
- **`#block-metronome.chip.tool-toggle`:**
  - It contains `span.tool-toggle-check.hero-check[aria-hidden]`.
  - The check is visible iff `aria-pressed="true"`.
  - Pressed state = accent fill.
- **`#block-actions[role=group]`** children, in order:

  | # | id | Contract |
  |---|---|---|
  | 1 | `#block-move-up` | `icon-button`, `aria-label`=`title`="Mover para cima", `hero-arrow-up` |
  | 2 | `#block-move-down` | `hero-arrow-down` |
  | 3 | `#block-move-prev-day` | `hero-chevron-left` |
  | 4 | `#block-move-next-day` | `hero-chevron-right` |
  | 5 | `#block-more` (new) | `aria-expanded`, `aria-controls="block-more-menu"`, text "Mais ações" |
  | 6 | `#block-more-menu` (new, `hidden` when closed) | contains `#block-duplicate` (kept) |
  | 7 | `#block-remove` (kept) | `block-action-danger` |

  - Every icon button is ≥ 44×44 and keeps `aria-describedby="{id}-reason"` and
    `aria-disabled`.
  - Disclosure behavior is in [../data-model.md](../data-model.md) § 5.
- **Durations:** `#week-total` and the day totals follow [../data-model.md](../data-model.md)
  § 4.
- **Library chips:** `#library-category-*` have `scrollWidth ≤ clientWidth`.

## 7. Practice (FR-020, FR-021; R-12, R-13)

- **Block meta:** `.practice-block-meta` of the focused, unstarted block reads
  "{category} · {n} min · Próximo". `data-status` stays `in_progress`.
- **No-tools copy:**
  - When the block has no tools and has clips: `#practice-tools-none` uses
    `practice.tools.none_with_video`.
  - Otherwise: `practice.tools.none`.
  - In both cases `#practice-tools-plan-link[href="/plan"]` (kept) has class `inline-link`.
- **Fonts:**
  - `#practice-timer` keeps the display font.
  - `.gr-numeral` elements (header, meta, steppers, counts, clip times) use the body font with
    `tabular-nums`.

## 8. Exercises list and editor (FR-002, FR-003, FR-012, FR-013, FR-025; R-03, R-19)

- **List rows:**
  - `#edit-{id}` is `outline-button button-compact`.
  - `#delete-{id}` is `delete-button block-action-danger button-compact`.
  - Both are ≥ 44 px tall and their width > 44 px (pill).
- **Filters:**
  - `div#exercise-toolbar` (new) wraps `form#exercise-filter-form` and `#exercises-count`.
  - Filter columns are top-aligned (the search label top equals the category label top within
    1 px).
  - `div.search-field` (new) wraps the `hero-magnifying-glass` icon and `#exercise-search`.
  - `#exercise-search[placeholder]` comes from `exercises.search.placeholder`.
- **Editor:**
  - `#delete-exercise` is the last child of the first `.form-actions` and is pushed to
    inline-end, ≥ 24 px from `#save-exercise`.
  - **Category picker:** `#exercise-category .category-option` chips use their intrinsic width
    and wrap; each chip is narrower than 50 % of the fieldset.
  - **Steppers:** `#stepper-duration .stepper-unit` reads "min" and does not wrap.
  - **Instructions:** exactly one `label[for=…instructions]` and no
    `#exercise_instructions_hint`.
  - **Clip preview selector:** `#clip-preview-selector` is rendered only with ≥ 2 clips.
  - **Clip fields:** in `#clip-fields`, each `.field` renders label, input, then hint. The tops
    of the four inputs are equal within 1 px at ≥ 900 px wide.

## 9. Landing, sign-in, legal (FR-015 – FR-017, FR-023, FR-024; R-15 – R-18)

- **Hero:** `#landing-hero-title` text has no whitespace before `,` (and the same for `.` in
  `#sign-in-agreement`).
- **Facts:** `#landing-facts .landing-fact` count = 3, values `["R$ 0", "3", "7"]` (pt-BR).
- **Feature cards:** at ≥ 900 px `#landing-feature-cards` is a 3-column grid.
  `#landing-card-plan` spans 2 columns × 2 rows, and the other two cards fill column 3.
- **FAQ:**
  - `#faq` contains `p.landing-eyebrow` before `#landing-faq-title`.
  - Its container has the same inline size as `#features .landing-container`.
  - `summary::after` is ≈ 16 px.
- **Sign-in header:**
  - `a#brand-lockup[href="/"]` carries `aria-label` from `brand.home_link`.
  - At 1440 px, its left edge is within 1 px of the landing `#brand-lockup` left edge.
  - The terms, privacy, offline and popup pages keep `span#brand-lockup`.
- **Inline links** (`#terms-link`, `#privacy-link`, `#practice-tools-plan-link`): class
  `inline-link`. Each sits on the same line box height as the surrounding text and has a hit
  area ≥ 44 px tall.
- **`/terms`, `/privacy`:**
  - `article.prose-page` children are stacked with a gap ≥ 12 px.
  - `p` has `max-inline-size: 65ch`.
  - The body text matches [catalog-keys.md](./catalog-keys.md).

## 10. Accessibility checklist (constitution V, PR review)

- All new controls (`#block-more`, icon move buttons, segmented options, search field) have an
  accessible name from the catalog and a visible focus ring, and are ≥ 44×44.
- Toggle state is exposed with `aria-pressed` or `aria-expanded`. The pressed and selected
  states have a non-colour cue: a check icon, a filled segment, or bold weight.
- Reduced motion: the today scroll is instant, and no new animation is added.
- The existing axe specs (`a11y`, `plan-a11y`, `practice-a11y`, `exercises-a11y`,
  `landing-a11y`, `clips-a11y`, `practice-clips-a11y`) pass in both themes.
