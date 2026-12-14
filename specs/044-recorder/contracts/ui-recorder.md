# Contract: recorder well UI (`/practice`, "Block tools" card)

The UI follows the design picture `docs/system-design/screens/states.png` (recorder board,
`Estados.dc.html`) and `session.png` (tools card). The rules come from `03-domain-components.md`
§10 and §27, `02-components.md` (buttons, notices, the two-step destructive button) and
`04-patterns.md` §4.5 ("Recording") and §5.3.

## 1. DOM

| Id or selector | Element | Notes |
|---|---|---|
| `#recorder` | `section` | `aria-labelledby="practice-tool-recorder-heading"`, `data-phase` (`explain`, `ready`, `starting`, `recording`, `review`, `error`), one minimum height in every phase (`--recorder-panel-measure`) |
| `#recorder-mic-icon` | span, `aria-hidden` | explain phase |
| `#recorder-explain` | p | the recorder's own sentence (stays on this device, never sent) |
| `#recorder-allow` | button, primary | "Allow microphone" (same as tuner state 1) |
| `#recorder-start` | button `.record-button` | full width, height 56, pill, `bg.raised`; `aria-pressed="false"`; `disabled` while `no_space` |
| `#recorder-stop` | the same `.record-button`, recording | text "Stop recording", `aria-pressed="true"`, square indicator, recording border |
| `#recorder-indicator` | span, `aria-hidden` | 14-point circle at rest, `--fm-radius-indicator` square while recording; pulses only without reduced motion |
| `#recorder-elapsed` | p | "0:42" (display 36, tabular) + `#recorder-limit` "of 2:00" (13, `text.tertiary`) |
| `#recorder-limit-bar` | div `role="presentation"` | 6-point bar, `bg.selected` track, `status.recording` fill |
| `#recorder-review` | div (well) | `#recorder-review-play` (44 circle, accent fill, name "Play recording"/"Pause recording"), `#recorder-review-bar`, `#recorder-review-time` "0:05 of 0:12" |
| `#recorder-discard` / `#recorder-keep` | buttons | two equal buttons: outline and secondary |
| `#recorder-limit-notice` | notice, info, `role="status"` | "The recording stopped at 2:00" |
| `#recorder-disconnected-notice` | notice, neutral, `role="status"` | the microphone was disconnected; the take is kept for review |
| `#recorder-metronome-notice` | notice, neutral, `role="status"` | the click will be part of the recording |
| `#recorder-storage-error` | notice, error, `role="alert"` | `data-cause="no_space"` or `"save_failed"` |
| `#recorder-error` | notice, error, `role="alert"` | `data-cause` is the `MicError`; title + sentence; `#recorder-retry` outline "Try again" |
| `#recorder-recordings` | `ul` | newest first; `li#recording-{id}` |
| `[data-recording-play="{id}"]` | button 44, `bg.raised` | name "Play recording from {date}" / "Pause recording from {date}"; `disabled` + `.recording-unplayable` text when unplayable |
| `[data-recording-delete="{id}"]` | `button.delete-button` | `data-state` `idle` or `armed`; `.delete-idle` "Delete" icon label, `.delete-armed` "Confirm deletion" (danger only when armed) |
| `#recorder-empty` | p | the empty state: how recordings appear, plus "recordings made on other devices don't appear here" |
| `#recorder-device-notice` | p, `text.tertiary` | always after explain: "Recordings exist only on this device and may be lost if browser data is cleared." |
| `#recorder-status` | `role="status" aria-live="polite"`, visually hidden | the single live region for start, stop, limit, disconnection, keep and delete |

## 2. Catalog keys (`assets/js/i18n/locales/{en-US,pt-BR}.json`, mirrored in `docs/system-design/strings.*.json`)

```text
recorder.permission.text      recorder.permission.allow     recorder.start         recorder.stop
recorder.recording            recorder.of_limit {limit}     recorder.play          recorder.pause
recorder.play_from {date}     recorder.pause_from {date}    recorder.keep          recorder.discard
recorder.delete               recorder.confirm_delete       recorder.unplayable    recorder.empty
recorder.other_devices        recorder.device_notice        recorder.limit_notice {limit}
recorder.disconnected         recorder.metronome_notice     recorder.no_space.title recorder.no_space.text
recorder.save_failed.title    recorder.save_failed.text     recorder.retry
recorder.{denied,missing,in_use,unsupported}.{title,text}
recorder.announce.{started,stopped,limit,disconnected,kept,discarded,deleted}
recorder.list_label           recorder.count (plural: one/other, list heading "{count} recordings")
```

Every key exists in both locales. The pt-BR texts use the catalog's plural forms. The
microphone-error texts end with "The rest of the session keeps working." like the tuner's.

## 3. Formats

| Value | Formatter | Example |
|---|---|---|
| Elapsed, limit, duration, review position | `formatClipTime` (existing client media-time formatter, §5.3) | `0:42`, `2:00`, `0:12`, `0:00` (< 1 s) |
| Recorded date and time | **new** `formatRecordedAt(epochMs)` in `assets/js/i18n/format.ts`, client only (no server twin), with a new row in `04-patterns.md` §5.3 | `Dec 14, 2026 · 7:42 PM`, `14 de dez. de 2026 · 19:42` |

## 4. Accessibility

- The indicator changes shape (circle to square), and the button text and `aria-pressed` change with
  it, so the state is never shown by color alone (§4.5).
- Focus moves after these actions:
  - Stop moves focus to `#recorder-review-play`.
  - Keep or Discard moves focus to `#recorder-start`.
  - An error moves focus to `#recorder-retry`.
  - A delete moves focus to the next row's play button, or to `#recorder-start` when no row is left.
- Escape or blur on an armed delete disarms it and keeps the recording.
- Every control is at least 44 × 44, and focus is visible.
- Under `prefers-reduced-motion: reduce`, the indicator and the bars have no animation.
- The layout works from 320 to 1920 points wide. The take row wraps the date and duration under each
  other without horizontal overflow.
