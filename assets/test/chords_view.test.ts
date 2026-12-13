import {beforeEach, describe, expect, it} from "vitest"
import {chordAlt} from "../js/chords/alt"
import {GEOMETRY, renderChordBox, renderChordRow, renderEditorBox} from "../js/chords/view"
import {blankStrings} from "../js/chords/model"
import {PRESETS} from "../js/chords/presets"

beforeEach(() => {
  document.documentElement.lang = "en"
})

describe("renderChordBox", () => {
  it("is one role=img figure with the full text alternative", () => {
    const box = renderChordBox(PRESETS.Am, "session")
    expect(box.getAttribute("role")).toBe("img")
    expect(box.getAttribute("aria-label")).toBe(chordAlt(PRESETS.Am))
    expect(box.querySelectorAll('[role="img"]')).toHaveLength(0)
    expect(box.querySelector("svg")?.getAttribute("aria-hidden")).toBe("true")
    expect(box.querySelector(".chord-box__name")?.getAttribute("aria-hidden")).toBe("true")
  })

  it("draws the three sizes with the rows of the size table", () => {
    expect(GEOMETRY.small).toMatchObject({width: 150, row: 30, note: 22})
    expect(GEOMETRY.session).toMatchObject({width: 190, row: 38, note: 26})
    expect(GEOMETRY.editor).toMatchObject({width: 300, row: 44, note: 28})
    for (const size of ["small", "session"] as const) {
      const box = renderChordBox(PRESETS.C, size)
      expect(box.classList.contains(`chord-box--${size}`)).toBe(true)
      const lines = box.querySelectorAll(".chord-box__fret, .chord-box__nut")
      expect(lines).toHaveLength(6)
      const ys = Array.from(lines).map((l) => Number(l.getAttribute("y1")))
      expect(ys[1] - ys[0]).toBe(GEOMETRY[size].row)
    }
  })

  it("draws the nut only at fret 1", () => {
    expect(renderChordBox(PRESETS.C).querySelectorAll(".chord-box__nut")).toHaveLength(1)
    expect(renderChordBox(PRESETS.Bm).querySelectorAll(".chord-box__nut")).toHaveLength(0)
  })

  it("captions the first position or the starting fret", () => {
    expect(renderChordBox(PRESETS.C).querySelector(".chord-box__caption")?.textContent).toBe("first position")
    expect(renderChordBox(PRESETS.Bm).querySelector(".chord-box__caption")?.textContent).toBe("from fret 2")
  })

  it("draws a note per fretted string, a barre when set and the markers for the others", () => {
    const box = renderChordBox(PRESETS.F)
    expect(box.querySelectorAll(".chord-box__note")).toHaveLength(6)
    expect(box.querySelectorAll(".chord-box__barre")).toHaveLength(1)
    expect(renderChordBox(PRESETS.C).querySelectorAll(".chord-box__barre")).toHaveLength(0)
    const markers = Array.from(renderChordBox(PRESETS.C).querySelectorAll(".chord-box__marker")).map((m) => m.textContent)
    expect(markers).toEqual(["×", "○", "○"])
  })

  it("uses no data colour and no inline colour", () => {
    const html = renderChordBox(PRESETS.F).outerHTML
    expect(html).not.toMatch(/#[0-9a-f]{3,8}\b|rgb|hsl/i)
    expect(html).not.toContain("style=")
  })

  it("builds the name through textContent", () => {
    const box = renderChordBox({...PRESETS.C, name: "<b>x</b>"})
    expect(box.querySelector(".chord-box__name")?.textContent).toBe("<b>x</b>")
    expect(box.querySelector("b")).toBeNull()
  })
})

describe("renderChordRow", () => {
  it("holds one box per chord in order", () => {
    const row = renderChordRow([PRESETS.C, PRESETS.G, PRESETS.D])
    expect(Array.from(row.querySelectorAll(".chord-box__name")).map((n) => n.textContent)).toEqual(["C", "G", "D"])
    expect(row.querySelectorAll('[role="img"]')).toHaveLength(3)
  })
})

describe("renderEditorBox", () => {
  const draft = {name: "Am", startingFret: 1, strings: blankStrings(), barre: null, selected: null}

  it("has a marker per string and a cell per string and row, as native buttons", () => {
    const calls: string[] = []
    const box = renderEditorBox(draft, {marker: (i) => calls.push(`m${i}`), cell: (i, r) => calls.push(`c${i}-${r}`)})
    for (let n = 1; n <= 6; n++) expect(box.querySelector(`#chord-marker-${n}`)?.tagName).toBe("BUTTON")
    expect(box.querySelectorAll("button")).toHaveLength(6 + 30)
    expect(box.querySelector("#chord-cell-6-1")).not.toBeNull()
    expect(box.querySelector("#chord-cell-1-5")).not.toBeNull()
    box.querySelector<HTMLButtonElement>("#chord-marker-6")?.click()
    box.querySelector<HTMLButtonElement>("#chord-cell-1-3")?.click()
    expect(calls).toEqual(["m0", "c5-3"])
  })

  it("exposes muted as pressed and names cells by the real fret", () => {
    const box = renderEditorBox({...draft, startingFret: 5}, {marker: () => {}, cell: () => {}})
    expect(box.querySelector("#chord-marker-6")?.getAttribute("aria-pressed")).toBe("true")
    expect(box.querySelector("#chord-cell-6-3")?.getAttribute("aria-label")).toBe("6th string, fret 7")
    expect(box.querySelector(".chord-box__caption")?.textContent).toContain("from fret 5")
  })

  it("marks the fretted cell, rings the selected note and drops the marker text", () => {
    const strings = blankStrings()
    strings[1] = {state: "fretted", row: 2}
    const box = renderEditorBox({...draft, strings, selected: 1}, {marker: () => {}, cell: () => {}})
    expect(box.querySelector("#chord-cell-5-2")?.getAttribute("aria-pressed")).toBe("true")
    expect(box.querySelector("#chord-cell-5-2")?.getAttribute("aria-label")).toBe("5th string, fret 2, marked")
    expect(box.querySelectorAll(".chord-box__ring")).toHaveLength(1)
    expect(box.querySelector("#chord-marker-5")?.getAttribute("aria-pressed")).toBe("false")
    expect(box.querySelectorAll(".chord-box__marker")).toHaveLength(0)
  })
})
