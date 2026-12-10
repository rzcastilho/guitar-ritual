import {afterEach, beforeEach, describe, expect, it, vi} from "vitest"
import {bindTwoPressDelete, DELETE_REPLY_TIMEOUT_MS} from "../js/two_press_delete"

type Reply = (payload: Record<string, unknown>) => void
type Pushed = {event: string; payload: Record<string, unknown>; reply: Reply}

function row(id: string, name: string) {
  return `<li id="exercises-${id}">
    <button type="button" id="delete-${id}" data-two-press-delete data-exercise-id="${id}" data-state="idle"
      aria-label="Excluir ${name}" data-idle-label="Excluir ${name}" data-confirm-label="Confirmar exclusão de ${name}">
      <span class="delete-idle">Excluir</span><span class="delete-armed">Confirmar exclusão</span></button>
    <span id="delete-impact-${id}" class="delete-impact"></span>
    <p id="delete-error-${id}" role="alert" class="field-error"></p></li>`
}

function mount() {
  document.body.innerHTML = `<ul id="root">${row("a", "Escalas")}${row("b", "Acordes")}</ul>`
  const root = document.getElementById("root")!
  const pushed: Pushed[] = []
  const announced: string[] = []
  const deleted: string[] = []
  const unbind = bindTwoPressDelete(root, {
    pushEvent: (event, payload, reply) => void pushed.push({event, payload, reply}),
    announce: (text) => void announced.push(text),
    failedMessage: "Falhou",
    onDeleted: (button) => void deleted.push(button.dataset.exerciseId!),
    isOffline: () => false,
  })
  const a = document.getElementById("delete-a") as HTMLButtonElement
  const b = document.getElementById("delete-b") as HTMLButtonElement
  return {a, b, pushed, announced, deleted, unbind}
}

beforeEach(() => vi.useFakeTimers())
afterEach(() => {
  vi.useRealTimers()
  document.body.innerHTML = ""
})

describe("bindTwoPressDelete", () => {
  it("arms on the first press, asks for the impact and deletes nothing", () => {
    const {a, pushed, announced} = mount()
    a.click()
    expect(a.dataset.state).toBe("armed")
    expect(a.getAttribute("aria-label")).toBe("Confirmar exclusão de Escalas")
    expect(announced).toEqual(["Confirmar exclusão de Escalas"])
    expect(pushed.map((p) => p.event)).toEqual(["delete_impact"])
    expect(pushed[0]!.payload).toEqual({id: "a"})
  })

  it("ignores the second press until the impact reply arrived", () => {
    const {a, pushed} = mount()
    a.click()
    a.click()
    expect(pushed.map((p) => p.event)).toEqual(["delete_impact"])
    expect(a.dataset.ready).toBeUndefined()
    pushed[0]!.reply({impact: null})
    expect(a.dataset.ready).toBe("true")
    a.click()
    expect(pushed.map((p) => p.event)).toEqual(["delete_impact", "delete_exercise"])
    expect(a.dataset.state).toBe("deleting")
    expect(a.dataset.ready).toBeUndefined()
    expect(a.getAttribute("aria-disabled")).toBe("true")
  })

  it("drops the ready mark when reverting", () => {
    const {a, pushed} = mount()
    a.click()
    pushed[0]!.reply({impact: null})
    a.dispatchEvent(new KeyboardEvent("keydown", {key: "Escape", bubbles: true}))
    expect(a.dataset.state).toBe("idle")
    expect(a.dataset.ready).toBeUndefined()
  })

  it("shows the impact text and links it with aria-describedby", () => {
    const {a, pushed} = mount()
    a.click()
    pushed[0]!.reply({impact: "usado em 2 blocos"})
    expect(document.getElementById("delete-impact-a")!.textContent).toBe("usado em 2 blocos")
    expect(a.getAttribute("aria-describedby")).toBe("delete-impact-a")
  })

  it("never queues a press while deleting", () => {
    const {a, pushed} = mount()
    a.click()
    pushed[0]!.reply({impact: null})
    a.click()
    a.click()
    expect(pushed.filter((p) => p.event === "delete_exercise")).toHaveLength(1)
  })

  it("reverts on Escape", () => {
    const {a} = mount()
    a.click()
    a.dispatchEvent(new KeyboardEvent("keydown", {key: "Escape", bubbles: true}))
    expect(a.dataset.state).toBe("idle")
    expect(a.getAttribute("aria-label")).toBe("Excluir Escalas")
    expect(a.hasAttribute("aria-describedby")).toBe(false)
  })

  it("reverts when focus leaves the button", () => {
    const {a} = mount()
    a.click()
    a.dispatchEvent(new FocusEvent("focusout", {bubbles: true}))
    expect(a.dataset.state).toBe("idle")
  })

  it("reverts on a pointerdown outside the button but not on it", () => {
    const {a} = mount()
    a.click()
    a.dispatchEvent(new Event("pointerdown", {bubbles: true}))
    expect(a.dataset.state).toBe("armed")
    document.body.dispatchEvent(new Event("pointerdown", {bubbles: true}))
    expect(a.dataset.state).toBe("idle")
  })

  it("keeps a single armed button: arming another reverts the first", () => {
    const {a, b} = mount()
    a.click()
    b.click()
    expect(a.dataset.state).toBe("idle")
    expect(b.dataset.state).toBe("armed")
  })

  it("ignores a late impact reply after reverting", () => {
    const {a, pushed} = mount()
    a.click()
    a.dispatchEvent(new KeyboardEvent("keydown", {key: "Escape", bubbles: true}))
    pushed[0]!.reply({impact: "usado em 2 blocos"})
    expect(document.getElementById("delete-impact-a")!.textContent).toBe("")
  })

  it("reports the deletion, announces it and hands the button to onDeleted", () => {
    const {a, pushed, announced, deleted} = mount()
    a.click()
    pushed[0]!.reply({impact: null})
    a.click()
    pushed[1]!.reply({status: "deleted", message: "Exercício excluído."})
    expect(announced.at(-1)).toBe("Exercício excluído.")
    expect(deleted).toEqual(["a"])
  })

  it("returns to idle with the in-row alert when the server replies failed", () => {
    const {a, pushed} = mount()
    a.click()
    pushed[0]!.reply({impact: null})
    a.click()
    pushed[1]!.reply({status: "failed", message: "Não excluído"})
    expect(a.dataset.state).toBe("idle")
    expect(a.hasAttribute("aria-disabled")).toBe(false)
    expect(document.getElementById("delete-error-a")!.textContent).toBe("Não excluído")
  })

  it("returns to idle when the server refuses", () => {
    const {a, pushed, deleted} = mount()
    a.click()
    pushed[0]!.reply({impact: null})
    a.click()
    pushed[1]!.reply({status: "refused"})
    expect(a.dataset.state).toBe("idle")
    expect(deleted).toEqual([])
  })

  it("fails after 10 s without a reply to the delete", () => {
    const {a, pushed} = mount()
    a.click()
    pushed[0]!.reply({impact: null})
    a.click()
    vi.advanceTimersByTime(DELETE_REPLY_TIMEOUT_MS)
    expect(a.dataset.state).toBe("idle")
    expect(document.getElementById("delete-error-a")!.textContent).toBe("Falhou")
  })

  it("fails right away when the browser is offline", () => {
    document.body.innerHTML = `<ul id="root">${row("a", "Escalas")}</ul>`
    const pushed: string[] = []
    bindTwoPressDelete(document.getElementById("root")!, {
      pushEvent: (event) => void pushed.push(event),
      announce: () => {},
      failedMessage: "Falhou",
      onDeleted: () => {},
      isOffline: () => true,
    })
    const a = document.getElementById("delete-a") as HTMLButtonElement
    a.click()
    a.click()
    expect(pushed).toEqual([])
    expect(a.dataset.state).toBe("idle")
    expect(document.getElementById("delete-error-a")!.textContent).toBe("Falhou")
  })

  it("clears an earlier in-row alert when arming again", () => {
    const {a, pushed} = mount()
    a.click()
    pushed[0]!.reply({impact: null})
    a.click()
    pushed[1]!.reply({status: "failed", message: "Não excluído"})
    a.click()
    expect(document.getElementById("delete-error-a")!.textContent).toBe("")
  })

  it("stops reacting after unbind", () => {
    const {a, unbind, pushed} = mount()
    unbind()
    a.click()
    expect(pushed).toEqual([])
  })
})

describe("bindTwoPressDelete with data-delete-event (plans list)", () => {
  function mountPlans() {
    document.body.innerHTML = `<ul id="root"><li id="plans-7">
      <button type="button" id="plans-delete-7" data-two-press-delete data-delete-event="delete_plan"
        data-plan-id="7" data-request-id="req-1" data-state="idle" data-hint-id="plans-delete-hint-7"
        data-hint="Pressione de novo para excluir &quot;Base&quot;. Esc cancela."
        aria-label="Excluir: Base" data-idle-label="Excluir: Base" data-confirm-label="Confirmar exclusão: Base">
        <span class="delete-idle">Excluir</span><span class="delete-armed">Confirmar exclusão</span></button>
      <p id="plans-delete-hint-7" aria-live="polite"></p>
      <p id="delete-error-7" role="alert"></p></li></ul>`
    const pushed: Pushed[] = []
    const announced: string[] = []
    const deleted: string[] = []
    const unbind = bindTwoPressDelete(document.getElementById("root")!, {
      pushEvent: (event, payload, reply) => void pushed.push({event, payload, reply}),
      announce: (text) => void announced.push(text),
      failedMessage: "Falhou",
      onDeleted: (button) => void deleted.push(button.dataset.planId!),
      isOffline: () => false,
    })
    return {button: document.getElementById("plans-delete-7") as HTMLButtonElement, pushed, announced, deleted, unbind}
  }

  it("arms without asking for an impact and shows the hint", () => {
    const {button, pushed, announced} = mountPlans()
    button.click()
    expect(button.dataset.state).toBe("armed")
    expect(button.dataset.ready).toBe("true")
    expect(button.getAttribute("aria-label")).toBe("Confirmar exclusão: Base")
    expect(announced).toEqual(["Confirmar exclusão: Base"])
    expect(pushed).toEqual([])
    expect(document.getElementById("plans-delete-hint-7")!.textContent).toContain("Esc cancela")
    expect(button.getAttribute("aria-describedby")).toBe("plans-delete-hint-7")
  })

  it("pushes delete_plan with plan_id and request_id on the second press", () => {
    const {button, pushed, deleted} = mountPlans()
    button.click()
    button.click()
    expect(pushed.map((p) => p.event)).toEqual(["delete_plan"])
    expect(pushed[0]!.payload).toEqual({plan_id: "7", request_id: "req-1"})
    expect(button.dataset.state).toBe("deleting")
    pushed[0]!.reply({status: "deleted", message: "Plano excluído"})
    expect(deleted).toEqual(["7"])
  })

  it("resets on Escape and on focusout, clearing the hint", () => {
    const {button, pushed} = mountPlans()
    button.click()
    button.dispatchEvent(new KeyboardEvent("keydown", {key: "Escape", bubbles: true}))
    expect(button.dataset.state).toBe("idle")
    expect(document.getElementById("plans-delete-hint-7")!.textContent).toBe("")
    expect(button.getAttribute("aria-label")).toBe("Excluir: Base")
    button.click()
    button.dispatchEvent(new FocusEvent("focusout", {bubbles: true}))
    expect(button.dataset.state).toBe("idle")
    expect(pushed).toEqual([])
  })
})
