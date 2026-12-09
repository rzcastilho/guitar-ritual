import {afterEach, beforeEach, describe, expect, it, vi} from "vitest"
import {SAVED_VISIBLE_MS, SaveIndicator} from "../js/states/save_indicator"

describe("SaveIndicator", () => {
  let region: HTMLElement
  let onRetry: ReturnType<typeof vi.fn>
  let indicator: SaveIndicator

  const stateEl = () => region.querySelector<HTMLElement>("[data-state]")

  beforeEach(() => {
    vi.useFakeTimers()
    document.documentElement.lang = "en"
    document.body.innerHTML = '<div id="plan-save-indicator" class="save-indicator" role="status"></div>'
    region = document.getElementById("plan-save-indicator")!
    onRetry = vi.fn()
    indicator = new SaveIndicator({retryId: "plan-save-retry", onRetry, el: region})
  })

  afterEach(() => {
    indicator.destroy()
    vi.useRealTimers()
  })

  it("starts empty", () => {
    expect(indicator.state).toBe("idle")
    expect(region.children).toHaveLength(0)
  })

  it("shows Saving… with a spinner hidden from assistive technology", () => {
    indicator.saving()
    expect(stateEl()?.dataset.state).toBe("saving")
    expect(region.textContent).toContain("Saving…")
    expect(region.querySelector(".save-spinner")?.getAttribute("aria-hidden")).toBe("true")
  })

  it("keeps Saved for exactly 3000 ms", () => {
    indicator.saved()
    vi.advanceTimersByTime(SAVED_VISIBLE_MS - 1)
    expect(stateEl()?.dataset.state).toBe("saved")
    expect(region.textContent).toContain("Saved")

    vi.advanceTimersByTime(1)
    expect(indicator.state).toBe("idle")
    expect(region.children).toHaveLength(0)
  })

  it("restarts the timer when saving() then saved()", () => {
    indicator.saved()
    vi.advanceTimersByTime(2000)
    indicator.saving()
    expect(stateEl()?.dataset.state).toBe("saving")
    vi.advanceTimersByTime(5000)
    expect(stateEl()?.dataset.state).toBe("saving")

    indicator.saved()
    vi.advanceTimersByTime(2999)
    expect(stateEl()?.dataset.state).toBe("saved")
    vi.advanceTimersByTime(1)
    expect(indicator.state).toBe("idle")
  })

  it("keeps Not saved until a save succeeds", () => {
    indicator.notSaved()
    vi.advanceTimersByTime(10_000)
    expect(stateEl()?.dataset.state).toBe("not-saved")
    expect(region.textContent).toContain("Not saved")
  })

  it("announces Not saved with role=alert", () => {
    indicator.notSaved()
    const alert = region.querySelector('[role="alert"]')
    expect(alert?.textContent).toContain("Not saved")
  })

  it("calls onRetry from the Try again button", () => {
    indicator.notSaved()
    const button = document.getElementById("plan-save-retry") as HTMLButtonElement
    expect(button.textContent).toBe("Try again")
    button.click()
    expect(onRetry).toHaveBeenCalledTimes(1)
  })

  it("clear() empties the region and cancels the timer", () => {
    indicator.saved()
    indicator.clear()
    expect(region.children).toHaveLength(0)
    vi.advanceTimersByTime(SAVED_VISIBLE_MS)
    expect(indicator.state).toBe("idle")
  })

  it("redraws the current state on attach", () => {
    indicator.notSaved()
    document.body.innerHTML = '<div id="plan-save-indicator"></div>'
    const fresh = document.getElementById("plan-save-indicator")!
    indicator.attach(fresh)
    expect(fresh.querySelector("[data-state='not-saved']")).not.toBeNull()
  })

  it("sticky saved has no timer and shows the link until cleared", () => {
    indicator.saved({sticky: true, link: {id: "view", href: "/exercises?q=a", label: "View exercises"}})
    vi.advanceTimersByTime(SAVED_VISIBLE_MS * 10)
    expect(stateEl()?.dataset.state).toBe("saved")
    expect(region.textContent).toContain("Saved.")
    expect(region.querySelector<HTMLAnchorElement>("#view")?.getAttribute("href")).toBe("/exercises?q=a")

    indicator.clear()
    expect(region.children).toHaveLength(0)
  })

  it("sticky saved ends on saving() and notSaved()", () => {
    indicator.saved({sticky: true})
    indicator.saving()
    expect(stateEl()?.dataset.state).toBe("saving")
    indicator.saved({sticky: true})
    indicator.notSaved()
    expect(stateEl()?.dataset.state).toBe("not-saved")
  })
})
