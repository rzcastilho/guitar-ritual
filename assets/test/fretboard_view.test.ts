import {beforeEach, describe, expect, it} from "vitest"
import {defaultConfig, fromPayload, type FretboardConfig} from "../js/fretboard/model"
import {renderBoard, renderDegrees, renderLegend, renderQuick, renderRegion, renderSession, regionHint, statusText, noticeText} from "../js/fretboard/view"
import {positions} from "../js/music/theory"

const config = (change: Partial<FretboardConfig> = {}): FretboardConfig => ({
  ...defaultConfig("scale"),
  ...change,
})

const mount = (c: FretboardConfig, tuning: "standard" | "drop_d" = "standard") => {
  const board = renderBoard(c, tuning)
  document.body.replaceChildren(board)
  return board
}

beforeEach(() => {
  document.documentElement.lang = "en"
})

describe("renderBoard", () => {
  it("draws 6 rows of 18 cells with string 1 on top", () => {
    const board = mount(config())
    const rows = board.querySelectorAll<HTMLElement>(".fb-row[data-string]")
    expect(rows).toHaveLength(6)
    expect(rows[0].dataset.string).toBe("1")
    expect(rows[5].dataset.string).toBe("6")
    for (const row of rows) expect(row.querySelectorAll(".fb-cell")).toHaveLength(18)
    expect(rows[0].querySelector(".fb-string-name")?.textContent).toBe("e")
    expect(rows[5].querySelector(".fb-string-name")?.textContent).toBe("E")
  })

  it("names the strings from the tuning", () => {
    const board = mount(config(), "drop_d")
    expect(board.querySelector('.fb-row[data-string="6"] .fb-string-name')?.textContent).toBe("D")
  })

  it("marks exactly the positions of the theory, with kind, family, highlight and text", () => {
    const c = config({scale: "minor_pentatonic", root: 9, highlights: [0, 3]})
    const board = mount(c)
    const expected = positions(c, "standard")
    expect(board.querySelectorAll("[data-kind]")).toHaveLength(expected.length)
    for (const p of expected) {
      const cell = board.querySelector<HTMLElement>(`#fb-pos-${p.string}-${p.fret}`)!
      expect(cell.dataset.kind).toBe(p.kind)
      expect(cell.dataset.family).toBe(p.family)
      expect(cell.dataset.highlighted).toBe(String(p.highlighted))
      expect(cell.textContent).toBe(p.label)
    }
    // open A string: the root, highlighted
    const root = board.querySelector<HTMLElement>("#fb-pos-5-0")!
    expect(root.dataset).toMatchObject({family: "root", highlighted: "true"})
    expect(root.textContent).toBe("1")
    // C on string 5 fret 3: the minor third, highlighted
    expect(board.querySelector<HTMLElement>("#fb-pos-5-3")!.dataset).toMatchObject({
      family: "third",
      highlighted: "true",
    })
    // D (4th) is shown but plain
    expect(board.querySelector<HTMLElement>("#fb-pos-5-5")!.dataset.highlighted).toBe("false")
  })

  it("shows note names when the label is note", () => {
    const board = mount(config({label: "note", root: 9, scale: "minor_pentatonic"}))
    expect(board.querySelector("#fb-pos-5-0")?.textContent).toBe("A")
    expect(board.querySelector("#fb-pos-5-1")?.hasAttribute("data-kind")).toBe(false)
  })

  it("marks scale notes under a chord as the scale kind", () => {
    const board = mount(config({mode: "both", chord: "major"}))
    const kinds = new Set([...board.querySelectorAll<HTMLElement>("[data-kind]")].map((n) => n.dataset.kind))
    expect(kinds).toEqual(new Set(["chord", "scale"]))
  })

  it("leaves disabled strings without notes", () => {
    const board = mount(config({strings: [true, true, true, true, true, false]}))
    const row = board.querySelector<HTMLElement>('.fb-row[data-string="6"]')!
    expect(row.dataset.off).toBe("true")
    expect(row.querySelectorAll("[data-kind]")).toHaveLength(0)
  })

  it("reverses the fret order when mirrored", () => {
    const board = mount(config({mirrored: true}))
    const first = board.querySelector(".fb-row[data-string] .fb-cell") as HTMLElement
    expect(first.dataset.fret).toBe("17")
  })
})

describe("statusText", () => {
  it("gives the name and the plural count", () => {
    const c = config({scale: "minor_pentatonic", root: 9})
    const count = positions(c, "standard").length
    expect(statusText(c, "standard")).toBe(
      `In the session it shows as: A Minor pentatonic · ${count} notes`,
    )
  })

  it("says no notes when every string is off", () => {
    const c = config({strings: [false, false, false, false, false, false]})
    expect(statusText(c, "standard")).toBe("In the session it shows as: no notes marked")
  })

  it("names layers", () => {
    const c = config({mode: "both", root: 0, chord_root: 9, chord: "min7"})
    expect(statusText(c, "standard")).toContain("A Minor 7th over C Major (Ionian)")
  })
})

describe("renderDegrees", () => {
  const grid = (c: FretboardConfig) => {
    const node = renderDegrees(c)
    document.body.replaceChildren(node)
    return node
  }
  const show = (n: number) => document.querySelector<HTMLButtonElement>(`#degree-show-${n}`)!
  const highlight = (n: number) => document.querySelector<HTMLButtonElement>(`#degree-highlight-${n}`)!

  it("has twelve columns in three rows", () => {
    grid(config({scale: "minor_pentatonic", root: 9, highlights: [0, 3]}))
    expect(document.querySelectorAll("#fretboard-degrees .degree-label")).toHaveLength(12)
    expect(document.querySelectorAll('[id^="degree-show-"]')).toHaveLength(12)
    expect(document.querySelectorAll('[id^="degree-highlight-"]')).toHaveLength(12)
  })

  it("tells the Show state of each interval", () => {
    grid(config({scale: "minor_pentatonic", extras: [2]}))
    expect(show(3).textContent).toBe("in the scale")
    expect(show(3).disabled).toBe(true)
    expect(show(3).getAttribute("aria-label")).toContain("♭3")
    expect(show(2).textContent).toBe("added")
    expect(show(2).disabled).toBe(false)
    expect(show(2).getAttribute("aria-pressed")).toBe("true")
    expect(show(11).textContent).toBe("+")
    expect(show(11).getAttribute("aria-pressed")).toBe("false")
  })

  it("says chord for chord intervals", () => {
    grid({...defaultConfig("chord")})
    expect(show(4).textContent).toBe("in the chord")
  })

  it("keeps the root highlighted and disables hidden intervals", () => {
    grid(config({scale: "minor_pentatonic", highlights: [0, 3]}))
    expect(highlight(0).disabled).toBe(true)
    expect(highlight(0).getAttribute("aria-pressed")).toBe("true")
    expect(highlight(0).getAttribute("aria-label")).toContain("always highlighted")
    expect(highlight(1).disabled).toBe(true)
    expect(highlight(1).getAttribute("aria-label")).toContain("not shown")
    expect(highlight(3).disabled).toBe(false)
    expect(highlight(3).getAttribute("aria-pressed")).toBe("true")
    expect(highlight(5).getAttribute("aria-pressed")).toBe("false")
  })

  it("colors the swatch by family", () => {
    grid(config())
    const family = (n: number) => highlight(n).querySelector<HTMLElement>(".degree-swatch")!.dataset.family
    expect([family(0), family(3), family(4), family(7), family(11), family(2)]).toEqual([
      "root", "third", "third", "fifth", "seventh", "other",
    ])
  })
})

describe("renderQuick", () => {
  const chips = (c: FretboardConfig) => {
    const node = renderQuick(fromPayload(c))
    document.body.replaceChildren(node)
    return (id: string) => node.querySelector<HTMLButtonElement>(`#quick-${id}`)
  }

  it("offers the 7th shortcut as add-seventh when none is shown", () => {
    const chip = chips(config({scale: "minor_pentatonic"}))
    expect(chip("add-seventh")).toBeNull()
    const chord = chips({...defaultConfig("chord"), chord: "diminished"})
    expect(chord("add-seventh")).toBeTruthy()
    expect(chord("sevenths")).toBeNull()
  })

  it("disables a family shortcut with nothing to highlight", () => {
    const chip = chips({...defaultConfig("chord"), chord: "sus2"})
    expect(chip("thirds")!.disabled).toBe(true)
    expect(chip("fifths")!.disabled).toBe(false)
  })
})

describe("renderSession", () => {
  const session = (c: FretboardConfig, tuning: "standard" | "drop_d" = "standard") => {
    const view = renderSession(c, tuning)!
    document.body.replaceChildren(view)
    return view
  }

  it("applies the crop and says the frets", () => {
    const c = config({strings: [true, false, false, false, false, false], scale: "major", root: 0})
    const view = session(c)
    const board = view.querySelector<HTMLElement>("#practice-fretboard")!
    const cells = Array.from(board.querySelectorAll(".fb-row[data-string='1'] .fb-cell")).map((n) => Number((n as HTMLElement).dataset.fret))
    expect(cells[0]).toBeGreaterThanOrEqual(0)
    expect(cells.length).toBeGreaterThanOrEqual(5)
    expect(view.querySelector("#practice-fretboard-frets")?.textContent).toBe(`Frets ${cells[0]}–${cells.at(-1)}`)
  })

  it("is an image with the diagram name, session density, not focusable, no per-position names", () => {
    const view = session(config({root: 9, scale: "minor_pentatonic"}))
    const board = view.querySelector<HTMLElement>("#practice-fretboard")!
    expect(board.getAttribute("role")).toBe("img")
    expect(board.getAttribute("aria-label")).toContain("Frets 0–17")
    expect(board.classList.contains("fretboard--session")).toBe(true)
    expect(board.hasAttribute("tabindex")).toBe(false)
    expect(board.querySelector("[tabindex], [aria-label], [id^='fb-pos-']")).toBeNull()
    expect(view.querySelector("#practice-fretboard-legend")).not.toBeNull()
  })

  it("is null when no note is marked", () => {
    expect(renderSession(config({strings: [false, false, false, false, false, false]}), "standard")).toBeNull()
  })
})

describe("strings, text, mirror, legend, status", () => {
  it("marks off strings", () => {
    const board = mount(config({strings: [true, false, true, true, true, false]}))
    const off = [...board.querySelectorAll<HTMLElement>(".fb-row[data-off]")].map((r) => r.dataset.string)
    expect(off).toEqual(["2", "6"])
  })

  it("writes interval or note name (sharps only) in every position", () => {
    const interval = mount(config())
    const marks = interval.querySelectorAll(".fb-note")
    expect(marks.length).toBe(positions(config(), "standard").length)
    for (const m of marks) expect(m.textContent).not.toBe("")
    const names = mount(config({root: 1, label: "note"}))
    const texts = new Set([...names.querySelectorAll(".fb-note")].map((m) => m.textContent))
    expect(texts.has("C♯")).toBe(true)
    expect([...texts].some((x) => x?.includes("♭"))).toBe(false)
  })

  it("mirrors the fret order", () => {
    const board = mount(config({mirrored: true}))
    const frets = [...board.querySelectorAll<HTMLElement>(".fb-row[data-string='1'] .fb-cell")].map((c) => c.dataset.fret)
    expect(frets[0]).toBe("17")
    expect(frets[17]).toBe("0")
  })

  it("lists only the mark types present", () => {
    const keys = (c: FretboardConfig) =>
      [...renderLegend(c, "standard").querySelectorAll(".fb-legend-item")].map((i) => i.textContent)
    expect(keys(config({highlights: [0]}))).toEqual(["Root", "Scale note"])
    const chord = keys({...defaultConfig("chord"), highlights: [0, 4, 7]})
    expect(chord).toEqual(["Root", "Third", "Fifth"])
  })

  it("says no notes marked with the board still drawn", () => {
    const c = config({strings: [false, false, false, false, false, false]})
    expect(statusText(c, "standard")).toBe("In the session it shows as: no notes marked")
    expect(mount(c).querySelectorAll(".fb-row[data-string]")).toHaveLength(6)
  })
})

describe("position names and focus", () => {
  it("names every position with string, fret, note and degree family, or empty", () => {
    const board = mount(config({scale: "major"}))
    // string 2 (B) fret 13 is C: the root of C major
    expect(board.querySelector("#fb-pos-2-13")!.getAttribute("aria-label")).toBe("String B, fret 13, C, root")
    // fret 4 on the G string is B: the seventh of C major
    expect(board.querySelector("#fb-pos-3-4")!.getAttribute("aria-label")).toBe("String G, fret 4, B, seventh")
    expect(board.querySelector("#fb-pos-2-1")!.getAttribute("aria-label")).toBe("String B, fret 1, C, root")
    expect(board.querySelector("#fb-pos-2-2")!.getAttribute("aria-label")).toBe("String B, fret 2, empty")
    for (const cell of board.querySelectorAll(".fb-cell")) expect(cell.getAttribute("aria-label")).toBeTruthy()
  })

  it("marks the focused position only when a focus is given", () => {
    const c = config()
    expect(renderBoard(c, "standard").querySelector("[data-focused]")).toBeNull()
    const board = renderBoard(c, "standard", {string: 3, fret: 2})
    const focused = board.querySelectorAll<HTMLElement>("[data-focused]")
    expect(focused).toHaveLength(1)
    expect(focused[0].id).toBe("fb-pos-3-2")
  })
})

describe("fret range region view", () => {
  const frets = (from: number, to: number, change: Partial<FretboardConfig> = {}) =>
    config({...change, region: {...defaultConfig("scale").region, kind: "frets", from, to}})

  it("states the frets in the status line", () => {
    const c = frets(5, 8)
    const count = positions(c, "standard").length
    expect(statusText(c, "standard")).toBe(
      `In the session it shows as: C Major (Ionian) · ${count} notes · Frets 5–8`,
    )
  })

  it("says no notes marked with the frets when the range is empty", () => {
    const c = frets(5, 8, {strings: [false, false, false, false, false, false]})
    expect(statusText(c, "standard")).toBe("In the session it shows as: no notes marked · Frets 5–8")
  })

  it("keeps the whole-neck status text unchanged", () => {
    expect(statusText(config(), "standard")).toContain("notes")
    expect(statusText(config(), "standard")).not.toContain("Frets")
  })

  it("hints what the region covers", () => {
    expect(regionHint(config(), "standard")).toBe("Shows the notes on every fret, 0 to 17.")
    expect(regionHint(frets(5, 8), "standard")).toBe("Frets 5–8")
  })

  it("marks cells outside the region and names them", () => {
    const board = mount(frets(5, 8))
    const outside = board.querySelector<HTMLElement>("#fb-pos-1-2")!
    expect(outside.dataset.outside).toBe("true")
    expect(outside.dataset.kind).toBeUndefined()
    expect(outside.getAttribute("aria-label")).toBe("String e, fret 2, outside the region")
    expect(board.querySelector<HTMLElement>("#fb-pos-1-5")!.dataset.outside).toBeUndefined()
    expect(board.querySelectorAll("[data-kind]").length).toBe(positions(frets(5, 8), "standard").length)
  })

  it("draws no outside cells for the whole neck", () => {
    expect(mount(config()).querySelector("[data-outside]")).toBeNull()
  })

  it("lists only in-region marks in the legend", () => {
    const c = frets(1, 1, {strings: [false, false, false, false, false, true]})
    const legend = renderLegend(c, "standard")
    expect(legend.querySelector("li")).not.toBeNull()
    const whole = renderLegend(config(), "standard")
    expect(legend.querySelectorAll("li").length).toBeLessThan(whole.querySelectorAll("li").length)
  })

  it("renders the kind group and the steppers only for Fret range", () => {
    const whole = renderRegion(config())
    expect(whole.querySelector("#fretboard-region-whole")!.getAttribute("aria-pressed")).toBe("true")
    expect(whole.querySelector("#fretboard-fret-from")).toBeNull()
    const ranged = renderRegion(frets(0, 17))
    expect(ranged.querySelector("#fretboard-region-frets")!.getAttribute("aria-pressed")).toBe("true")
    const dec = ranged.querySelector<HTMLButtonElement>("#fretboard-fret-from-dec")!
    expect(dec.disabled).toBe(true)
    expect(dec.getAttribute("aria-label")).toBe("First fret, already at the minimum")
    expect(ranged.querySelector<HTMLButtonElement>("#fretboard-fret-to-inc")!.disabled).toBe(true)
    expect(ranged.querySelector<HTMLInputElement>("#fretboard-fret-to-input")!.value).toBe("17")
  })
})

describe("CAGED region view", () => {
  const caged = (shape: "C" | "A" | "G" | "E" | "D", change: Partial<FretboardConfig> = {}) =>
    config({...change, region: {...defaultConfig("scale").region, kind: "caged", shape}})

  it("renders the five shape chips with aria-pressed", () => {
    const box = renderRegion(caged("A"))
    const group = box.querySelector("#fretboard-shape")!
    expect(group.getAttribute("role")).toBe("group")
    expect(group.getAttribute("aria-label")).toBe("CAGED shape")
    for (const shape of ["C", "A", "G", "E", "D"]) {
      const chip = box.querySelector<HTMLButtonElement>(`#fretboard-shape-${shape}`)!
      expect(chip.getAttribute("aria-label")).toBe(`Shape ${shape}`)
      expect(chip.getAttribute("aria-pressed")).toBe(String(shape === "A"))
    }
    expect(box.querySelector("#fretboard-region-caged")!.getAttribute("aria-pressed")).toBe("true")
  })

  it("renders no chips or steppers for other kinds", () => {
    expect(renderRegion(config()).querySelector("#fretboard-shape")).toBeNull()
    expect(renderRegion(caged("E")).querySelector("#fretboard-fret-from")).toBeNull()
  })

  it("states the frets in the hint and the status", () => {
    const c = caged("E", {root: 7})
    expect(regionHint(c, "standard")).toBe("Frets 3–7")
    expect(regionHint(c, "half_step_down")).toBe("Frets 4–8")
    expect(statusText(c, "standard")).toContain("Frets 3–7")
  })

  it("is available in every mode", () => {
    for (const mode of ["chord", "both"] as const) {
      const c = {...caged("E", {root: 7, chord_root: 7}), mode}
      expect(renderRegion(c).querySelector("#fretboard-shape-E")).not.toBeNull()
      expect(statusText(c, "standard")).toContain("Frets 3–7")
    }
  })
})

describe("Notes per string region view", () => {
  const nps = (position: number, change: Partial<FretboardConfig> = {}) =>
    config({...change, region: {...defaultConfig("scale").region, kind: "nps", position}})

  it("offers the option with the per-string count when available", () => {
    const b = renderRegion(nps(1)).querySelector("#fretboard-region-nps")!
    expect(b.textContent).toBe("3 notes per string")
    expect(b.getAttribute("aria-disabled")).toBeNull()
    const pent = renderRegion(nps(1, {scale: "minor_pentatonic"})).querySelector("#fretboard-region-nps")!
    expect(pent.textContent).toBe("2 notes per string")
  })

  it("disables the option with the reason in its name", () => {
    const names = [
      [{mode: "chord"} as const, "Notes per string, not available for chords"],
      [{mode: "both"} as const, "Notes per string, not available for scale + chord"],
      [{scale: "blues"} as const, "Notes per string, not available for the blues scale"],
    ] as const
    for (const [change, name] of names) {
      const region = {...defaultConfig("scale").region}
      const b = renderRegion(config({...change, region})).querySelector<HTMLButtonElement>("#fretboard-region-nps")!
      expect(b.getAttribute("aria-disabled")).toBe("true")
      expect(b.getAttribute("aria-label")).toBe(name)
      expect(b.disabled).toBe(false)
    }
  })

  it("renders the position stepper only for Notes per string", () => {
    const box = renderRegion(nps(2))
    expect(box.querySelector("#fretboard-position-value")?.textContent).toBe("Position 2 of 7")
    expect(box.querySelector<HTMLButtonElement>("#fretboard-position-dec")!.disabled).toBe(false)
    expect(renderRegion(config()).querySelector("#fretboard-position")).toBeNull()
  })

  it("disables the stepper at the bounds with the reason in the name", () => {
    const first = renderRegion(nps(1)).querySelector<HTMLButtonElement>("#fretboard-position-dec")!
    expect(first.disabled).toBe(true)
    expect(first.getAttribute("aria-label")).toBe("Already at the first position")
    const last = renderRegion(nps(7)).querySelector<HTMLButtonElement>("#fretboard-position-inc")!
    expect(last.disabled).toBe(true)
    expect(last.getAttribute("aria-label")).toBe("Already at the last position")
  })

  it("hints the frets and the position", () => {
    expect(regionHint(nps(1, {root: 9, scale: "minor"}), "standard")).toBe("Frets 5–10 · Position 1 of 7")
  })

  it("builds the notice text", () => {
    expect(noticeText(null)).toBe("")
    expect(noticeText("blues")).toContain("blues")
  })
})
