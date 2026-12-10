import {afterEach, beforeEach, describe, expect, it} from "vitest"
import {mountEditor, type EditorHandle} from "../js/fretboard/editor"
import {defaultConfig} from "../js/fretboard/model"

let handle: EditorHandle | null = null
let changes = 0

function page(initial: unknown = "blank", tuning = "standard") {
  document.documentElement.lang = "en"
  const data = typeof initial === "string" ? initial : JSON.stringify(initial)
  document.body.innerHTML = `
    <form id="exercise-form">
      <h2 id="fretboard-heading">Fretboard</h2>
      <div id="fretboard-editor" data-initial='${data}' data-tuning="${tuning}">
        <input type="hidden" id="exercise_fretboard" name="exercise[fretboard]">
      </div>
    </form>`
  changes = 0
  document.getElementById("exercise-form")!.addEventListener("fm:fretboard-change", () => (changes += 1))
  handle = mountEditor(document.getElementById("fretboard-editor") as HTMLElement)
}

const $ = <T extends HTMLElement>(selector: string) => document.querySelector(selector) as T
const stored = () => $<HTMLInputElement>("#exercise_fretboard").value
const click = (selector: string) => $(selector).click()
const visible = (selector: string) => !$(selector).hidden

function pick(select: string, value: string) {
  const control = $<HTMLSelectElement>(select)
  control.value = value
  control.dispatchEvent(new Event("change", {bubbles: true}))
}

beforeEach(() => {
  document.body.innerHTML = ""
})

afterEach(() => {
  handle?.destroy()
  handle = null
})

describe("Blank", () => {
  it("shows only the mode control and writes blank", () => {
    page()
    expect(stored()).toBe("blank")
    expect(visible("#fretboard-mode")).toBe(true)
    for (const id of ["root", "chord-root", "scale", "chord"]) {
      expect(visible(`#fretboard-${id}-field`)).toBe(false)
    }
    expect(visible("#fretboard-board")).toBe(false)
    expect(visible("#fretboard-status")).toBe(false)
    expect($("#fretboard-mode-blank").getAttribute("aria-pressed")).toBe("true")
  })
})

describe("modes", () => {
  it("has four mode buttons", () => {
    page()
    const values = [...document.querySelectorAll<HTMLElement>("#fretboard-mode button")].map((b) => b.dataset.value)
    expect(values).toEqual(["blank", "scale", "chord", "both"])
  })

  it("Scale shows root and scale, with the default C major on the board", () => {
    page()
    click("#fretboard-mode-scale")
    expect(JSON.parse(stored())).toMatchObject({mode: "scale", root: 0, scale: "major"})
    expect(visible("#fretboard-root-field")).toBe(true)
    expect(visible("#fretboard-scale-field")).toBe(true)
    expect(visible("#fretboard-chord-field")).toBe(false)
    expect(visible("#fretboard-chord-root-field")).toBe(false)
    expect($("#fretboard-mode-scale").getAttribute("aria-pressed")).toBe("true")
    expect($("#fretboard-board .fb-cell[data-kind]")).toBeTruthy()
    expect($("#fretboard-status").textContent).toContain("C Major (Ionian)")
  })

  it("Chord shows root and chord", () => {
    page()
    click("#fretboard-mode-chord")
    expect(visible("#fretboard-root-field")).toBe(true)
    expect(visible("#fretboard-chord-field")).toBe(true)
    expect(visible("#fretboard-scale-field")).toBe(false)
  })

  it("Scale + chord shows both roots, scale and chord, and names the scale root", () => {
    page()
    click("#fretboard-mode-both")
    expect(visible("#fretboard-chord-root-field")).toBe(true)
    expect(visible("#fretboard-scale-field")).toBe(true)
    expect(visible("#fretboard-chord-field")).toBe(true)
    expect($("#fretboard-root-field .fb-field-label").textContent).toBe("Scale root")
  })

  it("returning to Blank hides everything but the mode and writes blank", () => {
    page(defaultConfig("scale"))
    click("#fretboard-mode-blank")
    expect(stored()).toBe("blank")
    expect(visible("#fretboard-board")).toBe(false)
  })
})

describe("picks", () => {
  it("has 12 chips per root group and the option counts of the catalogs", () => {
    page(defaultConfig("both"))
    expect(document.querySelectorAll("#fretboard-root button")).toHaveLength(12)
    expect(document.querySelectorAll("#fretboard-chord-root button")).toHaveLength(12)
    expect(document.querySelectorAll("#fretboard-scale option")).toHaveLength(12)
    expect(document.querySelectorAll("#fretboard-chord option")).toHaveLength(16)
  })

  it("A Minor pentatonic marks A C D E G", () => {
    page(defaultConfig("scale"))
    click("#fretboard-root-9")
    pick("#fretboard-scale", "minor_pentatonic")
    expect(JSON.parse(stored())).toMatchObject({root: 9, scale: "minor_pentatonic"})
    expect($("#fretboard-root-9").getAttribute("aria-pressed")).toBe("true")
    expect($("#fretboard-root-0").getAttribute("aria-pressed")).toBe("false")
    expect($("#fb-pos-5-0").dataset.family).toBe("root")
    expect($("#fb-pos-5-3").dataset.family).toBe("third")
    expect($("#fb-pos-5-1").hasAttribute("data-kind")).toBe(false)
    expect($("#fretboard-status").textContent).toContain("A Minor pentatonic")
  })

  it("chord pick changes the chord", () => {
    page(defaultConfig("chord"))
    pick("#fretboard-chord", "dom7")
    expect(JSON.parse(stored()).chord).toBe("dom7")
    expect($("#fretboard-status").textContent).toContain("C Dominant 7th")
  })

  it("layers mark scale notes with data-kind scale", () => {
    page({...defaultConfig("both"), chord: "min7", chord_root: 9, root: 0})
    expect(document.querySelector('#fretboard-board [data-kind="scale"]')).toBeTruthy()
    expect(document.querySelector('#fretboard-board [data-kind="chord"]')).toBeTruthy()
  })

  it("dispatches fm:fretboard-change on every change", () => {
    page()
    click("#fretboard-mode-scale")
    click("#fretboard-root-2")
    pick("#fretboard-scale", "dorian")
    expect(changes).toBe(3)
  })
})

describe("degree grid and shortcuts", () => {
  const config = () => JSON.parse(stored())

  it("Show adds an extra, updates the board and the hidden input", () => {
    page({...defaultConfig("scale"), root: 9, scale: "minor_pentatonic"})
    expect($("#fb-pos-5-2").hasAttribute("data-kind")).toBe(false)
    click("#degree-show-2")
    expect(config().extras).toEqual([2])
    expect($("#fb-pos-5-2").dataset.kind).toBe("extra")
    expect($("#degree-show-2").getAttribute("aria-pressed")).toBe("true")
    expect($("#degree-highlight-2").hasAttribute("disabled")).toBe(false)
    click("#degree-show-2")
    expect(config().extras).toEqual([])
  })

  it("Highlight toggles and the disabled buttons do nothing", () => {
    page({...defaultConfig("scale"), root: 9, scale: "minor_pentatonic"})
    click("#degree-highlight-3")
    expect(config().highlights).toEqual([0, 3])
    expect($("#fb-pos-5-3").dataset.highlighted).toBe("true")
    const before = changes
    click("#degree-highlight-0")
    click("#degree-highlight-1")
    click("#degree-show-3")
    expect(changes).toBe(before)
  })

  it("#quick-thirds highlights the thirds", () => {
    page({...defaultConfig("scale"), root: 9, scale: "minor_pentatonic"})
    click("#quick-thirds")
    expect(config().highlights).toEqual([0, 3])
  })

  it("#quick-fifths and #quick-all", () => {
    page({...defaultConfig("scale"), root: 9, scale: "minor_pentatonic"})
    click("#quick-fifths")
    expect(config().highlights).toEqual([0, 7])
    click("#quick-all")
    expect(config().highlights).toEqual([0, 3, 5, 7, 10])
  })

  it("#quick-sevenths swaps for #quick-add-seventh when no seventh is shown", () => {
    page({...defaultConfig("chord"), chord: "diminished"})
    expect(document.querySelector("#quick-sevenths")).toBeNull()
    click("#quick-add-seventh")
    expect(config()).toMatchObject({extras: [10], highlights: [0, 10]})
    expect(document.querySelector("#quick-add-seventh")).toBeNull()
    expect($("#quick-sevenths")).toBeTruthy()
    expect($("#fb-pos-5-1")).toBeTruthy()
  })

  it("has no add-seventh chip for dim7, and disables the third shortcut on sus2", () => {
    page({...defaultConfig("chord"), chord: "dim7"})
    expect(document.querySelector("#quick-add-seventh")).toBeNull()
    pick("#fretboard-chord", "sus2")
    expect($<HTMLButtonElement>("#quick-thirds").disabled).toBe(true)
  })

  it("#quick-reset clears extras and highlights", () => {
    page({...defaultConfig("scale"), extras: [1], highlights: [0, 1, 4]})
    click("#quick-reset")
    expect(config()).toMatchObject({extras: [], highlights: [0]})
  })

  it("is hidden in Blank", () => {
    page()
    expect(visible("#fretboard-degrees-field")).toBe(false)
    expect(visible("#fretboard-quick-field")).toBe(false)
  })
})

describe("reopen", () => {
  it("starts from data-initial with every choice restored", () => {
    const initial = {
      ...defaultConfig("both"),
      root: 9,
      scale: "minor_pentatonic",
      chord_root: 0,
      chord: "maj7",
    }
    page(initial)
    expect($("#fretboard-mode-both").getAttribute("aria-pressed")).toBe("true")
    expect($("#fretboard-root-9").getAttribute("aria-pressed")).toBe("true")
    expect($("#fretboard-chord-root-0").getAttribute("aria-pressed")).toBe("true")
    expect($<HTMLSelectElement>("#fretboard-scale").value).toBe("minor_pentatonic")
    expect($<HTMLSelectElement>("#fretboard-chord").value).toBe("maj7")
    expect(JSON.parse(stored())).toMatchObject({mode: "both", root: 9, scale: "minor_pentatonic"})
    expect(changes).toBe(0)
  })

  it("adopts the stored value without a change event or a view change", () => {
    page(defaultConfig("scale"))
    click("#fretboard-root-4")
    expect(changes).toBe(1)
    handle!.adopt(JSON.stringify({...defaultConfig("scale"), root: 4, extras: [3], highlights: [0, 3]}))
    expect(JSON.parse(stored())).toMatchObject({root: 4, extras: [3], highlights: [0, 3]})
    expect($("#fretboard-root-4").getAttribute("aria-pressed")).toBe("true")
    expect(changes).toBe(1)
  })

  it("adopts the normalized value", () => {
    page(defaultConfig("scale"))
    handle!.adopt(JSON.stringify({...defaultConfig("scale"), extras: [4], highlights: []}))
    expect(JSON.parse(stored())).toMatchObject({extras: [], highlights: [0]})
  })

  it("adopts Blank and keeps the last diagram for the mode switch", () => {
    page({...defaultConfig("scale"), root: 7})
    handle!.adopt("blank")
    expect(stored()).toBe("blank")
    expect(visible("#fretboard-board")).toBe(false)
    click("#fretboard-mode-scale")
    expect(JSON.parse(stored())).toMatchObject({root: 7})
  })

  it("ignores an unreadable stored value", () => {
    page(defaultConfig("scale"))
    handle!.adopt("{nope")
    expect(JSON.parse(stored())).toMatchObject({mode: "scale"})
  })
})

describe("strings, text, mirror, legend, status, tuning", () => {
  it("toggles strings and writes them", () => {
    page(defaultConfig("scale"))
    click("#fretboard-string-2")
    expect($("#fretboard-string-2").getAttribute("aria-pressed")).toBe("false")
    expect(JSON.parse(stored()).strings).toEqual([true, false, true, true, true, true])
    expect($(".fb-row[data-string='2']").dataset.off).toBe("true")
    expect(changes).toBe(1)
  })

  it("all strings off shows the empty status, politely announced", () => {
    page(defaultConfig("scale"))
    for (let s = 1; s <= 6; s++) click(`#fretboard-string-${s}`)
    expect($("#fretboard-status").getAttribute("aria-live")).toBe("polite")
    expect($("#fretboard-status").textContent).toContain("no notes marked")
    expect(document.querySelectorAll("#fretboard-board .fb-cell").length).toBe(108)
  })

  it("switches note text and mirror", () => {
    page(defaultConfig("scale"))
    click("#fretboard-label-note")
    expect($("#fretboard-label-note").getAttribute("aria-pressed")).toBe("true")
    expect(JSON.parse(stored()).label).toBe("note")
    expect($("#fb-pos-1-0").textContent).toBe("E")
    expect($("#fretboard-mirror").getAttribute("aria-pressed")).toBe("false")
    click("#fretboard-mirror")
    expect($("#fretboard-mirror").getAttribute("aria-pressed")).toBe("true")
    expect(JSON.parse(stored()).mirrored).toBe(true)
  })

  it("renders the legend with the present types", () => {
    page(defaultConfig("scale"))
    expect(document.querySelectorAll("#fretboard-legend .fb-legend-item").length).toBeGreaterThan(0)
  })

  it("recomputes on fm:tuning-change without a fretboard change event", () => {
    page(defaultConfig("scale"))
    expect($("#fb-pos-6-0").textContent).not.toBe("")
    document
      .getElementById("exercise-form")!
      .dispatchEvent(new CustomEvent("fm:tuning-change", {bubbles: true, detail: {tuning: "drop_d"}}))
    expect(handle!.state().tuning).toBe("drop_d")
    expect($("#fretboard-board .fb-row[data-string='6'] .fb-string-name").textContent).toBe("D")
    expect(changes).toBe(0)
  })
})

describe("keyboard", () => {
  const press = (key: string) =>
    $("#fretboard-board").dispatchEvent(new KeyboardEvent("keydown", {key, bubbles: true, cancelable: true}))
  const active = () => $("#fretboard-board").getAttribute("aria-activedescendant")

  it("makes the board one tab stop that moves the active position with the arrows", () => {
    page(defaultConfig("scale"))
    expect($("#fretboard-board").getAttribute("tabindex")).toBe("0")
    expect($("#fretboard-board").getAttribute("role")).toBe("group")
    expect(active()).toBe("fb-pos-1-0")
    press("ArrowDown")
    press("ArrowRight")
    expect(active()).toBe("fb-pos-2-1")
    expect($("#fb-pos-2-1").dataset.focused).toBe("true")
    press("ArrowUp")
    press("ArrowUp")
    expect(active()).toBe("fb-pos-1-1")
    expect(changes).toBe(0)
  })

  it("swaps Left and Right when mirrored and stops at the edge", () => {
    page({...defaultConfig("scale"), mirrored: true})
    press("ArrowLeft")
    expect(active()).toBe("fb-pos-1-1")
    press("ArrowRight")
    press("ArrowRight")
    expect(active()).toBe("fb-pos-1-0")
  })

  it("names the string chips by the string name and keeps toggle state", () => {
    page(defaultConfig("scale"))
    expect($("#fretboard-string-1").getAttribute("aria-label")).toBe("String 1, e")
    expect($("#fretboard-string-1").getAttribute("aria-pressed")).toBe("true")
  })
})

describe("fret range region", () => {
  const region = () => JSON.parse(stored()).region
  const type = (selector: string, text: string) => {
    const input = $<HTMLInputElement>(selector)
    input.value = text
    input.dispatchEvent(new Event("change", {bubbles: true}))
  }
  const key = (selector: string, name: string) =>
    $(selector).dispatchEvent(new KeyboardEvent("keydown", {key: name, bubbles: true, cancelable: true}))

  it("shows the region controls for a diagram and none for Blank", () => {
    page()
    expect(visible("#fretboard-region-field")).toBe(false)
    click("#fretboard-mode-scale")
    expect(visible("#fretboard-region-field")).toBe(true)
    expect($("#fretboard-region-hint").textContent).toBe("Shows the notes on every fret, 0 to 17.")
    expect(document.querySelector("#fretboard-fret-from")).toBeNull()
  })

  it("Fret range reveals the steppers, states the frets and dims the rest", () => {
    page(defaultConfig("scale"))
    click("#fretboard-region-frets")
    expect(region()).toMatchObject({kind: "frets", from: 0, to: 17})
    type("#fretboard-fret-from-input", "5")
    type("#fretboard-fret-to-input", "8")
    expect(region()).toMatchObject({from: 5, to: 8})
    expect($("#fretboard-region-hint").textContent).toBe("Frets 5–8")
    expect($("#fretboard-status").textContent).toContain("Frets 5–8")
    expect($("#fb-pos-1-2").dataset.outside).toBe("true")
    expect(changes).toBeGreaterThan(0)
  })

  it("clamps typed values and pushes the other bound", () => {
    page(defaultConfig("scale"))
    click("#fretboard-region-frets")
    type("#fretboard-fret-to-input", "25")
    expect(region().to).toBe(17)
    type("#fretboard-fret-from-input", "-1")
    expect(region().from).toBe(0)
    type("#fretboard-fret-from-input", "10")
    type("#fretboard-fret-to-input", "7")
    expect(region()).toMatchObject({from: 7, to: 7})
  })

  it("reverts empty, decimal and non-numeric text", () => {
    page(defaultConfig("scale"))
    click("#fretboard-region-frets")
    type("#fretboard-fret-from-input", "4")
    for (const text of ["", "3.5", "abc"]) {
      type("#fretboard-fret-from-input", text)
      expect(region().from).toBe(4)
      expect($<HTMLInputElement>("#fretboard-fret-from-input").value).toBe("4")
    }
  })

  it("applies on Enter without submitting, and steps with the arrow keys", () => {
    page(defaultConfig("scale"))
    click("#fretboard-region-frets")
    const input = $<HTMLInputElement>("#fretboard-fret-from-input")
    input.value = "6"
    key("#fretboard-fret-from-input", "Enter")
    expect(region().from).toBe(6)
    key("#fretboard-fret-from-input", "ArrowUp")
    expect(region().from).toBe(7)
    key("#fretboard-fret-from-input", "ArrowDown")
    key("#fretboard-fret-from-input", "ArrowDown")
    expect(region().from).toBe(5)
  })

  it("steps with the buttons and disables them at the bounds", () => {
    page(defaultConfig("scale"))
    click("#fretboard-region-frets")
    expect($<HTMLButtonElement>("#fretboard-fret-from-dec").disabled).toBe(true)
    click("#fretboard-fret-from-inc")
    expect(region().from).toBe(1)
    click("#fretboard-fret-to-dec")
    expect(region().to).toBe(16)
    expect($<HTMLButtonElement>("#fretboard-fret-to-inc").disabled).toBe(false)
  })

  it("going back to Whole neck keeps the stored range and hides the steppers", () => {
    page(defaultConfig("scale"))
    click("#fretboard-region-frets")
    type("#fretboard-fret-from-input", "5")
    click("#fretboard-region-whole")
    expect(region()).toMatchObject({kind: "whole", from: 5})
    expect(document.querySelector("#fretboard-fret-from")).toBeNull()
  })
})

describe("Notes per string controls", () => {
  const region = () => JSON.parse(stored()).region

  it("chooses a position and steps through the positions", () => {
    page(defaultConfig("scale"))
    click("#fretboard-region-nps")
    expect(region().kind).toBe("nps")
    expect($("#fretboard-position-value").textContent).toBe("Position 1 of 7")
    click("#fretboard-position-inc")
    expect(region().position).toBe(2)
    click("#fretboard-position-dec")
    click("#fretboard-position-dec")
    expect(region().position).toBe(1)
  })

  it("ignores a click on the unavailable option", () => {
    page({...defaultConfig("scale"), scale: "blues"})
    const before = stored()
    click("#fretboard-region-nps")
    expect(stored()).toBe(before)
  })

  it("announces the fallback and clears it when the region changes", () => {
    page(defaultConfig("scale"))
    expect($("#fretboard-region-notice").hidden).toBe(true)
    click("#fretboard-region-nps")
    pick("#fretboard-scale", "blues")
    const notice = $("#fretboard-region-notice")
    expect(notice.getAttribute("role")).toBe("status")
    expect(notice.hidden).toBe(false)
    expect(notice.textContent).toContain("blues")
    expect(region().kind).toBe("whole")
    click("#fretboard-region-frets")
    expect($("#fretboard-region-notice").hidden).toBe(true)
  })
})
