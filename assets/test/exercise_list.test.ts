import {afterEach, beforeEach, describe, expect, it, vi} from "vitest"
import {ExerciseList} from "../js/exercise_list"

type Hook = Parameters<typeof ExerciseList.mounted>[0]

function mount() {
  document.body.innerHTML = `
    <form id="exercise-filter-form"><input id="exercise-search" name="q" /></form>
    <div id="exercise-category-chips"><button type="button" id="category-chip-all" aria-pressed="true">Todas</button><button type="button" id="category-chip-theory" aria-pressed="false">Teoria</button></div>
    <p id="exercises-announcer" role="status"></p>
    <div id="exercises-region"><ul id="exercises"><li>Escalas</li></ul></div>`
  const el = document.getElementById("exercises-region")!
  const pushed: {event: string; payload: object}[] = []
  const handlers = new Map<string, (payload: {status: string}) => void>()
  const hook = {
    el,
    pushEvent: (event: string, payload: object) => void pushed.push({event, payload}),
    handleEvent: (event: string, cb: (payload: {status: string}) => void) => void handlers.set(event, cb),
  } as unknown as Hook
  ExerciseList.mounted.call(hook)
  const loaded = (status = "ok") => handlers.get("exercises:loaded")!({status})
  const type = () => document.getElementById("exercise-search")!.dispatchEvent(new Event("input", {bubbles: true}))
  return {hook, el, pushed, loaded, type}
}

beforeEach(() => vi.useFakeTimers())
afterEach(() => {
  vi.useRealTimers()
  document.body.innerHTML = ""
})

describe("ExerciseList hook", () => {
  it("shows nothing on mount and no skeleton for a fast filter", () => {
    const {el, loaded, type} = mount()
    expect(el.hasAttribute("aria-busy")).toBe(false)
    type()
    vi.advanceTimersByTime(200)
    expect(el.getAttribute("aria-busy")).toBe("true")
    vi.advanceTimersByTime(100)
    loaded()
    vi.advanceTimersByTime(1000)
    expect(el.querySelector("[data-skeleton]")).toBeNull()
    expect(el.hasAttribute("aria-busy")).toBe(false)
  })

  it("shows the skeleton at 300 ms and removes it on exercises:loaded", () => {
    const {el, loaded, type} = mount()
    type()
    vi.advanceTimersByTime(499)
    expect(el.querySelector("[data-skeleton]")).toBeNull()
    vi.advanceTimersByTime(1)
    expect(el.querySelector("[data-skeleton]")).not.toBeNull()
    expect((el.querySelector("#exercises") as HTMLElement).hidden).toBe(true)
    loaded()
    expect(el.querySelector("[data-skeleton]")).toBeNull()
    expect((el.querySelector("#exercises") as HTMLElement).hidden).toBe(false)
  })

  it("starts at once when a category chip is pressed", () => {
    const {el} = mount()
    document.getElementById("category-chip-theory")!.click()
    expect(el.getAttribute("aria-busy")).toBe("true")
    vi.advanceTimersByTime(300)
    expect(el.querySelector("[data-skeleton]")).not.toBeNull()
  })

  it("starts at once when the All chip is pressed", () => {
    const {el} = mount()
    document.getElementById("category-chip-all")!.click()
    expect(el.getAttribute("aria-busy")).toBe("true")
  })

  it("ignores clicks that are not on a chip", () => {
    const {el} = mount()
    document.getElementById("exercises")!.click()
    expect(el.hasAttribute("aria-busy")).toBe(false)
  })

  it("ignores the search field's blur-time change event", () => {
    const {el} = mount()
    document.getElementById("exercise-search")!.dispatchEvent(new Event("change", {bubbles: true}))
    expect(el.hasAttribute("aria-busy")).toBe(false)
  })

  it("starts on a reconnect", () => {
    const {hook, el} = mount()
    ExerciseList.reconnected.call(hook)
    expect(el.getAttribute("aria-busy")).toBe("true")
  })

  it("shows the failure after 10 s and Try again asks the server again", () => {
    const {el, pushed, type} = mount()
    type()
    vi.advanceTimersByTime(10_200)
    expect(el.querySelector("#exercises-load-failed")).not.toBeNull()
    ;(el.querySelector("#exercises-load-retry") as HTMLButtonElement).click()
    expect(pushed).toEqual([{event: "retry_load", payload: {}}])
    expect(el.querySelector("#exercises-load-failed")).toBeNull()
  })

  describe("two-press delete", () => {
    function mountRows() {
      const ctx = mount()
      const row = (id: string) => `<li id="exercises-${id}"><h2>${id}</h2>
        <div class="exercise-row-col-actions"><a id="edit-${id}" href="#">Editar</a>
        <button type="button" id="delete-${id}" data-two-press-delete data-exercise-id="${id}" data-state="idle"
          data-idle-label="Excluir" data-confirm-label="Confirmar" aria-label="Excluir"></button>
        <span id="delete-impact-${id}"></span><p id="delete-error-${id}" role="alert"></p></div></li>`
      document.getElementById("exercises")!.innerHTML = row("a") + row("b")
      document.body.insertAdjacentHTML("afterbegin", `<h1 id="exercises-heading" tabindex="-1">Exercícios</h1>`)
      ctx.el.dataset.failedMessage = "Falhou"
      const replies: Record<string, (payload: Record<string, unknown>) => void> = {}
      ctx.hook.pushEvent = ((event: string, _payload: object, reply?: (p: Record<string, unknown>) => void) => {
        if (reply) replies[event] = reply
      }) as typeof ctx.hook.pushEvent
      ExerciseList.mounted.call(ctx.hook)
      return {...ctx, replies}
    }

    it("announces, deletes and moves focus to the next row's action", () => {
      const {replies} = mountRows()
      const button = document.getElementById("delete-a") as HTMLButtonElement
      button.click()
      replies.delete_impact!({impact: null})
      button.click()
      replies.delete_exercise!({status: "deleted", message: "Exercício excluído."})
      expect(document.getElementById("exercises-announcer")!.textContent).toBe("Exercício excluído.")
      expect(document.activeElement?.id).toBe("edit-b")
    })

    it("focuses the previous row when the last row is deleted, then the heading when none is left", () => {
      const {replies} = mountRows()
      const b = document.getElementById("delete-b") as HTMLButtonElement
      b.click()
      replies.delete_impact!({impact: null})
      b.click()
      replies.delete_exercise!({status: "deleted"})
      expect(document.activeElement?.id).toBe("edit-a")

    })

    it("focuses the heading when no row is left", () => {
      const {replies} = mountRows()
      document.getElementById("exercises-b")!.remove()
      const a = document.getElementById("delete-a") as HTMLButtonElement
      a.click()
      replies.delete_impact!({impact: null})
      a.click()
      document.getElementById("exercises-a")!.remove()
      replies.delete_exercise!({status: "deleted"})
      expect(document.activeElement?.id).toBe("exercises-heading")
    })

    it("shows the in-row failure alert from the region's failed message", () => {
      const {replies} = mountRows()
      const button = document.getElementById("delete-a") as HTMLButtonElement
      button.click()
      replies.delete_impact!({impact: null})
      button.click()
      replies.delete_exercise!({status: "failed", message: "Falhou"})
      expect(document.getElementById("delete-error-a")!.textContent).toBe("Falhou")
    })
  })
})
