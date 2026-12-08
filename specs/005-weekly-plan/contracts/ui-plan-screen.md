# Contract: Plan screen UI

Element ids are the test contract (LiveViewTest, Vitest, Playwright). All strings are catalog keys
(server: Gettext `priv/gettext/pt_BR`; client: `assets/js/i18n/locales/pt-BR.json`); only pt-BR ships.
Every page starts with the internal frame (`<Layouts.frame>`), `current_destination: :plan`.

## 1. Empty state (no plan) — server-rendered

| Id | Element | Notes |
|---|---|---|
| `#plan-empty` | section | heading + explanation |
| `#create-plan` | button `phx-click="create_plan"` `phx-disable-with` | idempotent; on success the board appears with today selected |

## 2. Plan present — layout

```text
#plan-header       name ("Meu plano"), #practice-today link (/practice)
#plan-summary      (client) #week-total, #study-days
#plan-board        phx-hook="PlanBoard" phx-update="ignore"  ← client-rendered week + #block-panel
#plan-library      server-rendered library panel (beside ≥1024px, below otherwise)
#plan-status       role=status aria-live=polite (client writes)
#plan-alert        role=alert (client writes)
#plan-leave-dialog <dialog> Stay (#plan-leave-stay) / Leave anyway (#plan-leave-discard)
```

## 3. Week (client-rendered inside `#plan-board`)

| Id / selector | Element | States |
|---|---|---|
| `#day-{1..7}` | `<section aria-labelledby="day-{n}-heading">` | `data-rest="true"` when empty; rest label "Descanso" visible |
| `#day-{n}-select` | `<button aria-pressed>` | selected day; today has badge "Hoje" + `aria-current="date"` |
| `#day-{n}-total` | text | "Y min" / "X h Y min"; `data-over-limit="true"` with icon + "mais de 4 h" when > 240 |
| `#day-{n}-unsaved` | marker | icon + "Não salvo" when a change touching the day is unsaved |
| `#block-{id}` | `<li>` | category marker + name + duration; `#block-{id}-select` `<button aria-pressed>`; `#block-{id}-unsaved` marker |

## 4. Selected block panel `#block-panel` (client-rendered)

| Id | Control | Rules |
|---|---|---|
| `#block-heading` | text | category (color marker + name), day name, exercise name |
| `#block-rule` | text | explains values belong to this block only (FR-008) |
| `#block-duration` | number input step 5, label, `aria-describedby="#block-duration-error"` | {5…120} |
| `#block-start-bpm`, `#block-target-bpm` | number inputs | 40–240 |
| `#block-notes` | textarea, counter `#block-notes-count` | ≤ 2,000; save 1 s idle / blur |
| `#block-metronome` | `<button aria-pressed>` | toggle |
| `#block-move-up`, `#block-move-down`, `#block-move-prev-day`, `#block-move-next-day` | buttons | `aria-disabled="true"` + reason in accessible description when unavailable |
| `#block-duplicate`, `#block-remove` | buttons | duplicate refused with alert when day full; remove immediate, focus → `#day-{n}-select` |
| `#block-panel-empty` | text | shown when no block selected ("Selecione um bloco…") |

## 5. Library panel `#plan-library` (server-rendered)

| Id | Element | Notes |
|---|---|---|
| `#library-filter` | `<.form phx-change="library_filter">` | `#library-q` search (debounce 200), `#library-category` select ("Todas as categorias") |
| `#library-items` | `phx-update="stream"`, hook `PlanLibrary` | items `#library-exercise-{id}` = `<button>` with `data-*` defaults; label "Adicionar {exercise} a {day}" set by hook |
| `#library-empty` | text + link | no exercises: invitation to create |
| `#library-no-results` | text + `#library-clear-filters` | no match |
| `#library-new-exercise` | link → `/exercises/new?from=plan` | shortcut |

## 6. Messages (keys, pt-BR shipped)

`plan.default_name`, `plan.empty.*`, `plan.create`, `plan.practice_today`, `plan.day.{monday..sunday}`,
`plan.today`, `plan.rest_day`, `plan.minutes` (plural), `plan.hours` (plural), `plan.hours_minutes`,
`plan.week_total`, `plan.study_days` (plural), `plan.over_limit`, `plan.block.*` (labels, rule,
actions, unavailable reasons), `plan.unsaved`, `plan.status.unsaved`, `plan.status.resending`,
`plan.status.all_saved`, `plan.status.gone`, `plan.error.notes_too_long`, `plan.error.day_full`,
`plan.error.tool_unavailable`, `plan.library.*`, `plan.leave.*`, `plan.used_in_blocks` (plural,
editor dialog). Reused: `exercise.error.duration_invalid`, `exercise.error.tempo_range`,
`exercise.error.tempo_whole_number`, `exercise.category.*`.

## 7. Accessibility and layout

Keyboard: Tab order header → week (days, blocks) → block panel → library. Enter/Space activate.
Visible focus ring on all controls; 44 × 44 px minimum targets; contrast ≥ 4.5:1; no state by color
alone (selected = `aria-pressed` + outline + check icon; today = badge text; over-limit = icon + text;
unsaved = icon + text). Width 320–1920: single column below 1024 px. `prefers-reduced-motion: reduce`
disables transitions. axe-core must report zero violations in: empty state, populated week, block
selected, unavailable moves, unsaved state, over-limit day, leave dialog, library empty/no-match.
