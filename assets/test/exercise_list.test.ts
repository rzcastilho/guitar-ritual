import {afterEach, beforeEach, describe, expect, it, vi} from "vitest"
import {ExerciseList} from "../js/exercise_list"

type Hook = Parameters<typeof ExerciseList.mounted>[0]

function mount() {
  document.body.innerHTML = `
    <form id="exercise-filter-form"><input id="exercise-search" name="q" /><select id="exercise-category-filter" name="category"></select></form>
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

  it("starts at once when the category changes", () => {
    const {el} = mount()
    document.getElementById("exercise-category-filter")!.dispatchEvent(new Event("change", {bubbles: true}))
    expect(el.getAttribute("aria-busy")).toBe("true")
    vi.advanceTimersByTime(300)
    expect(el.querySelector("[data-skeleton]")).not.toBeNull()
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
})
