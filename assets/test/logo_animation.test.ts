import {afterEach, beforeEach, describe, expect, it, vi} from "vitest"
import {
  createDrawing,
  duration,
  mountLogoAnimation,
  renderAt,
  startTime,
  T_END,
  T_PLAY,
} from "../js/logo_animation"

const opacity = (el: Element) => Number(el.getAttribute("opacity"))

describe("logo animation timeline", () => {
  it("starts blank, draws the hood, and ends on the lockup", () => {
    const d = createDrawing(document)
    renderAt(d, 0)
    expect(opacity(d.dot)).toBe(0)
    expect(opacity(d.word)).toBe(0)
    expect(d.headLines[0]!.style.strokeDashoffset).toBe("1")

    renderAt(d, 2000)
    expect(opacity(d.dot)).toBe(1)
    expect(d.headLines[0]!.style.strokeDashoffset).toBe("0")
    expect(opacity(d.body)).toBe(1)

    renderAt(d, T_END)
    expect(opacity(d.word)).toBe(1)
    expect(opacity(d.body)).toBe(0)
    expect(d.word.getAttribute("transform")).toBe("translate(0.00 0)")
  })

  it("the short cut begins at T_PLAY with the figure drawn and lasts about 2.5 s", () => {
    expect(startTime("full")).toBe(0)
    expect(startTime("short")).toBe(T_PLAY)
    expect(duration("short")).toBeGreaterThanOrEqual(2500)
    expect(duration("short")).toBeLessThanOrEqual(2800)
    expect(duration("full")).toBe(T_END)

    const d = createDrawing(document)
    renderAt(d, T_PLAY)
    for (const line of [...d.headLines, ...d.bodyLines]) expect(line.style.strokeDashoffset).toBe("0")
    expect(opacity(d.word)).toBe(0)
  })

  it("hides the drawing from assistive technology and uses tokens, not raw colors", () => {
    const d = createDrawing(document)
    expect(d.svg.getAttribute("aria-hidden")).toBe("true")
    expect(d.svg.innerHTML).not.toMatch(/#[0-9a-f]{3,8}\b/i)
  })
})

describe("mountLogoAnimation", () => {
  let frames: FrameRequestCallback[]
  let reduced: boolean

  const flush = (now: number) => {
    const pending = frames
    frames = []
    pending.forEach(cb => cb(now))
  }

  const setHidden = (value: boolean) => {
    Object.defineProperty(document, "hidden", {configurable: true, get: () => value})
    document.dispatchEvent(new Event("visibilitychange"))
  }

  // Lets the `document.fonts.ready` continuation run.
  const settle = () => new Promise(resolve => setTimeout(resolve, 0))

  beforeEach(() => {
    frames = []
    reduced = false
    const w = window as unknown as Record<string, unknown>
    w.requestAnimationFrame = (cb: FrameRequestCallback) => frames.push(cb)
    w.cancelAnimationFrame = () => { frames = [] }
    w.matchMedia = () => ({matches: reduced, addEventListener: () => {}})
    document.body.innerHTML = `<div id="stage"></div>`
  })

  afterEach(() => {
    setHidden(false)
    vi.restoreAllMocks()
  })

  const stage = () => document.getElementById("stage")!

  it("plays once, calls onDone at the end and stops requesting frames", async () => {
    const onDone = vi.fn()
    const handle = mountLogoAnimation(stage(), {variant: "full", label: "Fretmonk", onDone})
    await settle()
    expect(stage().dataset.state).toBe("playing")
    flush(0)
    flush(T_END / 2)
    expect(onDone).not.toHaveBeenCalled()
    flush(T_END + 1)
    expect(onDone).toHaveBeenCalledTimes(1)
    expect(handle.done).toBe(true)
    expect(frames.length).toBe(0)
    expect(stage().dataset.state).toBe("done")
  })

  it("exposes one text alternative when labelled, none when decorative", () => {
    mountLogoAnimation(stage(), {variant: "full", label: "Fretmonk"})
    expect(stage().querySelector(".sr-only")!.textContent).toBe("Fretmonk")
    expect(stage().getAttribute("aria-hidden")).toBeNull()

    document.body.innerHTML = `<div id="stage"></div>`
    mountLogoAnimation(stage(), {variant: "short"})
    expect(stage().querySelector(".sr-only")).toBeNull()
    expect(stage().getAttribute("aria-hidden")).toBe("true")
  })

  it("the short variant finishes after its own duration", async () => {
    const onDone = vi.fn()
    mountLogoAnimation(stage(), {variant: "short", onDone})
    await settle()
    flush(0)
    flush(duration("short") - 50)
    expect(onDone).not.toHaveBeenCalled()
    flush(duration("short") + 1)
    expect(onDone).toHaveBeenCalledTimes(1)
  })

  it("draws the end frame at once under reduced motion", () => {
    reduced = true
    const onDone = vi.fn()
    mountLogoAnimation(stage(), {variant: "full", onDone})
    expect(onDone).toHaveBeenCalledTimes(1)
    expect(frames.length).toBe(0)
    expect(stage().querySelector('[data-part="word"]')!.getAttribute("opacity")).toBe("1")
  })

  it("skip jumps to the end frame", async () => {
    const onDone = vi.fn()
    const handle = mountLogoAnimation(stage(), {variant: "full", onDone})
    await settle()
    flush(0)
    handle.skip()
    expect(onDone).toHaveBeenCalledTimes(1)
    expect(frames.length).toBe(0)
    expect(stage().querySelector('[data-part="word"]')!.getAttribute("opacity")).toBe("1")
  })

  it("pauses while the tab is hidden; hidden time does not count", async () => {
    const onDone = vi.fn()
    mountLogoAnimation(stage(), {variant: "short", onDone})
    await settle()
    flush(0)
    flush(1000)
    setHidden(true)
    expect(frames.length).toBe(0)
    setHidden(false)
    flush(100_000)
    flush(100_500)
    expect(onDone).not.toHaveBeenCalled()
    flush(100_000 + duration("short"))
    expect(onDone).toHaveBeenCalledTimes(1)
  })

  it("destroy stops the frame loop without calling onDone", async () => {
    const onDone = vi.fn()
    const handle = mountLogoAnimation(stage(), {variant: "full", onDone})
    await settle()
    flush(0)
    handle.destroy()
    expect(frames.length).toBe(0)
    expect(onDone).not.toHaveBeenCalled()
  })

  it("never creates audio or a seek hook on window", async () => {
    const ctx = vi.fn()
    vi.stubGlobal("AudioContext", ctx)
    mountLogoAnimation(stage(), {variant: "full"})
    await settle()
    flush(0)
    flush(T_END + 1)
    expect(ctx).not.toHaveBeenCalled()
    expect((window as unknown as Record<string, unknown>).__fmSeek).toBeUndefined()
    vi.unstubAllGlobals()
  })
})
