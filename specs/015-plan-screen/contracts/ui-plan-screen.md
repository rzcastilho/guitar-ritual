# Contract — Plan screen UI (`/plan`)

Replaces the layout parts of `specs/005-weekly-plan/contracts/ui-plan-screen.md`; its behavior
rules (limits, autosave, leave guard, gone notice, deletion impact) still apply. Ids marked
**kept** exist today and MUST NOT be renamed (005/009/012 tests anchor on them). Text in quotes is
the en value; pt-BR is shown on screen this wave ([catalog-keys.md](./catalog-keys.md)).

## 1. Page structure (with a plan)

```text
Layouts.frame
├── div#plan-header.page-header                                  (kept)
│   ├── div.page-header-main
│   │   ├── h1#plan-heading                plan name, escaped      (kept)
│   │   └── p#plan-intro                   plan.intro, text.secondary
│   └── div.page-header-aside  (flex-wrap, baseline)
│       ├── div#plan-save-indicator[role=status][phx-update=ignore]   (kept, 012)
│       ├── dl#plan-summary.inline-stats                              (kept id)
│       │   ├── div.inline-stat > dt "Week total"   + dd#week-total[phx-update=ignore]  "4h 05"
│       │   └── div.inline-stat > dt "Practice days" + dd#study-days[phx-update=ignore] "5 of 7"
│       └── a#practice-today.primary-button  navigate=/practice              (kept id)
├── div.plan-layout  (flex-wrap, gap 24, no breakpoint)
│   ├── section#plan-library.card          flex 1 1 260, min-width 0  (kept id; § 4)
│   └── div#plan-main                      flex 999 1 560, min-width 0
│       └── div#plan-board[phx-hook=PlanBoard][phx-update=ignore]     (kept)
│           ├── section#plan-week-card.card[role=region][tabindex=0][aria-labelledby=plan-week-heading]  (§ 2)
│           └── section#block-panel.card.block-editor                 (kept id; § 3)
├── div#plan-alert[role=alert][phx-update=ignore]                     (kept)
└── dialog#plan-leave-dialog …                                        (kept, restyled only)
```

Without a plan: `#plan-header` with `h1` "Plano de estudos" (`page_title.plan`) and
`section#plan-empty.card` with `h2#plan-empty-heading`, body and `button#create-plan.primary-button`
(**kept**). No "My plans" link anywhere (FR-020).

## 2. Week (`#plan-week-card`)

- `h2#plan-week-heading.sr-only` "Week" (`plan.week.label`).
- `div#plan-week.plan-week`: grid, 7 × `minmax(0,1fr)`, gap 10, `min-width: 920px`; the card has
  `overflow-x: auto`, padding 20.
- Day N (1 = Monday … 7 = Sunday):

```text
section#day-N.plan-day[aria-labelledby=day-N-heading][data-selected][data-rest?][data-pending?]
├── h3#day-N-heading
│   └── button#day-N-select.plan-day-select[data-day=N][aria-pressed=(N==selectedDay)][aria-current=date if today]
│       ├── span.plan-day-name                 "Wednesday"   (display 600, 16)
│       └── span#day-N-total.plan-day-total    "40 min · today" | "40 min"   (13, text.tertiary)
│           ├── [over 240] span.plan-icon-warning[aria-hidden] + span "over 4 h"   (data-over-limit=true)
│           └── [pending]  span.pending-meta " · not saved yet"
├── [no blocks] p.plan-rest-label "Rest"       (13, text.tertiary)
└── [blocks]   ol.plan-blocks > li#block-{id}.plan-block[data-pending?] > button (§ 2.1)
```

Day column: padding 8, `radius.lg`, 1-pt border `border.subtle`; selected: `accent.default` border
+ `bg.day-selected`. Day header button: min-height 52, no frame, full column width.

### 2.1 Block button

```text
button#block-{id}-select.plan-block-select[data-block={id}][data-origin][aria-pressed=(id==selectedBlockId)]
├── span.plan-block-category > span.category-marker[aria-hidden] (8) + span "Scales"   (12, text.secondary)
├── span.plan-block-name   full exercise name, clamped to 2 lines with ellipsis (14/500/1.3)
└── span.plan-block-meta   "15 min · 96→120 bpm" [+ span.pending-meta " · not saved yet"]   (12, text.tertiary)
```

`bg.raised`, `radius.md`, padding 10, min-height 64, 2-pt border always present (transparent /
`accent.default` when pressed; dashed when pending). No `aria-label`: the accessible name is the
full text content. User text written with `textContent` only.

## 3. Selected block editor (`#block-panel`)

No block selected: only `p#block-panel-empty` "Select a block in the week to adjust its
duration, tempo and tools." (`aria-labelledby` removed).

Block selected (`aria-labelledby="block-heading"`), in DOM order:

```text
div.block-editor-header  (flex-wrap)
├── div
│   ├── p#block-context      "Scales · Friday"                 (13, text.tertiary)
│   └── h2#block-heading     full exercise name                (h2-large 22)
└── div#block-actions[role=group][aria-label="Block actions"]  (flex-wrap)
    ├── button#block-move-up.secondary-button.button-compact       "Move up"        [aria-describedby=block-move-up-reason]
    ├── button#block-move-down.secondary-button.button-compact     "Move down"
    ├── button#block-move-prev-day.secondary-button.button-compact "Previous day"
    ├── button#block-move-next-day.secondary-button.button-compact "Next day"
    ├── button#block-duplicate.secondary-button.button-compact     "Duplicate"
    └── button#block-remove.outline-button.button-compact          "Remove block"   (last)
p#block-rule                                  plan.block.rule (design defaultsNote)  (14, text.tertiary)
div.block-steppers  (flex-wrap, gap 16; each stepper flex 1 1 200, max 240)
├── div#block-duration-stepper.stepper.well    label "Duration"       input#block-duration    5–120 step 5, unit "min"
├── div#block-start-bpm-stepper.stepper.well   label "Starting tempo" input#block-start-bpm   40–240 step 1, unit "bpm"
└── div#block-target-bpm-stepper.stepper.well  label "Target tempo"   input#block-target-bpm  40–240 step 1, unit "bpm"
div.block-editor-columns  (flex-wrap, two columns)
├── div#block-tools[role=group][aria-labelledby=block-tools-label]
│   ├── p#block-tools-label  "Tools while practicing"
│   └── button#block-metronome.chip[aria-pressed]  "Metronome"            (kept id)
└── div.block-field
    ├── label[for=block-notes] "Notes for this block"
    ├── textarea#block-notes[rows=3][placeholder][data-field=notes]  resize: vertical   (kept id)
    ├── p#block-notes-count                                          (kept)
    └── p#block-notes-error[role=alert][hidden]                      (kept)
```

Each stepper (shared markup with 014 `stepper/1`):
`button#{wrapper}-decrease.icon-button-circular[data-stepper-step=-1][aria-controls={input}][aria-label="Decrease {label}"]`,
`span.stepper-value > input.stepper-input[type=number][inputmode=numeric][min][max][step][data-field][aria-describedby={input}-error] + span.stepper-unit`,
`button#{wrapper}-increase…[aria-label="Increase {label}"]`, `p#{input}-error.field-error[role=alert][hidden]`.
At a limit the corresponding button has the `disabled` attribute.

Move/duplicate availability (005 FR-010): unavailable → `aria-disabled="true"`, reason text in
`span#{id}-reason.sr-only` (kept), disabled look; activating it re-announces the reason in
`#plan-alert` and changes nothing.

## 4. Library (`#plan-library`, server-rendered)

```text
section#plan-library.card.plan-library[aria-labelledby=plan-library-heading]
├── h2#plan-library-heading        "Library"
├── p#library-add-to[phx-update=ignore]   "Tap to add to <strong>Friday</strong>"   (hook-filled)
├── a#library-new-exercise.outline-button  "Create new exercise" → /exercises/new?from=plan   (kept id)
├── [total_count > 0]
│   ├── form#library-filter[role=search] phx-change/phx-submit=library_filter          (kept id)
│   │   └── label[for=library-q] "Search exercises" + input#library-q[type=search][name=q][placeholder="Exercise name"][phx-debounce=200]   (kept id)
│   └── div#library-categories[role=group][aria-label="Filter by category"]
│       ├── button#library-category-all.chip.chip-compact[aria-pressed][phx-click=library_category][phx-value-category=""]  "All"
│       └── button#library-category-{cat}.chip.chip-compact[aria-pressed][phx-click=library_category][phx-value-category={cat}]  dot + name
├── ul#library-items[phx-update=stream][phx-hook=PlanLibrary]                          (kept)
│   └── li#library-{dom_id} > button#library-exercise-{id}.library-add[data-exercise-id][data-name][data-category][data-origin][data-duration][data-start-bpm][data-target-bpm][aria-label="Add {exercise} to {day}"]
│       ├── span.category-marker[aria-hidden] (10)
│       ├── span.library-item-text > span.library-item-name (500, escaped) + span.library-item-meta "Scales · 15 min" (13, text.tertiary)
│       └── span.hero-plus[aria-hidden]
├── [total_count == 0]                    p#library-empty                                  (kept)
├── [total_count > 0, shown_count == 0]   div#library-no-results > p "No exercises match this filter." + button#library-clear-filters.outline-button "Clear filters"   (kept ids)
└── [own_count == 0, total_count > 0]     invitation#library-invitation                    (kept)
```

Item: `bg.page`, `border.subtle`, `radius.md`, padding 8 × 12, min-height 56; no origin badge,
no tempo line. Chips: 36 visual height, 44 hit area (`::before` inset −4). "All" is pressed when
`category` is nil; exactly one chip is pressed.

## 5. States

| State | What shows |
|---|---|
| Loading > 300 ms (first draw) | Two `cardSkeleton()`s inside `#plan-board`, `aria-busy`, label `state.loading.plan` (012) |
| Load failed | `loadFailed("plan")` block with "Try again" inside `#plan-board` (012) |
| Saving / Saved (3 s) / Not saved + `#plan-save-retry` | `#plan-save-indicator` (012); not-saved announced assertively, others politely |
| Offline | 012 banner `offline.text.plan`; changed blocks/days `data-pending` (dashed border, " · not saved yet") |
| Day full | `#plan-alert` "This day already has 30 blocks." |
| Gone elsewhere | `#plan-alert` `plan.status.gone` |

## 6. Accessibility and layout checklist (PR review, Principle V)

- [ ] Every control has an accessible name; −/+ named "Decrease/Increase {label}"; library items
      "Add {exercise} to {day}"; block buttons expose the full unclamped name.
- [ ] Selected day header and selected block expose `aria-pressed="true"`; today exposes
      `aria-current="date"` and the visible word; neither relies on colour.
- [ ] Unavailable moves are `aria-disabled` with a reason; steppers at limits are `disabled`.
- [ ] All targets ≥ 44 × 44 (compact chips via hit area; stepper buttons 44 circles; block and
      day buttons ≥ 52/64 high).
- [ ] Visible focus on every control, including the week scroll region.
- [ ] 4.5:1 text contrast in dark and light themes (axe, both themes).
- [ ] No page-level horizontal scroll at 320–1920; the week card scrolls below 920.
- [ ] Selecting a block or day shifts nothing (border reserved).
- [ ] Reduced motion removes transitions.
- [ ] Every string from the catalogs; pt-BR and en key-identical; user text escaped.
- [ ] No data exposure change: only the signed-in user's plan and visible templates are read.
