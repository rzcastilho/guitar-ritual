import {t} from "../i18n/catalog"
import {ADD_EVENT, DAY_SELECTED_EVENT, type AddRequest} from "./board"
import {dayName, isDay, type DayNumber} from "./model"

/**
 * Sets "Add {exercise} to {day}" as the accessible name of every item of `root`, followed by
 * the item's visible text so the name always contains what is shown (WCAG 2.5.3).
 */
export function relabel(root: ParentNode, day: DayNumber): void {
  for (const button of root.querySelectorAll<HTMLButtonElement>("button[data-exercise-id]")) {
    const action = t("plan.block.add_to_day", {exercise: button.dataset.name ?? "", day: dayName(day)})
    const visible = (button.textContent ?? "").replace(/\s+/g, " ").trim()
    button.setAttribute("aria-label", visible ? `${action}. ${visible}` : action)
  }
}

/** The request an item stands for, read from its `data-*` defaults. */
export function requestOf(button: HTMLElement): AddRequest {
  return {
    exerciseId: button.dataset.exerciseId ?? "",
    name: button.dataset.name ?? "",
    category: button.dataset.category ?? "",
    origin: button.dataset.origin,
    duration: Number(button.dataset.duration),
    startBpm: Number(button.dataset.startBpm),
    targetBpm: Number(button.dataset.targetBpm),
  }
}

function selectedDay(): DayNumber | null {
  const day = Number(document.getElementById("plan-board")?.dataset.selectedDay)
  return isDay(day) ? day : null
}

type HookContext = {el: HTMLElement; cleanup?: () => void; updated(): void}

/**
 * LiveView hook of the library list: labels the items with the selected day and relays
 * a click, Enter or Space (native button activation) to the board as `plan:add`.
 */
export const PlanLibrary = {
  mounted(this: HookContext) {
    const onClick = (event: MouseEvent) => {
      const target = event.target instanceof Element ? event.target : null
      const button = target?.closest("button[data-exercise-id]")
      if (!(button instanceof HTMLElement)) return
      document
        .getElementById("plan-board")
        ?.dispatchEvent(new CustomEvent(ADD_EVENT, {detail: requestOf(button)}))
    }
    const onDay = (event: Event) => {
      const day = (event as CustomEvent<{day: DayNumber}>).detail?.day
      if (day) relabel(this.el, day)
    }
    this.el.addEventListener("click", onClick)
    document.addEventListener(DAY_SELECTED_EVENT, onDay)
    this.cleanup = () => {
      this.el.removeEventListener("click", onClick)
      document.removeEventListener(DAY_SELECTED_EVENT, onDay)
    }
    this.updated()
  },

  // Items are streamed in and out as the filters change.
  updated(this: HookContext) {
    const day = selectedDay()
    if (day) relabel(this.el, day)
  },

  destroyed(this: HookContext) {
    this.cleanup?.()
  },
}
