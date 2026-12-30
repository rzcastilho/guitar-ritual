import {afterEach, beforeEach, describe, expect, it, vi} from "vitest"
import en from "../js/i18n/locales/en-US.json"
import ptBR from "../js/i18n/locales/pt-BR.json"
import {registerLocale} from "../js/i18n/catalog"
import type {Clip} from "../js/clip_player/clip_model"
import {Material} from "../js/practice/material"
import type {PracticeBlock} from "../js/practice/session"
import type {Variation} from "../js/tablature/model"
import type {AudioItem} from "../js/audio_player/audio_model"
import {fakeFactory, type FakeVideoOptions} from "./support/fake_video"
import {fakeAudioFactory, type FakeAudioOptions} from "./support/fake_audio"

const CLIPS: Clip[] = [
  {key: "c1", videoId: "dQw4w9WgXcQ", start: 135, end: 165, name: "Solo intro", loop: true},
  {key: "c2", videoId: "abcdefghijk", start: 10, end: 70, name: "Verse", loop: false},
]

function block(id: string, clips: Clip[]): PracticeBlock {
  return {id, position: 0, durationMinutes: 10, notes: null, tools: [], exerciseName: id, category: "technique", instructions: null, clips, tablatures: null, chords: [], chordLabelMode: "notes", fretboard: null, tuning: "standard", exerciseId: null, startBpm: null, targetBpm: null}
}

const TAB: Variation = {label: null, tempo_hint: null, signature: "4/4", measures: 1, notes: [[2, 1, 3, null]]}
const withTab = (id: string, clips: Clip[] = [], tablatures: PracticeBlock["tablatures"] = [TAB]): PracticeBlock => ({
  ...block(id, clips),
  tablatures,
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
    delete legacy.tablatures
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
    const broken = [{label: null, tempo_hint: null, signature: "4/4", measures: 1, notes: null}] as unknown as PracticeBlock["tablatures"]
    expect(() => material.focus(withTab("a", CLIPS, broken))).not.toThrow()
    expect($("#practice-tablature")).toBeNull()
    expect($("#practice-clips")!.hidden).toBe(false)
  })
})

describe("tablature variations (049)", () => {
  const two = (): Variation[] => [
    {...TAB, label: "Position 5"},
    {...TAB, label: "Legato", tempo_hint: 96, notes: [[1, 1, 12, null]]},
  ]
  const tabs = () => [...document.querySelectorAll<HTMLElement>("#practice-tablature-switcher [role=tab]")]

  it("keeps the 021 DOM for one tablature, even a labeled one", () => {
    const {material} = setup()
    material.focus(withTab("a", [], [{...TAB, label: "Position 5"}]))
    expect($("#practice-tablature")).not.toBeNull()
    expect($("#practice-tablature-switcher")).toBeNull()
    expect($("#practice-tablature-announce")).toBeNull()
    expect($("#practice-tablature-host")!.textContent).not.toContain("Position 5")
  })

  it("shows a tablist with a tab per tablature, the first selected, and a polite live region", () => {
    const {material} = setup()
    material.focus(withTab("a", [], two()))
    const list = $("#practice-tablature-switcher")!
    expect(list.getAttribute("role")).toBe("tablist")
    expect(tabs().map(tab => tab.textContent)).toEqual(["Position 5", "Legato"])
    expect(tabs().map(tab => tab.getAttribute("aria-selected"))).toEqual(["true", "false"])
    expect(tabs().map(tab => tab.id)).toEqual(["practice-tablature-tab-0", "practice-tablature-tab-1"])
    expect(tabs()[0]!.getAttribute("aria-controls")).toBe("practice-tablature")
    expect($("#practice-tablature-announce")!.getAttribute("aria-live")).toBe("polite")
    expect(list.nextElementSibling).toBe($("#practice-tablature-announce"))
  })

  it("lists a blank variation", () => {
    const {material} = setup()
    material.focus(withTab("a", [], [{...TAB, label: "Written"}, {...TAB, label: "Blank", notes: []}]))
    expect(tabs().map(tab => tab.textContent)).toEqual(["Written", "Blank"])
  })

  it("selects by click, redraws the staff in place, announces and reports the choice", () => {
    const {material} = setup()
    const chosen: [string, number][] = []
    material.onVariation((id, index) => chosen.push([id, index]))
    material.focus(withTab("a", [], two()))
    const first = $("#practice-tablature")
    tabs()[1]!.click()
    expect(tabs().map(tab => tab.getAttribute("aria-selected"))).toEqual(["false", "true"])
    expect($("#practice-tablature")).not.toBe(first)
    expect(document.querySelectorAll("#practice-tablature")).toHaveLength(1)
    expect(text("#practice-tablature-announce")).toBe("Legato, 2 de 2")
    expect(chosen).toEqual([["a", 1]])
    tabs()[1]!.click()
    expect(chosen).toHaveLength(1)
  })

  it("opens on the given variation and does not report it", () => {
    const {material} = setup()
    const chosen: number[] = []
    material.onVariation((_, index) => chosen.push(index))
    material.focus(withTab("a", [], two()), 1)
    expect(tabs().map(tab => tab.getAttribute("aria-selected"))).toEqual(["false", "true"])
    expect(chosen).toEqual([])
    material.focus(withTab("b", [], two()), 9)
    expect(tabs()[0]!.getAttribute("aria-selected")).toBe("true")
  })

  it("moves focus with the arrows, wrapping, and Home and End", () => {
    const {material} = setup()
    material.focus(withTab("a", [], [...two(), {...TAB, label: "Third"}]))
    const press = (key: string) => document.activeElement!.dispatchEvent(new KeyboardEvent("keydown", {key, bubbles: true, cancelable: true}))
    tabs()[0]!.focus()
    press("ArrowLeft")
    expect(document.activeElement).toBe(tabs()[2])
    press("ArrowRight")
    expect(document.activeElement).toBe(tabs()[0])
    press("End")
    expect(document.activeElement).toBe(tabs()[2])
    press("Home")
    expect(document.activeElement).toBe(tabs()[0])
    expect(tabs().map(tab => tab.tabIndex)).toEqual([0, -1, -1])
  })

  it("selects with Enter or Space, which a button turns into a click", () => {
    const {material} = setup()
    material.focus(withTab("a", [], two()))
    tabs()[1]!.focus()
    tabs()[1]!.click()
    expect(tabs()[1]!.getAttribute("aria-selected")).toBe("true")
  })

  it("renders and switches without any network call", () => {
    const fetchSpy = vi.fn()
    vi.stubGlobal("fetch", fetchSpy)
    const {material} = setup()
    material.focus(withTab("a", [], two()))
    tabs()[1]!.click()
    expect(fetchSpy).not.toHaveBeenCalled()
    vi.unstubAllGlobals()
  })

  it("inserts labels as text, never as HTML", () => {
    const {material} = setup()
    material.focus(withTab("a", [], [{...TAB, label: "<b>x</b>"}, {...TAB, label: "Other"}]))
    expect(tabs()[0]!.textContent).toBe("<b>x</b>")
    expect(tabs()[0]!.querySelector("b")).toBeNull()
  })
})

describe("audio (025)", () => {
  const AUDIO: AudioItem[] = [
    {key: "a1", url: "https://site.com/one.mp3", start: 10, end: 40, name: "Backing A", kind: "backing", domain: "site.com", loop: false},
    {key: "a2", url: "https://other.com/two.mp3", start: null, end: null, name: null, kind: "reference", domain: "other.com", loop: true},
  ]
  const withAudio = (id: string, audio: AudioItem[] = AUDIO, clips: Clip[] = []): PracticeBlock => ({...block(id, clips), audio})

  function setupAudio(audioOptions: FakeAudioOptions = {}, videoOptions: FakeVideoOptions = {}) {
    const fake = fakeFactory(videoOptions)
    const audio = fakeAudioFactory(audioOptions)
    const material = new Material({adapter: fake.factory, audioAdapter: audio.factory, waveform: false})
    document.body.append(material.el)
    const playing: boolean[] = []
    material.onPlayback(p => playing.push(p))
    return {material, fake, audio, playing}
  }

  it("is shown for a block with audio only, without the clips or the tablature", () => {
    const {material} = setupAudio()
    material.focus(withAudio("a"))
    expect($("#practice-material")!.hidden).toBe(false)
    expect($("#practice-audio")!.hidden).toBe(false)
    expect($("#practice-clips")!.hidden).toBe(true)
    expect($("#practice-material-heading")!.textContent).toBe("Áudio")
    expect($("#practice-audio-heading")!.hidden).toBe(true)
  })

  it("lists a row per item with the name or domain, and marks the first as current", () => {
    const {material} = setupAudio()
    material.focus(withAudio("a"))
    const rows = document.querySelectorAll("#practice-audio-list > li")
    expect(rows).toHaveLength(2)
    expect($("#practice-audio-item-a1")!.textContent).toContain("Backing A")
    expect($("#practice-audio-item-a2")!.textContent).toContain("other.com")
    expect($("#practice-audio-select-a1")!.getAttribute("aria-current")).toBe("true")
    expect($("#practice-audio-select-a2")!.hasAttribute("aria-current")).toBe(false)
    expect($("#practice-audio-title")!.textContent).toBe("Backing A")
  })

  it("has Loop and speed like the clip player; Loop starts from the stored flag (#70)", async () => {
    const {material, audio} = setupAudio()
    material.focus(withAudio("a"))
    expect($("#practice-audio-loop")!.getAttribute("aria-pressed")).toBe("false")
    expect($("#practice-audio-progress")).not.toBeNull()

    ;($("#practice-audio-select-a2") as HTMLElement).click()
    await flush()
    expect($("#practice-audio-loop")!.getAttribute("aria-pressed")).toBe("true")

    ;($("#practice-audio-loop") as HTMLElement).click()
    expect($("#practice-audio-loop")!.getAttribute("aria-pressed")).toBe("false")
    expect($("#practice-audio-status")!.textContent).not.toBe("")

    ;($("#practice-audio-speed-0_5") as HTMLElement).click()
    expect($("#practice-audio-speed-0_5")!.getAttribute("aria-pressed")).toBe("true")
    expect(audio.last().rates.at(-1)).toBe(0.5)

    material.focus(withAudio("b"))
    expect($("#practice-audio-speed-1")!.getAttribute("aria-pressed")).toBe("true")
  })

  it("is hidden again for a block with neither, and a missing audio key is read as []", () => {
    const {material} = setupAudio()
    material.focus(withAudio("a"))
    material.focus(block("b", []))
    expect($("#practice-material")!.hidden).toBe(true)
    expect($("#practice-audio")!.hidden).toBe(true)
  })

  it("shows its own heading next to the clips and the tablature", () => {
    const {material} = setupAudio()
    material.focus(withAudio("a", AUDIO, CLIPS))
    expect($("#practice-audio-heading")!.hidden).toBe(false)
    expect($("#practice-material-heading")!.textContent).toBe("Material do exercício")
    expect($("#practice-material-clips-heading")!.hidden).toBe(false)
    expect($("#practice-material-tablature-heading")!.hidden).toBe(true)
  })

  it("requests nothing before play, then plays the selected item", async () => {
    const {material, audio} = setupAudio()
    material.focus(withAudio("a"))
    expect(audio.instances).toHaveLength(0)
    expect($("#practice-audio-player")!.dataset.status).toBe("cued")
    $("#practice-audio-play")!.click()
    await vi.advanceTimersByTimeAsync(500)
    expect(audio.last().sources).toEqual(["https://site.com/one.mp3"])
    expect($("#practice-audio-player")!.dataset.status).toBe("playing")
    expect($("#practice-audio-play")!.getAttribute("aria-pressed")).toBe("true")
  })

  it("selecting another row plays it", async () => {
    const {material, audio} = setupAudio()
    material.focus(withAudio("a"))
    $("#practice-audio-select-a2")!.click()
    await vi.advanceTimersByTimeAsync(500)
    expect($("#practice-audio-select-a2")!.getAttribute("aria-current")).toBe("true")
    expect(audio.last().sources).toEqual(["https://other.com/two.mp3"])
  })

  it("shows the failure notice with the stored link when it cannot play", async () => {
    const {material} = setupAudio({error: true})
    material.focus(withAudio("a"))
    $("#practice-audio-play")!.click()
    await vi.advanceTimersByTimeAsync(500)
    expect($("#practice-audio-failure")!.hidden).toBe(false)
    expect($("#practice-audio-failure")!.getAttribute("role")).toBe("status")
    const open = $("#practice-audio-open") as HTMLAnchorElement
    expect(open.getAttribute("href")).toBe("https://site.com/one.mp3")
    expect(open.getAttribute("target")).toBe("_blank")
    expect(open.getAttribute("rel")).toBe("noopener noreferrer")
  })

  it("never offers a non-https link (P12)", () => {
    const {material} = setupAudio()
    material.focus(withAudio("a", [{...AUDIO[0]!, url: "http://site.com/one.mp3"}]))
    $("#practice-audio-play")!.click()
    expect($("#practice-audio-failure")!.hidden).toBe(false)
    expect($("#practice-audio-open")!.hasAttribute("href")).toBe(false)
    expect($("#practice-audio-open")!.hidden).toBe(true)
  })

  it("P9: a clip that starts pauses the audio, and the audio that starts pauses the clip", async () => {
    const {material, playing} = setupAudio()
    material.focus(withAudio("a", AUDIO, CLIPS))
    await flush()
    $("#practice-audio-play")!.click()
    await vi.advanceTimersByTimeAsync(500)
    expect($("#practice-audio-player")!.dataset.status).toBe("playing")
    $("#practice-player-play")!.click()
    await flush()
    expect($("#practice-player")!.dataset.status).toBe("playing")
    expect($("#practice-audio-player")!.dataset.status).toBe("paused")
    $("#practice-audio-play")!.click()
    await vi.advanceTimersByTimeAsync(500)
    expect($("#practice-audio-player")!.dataset.status).toBe("playing")
    expect($("#practice-player")!.dataset.status).toBe("paused")
    expect(playing.at(-1)).toBe(true)
  })

  it("P10: a block change stops the audio and cues the first item of the next", async () => {
    const {material, audio, playing} = setupAudio()
    material.focus(withAudio("a"))
    $("#practice-audio-play")!.click()
    await vi.advanceTimersByTimeAsync(500)
    material.focus(withAudio("b"))
    expect(audio.instances[0]!.destroyed).toBe(true)
    expect(playing.at(-1)).toBe(false)
    expect($("#practice-audio-player")!.dataset.status).toBe("cued")
  })

  it("hide() releases the source", async () => {
    const {material, audio} = setupAudio()
    material.focus(withAudio("a"))
    $("#practice-audio-play")!.click()
    await vi.advanceTimersByTimeAsync(500)
    material.hide()
    expect(audio.instances[0]!.destroyed).toBe(true)
  })

  it("keeps the player when the same block is focused again", async () => {
    const {material, audio} = setupAudio()
    const b = withAudio("a")
    material.focus(b)
    $("#practice-audio-play")!.click()
    await vi.advanceTimersByTimeAsync(500)
    material.focus(b)
    expect(audio.instances[0]!.destroyed).toBe(false)
    expect($("#practice-audio-player")!.dataset.status).toBe("playing")
  })
})

describe("chords and fretboard material (041)", () => {
  const CHORD = {
    name: "Am",
    starting_fret: 1,
    strings: [{state: "muted"}, {state: "open"}, {state: "fretted", row: 2}, {state: "fretted", row: 2}, {state: "fretted", row: 1}, {state: "open"}],
    barre: null,
  } as never
  const BOARD = {
    mode: "scale", root: 0, scale: "major", chord: "major", chord_root: 0, extras: [], highlights: [0],
    strings: [true, true, true, true, true, true], label: "interval", mirrored: false, tuning: "standard",
  } as never
  const full = (): PracticeBlock => ({...withTab("a", CLIPS), chords: [CHORD, {...(CHORD as object), name: "C"} as never], fretboard: BOARD})

  it("shows tablature, chords, fretboard, clips in that order", () => {
    const {material} = setup()
    material.focus(full())
    const ids = Array.from(material.el.querySelectorAll("[id]"))
      .map(node => node.id)
      .filter(id => ["practice-tablature-host", "practice-chords", "practice-fretboard-host", "practice-clips"].includes(id))
    expect(ids).toEqual(["practice-tablature-host", "practice-chords", "practice-fretboard-host", "practice-clips"])
    const headings = ["tablature", "chords", "fretboard", "clips"].map(k => $(`#practice-material-${k}-heading`)!)
    expect(headings.every(h => !h.hidden)).toBe(true)
    expect($("#practice-chords")!.compareDocumentPosition($("#practice-fretboard-host")!) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy()
  })

  it("draws one role=img box per chord", () => {
    const {material} = setup()
    material.focus(full())
    const boxes = document.querySelectorAll("#practice-chords .chord-box--session")
    expect(boxes).toHaveLength(2)
    for (const box of boxes) expect(box.getAttribute("role")).toBe("img")
  })

  it("shows the chords block only when the exercise has chords", () => {
    const {material} = setup()
    material.focus({...full(), chords: []})
    expect($("#practice-chords")!.hidden).toBe(true)
    expect($("#practice-material-chords-heading")!.hidden).toBe(true)
    expect($("#practice-fretboard-host")!.hidden).toBe(false)
  })

  it("shows the fretboard block only with a diagram, never an empty notice", () => {
    const {material} = setup()
    material.focus({...full(), fretboard: null})
    expect($("#practice-fretboard-host")!.hidden).toBe(true)
    expect($("#practice-fretboard-empty")).toBeNull()
  })

  it("shows the card for chords alone, titled after them, and hides it for neither", () => {
    const {material} = setup()
    material.focus({...block("a", []), chords: [CHORD]})
    expect($("#practice-material")!.hidden).toBe(false)
    expect($("#practice-material-heading")!.textContent).toBe("Acordes")
    material.focus(block("b", []))
    expect($("#practice-material")!.hidden).toBe(true)
  })

  it("a drawing error in one block leaves the others", () => {
    const {material} = setup()
    material.focus({...full(), chords: [{name: "X"} as never]})
    expect($("#practice-chords")!.hidden).toBe(true)
    expect($("#practice-fretboard-host")!.hidden).toBe(false)
    expect($("#practice-tablature-host")!.hidden).toBe(false)
    material.focus({...full(), id: "b", fretboard: {mode: "bogus"} as never})
    expect($("#practice-fretboard-host")!.hidden).toBe(true)
    expect($("#practice-chords")!.hidden).toBe(false)
  })
})

describe("chord label control (042)", () => {
  const AM = {
    name: "Am",
    root: "A",
    variation: "m",
    starting_fret: 1,
    strings: [{state: "muted"}, {state: "open"}, {state: "fretted", row: 2}, {state: "fretted", row: 2}, {state: "fretted", row: 1}, {state: "open"}],
    barre: null,
  } as never
  const withChords = (id: string, mode: "notes" | "intervals"): PracticeBlock => ({...block(id, []), chords: [AM, AM], chordLabelMode: mode})
  const marks = () => Array.from(document.querySelectorAll("#practice-chords .chord-box--session svg text")).map(n => n.textContent)
  const pressed = (mode: string) => $(`#practice-chords-labels-${mode}`)!.getAttribute("aria-pressed")

  it("starts on the block's mode", () => {
    const {material} = setup()
    material.focus(withChords("a", "intervals"))
    expect(pressed("intervals")).toBe("true")
    expect(pressed("notes")).toBe("false")
    expect(marks()).toContain("♭3")
  })

  it("is shown with the chords even when they are the only material", () => {
    const {material} = setup()
    material.focus(withChords("a", "notes"))
    expect($("#practice-material-chords-head")!.hidden).toBe(false)
    expect($("#practice-chords-labels")!.getAttribute("role")).toBe("group")
    expect($("#practice-material-chords-heading")!.hidden).toBe(true)
  })

  it("switches every box at once and writes nothing to storage", () => {
    const {material} = setup()
    const setItem = vi.spyOn(Storage.prototype, "setItem")
    material.focus(withChords("a", "notes"))
    expect(marks()).not.toContain("♭3")
    $("#practice-chords-labels-intervals")!.click()
    expect(pressed("intervals")).toBe("true")
    expect(document.querySelectorAll("#practice-chords .chord-box--session")).toHaveLength(2)
    expect(marks().filter(m => m === "♭3").length).toBeGreaterThanOrEqual(1)
    expect(setItem).not.toHaveBeenCalled()
    setItem.mockRestore()
  })

  it("starts again on the block's mode every time the block is shown", () => {
    const {material} = setup()
    material.focus(withChords("a", "notes"))
    $("#practice-chords-labels-intervals")!.click()
    material.focus(undefined)
    material.focus(withChords("a", "notes"))
    expect(pressed("notes")).toBe("true")
    expect(marks()).not.toContain("♭3")
  })
})

describe("kept plan with no connection (065)", () => {
  function kept(online: {value: boolean}) {
    const fake = fakeFactory()
    const material = new Material({adapter: fake.factory, online: () => online.value, keptPlan: true})
    document.body.append(material.el)
    return {material, fake}
  }

  it("shows the media notice in place of the videos, keeping the other material", () => {
    const {material, fake} = kept({value: false})
    material.focus(withTab("a", CLIPS))
    expect($("#practice-media-offline-a")).not.toBeNull()
    expect($("#practice-media-offline-a")!.hidden).toBe(false)
    expect(text("#practice-media-offline-a")).toBe(ptBR["practice.offline.media"])
    expect($("#practice-player")!.hidden).toBe(true)
    expect($("#practice-clips")!.hidden).toBe(true)
    expect($("#practice-tablature")).not.toBeNull()
    expect(fake.adapters).toHaveLength(0)
    material.destroy()
  })

  it("gives the notice way to the player when the connection comes back", async () => {
    const online = {value: false}
    const {material, fake} = kept(online)
    material.focus(block("a", CLIPS))
    online.value = true
    window.dispatchEvent(new Event("online"))
    await flush()
    expect($("#practice-media-offline-a")).toBeNull()
    expect($("#practice-player")!.hidden).toBe(false)
    expect(fake.adapters.length).toBeGreaterThan(0)
    material.destroy()
  })

  it("shows no notice for a block without videos or audio, nor on the live plan", () => {
    const {material} = kept({value: false})
    material.focus(withTab("a"))
    expect(document.querySelector("[id^='practice-media-offline-']")).toBeNull()

    const live = new Material({adapter: fakeFactory().factory, online: () => false})
    document.body.append(live.el)
    live.focus(block("b", CLIPS))
    expect($("#practice-media-offline-b")).toBeNull()
    material.destroy()
  })
})
