import {afterEach, beforeEach, describe, expect, it, vi} from "vitest"
import {recordFeatureUse} from "../js/feature_use"
import {ClipController} from "../js/clip_player/controller"
import type {Clip} from "../js/clip_player/clip_model"
import {fakeFactory, type FakeVideoOptions} from "./support/fake_video"

vi.mock("../js/feature_use", () => ({recordFeatureUse: vi.fn()}))

const CLIP: Clip = {key: "c1", videoId: "dQw4w9WgXcQ", start: 135, end: 165, name: "Solo", loop: false}
const OTHER: Clip = {key: "c2", videoId: "abcdefghijk", start: 10, end: 20, name: "Other", loop: true}

const advance = (ms: number) => vi.advanceTimersByTimeAsync(ms)

function setup(options: FakeVideoOptions = {}, extra: {online?: () => boolean; loadTimeoutMs?: number} = {}) {
  const host = document.createElement("div")
  document.body.append(host)
  const fake = fakeFactory(options)
  const controller = new ClipController(host, {adapter: fake.factory, context: "session", ...extra})
  return {controller, fake, host}
}

async function playing(clip: Clip = CLIP, options: FakeVideoOptions = {}) {
  const ctx = setup(options)
  ctx.controller.select(clip, {play: true})
  await advance(100)
  return ctx
}

beforeEach(() => {
  vi.useFakeTimers()
  document.body.innerHTML = ""
  localStorage.clear()
  delete (window as unknown as {__clipPlayerSamples?: unknown}).__clipPlayerSamples
})

afterEach(() => vi.useRealTimers())

describe("start", () => {
  it("1: first playing position is within [start, start + 1]", async () => {
    const {controller, fake} = setup()
    controller.select(CLIP, {play: true})
    expect(controller.state.status).toBe("loading")
    await advance(1000)
    expect(controller.state.status).toBe("playing")
    const position = fake.last().currentTime()
    expect(position).toBeGreaterThanOrEqual(CLIP.start)
    expect(position).toBeLessThanOrEqual(CLIP.start + 1)
    expect(controller.state.position).toBeGreaterThanOrEqual(CLIP.start)
    expect(controller.state.position).toBeLessThanOrEqual(CLIP.start + 1)
  })

  it("cues paused at the start without autoplay", async () => {
    const {controller, fake} = setup()
    controller.select(CLIP, {play: false})
    await advance(100)
    expect(controller.state.status).toBe("ready")
    expect(fake.last().loads).toEqual([{videoId: "dQw4w9WgXcQ", start: 135, end: 165, autoplay: false}])
    controller.togglePlay()
    expect(controller.state.status).toBe("playing")
    expect(fake.last().calls).toContain("seek:135")
  })

  it("resets the loop to the clip's stored value on every select and keeps the rate", async () => {
    const {controller} = await playing(OTHER)
    expect(controller.state.loop).toBe(true)
    controller.setLoop(false)
    controller.setRate(0.5)
    controller.select(OTHER, {play: false})
    expect(controller.state.loop).toBe(true)
    expect(controller.state.rate).toBe(0.5)
    controller.resetForBlock()
    expect(controller.state.rate).toBe(1)
  })
})

describe("end handling", () => {
  it("2: finishes within 1 s of the end and shows the full length", async () => {
    const {controller, fake} = await playing()
    await advance(29_000)
    expect(controller.state.status).toBe("playing")
    await advance(1000)
    expect(controller.state.status).toBe("finished")
    expect(controller.state.position).toBe(165)
    expect(fake.last().calls.at(-1)).toBe("pause")
  })

  it("2: loops back to the start within 1 s of the end", async () => {
    const {controller, fake} = await playing()
    controller.setLoop(true)
    await advance(31_000)
    expect(controller.state.status).toBe("playing")
    expect(fake.last().calls).toContain("seek:135")
    expect(fake.last().currentTime()).toBeLessThan(150)
  })

  it("the end honors a shorter real duration", async () => {
    const {controller} = await playing({...CLIP, start: 60, end: 1200}, {duration: 210})
    await advance(150_000)
    expect(controller.state.status).toBe("finished")
    expect(controller.state.position).toBe(210)
  })

  it("3: an `ended` state is handled immediately", async () => {
    const {controller, fake} = await playing()
    fake.last().events.onState("ended")
    expect(controller.state.status).toBe("finished")
    controller.togglePlay()
    expect(controller.state.status).toBe("playing")
    expect(fake.last().calls).toContain("seek:135")
  })

  it("3: `ended` loops when loop is on", async () => {
    const {controller, fake} = await playing(OTHER)
    fake.last().events.onState("ended")
    expect(controller.state.status).toBe("playing")
    expect(controller.state.position).toBe(10)
  })

  it("a position before the start while playing is sent back", async () => {
    const {fake} = await playing()
    fake.last().seek(100)
    await advance(300)
    expect(fake.last().currentTime()).toBeGreaterThanOrEqual(135)
  })

  it("back to start keeps the status and resets the position", async () => {
    const {controller} = await playing()
    await advance(5000)
    controller.backToStart()
    expect(controller.state.status).toBe("playing")
    expect(controller.state.position).toBe(135)
    controller.pause()
    expect(controller.state.status).toBe("paused")
  })
})

describe("visibility", () => {
  it("4: re-checks synchronously when the tab becomes visible", async () => {
    const {controller, fake} = await playing()
    // A hidden tab throttles timers: the clock moves but the poll never ran.
    vi.setSystemTime(Date.now() + 40_000)
    expect(controller.state.status).toBe("playing")
    Object.defineProperty(document, "visibilityState", {value: "visible", configurable: true})
    document.dispatchEvent(new Event("visibilitychange"))
    expect(controller.state.status).toBe("finished")
    expect(fake.last().calls.at(-1)).toBe("pause")
  })
})

describe("failures", () => {
  it("5: no ready within the timeout fails as load", async () => {
    const {controller} = setup({readyAfterMs: Infinity})
    controller.select(CLIP, {play: true})
    await advance(9_999)
    expect(controller.state.status).toBe("loading")
    await advance(1)
    expect(controller.state).toMatchObject({status: "failed", failure: "load"})
  })

  it("5: offline at select fails at once as offline", async () => {
    const {controller, fake} = setup({}, {online: () => false})
    controller.select(CLIP, {play: true})
    expect(controller.state).toMatchObject({status: "failed", failure: "offline"})
    await advance(100)
    expect(fake.adapters).toHaveLength(0)
  })

  it("6: platform error codes map to the failure kind", async () => {
    for (const [code, kind] of [[2, "load"], [100, "removed"], [101, "embedding"], [150, "embedding"], [5, "load"], [999, "load"]] as const) {
      const {controller} = setup({errorCode: code})
      controller.select(CLIP, {play: true})
      await advance(100)
      expect(controller.state).toMatchObject({status: "failed", failure: kind})
    }
  })

  it("an adapter that cannot be created fails as load", async () => {
    const controller = new ClipController(document.createElement("div"), {
      adapter: () => Promise.reject(new Error("script error")),
      context: "session",
    })
    controller.select(CLIP, {play: true})
    await advance(0)
    expect(controller.state).toMatchObject({status: "failed", failure: "load"})
  })

  it("retry loads again and recovers", async () => {
    let calls = 0
    const fake = fakeFactory()
    const controller = new ClipController(document.createElement("div"), {
      adapter: (host, events) => (++calls === 1 ? Promise.reject(new Error("x")) : fake.factory(host, events)),
      context: "session",
    })
    controller.select(CLIP, {play: false})
    await advance(0)
    expect(controller.state.failure).toBe("load")
    controller.retry()
    await advance(100)
    expect(controller.state.status).toBe("playing")
    expect(controller.state.failure).toBeNull()
  })
})

describe("speed", () => {
  it("7: ignores rates the platform does not offer and re-applies after each load", async () => {
    const {controller, fake} = setup({rates: [0.5, 1]})
    controller.select(CLIP, {play: false})
    await advance(100)
    expect(controller.state.availableRates).toEqual([0.5, 1])
    controller.setRate(0.75)
    expect(controller.state.rate).toBe(1)
    controller.setRate(0.5)
    expect(controller.state.rate).toBe(0.5)
    controller.select(OTHER, {play: false})
    await advance(100)
    expect(fake.last().rate).toBe(0.5)
    expect(controller.state.rate).toBe(0.5)
  })

  it("falls back to 1× when the kept rate is not offered for the next clip", async () => {
    const {controller} = setup({rates: [1]})
    controller.setRate(0.5)
    controller.select(CLIP, {play: false})
    await advance(100)
    expect(controller.state.rate).toBe(1)
  })

  it("slower playback stretches the time to the end", async () => {
    const {controller} = await playing()
    controller.setRate(0.5)
    await advance(30_000)
    expect(controller.state.status).toBe("playing")
    await advance(30_000)
    expect(controller.state.status).toBe("finished")
  })
})

describe("lifecycle", () => {
  it("one adapter is reused across selects; stop destroys it", async () => {
    const {controller, fake} = await playing()
    controller.select(OTHER, {play: true})
    await advance(100)
    expect(fake.adapters).toHaveLength(1)
    expect(fake.last().loads).toHaveLength(2)
    controller.stop()
    expect(fake.last().destroyed).toBe(true)
    expect(controller.state.status).toBe("idle")
    await advance(60_000)
    expect(controller.state.status).toBe("idle")
  })

  it("an adapter created after stop is destroyed", async () => {
    const {controller, fake} = setup()
    controller.select(CLIP, {play: true})
    controller.stop()
    await advance(100)
    expect(fake.adapters.every(a => a.destroyed || a.loads.length === 0)).toBe(true)
    expect(controller.state.status).toBe("idle")
  })

  it("a stale ready of a replaced selection does not start playback", async () => {
    const {controller} = setup()
    controller.select(CLIP, {play: true})
    controller.select(OTHER, {play: false})
    await advance(100)
    expect(controller.state.clip).toBe(OTHER)
    expect(controller.state.status).toBe("ready")
  })
})

describe("isolation", () => {
  it("8: playing never uses fetch", async () => {
    const fetchSpy = vi.fn()
    vi.stubGlobal("fetch", fetchSpy)
    const {controller} = await playing()
    await advance(35_000)
    controller.togglePlay()
    expect(fetchSpy).not.toHaveBeenCalled()
    vi.unstubAllGlobals()
  })

  it("records measurement samples only when opted in", async () => {
    const win = window as unknown as {__clipPlayerSamples?: {event: string}[]}
    await playing()
    await advance(31_000)
    expect(win.__clipPlayerSamples).toBeUndefined()

    localStorage.setItem("clip-player:measure", "1")
    await playing()
    await advance(31_000)
    expect(win.__clipPlayerSamples?.map(s => s.event)).toEqual(["start", "finish"])
  })
})

describe("playback controls (US2)", () => {
  it("loop 2:15–2:45 returns to 2:15 within 1 s of 2:45, repeatedly", async () => {
    const {controller, fake} = await playing()
    controller.setLoop(true)
    for (let round = 0; round < 2; round++) {
      await advance(31_000)
      expect(controller.state.status).toBe("playing")
      const position = fake.last().currentTime()
      expect(position).toBeGreaterThanOrEqual(135)
      expect(position).toBeLessThanOrEqual(139)
    }
  })

  it("loop off stops at the end and Play again restarts from the clip start", async () => {
    const {controller, fake} = await playing()
    await advance(31_000)
    expect(controller.state.status).toBe("finished")
    controller.togglePlay()
    expect(controller.state.status).toBe("playing")
    expect(fake.last().calls.at(-2)).toBe("seek:135")
  })

  it("back to start from finished counts as paused and shows the start", async () => {
    const {controller} = await playing()
    await advance(31_000)
    controller.backToStart()
    expect(controller.state).toMatchObject({status: "paused", position: 135})
  })

  it("back to start while paused stays paused", async () => {
    const {controller, fake} = await playing()
    await advance(5000)
    controller.pause()
    controller.backToStart()
    expect(controller.state).toMatchObject({status: "paused", position: 135})
    expect(fake.last().currentTime()).toBe(135)
  })

  it("a seek past the end follows the end behavior", async () => {
    const {controller, fake} = await playing()
    fake.last().seek(500)
    await advance(300)
    expect(controller.state.status).toBe("finished")

    const looped = await playing()
    looped.controller.setLoop(true)
    looped.fake.last().seek(500)
    await advance(300)
    expect(looped.controller.state.status).toBe("playing")
    expect(looped.fake.last().currentTime()).toBeLessThan(140)
  })

  it("refreshes the position at least once per second", async () => {
    const {controller} = await playing()
    const seen: number[] = []
    controller.onChange = state => seen.push(Math.floor(state.position))
    await advance(3000)
    expect(new Set(seen).size).toBeGreaterThanOrEqual(3)
  })

  it("loop changes are never sent anywhere", async () => {
    const fetchSpy = vi.fn()
    vi.stubGlobal("fetch", fetchSpy)
    const {controller} = await playing()
    controller.setLoop(true)
    controller.setLoop(false)
    expect(fetchSpy).not.toHaveBeenCalled()
    vi.unstubAllGlobals()
  })
})

describe("failures never stall (US5)", () => {
  it("any platform error while offline is an offline failure", async () => {
    let online = true
    const {controller} = setup({errorCode: 150}, {online: () => online})
    controller.select(CLIP, {play: true})
    online = false
    await advance(100)
    expect(controller.state).toMatchObject({status: "failed", failure: "offline"})
  })

  it("removed and embedding codes are distinct; other codes are load failures", async () => {
    for (const [code, kind] of [[100, "removed"], [101, "embedding"], [150, "embedding"]] as const) {
      const {controller} = setup({errorCode: code})
      controller.select(CLIP, {play: true})
      await advance(100)
      expect(controller.state).toMatchObject({status: "failed", failure: kind})
    }
    for (const code of [2, 5, 0, -1]) {
      const {controller} = setup({errorCode: code})
      controller.select(CLIP, {play: true})
      await advance(100)
      expect(controller.state).toMatchObject({status: "failed", failure: "load"})
    }
  })

  it("an adapter factory that throws synchronously fails as load", async () => {
    const controller = new ClipController(document.createElement("div"), {
      adapter: () => {
        throw new Error("boom")
      },
      context: "session",
    })
    controller.select(CLIP, {play: true})
    await advance(0)
    expect(controller.state).toMatchObject({status: "failed", failure: "load"})
  })

  it("an adapter that throws on load fails as load", async () => {
    const {controller, fake} = setup()
    controller.select(CLIP, {play: false})
    await advance(100)
    fake.last().load = () => {
      throw new Error("boom")
    }
    controller.select(OTHER, {play: true})
    await advance(0)
    expect(controller.state).toMatchObject({status: "failed", failure: "load"})
  })

  it("a failure destroys the adapter and retry creates a fresh one", async () => {
    const {controller, fake} = setup({readyAfterMs: Infinity})
    controller.select(CLIP, {play: true})
    await advance(10_000)
    expect(controller.state.status).toBe("failed")
    expect(fake.adapters[0]!.destroyed).toBe(true)
    controller.retry()
    await advance(0)
    expect(controller.state.status).toBe("loading")
    expect(fake.adapters).toHaveLength(2)
  })

  it("a failure is per clip: selecting another clip loads it normally", async () => {
    const {controller} = setup({errorCode: 100})
    controller.select(CLIP, {play: true})
    await advance(100)
    expect(controller.state.status).toBe("failed")
    controller.select(OTHER, {play: true})
    expect(controller.state).toMatchObject({status: "loading", failure: null})
  })

  it("1:00–20:00 on a 3:30 video finishes at 3:30 when loop is off", async () => {
    const {controller} = await playing({...CLIP, start: 60, end: 1200}, {duration: 210, honorEnd: true})
    expect(controller.state.duration).toBe(210)
    await advance(151_000)
    expect(controller.state).toMatchObject({status: "finished", position: 210})
  })

  it("1:00–20:00 on a 3:30 video restarts at 1:00 when loop is on", async () => {
    const {controller} = await playing({...CLIP, start: 60, end: 1200, loop: true}, {duration: 210})
    await advance(151_000)
    expect(controller.state.status).toBe("playing")
    expect(controller.state.position).toBeLessThan(65)
  })
})

describe("cue", () => {
  it("shows the clip as idle without creating the platform player, and play loads it", async () => {
    const fake = fakeFactory()
    const factory = vi.fn(fake.factory)
    const controller = new ClipController(document.createElement("div"), {adapter: factory, context: "preview"})
    const clip = {key: "c1", videoId: "dQw4w9WgXcQ", start: 135, end: 165, name: "Solo", loop: true}
    controller.cue(clip)
    await vi.advanceTimersByTimeAsync(500)
    expect(factory).not.toHaveBeenCalled()
    expect(controller.state).toMatchObject({status: "idle", loop: true, position: 135})
    controller.togglePlay()
    await vi.advanceTimersByTimeAsync(50)
    expect(factory).toHaveBeenCalledTimes(1)
    expect(controller.state.status).not.toBe("idle")
  })
})

describe("feature use signals (058)", () => {
  const used = () => vi.mocked(recordFeatureUse).mock.calls.map(call => call[0])

  beforeEach(() => vi.mocked(recordFeatureUse).mockClear())

  it("records nothing for a clip played at normal speed", async () => {
    await playing()
    expect(used()).toEqual([])
  })

  it("speed_control when the speed changes while playing", async () => {
    const {controller} = await playing()
    controller.setRate(0.5)
    expect(used()).toEqual(["speed_control"])
    controller.setRate(1)
    expect(used()).toEqual(["speed_control"])
  })

  it("speed_control when a clip starts playing at a kept speed other than 1", async () => {
    const {controller} = setup()
    controller.select(CLIP, {play: false})
    await advance(100)
    controller.setRate(0.5)
    expect(used()).toEqual([])
    controller.select(OTHER, {play: true})
    await advance(100)
    expect(used()).toEqual(["speed_control"])
  })

  it("not while only paused or cued", async () => {
    const {controller} = setup()
    controller.select(CLIP, {play: false})
    await advance(100)
    controller.setRate(0.75)
    expect(used()).toEqual([])
  })
})
