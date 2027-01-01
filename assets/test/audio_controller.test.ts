import {afterEach, beforeEach, describe, expect, it, vi} from "vitest"
import {recordFeatureUse} from "../js/feature_use"
import {createAudioView} from "../js/audio_player/view"
import {closeExplanation} from "../js/pro_tools"
import {AudioController} from "../js/audio_player/controller"
import type {AudioItem} from "../js/audio_player/audio_model"
import {fakeAudioFactory, type FakeAudioOptions} from "./support/fake_audio"

vi.mock("../js/feature_use", () => ({recordFeatureUse: vi.fn()}))

const ITEM: AudioItem = {
  key: "a1",
  url: "https://site.com/track.mp3",
  start: 10,
  end: 40,
  name: "Backing A",
  kind: "backing",
  domain: "site.com",
  loop: false,
}
const OTHER: AudioItem = {...ITEM, key: "a2", url: "https://other.com/b.mp3", start: null, end: null, name: null, domain: "other.com"}

const advance = (ms: number) => vi.advanceTimersByTimeAsync(ms)

function setup(options: FakeAudioOptions = {}, extra: {online?: () => boolean} = {}) {
  const fake = fakeAudioFactory(options)
  const controller = new AudioController({adapter: fake.factory, ...extra})
  return {controller, fake}
}

async function playing(item: AudioItem = ITEM, options: FakeAudioOptions = {}) {
  const ctx = setup(options)
  ctx.controller.select(item, {play: true})
  await advance(500)
  return ctx
}

beforeEach(() => {
  vi.useFakeTimers()
  document.body.innerHTML = ""
  localStorage.clear()
  delete (window as unknown as {__audioPlayerSamples?: unknown}).__audioPlayerSamples
})

afterEach(() => vi.useRealTimers())

describe("P1 cue", () => {
  it("selects the item cued at its start without creating the element or a source", () => {
    const {controller, fake} = setup()
    controller.cue(ITEM)
    expect(controller.state).toMatchObject({item: ITEM, status: "cued", position: 10})
    expect(fake.instances).toHaveLength(0)
  })

  it("cues at 0 without a start", () => {
    const {controller} = setup()
    controller.cue(OTHER)
    expect(controller.state.position).toBe(0)
  })
})

describe("P2 play", () => {
  it("sets the source once, seeks to the start after metadata, then plays", async () => {
    const {controller, fake} = setup()
    controller.cue(ITEM)
    controller.togglePlay()
    expect(controller.state.status).toBe("loading")
    expect(fake.last().sources).toEqual([ITEM.url])
    await advance(500)
    expect(fake.last().calls).toEqual(["setSource", "seek:10", "play"])
    expect(controller.state.status).toBe("playing")
    const position = fake.last().currentTime()
    expect(position).toBeGreaterThanOrEqual(10)
    expect(position).toBeLessThanOrEqual(11)
  })

  it("pause then play resumes without a new source or seek", async () => {
    const {controller, fake} = await playing()
    controller.togglePlay()
    expect(controller.state.status).toBe("paused")
    controller.togglePlay()
    await advance(500)
    expect(controller.state.status).toBe("playing")
    expect(fake.instances).toHaveLength(1)
    expect(fake.last().calls.filter(c => c === "setSource")).toHaveLength(1)
    expect(fake.last().calls.filter(c => c.startsWith("seek"))).toHaveLength(1)
  })
})

describe("P3 interval end", () => {
  it("pauses within 1 s after the end and offers to play again", async () => {
    const {controller, fake} = await playing()
    await advance(31_000)
    expect(controller.state.status).toBe("finished")
    expect(fake.last().calls.at(-1)).toBe("pause")
    expect(fake.last().currentTime()).toBeLessThanOrEqual(41)
    expect(controller.state.position).toBe(40)
  })

  it("plays again from the start", async () => {
    const {controller, fake} = await playing()
    await advance(31_000)
    controller.togglePlay()
    await advance(500)
    expect(controller.state.status).toBe("playing")
    expect(fake.last().calls.filter(c => c === "seek:10")).toHaveLength(2)
  })

  it("samples the start and the finish when measuring", async () => {
    localStorage.setItem("audio-player:measure", "1")
    await playing()
    await advance(31_000)
    const samples = (window as unknown as {__audioPlayerSamples: {event: string; position: number}[]}).__audioPlayerSamples
    expect(samples.map(s => s.event)).toEqual(["start", "finish"])
    expect(samples[0]!.position).toBeGreaterThanOrEqual(10)
    expect(samples[0]!.position).toBeLessThanOrEqual(11)
    expect(samples[1]!.position).toBeGreaterThanOrEqual(40)
    expect(samples[1]!.position).toBeLessThanOrEqual(41)
  })
})

describe("P4 file shorter than the end", () => {
  it("finishes on `ended`", async () => {
    const {controller, fake} = await playing(ITEM, {duration: 25})
    fake.last().events.onEnded()
    expect(controller.state.status).toBe("finished")
    expect(controller.state.position).toBe(25)
  })

  it("plays to the real end of a file without an end", async () => {
    const {controller} = await playing(OTHER, {duration: 20})
    await advance(21_000)
    expect(controller.state.status).toBe("finished")
  })
})

describe("P5 position before the start", () => {
  it("seeks back to the start", async () => {
    const {controller, fake} = await playing()
    fake.last().seek(3)
    await advance(200)
    expect(fake.last().calls.filter(c => c === "seek:10")).toHaveLength(2)
    expect(controller.state.status).toBe("playing")
  })
})

describe("P6 background return", () => {
  it("checks at once when the tab becomes visible past the end", async () => {
    const {controller, fake} = await playing()
    // The poll is throttled in background: the position moves on without a tick.
    fake.last().seek(55)
    Object.defineProperty(document, "visibilityState", {value: "visible", configurable: true})
    document.dispatchEvent(new Event("visibilitychange"))
    expect(controller.state.status).toBe("finished")
  })

  it("a `timeupdate` alone also enforces the end", async () => {
    const {controller, fake} = await playing()
    fake.last().seek(41)
    fake.last().events.onTime()
    expect(controller.state.status).toBe("finished")
  })
})

describe("P7 failure", () => {
  it("fails on the element error", async () => {
    const {controller, fake} = setup({error: true})
    controller.select(ITEM, {play: true})
    await advance(500)
    expect(controller.state.status).toBe("failed")
    expect(fake.last().destroyed).toBe(true)
  })

  it("fails when play() is rejected", async () => {
    const {controller} = setup({rejectPlay: true})
    controller.select(ITEM, {play: true})
    await advance(500)
    expect(controller.state.status).toBe("failed")
  })

  it("fails at once when offline, without creating the element", () => {
    const {controller, fake} = setup({}, {online: () => false})
    controller.select(ITEM, {play: true})
    expect(controller.state.status).toBe("failed")
    expect(fake.instances).toHaveLength(0)
  })

  it("fails when nothing plays within 10 s", async () => {
    const {controller} = setup({playingAfterMs: Infinity})
    controller.select(ITEM, {play: true})
    await advance(9_000)
    expect(controller.state.status).toBe("loading")
    await advance(1_500)
    expect(controller.state.status).toBe("failed")
  })

  it("fails when the factory throws, and retries on the next press", async () => {
    let calls = 0
    const fake = fakeAudioFactory()
    const controller = new AudioController({
      adapter: events => {
        if (++calls === 1) throw new Error("no audio")
        return fake.factory(events)
      },
    })
    controller.select(ITEM, {play: true})
    expect(controller.state.status).toBe("failed")
    controller.togglePlay()
    await advance(500)
    expect(controller.state.status).toBe("playing")
  })
})

describe("P8 selecting another item", () => {
  it("plays the new item from its start and drops the old element", async () => {
    const {controller, fake} = await playing()
    controller.select(OTHER, {play: true})
    await advance(500)
    expect(controller.state.item?.key).toBe("a2")
    expect(controller.state.status).toBe("playing")
    expect(fake.instances).toHaveLength(2)
    expect(fake.instances[0]!.destroyed).toBe(true)
    expect(fake.last().sources).toEqual([OTHER.url])
  })

  it("clears a failure and retries", async () => {
    const {controller} = setup({}, {online: () => false})
    controller.select(ITEM, {play: true})
    expect(controller.state.status).toBe("failed")
    const ok = fakeAudioFactory()
    const retry = new AudioController({adapter: ok.factory})
    retry.select(ITEM, {play: true})
    await advance(500)
    expect(retry.state.status).toBe("playing")
  })
})

describe("P10 stop", () => {
  it("releases the source and returns to an empty state", async () => {
    const {controller, fake} = await playing()
    controller.stop()
    expect(fake.last().destroyed).toBe(true)
    expect(controller.state).toMatchObject({item: null, status: "cued"})
    await advance(60_000)
    expect(controller.state.status).toBe("cued")
  })
})

describe("P12 unsafe link", () => {
  it("never sets a non-https link as the source", () => {
    const {controller, fake} = setup()
    controller.select({...ITEM, url: "javascript:alert(1)"}, {play: true})
    expect(controller.state.status).toBe("failed")
    expect(fake.instances).toHaveLength(0)
  })
})

describe("pause and restart", () => {
  it("pause keeps the item and position", async () => {
    const {controller} = await playing()
    await advance(3000)
    controller.pause()
    expect(controller.state.status).toBe("paused")
    expect(controller.state.position).toBeGreaterThan(12)
  })

  it("back to the interval start while playing", async () => {
    const {controller, fake} = await playing()
    await advance(5000)
    controller.backToStart()
    expect(controller.state.position).toBe(10)
    expect(fake.last().currentTime()).toBeLessThan(11)
  })
})

describe("loop and speed (#70)", () => {
  it("starts with the stored loop flag and setLoop flips it for this play", () => {
    const {controller} = setup()
    controller.cue({...ITEM, loop: true})
    expect(controller.state.loop).toBe(true)
    controller.setLoop(false)
    expect(controller.state.loop).toBe(false)
    controller.cue(ITEM)
    expect(controller.state.loop).toBe(false)
  })

  it("at the interval end a looping item goes back to its start and keeps playing", async () => {
    const ctx = setup()
    ctx.controller.select({...ITEM, loop: true}, {play: true})
    await advance(500)
    expect(ctx.controller.state.status).toBe("playing")

    await advance(31_000)
    expect(ctx.controller.state.status).toBe("playing")
    expect(ctx.fake.last().calls.filter(c => c === "seek:10").length).toBeGreaterThanOrEqual(2)
    expect(ctx.controller.state.position).toBeLessThan(40)
  })

  it("the file end of a looping item without an end restarts it too", async () => {
    const ctx = setup({duration: 20})
    ctx.controller.select({...OTHER, loop: true}, {play: true})
    await advance(500)
    ctx.fake.last().events.onEnded()
    expect(ctx.controller.state.status).toBe("playing")
    expect(ctx.controller.state.position).toBe(0)
    expect(ctx.fake.last().calls.at(-1)).toBe("play")
  })

  it("without loop the end still finishes", async () => {
    const ctx = await playing()
    await advance(31_000)
    expect(ctx.controller.state.status).toBe("finished")
  })

  it("setRate accepts only the clip player speeds and reaches the element", async () => {
    const ctx = await playing()
    ctx.controller.setRate(0.5)
    expect(ctx.controller.state.rate).toBe(0.5)
    expect(ctx.fake.last().rates.at(-1)).toBe(0.5)

    ctx.controller.setRate(2)
    expect(ctx.controller.state.rate).toBe(0.5)
  })

  it("the speed carries to the next element and resetForBlock brings it back to 1", async () => {
    const ctx = await playing()
    ctx.controller.setRate(0.75)
    ctx.controller.select(OTHER, {play: true})
    await advance(500)
    expect(ctx.fake.last().rates).toContain(0.75)

    ctx.controller.resetForBlock()
    expect(ctx.controller.state.rate).toBe(1)
    expect(ctx.fake.last().rates.at(-1)).toBe(1)
  })
})

describe("feature use signals (058)", () => {
  const used = () => vi.mocked(recordFeatureUse).mock.calls.map(call => call[0])

  beforeEach(() => vi.mocked(recordFeatureUse).mockClear())

  it("backing_audio when playback starts, not on cue", async () => {
    const {controller} = setup()
    controller.cue(ITEM)
    expect(used()).toEqual([])
    controller.select(ITEM, {play: true})
    await advance(500)
    expect(used()).toEqual(["backing_audio"])
  })

  it("no speed_control at normal speed", async () => {
    await playing()
    expect(used()).toEqual(["backing_audio"])
  })

  it("speed_control when playback starts at a speed other than 1", async () => {
    const ctx = setup()
    ctx.controller.setRate(0.5)
    expect(used()).toEqual([])
    ctx.controller.select(ITEM, {play: true})
    await advance(500)
    expect(used()).toEqual(["backing_audio", "speed_control"])
  })

  it("speed_control when the speed changes while playing, not while paused or back to 1", async () => {
    const ctx = await playing()
    ctx.controller.setRate(1)
    expect(used()).toEqual(["backing_audio"])
    ctx.controller.setRate(0.75)
    expect(used()).toEqual(["backing_audio", "speed_control"])

    vi.mocked(recordFeatureUse).mockClear()
    ctx.controller.pause()
    ctx.controller.setRate(0.5)
    expect(used()).toEqual([])
  })
})

describe("locked audio speed (Pro)", () => {
  afterEach(() => closeExplanation())

  function view(locked: string[]) {
    const {controller} = setup()
    const audioView = createAudioView(controller, document.body, {waveform: false, locked: new Set(locked)})
    audioView.setItems([ITEM])
    controller.select(ITEM, {play: false})
    return controller
  }
  const byId = (id: string) => document.getElementById(id) as HTMLElement

  it("marks the speed group Pro and keeps the rate at 1 when another option is chosen", () => {
    const controller = view(["audio_speed"])
    expect(byId("practice-audio-pro-tag").textContent).toBe("Pro")
    expect(byId("practice-audio-speeds").getAttribute("data-pro-locked")).toBe("true")
    byId("practice-audio-speed-0_75").click()
    expect(controller.state.rate).toBe(1)
    expect(byId("pro-explanation").dataset.capability).toBe("audio_speed")
  })

  it("leaves play and loop unchanged", () => {
    const controller = view(["audio_speed"])
    byId("practice-audio-play").click()
    expect(controller.state.status).not.toBe("idle")
    expect(document.getElementById("pro-explanation")).toBeNull()
  })

  it("renders no mark and changes the rate as before when nothing is locked", () => {
    const controller = view([])
    expect(document.getElementById("practice-audio-pro-tag")).toBeNull()
    byId("practice-audio-speed-0_75").click()
    expect(controller.state.rate).toBe(0.75)
  })
})
