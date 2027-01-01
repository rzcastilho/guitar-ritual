import {afterEach, beforeEach, describe, expect, it} from "vitest"
import {mountEditor as mountTab, type EditorHandle as TabHandle} from "../js/tablature/editor"
import {mountEditor as mountFret, type EditorHandle as FretHandle} from "../js/fretboard/editor"
import {ExerciseEditor} from "../js/exercise_editor"
import {closeExplanation} from "../js/pro_tools"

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
    document.body.innerHTML = `<form id="exercise-form"><div id="tablature-editor" data-initial='${JSON.stringify({tuning: "standard", tablatures: [{label: null, signature: "4/4", measures: 2, tempo_hint: null, notes: []}]})}'>
      <input type="hidden" id="exercise_tuning"><input type="hidden" id="exercise_tablatures"></div></form>`
    handle = mountTab(document.getElementById("tablature-editor") as HTMLElement)
  }

  it("re-renders labels and keeps the notes and selection", () => {
    mount()
    document.getElementById("tablature-digit-5")!.click()
    ;(document.querySelector("#tab-cell-1-1") as HTMLElement).click()
    document.getElementById("tablature-digit-5")!.click()
    const before = JSON.stringify(handle.state())
    const stored = (document.getElementById("exercise_tablatures") as HTMLInputElement).value
    expect(text("#tablature-clear")).toBe("Limpar")

    lang("en-US")

    expect(text("#tablature-clear")).toBe("Clear")
    expect(text("#tablature-add-measure")).not.toBe("")
    expect(document.getElementById("tablature-prev")?.getAttribute("aria-label")).toBe("Previous position")
    expect(JSON.stringify(handle.state())).toBe(before)
    expect((document.getElementById("exercise_tablatures") as HTMLInputElement).value).toBe(stored)
    expect(text("#tab-cell-1-1 .tab-fret")).toBe("5")
  })

  it("re-renders the strip, the placeholder tab and the field labels, then keeps the selection", () => {
    mount()
    expect(text("#tablature-tab-0")).toBe("Tablatura")
    expect(text("#tablature-add")).toBe("Adicionar tablatura")
    expect(document.getElementById("tablature-tabs")?.getAttribute("aria-label")).toBe("Tablaturas")
    expect(text("label[for=tablature-label]")).toBe("Nome")
    document.getElementById("tablature-add")!.click()
    document.getElementById("tablature-add-blank")?.click()
    expect(document.querySelectorAll("#tablature-tabs [role=tab]")).toHaveLength(2)
    expect(text("#tablature-tab-0")).toBe("Variação 1")

    lang("en-US")

    expect(text("#tablature-tab-0")).toBe("Variação 1")
    expect(document.getElementById("tablature-tab-1")?.getAttribute("aria-selected")).toBe("true")
    expect(text("#tablature-add")).toBe("Add tablature")
    expect(document.getElementById("tablature-tabs")?.getAttribute("aria-label")).toBe("Tablatures")
    expect(text("label[for=tablature-label]")).toBe("Label")
    expect(text("label[for=tablature-tempo-hint]")).toBe("Tempo (BPM)")
    expect(document.getElementById("tablature-move-earlier")?.getAttribute("aria-label")).toBe("Move Variação 2 earlier")
  })

  it("re-renders the placeholder tab of an unlabeled tablature", () => {
    mount()
    lang("en-US")
    expect(text("#tablature-tab-0")).toBe("Tablature")
  })

  it("re-renders the error text of an invalid label", () => {
    mount()
    const label = document.getElementById("tablature-label") as HTMLInputElement
    label.value = "a".repeat(41)
    label.dispatchEvent(new Event("input", {bubbles: true}))
    expect(text("#tablature-label-error")).toBe("Use até 40 caracteres")
    lang("en-US")
    expect(text("#tablature-label-error")).toBe("Use up to 40 characters")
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
