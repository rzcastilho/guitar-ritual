# Contract: UI — material section, clip player and editor preview (007)

DOM ids and roles are normative (tests select them). Texts are catalog keys; English shown for
reference, Portuguese lives only in `pt-BR.json` / `pt_BR/default.po`.

## 1. Practice screen — material section

Inside `#practice-main`, after `#practice-focus-slot`, created once by the engine and never
re-created by `render()` (research R-07).

```html
<section id="practice-material" class="clip-material" aria-labelledby="practice-material-heading" hidden>
  <h3 id="practice-material-heading">Videos</h3>                         <!-- clip_player.material.heading -->
  <ol id="practice-clips" class="clip-picker">
    <li><button type="button" id="practice-clip-<clipId>" class="clip-pick"
                aria-current="true"                                       <!-- only on the selected one -->
                aria-label="Solo intro, 2:15–2:45, 0:30">                 <!-- clip_player.pick_label -->
          <span class="clip-pick-name">Solo intro</span>                  <!-- textContent -->
          <span class="clip-pick-interval">2:15–2:45</span>
          <span class="clip-pick-duration">0:30</span>
          <span class="clip-pick-selected">Selected</span>                <!-- clip_player.selected; only when selected -->
    </button></li>
  </ol>
  <div id="practice-player"> … § 2 with prefix "practice-player" … </div>
</section>
```

- Visible iff the focus block has ≥ 1 clip and the view is `session` (not summary, rest picker,
  no plan) (FR-001, FR-002).
- Clicking a non-selected clip → select + play; clicking the selected one → no change.
- Block focus change → `hidden` updated, player stopped, first clip cued, loop = stored, speed 1×.

## 2. Player (shared; prefix `P` = `practice-player` or `clip-preview-player`)

```html
<div id="P" class="clip-player" data-status="loading|ready|playing|paused|finished|failed">
  <div id="P-video" class="clip-player-video" aria-busy="true|false">   <!-- 16:9 box, always same size -->
    <div id="P-frame"></div>                                            <!-- replaced by the platform iframe -->
    <p id="P-loading">Loading video…</p>                                <!-- clip_player.loading -->
    <div id="P-failure" hidden>
      <p id="P-failure-text">…</p>                                      <!-- clip_player.failure.unavailable | clip_player.failure.load -->
      <button type="button" id="P-retry">Try again</button>             <!-- only for "load" failure -->
    </div>
  </div>
  <p id="P-title" class="clip-player-title">Solo intro</p>              <!-- textContent -->
  <p id="P-position">0:12 / 0:30</p>
  <progress id="P-progress" max="30" value="12" aria-label="Position in clip"
            aria-valuetext="0:12 / 0:30"></progress>                    <!-- not interactive -->
  <div class="clip-player-controls">
    <button type="button" id="P-play">Play</button>                     <!-- Play | Pause | Play again -->
    <button type="button" id="P-restart">Back to clip start</button>
    <button type="button" id="P-loop" aria-pressed="true">Loop clip</button>
    <div role="group" id="P-speeds" aria-labelledby="P-speeds-label">
      <span id="P-speeds-label">Speed</span>
      <button type="button" id="P-speed-0.5" aria-pressed="false">0.5×</button>
      <button type="button" id="P-speed-0.75" aria-pressed="false">0.75×</button>
      <button type="button" id="P-speed-1" aria-pressed="true">1×</button>
      <!-- unavailable: aria-disabled="true" + <span class="sr-only">unavailable</span> -->
    </div>
    <a id="P-open" href="https://www.youtube.com/watch?v=ID&t=Ns" target="_blank"
       rel="noopener noreferrer">Open on YouTube<span class="sr-only"> (opens in a new tab)</span></a>
  </div>
  <p id="P-status" role="status" aria-live="polite" class="sr-only"></p>
</div>
```

Rules:

- No element in the player has a `name` attribute or is a form control other than buttons with
  `type="button"` (R-10).
- Play/restart/loop/speed controls are `aria-disabled` while `loading`/`failed`; "Open on
  YouTube" is always enabled when a clip is selected.
- Announcements in `#P-status` (polite): playing/paused, loop on/off, speed `{speed}×`,
  selected clip `{name}`, finished, failure text. Focus stays on the used control; after
  "Try again" focus moves to `#P-loading` / `#P-failure-text` (tabindex −1).
- Position text updated at least once per second while playing; `<progress>` mirrors it.
- Touch targets ≥ 44×44 px; visible `:focus-visible` outline; contrast ≥ 4.5:1; no color-only
  state (selected clip has text badge; pressed toggles show a check icon + `aria-pressed`).
- 320 px: controls wrap into rows; video box full width; no horizontal scroll.
- `prefers-reduced-motion: reduce` → no CSS transitions in `.clip-player` / `.clip-picker`.

### Failure texts (catalog)

| Key | English reference |
|---|---|
| `clip_player.failure.unavailable` | This video can't be played here. It may have been removed, made private or blocked in your region. |
| `clip_player.failure.load` | The video player couldn't load. Check your connection and try again, or open the video on YouTube. |

## 3. Exercise editor — preview

Changes to `GuitarRitualWeb.ExerciseComponents`:

- `clip_row/1`: new button after the loop toggle:
  `<button type="button" id="clip-preview-<key>" class="secondary-button clip-preview"
  data-clip-preview="<key>" aria-label="Preview <name>">Preview</button>`
  (Gettext `clip.preview`, `clip.preview_named`).
- `clip_section/1`: after `#clip-list`,
  `<div id="clip-preview" phx-hook="ClipPreview" phx-update="ignore" class="clip-preview" hidden></div>`
  — the hook renders § 2 with prefix `clip-preview-player` on first preview and unhides it.
- Previewing clip X: player shows X's current draft values (including unsaved clip and current
  loop checkbox), loads and starts playing it (the click is the user gesture).
- Removing X while previewed (or any re-render that drops `#clip-row-X`) → player stopped,
  destroyed, container hidden again; focus handling of 004 (`clip:focus`) unchanged.
- No `phx-click`/`phx-change` on preview controls; no server event; `isDirty()` unchanged.

## 4. Platform requests

- Session: the IFrame API script is requested only after the day renders and only if the focus
  block has clips.
- Editor: no platform request beyond 004's thumbnails/oEmbed until the first "Preview".
