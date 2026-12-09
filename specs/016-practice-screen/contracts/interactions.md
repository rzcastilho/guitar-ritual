# Contract — Interactions and events (practice screen)

## 1. Server events: unchanged

| Event (hook → server) | Payload | Reply | Change |
|---|---|---|---|
| `load` | `%{"date", "weekday"}` | `ok` (`plan_id, today_weekday, rest_day, day_counts, practiced_weekday, blocks, tempo_entries, state`) \| `no_plan` \| `invalid` \| `retry` | none |
| `load_day` | `%{"date", "weekday"}` | `ok` \| `empty` \| `no_plan` \| `invalid` \| `retry` | none |
| `POST /practice/facts` | queued facts (idempotent) | per fact | none |

The feature adds no server event, route, live session or push event.

## 2. Client interactions (device only, no round trip)

Click routing stays by element id in `PracticeEngine.onClick`.

| Trigger | Precondition | Effect | Focus after | Announcement (`#practice-status` unless noted) |
|---|---|---|---|---|
| `#practice-block-{id}` click | any | Pauses the running timer and keeps its remaining time. The block takes focus, and the tool tab resets to the first. | `#practice-focus-heading` | `practice.status.focus` |
| `#practice-prev` / `#practice-next` | a neighbor exists (otherwise `aria-disabled`, and the click is ignored) | Same as selecting the neighbor in plan order, with no wrap | Stays on the activated button if it is still enabled, else `#practice-focus-heading` | `practice.status.focus` |
| `#practice-start` | remaining > 0 | timer runs | `#practice-pause` | `practice.status.started` |
| `#practice-pause` | running | timer pauses | `#practice-start` | `practice.status.paused` |
| `#practice-restart`, `#practice-zero-restart` | any | Full duration, completed flag cleared, `zeroAnnounced=false` | `#practice-start` | `practice.status.restarted` |
| `#practice-complete`, `#practice-zero-complete` | not completed | The block is completed and the fact is queued. Focus moves to the next pending block after it (wrapping). If no block is pending, the summary shows. | `#practice-focus-heading`, or `#practice-summary-heading` | `practice.status.block_completed` / `session_completed` |
| Timer reaches 00:00 | running | Chime once. `#practice-zero` is inserted empty and then filled on the next frame. | unchanged | The notice itself (`role=status`, polite), once. Nothing is written to `#practice-alert`. |
| `#practice-tool-tab-{tool}` click | tabs exist | `selectedTool = tool`, and the panel is swapped | the tab | none (selection is exposed by `aria-selected`) |
| ArrowLeft/ArrowRight/Home/End on a tab | tabs exist | Moves selection and focus (wrapping for the arrows) | the new tab | none |
| `#metronome-step-*`, `#metronome-tap` (pointerdown), `#metronome-toggle`, signature radios, `#metronome-mute-video` | the block shows the metronome | Unchanged 008 behavior. `#tempo-log-add` text follows `metroBpm`. | unchanged | unchanged (`tempo_changed` debounced, `signature_changed`) |
| `#tempo-log-add` | the block shows the metronome | A tempo fact is logged at `metroBpm` and a token is appended (pending until confirmed) | unchanged | `practice.tempo_log.logged` / `pending_announce` |
| `#tempo-entry-delete-{id}` | any | The entry is deleted | The next token's delete button, else the previous one, else `#tempo-log-add` | `practice.tempo_log.deleted` |
