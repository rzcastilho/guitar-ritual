import {afterEach, beforeEach, describe, expect, it} from "vitest"
import {TablatureEditor, mountEditor, type EditorHandle} from "../js/tablature/editor"

const INITIAL = {tuning: "standard", signature: "4/4", measures: 2, notes: []}

let handle: EditorHandle | null = null

function page(initial: unknown = INITIAL) {
  document.documentElement.lang = "en"
  document.body.innerHTML = `
    <form id="exercise-form">
      <div id="tablature-editor" data-initial='${JSON.stringify(initial)}'>
        <input type="hidden" id="exercise_tuning" name="exercise[tuning]">
        <input type="hidden" id="exercise_tablature" name="exercise[tablature]">
      </div>
    </form>
    <dialog id="tablature-clear-dialog">
      <p id="tablature-clear-dialog-body"></p>
      <button type="button" id="tablature-clear-continue">Continue</button>
      <button type="button" id="tablature-clear-cancel">Cancel</button>
    </dialog>
    <dialog id="tablature-signature-dialog">
      <p id="tablature-signature-dialog-body"></p>
      <button type="button" id="tablature-signature-continue">Continue</button>
      <button type="button" id="tablature-signature-cancel">Cancel</button>
    </dialog>
    <dialog id="tablature-tuning-dialog">
      <p id="tablature-tuning-dialog-body"></p>
      <button type="button" id="tablature-tuning-continue">Continue</button>
      <button type="button" id="tablature-tuning-cancel">Cancel</button>
    </dialog>`
  const el = document.getElementById("tablature-editor") as HTMLElement
  handle = mountEditor(el)
  return el
}

const $ = <T extends HTMLElement>(selector: string) => document.querySelector(selector) as T
const stored = () => JSON.parse($<HTMLInputElement>("#exercise_tablature").value)
const press = (target: HTMLElement, key: string) =>
  target.dispatchEvent(new KeyboardEvent("keydown", {key, bubbles: true, cancelable: true}))
const click = (selector: string) => $(selector).click()

beforeEach(() => {
  // jsdom has no <dialog> methods
  HTMLDialogElement.prototype.showModal ??= function (this: HTMLDialogElement) {
    this.setAttribute("open", "")
  }
  HTMLDialogElement.prototype.close ??= function (this: HTMLDialogElement) {
    this.removeAttribute("open")
  }
})

afterEach(() => {
  handle?.destroy()
  handle = null
  document.body.innerHTML = ""
})

describe("hidden inputs", () => {
  it("are written on mount", () => {
    page()
    expect($<HTMLInputElement>("#exercise_tuning").value).toBe("standard")
    expect(stored()).toEqual({signature: "4/4", measures: 2, notes: []})
  })

  it("follow every change without input or change events", () => {
    const el = page()
    const events: string[] = []
    for (const name of ["input", "change", "fm:tablature-change"]) {
      document.addEventListener(name, () => events.push(name))
    }
    click("#tab-cell-3-1")
    press($("#tab-cell-3-1"), "1")
    press($("#tab-cell-3-1"), "2")
    expect(stored().notes).toEqual([[3, 1, 12, null]])
    expect(events.filter((e) => e === "fm:tablature-change")).toHaveLength(2)
    expect(events).not.toContain("input")
    expect(events).not.toContain("change")
    expect(el.querySelector("#tablature-staff")).not.toBeNull()
  })
})

describe("keyboard", () => {
  it("types digits at the selected cell", () => {
    page()
    click("#tab-cell-3-1")
    press($("#tab-cell-3-1"), "2")
    press($("#tab-cell-3-1"), "5")
    expect($("#tab-cell-3-1").textContent).toBe("5")
  })

  it("moves with the arrows and keeps focus on the staff", () => {
    page()
    click("#tab-cell-3-1")
    const event = new KeyboardEvent("keydown", {key: "ArrowRight", bubbles: true, cancelable: true})
    $("#tab-cell-3-1").dispatchEvent(event)
    expect(event.defaultPrevented).toBe(true)
    expect(document.activeElement?.id).toBe("tab-cell-3-2")
    press($("#tab-cell-3-2"), "ArrowUp")
    expect(document.activeElement?.id).toBe("tab-cell-2-2")
    expect($("#tab-cell-2-2").getAttribute("aria-pressed")).toBe("true")
  })

  it("erases with Backspace and Delete", () => {
    page()
    click("#tab-cell-3-1")
    press($("#tab-cell-3-1"), "7")
    press($("#tab-cell-3-1"), "Backspace")
    expect($("#tab-cell-3-1").textContent).toBe("")
    press($("#tab-cell-3-1"), "7")
    press($("#tab-cell-3-1"), "Delete")
    expect(stored().notes).toEqual([])
  })

  it("selects the cell that takes focus", () => {
    page()
    $("#tab-cell-4-4").focus()
    press($("#tab-cell-4-4"), "9")
    expect(stored().notes).toEqual([[4, 4, 9, null]])
  })
})

describe("pad and navigation buttons", () => {
  it("types through the pad and erases", () => {
    page()
    click("#tab-cell-2-3")
    click("#tablature-digit-1")
    click("#tablature-digit-2")
    expect(stored().notes).toEqual([[2, 3, 12, null]])
    click("#tablature-erase")
    expect(stored().notes).toEqual([])
  })

  it("asks to select a position first", () => {
    page()
    click("#tablature-digit-5")
    expect($("#tablature-status").textContent).toBe("Select a position on the staff first.")
    expect(stored().notes).toEqual([])
  })

  it("moves with previous and next", () => {
    page()
    click("#tab-cell-2-3")
    click("#tablature-next")
    expect($("#tab-cell-2-4").getAttribute("aria-pressed")).toBe("true")
    click("#tablature-prev")
    click("#tablature-prev")
    expect($("#tab-cell-2-2").getAttribute("aria-pressed")).toBe("true")
  })

  it("announces the selection", () => {
    page()
    click("#tab-cell-1-6")
    expect($("#tablature-status").textContent).toBe(
      "Selected: String e, measure 1, position 6, empty",
    )
  })
})

describe("measures", () => {
  it("adds up to 16 and then shows the limit message", () => {
    page()
    expect($("#tablature-limit").hidden).toBe(true)
    for (let i = 0; i < 14; i += 1) click("#tablature-add-measure")
    expect(stored().measures).toBe(16)
    expect($<HTMLButtonElement>("#tablature-add-measure").disabled).toBe(true)
    expect($("#tablature-limit").hidden).toBe(false)
  }, 30_000)

  it("removes down to 1 and drops notes of the removed measure", () => {
    page()
    click("#tab-cell-1-20")
    press($("#tab-cell-1-20"), "3")
    click("#tablature-remove-measure")
    expect(stored()).toEqual({signature: "4/4", measures: 1, notes: []})
    expect($<HTMLButtonElement>("#tablature-remove-measure").disabled).toBe(true)
  })

  it("shows the signature and tuning", () => {
    page()
    expect($("#tablature-meta").textContent).toBe("4/4 · Standard tuning (E A D G B e)")
  })
})

describe("clear", () => {
  it("does not ask when there are no notes", () => {
    page()
    click("#tablature-clear")
    expect($<HTMLDialogElement>("#tablature-clear-dialog").open).toBe(false)
  })

  it("asks first and clears on Continue", () => {
    page()
    click("#tab-cell-1-1")
    press($("#tab-cell-1-1"), "3")
    click("#tablature-clear")
    expect($<HTMLDialogElement>("#tablature-clear-dialog").open).toBe(true)
    expect($("#tablature-clear-dialog-body").textContent).toBe("Erase every note in this tablature?")
    click("#tablature-clear-continue")
    expect(stored().notes).toEqual([])
  })

  it("keeps the notes on Cancel", () => {
    page()
    click("#tab-cell-1-1")
    press($("#tab-cell-1-1"), "3")
    click("#tablature-clear")
    click("#tablature-clear-cancel")
    expect(stored().notes).toEqual([[1, 1, 3, null]])
  })
})

describe("hook", () => {
  it("replaces the state on tablature:stored", () => {
    page()
    const el = $("#tablature-editor")
    const handlers: Record<string, (payload: never) => void> = {}
    const ctx = {el, handleEvent: (name: string, cb: (payload: never) => void) => (handlers[name] = cb)} as never
    handle?.destroy()
    el.replaceChildren(...el.querySelectorAll("input"))
    TablatureEditor.mounted.call(ctx)
    handlers["tablature:stored"]({tuning: "drop_d", signature: "3/4", measures: 1, notes: [[6, 2, 0, null]]} as never)
    expect(stored()).toEqual({signature: "3/4", measures: 1, notes: [[6, 2, 0, null]]})
    expect($<HTMLInputElement>("#exercise_tuning").value).toBe("drop_d")
    expect($("#tab-cell-6-2").textContent).toBe("0")
    expect($("#tablature-meta").textContent).toContain("Drop D")
    TablatureEditor.destroyed.call(ctx)
  })

  it("starts from data-initial", () => {
    page({tuning: "standard", signature: "4/4", measures: 1, notes: [[3, 1, 12, null]]})
    expect($("#tab-cell-3-1").textContent).toBe("12")
  })
})

describe("techniques and muted", () => {
  const chips = ["h", "p", "slide", "b", "vibrato"].map((id) => `#tablature-technique-${id}`)

  it("disables the chips on an empty or muted cell", () => {
    page()
    click("#tab-cell-3-1")
    for (const chip of chips) expect($<HTMLButtonElement>(chip).disabled).toBe(true)
    expect($<HTMLButtonElement>("#tablature-muted").disabled).toBe(false)
    click("#tablature-muted")
    for (const chip of chips) expect($<HTMLButtonElement>(chip).disabled).toBe(true)
    expect($("#tablature-muted").getAttribute("aria-pressed")).toBe("true")
  })

  it("toggles a technique with aria-pressed and the stored value", () => {
    page()
    click("#tab-cell-3-1")
    press($("#tab-cell-3-1"), "7")
    click("#tablature-technique-h")
    expect(stored().notes).toEqual([[3, 1, 7, "h"]])
    expect($("#tablature-technique-h").getAttribute("aria-pressed")).toBe("true")
    expect($("#tab-cell-3-1").getAttribute("aria-label")).toContain("Hammer-on")
    click("#tablature-technique-slide")
    expect(stored().notes).toEqual([[3, 1, 7, "/"]])
    expect($("#tablature-technique-h").getAttribute("aria-pressed")).toBe("false")
    click("#tablature-technique-slide")
    expect(stored().notes).toEqual([[3, 1, 7, null]])
  })

  it("muted writes x and a second press erases", () => {
    page()
    click("#tab-cell-2-2")
    click("#tablature-muted")
    expect(stored().notes).toEqual([[2, 2, "x", null]])
    click("#tablature-muted")
    expect(stored().notes).toEqual([])
  })
})

describe("signature and tuning", () => {
  const withHidden = {
    tuning: "standard",
    signature: "4/4",
    measures: 2,
    notes: [[3, 14, 5, null], [3, 25, 5, null], [3, 26, 5, null]],
  }

  it("shows aria-pressed groups and the meta line", () => {
    page()
    expect($("#tablature-signature-4-4").getAttribute("aria-pressed")).toBe("true")
    expect($("#tablature-signature-3-4").getAttribute("aria-pressed")).toBe("false")
    expect($("#tablature-tuning-standard").getAttribute("aria-pressed")).toBe("true")
    expect($("#tablature-meta").textContent).toContain("4/4")
  })

  it("applies without a dialog when nothing would be hidden", () => {
    page()
    click("#tablature-signature-3-4")
    expect($<HTMLDialogElement>("#tablature-signature-dialog").open).toBe(false)
    expect($("#tablature-signature-3-4").getAttribute("aria-pressed")).toBe("true")
    expect($("#tablature-meta").textContent).toContain("3/4")
  })

  it("warns with a plural count, Cancel leaves the state, Continue applies", () => {
    page(withHidden)
    click("#tablature-signature-3-4")
    expect($<HTMLDialogElement>("#tablature-signature-dialog").open).toBe(true)
    expect($("#tablature-signature-dialog-body").textContent).toContain("2 notes")
    click("#tablature-signature-cancel")
    expect($("#tablature-signature-4-4").getAttribute("aria-pressed")).toBe("true")
    expect(stored().notes).toHaveLength(3)
    click("#tablature-signature-3-4")
    click("#tablature-signature-continue")
    expect($("#tablature-signature-3-4").getAttribute("aria-pressed")).toBe("true")
    expect(stored().signature).toBe("3/4")
    expect(stored().notes).toEqual([[3, 14, 5, null]])
  })

  it("uses the singular for one note", () => {
    page({...withHidden, notes: [[3, 25, 5, null]]})
    click("#tablature-signature-3-4")
    expect($("#tablature-signature-dialog-body").textContent).toContain("1 note ")
  })

  it("asks before a tuning change when notes exist, and renames strings", () => {
    page(withHidden)
    click("#tablature-tuning-drop_d")
    expect($<HTMLDialogElement>("#tablature-tuning-dialog").open).toBe(true)
    click("#tablature-tuning-cancel")
    expect($("#tablature-tuning-standard").getAttribute("aria-pressed")).toBe("true")
    click("#tablature-tuning-drop_d")
    click("#tablature-tuning-continue")
    expect($<HTMLInputElement>("#exercise_tuning").value).toBe("drop_d")
    expect($("#tab-cell-6-1").getAttribute("aria-label")).toContain("D")
    expect($("#tablature-meta").textContent).toContain("Drop D")
  })

  describe("with an active fretboard", () => {
    const active = (value: string) => {
      page()
      $("#tablature-editor").closest("form")!.insertAdjacentHTML(
        "beforeend",
        `<input type="hidden" id="exercise_fretboard" value='${value}'>`,
      )
      const events: string[] = []
      document.getElementById("exercise-form")!.addEventListener("fm:tuning-change", (e) =>
        events.push((e as CustomEvent).detail.tuning),
      )
      return events
    }

    it("warns with the fretboard text, Cancel dispatches nothing, Continue dispatches", () => {
      const events = active("{}")
      click("#tablature-tuning-drop_d")
      expect($<HTMLDialogElement>("#tablature-tuning-dialog").open).toBe(true)
      expect($("#tablature-tuning-dialog-body").textContent).toBe(
        "Changing the tuning changes the notes the fretboard shows.",
      )
      click("#tablature-tuning-cancel")
      expect(events).toEqual([])
      click("#tablature-tuning-drop_d")
      click("#tablature-tuning-continue")
      expect(events).toEqual(["drop_d"])
    })

    const manual = (marks: unknown[]) =>
      JSON.stringify({mode: "manual", strings: [true, true, true, true, true, true], marks})

    it("warns for a manual drawing with a visible mark and Cancel leaves it unchanged", () => {
      const events = active(manual([{string: 6, fret: 5, type: "root"}]))
      click("#tablature-tuning-drop_d")
      expect($<HTMLDialogElement>("#tablature-tuning-dialog").open).toBe(true)
      click("#tablature-tuning-cancel")
      expect(events).toEqual([])
      expect($("#tablature-tuning-standard").getAttribute("aria-pressed")).toBe("true")
    })

    it("changes at once for a manual drawing without marks", () => {
      const events = active(manual([]))
      click("#tablature-tuning-drop_d")
      expect($<HTMLDialogElement>("#tablature-tuning-dialog").open).toBe(false)
      expect(events).toEqual(["drop_d"])
    })

    it("changes at once and still dispatches when the fretboard is blank", () => {
      const events = active("blank")
      click("#tablature-tuning-drop_d")
      expect($<HTMLDialogElement>("#tablature-tuning-dialog").open).toBe(false)
      expect(events).toEqual(["drop_d"])
    })
  })

  it("changes tuning at once without notes", () => {
    page()
    click("#tablature-tuning-half_step_down")
    expect($<HTMLDialogElement>("#tablature-tuning-dialog").open).toBe(false)
    expect($<HTMLInputElement>("#exercise_tuning").value).toBe("half_step_down")
  })
})

describe("keyboard and screen-reader access", () => {
  it("keeps one tab stop on the first cell, then on the selection", () => {
    page()
    expect(document.querySelectorAll(".tab-cell[tabindex='0']")).toHaveLength(1)
    expect($("#tab-cell-1-1").tabIndex).toBe(0)
    click("#tab-cell-4-5")
    expect(document.querySelectorAll(".tab-cell[tabindex='0']")).toHaveLength(1)
    expect($("#tab-cell-4-5").tabIndex).toBe(0)
    expect($("#tab-cell-1-1").tabIndex).toBe(-1)
  })

  it("announces through a polite status line", () => {
    page()
    expect($("#tablature-status").getAttribute("role")).toBe("status")
  })

  it("hints to select a position first from the erase key too", () => {
    page()
    click("#tablature-erase")
    expect($("#tablature-status").textContent).toBe("Select a position on the staff first.")
    click("#tab-cell-1-1")
    click("#tablature-prev")
    expect($("#tablature-status").textContent).toContain("Selected:")
  })

  it("names every pointer control", () => {
    page()
    for (const b of document.querySelectorAll<HTMLButtonElement>("#tablature-editor button")) {
      const name = b.getAttribute("aria-label") || b.textContent
      expect(name?.trim(), b.id).not.toBe("")
    }
  })

  it("labels the cells in Portuguese", () => {
    page()
    document.documentElement.lang = "pt-BR"
    handle?.replace({tuning: "standard", signature: "4/4", measures: 2, notes: []})
    expect($("#tab-cell-1-1").getAttribute("aria-label")).toBe("Corda e, compasso 1, posição 1, vazia")
  })
})
