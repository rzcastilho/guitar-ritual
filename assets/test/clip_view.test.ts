import {afterEach, beforeEach, describe, expect, it, vi} from "vitest"
import en from "../js/i18n/locales/en-US.json"
import ptBR from "../js/i18n/locales/pt-BR.json"
import {registerLocale} from "../js/i18n/catalog"
import {ClipController} from "../js/clip_player/controller"
import {createClipPlayerView} from "../js/clip_player/view"
import type {Clip} from "../js/clip_player/clip_model"
import {closeExplanation} from "../js/pro_tools"
import {fakeFactory, type FakeVideoOptions} from "./support/fake_video"

const CLIP: Clip = {key: "c1", videoId: "dQw4w9WgXcQ", start: 135, end: 165, name: "Solo intro", loop: true}

// Ids such as `...-speed-0.75` contain a dot, so ids are looked up directly.
const $ = (selector: string) =>
  (selector.startsWith("#") && !selector.includes(" ")
    ? document.getElementById(selector.slice(1))
    : document.querySelector(selector.replace(/#([\w-]+\.\d+)/, '[id="$1"]'))) as HTMLElement
const text = (selector: string) => $(selector).textContent ?? ""

function setup(options: FakeVideoOptions = {}) {
  const fake = fakeFactory(options)
  const host = document.createElement("div")
  document.body.append(host)
  const controller = new ClipController(host, {adapter: fake.factory, context: "session"})
  const view = createClipPlayerView("practice-player", controller, document.body)
  return {controller, view, fake}
}

beforeEach(() => {
  vi.useFakeTimers()
  document.body.innerHTML = ""
  document.documentElement.lang = "pt-BR"
  registerLocale("pt-BR", ptBR as never)
  registerLocale("en", en as never)
})

describe("structure", () => {
  it("has the ids of the contract and no named or non-button controls", () => {
    setup()
    for (const suffix of ["video", "frame", "loading", "failure", "failure-title", "failure-text", "retry", "open-youtube", "title", "position", "progress", "play", "restart", "loop", "speeds", "speeds-label", "speed-0.5", "speed-0.75", "speed-1", "open", "status"]) {
      expect($(`#practice-player-${suffix}`), suffix).not.toBeNull()
    }
    expect($("#practice-player").querySelectorAll("[name]")).toHaveLength(0)
    expect($("#practice-player").querySelectorAll("input, select, textarea, form")).toHaveLength(0)
    for (const b of $("#practice-player").querySelectorAll("button")) expect(b.getAttribute("type")).toBe("button")
    expect($("#practice-player-status").getAttribute("role")).toBe("status")
    expect($("#practice-player-status").getAttribute("aria-live")).toBe("polite")
  })

  it("uses the design-system classes for the controls", () => {
    setup()
    expect($("#practice-player-restart").className).toBe("outline-button button-compact")
    expect($("#practice-player-loop").className).toBe("outline-button button-compact")
    expect($("#practice-player-loop").getAttribute("aria-pressed")).toBe("false")

    const speeds = $("#practice-player-speeds")
    expect(speeds.getAttribute("role")).toBe("group")
    // The label sits beside the segmented options, outside their outline (#52).
    expect(speeds.classList.contains("segmented")).toBe(false)
    expect(speeds.querySelector(".segmented")).not.toBeNull()
    expect(speeds.querySelector(".segmented [id$='speeds-label']")).toBeNull()
    for (const rate of ["0.5", "0.75", "1"]) {
      const option = $(`#practice-player-speed-${rate}`)
      expect(option.classList.contains("segmented-option")).toBe(true)
      expect(option.hasAttribute("aria-pressed")).toBe(true)
    }

    const open = $("#practice-player-open")
    expect(open.classList.contains("external-link")).toBe(true)
    const icon = open.querySelector(".hero-arrow-top-right-on-square")
    expect(icon?.getAttribute("aria-hidden")).toBe("true")
    expect(open.querySelector(".sr-only")?.textContent).toBe(ptBR["clip_player.open_new_tab_hint"])

    expect($("#practice-player-loading").classList.contains("clip-player-loading")).toBe(true)
  })

  it("supports another id prefix", () => {
    const fake = fakeFactory()
    const controller = new ClipController(document.createElement("div"), {adapter: fake.factory, context: "preview"})
    createClipPlayerView("clip-preview-player", controller, document.body)
    expect($("#clip-preview-player-play")).not.toBeNull()
  })
})

describe("states", () => {
  it("loading is busy and disables the controls, then ready shows the position", async () => {
    const {controller} = setup()
    controller.select(CLIP, {play: false})
    expect($("#practice-player-video").getAttribute("aria-busy")).toBe("true")
    expect($("#practice-player-play").getAttribute("aria-disabled")).toBe("true")
    expect($("#practice-player-loading").hidden).toBe(false)
    await vi.advanceTimersByTimeAsync(100)
    expect($("#practice-player").dataset.status).toBe("ready")
    expect($("#practice-player-video").getAttribute("aria-busy")).toBe("false")
    expect($("#practice-player-play").hasAttribute("aria-disabled")).toBe(false)
    expect(text("#practice-player-position")).toBe("0:00 / 0:30")
    expect($("#practice-player-progress").getAttribute("aria-valuetext")).toBe("0:00 / 0:30")
    expect($("#practice-player-progress").getAttribute("max")).toBe("30")
    expect(text("#practice-player-title")).toBe("Solo intro")
    expect($("#practice-player-open").getAttribute("href")).toBe("https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=135s")
    expect($("#practice-player-open").getAttribute("rel")).toBe("noopener noreferrer")
  })

  it("play toggles Play / Pause / Play again and announces politely", async () => {
    const {controller} = setup()
    controller.select(CLIP, {play: false})
    await vi.advanceTimersByTimeAsync(100)
    expect(text("#practice-player-play")).toBe(ptBR["clip_player.play"])
    $("#practice-player-play").click()
    expect(text("#practice-player-play")).toBe(ptBR["clip_player.pause"])
    expect(text("#practice-player-status")).toBe(ptBR["clip_player.status.playing"])
    $("#practice-player-loop").click()
    expect($("#practice-player-loop").getAttribute("aria-pressed")).toBe("false")
    await vi.advanceTimersByTimeAsync(31_000)
    expect(text("#practice-player-play")).toBe(ptBR["clip_player.play_again"])
    expect(text("#practice-player-position")).toBe("0:30 / 0:30")
  })

  it("speed buttons reflect the rate and label unavailable ones", async () => {
    const {controller} = setup({rates: [0.5, 1]})
    controller.select(CLIP, {play: false})
    await vi.advanceTimersByTimeAsync(100)
    expect($("#practice-player-speed-0.75").getAttribute("aria-disabled")).toBe("true")
    expect($("#practice-player-speed-0.75 .sr-only").textContent).toBe("indisponível")
    $("#practice-player-speed-0.75").click()
    expect(controller.state.rate).toBe(1)
    $("#practice-player-speed-0.5").click()
    expect($("#practice-player-speed-0.5").getAttribute("aria-pressed")).toBe("true")
    expect($("#practice-player-speed-1").getAttribute("aria-pressed")).toBe("false")
  })

  it("a failure box has icon, title, matching reason and the watch link, no retry unless load", async () => {
    for (const [code, kind] of [[100, "removed"], [150, "embedding"]] as const) {
      document.body.innerHTML = ""
      const {controller} = setup({errorCode: code})
      controller.select(CLIP, {play: true})
      await vi.advanceTimersByTimeAsync(100)
      expect($("#practice-player-failure").hidden).toBe(false)
      expect($("#practice-player-failure .clip-failure-icon").getAttribute("aria-hidden")).toBe("true")
      expect($("#practice-player-retry").hidden).toBe(true)
      expect($("#practice-player-loading").hidden).toBe(true)
      expect(text("#practice-player-failure-title")).toBe(ptBR["media.video.unavailable.title"])
      expect(text("#practice-player-failure-text")).toBe(ptBR[`media.video.reason.${kind}`])
      const link = $("#practice-player-open-youtube")
      expect(link.getAttribute("href")).toBe("https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=135s")
      expect(link.getAttribute("rel")).toBe("noopener noreferrer")
      expect(text("#practice-player-status")).toBe(
        `${ptBR["media.video.unavailable.title"]} ${ptBR[`media.video.reason.${kind}`]}`,
      )
    }
  })

  it("an offline failure has no retry and the offline reason", () => {
    const {controller} = setup()
    const offline = new ClipController(document.createElement("div"), {
      adapter: fakeFactory().factory,
      context: "session",
      online: () => false,
    })
    offline.onChange = controller.onChange
    offline.select(CLIP, {play: true})
    expect(text("#practice-player-failure-text")).toBe(ptBR["media.video.reason.offline"])
    expect($("#practice-player-retry").hidden).toBe(true)
  })

  it("omits the link when the video id is invalid", async () => {
    const {controller} = setup({errorCode: 100})
    controller.select({...CLIP, videoId: "bad id"}, {play: true})
    await vi.advanceTimersByTimeAsync(100)
    expect($("#practice-player-open-youtube").hidden).toBe(true)
  })

  it("a load failure offers retry and moves focus to the loading text", async () => {
    const {controller} = setup({readyAfterMs: Infinity})
    controller.select(CLIP, {play: true})
    await vi.advanceTimersByTimeAsync(10_000)
    expect($("#practice-player-retry").hidden).toBe(false)
    expect(text("#practice-player-failure-text")).toBe(ptBR["media.video.reason.load"])
    $("#practice-player-retry").focus()
    $("#practice-player-retry").click()
    expect(controller.state.status).toBe("loading")
    expect(document.activeElement).toBe($("#practice-player-loading"))
  })
})

describe("open on YouTube", () => {
  it("links to the clip start in a new tab with a hint and pauses the player on click", async () => {
    const {controller} = setup()
    controller.select(CLIP, {play: true})
    await vi.advanceTimersByTimeAsync(100)
    expect(controller.state.status).toBe("playing")
    const open = $("#practice-player-open")
    expect(open.getAttribute("href")).toBe("https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=135s")
    expect(open.getAttribute("target")).toBe("_blank")
    expect(open.getAttribute("rel")).toBe("noopener noreferrer")
    expect(open.querySelector(".sr-only")?.textContent).toBe(ptBR["clip_player.open_new_tab_hint"])
    open.addEventListener("click", e => e.preventDefault())
    open.click()
    expect(controller.state.status).toBe("paused")
    expect(controller.state.clip?.key).toBe("c1")
  })
})

describe("untrusted text", () => {
  it("renders a hostile clip name literally", () => {
    const {controller} = setup()
    controller.select({...CLIP, name: '<img src=x onerror="alert(1)">'}, {play: false})
    expect($("#practice-player-title").querySelector("img")).toBeNull()
    expect(text("#practice-player-title")).toBe('<img src=x onerror="alert(1)">')
    expect($("#practice-player").querySelector("img")).toBeNull()
  })

  it("no link is offered for an invalid video id", () => {
    const {controller} = setup()
    controller.select({...CLIP, videoId: "bad id"}, {play: false})
    expect($("#practice-player-open").hasAttribute("href")).toBe(false)
  })
})

describe("Portuguese speeds", () => {
  it("formats the rates with the locale's decimal separator", async () => {
    document.documentElement.lang = "pt-BR"
    const {controller} = setup()
    controller.select(CLIP, {play: false})
    await vi.advanceTimersByTimeAsync(100)
    expect(text("#practice-player-speed-0.5")).toBe("0,5×")
    expect(text("#practice-player-speed-0.75")).toBe("0,75×")
    expect(text("#practice-player-speed-1")).toBe("1×")
  })
})

describe("English", () => {
  it("renders from the shipped en-US.json catalog", async () => {
    document.documentElement.lang = "en"
    const {controller} = setup()
    controller.select(CLIP, {play: false})
    await vi.advanceTimersByTimeAsync(100)
    expect(text("#practice-player-play")).toBe(en["clip_player.play"])
    expect(text("#practice-player-restart")).toBe("Back to clip start")
    expect(text("#practice-player-speeds-label")).toBe("Speed")
    expect(text("#practice-player-speed-0.75")).toBe("0.75×")
    expect(text("#practice-player-status")).toBe("Selected clip: Solo intro")
  })
})

describe("design layout", () => {
  it("puts the media button in the video area and shows elapsed, progress and length", () => {
    const fake = fakeFactory()
    const controller = new ClipController(document.createElement("div"), {adapter: fake.factory, context: "preview"})
    createClipPlayerView("clip-preview-player", controller, document.body, {layout: "design"})
    controller.cue(CLIP)
    expect($("#clip-preview-player-video").contains($("#clip-preview-player-play"))).toBe(true)
    expect($("#clip-preview-player-play").getAttribute("aria-disabled")).toBeNull()
    expect(text("#clip-preview-player-elapsed")).toBe("0:00")
    expect(text("#clip-preview-player-length")).toBe("0:30")
    expect($("#clip-preview-player-loop").getAttribute("aria-pressed")).toBe("true")
    expect($("#clip-preview-player-loop").classList.contains("outline-button")).toBe(true)
    expect(text("#clip-preview-player-speed-0.5")).toBe("0,5×")
  })

  it("draws the play button as an accent icon with a screen-reader label", () => {
    const fake = fakeFactory()
    const controller = new ClipController(document.createElement("div"), {adapter: fake.factory, context: "preview"})
    createClipPlayerView("clip-preview-player", controller, document.body, {layout: "design"})
    controller.cue(CLIP)
    const play = $("#clip-preview-player-play")
    expect(play.classList.contains("clip-media-button")).toBe(true)
    expect(play.querySelector(".hero-play[aria-hidden='true']")).not.toBeNull()
    expect(play.querySelector(".sr-only")!.textContent).toBe(ptBR["clip_player.play"])
    expect(text("#clip-preview-player-play")).toBe(ptBR["clip_player.play"])
  })

  it("covers the video with a poster until the clip plays, then removes it", async () => {
    const fake = fakeFactory()
    const controller = new ClipController(document.createElement("div"), {adapter: fake.factory, context: "preview"})
    createClipPlayerView("clip-preview-player", controller, document.body, {layout: "design"})
    const poster = () => document.querySelector<HTMLElement>("#clip-preview-player-video .clip-player-poster")!

    expect(poster().getAttribute("aria-hidden")).toBe("true")
    expect(poster().hidden).toBe(false)

    controller.cue(CLIP)
    expect(poster().hidden).toBe(false)
    controller.select(CLIP, {play: false})
    await vi.advanceTimersByTimeAsync(100)
    expect($("#clip-preview-player").dataset.status).toBe("ready")
    expect(poster().hidden).toBe(false)

    $("#clip-preview-player-play").click()
    await vi.advanceTimersByTimeAsync(100)
    expect($("#clip-preview-player").dataset.status).toBe("playing")
    expect(poster().hidden).toBe(true)
    expect($("#clip-preview-player-play").querySelector(".hero-pause")).not.toBeNull()
  })

  it("has no poster in the default layout", () => {
    setup()
    expect(document.querySelector(".clip-player-poster")).toBeNull()
  })
})

describe("locked clip speed (Pro)", () => {
  function lockedSetup(locked: string[]) {
    const fake = fakeFactory({})
    const host = document.createElement("div")
    document.body.append(host)
    const controller = new ClipController(host, {adapter: fake.factory, context: "session"})
    const view = createClipPlayerView("practice-player", controller, document.body, {layout: "design", locked: new Set(locked)})
    return {controller, view}
  }

  afterEach(() => closeExplanation())

  it("marks the speed group Pro and keeps every option enabled", async () => {
    const {controller} = lockedSetup(["clip_speed"])
    controller.select(CLIP, {play: false})
    await vi.advanceTimersByTimeAsync(100)
    expect($("#practice-player-pro-tag").textContent).toBe("Pro")
    expect($("#practice-player-speeds").getAttribute("aria-describedby")).toBe("practice-player-pro-tag")
    expect($("#practice-player-speeds").getAttribute("data-pro-locked")).toBe("true")
    expect($("#practice-player-speed-0.5").getAttribute("aria-disabled")).toBeNull()
  })

  it("keeps 1× and the rate when another option is chosen, and explains instead", async () => {
    const {controller} = lockedSetup(["clip_speed"])
    controller.select(CLIP, {play: false})
    await vi.advanceTimersByTimeAsync(100)
    $("#practice-player-speed-0.5").click()
    expect(controller.state.rate).toBe(1)
    expect($("#practice-player-speed-1").getAttribute("aria-pressed")).toBe("true")
    expect($("#pro-explanation").dataset.capability).toBe("clip_speed")
  })

  it("leaves play, loop and restart unchanged", async () => {
    const {controller} = lockedSetup(["clip_speed"])
    controller.select(CLIP, {play: false})
    await vi.advanceTimersByTimeAsync(100)
    $("#practice-player-play").click()
    expect(text("#practice-player-play")).toBe(ptBR["clip_player.pause"])
    $("#practice-player-loop").click()
    expect($("#practice-player-loop").getAttribute("aria-pressed")).toBe("false")
    expect($("#pro-explanation")).toBeNull()
  })

  it("renders no mark and changes the rate as before when nothing is locked", async () => {
    const {controller} = lockedSetup([])
    controller.select(CLIP, {play: false})
    await vi.advanceTimersByTimeAsync(100)
    expect(document.getElementById("practice-player-pro-tag")).toBeNull()
    $("#practice-player-speed-0.5").click()
    expect(controller.state.rate).toBe(0.5)
    expect($("#pro-explanation")).toBeNull()
  })
})
