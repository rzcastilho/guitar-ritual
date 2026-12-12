import {onLanguageChanged, t} from "../i18n/catalog"
import {ADD_EVENT, DAY_SELECTED_EVENT, type AddRequest} from "./board"
import {dayName, isDay, type DayNumber} from "./model"

const DAY_SLOT = "\u0001"

/**
 * Sets "Add {exercise} to {day}" as the accessible name of every item of `root`, followed by the
 * item's visible text (name and meta) so the name always contains what is shown (WCAG 2.5.3).
 * Nothing is added to the visible text.
 */
export function relabel(root: ParentNode, day: DayNumber): void {
  for (const button of root.querySelectorAll<HTMLButtonElement>("button[data-exercise-id]")) {
    const action = t("plan.block.add_to_day", {exercise: button.dataset.name ?? "", day: dayName(day)})
    const visible = (button.textContent ?? "").replace(/\s+/g, " ").trim()
    button.setAttribute("aria-label", visible ? `${action}. ${visible}` : action)
  }
}

/** Fills `#library-add-to` with "Tap to add to **{day}**", the day name as a `<strong>` text node. */
export function renderAddTo(day: DayNumber): void {
  const target = document.getElementById("library-add-to")
  if (!target) return
  const [before, after = ""] = t("plan.library.add_to", {day: DAY_SLOT}).split(DAY_SLOT)
  const strong = document.createElement("strong")
  strong.textContent = dayName(day)
  target.replaceChildren(before, strong, after)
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
  const day = Number(document.querySelector<HTMLElement>(".plan-board")?.dataset.selectedDay)
  return isDay(day) ? day : null
}

type HookContext = {el: HTMLElement; cleanup?: () => void; sync(day: DayNumber): void; updated(): void}

/**
 * LiveView hook of the library list: labels the items with the selected day and relays
 * a click, Enter or Space (native button activation) to the board as `plan:add`.
 */
export const PlanLibrary = {
  sync(this: HookContext, day: DayNumber) {
    relabel(this.el, day)
    renderAddTo(day)
  },

  mounted(this: HookContext) {
    const onClick = (event: MouseEvent) => {
      const target = event.target instanceof Element ? event.target : null
      const button = target?.closest("button[data-exercise-id]")
      if (!(button instanceof HTMLElement)) return
      document
        .querySelector<HTMLElement>(".plan-board")
        ?.dispatchEvent(new CustomEvent(ADD_EVENT, {detail: requestOf(button)}))
    }
    const onDay = (event: Event) => {
      const day = (event as CustomEvent<{day: DayNumber}>).detail?.day
      if (day) this.sync(day)
    }
    this.el.addEventListener("click", onClick)
    document.addEventListener(DAY_SELECTED_EVENT, onDay)
    const offLanguage = onLanguageChanged(() => this.updated())
    this.cleanup = () => {
      offLanguage()
      this.el.removeEventListener("click", onClick)
      document.removeEventListener(DAY_SELECTED_EVENT, onDay)
    }
    this.updated()
  },

  // Items are streamed in and out as the filters change.
  updated(this: HookContext) {
    const day = selectedDay()
    if (day) this.sync(day)
  },

  destroyed(this: HookContext) {
    this.cleanup?.()
  },
}
