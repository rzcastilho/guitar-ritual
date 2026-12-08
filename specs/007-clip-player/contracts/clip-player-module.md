# Contract: Client clip player module (007)

TypeScript modules under `assets/js/clip_player/`, shared by the practice engine and the editor
preview. Interfaces are normative for tests; bodies are implementation.

## `youtube_api.ts`

```ts
export const IFRAME_API_URL = "https://www.youtube.com/iframe_api"
/** Injects the script once; resolves window.YT; rejects on script error or after timeoutMs. */
export function loadYouTubeApi(opts?: {timeoutMs?: number /* 10_000 */; doc?: Document}): Promise<YTNamespace>
/** Test hook: forget a failed/finished load so "Try again" re-injects. */
export function resetYouTubeApi(): void
```

- Never called during module import; first call happens from `ClipController.select()`.
- Chains a pre-existing `window.onYouTubeIframeAPIReady`.

## `clip_model.ts` (pure)

```ts
export type Clip = {key: string; videoId: string; start: number; end: number; name: string; loop: boolean}
export type Status = "idle" | "loading" | "ready" | "playing" | "paused" | "finished" | "failed"
export const SPEEDS = [0.5, 0.75, 1] as const
export function effectiveEnd(clip: Clip, duration: number | null): number
export function clipLength(clip: Clip, duration: number | null): number
export function elapsed(position: number, clip: Clip, duration: number | null): number   // clamped
export function decide(status: Status, position: number, clip: Clip, duration: number | null, loop: boolean):
  "none" | "loop" | "finish" | "to_start"
export function formatClipTime(seconds: number): string            // 12 → "0:12", 135 → "2:15"
export function watchUrl(videoId: string, start: number): string | null  // null if id invalid
export function failureOf(errorCode: number): "unavailable" | "load" // 2,100,101,150 → unavailable
```

Acceptance table (Vitest):

| Input | Expected |
|---|---|
| clip 135–165, position 147 | `elapsed` 12, display `0:12 / 0:30` |
| clip 135–165 playing, position 165, loop on | `decide` → `loop` |
| clip 135–165 playing, position 165.2, loop off | `finish` |
| clip 60–1200, duration 210, position 210 | `effectiveEnd` 210, `finish`/`loop` |
| clip 135–165 playing, position 100 | `to_start` |
| clip 135–165 paused, position 100 | `none` |
| `watchUrl("dQw4w9WgXcQ", 135)` | `https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=135s` |
| `watchUrl("bad id", 0)` | `null` |

## `controller.ts`

```ts
export interface VideoAdapter {
  load(videoId: string, start: number, end: number, autoplay: boolean): void
  play(): void; pause(): void; seek(seconds: number): void
  currentTime(): number; duration(): number | null
  availableRates(): number[]; setRate(rate: number): void
  destroy(): void
}
export type AdapterEvents = {
  onReady(): void
  onState(state: "playing" | "paused" | "ended" | "buffering" | "cued"): void
  onError(code: number): void
}
export type AdapterFactory = (host: HTMLElement, events: AdapterEvents) => Promise<VideoAdapter>

export class ClipController {
  constructor(root: HTMLElement, deps: {
    adapter: AdapterFactory          // youtubeAdapter in production, FakeVideo in tests
    clock?: Clock                    // practice/timer.ts Clock + setInterval/setTimeout
    online?: () => boolean
    loadTimeoutMs?: number           // 10_000
    pollMs?: number                  // 250
    context: "session" | "preview"   // only changes ids/labels prefix
  })
  select(clip: Clip, opts: {play: boolean}): void   // resets loop to clip.loop; keeps rate
  resetForBlock(): void                             // rate := 1
  togglePlay(): void; backToStart(): void; setLoop(on: boolean): void; setRate(r: number): void
  retry(): void
  pause(): void                                     // open on YouTube, pagehide
  stop(): void                                      // destroy adapter, status idle
  readonly state: Readonly<PlaybackState>          // data-model.md § 3
  onChange?: (state: PlaybackState) => void
}
```

Behavioral guarantees (all verified with `FakeVideo` + fake clock):

1. `select(c, {play: true})` → first reported position while `playing` is within `[c.start, c.start + 1]`.
2. While visible and `playing`, an end at `effectiveEnd` is handled no later than 1 s after it
   (poll 250 ms); loop seeks to `start`, finish pauses with `elapsed = length`.
3. `ended` adapter state → same end handling immediately.
4. `visibilitychange` to visible → `decide()` evaluated synchronously.
5. Loading longer than `loadTimeoutMs`, or `online() === false` at select → `failed` / `load`.
6. Error codes per `failureOf`.
7. `setRate` is ignored for rates not in `availableRates()`; rate re-applied after each `load`.
8. No method performs network I/O other than the adapter's own; nothing calls `pushEvent` or `fetch`.

## `view.ts`

Renders and updates the DOM of [ui-clip-player.md](./ui-clip-player.md) from `PlaybackState`;
uses `textContent` only for clip names; strings via `t()`.

## `youtube_adapter.ts`

`youtubeAdapter: AdapterFactory` over `new YT.Player(host, {host: "https://www.youtube-nocookie.com",
videoId, playerVars: {playsinline: 1, rel: 0, controls: 1, start, end, origin}, events})`; `load`
uses `cueVideoById`/`loadVideoById({videoId, startSeconds, endSeconds})`; maps
`YT.PlayerState` → `onState`.

## Consumers

- `assets/js/practice/material.ts` — `Material` class used by `Engine` (focus/hide/pause/destroy).
- `assets/js/clip_preview.ts` — `ClipPreview` LiveView hook registered in `app.ts`.
