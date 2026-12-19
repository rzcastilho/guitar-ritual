import {beforeEach, describe, expect, it} from "vitest"
import {defaultState, fromPayload, select} from "../js/tablature/model"
import {patchCell, patchSelection, renderEditor, renderReadOnly} from "../js/tablature/staff"

beforeEach(() => {
  document.documentElement.lang = "en"
  document.body.innerHTML = ""
})

const mount = (state = defaultState()) => {
  const staff = renderEditor(state)
  document.body.append(staff)
  return staff
}

describe("renderEditor", () => {
  it("draws six rows with the string names", () => {
    const staff = mount()
    const names = [...staff.querySelectorAll(".tab-line:first-child .tab-string-name")].map(
      (el) => el.textContent,
    )
    expect(names).toEqual(["e", "B", "G", "D", "A", "E"])
    expect(staff.querySelectorAll(".tab-line:first-child .tab-row")).toHaveLength(6)
  })

  it("uses the tuning names", () => {
    const staff = mount({...defaultState(), tuning: "drop_d"})
    expect(staff.querySelector(".tab-row[data-string='6'] .tab-string-name")?.textContent).toBe("D")
  })

  it("labels the beats of each signature", () => {
    const labels = (signature: "4/4" | "3/4" | "6/8") =>
      [...mount({...defaultState(), signature, measures: 1}).querySelectorAll(".tab-beat")]
        .map((el) => el.textContent)
        .filter(Boolean)
    expect(labels("4/4")).toEqual(["1", "2", "3", "4"])
    document.body.innerHTML = ""
    expect(labels("3/4")).toEqual(["1", "2", "3"])
    document.body.innerHTML = ""
    expect(labels("6/8")).toEqual(["1", "2", "3", "4", "5", "6"])
  })

  it("holds two measures per line, the last line one when odd", () => {
    const staff = mount({...defaultState(), measures: 3})
    const lines = [...staff.querySelectorAll(".tab-line")]
    expect(lines).toHaveLength(2)
    expect(lines[0].querySelectorAll(".tab-row[data-string='1'] .tab-cell")).toHaveLength(32)
    expect(lines[1].querySelectorAll(".tab-row[data-string='1'] .tab-cell")).toHaveLength(16)
  })

  it("sizes every line for two measures, so a lone last measure keeps its width (#114)", () => {
    const staff = mount({...defaultState(), measures: 3})
    const lines = [...staff.querySelectorAll<HTMLElement>(".tab-line")]
    expect(lines.map((line) => line.style.getPropertyValue("--tab-positions"))).toEqual(["32", "32"])
    expect(lines.map((line) => line.style.getPropertyValue("--tab-measures"))).toEqual(["2", "1"])
    expect(lines[1].querySelectorAll(".tab-beats .tab-beat")).toHaveLength(16)
    expect(lines[1].querySelector(".tab-row[data-string='1'] .tab-cell:last-child")?.hasAttribute("data-bar-end")).toBe(true)
  })

  it("gives cells ids, labels and bar markers", () => {
    const staff = mount()
    const cell = staff.querySelector<HTMLElement>("#tab-cell-3-17")
    expect(cell?.getAttribute("aria-label")).toBe("String G, measure 2, position 1, empty")
    expect(cell?.hasAttribute("data-bar-start")).toBe(true)
    expect(staff.querySelector("#tab-cell-3-16")?.hasAttribute("data-bar-end")).toBe(true)
  })

  it("shows frets and muted notes", () => {
    const staff = mount(
      fromPayload({signature: "4/4", measures: 2, notes: [[3, 1, 12, null], [2, 2, "x", null]]}),
    )
    expect(staff.querySelector("#tab-cell-3-1")?.textContent).toBe("12")
    expect(staff.querySelector("#tab-cell-2-2")?.textContent).toBe("x")
  })

  it("keeps one cell in the tab order", () => {
    const staff = mount()
    expect(staff.querySelectorAll(".tab-cell[tabindex='0']")).toHaveLength(1)
    expect(staff.querySelector("#tab-cell-1-1")?.getAttribute("tabindex")).toBe("0")
  })
})

describe("patching", () => {
  it("patches a single cell", () => {
    const staff = mount()
    const state = fromPayload({signature: "4/4", measures: 2, notes: [[3, 1, 7, null]]})
    const other = staff.querySelector("#tab-cell-3-2")
    patchCell(staff, state, 3, 1)
    expect(staff.querySelector("#tab-cell-3-1")?.textContent).toBe("7")
    expect(staff.querySelector("#tab-cell-3-1")?.getAttribute("aria-label")).toContain("fret 7")
    expect(staff.querySelector("#tab-cell-3-2")).toBe(other)
  })

  it("moves the selection ring and tabindex", () => {
    const staff = mount()
    patchSelection(staff, select(defaultState(), 4, 9))
    expect(staff.querySelector("#tab-cell-4-9")?.getAttribute("aria-pressed")).toBe("true")
    expect(staff.querySelector("#tab-cell-4-9")?.getAttribute("tabindex")).toBe("0")
    expect(staff.querySelector("#tab-cell-1-1")?.getAttribute("tabindex")).toBe("-1")
    expect(staff.querySelectorAll("[aria-pressed='true']")).toHaveLength(1)
  })
})

describe("renderReadOnly", () => {
  const tablature = {
    tuning: "drop_d" as const,
    signature: "3/4" as const,
    measures: 2,
    notes: [[1, 5, 7, "h"], [6, 1, "x", null]] as [number, number, number | "x", "h" | null][],
  }

  it("is one described image inside a captioned figure", () => {
    const figure = renderReadOnly(tablature, "session")
    document.body.append(figure)
    expect(figure.id).toBe("practice-tablature")
    expect(figure.tagName).toBe("FIGURE")
    expect(figure.classList.contains("tab--session")).toBe(true)
    expect(figure.querySelector("figcaption")?.textContent).toBe("3/4 · Drop D")
    const staff = figure.querySelector(".tab-staff")
    expect(staff?.getAttribute("role")).toBe("img")
    expect(staff?.getAttribute("aria-label")).toBe("Tablature in 3/4, Drop D tuning, 2 measures, 2 notes")
  })

  it("draws string names, marks and frets, all hidden from assistive tech", () => {
    const figure = renderReadOnly(tablature, "session")
    expect(figure.querySelector(".tab-row[data-string='6'] .tab-string-name")?.textContent).toBe("D")
    expect(figure.querySelector(".tab-row[data-string='1'] .tab-cell[data-position='5']")?.textContent).toBe("7h")
    expect(figure.querySelector(".tab-row[data-string='6'] .tab-cell[data-position='1']")?.textContent).toBe("x")
    const staff = figure.querySelector(".tab-staff")!
    for (const child of staff.querySelectorAll(".tab-cell, .tab-string-name, .tab-beats")) {
      expect(child.closest("[aria-hidden='true']")).not.toBeNull()
    }
  })

  it("has nothing interactive", () => {
    const figure = renderReadOnly(tablature, "session")
    expect(figure.querySelectorAll("button, [tabindex]:not(.tab-well), [aria-pressed], input")).toHaveLength(0)
    expect(figure.querySelectorAll("[id^='tab-cell-']")).toHaveLength(0)
  })

  it("sizes a lone last measure like one of two (#114)", () => {
    const figure = renderReadOnly({signature: "4/4", measures: 3, notes: []}, "session")
    const lines = [...figure.querySelectorAll<HTMLElement>(".tab-line")]
    expect(lines.map((line) => line.style.getPropertyValue("--tab-positions"))).toEqual(["32", "32"])
    expect(lines.map((line) => line.style.getPropertyValue("--tab-measures"))).toEqual(["2", "1"])
    expect(lines[1].querySelectorAll(".tab-row[data-string='1'] .tab-cell")).toHaveLength(16)
  })

  it("uses the singular for one measure", () => {
    const figure = renderReadOnly({signature: "4/4", measures: 1, notes: []}, "session")
    expect(figure.querySelector(".tab-staff")?.getAttribute("aria-label")).toContain("1 measure,")
  })
})

describe("techniques and muted glyphs", () => {
  it("renders the technique marks and x", () => {
    const state = fromPayload({
      signature: "4/4",
      measures: 2,
      notes: [[1, 1, 7, "h"], [1, 2, 5, "p"], [1, 3, 5, "/"], [1, 4, 9, "b"], [1, 5, 9, "~"], [2, 1, "x", null]],
    })
    const staff = mount(state)
    const mark = (id: string) => staff.querySelector(`#${id} .tab-mark`)?.textContent
    expect([1, 2, 3, 4, 5].map((p) => mark(`tab-cell-1-${p}`))).toEqual(["h", "p", "/", "b", "~"])
    expect(staff.querySelector("#tab-cell-2-1 .tab-fret")?.textContent).toBe("x")
    expect(staff.querySelector("#tab-cell-2-1")?.classList.contains("tab-cell--muted")).toBe(true)
    expect(staff.querySelector("#tab-cell-1-1")?.getAttribute("aria-label")).toContain("Hammer-on")
  })
})

describe("keyboard and screen-reader access", () => {
  const cells = (staff: HTMLElement) => [...staff.querySelectorAll<HTMLElement>(".tab-cell")]

  it("makes the first cell the only tab stop when nothing is selected", () => {
    const staff = mount()
    const stops = cells(staff).filter((c) => c.tabIndex === 0)
    expect(stops.map((c) => c.id)).toEqual(["tab-cell-1-1"])
    expect(cells(staff).every((c) => c.tagName === "BUTTON")).toBe(true)
  })

  it("moves the only tab stop to the selected cell", () => {
    const staff = mount({...defaultState(), selection: {string: 5, position: 3}})
    expect(cells(staff).filter((c) => c.tabIndex === 0).map((c) => c.id)).toEqual(["tab-cell-5-3"])
  })

  it("labels the staff as a group described by the hint", () => {
    const staff = mount()
    expect(staff.getAttribute("role")).toBe("group")
    expect(staff.getAttribute("aria-label")).toBe("Tablature")
    expect(staff.getAttribute("aria-describedby")).toBe("tablature-hint")
  })

  it("labels cells in Portuguese", () => {
    document.documentElement.lang = "pt-BR"
    const staff = mount()
    expect(staff.querySelector("#tab-cell-3-17")?.getAttribute("aria-label")).toBe(
      "Corda G, compasso 2, posição 1, vazia",
    )
    document.documentElement.lang = "en"
  })
})
