# UI Contract: Design System Conformance Fixes (019)

This contract covers what users and tests can observe: routes, DOM ids, classes, ARIA, layout
measurements and the stylesheet. Every id that is not listed here as removed or renamed keeps
its current meaning. Decisions are referenced as R-xx from [research.md](../research.md).

## 1. Routes

| Route | Module | live_session | Change |
|---|---|---|---|
| `/plans` | `GuitarRitualWeb.PlansLive` `:index` | `:plan` (`require_authenticated`, `FrameHooks`) | **New.** Signed-out visitors are redirected to `/sign-in` with `return_to`, as on `/plan`. |
| `/plan`, `/plan/:id` | `PlanLive` | `:plan` | The sidebar and the action row are removed. A "Meus planos" link is added. |
| others | — | — | Unchanged. |

The `Navigation` destination `:plan` lists `[PlanLive, PlansLive]`, so the "Plano" item stays
current on `/plans`. `/plans` has page title `page_title.plans`.

## 2. Page container (all pages with `.gr-container`, plus the landing)

- `.gr-container`: `max-inline-size: calc(var(--gr-size-container) + 2 * var(--gr-space-12))`,
  `padding-inline: var(--gr-space-12)`, border-box (R-01).
- **At a 1440 × 900 viewport** (Playwright Chromium, hidden scrollbars):
  - `#brand-lockup` (or `#landing-top-bar` lockup) left edge = 40 ± 2.
  - The content-box width of `main#main` (landing: the `.landing-container` of `#landing-hero`)
    = 1360 ± 2.
- **At 320:** `document.documentElement.scrollWidth <= innerWidth`, and every interactive target
  is ≥ 44 px (`expectTargetsLargeEnough`).

## 3. Selected state (R-02)

These selectors share one rule:

| Selector | Required computed style |
|---|---|
| `.tool-toggle[aria-pressed="true"]`, `.segmented-option[aria-pressed="true"]`, `.outline-button[aria-pressed="true"]`, `.plan-block-select[aria-pressed="true"]`, `.practice-tool-tab[aria-selected="true"]`, `.clip-pick[aria-current="true"]` | `background-color` = `--gr-color-bg-selected`; `border-color` = `--gr-color-accent-default`; `color` = `--gr-color-text-on-selected` (dark and light) |

- **Accent fill:** a `background` of `--gr-color-accent-default` appears only on
  `.primary-button` (and its hover `color-mix`) and on the video overlay `.clip-media-button`,
  which is the accent play button of FR-019.
- **The state stays in ARIA:** `aria-pressed`, `aria-selected` or `aria-current`.
- **Removed rules:** `.block-toggle*`, `.metronome-signature-option:has(> input:checked)` in the
  practice block, `.metronome-mute[aria-checked="true"]` in the practice block, and every
  `.plan-list-*` rule.

## 4. `/plan` (PlanLive)

**Removed ids:**
- `#plan-list`, `#plan-list-heading`, `#plan-new`, `#plan-new-form`, `#plan-items`,
  `#plan-select-<id>`, `#plan-active-badge-<id>`, `#plan-activate-<id>`
- `#plan-no-active-notice` (it moves to `/plans` as `#plans-no-active-notice`)
- `.plan-header-bar` (with `#plan-active-state`, `#plan-make-active`, `#plan-rename`,
  `#plan-rename-form`, `#plan-duplicate`, `#plan-delete`)
- `#plan-delete-dialog` and its children

**Kept:**
- `#plan-heading`, `#plan-intro`, `#plan-origin`, `#plan-save-indicator`
- `#plan-summary`, `#week-total`, `#study-days`, `#practice-today`
- `#plan-action-status`, `#plan-board-<id>`, `#plan-leave-dialog`
- `#plan-empty`, `#create-plan`, `#plan-empty-gallery`

**Added:**
- `a#plan-my-plans` (`href="/plans"`, text `plan.my_plans`, ≥ 44 px), in the page header next to
  the title.

**Changed:**
- `#plan-summary` is `dl.plan-stats`. Each item is a `dt` (caption, `text.tertiary`) above a
  `dd` (display font, `font-size-title`, tabular numerals). It sits in the header aside, on the
  same row as `#practice-today` and to its left.
- `#practice-today` contains a leading `span.hero-play[aria-hidden="true"]`. Its accessible name
  is unchanged.
- `#library-categories` chips have no `.category-marker`. The group is `flex-wrap: wrap`, and
  the chips have intrinsic width.
- The library search label has `.field-label`.
- Empty day: `#day-N-total` text is `plan.week.free` ("Livre"). The day body keeps
  `p.plan-rest-label` ("Descanso").
- **Layout at ≥ 900 px:** library column `--gr-size-menu-width`, week column `minmax(0, 1fr)`.
- **At 1440:** `#plan-week-card.scrollWidth <= clientWidth`. All seven `#day-1…#day-7` bounding
  boxes are within `#plan-week-card`. No text is clipped (`expectLayoutSound`).

**Events removed from PlanLive:**
- `new_plan`, `save_new_plan`
- `rename_plan`, `save_rename`, `validate_plan_name`, `close_plan_form`
- `duplicate_plan`, `activate_plan`
- `ask_delete`, `cancel_delete`, `confirm_delete`

PlanLive keeps `create_plan` (empty state), `refresh_plans`, `library_*`, `clear_filters`,
`load` and `change`.

## 5. `/plans` (PlansLive) — new

```text
<Layouts.app …>
  a#plans-back.secondary-link            "← Voltar ao plano ativo" → /plan   (plans.back)
  page_header#plans-header
    h1#plans-heading                     "Meus planos" (plans.title)
    p#plans-intro                        plans.intro
    aside: button#plans-new.primary-button   [span.hero-plus aria-hidden] "Novo plano"
           phx-click="create_plan" phx-value-request_id, phx-disable-with plan.creating
  p#plans-action-status[role=status]
  p#plans-no-active-notice[role=status]  (only when plans exist and none is active)
  ul#plans-list[phx-update=stream]       (absent when there are no plans)
    li#plans-<id>.plans-row[data-active]
      div.plans-row-main
        h2#plans-name-<id>.plans-row-name[data-user-data]
        p#plans-summary-<id>.plans-row-summary
        ul.plans-row-tags[aria-label=plans.status.label]
          li#plans-active-tag-<id>.tag.tag-active    "Ativo" (active row only, no underline)
          li#plans-copied-tag-<id>.tag                "Copiado de {author}" (origin == :gallery)
      div.plans-row-actions
        a#plans-open-<id>.outline-button               "Abrir" → /plan/<id>   (aria-label: "Abrir: {name}")
        button#plans-activate-<id>.secondary-button    "Tornar ativo" (absent on active) phx-click="activate_plan"
        button#plans-duplicate-<id>.outline-button     "Duplicar"     phx-click="duplicate_plan"
        button#plans-rename-<id>.outline-button        "Renomear"     phx-click="rename_plan"
        button#plans-delete-<id>.delete-button.block-action-danger[data-two-press-delete]
               data-delete-event="delete_plan" data-plan-id data-request-id data-state=idle|armed
               span.delete-idle "Excluir" / span.delete-armed "Confirmar exclusão"
        p#plans-delete-hint-<id>[aria-live=polite]     (text only while armed)
      form#plans-rename-form-<id>                      (only while renaming; name_form/1; Escape cancels)
  section#plans-empty.card.empty-state   (only with 0 plans)
    h2 plans.empty.title, p plans.empty.text
    div.wells (row ≥ 640, stacked < 640)
      a#plans-empty-gallery.well → /gallery          plans.empty.ready.title/text
      button#plans-empty-scratch.well phx-click="create_plan"   plans.empty.scratch.title/text
```

**Row style (§23):**
- `bg.surface`, `radius.xl`, padding `space-8` / `space-9`.
- Border `border.subtle`. The active row uses `--gr-color-accent-default`.
- Content left-aligned. Name in display 600, `font-size-h3`. Summary in caption, tertiary.
- The row wraps at narrow widths with no horizontal overflow at 320.

**Server events (all with `request_id`; 010 semantics):**

| Event | Params | Result |
|---|---|---|
| `create_plan` | `request_id` | `push_navigate` to `/plan/<new id>`. Limit → flash `plan.error.limit`. Failure → `plan.error.action_failed`. |
| `activate_plan` | `plan_id`, `request_id` | Status `plan.status.activated`. Rows re-streamed. `:gone` → flash `plan.not_found`, rows reloaded. |
| `duplicate_plan` | `plan_id`, `request_id` | Status `plan.status.duplicated`. The copy row is inserted and its rename form opened with the name selected. Limit / `:gone` / failure as above. |
| `rename_plan` | `plan_id` | Opens `#plans-rename-form-<id>`. |
| `validate_plan_name` | `plan[name]` | Inline error `#plans-rename-form-<id>-error`. |
| `save_rename` | `plan[name]`, `request_id` | Status `plan.status.renamed`. Rows re-sorted. |
| `close_plan_form` | — | Closes the form. |
| `delete_plan` | `plan_id`, `request_id` | Status `plan.status.deleted`. The row is removed. Deleting the active plan sets `has_active? = false` and shows the notice. Deleting the last plan shows `#plans-empty`. |

**Accessibility:**
- Every action button has an accessible name that includes the plan name via `aria-label`
  (`plan.make_active_named`, and new `*_named` keys).
- When armed, the delete button's accessible name is `plans.delete.confirm_named`
  ("Confirmar exclusão: {name}"). For the active plan it adds `plan.delete.active_note`.

## 6. Practice (`/practice`)

- `h1#practice-heading` = `practice.heading` ("Sessão de hoje").
- `#practice-header` (TS), one row:

  ```text
  p#practice-meta.practice-meta:
    span#practice-day (weekday) · span#practice-block-count · span#practice-total · a#practice-edit-plan.inline-link → /plan
  div.practice-progress (inline-end, compact):
    #practice-progress-label, progress#practice-progress, #practice-progress-text
  ```

  `p.practice-day` (the old date line) is removed.
- **Transport buttons:**
  - `#practice-prev` / `#practice-next` contain `span.hero-backward` / `span.hero-forward`
    (`aria-hidden`). Their `aria-label`s are unchanged.
  - `#practice-start` contains `span.hero-play` and "Iniciar", with block size ≥ 56
    (`--gr-size-button-hero`). `#practice-pause` contains `span.hero-pause` and has the same
    size.
- **Speed:** `#practice-player-speeds.segmented[role=group]`, options
  `.segmented-option[aria-pressed]` with the selected style of § 3.
- **Clip chips:** `.clip-pick` contains only `.clip-pick-name` and `.clip-pick-interval`.
  `.clip-pick-duration` and `.clip-pick-selected` no longer exist.
- **Video overlay:**
  - `.clip-player-poster[aria-hidden]` covers the iframe while `data-status` is `idle` or
    `ready` (before the first play).
  - `#practice-player-play.clip-media-button` has an accent background, a circle shape, size
    `--gr-size-button-hero`, `span.hero-play`, and an accessible name from `clip_player.play`.
  - No element other than this button is visible inside the poster area. In particular, the
    embed's own play button is covered.
- **`.practice-button` is gone.** The rest-day buttons and `#practice-choose-day` use
  `.secondary-button`. `.metronome-step` and `.metronome-mute` use `.outline-button`.
  `.tempo-entry-delete` uses `.outline-button.button-compact`.

## 7. Exercises (`/exercises`) and editor

**List:**
- `p#exercises-intro` is the page header subtitle.
- `#new-exercise` has a leading `span.hero-plus[aria-hidden]`.
- `#exercise-filter-form` is one flex row:
  - The label `label[for=exercise-search]` is `.sr-only`.
  - The search wrapper has inline size `--exercise-search-measure` (420).
  - `#exercise-category-label` is removed. `#exercise-category-chips` keeps `role=group` with
    `aria-label` `exercises.category.label`.
  - The chips have no `.category-marker`.
- **At 1440:** the search field and every chip share one row (tops within ± 2 px).
- `li.exercise-row` has a 1 px `--gr-color-border-subtle` border, `bg.surface` and `radius.xl`.
- `.delete-button.block-action-danger` uses `text.danger` and `border.danger` with a transparent
  fill, a pill shape and 44 px, as in the 02-components danger button.

**Editor:**
- **Top of page:** `a#back-to-list` is above `#exercise-editor-header`. The header aside has
  `a#cancel-exercise.outline-button` and `button#save-exercise.primary-button[form=exercise-form]`.
  The bottom row keeps `#exercise-save-indicator` and `#delete-exercise` only.
- **Section cards:** `section#exercise-info.card` contains a `h2#exercise-info-heading`
  ("Informações"), name, category, steppers and instructions. `section#clips-section.card`
  follows.
- **Labels:** every field label / legend has `.field-label`.
- **Clip fields:** `#clip-fields` is a grid (link 1fr · start · end · name 1fr · add).
  `#clip_url_hint` spans the full width and does not wrap under the link field at 1440. It is a
  single column under 640.
- **Steppers:** `.stepper-group` is a 3-column grid filling the width, and 1 column under 640.
- **Preview card:**
  - `#exercise-summary` contains `#summary-block.plan-block-preview` (category dot and label,
    name, "N min · a→b bpm").
  - `table#summary-material` has `caption` = `editor.summary.material` and one `tr` per video
    clip (name, interval). Without clips it shows the existing empty text.

**Template view:**
- `.template-actions` and `#template-back.secondary-link` carry no Tailwind utility classes.
- The instructions use `.template-instructions`.

## 8. Gallery (`/gallery`)

- `h1#gallery-heading` = "Galeria". `p#gallery-intro` is the subtitle.
- `#gallery-empty` is a `section.empty-state` on `bg.surface`, with an icon, a `h2` and a `p`,
  plus `a#gallery-empty-back.outline-button` → `/plan`.

## 9. Landing (`/`)

**Section order:** `landing-hero landing-demo-section landing-facts features how plans faq
landing-closing`.

**Content:**
- `#landing-facts .landing-fact` count = 4. The fourth is install.
- `#landing-feature-cards > li` count = 3. At 1440, the height of `#landing-card-plan` ≤ its
  content's scroll height + 2.
- `ol#landing-steps > li` count = 3. The `::before` content is "01" / "02" / "03". Each step is a
  card (`bg.surface`).
- `section#plans` contains `.landing-eyebrow`, `h2#landing-plans-title`, a `p`, and
  `a#landing-plans-cta` → `/sign-in`.
- `details.landing-question` count = 5, and the new one is `#landing-q-beginners`. Each `summary`
  holds `span.hero-chevron-down.landing-question-icon[aria-hidden]`, rotated 180° when `[open]`.
  There is no `"+"` content.

**Nav and calls to action:**
- `#landing-nav` hrefs are `#features #how #plans #faq`.
- `#landing-start-free` is present, with the 017 reveal behaviour.
- `#landing-closing-cta` has `landing-cta-large` and a trailing `span.hero-arrow-right`.

## 10. Sign-in (`/sign-in`)

- `main#main` is not `.page-main-centered`.
- **At 1440:**
  - `#sign-in-layout` left = `#brand-lockup` left ± 2.
  - `#sign-in-layout` top − header bottom = 48 ± 2 (`--gr-space-13`).
- **Feature icons:** `#feature-practice` uses `.hero-clock`. `#feature-plan` and
  `#feature-progress` keep `hero-calendar-days` and `hero-chart-bar`.
- **Agreement links:** `#sign-in-agreement a` has a computed colour equal to
  `--gr-color-text-secondary`, with an underline.
- **Google button:** `#google-sign-in` has block size ≥ 52, background `rgb(242, 242, 242)`,
  text `rgb(31, 31, 31)`, and keeps the official G `img`.

## 11. Stylesheet contract (CI: `stylesheet_tokens_test.exs`)

- **New `@tokens-only` blocks:** `plan-block-editor`, `practice-legacy`, `clip-player`,
  `landing-layout`, `gallery` and `sign-in-provider`. They contain no `px`, `rem`, `em`, `ms` or
  `s` units outside `@media` preludes.
- **Colour literals:** none anywhere, except `white 8%` and the Google `#f2f2f2` / `#1f1f1f`
  inside `.google-button` rules.
- **Removed:** `practice-button` appears in neither `app.css` nor `assets/js/**`.
- **Selected states:** no `[aria-pressed` / `[aria-selected` / `[aria-current` / `:checked` rule
  sets `background` to `var(--gr-color-accent-default)`.
- **Transitions:** none in the new blocks uses a literal duration. They use
  `var(--gr-motion-duration-*)` and `var(--gr-motion-easing-*)`. The global reduced-motion rule
  still sets `transition-duration: 0s`.

## 12. Accessibility review checklist (PR)

- [x] Every new control has a catalog accessible name, and its target is ≥ 44 px.
- [x] Selected and pressed states are conveyed by ARIA, not by colour alone.
- [x] Contrast is ≥ 4.5:1 for `text.on-selected` on `bg.selected` and for `text.tertiary` labels
  on `bg.page` / `bg.surface`, in both themes.
- [x] Two-press delete: Escape and blur cancel, and the armed name and hint name the plan.
- [x] Icons are `aria-hidden`, and accessible names are unchanged.
- [x] Under reduced motion, the chevron rotation, the poster and the selected-state transitions
  have no motion.
