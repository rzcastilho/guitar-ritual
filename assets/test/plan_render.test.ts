import {afterEach, describe, expect, it} from "vitest"
import {PLAN_TOOL_CHIPS, renderEditor, renderWeek} from "../js/plan/render"
import {applySnapshot, type PlanState, type ServerBlock} from "../js/plan/model"
import {t} from "../js/i18n/catalog"

function block(id: string, day: number, extra: Partial<ServerBlock> = {}): ServerBlock {
  return {
    id,
    day,
    position: 0,
    exercise_id: `ex-${id}`,
    exercise_name: `Exercício ${id}`,
    category: "technique",
    duration_minutes: 15,
    start_bpm: 96,
    target_bpm: 120,
    tools: [],
    notes: "",
    ...extra,
  }
}

function draw(blocks: ServerBlock[] = [], today: 1 | 2 | 3 | 4 | 5 | 6 | 7 = 3, patch: Partial<PlanState> = {}, unsaved = new Set<string>()) {
  const state = {...applySnapshot({id: "p", name: "x", blocks}, today), ...patch}
  const card = renderWeek(state, unsaved)
  document.body.replaceChildren(card)
  return card
}

afterEach(() => {
  document.body.innerHTML = ""
})

describe("renderWeek", () => {
  it("is a named, focusable region holding seven days", () => {
    const card = draw()
    expect(card.id).toBe("plan-week-card")
    expect(card.getAttribute("role")).toBe("region")
    expect(card.getAttribute("tabindex")).toBe("0")
    expect(document.getElementById("plan-week-heading")?.textContent).toBe("Semana")
    expect(document.querySelectorAll("#plan-week > .plan-day").length).toBe(7)
  })

  it("makes each day header one button with two lines", () => {
    draw()
    const select = document.getElementById("day-2-select") as HTMLElement
    expect(select.tagName).toBe("BUTTON")
    expect(select.querySelector(".plan-day-name")?.textContent).toBe("Terça")
    expect(select.querySelector("#day-2-total")?.textContent).toBe("Livre")
    expect(select.children.length).toBe(2)
  })

  it("marks today with the word and aria-current only on that day", () => {
    draw([], 3)
    expect(document.getElementById("day-3-total")?.textContent).toBe("Livre · hoje")
    expect(document.getElementById("day-3-select")?.getAttribute("aria-current")).toBe("date")
    expect(document.querySelectorAll("[aria-current='date']").length).toBe(1)
    expect(document.body.textContent?.match(/hoje/g)?.length).toBe(1)
  })

  it("exposes aria-pressed on the selected day with and without a selected block", () => {
    draw([block("a", 5)], 3)
    expect(document.getElementById("day-3-select")?.getAttribute("aria-pressed")).toBe("true")
    expect(document.getElementById("day-5-select")?.getAttribute("aria-pressed")).toBe("false")

    draw([block("a", 5)], 3, {selectedDay: 5, selectedBlockId: "a"})
    expect(document.getElementById("day-5-select")?.getAttribute("aria-pressed")).toBe("true")
    expect(document.getElementById("block-a-select")?.getAttribute("aria-pressed")).toBe("true")
    expect(document.querySelector(".plan-block-select[aria-pressed='true']")?.id).toBe("block-a-select")
    expect(document.querySelectorAll("[aria-pressed='true']").length).toBe(2)
  })

  it("shows Descanso and 0 min on a day without blocks", () => {
    draw([block("a", 5)], 3)
    expect(document.querySelector("#day-1 .plan-rest-label")?.textContent).toBe("Descanso")
    expect(document.getElementById("day-1-total")?.textContent).toBe("Livre")
    expect(document.querySelector("#day-5 .plan-rest-label")).toBeNull()
    expect(document.getElementById("day-5")?.dataset.rest).toBeUndefined()
  })

  it("draws a block in three lines without an aria-label", () => {
    draw([block("a", 5)])
    const button = document.getElementById("block-a-select") as HTMLElement
    expect(button.getAttribute("aria-label")).toBeNull()
    expect(button.children.length).toBe(3)
    expect(button.querySelector(".plan-block-category")?.textContent).toBe("Técnica")
    expect(button.querySelector(".plan-block-name")?.textContent).toBe("Exercício a")
    expect(button.querySelector(".plan-block-meta")?.textContent).toBe("15 min · 96→120 bpm")
  })

  it("keeps a 60-character name fully in the DOM", () => {
    const name = "N".repeat(60)
    draw([block("a", 5, {exercise_name: name})])
    expect(document.getElementById("block-a-select")?.textContent).toContain(name)
  })

  it("flags a day over 240 minutes with icon and text, not 240 itself", () => {
    draw([block("a", 2, {duration_minutes: 120}), block("b", 2, {duration_minutes: 120})])
    expect(document.getElementById("day-2-total")?.dataset.overLimit).toBeUndefined()

    draw([block("a", 2, {duration_minutes: 120}), block("b", 2, {duration_minutes: 120}), block("c", 2, {duration_minutes: 5})])
    const total = document.getElementById("day-2-total")
    expect(total?.dataset.overLimit).toBe("true")
    expect(total?.textContent).toContain("mais de 4 h")
    expect(total?.querySelector(".plan-icon-warning")?.getAttribute("aria-hidden")).toBe("true")
  })

  it("marks unsaved blocks and days as pending", () => {
    draw([block("a", 5)], 3, {}, new Set(["a", "day:5"]))
    expect(document.getElementById("block-a")?.dataset.pending).toBe("true")
    expect(document.getElementById("block-a-select")?.textContent).toContain("ainda não salvo")
    expect(document.getElementById("day-5")?.dataset.pending).toBe("true")
    expect(document.getElementById("day-5-total")?.textContent).toContain("ainda não salvo")
    expect(document.getElementById("day-1")?.dataset.pending).toBeUndefined()
  })
})

describe("renderEditor", () => {
  const editor = (selected: string | null, blocks: ServerBlock[] = [block("a", 5)]) => {
    const state = {...applySnapshot({id: "p", name: "x", blocks}, 3), selectedDay: 5 as const, selectedBlockId: selected}
    document.body.replaceChildren(...renderEditor(state))
  }

  it("shows only the empty prompt without a selection", () => {
    editor(null)
    expect(document.getElementById("block-panel-empty")).not.toBeNull()
    expect(document.getElementById("block-heading")).toBeNull()
    expect(document.getElementById("block-actions")).toBeNull()
  })

  it("offers the metronome, tuner, recorder and Note Reader chips", () => {
    expect(PLAN_TOOL_CHIPS).toEqual(["metronome", "tuner", "recorder", "note_reader"])
    editor("a")
    expect(Array.from(document.querySelectorAll("#block-tools button.tool-toggle")).map(chip => chip.id)).toEqual([
      "block-metronome",
      "block-tuner",
      "block-recorder",
      "block-note_reader",
    ])
    expect(document.getElementById("block-fretboard")).toBeNull()
  })

  it("renders the Note Reader chip as an unpressed toggle with its label", () => {
    editor("a")
    const toggle = document.getElementById("block-note_reader")!
    expect(toggle.classList.contains("tool-toggle")).toBe(true)
    expect(toggle.getAttribute("aria-pressed")).toBe("false")
    expect(toggle.textContent).toBe(t("plan.block.note_reader"))
  })

  it("lays out context, heading, actions, rule, steppers, metronome and notes in order", () => {
    editor("a")
    const order = [
      "#block-context",
      "#block-heading",
      "#block-actions",
      "#block-rule",
      "#block-duration-stepper",
      "#block-start-bpm-stepper",
      "#block-target-bpm-stepper",
      "#block-metronome",
      "#block-notes",
    ]
    const nodes = order.map(selector => document.querySelector(selector) as Element)
    nodes.forEach(node => expect(node).not.toBeNull())
    for (let i = 1; i < nodes.length; i++) {
      expect(nodes[i - 1].compareDocumentPosition(nodes[i]) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy()
    }
    expect(document.getElementById("block-context")?.textContent).toBe("Técnica · Sexta")
    expect(document.getElementById("block-heading")?.tagName).toBe("H2")
  })

  it("orders the actions as six outline text buttons, with a reason span per move", () => {
    editor("a")
    const buttons = [...document.querySelectorAll("#block-actions > button")].map(b => b.id)
    expect(buttons).toEqual([
      "block-move-up",
      "block-move-down",
      "block-move-prev-day",
      "block-move-next-day",
      "block-duplicate",
      "block-remove",
    ])
    for (const id of buttons) {
      const button = document.getElementById(id)!
      expect(button.classList.contains("block-action")).toBe(true)
      expect(button.textContent?.trim()).not.toBe("")
    }
    for (const id of ["block-move-up", "block-move-down", "block-move-prev-day", "block-move-next-day"]) {
      expect(document.getElementById(id)!.getAttribute("aria-describedby")).toBe(`${id}-reason`)
    }
    expect(document.getElementById("block-remove")?.classList.contains("block-action-danger")).toBe(false)
    expect(document.getElementById("block-move-up-reason")?.classList.contains("sr-only")).toBe(true)
  })

  it("renders the metronome toggle with a check icon that follows aria-pressed", () => {
    editor("a")
    const toggle = document.getElementById("block-metronome")!
    expect(toggle.classList.contains("tool-toggle")).toBe(true)
    expect(toggle.getAttribute("aria-pressed")).toBe("false")
    const check = toggle.querySelector(".tool-toggle-check.hero-check")!
    expect(check.getAttribute("aria-hidden")).toBe("true")
  })

  it("renders the steppers with limits, units and error lines", () => {
    editor("a", [block("a", 5, {duration_minutes: 5, start_bpm: 240, target_bpm: 100})])
    const duration = document.getElementById("block-duration") as HTMLInputElement
    expect([duration.min, duration.max, duration.step, duration.value]).toEqual(["5", "120", "5", "5"])
    expect((document.getElementById("block-duration-stepper-decrease") as HTMLButtonElement).disabled).toBe(true)
    expect((document.getElementById("block-start-bpm-stepper-increase") as HTMLButtonElement).disabled).toBe(true)
    expect((document.getElementById("block-target-bpm-stepper-increase") as HTMLButtonElement).disabled).toBe(false)
    expect(document.getElementById("block-target-bpm-error")?.hidden).toBe(true)
    expect(document.querySelector("#block-start-bpm-stepper .stepper-unit")?.textContent).toBe("bpm")
    expect(document.getElementById("block-notes")?.getAttribute("rows")).toBe("3")
  })
})
