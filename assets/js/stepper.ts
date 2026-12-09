import {t} from "./i18n/catalog"

/**
 * The value after pressing − (`direction` -1) or + (1) on a stepper: the next multiple of `step`
 * counted from `min`, kept inside `[min, max]`. An empty or unreadable value starts at `min`.
 */
export function stepValue(current: string, direction: -1 | 1, min: number, max: number, step: number): number {
  const value = Number.parseFloat(current)
  if (!Number.isFinite(value)) return min
  const clamped = Math.min(Math.max(value, min), max)
  const steps = (clamped - min) / step
  const next = direction > 0 ? Math.floor(steps + 1e-9) + 1 : Math.ceil(steps - 1e-9) - 1
  return Math.min(Math.max(min + next * step, min), max)
}

export function stepperInput(button: HTMLElement): HTMLInputElement | null {
  const input = document.getElementById(button.getAttribute("aria-controls") ?? "")
  return input instanceof HTMLInputElement ? input : null
}

/** Disables − at the minimum and + at the maximum of every stepper in the form. */
export function syncSteppers(form: HTMLElement): void {
  for (const button of form.querySelectorAll<HTMLButtonElement>("[data-stepper-step]")) {
    const input = stepperInput(button)
    if (!input) continue
    const value = Number.parseFloat(input.value)
    const atLimit =
      Number.isFinite(value) &&
      (Number(button.dataset.stepperStep) < 0 ? value <= Number(input.min) : value >= Number(input.max))
    if (atLimit && document.activeElement === button) {
      const other = form.querySelector<HTMLElement>(`[data-stepper-step][aria-controls="${input.id}"]:not(#${button.id})`)
      other?.focus()
    }
    button.disabled = atLimit
  }
}

export type StepperSpec = {
  /** Wrapper id; the buttons are `{id}-decrease` and `{id}-increase`. */
  id: string
  inputId: string
  /** The input's `name`. */
  field: string
  label: string
  unit: string
  min: number
  max: number
  step: number
  value?: number
}

function node<K extends keyof HTMLElementTagNameMap>(
  tag: K,
  attrs: Record<string, string> = {},
  text?: string,
): HTMLElementTagNameMap[K] {
  const el = document.createElement(tag)
  for (const [name, value] of Object.entries(attrs)) el.setAttribute(name, value)
  if (text !== undefined) el.textContent = text
  return el
}

/** The client twin of the 014 `stepper/1` component: same markup, classes and button ids (R-09). */
export function renderStepper(spec: StepperSpec): HTMLElement {
  const {id, inputId, field, label, unit, min, max, step, value} = spec
  const wrapper = node("div", {id, class: "stepper well"})
  wrapper.append(node("label", {for: inputId}, label))

  const row = node("div", {class: "stepper-row"})
  const button = (direction: -1 | 1, key: "decrease" | "increase", icon: string) => {
    const el = node("button", {
      type: "button",
      id: `${id}-${key}`,
      class: "icon-button-circular",
      "data-stepper-step": String(direction),
      "aria-controls": inputId,
      "aria-label": t(`common.${key}`, {label}),
    })
    el.append(node("span", {class: `${icon} size-5`, "aria-hidden": "true"}))
    if (value !== undefined) el.disabled = direction < 0 ? value <= min : value >= max
    return el
  }

  const input = node("input", {
    type: "number",
    id: inputId,
    name: field,
    min: String(min),
    max: String(max),
    step: String(step),
    inputmode: "numeric",
    class: "stepper-input",
  })
  if (value !== undefined) input.value = String(value)
  const valueBox = node("span", {class: "stepper-value"})
  valueBox.append(input, node("span", {class: "stepper-unit"}, unit))

  row.append(button(-1, "decrease", "hero-minus"), valueBox, button(1, "increase", "hero-plus"))
  wrapper.append(row)
  return wrapper
}
