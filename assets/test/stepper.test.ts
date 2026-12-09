import {afterEach, describe, expect, it} from "vitest"
import {renderStepper, stepValue, syncSteppers} from "../js/stepper"

afterEach(() => {
  document.body.innerHTML = ""
})

describe("stepValue", () => {
  it("moves one step from a value on the step", () => {
    expect(stepValue("15", 1, 5, 120, 5)).toBe(20)
    expect(stepValue("15", -1, 5, 120, 5)).toBe(10)
    expect(stepValue("100", 1, 40, 240, 1)).toBe(101)
  })

  it("snaps an off-step value to the next step in the pressed direction", () => {
    expect(stepValue("17", 1, 5, 120, 5)).toBe(20)
    expect(stepValue("17", -1, 5, 120, 5)).toBe(15)
  })

  it("clamps out-of-range values", () => {
    expect(stepValue("500", -1, 5, 120, 5)).toBe(115)
    expect(stepValue("500", 1, 5, 120, 5)).toBe(120)
    expect(stepValue("-3", 1, 5, 120, 5)).toBe(10)
    expect(stepValue("120", 1, 5, 120, 5)).toBe(120)
    expect(stepValue("5", -1, 5, 120, 5)).toBe(5)
  })

  it("starts at the minimum when the value is empty", () => {
    expect(stepValue("", 1, 40, 240, 1)).toBe(40)
    expect(stepValue("", -1, 40, 240, 1)).toBe(40)
  })
})

describe("renderStepper", () => {
  const spec = {id: "block-duration", inputId: "block-duration-input", field: "duration_minutes", label: "Duração", unit: "min", min: 5, max: 120, step: 5}

  it("emits the 014 stepper markup", () => {
    const el = renderStepper({...spec, value: 30})
    document.body.append(el)
    expect(el.id).toBe("block-duration")
    expect(el.className).toBe("stepper well")
    expect(el.querySelector("label")?.getAttribute("for")).toBe("block-duration-input")
    const input = el.querySelector<HTMLInputElement>("input.stepper-input")
    expect(input?.type).toBe("number")
    expect(input?.name).toBe("duration_minutes")
    expect([input?.min, input?.max, input?.step, input?.value]).toEqual(["5", "120", "5", "30"])
    expect(el.querySelector(".stepper-unit")?.textContent).toBe("min")
    const dec = el.querySelector<HTMLButtonElement>("#block-duration-decrease")
    const inc = el.querySelector<HTMLButtonElement>("#block-duration-increase")
    expect(dec?.dataset.stepperStep).toBe("-1")
    expect(inc?.dataset.stepperStep).toBe("1")
    expect(dec?.getAttribute("aria-controls")).toBe("block-duration-input")
    expect(dec?.getAttribute("aria-label")).toBe("Diminuir Duração")
    expect(inc?.getAttribute("aria-label")).toBe("Aumentar Duração")
    expect(dec?.disabled).toBe(false)
    expect(inc?.disabled).toBe(false)
  })

  it("disables − at the minimum and + at the maximum", () => {
    const low = renderStepper({...spec, value: 5})
    expect(low.querySelector<HTMLButtonElement>("#block-duration-decrease")?.disabled).toBe(true)
    expect(low.querySelector<HTMLButtonElement>("#block-duration-increase")?.disabled).toBe(false)
    const high = renderStepper({...spec, value: 120})
    expect(high.querySelector<HTMLButtonElement>("#block-duration-decrease")?.disabled).toBe(false)
    expect(high.querySelector<HTMLButtonElement>("#block-duration-increase")?.disabled).toBe(true)
  })

  it("syncSteppers follows the input value", () => {
    const el = renderStepper({...spec, value: 30})
    document.body.append(el)
    const input = el.querySelector("input") as HTMLInputElement
    input.value = "120"
    syncSteppers(el)
    expect((el.querySelector("#block-duration-increase") as HTMLButtonElement).disabled).toBe(true)
  })
})
