import {afterEach, beforeEach, describe, expect, it, vi} from "vitest"
import {Board, type BoardIO, type LoadReply} from "../js/plan/board"
import {PlanLibrary} from "../js/plan/library"
import type {ServerBlock} from "../js/plan/model"
import type {Reply} from "../js/plan/sync"
import {closeExplanation} from "../js/pro_tools"

const MONDAY = new Date("2026-12-08T01:00:00Z")

function block(id: string, day: number, position: number): ServerBlock {
  return {
    id, day, position, exercise_id: `ex-${id}`, exercise_name: `Exercício ${id}`, category: "warm_up",
    duration_minutes: 15, start_bpm: 60, target_bpm: 120, tools: [], notes: "",
  }
}

const text = (selector: string) => document.querySelector(selector)?.textContent ?? ""
const changeLanguage = (lang: string) => {
  document.documentElement.lang = lang
  window.dispatchEvent(new CustomEvent("fm:language-changed"))
}
const order = () => Array.from(document.querySelectorAll("#day-3 .plan-block")).map(node => node.id)

function mountBoard(locked: string[] = []) {
  document.body.innerHTML = `
    <p id="plan-summary"><span id="week-total"></span><span id="study-days"></span></p>
    <div id="plan-board-p1" class="plan-board" data-plan-id="p1" data-locked-tools='${JSON.stringify(locked)}'></div>
    <div id="plan-save-indicator" role="status"></div><div id="plan-alert" role="alert"></div>`
  const pushed: {event: string; reply: (reply: Reply | LoadReply) => void}[] = []
  const io: BoardIO = {push: (event, _payload, reply) => pushed.push({event, reply})}
  const board = new Board(document.getElementById("plan-board-p1")!, io, {now: () => MONDAY, timeZone: "America/Sao_Paulo"})
  board.load()
  pushed[0].reply({status: "ok", plan: {id: "p1", name: "x", blocks: [block("a", 3, 0), block("b", 3, 1)]}})
  return board
}

beforeEach(() => {
  vi.useFakeTimers()
  document.documentElement.lang = "pt-BR"
})
afterEach(() => {
  vi.useRealTimers()
  document.body.innerHTML = ""
  document.documentElement.lang = ""
})

describe("plan board re-render on language change", () => {
  it("relabels the week and keeps the model, selection and order", () => {
    const board = mountBoard()
    expect(text("#day-3-select")).toContain("Quarta")
    expect(text("#study-days")).toBe("1 de 7")
    const before = order()
    const state = board.state

    changeLanguage("en-US")

    expect(text("#day-3-select")).toContain("Wednesday")
    expect(text("#study-days")).toBe("1 of 7")
    expect(board.state).toBe(state)
    expect(order()).toEqual(before)
    expect(board.state?.selectedDay).toBe(state?.selectedDay)
    board.destroy()
  })

  it("re-renders the Pro tag and an open explanation in the new language (069)", () => {
    const board = mountBoard(["note_reader"])
    document.getElementById("block-a-select")!.click()
    document.getElementById("block-note_reader")!.click()
    expect(text("#pro-explanation .notice-title")).toBe("Parte do Pro.")
    expect(text("#block-note_reader-pro-tag")).toBe("Pro")

    changeLanguage("en-US")

    expect(text("#pro-explanation .notice-title")).toBe("Part of Pro.")
    expect(text("#pro-explanation .notice-body")).toContain("Listens through the microphone")
    expect(document.getElementById("pro-explanation-close")?.getAttribute("aria-label")).toBe("Close")
    expect(text("#block-note_reader-pro-tag")).toBe("Pro")
    expect(document.getElementById("block-note_reader")?.getAttribute("aria-pressed")).toBe("false")
    closeExplanation()
    board.destroy()
  })

  it("stops re-rendering after destroy", () => {
    const board = mountBoard()
    board.destroy()
    changeLanguage("en-US")
    expect(text("#study-days")).toBe("1 de 7")
  })
})

describe("plan library re-label on language change", () => {
  function mountLibrary() {
    document.body.innerHTML = `
      <div id="plan-board-p1" class="plan-board" data-selected-day="5"></div>
      <p id="library-add-to"></p>
      <ul id="library-items"><li><button type="button" id="library-exercise-a" data-exercise-id="a" data-name="Escalas"
        data-category="technique" data-duration="20" data-start-bpm="70" data-target-bpm="110"><span>Escalas</span></button></li></ul>`
    const hook = {el: document.getElementById("library-items") as HTMLElement, sync: PlanLibrary.sync, updated: PlanLibrary.updated, cleanup: undefined as (() => void) | undefined}
    PlanLibrary.mounted.call(hook as never)
    return hook
  }

  it("relabels items and the add-to hint, then stops after destroy", () => {
    const hook = mountLibrary()
    expect(text("#library-add-to")).toBe("Toque para adicionar em Sexta")
    changeLanguage("en-US")
    expect(text("#library-add-to")).toBe("Tap to add to Friday")
    expect(document.getElementById("library-exercise-a")!.getAttribute("aria-label")).toContain("Add Escalas to Friday")

    hook.cleanup?.()
    changeLanguage("pt-BR")
    expect(text("#library-add-to")).toBe("Tap to add to Friday")
  })
})
