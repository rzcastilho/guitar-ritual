import {afterEach, beforeEach, describe, expect, it, vi} from "vitest"
import {advance, BEAT_MS, formatTimer, initialState, initIntro, initLanding, INTRO_SEEN_KEY, TIMER_START_MS} from "../js/landing"
import {T_END} from "../js/logo_animation"

describe("landing demo model", () => {
  it("counts down from 07:42", () => {
    const s = initialState(false)
    expect(formatTimer(s.remainingMs)).toBe("07:42")
    expect(formatTimer(advance(s, 1000).remainingMs)).toBe("07:41")
  })

  it("formatTimer rounds up", () => {
    expect(formatTimer(1)).toBe("00:01")
    expect(formatTimer(60_000)).toBe("01:00")
    expect(formatTimer(60_001)).toBe("01:01")
  })

  it("advances the beat every ~577 ms and wraps after four", () => {
    let s = initialState(false)
    s = advance(s, 576)
    expect(s.beat).toBe(0)
    s = advance(s, 2)
    expect(s.beat).toBe(1)
    s = advance(s, BEAT_MS * 3)
    expect(s.beat).toBe(0)
  })

  it("keeps beatElapsedMs inside one beat and carries the remainder", () => {
    const s = advance(initialState(false), BEAT_MS * 5 + 100)
    expect(s.beatElapsedMs).toBeGreaterThanOrEqual(0)
    expect(s.beatElapsedMs).toBeLessThan(BEAT_MS)
    expect(s.beatElapsedMs).toBeCloseTo(100, 6)
    expect(s.beat).toBe(1)
  })

  it("wraps from 00:00 to 07:42", () => {
    const s = advance(initialState(false), TIMER_START_MS)
    expect(formatTimer(s.remainingMs)).toBe("07:42")
    expect(advance(initialState(false), TIMER_START_MS + 1000).remainingMs).toBe(TIMER_START_MS - 1000)
  })

  it("ignores advance while paused", () => {
    const s = {...initialState(false), running: false}
    expect(advance(s, 5000)).toBe(s)
  })
})

describe("initLanding", () => {
  let frames: FrameRequestCallback[]
  let observers: Array<{cb: IntersectionObserverCallback, targets: Element[]}>
  let reduced: boolean

  const flush = (now: number) => {
    const pending = frames
    frames = []
    pending.forEach(cb => cb(now))
  }

  const setup = () => {
    document.body.innerHTML = `
      <header id="landing-top-bar"><a id="landing-start-free" hidden></a></header>
      <a id="landing-hero-cta"></a>
      <figure id="landing-demo">
        <span id="landing-demo-timer">07:42</span>
        <i id="landing-demo-beat-1" data-current></i><i id="landing-demo-beat-2"></i>
        <i id="landing-demo-beat-3"></i><i id="landing-demo-beat-4"></i>
      </figure>
      <button id="landing-demo-toggle" hidden aria-pressed="false" data-label-pause="Pause" data-label-resume="Resume">Pause</button>
      <a id="landing-closing-cta"></a>`
  }

  const setHidden = (value: boolean) => {
    Object.defineProperty(document, "hidden", {configurable: true, get: () => value})
    document.dispatchEvent(new Event("visibilitychange"))
  }

  beforeEach(() => {
    frames = []
    observers = []
    reduced = false
    vi.stubGlobal("requestAnimationFrame", (cb: FrameRequestCallback) => frames.push(cb))
    vi.stubGlobal("cancelAnimationFrame", () => { frames = [] })
    vi.stubGlobal("matchMedia", () => ({matches: reduced, addEventListener: () => {}}))
    class FakeObserver {
      entry: {cb: IntersectionObserverCallback, targets: Element[]}
      constructor(cb: IntersectionObserverCallback) {
        this.entry = {cb, targets: []}
        observers.push(this.entry)
      }
      observe(el: Element) { this.entry.targets.push(el) }
      disconnect() {}
    }
    vi.stubGlobal("IntersectionObserver", FakeObserver)
    ;(window as unknown as Record<string, unknown>).IntersectionObserver = FakeObserver
    ;(window as unknown as Record<string, unknown>).requestAnimationFrame = globalThis.requestAnimationFrame
    ;(window as unknown as Record<string, unknown>).cancelAnimationFrame = globalThis.cancelAnimationFrame
    ;(window as unknown as Record<string, unknown>).matchMedia = globalThis.matchMedia
    setup()
  })

  afterEach(() => {
    setHidden(false)
    vi.unstubAllGlobals()
  })

  const timer = () => document.getElementById("landing-demo-timer")!.textContent
  const toggleEl = () => document.getElementById("landing-demo-toggle")!

  it("ticks the timer and the beat", () => {
    initLanding()
    expect(toggleEl().hidden).toBe(false)
    flush(0)
    flush(1000)
    expect(timer()).toBe("07:41")
    expect(document.getElementById("landing-demo-beat-2")!.hasAttribute("data-current")).toBe(true)
    expect(document.getElementById("landing-demo-beat-1")!.hasAttribute("data-current")).toBe(false)
  })

  it("toggle flips aria-pressed and label, and pausing freezes the demo", () => {
    initLanding()
    flush(0)
    toggleEl().click()
    expect(toggleEl().getAttribute("aria-pressed")).toBe("true")
    expect(toggleEl().textContent).toBe("Resume")
    flush(5000)
    expect(timer()).toBe("07:42")
    toggleEl().click()
    expect(toggleEl().getAttribute("aria-pressed")).toBe("false")
    expect(toggleEl().textContent).toBe("Pause")
  })

  it("does not count hidden time", () => {
    initLanding()
    flush(0)
    flush(1000)
    setHidden(true)
    setHidden(false)
    flush(100_000)
    flush(102_000)
    expect(timer()).toBe("07:39")
  })

  it("starts paused on 07:42 and beat 1 under reduced motion", () => {
    reduced = true
    initLanding()
    expect(frames.length).toBe(0)
    expect(toggleEl().getAttribute("aria-pressed")).toBe("true")
    expect(timer()).toBe("07:42")
    expect(document.getElementById("landing-demo-beat-1")!.hasAttribute("data-current")).toBe(true)
  })

  it("never creates audio", () => {
    const ctx = vi.fn()
    vi.stubGlobal("AudioContext", ctx)
    initLanding()
    flush(0)
    flush(500)
    expect(ctx).not.toHaveBeenCalled()
  })

  it("shows Start free only when neither call to action is in view", () => {
    initLanding()
    const startFree = document.getElementById("landing-start-free") as HTMLElement
    const obs = observers[0]
    const entry = (id: string, isIntersecting: boolean) =>
      ({target: document.getElementById(id)!, isIntersecting}) as unknown as IntersectionObserverEntry
    const fire = (...entries: IntersectionObserverEntry[]) => obs.cb(entries, {} as IntersectionObserver)

    fire(entry("landing-hero-cta", true), entry("landing-closing-cta", false))
    expect(startFree.hidden).toBe(true)
    fire(entry("landing-hero-cta", false))
    expect(startFree.hidden).toBe(false)
    fire(entry("landing-closing-cta", true))
    expect(startFree.hidden).toBe(true)
  })

  it("is a no-op without the demo", () => {
    document.body.innerHTML = ""
    expect(() => initLanding()).not.toThrow()
    expect(observers.length).toBe(0)
  })
})

describe("landing first-visit intro (026)", () => {
  let frames: FrameRequestCallback[]
  let reduced: boolean

  const flush = (now: number) => {
    const pending = frames
    frames = []
    pending.forEach(cb => cb(now))
  }
  const settle = () => new Promise(resolve => setTimeout(resolve, 0))

  beforeEach(() => {
    frames = []
    reduced = false
    const w = window as unknown as Record<string, unknown>
    w.requestAnimationFrame = (cb: FrameRequestCallback) => frames.push(cb)
    w.cancelAnimationFrame = () => { frames = [] }
    w.matchMedia = () => ({matches: reduced, addEventListener: () => {}})
    window.localStorage.clear()
    document.body.innerHTML = `
      <header id="landing-top-bar"><a id="landing-sign-in" href="/sign-in">Sign in</a></header>
      <section id="landing-hero">
        <div id="landing-intro" hidden></div>
        <button id="landing-intro-skip" type="button" hidden>Skip</button>
        <h1 id="landing-hero-title">Title</h1>
        <a id="landing-hero-cta" href="/sign-in">Start</a>
      </section>`
  })

  afterEach(() => vi.restoreAllMocks())

  const hero = () => document.getElementById("landing-hero")!
  const skip = () => document.getElementById("landing-intro-skip") as HTMLButtonElement
  const stage = () => document.getElementById("landing-intro")!

  it("plays on the first visit with Skip shown, and the content stays in the document", () => {
    initIntro(document)
    expect(hero().classList.contains("is-intro")).toBe(true)
    expect(skip().hidden).toBe(false)
    expect(stage().hidden).toBe(false)
    expect(stage().querySelector("svg")).not.toBeNull()
    expect(document.getElementById("landing-hero-title")).not.toBeNull()
    expect(window.localStorage.getItem(INTRO_SEEN_KEY)).toBe("1")
  })

  it("does not play on a return visit", () => {
    window.localStorage.setItem(INTRO_SEEN_KEY, "1")
    initIntro(document)
    expect(hero().classList.contains("is-intro")).toBe(false)
    expect(skip().hidden).toBe(true)
    expect(stage().hidden).toBe(true)
  })

  it("treats unavailable storage as a return visit", () => {
    const original = Object.getOwnPropertyDescriptor(window, "localStorage")
    Object.defineProperty(window, "localStorage", {configurable: true, get: () => { throw new Error("denied") }})
    try {
      initIntro(document)
      expect(hero().classList.contains("is-intro")).toBe(false)
      expect(skip().hidden).toBe(true)
    } finally {
      if (original) Object.defineProperty(window, "localStorage", original)
      else delete (window as unknown as Record<string, unknown>).localStorage
    }
  })

  it("does not play under reduced motion", () => {
    reduced = true
    initIntro(document)
    expect(hero().classList.contains("is-intro")).toBe(false)
    expect(frames.length).toBe(0)
  })

  it("Skip ends it and moves focus to the heading", () => {
    initIntro(document)
    skip().click()
    expect(hero().classList.contains("is-intro")).toBe(false)
    expect(skip().hidden).toBe(true)
    expect(stage().hidden).toBe(true)
    expect(document.activeElement?.id).toBe("landing-hero-title")
  })

  it("Escape ends it and moves focus to the heading", () => {
    initIntro(document)
    document.dispatchEvent(new KeyboardEvent("keydown", {key: "Escape"}))
    expect(hero().classList.contains("is-intro")).toBe(false)
    expect(document.activeElement?.id).toBe("landing-hero-title")
  })

  it("ends when keyboard focus reaches the hero's content, leaving focus there", () => {
    initIntro(document)
    const cta = document.getElementById("landing-hero-cta")!
    cta.focus()
    expect(hero().classList.contains("is-intro")).toBe(false)
    expect(skip().hidden).toBe(true)
    expect(document.activeElement?.id).toBe("landing-hero-cta")
  })

  it("focus on Skip does not end it", () => {
    initIntro(document)
    skip().focus()
    expect(hero().classList.contains("is-intro")).toBe(true)
  })

  it("reveals the hero when the animation finishes", async () => {
    initIntro(document)
    await settle()
    flush(0)
    flush(T_END + 1)
    expect(hero().classList.contains("is-intro")).toBe(false)
    expect(skip().hidden).toBe(true)
  })
})
