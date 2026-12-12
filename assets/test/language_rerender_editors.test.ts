import {afterEach, beforeEach, describe, expect, it} from "vitest"
import {mountEditor as mountTab, type EditorHandle as TabHandle} from "../js/tablature/editor"
import {mountEditor as mountFret, type EditorHandle as FretHandle} from "../js/fretboard/editor"
import {ExerciseEditor} from "../js/exercise_editor"

const lang = (value: string) => {
  document.documentElement.lang = value
  window.dispatchEvent(new CustomEvent("fm:language-changed"))
}
const text = (selector: string) => document.querySelector(selector)?.textContent ?? ""

beforeEach(() => {
  document.documentElement.lang = "pt-BR"
  document.body.innerHTML = ""
})

describe("tablature editor", () => {
  let handle: TabHandle
  afterEach(() => handle?.destroy())

  function mount() {
    document.body.innerHTML = `<form id="exercise-form"><div id="tablature-editor" data-initial='${JSON.stringify({tuning: "standard", signature: "4/4", measures: 2, notes: []})}'>
      <input type="hidden" id="exercise_tuning"><input type="hidden" id="exercise_tablature"></div></form>`
    handle = mountTab(document.getElementById("tablature-editor") as HTMLElement)
  }

  it("re-renders labels and keeps the notes and selection", () => {
    mount()
    document.getElementById("tablature-digit-5")!.click()
    ;(document.querySelector("#tab-cell-1-1") as HTMLElement).click()
    document.getElementById("tablature-digit-5")!.click()
    const before = JSON.stringify(handle.state())
    const stored = (document.getElementById("exercise_tablature") as HTMLInputElement).value
    expect(text("#tablature-clear")).toBe("Limpar")

    lang("en-US")

    expect(text("#tablature-clear")).toBe("Clear")
    expect(text("#tablature-add-measure")).not.toBe("")
    expect(document.getElementById("tablature-prev")?.getAttribute("aria-label")).toBe("Previous position")
    expect(JSON.stringify(handle.state())).toBe(before)
    expect((document.getElementById("exercise_tablature") as HTMLInputElement).value).toBe(stored)
    expect(text("#tab-cell-1-1 .tab-fret")).toBe("5")
  })

  it("stops after destroy", () => {
    mount()
    handle.destroy()
    lang("en-US")
    expect(text("#tablature-clear")).toBe("Limpar")
  })
})

describe("fretboard editor", () => {
  let handle: FretHandle
  afterEach(() => handle?.destroy())

  function mount() {
    document.body.innerHTML = `<form id="exercise-form"><div id="fretboard-editor" data-initial="blank" data-tuning="standard">
      <input type="hidden" id="exercise_fretboard"></div></form>`
    handle = mountFret(document.getElementById("fretboard-editor") as HTMLElement)
  }

  it("re-renders labels and keeps the diagram state", () => {
    mount()
    document.getElementById("fretboard-mode-scale")!.click()
    document.getElementById("fretboard-mirror")!.click()
    const stored = (document.getElementById("exercise_fretboard") as HTMLInputElement).value
    const before = JSON.stringify(handle.state())
    expect(text("#fretboard-mirror")).toBe("Espelhar para canhotos")

    lang("en-US")

    expect(text("#fretboard-mirror")).toBe("Mirror for left-handed")
    expect(text("#fretboard-start")).toBe("Start from current scale/chord")
    expect(JSON.stringify(handle.state())).toBe(before)
    expect((document.getElementById("exercise_fretboard") as HTMLInputElement).value).toBe(stored)
    expect(document.getElementById("fretboard-mirror")?.getAttribute("aria-pressed")).toBe("true")
  })

  it("stops after destroy", () => {
    mount()
    handle.destroy()
    lang("en-US")
    expect(document.getElementById("fretboard-mirror")).toBeNull()
  })
})

describe("exercise editor hook", () => {
  it("re-renders the summary in the new language and stops after destroy", () => {
    document.body.innerHTML = `
      <form id="exercise-form"><input name="exercise[name]" value="Scales"><input id="exercise_tablature" value='{"notes":[]}'></form>
      <div id="exercise-summary" data-categories="{}"><span id="summary-tablature-state"></span></div>
      <div id="exercise-save-indicator"></div>`
    const form = document.getElementById("exercise-form") as HTMLFormElement
    const hook = Object.assign(Object.create(ExerciseEditor), {el: form})
    hook.mounted()
    const state = () => document.getElementById("summary-tablature-state")!.textContent
    const before = state()
    lang("en-US")
    expect(state()).not.toBe(before)
    expect((form.elements.namedItem("exercise[name]") as HTMLInputElement).value).toBe("Scales")
    hook.destroyed()
    const after = state()
    lang("pt-BR")
    expect(state()).toBe(after)
  })
})
