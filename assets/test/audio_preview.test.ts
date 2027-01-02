import {afterEach, beforeEach, describe, expect, it, vi} from "vitest"
import {bindAudioPreview, readAudio} from "../js/audio_preview"
import {isDirty} from "../js/exercise_editor"
import {fakeAudioFactory} from "./support/fake_audio"

const row = (key: string, loop = false) => `
  <li id="audio-row-${key}" class="audio-row">
    <input type="hidden" name="exercise[audio_items][0][key]" value="${key}">
    <input type="hidden" name="exercise[audio_items][0][url]" value="https://site.com/${key}.mp3">
    <input type="hidden" name="exercise[audio_items][0][start_seconds]" value="10">
    <input type="hidden" name="exercise[audio_items][0][end_seconds]" value="">
    <input type="hidden" name="exercise[audio_items][0][name]" value="">
    <input type="hidden" name="exercise[audio_items][0][kind]" value="reference">
    <input type="hidden" name="exercise[audio_items][0][loop]" value="${loop}">
    <button type="button" id="audio-preview-open-${key}" data-audio-preview-key="${key}" aria-expanded="false">Play</button>
    <p class="audio-name">site.com</p>
    <span class="audio-source">site.com</span>
  </li>`

function page() {
  document.body.innerHTML = `
    <form id="exercise-form" data-baseline='${JSON.stringify({audio_items: [["https://site.com/k1.mp3", 10, null, null, "reference", false]]})}'>
      <input name="exercise[name]" value="">
      <input name="exercise[default_duration_minutes]" value="">
      <input name="exercise[default_start_bpm]" value="">
      <input name="exercise[default_target_bpm]" value="">
      <input name="exercise[instructions]" value="">
      <section id="audio-section">
        <ol id="audio-list">${row("k1")}</ol>
        <div id="audio-preview" hidden></div>
      </section>
    </form>`
  return {
    form: document.getElementById("exercise-form") as HTMLFormElement,
    container: document.getElementById("audio-preview") as HTMLElement,
  }
}

beforeEach(() => vi.useFakeTimers())
afterEach(() => vi.useRealTimers())

async function settle() {
  vi.useRealTimers()
  await new Promise(resolve => setTimeout(resolve, 10))
  vi.useFakeTimers()
}
const open = (key: string) => document.getElementById(`audio-preview-open-${key}`)!
const $ = (id: string) => document.getElementById(id)

describe("audio preview (#70)", () => {
  it("reads the draft values of a row", () => {
    page()
    expect(readAudio($("audio-row-k1")!)).toEqual({
      key: "k1",
      url: "https://site.com/k1.mp3",
      start: 10,
      end: null,
      name: "site.com",
      kind: "reference",
      domain: "site.com",
      loop: false,
    })
  })

  it("stays closed on mount and requests nothing", async () => {
    const {container} = page()
    const fake = fakeAudioFactory()
    const peaks = vi.fn(async () => null)
    bindAudioPreview(container, {adapter: fake.factory, waveform: peaks})
    await vi.advanceTimersByTimeAsync(500)
    expect(fake.instances).toHaveLength(0)
    expect(peaks).not.toHaveBeenCalled()
    expect(container.hidden).toBe(true)
  })

  it("opens on the row button, plays that item, and has no loop button of its own", async () => {
    const {container, form} = page()
    const fake = fakeAudioFactory()
    bindAudioPreview(container, {adapter: fake.factory, waveform: false})
    open("k1").click()
    await vi.advanceTimersByTimeAsync(500)

    expect(container.hidden).toBe(false)
    expect(fake.last().sources).toEqual(["https://site.com/k1.mp3"])
    expect($("audio-preview-player-player")!.dataset.status).toBe("playing")
    expect($("audio-preview-player-loop")).toBeNull()
    expect($("audio-preview-player-speeds")).not.toBeNull()
    expect($("audio-preview-player-progress")!.hidden).toBe(false)
    expect(open("k1").getAttribute("aria-expanded")).toBe("true")
    expect(isDirty(form)).toBe(false)

    open("k1").click()
    expect(container.hidden).toBe(true)
    expect(open("k1").getAttribute("aria-expanded")).toBe("false")
  })

  it("follows the row's loop toggle and closes when the row goes away", async () => {
    const {container} = page()
    bindAudioPreview(container, {adapter: fakeAudioFactory().factory, waveform: false})
    open("k1").click()
    await vi.advanceTimersByTimeAsync(200)

    const loop = document.querySelector<HTMLInputElement>('input[name$="[loop]"]')!
    loop.setAttribute("value", "true")
    loop.value = "true"
    await settle()
    expect(container.hidden).toBe(false)

    $("audio-row-k1")!.remove()
    await settle()
    expect(container.hidden).toBe(true)
  })

  it("shows the waveform once the host gives peaks, else the bar", async () => {
    const {container} = page()
    const peaks = vi.fn(async () => [0.5, 1])
    bindAudioPreview(container, {adapter: fakeAudioFactory().factory, waveform: peaks})
    open("k1").click()
    await vi.advanceTimersByTimeAsync(500)

    expect(peaks).toHaveBeenCalledWith("https://site.com/k1.mp3")
    expect($("audio-preview-player-waveform")!.hidden).toBe(false)
    expect($("audio-preview-player-progress")!.hidden).toBe(true)
  })
})

describe("audio controls locked on Free (069, US4)", () => {
  const LOCKED = JSON.stringify(["add_backing_audio", "edit_caged"])
  const explanation = () => document.getElementById("pro-explanation")

  function lockedPage(locked = LOCKED) {
    const {form, container} = page()
    container.dataset.lockedTools = locked
    const list = document.getElementById("audio-list")!
    list.dataset.proRow = ""
    list.querySelector("li")!.insertAdjacentHTML(
      "beforeend",
      `<button type="button" id="audio-kind-k1">Reference</button>
       <button type="button" id="audio-loop-k1" aria-pressed="false">Loop</button>
       <button type="button" id="audio-remove-k1">Remove</button>`,
    )
    document.getElementById("audio-section")!.insertAdjacentHTML(
      "beforeend",
      `<fieldset id="audio-fields" data-pro-row><input name="audio[url]"><button type="submit" form="audio-form" id="add-audio">Add</button></fieldset>`,
    )
    document.body.insertAdjacentHTML("beforeend", `<form id="audio-form"></form>`)
    const clicks: string[] = []
    document.body.addEventListener("click", event => clicks.push((event.target as Element).closest("button")?.id ?? ""))
    return {form, container, clicks}
  }

  afterEach(() => {
    explanation()?.remove()
    vi.useRealTimers()
  })

  it("tags Add and the row's kind and loop chips, not play or remove", () => {
    const {container} = lockedPage()
    bindAudioPreview(container, {adapter: fakeAudioFactory().factory, waveform: false})
    for (const id of ["add-audio", "audio-kind-k1", "audio-loop-k1"]) expect($(`${id}-pro-tag`)?.textContent).toBe("Pro")
    expect($("audio-preview-open-k1")!.querySelector(".tag")).toBeNull()
    expect($("audio-remove-k1-pro-tag")).toBeNull()
  })

  it("Add opens the explanation after the fields and neither submits nor reaches other handlers", () => {
    const {container, form} = lockedPage()
    bindAudioPreview(container, {adapter: fakeAudioFactory().factory, waveform: false})
    const submitted = vi.fn((event: Event) => event.preventDefault())
    document.getElementById("audio-form")!.addEventListener("submit", submitted)

    $("add-audio")!.click()
    expect(explanation()?.dataset.capability).toBe("add_backing_audio")
    expect($("audio-fields")!.nextElementSibling).toBe(explanation())
    expect(submitted).not.toHaveBeenCalled()
    expect(isDirty(form)).toBe(false)
  })

  it("a submit of the add form (Enter in a field) explains and never reaches the form handlers", () => {
    const {container} = lockedPage()
    bindAudioPreview(container, {adapter: fakeAudioFactory().factory, waveform: false})
    const reached = vi.fn()
    document.getElementById("audio-form")!.addEventListener("submit", reached)
    document.getElementById("audio-form")!.dispatchEvent(new Event("submit", {bubbles: true, cancelable: true}))
    expect(reached).not.toHaveBeenCalled()
    expect(explanation()).not.toBeNull()
  })

  it("the kind toggle and loop chip explain without reaching other click handlers", () => {
    const {container, clicks} = lockedPage()
    bindAudioPreview(container, {adapter: fakeAudioFactory().factory, waveform: false})
    $("audio-kind-k1")!.click()
    expect(explanation()).not.toBeNull()
    $("audio-loop-k1")!.click()
    expect(document.querySelectorAll("#pro-explanation")).toHaveLength(1)
    expect(clicks).toEqual([])
  })

  it("remove and play keep working", async () => {
    const {container, clicks} = lockedPage()
    bindAudioPreview(container, {adapter: fakeAudioFactory().factory, waveform: false})
    $("audio-remove-k1")!.click()
    expect(clicks).toEqual(["audio-remove-k1"])
    open("k1").click()
    await vi.advanceTimersByTimeAsync(200)
    expect(container.hidden).toBe(false)
    expect(explanation()).toBeNull()
  })

  it("nothing locked: no tag and Add acts", () => {
    const {container, clicks} = lockedPage("[]")
    bindAudioPreview(container, {adapter: fakeAudioFactory().factory, waveform: false})
    expect(document.querySelector("[id$='-pro-tag']")).toBeNull()
    $("add-audio")!.click()
    expect(clicks).toEqual(["add-audio"])
    expect(explanation()).toBeNull()
  })
})
