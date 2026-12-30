# Contract: streak UI (Progress block and session summary)

Component: "Week streak", 03-domain-components.md § 31 (added by this feature), built from Card
(02 § 5), Stat (02 § 10) and Small marks (02 § 11). Tokens only; no danger or warning color.

## 1. Progress screen (`/progress`, `FretmonkWeb.ProgressLive`)

Placed after the page header and the loading/failed states, **before** `#progress-week-nav` (so it
is clearly not part of the browsed week), inside `<section id="progress-streak"
aria-labelledby="progress-streak-heading">`. Rendered only on the connected mount (dead render
shows the existing loading line).

| Element | id | Present in states |
|---|---|---|
| Heading "Your practice streak" (h2, fixed text) | `progress-streak-heading` | all |
| Current stat ("Weeks in a row", value with plural) | `progress-streak-current` | running, pending |
| Keep note ("One session this week keeps it going.") | `progress-streak-keep` | pending |
| Ended statement ("Your last streak was %{count} week(s). A session this week starts a new one.") | `progress-streak-ended` | ended |
| Longest stat ("Longest streak", value with plural) | `progress-streak-longest` | running, pending, ended |
| Days list `<ol>` with accessible name "This week" | `progress-streak-days` | running, pending, ended |
| Day item, `data-practiced`, `data-today` | `progress-streak-day-1` … `-7` | with the list |
| Invitation ("Finish your first session to start a streak.") | `progress-streak-invite` | none |
| Failure message ("Your streak could not be loaded. Reload the page to try again.") | `progress-streak-failed` | load failed |

The section carries `data-state="none|running|pending|ended|failed"`.

Day item text for assistive technology: weekday name from the catalog + "practiced" / "today" /
"today, practiced"; a neutral day announces only its name. Visible marks: practiced = check shape,
today = ring + visible "Today" label, neutral = small dot. No state is drawn by color alone.

Week navigation (`previous_week`, `next_week`, `?week=`) never re-renders or changes the section
(US2-6). A streak failure never hides `#progress-stats`, the chart or the tempo rows (FR-021).

## 2. Session summary (`/practice`, drawn by the hook)

Inside `#practice-summary`, after `#practice-summary-line`, before `#practice-summary-tempos`:
`<div id="practice-summary-streak" data-kind="figures|saved">`.

| Element | id | kind |
|---|---|---|
| Current ("%{count} week(s) in a row") | `practice-summary-streak-current` | figures |
| Longest ("Longest streak: %{count} week(s)") | `practice-summary-streak-longest` | figures |
| Days list (same marks and names as Progress) | `practice-summary-streak-days`, items `practice-summary-streak-day-N` | figures |
| Saved message ("Session saved. Your streak appears when the connection returns.") | `practice-summary-streak-saved` | saved |

Updates after the `streak` reply replace the div's children without moving focus and without a
live-region announcement (the summary heading already receives focus when the summary opens). No
animation is added; the existing session-end mark is unchanged.

## 3. Catalog keys

Server (Gettext, `priv/gettext/{en,pt_BR}`): `progress.streak.heading`, `progress.streak.current`
(ngettext), `progress.streak.current.label`, `progress.streak.longest` (ngettext),
`progress.streak.longest.label`, `progress.streak.keep`, `progress.streak.ended` (ngettext),
`progress.streak.invite`, `progress.streak.days`, `progress.streak.day.practiced`,
`progress.streak.day.today`, `progress.streak.day.today_practiced`, `progress.streak.failed`.

Client (`assets/js/i18n/locales/{en-US,pt-BR}.json`): `practice.summary.streak.current` (plural),
`practice.summary.streak.longest` (plural), `practice.summary.streak.days`,
`practice.summary.streak.day.practiced`, `practice.summary.streak.day.today`,
`practice.summary.streak.day.today_practiced`, `practice.summary.streak.saved`.
Weekday names reuse the existing catalog entries of the progress chart / plan week.

Banned words in every streak entry, both languages (SC-006, checked by tests): en — lost, lose,
broken, break, failed, fail, reset, behind, risk; pt — perdeu, perdida, perder, quebrou, quebrada,
falhou, zerou, zerada, atrasado, risco. No exclamation mark.

## 4. Layout

320–1920 points: the two stats sit side by side from the `sm` breakpoint of 04 § 1.4 and stack
below it; the seven day marks always fit one row (each ≥ 36 points wide, not interactive, so the
44-point target rule does not apply). Respects reduced motion (no transitions on the marks).
