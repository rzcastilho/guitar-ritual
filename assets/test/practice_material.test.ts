import {afterEach, beforeEach, describe, expect, it, vi} from "vitest"
import en from "../js/i18n/locales/en.json"
import ptBR from "../js/i18n/locales/pt-BR.json"
import {registerLocale} from "../js/i18n/catalog"
import type {Clip} from "../js/clip_player/clip_model"
import {Material} from "../js/practice/material"
import type {PracticeBlock} from "../js/practice/session"
import {fakeFactory, type FakeVideoOptions} from "./support/fake_video"

const CLIPS: Clip[] = [
  {key: "c1", videoId: "dQw4w9WgXcQ", start: 135, end: 165, name: "Solo intro", loop: true},
  {key: "c2", videoId: "abcdefghijk", start: 10, end: 70, name: "Verse", loop: false},
]

function block(id: string, clips: Clip[]): PracticeBlock {
  return {id, position: 0, durationMinutes: 10, notes: null, tools: [], exerciseName: id, category: "technique", instructions: null, clips, tablature: null, exerciseId: null, startBpm: null, targetBpm: null}
}

const TAB = {tuning: "standard" as const, signature: "4/4" as const, measures: 1, notes: [[2, 1, 3, null]] as [number, number, number | "x", null][]}
const withTab = (id: string, clips: Clip[] = [], tablature: PracticeBlock["tablature"] = TAB): PracticeBlock => ({
  ...block(id, clips),
  tablature,
})

const $ = (selector: string) =>
  (selector.startsWith("#") && !selector.includes(" ")
    ? document.getElementById(selector.slice(1))
    : document.querySelector(selector.replace(/#([\w-]+\.\d+)/, '[id="$1"]'))) as HTMLElement | null
const text = (selector: string) => $(selector)?.textContent ?? ""
const flush = () => vi.advanceTimersByTimeAsync(100)

function setup(options: FakeVideoOptions = {}) {
  const fake = fakeFactory(options)
  const material = new Material({adapter: fake.factory})
  document.body.append(material.el)
  return {material, fake}
}

beforeEach(() => {
  vi.useFakeTimers()
  document.body.innerHTML = ""
  document.documentElement.lang = "pt-BR"
  registerLocale("pt-BR", ptBR as never)
  registerLocale("en", en as never)
})

afterEach(() => {
  vi.useRealTimers()
})

describe("card and layout", () => {
  it("is a card with an h2 heading and the design-layout player", () => {
    const {material} = setup()
    material.focus(block("a", CLIPS))
    expect($("#practice-material")!.classList.contains("card")).toBe(true)
    expect($("#practice-material-heading")!.tagName).toBe("H2")
    expect($("#practice-player")!.classList.contains("clip-player-design")).toBe(true)
    expect($("#practice-player-play")!.classList.contains("clip-media-button")).toBe(true)
    expect($("#practice-clip-c1")!.classList.contains("clip-pick")).toBe(true)
  })
})

describe("visibility", () => {
  it("is hidden until a block with clips is focused, and for blocks without clips", () => {
    const {material} = setup()
    expect($("#practice-material")!.hidden).toBe(true)
    material.focus(block("a", []))
    expect($("#practice-material")!.hidden).toBe(true)
    material.focus(undefined)
    expect($("#practice-material")!.hidden).toBe(true)
  })

  it("shows the clip list and cues the first clip paused", async () => {
    const {material, fake} = setup()
    material.focus(block("a", CLIPS))
    await flush()
    expect($("#practice-material")!.hidden).toBe(false)
    expect(document.querySelectorAll("#practice-clips button")).toHaveLength(2)
    expect(fake.last().loads).toEqual([{videoId: "dQw4w9WgXcQ", start: 135, end: 165, autoplay: false}])
    expect($("#practice-player")!.dataset.status).toBe("ready")
    expect(fake.last().calls).not.toContain("play")
  })

  it("hide() stops the player and hides the section", async () => {
    const {material, fake} = setup()
    material.focus(block("a", CLIPS))
    await flush()
    material.hide()
    expect($("#practice-material")!.hidden).toBe(true)
    expect(fake.last().destroyed).toBe(true)
  })
})

describe("clip list", () => {
  it("shows only name and interval, and marks the selected clip with aria-current", async () => {
    const {material} = setup()
    material.focus(block("a", CLIPS))
    await flush()
    const first = $("#practice-clip-c1")!
    expect(first.querySelector(".clip-pick-name")!.textContent).toBe("Solo intro")
    expect(first.querySelector(".clip-pick-interval")!.textContent).toBe("2:15–2:45")
    expect(first.querySelector(".clip-pick-duration")).toBeNull()
    expect(first.querySelector(".clip-pick-selected")).toBeNull()
    expect(Array.from(first.children).map(node => node.className)).toEqual(["clip-pick-name", "clip-pick-interval"])
    expect(first.getAttribute("aria-current")).toBe("true")
    expect($("#practice-clip-c2")!.getAttribute("aria-current")).toBeNull()
  })

  it("picking another clip selects it and plays it from its own start", async () => {
    const {material, fake} = setup()
    material.focus(block("a", CLIPS))
    await flush()
    $("#practice-clip-c2")!.click()
    await flush()
    expect(fake.last().loads.at(-1)).toEqual({videoId: "abcdefghijk", start: 10, end: 70, autoplay: true})
    expect($("#practice-player")!.dataset.status).toBe("playing")
    expect($("#practice-clip-c2")!.getAttribute("aria-current")).toBe("true")
    expect($("#practice-clip-c1")!.getAttribute("aria-current")).toBeNull()
    expect(text("#practice-player-title")).toBe("Verse")
  })

  it("picking the selected clip changes nothing", async () => {
    const {material, fake} = setup()
    material.focus(block("a", CLIPS))
    await flush()
    const loads = fake.last().loads.length
    $("#practice-clip-c1")!.click()
    await flush()
    expect(fake.last().loads).toHaveLength(loads)
    expect($("#practice-player")!.dataset.status).toBe("ready")
  })

  it("renders clip names literally", async () => {
    const {material} = setup()
    material.focus(block("a", [{...CLIPS[0]!, name: "<img src=x onerror=alert(1)>"}]))
    await flush()
    expect(document.querySelector("#practice-clips img")).toBeNull()
    expect(text("#practice-clip-c1 .clip-pick-name")).toBe("<img src=x onerror=alert(1)>")
  })
})

describe("block focus", () => {
  it("refocusing the same block keeps the player untouched", async () => {
    const {material, fake} = setup()
    const b = block("a", CLIPS)
    material.focus(b)
    await flush()
    $("#practice-clip-c2")!.click()
    await flush()
    material.focus(b)
    await flush()
    expect(fake.adapters).toHaveLength(1)
    expect($("#practice-clip-c2")!.getAttribute("aria-current")).toBe("true")
  })

  it("changing block stops playback, cues its first clip, resets speed and loop", async () => {
    const {material, fake} = setup()
    material.focus(block("a", CLIPS))
    await flush()
    $("#practice-player-speed-0.5")!.click()
    $("#practice-player-loop")!.click()
    $("#practice-clip-c2")!.click()
    await flush()
    const previous = fake.last()

    material.focus(block("b", [CLIPS[0]!]))
    await flush()
    expect(previous.destroyed).toBe(true)
    expect(fake.last().loads).toEqual([{videoId: "dQw4w9WgXcQ", start: 135, end: 165, autoplay: false}])
    expect($("#practice-player")!.dataset.status).toBe("ready")
    expect($("#practice-player-speed-1")!.getAttribute("aria-pressed")).toBe("true")
    expect($("#practice-player-loop")!.getAttribute("aria-pressed")).toBe("true")
  })

  it("pause() pauses a playing clip", async () => {
    const {material} = setup()
    material.focus(block("a", CLIPS))
    await flush()
    $("#practice-clip-c2")!.click()
    await flush()
    material.pause()
    expect($("#practice-player")!.dataset.status).toBe("paused")
  })
})

describe("platform API", () => {
  it("is not requested before a block with clips is focused", async () => {
    const {material, fake} = setup()
    material.focus(block("a", []))
    await flush()
    expect(fake.adapters).toHaveLength(0)
  })

  it("a player that never loads does not throw", async () => {
    const {material} = setup({readyAfterMs: Infinity})
    expect(() => material.focus(block("a", CLIPS))).not.toThrow()
    await vi.advanceTimersByTimeAsync(11_000)
    expect($("#practice-player")!.dataset.status).toBe("failed")
  })
})

describe("playback controls (US2)", () => {
  async function focused(options: FakeVideoOptions = {}) {
    const ctx = setup(options)
    ctx.material.focus(block("a", CLIPS))
    await flush()
    return ctx
  }

  it("loop override is reset on re-select and kept off the clip definition", async () => {
    await focused()
    const loop = $("#practice-player-loop")!
    expect(loop.getAttribute("aria-pressed")).toBe("true")
    loop.click()
    expect(loop.getAttribute("aria-pressed")).toBe("false")
    $("#practice-clip-c2")!.click()
    await flush()
    expect(loop.getAttribute("aria-pressed")).toBe("false")
    CLIPS[0]!.loop = true
  })

  it("the speed is kept across clip switches within a block and reset on the next block", async () => {
    const {material, fake} = await focused()
    $("#practice-player-speed-0.5")!.click()
    $("#practice-clip-c2")!.click()
    await flush()
    expect($("#practice-player-speed-0.5")!.getAttribute("aria-pressed")).toBe("true")
    expect(fake.last().rate).toBe(0.5)
    material.focus(block("b", CLIPS))
    await flush()
    expect($("#practice-player-speed-1")!.getAttribute("aria-pressed")).toBe("true")
    expect(fake.last().rate).toBe(1)
  })

  it("a speed the platform does not offer is disabled and labeled", async () => {
    await focused({rates: [0.5, 1]})
    const unavailable = $("#practice-player-speed-0.75")!
    expect(unavailable.getAttribute("aria-disabled")).toBe("true")
    expect(unavailable.querySelector(".sr-only")).not.toBeNull()
    unavailable.click()
    expect($("#practice-player-speed-1")!.getAttribute("aria-pressed")).toBe("true")
    expect($("#practice-player-speed-0.5")!.getAttribute("aria-disabled")).toBeNull()
  })

  it("play/pause label and position text follow playback", async () => {
    await focused()
    const play = $("#practice-player-play")!
    const before = play.textContent
    play.click()
    expect(play.textContent).not.toBe(before)
    expect(text("#practice-player-elapsed")).toContain("0:00")
    await vi.advanceTimersByTimeAsync(12_000)
    expect(text("#practice-player-elapsed")).toContain("0:12")
    expect(text("#practice-player-length")).toContain("0:30")
    expect($("#practice-player-position")).toBeNull()
    expect($("#practice-player-progress")!.getAttribute("value")).toBe("12")
    play.click()
    expect($("#practice-player")!.dataset.status).toBe("paused")
    expect(play.textContent).toBe(before)
  })

  it("back to start shows 0:00 and keeps playing", async () => {
    await focused()
    $("#practice-player-play")!.click()
    await vi.advanceTimersByTimeAsync(12_000)
    $("#practice-player-restart")!.click()
    expect($("#practice-player")!.dataset.status).toBe("playing")
    expect(text("#practice-player-elapsed")).toContain("0:00")
  })

  it("the end shows Play again", async () => {
    await focused()
    $("#practice-player-loop")!.click()
    $("#practice-player-play")!.click()
    await vi.advanceTimersByTimeAsync(31_000)
    expect($("#practice-player")!.dataset.status).toBe("finished")
    expect(text("#practice-player-play")).toBe(
      (ptBR as unknown as Record<string, string>)["clip_player.play_again"],
    )
  })

  it("announces changes in the status region", async () => {
    await focused()
    const status = $("#practice-player-status")!
    expect(status.getAttribute("role")).toBe("status")
    $("#practice-player-loop")!.click()
    const loopOff = status.textContent
    expect(loopOff).not.toBe("")
    $("#practice-player-loop")!.click()
    expect(status.textContent).not.toBe(loopOff)
    $("#practice-player-speed-0.5")!.click()
    expect(status.textContent).toContain("0.5")
    $("#practice-player-play")!.click()
    const playing = status.textContent
    $("#practice-player-play")!.click()
    expect(status.textContent).not.toBe(playing)
  })
})

describe("failures (US5)", () => {
  it("an unavailable video shows the unavailable text, no retry, and keeps the other clips selectable", async () => {
    const {material} = setup({errorCode: 100})
    material.focus(block("a", CLIPS))
    await flush()
    expect($("#practice-player")!.dataset.status).toBe("failed")
    expect(text("#practice-player-failure-text")).toBe((ptBR as Record<string, string>)["media.video.reason.removed"])
    expect($("#practice-player-retry")!.hidden).toBe(true)
    expect(text("#practice-player-failure-text")).not.toMatch(/\b(100|101|150)\b/)
    const second = $("#practice-clip-c2")!
    expect(second.getAttribute("aria-disabled")).toBeNull()
    second.click()
    expect($("#practice-player-title")!.textContent).toBe("Verse")
    expect($("#practice-player")!.dataset.status).toBe("loading")
  })

  it("a player that never loads shows the load text with Try again, then retries", async () => {
    const {material, fake} = setup({readyAfterMs: Infinity})
    material.focus(block("a", CLIPS))
    await vi.advanceTimersByTimeAsync(10_000)
    expect($("#practice-player")!.dataset.status).toBe("failed")
    expect(text("#practice-player-failure-text")).toBe((ptBR as Record<string, string>)["media.video.reason.load"])
    expect($("#practice-player-retry")!.hidden).toBe(false)
    $("#practice-player-retry")!.click()
    await vi.advanceTimersByTimeAsync(0)
    expect($("#practice-player")!.dataset.status).toBe("loading")
    expect(fake.adapters).toHaveLength(2)
  })

  it("an adapter factory that throws never throws out of focus, pick or pause", async () => {
    const material = new Material({
      adapter: () => {
        throw new Error("boom")
      },
    })
    document.body.append(material.el)
    expect(() => material.focus(block("a", CLIPS))).not.toThrow()
    await flush()
    expect($("#practice-player")!.dataset.status).toBe("failed")
    expect(() => $("#practice-clip-c2")!.click()).not.toThrow()
    expect(() => material.pause()).not.toThrow()
    expect(() => material.hide()).not.toThrow()
  })

  it("offline focus fails at once without waiting", () => {
    const material = new Material({adapter: fakeFactory().factory, online: () => false})
    document.body.append(material.el)
    material.focus(block("a", CLIPS))
    expect($("#practice-player")!.dataset.status).toBe("failed")
    expect($("#practice-player-retry")!.hidden).toBe(true)
  })
})

describe("tablature", () => {
  it("shows the section with the staff when the block has tablature and no clips", () => {
    const {material} = setup()
    material.focus(withTab("a"))
    expect($("#practice-material")!.hidden).toBe(false)
    expect($("#practice-tablature")).not.toBeNull()
    expect($("#practice-clips")!.hidden).toBe(true)
    expect($("#practice-player")!.hidden).toBe(true)
  })

  it("shows the staff and the clips together", () => {
    const {material} = setup()
    material.focus(withTab("a", CLIPS))
    expect($("#practice-tablature")).not.toBeNull()
    expect($("#practice-clips")!.hidden).toBe(false)
    expect($("#practice-player")!.hidden).toBe(false)
  })

  it("hides the staff when tablature is null or the key is missing", () => {
    const {material} = setup()
    material.focus(withTab("a", CLIPS, null))
    expect($("#practice-tablature")).toBeNull()
    const legacy = block("b", CLIPS) as Partial<PracticeBlock>
    delete legacy.tablature
    material.focus(legacy as PracticeBlock)
    expect($("#practice-tablature")).toBeNull()
    expect($("#practice-material")!.hidden).toBe(false)
  })

  it("hides the section with neither clips nor tablature", () => {
    const {material} = setup()
    material.focus(withTab("a"))
    material.focus(block("b", []))
    expect($("#practice-material")!.hidden).toBe(true)
  })

  it("does not rebuild when the focused block is unchanged", () => {
    const {material} = setup()
    material.focus(withTab("a"))
    const first = $("#practice-tablature")
    material.focus(withTab("a"))
    expect($("#practice-tablature")).toBe(first)
    material.focus(withTab("b"))
    expect($("#practice-tablature")).not.toBe(first)
  })

  it("a malformed tablature never throws out of focus", () => {
    const {material} = setup()
    const broken = {signature: "4/4", measures: 1, notes: null} as unknown as PracticeBlock["tablature"]
    expect(() => material.focus(withTab("a", CLIPS, broken))).not.toThrow()
    expect($("#practice-tablature")).toBeNull()
    expect($("#practice-clips")!.hidden).toBe(false)
  })
})
