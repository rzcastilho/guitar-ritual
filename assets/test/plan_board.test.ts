import {afterEach, beforeEach, describe, expect, it, vi} from "vitest"
import {ADD_EVENT, Board, type BoardIO, type LoadReply} from "../js/plan/board"
import {initConnection, pendingChanged} from "../js/states/connection"
import {installLeaveGuard} from "../js/leave_guard"
import {PlanLibrary, relabel, requestOf} from "../js/plan/library"
import type {Change, ServerBlock, ServerPlan} from "../js/plan/model"
import type {Reply} from "../js/plan/sync"

type Pushed = {event: string; payload: Record<string, unknown>; reply: (reply: Reply | LoadReply) => void}

// 2026-12-08 is a Tuesday in São Paulo (UTC−3); 01:00Z is still Monday there.
const MONDAY = new Date("2026-12-08T01:00:00Z")

function block(id: string, day: number, position: number, extra: Partial<ServerBlock> = {}): ServerBlock {
  return {
    id,
    day,
    position,
    exercise_id: `ex-${id}`,
    exercise_name: `Exercício ${id}`,
    category: "warm_up",
    duration_minutes: 15,
    start_bpm: 60,
    target_bpm: 120,
    tools: [],
    notes: "",
    ...extra,
  }
}

function page() {
  document.body.innerHTML = `
    <p id="plan-summary"><span id="week-total"></span><span id="study-days"></span></p>
    <div id="plan-board-p1" class="plan-board" data-plan-id="p1"></div>
    <ul id="library-items">
      <li><button type="button" id="library-exercise-a" data-exercise-id="a" data-name="Escalas"
        data-category="technique" data-duration="20" data-start-bpm="70" data-target-bpm="110"></button></li>
    </ul>
    <div id="plan-save-indicator" role="status"></div>
    <div id="plan-alert" role="alert"></div>`
  return document.getElementById("plan-board-p1") as HTMLElement
}

function harness(plan: ServerPlan = {id: "p1", name: "Meu plano", blocks: []}, locked: string[] = []) {
  const root = page()
  if (locked.length > 0) root.dataset.lockedTools = JSON.stringify(locked)
  const pushed: Pushed[] = []
  const io: BoardIO = {push: (event, payload, reply) => pushed.push({event, payload: payload as never, reply})}
  let n = 0
  const board = new Board(root, io, {now: () => MONDAY, timeZone: "America/Sao_Paulo", uuid: () => `id-${++n}`})
  board.load()
  pushed[0].reply({status: "ok", plan})
  const changes = () => pushed.filter(p => p.event === "change")
  return {board, root, pushed, changes}
}

const text = (id: string) => document.getElementById(id)?.textContent ?? ""
const add = (root: HTMLElement, name = "Escalas") =>
  root.dispatchEvent(
    new CustomEvent(ADD_EVENT, {
      detail: {exerciseId: "a", name, category: "technique", duration: 20, startBpm: 70, targetBpm: 110},
    }),
  )

beforeEach(() => vi.useFakeTimers())
afterEach(() => {
  vi.useRealTimers()
  document.body.innerHTML = ""
})

describe("plan scope", () => {
  it("loads with the plan id and sends it on every change", () => {
    const {pushed, changes, root} = harness()
    expect(pushed[0].event).toBe("load")
    expect(pushed[0].payload).toEqual({plan_id: "p1"})

    add(root)
    expect(changes()[0].payload.plan_id).toBe("p1")
  })

  it("a plan_gone reply to a change shows the message, drops the queue and refreshes the list", () => {
    const {pushed, changes, root} = harness()
    add(root)
    changes()[0].reply({status: "plan_gone", message: "Plan deleted elsewhere"})

    expect(text("plan-alert")).toBe("Plan deleted elsewhere")
    expect(pushed.at(-1)?.event).toBe("refresh_plans")
    expect(pushed.filter(p => p.event === "change")).toHaveLength(1)
  })

  it("a plan_gone reply to load shows the message and refreshes the list", () => {
    const root = page()
    const pushed: Pushed[] = []
    const board = new Board(root, {push: (event, payload, reply) => pushed.push({event, payload: payload as never, reply})})
    board.load()
    pushed[0].reply({status: "plan_gone", message: "Gone"})

    expect(text("plan-alert")).toBe("Gone")
    expect(pushed[1].event).toBe("refresh_plans")
  })
})

describe("week", () => {
  it("draws seven days with today selected and every empty day resting", () => {
    harness()

    for (const day of [1, 2, 3, 4, 5, 6, 7]) {
      expect(document.getElementById(`day-${day}`)).not.toBeNull()
      expect(document.getElementById(`day-${day}`)?.dataset.rest).toBe("true")
      expect(document.getElementById(`day-${day}-total`)?.textContent).toBe(day === 1 ? "Livre · hoje" : "Livre")
      expect(document.querySelector(`#day-${day} .plan-rest-label`)?.textContent).toBe("Descanso")
    }
    const monday = document.getElementById("day-1-select")
    expect(monday?.getAttribute("aria-pressed")).toBe("true")
    expect(monday?.getAttribute("aria-current")).toBe("date")
    expect(monday?.textContent).toContain("hoje")
    expect(document.getElementById("day-2-select")?.hasAttribute("aria-current")).toBe(false)
    expect(document.getElementById("day-2-select")?.getAttribute("aria-pressed")).toBe("false")
    expect(document.querySelectorAll("[data-rest='true']").length).toBe(7)
    expect(document.getElementById("block-panel-empty")).not.toBeNull()
  })

  it("shows stored blocks, totals and study days", () => {
    harness({
      id: "p1",
      name: "x",
      blocks: [block("a", 3, 0), block("b", 3, 1, {duration_minutes: 45}), block("c", 5, 0)],
    })

    expect(text("day-3-total")).toBe("1h 00")
    expect(text("day-5-total")).toBe("15 min")
    expect(text("week-total")).toContain("1h 15")
    expect(text("study-days")).toBe("2 de 7")
    expect(document.querySelectorAll("#day-3 .plan-block").length).toBe(2)
    expect(document.getElementById("day-3")?.dataset.rest).toBeUndefined()
    expect(document.querySelectorAll("[data-rest='true']").length).toBe(5)
  })

  it("flags a day over four hours with text and icon", () => {
    harness({id: "p1", name: "x", blocks: [block("a", 2, 0, {duration_minutes: 120}), block("b", 2, 1, {duration_minutes: 120}), block("c", 4, 0, {duration_minutes: 120})]})
    // 240 minutes is not over the limit
    expect(document.getElementById("day-2-total")?.dataset.overLimit).toBeUndefined()

    harness({id: "p1", name: "x", blocks: [block("a", 2, 0, {duration_minutes: 120}), block("b", 2, 1, {duration_minutes: 120}), block("c", 2, 2, {duration_minutes: 5})]})
    const total = document.getElementById("day-2-total")
    expect(total?.dataset.overLimit).toBe("true")
    expect(total?.textContent).toContain("mais de 4 h")
    expect(total?.querySelector(".plan-icon")).not.toBeNull()
  })

  it("selecting a day or a block follows the selection rules", () => {
    harness({id: "p1", name: "x", blocks: [block("a", 3, 0)]})

    document.getElementById("block-a-select")?.click()
    expect(document.getElementById("block-a-select")?.getAttribute("aria-pressed")).toBe("true")
    // The block's day stays selected too (a day is always selected).
    expect(document.getElementById("day-3-select")?.getAttribute("aria-pressed")).toBe("true")
    expect(document.getElementById("block-context")?.textContent).toContain("Quarta")
    expect(document.getElementById("block-panel-empty")).toBeNull()

    document.getElementById("day-5-select")?.click()
    expect(document.getElementById("day-5-select")?.getAttribute("aria-pressed")).toBe("true")
    expect(document.getElementById("block-a-select")?.getAttribute("aria-pressed")).toBe("false")
    expect(document.getElementById("block-panel-empty")).not.toBeNull()
  })

  it("renders exercise names as text, never as markup (R-16)", () => {
    const name = `<img src=x onerror="window.pwned=1"><b>x</b>`
    harness({id: "p1", name: "x", blocks: [block("a", 1, 0, {exercise_name: name})]})

    expect(document.querySelector("#block-a img, #block-a b")).toBeNull()
    expect(document.querySelector("#block-a .plan-block-name")?.textContent).toBe(name)
    expect((window as unknown as {pwned?: number}).pwned).toBeUndefined()
  })

  it("starts on today with no block selected and moves focus on selection", () => {
    harness({id: "p1", name: "x", blocks: [block("a", 3, 0)]})

    expect(document.getElementById("plan-board-p1")?.dataset.selectedDay).toBe("1")
    expect(document.querySelectorAll("[aria-pressed='true']").length).toBe(1)
    document.getElementById("block-a-select")?.click()
    expect(document.activeElement?.id).toBe("block-a-select")
    document.getElementById("day-5-select")?.click()
    expect(document.activeElement?.id).toBe("day-5-select")
  })

  it("keeps the summary values in step with edits", () => {
    harness({
      id: "p1",
      name: "x",
      blocks: [block("a", 1, 0, {duration_minutes: 120}), block("b", 2, 0, {duration_minutes: 120}), block("c", 3, 0, {duration_minutes: 5})],
    })
    expect(text("week-total")).toBe("4h 05")
    expect(text("study-days")).toBe("3 de 7")

    document.getElementById("block-c-select")?.click()
    document.getElementById("block-remove")?.click()
    expect(text("week-total")).toBe("4h 00")
    expect(text("study-days")).toBe("2 de 7")
  })

  it("shows no origin badge on blocks but keeps data-origin for tests", () => {
    harness({
      id: "p1",
      name: "x",
      blocks: [block("a", 1, 0, {origin: "template"}), block("b", 1, 1, {origin: "own"})],
    })

    expect(document.querySelector("#block-a [data-role=origin-badge]")).toBeNull()
    expect(document.getElementById("block-a-select")?.dataset.origin).toBe("template")
    expect(document.getElementById("block-b-select")?.dataset.origin).toBe("own")
  })
})

describe("adding from the library", () => {
  it("appends to the end of the selected day, selects the block and sends one change", () => {
    const {root, changes} = harness({id: "p1", name: "x", blocks: []})
    document.getElementById("day-3-select")?.click()

    add(root)
    add(root)

    const blocks = document.querySelectorAll("#day-3 .plan-block")
    expect(blocks.length).toBe(2)
    expect(blocks[1].querySelector("button")?.getAttribute("aria-pressed")).toBe("true")
    expect(text("day-3-total")).toBe("40 min")
    expect(text("week-total")).toContain("40 min")
    expect(document.querySelectorAll("[data-rest='true']").length).toBe(6)

    // One change in flight; the second waits for the reply.
    expect(changes().length).toBe(1)
    const first = changes()[0].payload as unknown as Change
    expect(first).toMatchObject({op: "add", exercise_id: "a", day: 3})
    expect(typeof first.id).toBe("string")
    changes()[0].reply({status: "ok"})
    expect(changes().length).toBe(2)
  })

  it("does not flash the pending form for a change that is in flight", () => {
    const {root, changes} = harness()
    add(root)
    const id = (changes()[0].payload as {block_id: string}).block_id

    expect(document.getElementById(`block-${id}`)?.dataset.pending).toBeUndefined()
    changes()[0].reply({status: "ok"})
    expect(document.querySelectorAll("[data-pending]").length).toBe(0)
  })

  it("replaces the optimistic block with the canonical one", () => {
    const {root, changes} = harness()
    add(root)
    const id = (changes()[0].payload as {block_id: string}).block_id

    changes()[0].reply({status: "ok", block: block(id, 1, 0, {exercise_name: "Nome do servidor", duration_minutes: 30})})
    expect(document.querySelector(`#block-${id} .plan-block-name`)?.textContent).toBe("Nome do servidor")
    expect(text("day-1-total")).toBe("30 min · hoje")
  })

  it("keeps an edit made before the add was confirmed when the canonical block arrives", () => {
    const {root, changes} = harness()
    add(root)
    const id = (changes()[0].payload as {block_id: string}).block_id

    const duration = document.getElementById("block-duration") as HTMLInputElement
    duration.value = "45"
    duration.dispatchEvent(new Event("input", {bubbles: true}))
    duration.dispatchEvent(new Event("change", {bubbles: true}))
    expect(text("day-1-total")).toBe("45 min · hoje")

    // The add reply carries the stored defaults; the queued edit must still show.
    changes()[0].reply({status: "ok", block: block(id, 1, 0, {duration_minutes: 20})})
    expect(text("day-1-total")).toBe("45 min · hoje")
    expect(duration.value).toBe("45")

    // The edit is sent next and confirmed without a block: nothing moves back.
    expect(changes()[1].payload).toMatchObject({op: "update", block_id: id, field: "duration_minutes", value: 45})
    changes()[1].reply({status: "ok"})
    expect(text("day-1-total")).toBe("45 min · hoje")
  })

  it("selects the new block and refuses beyond 30 blocks per day", () => {
    const blocks = Array.from({length: 30}, (_, i) => block(`f${i}`, 5, i))
    const {root, changes} = harness({id: "p1", name: "x", blocks})
    document.getElementById("day-5-select")?.click()

    add(root)
    expect(document.querySelectorAll("#day-5 .plan-block").length).toBe(30)
    expect(changes().length).toBe(0)
    expect(document.getElementById("plan-alert")?.textContent).not.toBe("")
  })

  it("a refused add disappears again and the message is announced", () => {
    const {root, changes} = harness()
    add(root)

    changes()[0].reply({status: "full", day: 1, message: "Este dia já tem 30 blocos."})
    expect(document.querySelectorAll(".plan-block").length).toBe(0)
    expect(text("plan-alert")).toBe("Este dia já tem 30 blocos.")
    expect(document.getElementById("day-1")?.dataset.rest).toBe("true")
  })

  it("does not add to a day that already has 30 blocks", () => {
    const blocks = Array.from({length: 30}, (_, i) => block(`b${i}`, 1, i))
    const {root, changes} = harness({id: "p1", name: "x", blocks})

    add(root)
    expect(document.querySelectorAll("#day-1 .plan-block").length).toBe(30)
    expect(changes().length).toBe(0)
    expect(text("plan-alert")).toBe("Este dia já tem 30 blocos.")
  })

  it("keeps an unconfirmed add visible after the plan is loaded again", () => {
    const {board, root, pushed} = harness()
    add(root)
    board.load()
    pushed[pushed.length - 1].reply({status: "ok", plan: {id: "p1", name: "x", blocks: []}})

    expect(document.querySelectorAll("#day-1 .plan-block").length).toBe(1)
  })
})

const indicator = () => document.getElementById("plan-save-indicator")?.querySelector("[data-state]")?.getAttribute("data-state")

describe("save indicator", () => {
  it("shows Saving then Saved after the change is confirmed, and Saved goes away after 3 s", () => {
    const {root, changes} = harness()
    add(root)
    expect(indicator()).toBe("saving")
    changes()[0].reply({status: "ok"})
    expect(indicator()).toBe("saved")
    vi.advanceTimersByTime(2999)
    expect(indicator()).toBe("saved")
    vi.advanceTimersByTime(1)
    expect(indicator()).toBeUndefined()
  })

  it("shows Not saved on a retry reply while online, keeps the block, and Try again ends in Saved", () => {
    const {root, changes} = harness()
    add(root)
    changes()[0].reply({status: "retry"})
    expect(indicator()).toBe("not-saved")
    expect(document.querySelectorAll("#day-1 .plan-block").length).toBe(1)
    vi.advanceTimersByTime(10_000)
    expect(indicator()).toBe("saving")
    // the automatic resend already went; fail again to get back to Not saved
    changes()[changes().length - 1].reply({status: "retry"})
    expect(indicator()).toBe("not-saved")

    ;(document.getElementById("plan-save-retry") as HTMLButtonElement).click()
    expect(indicator()).toBe("saving")
    changes()[changes().length - 1].reply({status: "ok"})
    expect(indicator()).toBe("saved")
  })

  it("does not show Not saved while the browser is offline", () => {
    const online = vi.spyOn(navigator, "onLine", "get").mockReturnValue(false)
    try {
      const {root, board, changes} = harness()
      add(root)
      board.sync.disconnected()
      vi.advanceTimersByTime(10_000)
      expect(indicator()).not.toBe("not-saved")
      online.mockReturnValue(true)
      board.sync.reconnected()
      changes()[changes().length - 1].reply({status: "ok"})
      expect(indicator()).toBe("saved")
    } finally {
      online.mockRestore()
    }
  })

  it.each(["invalid", "gone", "unavailable"] as const)("clears the indicator on a %s rejection", status => {
    const {root, changes} = harness()
    add(root)
    expect(indicator()).toBe("saving")
    const reply = status === "invalid" ? {status, errors: {name: "x"}} : {status}
    changes()[0].reply(reply as Reply)
    expect(indicator()).toBeUndefined()
  })

  it("clears the indicator on a full rejection", () => {
    const {root, changes} = harness()
    add(root)
    changes()[0].reply({status: "full", day: 1})
    expect(indicator()).toBeUndefined()
  })
})

describe("pending form and warnings", () => {
  it("gives the block and the day the pending form while offline and clears it when saved", () => {
    const {root, board, changes} = harness()
    add(root)
    board.sync.disconnected()

    const block = document.querySelector("#day-1 .plan-block") as HTMLElement
    expect(block.dataset.pending).toBe("true")
    expect(block.querySelector(".pending-meta")?.textContent).toContain("ainda não salvo")
    const day = document.getElementById("day-1")!
    expect(day.dataset.pending).toBe("true")
    expect(day.querySelector(".pending-meta")).not.toBeNull()

    board.sync.reconnected()
    changes()[changes().length - 1].reply({status: "ok"})
    expect(document.querySelectorAll("[data-pending]").length).toBe(0)
    expect(document.querySelectorAll(".pending-meta").length).toBe(0)
  })

  it("counts queued changes as a pending source of the banner and unregisters on destroy", () => {
    const {root, board} = harness()
    document.body.insertAdjacentHTML(
      "beforeend",
      '<div id="offline-banner" data-offline-context="plan" hidden><strong class="offline-banner-title"></strong><span class="offline-banner-detail"></span><span id="offline-pending" hidden></span></div>',
    )
    initConnection()
    window.dispatchEvent(new Event("offline"))
    expect(document.getElementById("offline-pending")!.hidden).toBe(true)

    add(root)
    expect(document.getElementById("offline-pending")!.hidden).toBe(false)
    expect(document.getElementById("offline-pending")!.textContent).toMatch(/^1 /)

    board.destroy()
    pendingChanged()
    expect(document.getElementById("offline-pending")!.hidden).toBe(true)
    window.dispatchEvent(new Event("online"))
  })

  it("keeps the change after a retry reply and resends it after the backoff", () => {
    const {root, changes} = harness()
    add(root)
    changes()[0].reply({status: "retry"})
    expect(document.querySelector("#day-1 .plan-block")?.getAttribute("data-pending")).toBe("true")

    vi.advanceTimersByTime(1000)
    expect(changes().length).toBe(2)
    changes()[1].reply({status: "ok"})
    expect(document.querySelectorAll("[data-pending]").length).toBe(0)
  })

  it("flags 245 minutes as over the limit and 240 as not", () => {
    harness({id: "p1", name: "x", blocks: [block("a", 2, 0, {duration_minutes: 120}), block("b", 2, 1, {duration_minutes: 120})]})
    expect(document.getElementById("day-2-total")?.dataset.overLimit).toBeUndefined()
    expect(document.getElementById("day-2-total")?.textContent).not.toContain("mais de 4 h")

    harness({id: "p1", name: "x", blocks: [block("a", 2, 0, {duration_minutes: 120}), block("b", 2, 1, {duration_minutes: 120}), block("c", 2, 2, {duration_minutes: 5})]})
    const total = document.getElementById("day-2-total")
    expect(total?.dataset.overLimit).toBe("true")
    expect(total?.textContent).toContain("mais de 4 h")
    expect(total?.querySelector(".plan-icon")).not.toBeNull()
  })

  it("the leave guard asks while the queue is dirty and not otherwise", () => {
    document.body.insertAdjacentHTML(
      "beforeend",
      `<a id="menu-link" href="/exercises">Exercícios</a>
       <dialog id="plan-leave-dialog"><button id="plan-leave-stay">Ficar</button><button id="plan-leave-discard">Sair</button></dialog>`,
    )
    const dialog = document.getElementById("plan-leave-dialog") as HTMLDialogElement
    dialog.showModal ??= function (this: HTMLDialogElement) { this.setAttribute("open", "") }
    dialog.close ??= function (this: HTMLDialogElement) { this.removeAttribute("open") }
    const {root, board, changes} = harness()
    const uninstall = installLeaveGuard({
      isDirty: () => board.sync.isDirty(),
      dialogId: "plan-leave-dialog",
      stayId: "plan-leave-stay",
      discardId: "plan-leave-discard",
    })
    const unload = () => {
      const event = new Event("beforeunload", {cancelable: true})
      window.dispatchEvent(event)
      return event.defaultPrevented
    }

    expect(unload()).toBe(false)

    add(root)
    expect(board.sync.isDirty()).toBe(true)
    expect(unload()).toBe(true)

    changes()[changes().length - 1].reply({status: "ok"})
    expect(board.sync.isDirty()).toBe(false)
    expect(unload()).toBe(false)
    uninstall()
  })
})

describe("library items", () => {
  it("are labelled with the selected day and carry their defaults", () => {
    page()
    relabel(document, 3)
    const button = document.getElementById("library-exercise-a") as HTMLElement
    expect(button.getAttribute("aria-label")).toMatch(/^Adicionar Escalas a Quarta/)
    expect(requestOf(button)).toEqual({
      exerciseId: "a",
      name: "Escalas",
      category: "technique",
      duration: 20,
      startBpm: 70,
      targetBpm: 110,
    })
  })

  it("relays a click to the board and relabels when the day changes", () => {
    const {root} = harness()
    const items = document.getElementById("library-items") as HTMLElement
    const hook = {el: items, sync: PlanLibrary.sync, mounted: PlanLibrary.mounted, updated: PlanLibrary.updated} as never
    PlanLibrary.mounted.call(hook)

    const seen: unknown[] = []
    root.addEventListener(ADD_EVENT, event => seen.push((event as CustomEvent).detail))
    document.getElementById("library-exercise-a")?.click()
    expect(seen).toHaveLength(1)
    expect(document.querySelectorAll("#day-1 .plan-block").length).toBe(1)

    document.getElementById("day-6-select")?.click()
    expect(document.getElementById("library-exercise-a")?.getAttribute("aria-label")).toMatch(
      /^Adicionar Escalas a Sábado/,
    )
  })
})

describe("block panel", () => {
  const input = (id: string) => document.getElementById(id) as HTMLInputElement | HTMLTextAreaElement
  const commit = (id: string, value: string) => {
    const field = input(id)
    field.value = value
    field.dispatchEvent(new Event("input", {bubbles: true}))
    field.dispatchEvent(new Event("change", {bubbles: true}))
  }
  const open = (extra: Partial<ServerBlock> = {}, locked: string[] = []) => {
    const h = harness({id: "p1", name: "x", blocks: [block("a", 3, 0, extra), block("b", 3, 1)]}, locked)
    document.getElementById("block-a-select")?.click()
    return h
  }

  const press = (id: string) => (document.getElementById(id) as HTMLButtonElement).click()

  it("a stepper press commits an update and repeated presses coalesce per field", () => {
    const {changes, board} = open()
    press("block-duration-stepper-increase")
    expect(input("block-duration").value).toBe("20")
    expect(changes().at(-1)?.payload).toMatchObject({op: "update", field: "duration_minutes", value: 20})
    expect(text("day-3-total")).toBe("35 min")

    // The first update is in flight; the next two presses wait and collapse into one.
    press("block-duration-stepper-increase")
    press("block-duration-stepper-increase")
    expect(input("block-duration").value).toBe("30")
    expect(board.sync.pending().filter(c => c.op === "update")).toHaveLength(2)
    expect(board.sync.pending().at(-1)).toMatchObject({value: 30})
  })

  it("disables a stepper button at its limit and moves focus to the opposite button", () => {
    open({duration_minutes: 10, start_bpm: 41, target_bpm: 240})
    const decrease = document.getElementById("block-duration-stepper-decrease") as HTMLButtonElement
    decrease.focus()
    press("block-duration-stepper-decrease")
    expect(input("block-duration").value).toBe("5")
    expect(decrease.disabled).toBe(true)
    expect(document.activeElement?.id).toBe("block-duration-stepper-increase")

    press("block-start-bpm-stepper-decrease")
    expect(input("block-start-bpm").value).toBe("40")
    expect((document.getElementById("block-start-bpm-stepper-decrease") as HTMLButtonElement).disabled).toBe(true)
    expect((document.getElementById("block-target-bpm-stepper-increase") as HTMLButtonElement).disabled).toBe(true)
  })

  it("accepts a starting tempo above the target and keeps them independent", () => {
    const {board} = open({target_bpm: 90})
    commit("block-start-bpm", "130")
    commit("block-target-bpm", "120")
    expect(board.sync.pending()).toEqual(
      expect.arrayContaining([
        expect.objectContaining({field: "start_bpm", value: 130}),
        expect.objectContaining({field: "target_bpm", value: 120}),
      ]),
    )
    expect(document.getElementById("block-start-bpm-error")?.hidden).toBe(true)
  })

  it("refuses a typed off-step duration without storing it", () => {
    const {changes} = open()
    const before = changes().length
    commit("block-duration", "17")
    expect(changes()).toHaveLength(before)
    expect(document.getElementById("block-duration-error")?.hidden).toBe(false)
    expect(input("block-duration").value).toBe("15")
  })

  it("shows the empty hint, then the selected block's values and the rule", () => {
    open({duration_minutes: 30, start_bpm: 70, target_bpm: 90, notes: "oi", tools: ["metronome"]})

    expect(document.getElementById("block-panel-empty")).toBeNull()
    expect(document.getElementById("block-rule")?.textContent).toContain("só para este bloco")
    expect(input("block-duration").value).toBe("30")
    expect(input("block-start-bpm").value).toBe("70")
    expect(input("block-target-bpm").value).toBe("90")
    expect(input("block-notes").value).toBe("oi")
    expect(document.getElementById("block-notes-count")?.textContent).toContain("2 de 2.000")
    expect(document.getElementById("block-metronome")?.getAttribute("aria-pressed")).toBe("true")
    expect(input("block-duration").getAttribute("aria-describedby")).toBe("block-duration-error")
    expect(document.getElementById("block-duration-error")).not.toBeNull()
  })

  it("a valid duration updates the block and the totals and is sent", () => {
    const {changes} = open()
    commit("block-duration", "45")

    expect(changes().at(-1)?.payload).toMatchObject({op: "update", block_id: "a", field: "duration_minutes", value: 45})
    expect(text("day-3-total")).toBe("1h 00")
    expect(document.getElementById("block-duration-error")?.hidden).toBe(true)
  })

  it("a refused value keeps the previous one and shows the message", () => {
    const {changes} = open()
    commit("block-duration", "7")

    expect(changes().length).toBe(0)
    expect(input("block-duration").value).toBe("15")
    expect(text("block-duration-error")).toContain("5 a 120")
    expect(document.getElementById("block-duration-error")?.hidden).toBe(false)
    expect(input("block-duration").getAttribute("aria-invalid")).toBe("true")

    commit("block-start-bpm", "39")
    expect(text("block-start-bpm-error")).toContain("40 e 240")
    expect(input("block-start-bpm").value).toBe("60")
    commit("block-target-bpm", "60.5")
    expect(text("block-target-bpm-error")).toContain("inteiro")

    commit("block-duration", "20")
    expect(document.getElementById("block-duration-error")?.hidden).toBe(true)
  })

  it("an invalid reply from the server reverts the field with its message", () => {
    const {changes, pushed} = open()
    commit("block-duration", "20")
    changes().at(-1)?.reply({status: "invalid", errors: {duration_minutes: "Duração inválida do servidor"}})

    expect(text("block-duration-error")).toBe("Duração inválida do servidor")
    const load = pushed.at(-1)
    expect(load?.event).toBe("load")
    load?.reply({status: "ok", plan: {id: "p1", name: "x", blocks: [block("a", 3, 0), block("b", 3, 1)]}})
    expect(input("block-duration").value).toBe("15")
    expect(text("block-duration-error")).toBe("Duração inválida do servidor")
  })

  it("notes show a counter, are sent after 1 s idle and only the latest value", () => {
    const {changes} = open()
    const notes = input("block-notes")
    notes.value = "a"
    notes.dispatchEvent(new Event("input", {bubbles: true}))
    notes.value = "ab"
    notes.dispatchEvent(new Event("input", {bubbles: true}))

    expect(text("block-notes-count")).toContain("2 de 2.000")
    vi.advanceTimersByTime(999)
    expect(changes().length).toBe(0)
    vi.advanceTimersByTime(1)
    expect(changes().length).toBe(1)
    expect(changes()[0].payload).toMatchObject({op: "update", field: "notes", value: "ab"})
  })

  it("notes are sent at once on blur and are not overwritten by a redraw while typing", () => {
    const {changes} = open()
    const notes = input("block-notes")
    notes.focus()
    notes.value = "rascunho"
    notes.dispatchEvent(new Event("input", {bubbles: true}))
    commit("block-duration", "20")
    expect(notes.isConnected).toBe(true)
    expect(input("block-notes").value).toBe("rascunho")

    notes.dispatchEvent(new FocusEvent("focusout", {bubbles: true}))
    // One change at a time: the notes follow once the duration is confirmed.
    changes()[0].reply({status: "ok"})
    expect(changes().map(c => (c.payload as {field: string}).field)).toEqual(["duration_minutes", "notes"])
  })

  it("notes over 2,000 characters are refused and never sent", () => {
    const {changes} = open({notes: "antes"})
    const notes = input("block-notes")
    notes.value = "x".repeat(2001)
    notes.dispatchEvent(new Event("input", {bubbles: true}))
    vi.advanceTimersByTime(2000)

    expect(changes().length).toBe(0)
    expect(text("block-notes-error")).toContain("2.000")
    notes.dispatchEvent(new FocusEvent("focusout", {bubbles: true}))
    expect(notes.value).toBe("antes")
  })

  it("the metronome toggles aria-pressed and sends set_tool", () => {
    const {changes} = open()
    const button = document.getElementById("block-metronome") as HTMLElement
    expect(button.getAttribute("aria-pressed")).toBe("false")

    button.click()
    expect(document.getElementById("block-metronome")?.getAttribute("aria-pressed")).toBe("true")
    expect(changes().at(-1)?.payload).toMatchObject({op: "set_tool", tool: "metronome", on: true})
    document.getElementById("block-metronome")?.click()
    expect(document.getElementById("block-metronome")?.getAttribute("aria-pressed")).toBe("false")
  })

  it.each(["tuner", "recorder", "note_reader"])("the %s chip toggles aria-pressed and sends set_tool", tool => {
    const {changes} = open()
    const id = `block-${tool}`
    expect(document.getElementById(id)?.getAttribute("aria-pressed")).toBe("false")

    document.getElementById(id)?.click()
    expect(document.getElementById(id)?.getAttribute("aria-pressed")).toBe("true")
    expect(changes().at(-1)?.payload).toMatchObject({op: "set_tool", tool, on: true})
    document.getElementById(id)?.click()
    expect(document.getElementById(id)?.getAttribute("aria-pressed")).toBe("false")
  })

  describe("Note Reader locked on Free (069, US4-3)", () => {
    const tagOf = () => document.getElementById("block-note_reader-pro-tag")

    it("off: the chip carries the Pro tag, opens the explanation and sends nothing", () => {
      const {changes} = open({}, ["note_reader", "edit_caged"])
      expect(tagOf()?.textContent).toBe("Pro")

      press("block-note_reader")
      expect(document.getElementById("pro-explanation")?.getAttribute("role")).toBe("status")
      expect(document.getElementById("pro-explanation")?.getAttribute("data-capability")).toBe("note_reader")
      expect(changes()).toHaveLength(0)
      expect(document.getElementById("block-note_reader")?.getAttribute("aria-pressed")).toBe("false")
    })

    it("on: the chip is plain and can be turned off", () => {
      const {changes} = open({tools: ["note_reader"]}, ["note_reader"])
      expect(tagOf()).toBeNull()
      expect(document.getElementById("block-note_reader")?.getAttribute("aria-pressed")).toBe("true")

      press("block-note_reader")
      expect(document.getElementById("pro-explanation")).toBeNull()
      expect(changes().at(-1)?.payload).toMatchObject({op: "set_tool", tool: "note_reader", on: false})
      expect(tagOf()?.textContent).toBe("Pro")
    })

    it("the metronome, tuner and recorder chips stay free", () => {
      const {changes} = open({}, ["note_reader"])
      for (const tool of ["metronome", "tuner", "recorder"]) {
        expect(document.querySelector(`#block-${tool} .tag`)).toBeNull()
        press(`block-${tool}`)
        expect(document.getElementById(`block-${tool}`)?.getAttribute("aria-pressed")).toBe("true")
      }
      expect(changes().length).toBeGreaterThan(0)
      expect(document.getElementById("pro-explanation")).toBeNull()
    })

    it("nothing locked: no tag and the chip turns on as before", () => {
      const {changes} = open()
      expect(tagOf()).toBeNull()
      press("block-note_reader")
      expect(changes().at(-1)?.payload).toMatchObject({op: "set_tool", tool: "note_reader", on: true})
    })

    it("the server refusal of a hand-made turn-on shows its message and reloads the block", () => {
      const {changes, pushed} = open()
      press("block-note_reader")
      changes().at(-1)?.reply({status: "invalid", errors: {tool: "Note Reader is part of Pro"}})
      expect(text("plan-alert")).toContain("Note Reader is part of Pro")
      expect(pushed.at(-1)?.event).toBe("load")
    })
  })

  it("the tools group holds the metronome, tuner, recorder and Note Reader chips", () => {
    open()
    const group = document.getElementById("block-tools") as HTMLElement
    expect(Array.from(group.querySelectorAll("button")).map(chip => chip.id)).toEqual([
      "block-metronome",
      "block-tuner",
      "block-recorder",
      "block-note_reader",
    ])
    expect(document.getElementById("block-fretboard")).toBeNull()
  })

  it("values belong to the selected block only", () => {
    open()
    commit("block-duration", "60")
    document.getElementById("block-b-select")?.click()
    expect(input("block-duration").value).toBe("15")
  })

  it("renders notes with markup as text", () => {
    open({notes: "<img src=x onerror=alert(1)> <b>x</b>"})
    expect(input("block-notes").value).toBe("<img src=x onerror=alert(1)> <b>x</b>")
    expect(document.querySelector("#block-panel img, #block-panel b")).toBeNull()
  })

  it("going back to a day shows the empty hint again", () => {
    open()
    document.getElementById("day-3-select")?.click()
    expect(document.getElementById("block-panel-empty")).not.toBeNull()
    expect(document.getElementById("block-duration")).toBeNull()
  })
})

describe("reorder, move, duplicate and remove", () => {
  const ids = (day: number) =>
    [...document.querySelectorAll(`#day-${day} .plan-block`)].map(node => node.id.replace("block-", ""))
  const button = (id: string) => document.getElementById(id) as HTMLElement
  const disabled = (id: string) => button(id).getAttribute("aria-disabled") === "true"

  function open(blocks: ServerBlock[], select: string) {
    const h = harness({id: "p1", name: "x", blocks})
    button(`block-${select}-select`).click()
    return h
  }

  const three = [block("a", 3, 0), block("b", 3, 1), block("c", 3, 2)]

  it("up and down swap, keep the block selected and send the direction", () => {
    const {changes} = open(three, "b")

    button("block-move-up").click()
    expect(ids(3)).toEqual(["b", "a", "c"])
    expect(button("block-b-select").getAttribute("aria-pressed")).toBe("true")
    expect(changes().at(-1)?.payload).toMatchObject({op: "move", block_id: "b", direction: "up"})
    expect(document.activeElement?.id).toBe("block-move-up")

    changes()[0].reply({status: "ok"})
    button("block-move-down").click()
    expect(ids(3)).toEqual(["a", "b", "c"])
  })

  it("marks unavailable moves with aria-disabled and an accessible reason", () => {
    open(three, "a")
    expect(disabled("block-move-up")).toBe(true)
    expect(text("block-move-up-reason")).toContain("primeiro")
    expect(button("block-move-up").getAttribute("aria-describedby")).toBe("block-move-up-reason")
    expect(disabled("block-move-down")).toBe(false)
    expect(text("block-move-down-reason")).toBe("")

    button("block-c-select").click()
    expect(disabled("block-move-down")).toBe(true)
    expect(text("block-move-down-reason")).toContain("último")
  })

  it("an only block can neither go up nor down", () => {
    open([block("a", 3, 0)], "a")
    expect(disabled("block-move-up")).toBe(true)
    expect(disabled("block-move-down")).toBe(true)
  })

  it("Monday has no previous day and Sunday no next day", () => {
    open([block("a", 1, 0)], "a")
    expect(disabled("block-move-prev-day")).toBe(true)
    expect(text("block-move-prev-day-reason")).toContain("Segunda")
    expect(disabled("block-move-next-day")).toBe(false)

    open([block("a", 7, 0)], "a")
    expect(disabled("block-move-next-day")).toBe(true)
    expect(text("block-move-next-day-reason")).toContain("Domingo")
  })

  it("a full destination day makes the move unavailable", () => {
    const full = Array.from({length: 30}, (_, i) => block(`f${i}`, 4, i))
    open([block("a", 3, 0), ...full], "a")
    expect(disabled("block-move-next-day")).toBe(true)
    expect(text("block-move-next-day-reason")).toContain("30")
    expect(disabled("block-move-prev-day")).toBe(false)
  })

  it("an unavailable action does nothing but announce its reason", () => {
    const {changes} = open(three, "a")
    button("block-move-up").click()
    expect(changes().length).toBe(0)
    expect(text("plan-alert")).toContain("primeiro")
  })

  it("next day appends to the adjacent day, selects it and keeps the block selected", () => {
    const {changes} = open([...three, block("d", 4, 0)], "b")
    button("block-move-next-day").click()

    expect(ids(3)).toEqual(["a", "c"])
    expect(ids(4)).toEqual(["d", "b"])
    expect(button("day-4-select").getAttribute("aria-pressed")).toBe("true")
    expect(document.getElementById("day-4")?.dataset.selected).toBe("true")
    expect(button("block-b-select").getAttribute("aria-pressed")).toBe("true")
    expect(text("block-context")).toContain("Quinta")
    expect(changes().at(-1)?.payload).toMatchObject({op: "move", direction: "next_day"})
    expect(text("day-3-total")).toBe("30 min")
    expect(text("day-4-total")).toBe("30 min")
  })

  it("duplicate inserts the copy below the source and selects it", () => {
    const {changes} = open(
      [block("a", 3, 0, {notes: "nota", tools: ["metronome"], duration_minutes: 25}), block("b", 3, 1)],
      "a",
    )
    button("block-duplicate").click()

    expect(ids(3)).toEqual(["a", "id-1", "b"])
    expect(button("block-id-1-select").getAttribute("aria-pressed")).toBe("true")
    expect(changes().at(-1)?.payload).toMatchObject({op: "duplicate", block_id: "a", new_block_id: "id-1"})
    expect((document.getElementById("block-duration") as HTMLInputElement).value).toBe("25")
    expect((document.getElementById("block-notes") as HTMLTextAreaElement).value).toBe("nota")
    expect(document.getElementById("block-metronome")?.getAttribute("aria-pressed")).toBe("true")
    expect(text("day-3-total")).toBe("1h 05")
  })

  it("duplicate on a full day is refused with an alert and sends nothing", () => {
    const full = Array.from({length: 30}, (_, i) => block(`f${i}`, 3, i))
    const {changes} = open(full, "f0")
    button("block-duplicate").click()

    expect(ids(3).length).toBe(30)
    expect(changes().length).toBe(0)
    expect(text("plan-alert")).toContain("30")
  })

  it("remove is immediate, clears the block, keeps the day and focuses its button", () => {
    const {changes} = open(three, "b")
    button("block-remove").click()

    expect(ids(3)).toEqual(["a", "c"])
    expect(document.getElementById("block-panel-empty")).not.toBeNull()
    expect(document.getElementById("day-3")?.dataset.selected).toBe("true")
    expect(document.activeElement?.id).toBe("day-3-select")
    expect(changes().at(-1)?.payload).toMatchObject({op: "remove", block_id: "b"})
    expect(text("day-3-total")).toBe("30 min")
  })

  it("an unavailable reply reloads the snapshot and shows the message", () => {
    const {changes, pushed} = open(three, "b")
    button("block-move-up").click()
    changes()[0].reply({status: "unavailable", message: "Não foi possível mover"})

    expect(text("plan-alert")).toBe("Não foi possível mover")
    const load = pushed.at(-1)
    expect(load?.event).toBe("load")
    load?.reply({status: "ok", plan: {id: "p1", name: "x", blocks: [block("b", 3, 0), block("a", 3, 1), block("c", 3, 2)]}})
    expect(ids(3)).toEqual(["b", "a", "c"])
    expect(button("block-b-select").getAttribute("aria-pressed")).toBe("true")
  })

  it("a full reply to a duplicate removes the copy; to a move reloads", () => {
    const {changes, pushed} = open(three, "a")
    button("block-duplicate").click()
    changes()[0].reply({status: "full", day: 3, message: "Este dia já tem 30 blocos."})
    expect(ids(3)).toEqual(["a", "b", "c"])
    expect(text("plan-alert")).toContain("30")

    button("block-a-select").click()
    button("block-move-next-day").click()
    changes()[1].reply({status: "full", day: 4, message: "Este dia já tem 30 blocos."})
    expect(pushed.at(-1)?.event).toBe("load")
  })

  it("a gone reply removes the item with a notice", () => {
    const {changes} = open(three, "b")
    button("block-move-down").click()
    changes()[0].reply({status: "gone", message: "Removido em outro lugar"})

    expect(ids(3)).toEqual(["a", "c"])
    expect(text("plan-alert")).toBe("Removido em outro lugar")
  })

  it("a gone reply to a duplicate removes both the source and the copy", () => {
    const {changes} = open(three, "a")
    button("block-duplicate").click()
    changes()[0].reply({status: "gone", message: "Removido"})
    expect(ids(3)).toEqual(["b", "c"])
  })

  it("unconfirmed moves, duplicates and removes show again after a reload", () => {
    const {board, pushed} = open(three, "b")
    button("block-move-up").click()
    button("block-c-select").click()
    button("block-remove").click()
    button("block-a-select").click()
    button("block-duplicate").click()

    board.load()
    pushed.at(-1)?.reply({status: "ok", plan: {id: "p1", name: "x", blocks: three}})
    // the copy's id comes from the same counter as the change ids
    expect(ids(3)).toHaveLength(3)
    expect(ids(3).slice(0, 2)).toEqual(["b", "a"])
  })
})

describe("load state", () => {
  function loading() {
    const root = page()
    const pushed: Pushed[] = []
    const io: BoardIO = {push: (event, payload, reply) => pushed.push({event, payload: payload as never, reply})}
    const board = new Board(root, io, {now: () => MONDAY, timeZone: "America/Sao_Paulo"})
    board.load()
    return {board, root, pushed}
  }

  it("shows the skeleton only after 300 ms and removes it when the plan arrives", () => {
    const {root, pushed} = loading()
    expect(root.getAttribute("aria-busy")).toBe("true")
    vi.advanceTimersByTime(299)
    expect(root.querySelector("[data-skeleton]")).toBeNull()
    vi.advanceTimersByTime(1)
    expect(root.querySelector("[data-skeleton]")).not.toBeNull()
    pushed[0].reply({status: "ok", plan: {id: "p1", name: "Meu plano", blocks: []}})
    expect(root.querySelector("[data-skeleton]")).toBeNull()
    expect(root.hasAttribute("aria-busy")).toBe(false)
    expect(root.querySelector("#plan-week")).not.toBeNull()
  })

  it("never attaches the skeleton when the plan arrives within 300 ms", () => {
    const {root, pushed} = loading()
    vi.advanceTimersByTime(200)
    pushed[0].reply({status: "ok", plan: {id: "p1", name: "Meu plano", blocks: []}})
    vi.advanceTimersByTime(1000)
    expect(root.querySelector("[data-skeleton]")).toBeNull()
  })

  it("shows the failure block on a retry reply and Try again loads again", () => {
    const {root, pushed} = loading()
    pushed[0].reply({status: "retry"} as never)
    expect(document.getElementById("plan-load-failed")).not.toBeNull()
    ;(document.getElementById("plan-load-retry") as HTMLButtonElement).click()
    expect(document.getElementById("plan-load-failed")).toBeNull()
    expect(pushed).toHaveLength(2)
    pushed[1].reply({status: "ok", plan: {id: "p1", name: "Meu plano", blocks: []}})
    expect(root.querySelector("#plan-week")).not.toBeNull()
    expect(document.getElementById("plan-load-failed")).toBeNull()
  })

  it("shows the failure block after 10 s without a reply and ignores the late reply of the old attempt", () => {
    const {pushed} = loading()
    vi.advanceTimersByTime(10_000)
    expect(document.getElementById("plan-load-failed")).not.toBeNull()
    ;(document.getElementById("plan-load-retry") as HTMLButtonElement).click()
    pushed[0].reply({status: "retry"} as never)
    expect(document.getElementById("plan-load-failed")).toBeNull()
  })
})

describe("today scroll (week-first layout)", () => {
  const scrollTo = vi.fn()
  const scrollIntoView = vi.fn()
  let reduced = false

  beforeEach(() => {
    scrollTo.mockClear()
    scrollIntoView.mockClear()
    reduced = false
    Element.prototype.scrollTo = scrollTo as never
    Element.prototype.scrollIntoView = scrollIntoView as never
    window.matchMedia = ((query: string) => ({matches: reduced && query.includes("reduce")})) as never
    vi.spyOn(Element.prototype, "getBoundingClientRect").mockImplementation(function (this: Element) {
      const left = this.id === "plan-week-card" ? 10 : this.classList.contains("plan-day") ? 310 : 0
      return {left, right: left, top: 0, bottom: 0, width: 0, height: 0, x: left, y: 0, toJSON: () => ({})}
    })
  })
  afterEach(() => vi.restoreAllMocks())

  it("scrolls the week card to today's column with scrollTo, smooth by default", () => {
    const {root} = harness()
    const card = root.querySelector("#plan-week-card")!
    expect(scrollTo).toHaveBeenCalledTimes(1)
    expect(scrollTo.mock.contexts[0]).toBe(card)
    expect(scrollTo).toHaveBeenCalledWith({left: 300, behavior: "smooth"})
    expect(scrollIntoView).not.toHaveBeenCalled()
  })

  it("is instant under prefers-reduced-motion", () => {
    reduced = true
    harness()
    expect(scrollTo).toHaveBeenCalledWith({left: 300, behavior: "instant"})
  })

  it("runs once per mount, not on later renders or reloads", () => {
    const {board, root} = harness()
    board.applyLoaded({id: "p1", name: "Meu plano", blocks: []})
    board.render()
    expect(root.querySelector("#plan-week-card")).not.toBeNull()
    expect(scrollTo).toHaveBeenCalledTimes(1)
  })
})
