import {afterEach, beforeEach, describe, expect, it, vi} from "vitest"
import {LOAD_TIMEOUT_MS, LoadState, SKELETON_DELAY_MS} from "../js/states/load_state"
import {listSkeleton, loadFailed} from "../js/states/skeleton"

describe("LoadState", () => {
  let region: HTMLElement
  let load: LoadState
  let onTimeout: ReturnType<typeof vi.fn>

  const skeleton = () => region.querySelector("[data-skeleton]")
  const failure = () => region.querySelector("#plan-load-failed")

  beforeEach(() => {
    vi.useFakeTimers()
    document.documentElement.lang = "en"
    document.body.innerHTML = '<div id="plan-board"><ul id="content"><li>row</li></ul></div>'
    region = document.getElementById("plan-board")!
    onTimeout = vi.fn()
    load = new LoadState({
      region,
      label: "Loading your plan",
      skeleton: () => listSkeleton(7),
      failure: () => loadFailed("plan", "plan", () => {}),
      onTimeout,
    })
  })

  afterEach(() => {
    load.destroy()
    vi.useRealTimers()
  })

  it("shows nothing before the delay and the skeleton at 300 ms", () => {
    load.start()
    vi.advanceTimersByTime(SKELETON_DELAY_MS - 1)
    expect(skeleton()).toBeNull()
    vi.advanceTimersByTime(1)
    expect(skeleton()).not.toBeNull()
    expect(region.querySelectorAll(".skeleton-row")).toHaveLength(7)
  })

  it("marks the region busy and named while loading", () => {
    load.start()
    expect(region.getAttribute("aria-busy")).toBe("true")
    expect(region.getAttribute("aria-label")).toBe("Loading your plan")
    load.succeed()
    expect(region.hasAttribute("aria-busy")).toBe(false)
    expect(region.hasAttribute("aria-label")).toBe(false)
  })

  it("hides the skeleton shapes from assistive technology", () => {
    load.start()
    vi.advanceTimersByTime(SKELETON_DELAY_MS)
    expect(skeleton()?.getAttribute("aria-hidden")).toBe("true")
  })

  it("never attaches the skeleton when the load succeeds in 200 ms", () => {
    load.start()
    vi.advanceTimersByTime(200)
    load.succeed()
    vi.advanceTimersByTime(SKELETON_DELAY_MS)
    expect(skeleton()).toBeNull()
    expect(document.getElementById("content")!.hidden).toBe(false)
  })

  it("removes the skeleton and restores the content on success", () => {
    load.start()
    vi.advanceTimersByTime(SKELETON_DELAY_MS)
    expect(document.getElementById("content")!.hidden).toBe(true)
    load.succeed()
    expect(skeleton()).toBeNull()
    expect(document.getElementById("content")!.hidden).toBe(false)
  })

  it("shows the failure block after 10 s and calls onTimeout", () => {
    load.start()
    vi.advanceTimersByTime(LOAD_TIMEOUT_MS - 1)
    expect(failure()).toBeNull()
    vi.advanceTimersByTime(1)
    expect(failure()).not.toBeNull()
    expect(skeleton()).toBeNull()
    expect(onTimeout).toHaveBeenCalledTimes(1)
    expect(region.hasAttribute("aria-busy")).toBe(false)
  })

  it("shows the failure block on fail()", () => {
    load.start()
    load.fail()
    expect(failure()).not.toBeNull()
    expect(document.getElementById("plan-load-retry")).not.toBeNull()
  })

  it("ignores a late reply of an older attempt", () => {
    const first = load.start()
    const second = load.start()
    load.succeed(first)
    expect(region.getAttribute("aria-busy")).toBe("true")
    load.fail(first)
    expect(failure()).toBeNull()
    load.succeed(second)
    expect(region.hasAttribute("aria-busy")).toBe(false)
  })

  it("start() after a failure removes the failure block", () => {
    load.start()
    load.fail()
    load.start()
    expect(failure()).toBeNull()
    expect(region.getAttribute("aria-busy")).toBe("true")
  })
})
