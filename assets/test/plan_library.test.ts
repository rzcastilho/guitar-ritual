import {beforeEach, describe, expect, it} from "vitest"
import {ADD_EVENT, DAY_SELECTED_EVENT} from "../js/plan/board"
import {PlanLibrary, relabel, renderAddTo, requestOf} from "../js/plan/library"

function page() {
  document.body.innerHTML = `
    <div id="plan-board-p1" class="plan-board" data-plan-id="p1" data-selected-day="5"></div>
    <p id="library-add-to"></p>
    <ul id="library-items">
      <li><button type="button" id="library-exercise-a" data-exercise-id="a" data-name="Escalas"
        data-category="technique" data-origin="own" data-duration="20" data-start-bpm="70" data-target-bpm="110">
        <span>Escalas</span><span>Técnica · 20 min</span></button></li>
    </ul>`
}

function mount() {
  const el = document.getElementById("library-items") as HTMLElement
  const hook = {el, sync: PlanLibrary.sync, updated: PlanLibrary.updated} as never
  PlanLibrary.mounted.call(hook)
  return hook
}

beforeEach(page)

describe("#library-add-to", () => {
  it("puts the day name in a <strong> without concatenating strings", () => {
    renderAddTo(5)
    const target = document.getElementById("library-add-to") as HTMLElement
    expect(target.querySelector("strong")?.textContent).toBe("Sexta")
    expect(target.textContent).toBe("Toque para adicionar em Sexta")
  })

  it("is filled on mount and re-rendered on plan:day-selected", () => {
    mount()
    expect(document.querySelector("#library-add-to strong")?.textContent).toBe("Sexta")

    document.dispatchEvent(new CustomEvent(DAY_SELECTED_EVENT, {detail: {day: 2}}))
    expect(document.querySelector("#library-add-to strong")?.textContent).toBe("Terça")
  })
})

describe("items", () => {
  it("are named 'Adicionar {exercício} a {dia}' through aria-label, leaving the visible text alone", () => {
    relabel(document, 3)
    const button = document.getElementById("library-exercise-a") as HTMLElement
    expect(button.getAttribute("aria-label")).toMatch(/^Adicionar Escalas a Quarta\. Escalas/)
    expect(button.textContent).not.toContain("Adicionar")
  })

  it("click dispatches plan:add with the item's defaults", () => {
    mount()
    const seen: unknown[] = []
    document.getElementById("plan-board-p1")?.addEventListener(ADD_EVENT, e => seen.push((e as CustomEvent).detail))
    document.getElementById("library-exercise-a")?.click()
    expect(seen).toEqual([requestOf(document.getElementById("library-exercise-a") as HTMLElement)])
    expect(seen[0]).toMatchObject({exerciseId: "a", duration: 20, startBpm: 70, targetBpm: 110})
  })
})
