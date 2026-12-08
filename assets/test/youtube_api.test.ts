import {afterEach, beforeEach, describe, expect, it, vi} from "vitest"
import {IFRAME_API_URL, loadYouTubeApi, resetYouTubeApi} from "../js/clip_player/youtube_api"

type ApiWindow = Window & {YT?: unknown; onYouTubeIframeAPIReady?: () => void}
const win = window as unknown as ApiWindow

// Scripts are recorded, not attached: happy-dom would really fetch the platform URL.
let injected: HTMLScriptElement[] = []
const scripts = () => injected.filter(s => s.src === IFRAME_API_URL)

beforeEach(() => {
  vi.useFakeTimers()
  injected = []
  vi.spyOn(document.head, "appendChild").mockImplementation(node => {
    injected.push(node as HTMLScriptElement)
    return node
  })
  delete win.YT
  delete win.onYouTubeIframeAPIReady
  resetYouTubeApi()
})

afterEach(() => {
  vi.restoreAllMocks()
  vi.useRealTimers()
})

describe("loadYouTubeApi", () => {
  it("loads nothing at import", () => {
    expect(scripts()).toHaveLength(0)
  })

  it("injects the script once for concurrent callers and resolves on ready", async () => {
    const a = loadYouTubeApi()
    const b = loadYouTubeApi()
    expect(scripts()).toHaveLength(1)
    const yt = {Player: class {}}
    win.YT = yt
    win.onYouTubeIframeAPIReady!()
    await expect(a).resolves.toBe(yt)
    await expect(b).resolves.toBe(yt)
    await loadYouTubeApi()
    expect(scripts()).toHaveLength(1)
  })

  it("chains a pre-existing onYouTubeIframeAPIReady", async () => {
    const previous = vi.fn()
    win.onYouTubeIframeAPIReady = previous
    const p = loadYouTubeApi()
    win.YT = {Player: class {}}
    win.onYouTubeIframeAPIReady!()
    await p
    expect(previous).toHaveBeenCalledTimes(1)
  })

  it("rejects on a script error and allows a retry after reset", async () => {
    const p = loadYouTubeApi()
    const failed = expect(p).rejects.toThrow("script error")
    scripts()[0].dispatchEvent(new Event("error"))
    await failed
    resetYouTubeApi()
    injected = []
    void loadYouTubeApi().catch(() => undefined)
    expect(scripts()).toHaveLength(1)
  })

  it("rejects after the 10 s timeout", async () => {
    const p = loadYouTubeApi()
    const failed = expect(p).rejects.toThrow("timeout")
    await vi.advanceTimersByTimeAsync(10_000)
    await failed
  })

  it("re-injects after a failure without an explicit reset", async () => {
    const first = loadYouTubeApi()
    const failed = expect(first).rejects.toThrow()
    await vi.advanceTimersByTimeAsync(10_000)
    await failed
    injected = []
    void loadYouTubeApi().catch(() => undefined)
    expect(scripts()).toHaveLength(1)
  })

  it("resolves immediately when the namespace already exists", async () => {
    const yt = {Player: class {}}
    win.YT = yt
    await expect(loadYouTubeApi()).resolves.toBe(yt)
    expect(scripts()).toHaveLength(0)
  })
})
