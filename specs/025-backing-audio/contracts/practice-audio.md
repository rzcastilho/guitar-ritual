# Contract: practice session — audio list and embedded player

Owner: `assets/js/practice/material.ts` (section), `assets/js/audio_player/*` (player),
`assets/js/practice/engine.ts` (mute). Nothing here talks to the server: no `fetch`, no
`pushEvent`, no practice fact (FR-012, clarification).

## 1. Payload (from `load` reply, per block)

`PracticeBlock.audio: AudioItem[]` — shape in [data-model.md](../data-model.md) § 7. Missing
key (older cached session) is read as `[]`.

## 2. Section visibility

`#practice-material` is shown when the focused block has tablature, clips or audio. Audio
part: `#practice-audio` (heading from catalog) with `<ol id="practice-audio-list">`.

## 3. Rows and player DOM

| Id / selector | Content |
|---|---|
| `practice-audio-item-{id}` | `<li>` with a `<button>` (select) containing music-note icon, name (or domain), type text, interval text; selected row has `aria-current="true"`, "Selected" text, `bg.selected` + `accent.default` border |
| `practice-audio-player` | controls container, `aria-labelledby` the selected name |
| `practice-audio-play` | play/pause button: "Play" / "Pause" / "Play again" (aria-pressed for playing) |
| `practice-audio-restart` | "Back to interval start" |
| `practice-audio-position` | `0:12 / 0:30` (elapsed/length within interval; length once known, else `0:12 / –`) |
| `practice-audio-failure` | `role="status"`: "Couldn't play here" + link `practice-audio-open` |
| `practice-audio-open` | `<a href={stored url} target="_blank" rel="noopener noreferrer">` "Open in another tab"; pressing it pauses playback |
| `practice-audio-status` | polite live region: selected item, playing/paused, finished, type |

## 4. Behavior (Vitest-verified, fake adapter + clock)

| # | Given / When | Then |
|---|---|---|
| P1 | block focus with audio | first item selected, cued at `start ?? 0`, paused; adapter `setSource` **not** called |
| P2 | press play | `setSource(url)` once, seek to start after metadata, `play()`; `playing` within the test clock |
| P3 | `currentTime ≥ effectiveEnd` (timeupdate or poll) | paused ≤ 1 s after end, status finished, button "Play again" |
| P4 | file shorter than end (`ended`) | finished as P3 |
| P5 | position < start | seek to start |
| P6 | tab hidden then visible past end | immediate check → finished |
| P7 | `error` event / `play()` rejects / offline / no `playing` 10 s after press | failed notice + open link; timer/metronome untouched |
| P8 | select another item | that item selected, seek to its start, play; failure cleared and retried |
| P9 | audio starts while a clip plays | clip paused; vice versa for clip start |
| P10 | block change / leave Practice / summary | audio stopped, source released; returning shows first item cued |
| P11 | mute preference on, audio playing | `metronome.setMuted("media", true)`; false within 1 s of pause/finish/fail/block change |
| P12 | stored url not `https:` when re-parsed | never set as `src` or `href`; failed notice without the link |

## 5. Metronome mute switch

Same switch id (`metronome-mute-video`), same storage key and default (off); label key
`practice.metronome.mute_video` text becomes "Mute metronome while media plays" (EN) and the
Portuguese equivalent.
