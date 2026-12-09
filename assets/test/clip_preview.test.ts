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
const pick = (key: string) => document.getElementById(`clip-preview-pick-${key}`)!

describe("clip preview", () => {
  it("reads the draft values including the loop flag", () => {
    page()
    const el = document.getElementById("clip-row-k1") as HTMLElement
    expect(readClip(el)).toEqual({key: "k1", videoId: "dQw4w9WgXcQ", start: 135, end: 165, name: "Solo", loop: false})
    ;(el.querySelector('input[name$="[loop]"]') as HTMLInputElement).value = "true"
    expect(readClip(el).loop).toBe(true)
  })

  it("renders no selector with a single clip, and cues it without a platform request", async () => {
    const {container} = page()
    const factory = vi.fn(fakeFactory().factory)
    bindClipPreview(container, {adapter: factory})
    await vi.advanceTimersByTimeAsync(500)
    expect(factory).not.toHaveBeenCalled()
    expect(container.hidden).toBe(false)
    expect(document.getElementById("clip-preview-selector")).toBeNull()
    expect(document.getElementById("clip-preview-player-title")?.textContent).toBe("Solo")
  })

  it("shows a selector with the first clip pressed once there are two clips", async () => {
    const {container} = page()
    document.getElementById("clip-list")!.insertAdjacentHTML("beforeend", row("k2", "Fresh", false, 1))
    bindClipPreview(container, {adapter: fakeFactory().factory})
    await vi.advanceTimersByTimeAsync(500)
    expect(document.getElementById("clip-preview-selector")).not.toBeNull()
    expect(pick("k1").getAttribute("aria-pressed")).toBe("true")
    expect(pick("k1").textContent).toContain("2:15 – 2:45")
  })

  it("loads the platform only on the first play", async () => {
    const {container} = page()
    const factory = vi.fn(fakeFactory().factory)
    bindClipPreview(container, {adapter: factory})
    document.getElementById("clip-preview-player-play")!.click()
    await tick()
    expect(factory).toHaveBeenCalledTimes(1)
  })

  it("loads the picked clip at once, from the draft (unsaved clip, loop on)", async () => {
    const {container} = page()
    document.getElementById("clip-list")!.insertAdjacentHTML("beforeend", row("k2", "Fresh", true, 1))
    const fake = fakeFactory()
    bindClipPreview(container, {adapter: fake.factory})
    pick("k2").click()
    await tick()
    expect(pick("k2").getAttribute("aria-pressed")).toBe("true")
    expect(pick("k1").getAttribute("aria-pressed")).toBe("false")
    expect(document.getElementById("clip-preview-player-title")?.textContent).toBe("Fresh")
    expect(document.getElementById("clip-preview-player-loop")?.getAttribute("aria-pressed")).toBe("true")
  })

  it("adds a newly added clip to the selector", async () => {
    const {container} = page()
    bindClipPreview(container, {adapter: fakeFactory().factory})
    expect(document.getElementById("clip-preview-selector")).toBeNull()
    document.getElementById("clip-list")!.insertAdjacentHTML("beforeend", row("k2", "Fresh", false, 1))
    await settle()
    expect(pick("k2")).not.toBeNull()
    expect(pick("k1").getAttribute("aria-pressed")).toBe("true")
  })

  it("selects the first remaining clip when the selected one is removed", async () => {
    const {container} = page()
    document.getElementById("clip-list")!.insertAdjacentHTML("beforeend", row("k2", "Fresh", false, 1))
    bindClipPreview(container, {adapter: fakeFactory().factory})
    pick("k2").click()
    await tick()
    document.getElementById("clip-row-k2")!.remove()
    await settle()
    expect(container.hidden).toBe(false)
    expect(document.getElementById("clip-preview-selector")).toBeNull()
    expect(document.getElementById("clip-preview-pick-k2")).toBeNull()
    expect(document.getElementById("clip-preview-player-title")?.textContent).toBe("Solo")
  })

  it("hides when the last clip is removed", async () => {
    const {container} = page()
    bindClipPreview(container, {adapter: fakeFactory().factory})
    document.getElementById("clip-row-k1")!.remove()
    await settle()
    expect(container.hidden).toBe(true)
  })

  it("never dirties the form and leaves the draft loop alone", async () => {
    const {container, form} = page()
    bindClipPreview(container, {adapter: fakeFactory().factory})
    await tick()
    document.getElementById("clip-preview-player-loop")!.click()
    document.getElementById("clip-preview-player-speed-0.5")!.click()
    expect(isDirty(form)).toBe(false)
    expect(readClip(document.getElementById("clip-row-k1")!).loop).toBe(false)
    expect(container.querySelectorAll("[name]").length).toBe(0)
  })
})
