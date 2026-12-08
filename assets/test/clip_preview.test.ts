import {afterEach, beforeEach, describe, expect, it, vi} from "vitest"
import {bindClipPreview, readClip} from "../js/clip_preview"
import {isDirty} from "../js/exercise_editor"
import {fakeFactory} from "./support/fake_video"

const row = (key: string, name: string, loop = false) => `
  <li id="clip-row-${key}" class="clip-row">
    <input type="hidden" name="exercise[clips][0][key]" value="${key}">
    <input type="hidden" name="exercise[clips][0][video_id]" value="dQw4w9WgXcQ">
    <input type="hidden" name="exercise[clips][0][start_seconds]" value="135">
    <input type="hidden" name="exercise[clips][0][end_seconds]" value="165">
    <input type="hidden" name="exercise[clips][0][name]" value="${name}">
    <input type="hidden" name="exercise[clips][0][loop]" value="false">
    <input type="checkbox" id="clip-loop-${key}" name="exercise[clips][0][loop]" value="true" ${loop ? "checked" : ""}>
    <button type="button" id="clip-preview-${key}" data-clip-preview="${key}">Preview</button>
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

describe("clip preview", () => {
  it("reads the draft values and the live loop checkbox", () => {
    page()
    const el = document.getElementById("clip-row-k1") as HTMLElement
    expect(readClip(el)).toEqual({key: "k1", videoId: "dQw4w9WgXcQ", start: 135, end: 165, name: "Solo", loop: false})
    ;(document.getElementById("clip-loop-k1") as HTMLInputElement).checked = true
    expect(readClip(el).loop).toBe(true)
  })

  it("does not request the platform before the first click, then loads the clip", async () => {
    const {container} = page()
    const fake = fakeFactory()
    const factory = vi.fn(fake.factory)
    bindClipPreview(container, {adapter: factory})
    await vi.advanceTimersByTimeAsync(500)
    expect(factory).not.toHaveBeenCalled()
    expect(document.getElementById("clip-preview-player")).toBeNull()

    document.getElementById("clip-preview-k1")!.click()
    await vi.advanceTimersByTimeAsync(200)
    expect(factory).toHaveBeenCalledTimes(1)
    expect(container.hidden).toBe(false)
    expect(document.getElementById("clip-preview-player")).not.toBeNull()
  })

  it("previews an unsaved clip with a toggled loop", async () => {
    const {container} = page()
    document.getElementById("clip-list")!.insertAdjacentHTML("beforeend", row("k2", "Fresh", true))
    const fake = fakeFactory()
    bindClipPreview(container, {adapter: fake.factory})
    document.getElementById("clip-preview-k2")!.click()
    await vi.advanceTimersByTimeAsync(200)
    expect(document.getElementById("clip-preview-player-title")?.textContent).toBe("Fresh")
    expect(document.getElementById("clip-preview-player-loop")?.getAttribute("aria-pressed")).toBe("true")
  })

  it("closes when the previewed row is removed", async () => {
    const {container} = page()
    const fake = fakeFactory()
    bindClipPreview(container, {adapter: fake.factory})
    document.getElementById("clip-preview-k1")!.click()
    await vi.advanceTimersByTimeAsync(200)
    document.getElementById("clip-row-k1")!.remove()
    vi.useRealTimers()
    await new Promise(resolve => setTimeout(resolve, 10))
    expect(container.hidden).toBe(true)
  })

  it("never dirties the form and leaves the stored loop alone", async () => {
    const {container, form} = page()
    const fake = fakeFactory()
    bindClipPreview(container, {adapter: fake.factory})
    document.getElementById("clip-preview-k1")!.click()
    await vi.advanceTimersByTimeAsync(200)
    document.getElementById("clip-preview-player-loop")!.click()
    document.getElementById("clip-preview-player-play")!.click()
    document.getElementById("clip-preview-player-speed-0.5")!.click()
    expect(isDirty(form)).toBe(false)
    expect((document.getElementById("clip-loop-k1") as HTMLInputElement).checked).toBe(false)
    expect(container.querySelectorAll("[name]").length).toBe(0)
  })
})
