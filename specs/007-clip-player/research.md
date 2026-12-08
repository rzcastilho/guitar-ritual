# Research: Video Clip Player (007)

Phase 0 of [plan.md](./plan.md). Every Technical Context item is resolved below; no
`NEEDS CLARIFICATION` remains. Each entry records the decision, why, and what was rejected.
Grounding in the existing code: the practice engine (`assets/js/practice/engine.ts`) redraws its
whole subtree with `replaceChildren` on every action; the editor tracks dirtiness from
`.clip-row` hidden inputs and the exercise form fields (`assets/js/exercise_editor.ts`
`isDirty`/`clipTuples`); `Plans.day_blocks/2` feeds `load`/`load_day`; the 004 YouTube doubles are
test-only routes; no Content-Security-Policy header is set by `:put_secure_browser_headers`.

## R-01 Video platform integration: YouTube IFrame Player API, loaded on demand

- **Decision**: Use the YouTube IFrame Player API (constitution stack row "Video"). A single
  loader `assets/js/clip_player/youtube_api.ts` injects
  `<script src="https://www.youtube.com/iframe_api">` at most once per page, chaining any
  existing `window.onYouTubeIframeAPIReady`, and resolves a promise with `window.YT`. It is only
  called when a player is first needed (session: after the day is rendered and the focus block has
  clips; editor: on first "Preview").
- **Rationale**: The API cannot be bundled (it loads further versioned scripts from YouTube); the
  documented integration is a runtime script tag. Loading lazily keeps the session's first render
  independent of the platform (FR-010, SC-003) and makes the editor issue no platform request until
  "Preview" (US4-4).
- **Alternatives rejected**: Plain `<iframe src="…/embed/ID?start&end&loop">` without the API —
  no position, no speed control, no error events, `loop` needs a playlist hack and ignores
  `start`/`end` on repeat. A vendored copy of the API script in `assets/vendor` — the stub
  downloads the real widget anyway and goes stale. A wrapper npm package (e.g. `youtube-player`) —
  a dependency for ~80 lines of glue (Principle VI, simplest fit).
- **Note on AGENTS.md "no external script src in layouts"**: the script is not in a layout; it is
  injected by `app.js` code at runtime, which is the only way the mandated API works. Recorded in
  Complexity Tracking. No CSP exists today; if one is added later it must allow
  `script-src https://www.youtube.com` and `frame-src https://www.youtube-nocookie.com`.

## R-02 Privacy-enhanced host

- **Decision**: Create players with `host: "https://www.youtube-nocookie.com"` and
  `playerVars: {playsinline: 1, rel: 0, controls: 1, enablejsapi: 1, origin: location.origin}`.
  Platform controls stay visible (INT-2 requires them).
- **Rationale**: Principle IV spirit (collect nothing beyond what's needed) at zero cost — the
  API behaves the same. `playsinline` keeps iOS from forcing fullscreen so the session stays
  visible; `rel: 0` limits end-screen suggestions to the same channel.
- **Alternatives rejected**: `www.youtube.com` host — sets tracking cookies before the user plays
  anything; hiding platform controls (`controls: 0`) — contradicts INT-2 and the platform's terms.

## R-03 Enforcing start / end / loop within 1 s (Principle III, FR-003, FR-007, FR-019)

- **Decision**: Two mechanisms, both in the device-side `ClipController`:
  1. **Cue**: `cueVideoById({videoId, startSeconds: start, endSeconds: end})` for a new video;
     same video → `seekTo(start, true)` + pause. Before every user-initiated play from a cued,
     finished or "back to start" position the controller calls `seekTo(start, true)`.
  2. **Watchdog**: while a clip is selected and the tab is visible, a 250 ms interval reads
     `getCurrentTime()` and applies `decide()` (pure function, R-04): at/after the effective end →
     loop (`seekTo(start)`, keep playing) or finish (`pauseVideo()`, state `finished`); before the
     start while playing → `seekTo(start)`. The `ENDED` state event (fired by `endSeconds` or the
     real end of the video) triggers the same end handling immediately; it is delivered by
     `postMessage`, so it is not subject to timer throttling in a background tab.
  On `visibilitychange → visible` the controller runs `decide()` at once (FR-003 background clause).
- **Rationale**: The API has no `timeupdate` event. 250 ms polling bounds overshoot to
  ~250 ms + seek latency, well inside 1 s, and catches platform-control seeks outside the clip that
  `endSeconds` alone misses (it is cleared by some seeks). `endSeconds` gives a platform-side stop
  that still works when timers are throttled.
- **Alternatives rejected**: `requestAnimationFrame` polling — stops entirely in background tabs.
  `endSeconds` only — not re-applied after seeks or after looping in all player versions, no
  "before start" handling. A server-side timer — forbidden by Principle II.

## R-04 Pure clip model (testable timing rules)

- **Decision**: `assets/js/clip_player/clip_model.ts` exports pure functions: `effectiveEnd(clip,
  duration?)` = `min(end, duration)` when the platform reported a duration > start, else `end`;
  `clipLength`; `elapsed(position, clip, duration)` clamped to `0..length`; `decide(state,
  position, duration)` → `"none" | "loop" | "finish" | "to_start"`; `formatClipTime(seconds)` →
  `m:ss` (same notation as 004 `ClipTime`, `0:12 / 0:30`); `watchUrl(videoId, start)` →
  `https://www.youtube.com/watch?v=ID&t=Ns` with the id re-validated against
  `/^[A-Za-z0-9_-]{11}$/` and `N = Math.floor(start)` (FR-008, FR-016).
- **Rationale**: Principle III requires automated verification; a pure function with a simulated
  clock covers every scenario (2:15–2:45 loop, 1:00–20:00 on a 3:30 video, seeks outside) without
  a browser.
- **Alternatives rejected**: Testing only through Playwright — slow, and the real platform cannot
  be reached in CI.

## R-05 Player adapter seam

- **Decision**: `ClipController` depends on a `VideoAdapter` interface (`load(videoId, start,
  end)`, `play`, `pause`, `seek`, `currentTime`, `duration`, `availableRates`, `setRate`,
  `destroy`, callbacks `onReady/onState/onError`) and an injected `Clock` (`now`, `setInterval`,
  `setTimeout`, `clear*`) like `practice/timer.ts`. `youtube_adapter.ts` implements it over
  `YT.Player`; Vitest uses `FakeVideo` (simulated position advancing with the fake clock, rate,
  duration, error injection).
- **Rationale**: FR-018 demands simulated player + clock tests; the seam also isolates the DOM
  view from platform quirks.
- **Alternatives rejected**: Mocking `window.YT` directly in every test — couples tests to API
  shapes and makes timing assertions brittle.

## R-06 Failure classification and timeouts (FR-012, US5)

- **Decision**: States `loading → ready → playing/paused/finished`, plus `failed:unavailable` and
  `failed:load`.
  - `onError` codes `100` (not found / removed / private), `101` and `150` (embedding not
    allowed, includes region blocks) and `2` (invalid id ⇒ nonexistent) → **unavailable**.
  - `onError` `5` (HTML5 player error) or any unknown code, the API script failing to load
    (`script.onerror`), `navigator.onLine === false` at load time, or no `onReady` within
    **10 s** of the load request → **couldn't load**.
  - "Try again" destroys the adapter and reloads the selected clip (script re-injected if the
    previous injection failed). Each clip selection retries. Failure text replaces the video area
    at the same size (CSS aspect-ratio box), goes to the polite status region, contains no code.
- **Rationale**: Matches the two messages of the clarification; codes come from the IFrame API
  reference. 10 s is the clarified limit.
- **Alternatives rejected**: One generic message — the spec separates "unavailable" (no retry)
  from "couldn't load" (retry); reading oEmbed status from 004 in the session — extra server
  request per focus change (FR-013) and region blocks are only visible client-side.

## R-07 Session integration without destroying the iframe

- **Decision**: Refactor `Engine.render()` in `practice/engine.ts` from "replace everything" to
  stable slots: the engine builds once `#practice-header`, `#practice-main` containing
  `#practice-summary-slot`, `#practice-focus-slot`, a persistent `#practice-material` section,
  and `#practice-blocks-slot`; later renders replace only the children of the slots. A new
  `practice/material.ts` (`Material` class) owns `#practice-material`: clip list (buttons) +
  player host. Engine calls `material.focus(block)` when the focus block changes (including first
  open), `material.hide()` on summary/rest/no-plan views, `material.destroy()` from `destroy()`
  and `material.pause()` on `pagehide`.
- **Rationale**: Moving or re-creating an `<iframe>` reloads it (and stops playback); the engine
  re-renders on every timer start/pause, which must not touch the video (SC-003, Principle I).
- **Alternatives rejected**: A second LiveView hook element outside `#practice-engine` — two hooks
  would have to coordinate focus changes through DOM events, and the material belongs visually in
  the focus area. Keeping `replaceChildren` and re-inserting the saved material node — DOM moves
  reload iframes in all engines.

## R-08 Clip data delivery (FR-013, US6)

- **Decision**: `Plans.day_blocks/2` returns, per block, `exercise_id` and `clips` (ordered by
  `position`; fields `id, video_id, start_seconds, end_seconds, name, loop`) using one extra query
  `where exercise_id in ^ids` grouped in Elixir (no N+1). `load` and `load_day` replies therefore
  carry the clips; `session.ts` keeps them on `PracticeBlock.clips`. Focus changes use them with no
  request.
- **Rationale**: Material loads with the session (clarification), worst case 30 blocks × 20 clips
  = 600 small rows (< 60 KB JSON), one round trip already paid.
- **Alternatives rejected**: A `load_material` event per focus change — breaks offline block
  switching and US6-3; `Repo.preload` on exercises — loads full exercise rows for nothing.

## R-09 Initial selection, autoplay and speed

- **Decision**: On focus: first clip selected and cued (no autoplay, no sound — browsers block it
  without a gesture anyway). Picking another clip is a user gesture → cue + `seekTo(start)` +
  `playVideo()`. Speed: `1` on each block focus, kept across clip switches; options `[0.5, 0.75,
  1]` intersected with `getAvailablePlaybackRates()` once ready (missing ones `aria-disabled` +
  "unavailable" text). Rate re-applied after each `cueVideoById` (the API resets it).
- **Rationale**: Clarifications; satisfies SC-002 (play is 1 interaction for the first clip, 2 for
  others).
- **Alternatives rejected**: Autoplay on focus — blocked by autoplay policies and surprising.

## R-10 Loop override scope (FR-006, SC-005)

- **Decision**: The controller holds `loop` per selection, initialised from the clip's stored
  value on every `select()`; the loop control is an `aria-pressed` button. Nothing is pushed to
  the server: the practice engine never emits a fact for player actions, and the editor preview
  sits in a `phx-update="ignore"` container with **no named form controls** (all controls are
  `type="button"` without `name`), so neither `isDirty()` nor `phx-change` sees them.
- **Rationale**: The editor's form serialisation would otherwise pick up radio/checkbox inputs
  inside `#exercise-form` and flag an unsaved change or overwrite the clip's loop via
  `sync_loops/2`.
- **Alternatives rejected**: Native radio inputs for speed — they would be serialised by the
  exercise form (the clip list lives inside it).

## R-11 Editor preview (FR-009, US4)

- **Decision**: Each `clip_row` gets a `type="button"` "Preview" (`id="clip-preview-<key>"`,
  `data-clip-preview=<key>`, accessible name "Preview <clip name>"). A `#clip-preview` element with
  `phx-hook="ClipPreview"` and `phx-update="ignore"` sits right after `#clip-list` inside
  `#clips-section`. The hook handles clicks on `[data-clip-preview]` (delegated on
  `#clips-section`), reads the row's current hidden inputs (`video_id`, `start_seconds`,
  `end_seconds`, `name`) and the live state of its "Loop clip" checkbox at that moment, then
  creates the player on first use (only then is the API script requested) and selects the clip. A
  `MutationObserver` on `#clips-section` closes and destroys the player when the previewed
  `#clip-row-<key>` disappears (remove, discard, reload-latest). No server event is added.
- **Rationale**: The draft — including unsaved clips and the toggled loop — already lives in the
  DOM; a client-only preview makes no request and cannot alter the draft.
- **Alternatives rejected**: A server `preview_clip` event that assigns the previewed clip —
  round trip per preview and the server would re-render inside the ignored container anyway;
  `push_event("clip:removed")` only — misses discard/reload paths.

## R-12 Open on YouTube (FR-008, US3)

- **Decision**: An `<a target="_blank" rel="noopener noreferrer">` whose `href` is `watchUrl()`
  of the selected clip; its click handler pauses the player. Accessible name "Open <clip name> on
  YouTube" + "(opens in a new tab)" visually hidden hint (004 key `clip.new_tab_hint` pattern).
- **Rationale**: A real link works with middle-click, keyboard and assistive tech; `noopener`
  removes `window.opener`.
- **Alternatives rejected**: `window.open()` from a button — popup blockers, weaker semantics.

## R-13 Accessibility and layout (FR-014, SC-006)

- **Decision**: Player region `<section aria-labelledby>`; video box keeps a 16:9
  `aspect-ratio` placeholder at all times (loading/failed text inside it, `aria-busy="true"` while
  loading); controls are native `<button>`s ≥ 44×44 px with visible focus; play/pause uses a
  single button whose label switches ("Play" / "Pause" / "Play again") plus `aria-pressed` is not
  used for it (label change announced via status); loop button `aria-pressed`; speed group
  `role="group"` of three `aria-pressed` buttons; selected clip in the list is `aria-current="true"`
  + a "Selected" text badge + check icon (not color only); position `<p>` text `0:12 / 0:30` and
  `<progress max value aria-valuetext>`; status messages in a polite live region local to the
  player (`role="status"`). Clip list: `<ol>` of buttons wrapping at 320 px; 20 clips scroll in
  the page (no nested scroll). Reduced motion: no transitions in player CSS under
  `prefers-reduced-motion`. No global shortcuts.
- **Rationale**: Mirrors the 006 practice screen idioms (`aria-pressed`, `<progress>` with text,
  polite status).
- **Alternatives rejected**: `role="radiogroup"` with roving tabindex for speed — more code for
  three options, and radios are excluded by R-10.

## R-14 Internationalisation (FR-015)

- **Decision**: All player strings are client-rendered from `assets/js/i18n/catalog.ts` with new
  `clip_player.*` keys in `locales/pt-BR.json` and a new shipped `locales/en.json` registered
  in `catalog.ts` (interpolation `{name}`, `{elapsed}`, `{length}`, `{speed}`); the editor's
  "Preview" label is server-rendered via Gettext (`clip.preview`, `clip.preview_named`) in
  `default.pot` + `pt_BR/default.po` + a new shipped `en/default.po` (`en` added to the backend's
  locales). The catalog tests assert every player key exists in both languages; the existing
  English stubs stay for the shared plural/interpolation tests.
- **Rationale**: Same mechanism as every screen so far; Principle V "a new language requires only
  new texts" holds.
- **Alternatives rejected**: Rendering player texts on the server into `data-*` templates — the
  player is fully client-side and must work offline after load.

## R-15 Browser testing without the real platform

- **Decision**: Playwright intercepts `https://www.youtube.com/iframe_api` with
  `page.route()` and fulfils it with `e2e/support/fake_youtube_iframe_api.js`, a fake `YT.Player`
  that renders a plain element in place of the iframe, advances position with `page.clock`, honours
  `startSeconds/endSeconds/seekTo/setPlaybackRate/getAvailablePlaybackRates`, and derives
  behaviour from the video id: `removed0001` → error 100, `noembed0001` → 150, `broken00001` →
  error 5, `short000001` → duration 210 s, `noslow00001` → rates `[1]`, otherwise duration
  1200 s. "Block the platform" = `route.abort()`; "slow" = never fulfil (10 s timeout via
  `page.clock`). An opt-in spec `clip-player-real.spec.ts` (`REAL_YOUTUBE=1`) runs against the
  real API for the Principle III measurement (R-16).
- **Rationale**: Deterministic, no server code, the production URL stays hard-coded; consistent
  with 004's deterministic doubles.
- **Alternatives rejected**: A test-only Phoenix route serving the fake and a configurable script
  URL — production code would need a config branch for tests.

## R-16 Real-platform measurement (FR-018, SC-001)

- **Decision**: The controller records measurement samples (never sent anywhere) only when
  `localStorage["clip-player:measure"] === "1"`: on each transition it pushes
  `{event: "start"|"loop"|"finish", position}` to `window.__clipPlayerSamples`. The opt-in Playwright
  spec (and the manual procedure in quickstart § 5) runs ≥ 10 starts, stops and loops on a public
  embeddable video at 1×, records `|position − limit|`, and the result is logged in
  `docs/operations/performance-log.md`; all must be ≤ 1 s.
- **Rationale**: Constitution quality gate "features that touch timing … MUST demonstrate the
  Principle III limits before merge".
- **Alternatives rejected**: Manual stopwatch timing — not reproducible.

## R-17 Stop playback on block change / leave / summary (FR-020)

- **Decision**: `Material.focus(newBlock)` pauses and destroys the current adapter before cueing
  the new block's first clip (one player instance per screen); `hide()` on summary pauses and
  destroys; `PracticeEngine.destroyed` (LiveView navigation away) and `pagehide` pause. Returning
  to a block re-cues its first clip with stored loop and 1×.
- **Rationale**: Clarification "playback stops immediately"; destroying the adapter frees the
  iframe on blocks without clips.
- **Alternatives rejected**: Keeping one iframe alive across blocks and `cueVideoById` — fine for
  blocks with clips but leaves a hidden playing iframe risk on blocks without clips; destroy is
  simpler to reason about.

## R-18 No server persistence, no new dependencies

- **Decision**: No migration, no new table, no new Hex or npm package. Player state never leaves
  the device (FR-017). `mix.lock`, `assets/package-lock.json`, `e2e/package-lock.json`
  unchanged.
- **Rationale**: Principle II/VI.
- **Alternatives rejected**: Persisting last speed per exercise — explicitly out of scope.
