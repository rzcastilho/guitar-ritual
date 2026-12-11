# Contract: Progress screen week navigation (`/progress`, `/progress?week=YYYY-MM-DD`)

Extends [027 ui-progress-screen](../../027-progress-screen/contracts/ui-progress-screen.md).
`FretmonkWeb.ProgressLive` in `live_session :frame`; `Layouts.frame` wrapper, `--fm-*` tokens only.

## 1. Address

| Address | Shows |
|---|---|
| `/progress` | current week |
| `/progress?week=<Monday>` | that past week |
| `/progress?week=<non-Monday in range>` | week containing it; address replaced by its Monday |
| `/progress?week=<future>` / `<current Monday>` | current week; address replaced by `/progress` |
| `/progress?week=<before earliest>` | earliest week; address replaced by its Monday |
| `/progress?week=<unparseable>` | current week; address replaced by `/progress` |
| any, user with no data ever | sample week, no bar, address left unchanged |

Rewrites use `push_patch(replace: true)` (no history entry, no message). Each previous/next press
adds one history entry (`push_patch`). Browser back/forward and reload restore the week.

## 2. Events (client → server)

| Event | Payload | Effect |
|---|---|---|
| `previous_week` | none | If `requested_monday > earliest_monday`: step −7 days, `push_patch` to its path. Else no-op. |
| `next_week` | none | If `requested_monday < base Monday`: step +7 days, `push_patch` (current week → `/progress`). Else no-op. |

Events are handled in arrival order, each one step from the last requested week. Label, totals,
chart and empty message are assigned in the same `handle_params/3` call and reach the client in one
diff.

## 3. DOM (new and changed ids)

Order inside the page, after the header: load-failed alert (if any) → week bar → empty message
(if any) → stats → sections.

| Id | Element | Present when |
|---|---|---|
| `progress-week-nav` | `<nav aria-label={progress.week.nav}>` week bar | real mode, week known (incl. load failed) |
| `progress-week-previous` | `<button type="button" class="icon-button-circular-outline">` with `<.icon name="hero-chevron-left">`, `aria-label` "Previous week", `aria-disabled="true"` at earliest week | with bar |
| `progress-week-label` | `<p aria-live="polite" aria-atomic="true">`; visible span `aria-hidden="true"` + `.progress-sr-only` span with the accessible sentence | with bar |
| `progress-week-next` | as previous, chevron right, "Next week", `aria-disabled="true"` on current week | with bar |
| `progress-week-empty` | `<p>` plain text, secondary text color, no icon/link | real mode, loaded, `summary.empty?` |
| `progress-stat-minutes` | label "Minutes this week" (current) / "Minutes" (past) | loaded |
| `progress-stat-sessions`, `progress-stat-tempos` | notes "this week" (current) / "in the week shown" (past) | loaded |
| `progress-chart-subtitle` | new id on the chart subtitle; current / past wording | loaded |
| `progress-day-N` | `data-today` only on the current week's today | loaded |
| `progress-today-caption` | current: "Today is <weekday>. Hover or focus a day to see its minutes." past: "Hover or focus a day to see its minutes." | loaded |
| `progress-load-failed` / `progress-retry` | retry `navigate` href = the requested week's address | load failed |
| `progress-stats`, `progress-week`, `progress-exercises` | not rendered when load failed (never zeros) | loaded |
| `progress-rows` | streamed once per mount; unchanged by week changes | rows ≥ 1 |

Unavailable controls stay focusable and in place, ignore activation, are announced as disabled
(`aria-disabled`), and are dimmed with the `--fm-*` disabled opacity token (not the only cue).
No "back to this week" shortcut.

## 4. Texts (Gettext msgids, EN / PT)

| msgid | EN | PT |
|---|---|---|
| `progress.week.nav` | Week | Semana |
| `progress.week.previous` | Previous week | Semana anterior |
| `progress.week.next` | Next week | Próxima semana |
| `progress.week.label.same_month` | %{month} %{start} – %{end} | %{start} – %{end} de %{month} |
| `progress.week.label.cross_month` | %{start_month} %{start} – %{end_month} %{end} | %{start} de %{start_month} – %{end} de %{end_month} |
| `progress.week.label.same_month_year` | %{month} %{start} – %{end}, %{year} | %{start} – %{end} de %{month} de %{year} |
| `progress.week.label.cross_year` | %{start_month} %{start}, %{start_year} – %{end_month} %{end}, %{end_year} | %{start} de %{start_month} de %{start_year} – %{end} de %{end_month} de %{end_year} |
| `progress.week.a11y.same_month` | Week of %{month} %{start} to %{end} | Semana de %{start} a %{end} de %{month} |
| `progress.week.a11y.cross_month` | Week of %{start_month} %{start} to %{end_month} %{end} | Semana de %{start} de %{start_month} a %{end} de %{end_month} |
| `progress.week.a11y.same_month_year` | Week of %{month} %{start} to %{end}, %{year} | Semana de %{start} a %{end} de %{month} de %{year} |
| `progress.week.a11y.cross_year` | Week of %{start_month} %{start}, %{start_year} to %{end_month} %{end}, %{end_year} | Semana de %{start} de %{start_month} de %{start_year} a %{end} de %{end_month} de %{end_year} |
| `progress.month.short.1..12` | Jan … Dec | jan. … dez. |
| `progress.month.long.1..12` | January … December | janeiro … dezembro |
| `progress.stat.minutes.label_past` | Minutes | Minutos |
| `progress.stat.sessions.note_past` | in the week shown | na semana exibida |
| `progress.stat.tempos.note_past` | in the week shown | na semana exibida |
| `progress.chart.subtitle_past` | Sessions completed in the week shown, Monday to Sunday | Sessões concluídas na semana exibida, de segunda a domingo |
| `progress.chart.hint` | Hover or focus a day to see its minutes. | Passe o mouse ou foque um dia para ver seus minutos. |
| `progress.empty.current` | Nothing was recorded this week. | Nada foi registrado nesta semana. |
| `progress.empty.past` | Nothing was recorded that week. | Nada foi registrado naquela semana. |

`cross_year` is used whenever the year is shown and the months differ (also two ends in the same
non-current year). PT short month for May is "mai." (all PT short names carry a period).

## 5. Layout and accessibility

- Week bar: flex row, `gap` token, label centered between buttons, `min-inline-size: 0` and
  wrapping label text so 320-point width never overflows; buttons ≥ 44 points.
- DOM and tab order: previous → label (not focusable) → next.
- Reduced motion: no transitions added on week change.
- axe: no violations on current, past, empty, earliest and failed states.
