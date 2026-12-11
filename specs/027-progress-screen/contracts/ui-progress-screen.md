# Contract: Progress screen UI (`/progress`)

`FretmonkWeb.ProgressLive`, in `live_session :frame` (authenticated, `FrameHooks`). Rendered inside
`<Layouts.frame current_scope={@current_scope} current_destination={@current_destination}>`.
Layout follows `docs/system-design/screens/source/Progresso.dc.html` and 03 §17–18; styles use
`--fm-*` tokens only.

## 1. Connect params (client → server)

Sent by the LiveSocket `params` function (`assets/js/app.ts`, helper `connectZoneParams()` in
`assets/js/time_zone.ts`) on every LiveView join:

```json
{"_csrf_token": "…", "time_zone": "Asia/Tokyo", "today": "2026-12-11"}
```

- `time_zone`: `Intl.DateTimeFormat().resolvedOptions().timeZone`, or `""` when unavailable.
- `today`: `localDateFor(new Date(), time_zone).date` (already falls back to America/Sao_Paulo).
- Other LiveViews ignore these keys.

## 2. Key DOM ids (tests reference these)

| Id | Element | Present when |
|---|---|---|
| `progress-page-header` | `.page_header` | always |
| `progress-heading` | `<h1>` "Progress" | always |
| `progress-practice-today` | primary link → `/practice` ("Practice today") | always (FR-013a) |
| `progress-sample-tag` | `<p>` "Sample data · complete a session to see yours" | sample mode |
| `progress-loading` | loading placeholder (skeleton, `aria-busy="true"`) | dead render |
| `progress-load-failed` | `load_failed` state with retry link | database error |
| `progress-stats` | tiles container | loaded |
| `progress-stat-minutes`, `progress-stat-sessions`, `progress-stat-tempos` | tiles (value element `…-value`) | loaded |
| `progress-week` | `<section aria-labelledby="progress-week-heading">` | loaded |
| `progress-chart` | `role="list"` with accessible name | loaded |
| `progress-day-1` … `progress-day-7` | `role="listitem"`, `tabindex="0"`, `aria-label="<Weekday>: <n> min"`, `data-today` on today | loaded |
| `progress-chart-alt` | visually hidden text listing all seven days | loaded |
| `progress-today-caption` | "Today is <weekday>. Hover or focus a day to see its minutes." | loaded |
| `progress-exercises` | `<section aria-labelledby="progress-exercises-heading">` | loaded |
| `progress-rows` | `<ul phx-update="stream">` | rows ≥ 1 |
| `progress-row-<key>` | `<li>` per row | per row |
| `progress-row-<key>-bar` | `role="progressbar"`, `aria-valuemin="0"`, `aria-valuemax="100"`, `aria-valuenow=<fill>`, `aria-label` | existing exercise rows only |
| `progress-row-<key>-note` | note text | per row |
| `progress-row-<key>-deleted` | "deleted" mark (text, not color) | deleted rows |
| `progress-no-tempos` | empty text | real mode, no rows |

Main menu: `main_nav` gains the Progress item after Gallery with `aria-current="page"` and the
selected style while on `/progress`. Practice summary: `practice-summary-progress-link`
(`href="/progress"`).

## 3. Texts (Gettext msgids; PT and EN, ICU-style plurals via `ngettext`)

Whole sentences with interpolation, never concatenated fragments:

| msgid | EN |
|---|---|
| `menu.progress` / `page_title.progress` | Progress |
| `progress.intro` | What you practiced this week and how the tempo of each exercise is progressing. |
| `progress.practice_today` | Practice today |
| `progress.sample_tag` | Sample data · complete a session to see yours |
| `progress.stat.minutes.label` / `.note` / `.note_sample` | Minutes this week / in completed sessions / sample values |
| `progress.stat.sessions.label` / `.note` / `.note_sample` | Completed sessions / this week / sample values |
| `progress.stat.tempos.label` / `.note` / `.note_sample` | Tempos logged / this week / in the sample exercises |
| `progress.chart.title` / `.subtitle` | Minutes practiced per day / Sessions completed this week, Monday to Sunday |
| `progress.chart.day` | %{day}: %{minutes} min |
| `progress.chart.alt` | Minutes per day: %{values} |
| `progress.chart.today` | Today is %{weekday}. Hover or focus a day to see its minutes. |
| `progress.tempo.title` / `.subtitle` | Tempo per exercise / From the first clean tempo logged to the target set in the plan |
| `progress.row.headline` | **%{last} bpm** of %{target} |
| `progress.row.headline_deleted` | %{last} bpm |
| `progress.row.note_to_go` (plural on `count`) | Started at %{first} bpm · %{count} entry · %{remaining} bpm to go / … %{count} entries … |
| `progress.row.note_reached` (plural) | Started at %{first} bpm · %{count} entry · target reached |
| `progress.row.note_deleted` (plural) | Started at %{first} bpm · %{count} entry |
| `progress.row.deleted` | deleted |
| `progress.row.bar_label_to_go` | %{name}: %{last} bpm, started at %{first}, target %{target}, %{remaining} bpm to go |
| `progress.row.bar_label_reached` | %{name}: %{last} bpm, started at %{first}, target %{target}, target reached |
| `progress.no_tempos` | No tempo logged yet. During practice, use "Log clean tempo" in each block. |
| `progress.sample.exercise.alternate_picking` / `.sweep_arpeggios` / `.chromatic` | Alternate picking / Sweep arpeggios / Chromatic 1-2-3-4 |
| weekday short/long names | existing weekday msgids where present, else `progress.weekday.short.N` / `progress.weekday.long.N` |

Client catalog: `practice.summary.progress_link` = "View progress" / "Ver progresso".

## 4. Behavior

- Dead render: header, Practice today, and `progress-loading` only — no numbers.
- Connected mount: resolves the week, loads summary and rows, renders once. No PubSub, no timers.
- Database error: `progress-load-failed` with a retry link to `/progress`; no error codes.
- Layout: tiles `repeat(auto-fit, minmax(220, 1fr))`; sections flex `1 1 420` and `2 1 520`
  (04 §1.2); container aligned to the frame's page container; no horizontal overflow at 320.
- Interactive targets (menu, Practice today, retry) ≥ 44 points; day columns are focus stops with
  visible focus rings (`--fm-*` focus token).
- Reduced motion: no bar transitions.
