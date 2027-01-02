import {afterEach, beforeEach, describe, expect, it, vi} from "vitest"
import {ClipController} from "../js/clip_player/controller"
import {createClipPlayerView} from "../js/clip_player/view"
import type {Clip} from "../js/clip_player/clip_model"
import {AudioController} from "../js/audio_player/controller"
import {createAudioView} from "../js/audio_player/view"
import type {AudioItem} from "../js/audio_player/audio_model"
import {fakeFactory} from "./support/fake_video"
import {fakeAudioFactory} from "./support/fake_audio"
import {closeExplanation, openExplanation} from "../js/pro_tools"

const CLIP: Clip = {key: "c1", videoId: "dQw4w9WgXcQ", start: 135, end: 165, name: "Solo intro", loop: true}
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

const lang = (value: string) => {
  document.documentElement.lang = value
  window.dispatchEvent(new CustomEvent("fm:language-changed"))
}
const text = (id: string) => document.getElementById(id)?.textContent ?? ""

beforeEach(() => {
  vi.useFakeTimers()
  document.body.innerHTML = ""
  document.documentElement.lang = "pt-BR"
})

describe("clip player view", () => {
  function setup() {
    const host = document.createElement("div")
    document.body.append(host)
    const controller = new ClipController(host, {adapter: fakeFactory().factory, context: "session"})
    const view = createClipPlayerView("cp", controller, document.body)
    controller.select(CLIP, {play: false})
    return {controller, view}
  }

  it("re-renders labels in the new language and keeps the clip state", () => {
    const {controller} = setup()
    controller.setRate(0.75)
    controller.setLoop(false)
    const before = {...controller.state}
    expect(text("cp-restart")).toBe("Voltar ao início do trecho")

    lang("en-US")

    expect(text("cp-restart")).toBe("Back to clip start")
    expect(text("cp-loop")).toBe("Loop clip")
    expect(text("cp-play")).toBe("Play")
    expect(text("cp-title")).toBe("Solo intro")
    expect(document.getElementById("cp-speed-0.75")?.getAttribute("aria-pressed")).toBe("true")
    expect(document.getElementById("cp-loop")?.getAttribute("aria-pressed")).toBe("false")
    expect(controller.state).toEqual(before)
  })

  it("stops following the language after destroy", () => {
    const {view} = setup()
    view.destroy()
    lang("en-US")
    expect(text("cp-restart")).toBe("Voltar ao início do trecho")
  })

  it("stops once its element has left the document", () => {
    setup()
    lang("en-US")
    document.getElementById("cp")!.remove()
    lang("pt-BR")
    lang("en-US")
    expect(document.getElementById("cp")).toBeNull()
  })
})

describe("Pro speed controls (069)", () => {
  afterEach(() => closeExplanation())

  it("the clip speed tag and an open explanation follow the language", () => {
    const host = document.createElement("div")
    document.body.append(host)
    const controller = new ClipController(host, {adapter: fakeFactory().factory, context: "session"})
    createClipPlayerView("cp", controller, document.body, {locked: new Set(["clip_speed"])})
    controller.select(CLIP, {play: false})
    expect(text("cp-pro-tag")).toBe("Pro")
    openExplanation(document.getElementById("cp-speeds")!, "clip_speed")
    expect(text("pro-explanation")).toContain("Parte do Pro.")

    lang("en-US")

    expect(text("cp-pro-tag")).toBe("Pro")
    expect(document.querySelector("#pro-explanation .notice-title")?.textContent).toBe("Part of Pro.")
    expect(text("pro-explanation")).toContain("Plays the video clip slower or faster")
    expect(controller.state.rate).toBe(1)
  })

  it("the audio speed tag and an open explanation follow the language", () => {
    const controller = new AudioController({adapter: fakeAudioFactory().factory})
    const view = createAudioView(controller, document.body, {waveform: false, locked: new Set(["audio_speed"])})
    view.setItems([ITEM])
    controller.select(ITEM, {play: false})
    expect(text("practice-audio-pro-tag")).toBe("Pro")
    openExplanation(document.getElementById("practice-audio-speeds")!, "audio_speed")
    expect(text("pro-explanation")).toContain("Parte do Pro.")

    lang("en-US")

    expect(text("practice-audio-pro-tag")).toBe("Pro")
    expect(document.querySelector("#pro-explanation .notice-title")?.textContent).toBe("Part of Pro.")
    expect(text("pro-explanation")).toContain("Plays the backing track slower or faster")
    expect(controller.state.rate).toBe(1)
  })
})

describe("audio player view", () => {
  function setup() {
    const controller = new AudioController({adapter: fakeAudioFactory().factory})
    const view = createAudioView(controller, document.body, {waveform: false})
    view.setItems([ITEM])
    controller.select(ITEM, {play: false})
    return {controller, view}
  }

  it("re-renders labels and row texts in the new language without touching the selection", () => {
    const {controller} = setup()
    controller.setRate(0.75)
    const before = {...controller.state}
    expect(text("practice-audio-heading")).toBe("Áudio")

    lang("en-US")

    expect(text("practice-audio-heading")).toBe("Audio")
    expect(text("practice-audio-restart")).toBe("Back to interval start")
    expect(document.querySelector(".practice-audio-type")?.textContent).toBe("Backing track")
    expect(document.querySelector(".practice-audio-selected")?.textContent).toBe("Selected")
    expect(document.getElementById("practice-audio-speed-0_75")?.getAttribute("aria-pressed")).toBe("true")
    expect(controller.state).toEqual(before)
    expect(controller.state.item?.key).toBe("a1")
  })

  it("stops following the language after destroy", () => {
    const {view} = setup()
    view.destroy()
    lang("en-US")
    expect(text("practice-audio-heading")).toBe("Áudio")
  })
})
