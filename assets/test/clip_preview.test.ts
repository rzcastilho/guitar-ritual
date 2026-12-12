import {afterEach, beforeEach, describe, expect, it, vi} from "vitest"
import {bindClipPreview, readClip} from "../js/clip_preview"
import {isDirty} from "../js/exercise_editor"
import {fakeFactory} from "./support/fake_video"

const row = (key: string, name: string, loop = false, index = 0) => `
  <li id="clip-row-${key}" class="clip-row">
    <input type="hidden" name="exercise[clips][${index}][key]" value="${key}">
    <input type="hidden" name="exercise[clips][${index}][video_id]" value="dQw4w9WgXcQ">
    <input type="hidden" name="exercise[clips][${index}][start_seconds]" value="135">
    <input type="hidden" name="exercise[clips][${index}][end_seconds]" value="165">
    <input type="hidden" name="exercise[clips][${index}][name]" value="${name}">
    <input type="hidden" name="exercise[clips][${index}][loop]" value="${loop}">
    <button type="button" id="clip-preview-open-${key}" class="clip-thumb" data-preview-key="${key}" aria-expanded="false">Preview</button>
    <button type="button" id="clip-loop-${key}" class="chip" aria-pressed="${loop}">Loop</button>
  </li>`

function page() {
  document.body.innerHTML = `
    <form id="exercise-form" data-baseline='${JSON.stringify({clips: [["dQw4w9WgXcQ", 135, 165, "Solo", false]]})}'>
      <input name="exercise[name]" value="">
      <input name="exercise[default_duration_minutes]" value="">
      <input name="exercise[default_start_bpm]" value="">
      <input name="exercise[default_target_bpm]" value="">
      <input name="exercise[instructions]" value="">
      <section id="clips-section">
        <ol id="clip-list">${row("k1", "Solo")}</ol>
        <div id="clip-preview" hidden></div>
      </section>
    </form>`
  const form = document.getElementById("exercise-form") as HTMLFormElement
  const container = document.getElementById("clip-preview") as HTMLElement
  return {form, container}
}

beforeEach(() => {
  vi.useFakeTimers()
})
afterEach(() => vi.useRealTimers())

// jsdom delivers mutation records on a timer, which fake timers hold back.
async function settle() {
  vi.useRealTimers()
  await new Promise(resolve => setTimeout(resolve, 10))
  vi.useFakeTimers()
}
const tick = () => vi.advanceTimersByTimeAsync(200)
const thumb = (key: string) => document.getElementById(`clip-preview-open-${key}`)!
const title = () => document.getElementById("clip-preview-player-title")?.textContent

describe("clip preview", () => {
  it("reads the draft values including the loop flag", () => {
    page()
    const el = document.getElementById("clip-row-k1") as HTMLElement
    expect(readClip(el)).toEqual({key: "k1", videoId: "dQw4w9WgXcQ", start: 135, end: 165, name: "Solo", loop: false})
    ;(el.querySelector('input[name$="[loop]"]') as HTMLInputElement).value = "true"
    expect(readClip(el).loop).toBe(true)
  })

  it("stays closed on mount and makes no platform request (#52)", async () => {
    const {container} = page()
    const factory = vi.fn(fakeFactory().factory)
    bindClipPreview(container, {adapter: factory})
    await vi.advanceTimersByTimeAsync(500)
    expect(factory).not.toHaveBeenCalled()
    expect(container.hidden).toBe(true)
    expect(thumb("k1").getAttribute("aria-expanded")).toBe("false")
  })

  it("opens on the thumbnail and plays that clip", async () => {
    const {container} = page()
    const factory = vi.fn(fakeFactory().factory)
    bindClipPreview(container, {adapter: factory})
    thumb("k1").click()
    await tick()
    expect(container.hidden).toBe(false)
    expect(factory).toHaveBeenCalledTimes(1)
    expect(title()).toBe("Solo")
    expect(thumb("k1").getAttribute("aria-expanded")).toBe("true")
  })

  it("shows no loop button: the clip row holds that setting", async () => {
    const {container} = page()
    bindClipPreview(container, {adapter: fakeFactory().factory})
    thumb("k1").click()
    await tick()
    expect(document.getElementById("clip-preview-player-loop")).toBeNull()
  })

  it("switches to another clip from its thumbnail, from the draft", async () => {
    const {container} = page()
    document.getElementById("clip-list")!.insertAdjacentHTML("beforeend", row("k2", "Fresh", true, 1))
    bindClipPreview(container, {adapter: fakeFactory().factory})
    thumb("k1").click()
    await tick()
    thumb("k2").click()
    await tick()
    expect(title()).toBe("Fresh")
    expect(thumb("k2").getAttribute("aria-expanded")).toBe("true")
    expect(thumb("k1").getAttribute("aria-expanded")).toBe("false")
  })

  it("closes on a second press of the open thumbnail", async () => {
    const {container} = page()
    bindClipPreview(container, {adapter: fakeFactory().factory})
    thumb("k1").click()
    await tick()
    thumb("k1").click()
    expect(container.hidden).toBe(true)
    expect(thumb("k1").getAttribute("aria-expanded")).toBe("false")
  })

  it("closes when the open clip is removed", async () => {
    const {container} = page()
    document.getElementById("clip-list")!.insertAdjacentHTML("beforeend", row("k2", "Fresh", false, 1))
    bindClipPreview(container, {adapter: fakeFactory().factory})
    thumb("k2").click()
    await tick()
    document.getElementById("clip-row-k2")!.remove()
    await settle()
    expect(container.hidden).toBe(true)
  })

  it("never dirties the form and leaves the draft loop alone", async () => {
    const {container, form} = page()
    bindClipPreview(container, {adapter: fakeFactory().factory})
    thumb("k1").click()
    await tick()
    document.getElementById("clip-preview-player-speed-0.5")!.click()
    expect(isDirty(form)).toBe(false)
    expect(readClip(document.getElementById("clip-row-k1")!).loop).toBe(false)
    expect(container.querySelectorAll("[name]").length).toBe(0)
  })
})

describe("clip preview without start, end or name (#70)", () => {
  it("reads empty times as null and takes the name the row shows", () => {
    document.body.innerHTML = `
      <li id="clip-row-k2" class="clip-row">
        <input type="hidden" name="exercise[clips][0][video_id]" value="dQw4w9WgXcQ">
        <input type="hidden" name="exercise[clips][0][start_seconds]" value="">
        <input type="hidden" name="exercise[clips][0][end_seconds]" value="">
        <input type="hidden" name="exercise[clips][0][name]" value="">
        <input type="hidden" name="exercise[clips][0][loop]" value="false">
        <p class="clip-name">Clip 1</p>
      </li>`
    const el = document.getElementById("clip-row-k2") as HTMLElement
    expect(readClip(el)).toEqual({key: "k2", videoId: "dQw4w9WgXcQ", start: null, end: null, name: "Clip 1", loop: false})
  })
})
