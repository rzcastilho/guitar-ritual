import {afterEach, beforeEach, describe, expect, it} from "vitest"
import {mountEditor, type EditorHandle} from "../js/chords/editor"
import {isDirty} from "../js/exercise_editor"
import type {Chord} from "../js/chords/model"
import {PRESETS} from "./support/chord_presets"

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

function choose(selector: string, value: string) {
  const select = $<HTMLSelectElement>(selector)
  select.value = value
  select.dispatchEvent(new Event("change", {bubbles: true}))
}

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

describe("label mode placement", () => {
  const withSlot = (initial: Chord[] = []) => {
    document.documentElement.lang = "en"
    document.body.innerHTML = `
      <section id="exercise-chords">
        <div class="section-head"><div id="chord-labels-slot" phx-update="ignore"></div></div>
        <div id="chord-editor" data-initial='${JSON.stringify(initial)}'>
          <input type="hidden" id="exercise_chords" name="exercise[chords]">
        </div>
      </section>`
    handle = mountEditor(document.getElementById("chord-editor") as HTMLElement)
  }

  it("mounts the label mode in the section head slot with the 'Show inside the notes' label", () => {
    withSlot()
    expect(has("#chord-labels-slot #chord-labels")).toBe(true)
    expect(has("#chord-editor #chord-labels")).toBe(false)
    expect($("#chord-labels-label").textContent).toBe("Show inside the notes")
  })

  it("keeps a single label mode after the editor is mounted again", () => {
    withSlot()
    handle?.destroy()
    expect($("#chord-labels-slot").children).toHaveLength(0)
    handle = mountEditor(document.getElementById("chord-editor") as HTMLElement)
    expect(document.querySelectorAll("#chord-labels")).toHaveLength(1)
  })
})

describe("structure", () => {
  it("renders the ids of the UI contract", () => {
    page()
    for (const id of [
      "chord-draw", "chord-draft-heading", "chord-root", "chord-variation", "chord-shapes", "chord-shape-0", "chord-name", "chord-fret",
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
  it("builds Am7 from a suggested shape and adds it", () => {
    page()
    choose("#chord-root", "A")
    choose("#chord-variation", "m7")
    expect($<HTMLInputElement>("#chord-name").value).toBe("Am7")
    expect($("#chord-shapes-label").textContent).toBe("Suggested shapes for Am7")
    expect($("#chord-shape-0").getAttribute("aria-pressed")).toBe("false")
    click("#chord-shape-0")
    expect($("#chord-shape-0").getAttribute("aria-pressed")).toBe("true")
    expect($<HTMLInputElement>("#chord-name").value).toBe("Am7")
    click("#chord-add")
    expect(stored()).toHaveLength(1)
    expect(stored()[0]).toMatchObject({name: "Am7", root: "A", variation: "m7"})
    expect($("#chord-added").classList.contains("inline-confirmation")).toBe(true)
    expect($("#chord-added").hidden).toBe(false)
    expect($("#chord-added").textContent).toBe("Chord added.")
    click("#chord-fret-up")
    expect($("#chord-added").hidden).toBe(true)
    expect($<HTMLSelectElement>("#chord-root").value).toBe("A")
    expect($<HTMLSelectElement>("#chord-variation").value).toBe("m7")
    expect($<HTMLInputElement>("#chord-name").value).toBe("Am7")
    expect($("#chord-list-empty").hidden).toBe(true)
  })

  it("has no common-chord chips and offers twelve roots and sixteen variations", () => {
    page()
    expect(has("#chord-presets")).toBe(false)
    expect($("#chord-root").querySelectorAll("option")).toHaveLength(12)
    expect($("#chord-variation").querySelectorAll("option")).toHaveLength(16)
    expect($("#chord-root").querySelectorAll("option")[1].textContent).toBe("C♯")
    expect($("#chord-variation").querySelectorAll("option")[0].textContent).toBe("Major")
    expect($("#chord-variation").querySelectorAll("option")[4].textContent).toBe("Minor 7th (m7)")
  })

  it("shows up to six shapes with an accessible name, or the empty note", () => {
    page()
    expect($("#chord-shapes").querySelectorAll("button").length).toBeGreaterThan(0)
    expect($("#chord-shapes").querySelectorAll("button").length).toBeLessThanOrEqual(6)
    expect($("#chord-shape-0").getAttribute("aria-label")).toMatch(/^C, /)
    expect($("#chord-shapes-empty").hidden).toBe(true)
  })

  it("keeps a custom name across select changes and offers the way back", () => {
    page()
    expect($("#chord-name-auto").hidden).toBe(true)
    type("#chord-name", "My chord")
    expect($("#chord-name-auto").hidden).toBe(false)
    choose("#chord-root", "D")
    expect($<HTMLInputElement>("#chord-name").value).toBe("My chord")
    expect($("#chord-name-auto").textContent).toBe("Back to the automatic name (D)")
    click("#chord-name-auto")
    expect($<HTMLInputElement>("#chord-name").value).toBe("D")
    expect($("#chord-name-auto").hidden).toBe(true)
  })

  it("Clear keeps the root and variation", () => {
    page()
    choose("#chord-root", "A")
    choose("#chord-variation", "m7")
    click("#chord-shape-0")
    click("#chord-reset")
    expect($<HTMLSelectElement>("#chord-root").value).toBe("A")
    expect($<HTMLSelectElement>("#chord-variation").value).toBe("m7")
    expect($<HTMLInputElement>("#chord-name").value).toBe("Am7")
    expect(handle?.state().strings.every((x) => x.state === "muted")).toBe(true)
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
        root: "C",
        variation: "maj",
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
    type("#chord-name", "")
    click("#chord-add")
    expect($("#chord-error").hidden).toBe(false)
    expect($("#chord-error").textContent).toBe("Give the chord a name, for example Am7.")
    type("#chord-name", "Am7")
    expect($("#chord-error").hidden).toBe(true)
    click("#chord-add")
    expect($("#chord-error").textContent).toBe("Mark at least one fret on the diagram or choose a suggested shape.")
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
    expect($<HTMLInputElement>("#chord-name").value).toBe("C")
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

describe("recognition status", () => {
  const draw = (frets: string) => {
    for (const [i, c] of [...frets].entries()) {
      const n = 6 - i
      if (c === "0") click(`#chord-marker-${n}`)
      else if (c !== "x") click(`#chord-cell-${n}-${c}`)
    }
  }

  it("is a polite status line with the Use link outside it", () => {
    page()
    expect($("#chord-heard").getAttribute("role")).toBe("status")
    expect($("#chord-heard").getAttribute("aria-live")).toBe("polite")
    expect($("#chord-heard").contains($("#chord-heard-use"))).toBe(false)
    expect(has("#chord-orientation")).toBe(false)
    expect($("#chord-heard").classList.contains("chord-status")).toBe(true)
  })

  it("has one orientation line and one finger hint: the diagram's caption and the chips' hint", () => {
    page()
    const texts = Array.from(document.querySelectorAll("*")).filter((node) => node.children.length === 0).map((node) => node.textContent)
    expect(texts.filter((text) => text === "Fingers below each string · 6th string on the left")).toHaveLength(1)
    expect(texts.filter((text) => text === "Finger: mark a fret to choose")).toHaveLength(1)
  })

  it("says nothing is heard for a blank draft and hides Use", () => {
    page()
    expect($("#chord-heard").textContent).toBe("No note marked yet.")
    expect($("#chord-heard-use").hidden).toBe(true)
  })

  it("names a single string's note without a chord", () => {
    page()
    click("#chord-marker-1")
    expect($("#chord-heard").textContent).toContain("E")
    expect($("#chord-heard").textContent).toContain("no known chord")
    expect($("#chord-heard-use").hidden).toBe(true)
  })

  it("recognizes 332010 as C/G and adopts it with a custom name", () => {
    page()
    draw("332010")
    expect($("#chord-heard").textContent).toContain("C/G")
    expect($("#chord-heard-use").hidden).toBe(false)
    expect($("#chord-heard-use").textContent).toBe("Use C/G")
    click("#chord-heard-use")
    expect($<HTMLInputElement>("#chord-name").value).toBe("C/G")
    expect($<HTMLSelectElement>("#chord-root").value).toBe("C")
    expect($("#chord-heard-use").hidden).toBe(true)
    expect($("#chord-name-auto").hidden).toBe(false)
  })

  it("recognizes x02210 as Am and xx0212 as D7", () => {
    page()
    draw("x02210")
    expect($("#chord-heard").textContent).toContain("Am")
    click("#chord-reset")
    draw("xx0212")
    expect($("#chord-heard").textContent).toContain("D7")
  })
})

describe("thumb chip", () => {
  it("has a Thumb name, numbered names on 1–4 and stores T", () => {
    page()
    expect($("#chord-finger-T").textContent).toBe("T")
    expect($("#chord-finger-T").getAttribute("aria-label")).toBe("Thumb")
    expect($("#chord-finger-3").getAttribute("aria-label")).toBe("Finger 3")
    click("#chord-cell-3-2")
    click("#chord-finger-T")
    expect($("#chord-finger-T").getAttribute("aria-pressed")).toBe("true")
    click("#chord-add")
    expect(stored()[0].strings[3]).toEqual({state: "fretted", row: 2, finger: "T"})
  })

  it("clears the finger when the cell is pressed again", () => {
    page()
    click("#chord-cell-3-2")
    click("#chord-finger-2")
    click("#chord-cell-3-4")
    click("#chord-finger-none")
    expect($("#chord-finger-none").getAttribute("aria-pressed")).toBe("true")
  })
})
