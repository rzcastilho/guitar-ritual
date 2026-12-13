import {afterEach, beforeEach, describe, expect, it} from "vitest"
import {mountEditor, type EditorHandle} from "../js/chords/editor"
import {isDirty} from "../js/exercise_editor"
import type {Chord} from "../js/chords/model"
import {PRESETS} from "../js/chords/presets"

let handle: EditorHandle | null = null
let events: boolean[] = []

function page(initial: Chord[] = []) {
  document.documentElement.lang = "en"
  document.body.innerHTML = `
    <form id="exercise-form">
      <div id="chord-editor" data-initial='${JSON.stringify(initial)}'>
        <input type="hidden" id="exercise_chords" name="exercise[chords]">
      </div>
    </form>`
  events = []
  document.getElementById("exercise-form")!.addEventListener("fm:chords-change", (e) => events.push((e as CustomEvent<{draftTouched: boolean}>).detail.draftTouched))
  handle = mountEditor(document.getElementById("chord-editor") as HTMLElement)
}

const $ = <T extends HTMLElement>(selector: string) => document.querySelector(selector) as T
const has = (selector: string) => document.querySelector(selector) !== null
const click = (selector: string) => $(selector).click()
const stored = () => JSON.parse($<HTMLInputElement>("#exercise_chords").value) as Chord[]

function type(selector: string, value: string) {
  const input = $<HTMLInputElement>(selector)
  input.value = value
  input.dispatchEvent(new Event("input", {bubbles: true}))
}

beforeEach(() => {
  document.body.innerHTML = ""
})

afterEach(() => {
  handle?.destroy()
  handle = null
})

describe("structure", () => {
  it("renders the ids of the UI contract", () => {
    page()
    for (const id of [
      "chord-draw", "chord-draft-heading", "chord-presets", "chord-preset-C", "chord-preset-Bm", "chord-name", "chord-fret",
      "chord-fret-down", "chord-fret-up", "chord-fret-value", "chord-help", "chord-box", "chord-marker-6", "chord-marker-1",
      "chord-cell-6-1", "chord-cell-1-5", "chord-fingers", "chord-finger-none", "chord-finger-1", "chord-finger-4", "chord-finger-hint",
      "chord-barre", "chord-barre-fret", "chord-barre-from", "chord-error", "chord-add", "chord-limit", "chord-reset",
      "chord-list", "chord-list-heading", "chord-list-empty",
    ]) {
      expect(has(`#${id}`), id).toBe(true)
    }
    expect($("#chord-draft-heading").textContent).toBe("New chord")
    expect($("#chord-add").textContent).toBe("Add chord")
    expect($("#chord-reset").textContent).toBe("Clear")
  })

  it("writes the empty list and shows the empty note", () => {
    page()
    expect($<HTMLInputElement>("#exercise_chords").value).toBe("[]")
    expect($("#chord-list-empty").hidden).toBe(false)
    expect($("#chord-limit").hidden).toBe(true)
  })

  it("has one barre item per row and per string, labelled by real fret and ordinal", () => {
    page()
    click("#chord-fret-up")
    click("#chord-fret-up")
    click("#chord-barre")
    expect($("#chord-barre-fret").hidden).toBe(false)
    expect($("#chord-barre-fret-1").textContent).toBe("3")
    expect($("#chord-barre-fret-5").textContent).toBe("7")
    expect($("#chord-barre-from-6").textContent).toBe("6th")
    expect(has("#chord-barre-from-2")).toBe(true)
    expect(has("#chord-barre-from-1")).toBe(false)
  })
})

describe("drawing", () => {
  it("adds a preset chord to the list and the hidden input", () => {
    page()
    click("#chord-preset-Am")
    expect($<HTMLInputElement>("#chord-name").value).toBe("Am")
    click("#chord-add")
    expect(stored()).toEqual([PRESETS.Am])
    expect(has("#chord-card-0")).toBe(true)
    expect($<HTMLInputElement>("#chord-name").value).toBe("")
    expect($("#chord-list-empty").hidden).toBe(true)
  })

  it("never writes the draft into the hidden input", () => {
    page()
    type("#chord-name", "Dm")
    click("#chord-cell-4-2")
    expect($<HTMLInputElement>("#exercise_chords").value).toBe("[]")
  })

  it("draws by cells and markers, with a finger and a barre", () => {
    page()
    type("#chord-name", "Fmaj")
    click("#chord-marker-6")
    click("#chord-cell-5-3")
    click("#chord-finger-3")
    click("#chord-barre")
    click("#chord-barre-from-5")
    click("#chord-barre-fret-2")
    click("#chord-add")
    expect(stored()).toEqual([
      {
        name: "Fmaj",
        starting_fret: 1,
        strings: [{state: "open"}, {state: "fretted", row: 3, finger: 3}, {state: "muted"}, {state: "muted"}, {state: "muted"}, {state: "muted"}],
        barre: {row: 2, from: 5},
      },
    ])
  })

  it("steps the starting fret within 1–15", () => {
    page()
    expect($<HTMLButtonElement>("#chord-fret-down").disabled).toBe(true)
    for (let i = 0; i < 20; i++) click("#chord-fret-up")
    expect($("#chord-fret-value").textContent).toBe("15")
    expect($<HTMLButtonElement>("#chord-fret-up").disabled).toBe(true)
  })

  it("enables the finger chips only for a ringed fretted note", () => {
    page()
    expect($<HTMLButtonElement>("#chord-finger-2").disabled).toBe(true)
    expect($("#chord-finger-hint").hidden).toBe(false)
    click("#chord-cell-3-2")
    expect($<HTMLButtonElement>("#chord-finger-2").disabled).toBe(false)
    expect($("#chord-finger-hint").hidden).toBe(true)
    click("#chord-finger-2")
    expect($("#chord-finger-2").getAttribute("aria-pressed")).toBe("true")
    click("#chord-finger-none")
    expect($("#chord-finger-none").getAttribute("aria-pressed")).toBe("true")
  })
})

describe("errors", () => {
  it("announces the name error first, in a role=alert region, and clears it on the next change", () => {
    page()
    expect($("#chord-error").getAttribute("role")).toBe("alert")
    click("#chord-add")
    expect($("#chord-error").hidden).toBe(false)
    expect($("#chord-error").textContent).toBe("Give the chord a name, for example Am7.")
    type("#chord-name", "Am7")
    expect($("#chord-error").hidden).toBe(true)
    click("#chord-add")
    expect($("#chord-error").textContent).toBe("Mark at least one fret on the diagram.")
    click("#chord-cell-1-1")
    expect($("#chord-error").textContent).toBe("")
    expect(stored()).toEqual([])
  })

  it("limits the name to 30 characters", () => {
    page()
    expect($("#chord-name").getAttribute("maxlength")).toBe("30")
    type("#chord-name", "x".repeat(45))
    expect($<HTMLInputElement>("#chord-name").value).toHaveLength(30)
  })
})

describe("list", () => {
  const list = ["A", "B", "C"].map((name) => ({...PRESETS.Em, name}))

  it("renders one card per chord with a single role=img box", () => {
    page(list)
    for (const i of [0, 1, 2]) {
      expect(has(`#chord-card-${i}`)).toBe(true)
      expect($(`#chord-card-${i}`).querySelectorAll('[role="img"]')).toHaveLength(1)
    }
  })

  it("moves, and disables the unavailable move at the ends", () => {
    page(list)
    expect($<HTMLButtonElement>("#chord-card-0-before").disabled).toBe(true)
    expect($<HTMLButtonElement>("#chord-card-2-after").disabled).toBe(true)
    click("#chord-card-2-before")
    expect(stored().map((c) => c.name)).toEqual(["A", "C", "B"])
    click("#chord-card-0-after")
    expect(stored().map((c) => c.name)).toEqual(["C", "A", "B"])
    expect($("#chord-card-1-before").getAttribute("aria-label")).toBe("Move A earlier")
  })

  it("removes a chord", () => {
    page(list)
    expect($("#chord-card-1-remove").getAttribute("aria-label")).toBe("Remove B")
    click("#chord-card-1-remove")
    expect(stored().map((c) => c.name)).toEqual(["A", "C"])
  })

  it("edits a chord in place and cancels without changing the list", () => {
    page(list)
    click("#chord-card-1-edit")
    expect($("#chord-draft-heading").textContent).toBe("Editing B")
    expect($("#chord-add").textContent).toBe("Save chord")
    expect($("#chord-reset").textContent).toBe("Cancel editing")
    expect($("#chord-card-1").dataset.editing).toBe("true")
    type("#chord-name", "Bsus")
    click("#chord-reset")
    expect(stored().map((c) => c.name)).toEqual(["A", "B", "C"])
    click("#chord-card-1-edit")
    type("#chord-name", "Bsus")
    click("#chord-add")
    expect(stored().map((c) => c.name)).toEqual(["A", "Bsus", "C"])
    expect($("#chord-draft-heading").textContent).toBe("New chord")
  })

  it("disables Add at 12 chords with the hint, but keeps saving an edit possible", () => {
    page(Array.from({length: 12}, (_, i) => ({...PRESETS.Em, name: `E${i}`})))
    expect($<HTMLButtonElement>("#chord-add").disabled).toBe(true)
    expect($("#chord-limit").hidden).toBe(false)
    expect($("#chord-limit").textContent).toBe("Up to 12 chords per exercise.")
    click("#chord-card-0-edit")
    expect($<HTMLButtonElement>("#chord-add").disabled).toBe(false)
    expect($("#chord-limit").hidden).toBe(true)
  })
})

describe("change events and the server", () => {
  it("reports draftTouched with every change", () => {
    page()
    type("#chord-name", "A")
    expect(events.at(-1)).toBe(true)
    click("#chord-cell-1-1")
    click("#chord-add")
    expect(events.at(-1)).toBe(false)
    expect(document.getElementById("chord-editor")!.dataset.draftTouched).toBe("false")
  })

  it("marks the exercise form dirty for a touched draft and for a changed list", () => {
    page()
    const form = document.getElementById("exercise-form") as HTMLFormElement
    form.dataset.baseline = JSON.stringify({chords: []})
    expect(isDirty(form)).toBe(false)
    type("#chord-name", "A")
    expect(isDirty(form)).toBe(true)
    click("#chord-cell-1-1")
    click("#chord-add")
    expect(isDirty(form)).toBe(true)
    form.dataset.baseline = JSON.stringify({chords: stored()})
    expect(isDirty(form)).toBe(false)
  })

  it("adopts the stored list on chords:stored, resets the draft and clears touched", () => {
    page([PRESETS.C])
    click("#chord-card-0-edit")
    type("#chord-name", "Changed")
    handle?.adopt(JSON.stringify([PRESETS.G, PRESETS.D]))
    expect(stored().map((c) => c.name)).toEqual(["G", "D"])
    expect($<HTMLInputElement>("#chord-name").value).toBe("")
    expect($("#chord-draft-heading").textContent).toBe("New chord")
    expect(document.getElementById("chord-editor")!.dataset.draftTouched).toBe("false")
    expect(handle?.state().touched).toBe(false)
  })

  it("keeps the focus on the pressed cell after it redraws", () => {
    page()
    $<HTMLButtonElement>("#chord-cell-2-3").focus()
    click("#chord-cell-2-3")
    expect(document.activeElement?.id).toBe("chord-cell-2-3")
  })
})
