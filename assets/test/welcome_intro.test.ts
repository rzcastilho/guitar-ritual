import {afterEach, beforeEach, describe, expect, it, vi} from "vitest"
import {WelcomeIntro} from "../js/welcome_intro"
import {SessionEndAnimationControl} from "../js/session_end_animation"
import {T_END} from "../js/logo_animation"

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
})

afterEach(() => vi.restoreAllMocks())

describe("WelcomeIntro hook (026)", () => {
  const mount = (pushEvent = vi.fn()) => {
    document.body.innerHTML = `
      <header id="top-bar"><a id="brand-lockup" href="/plan">Fretmonk</a></header>
      <main id="main" tabindex="-1">
        <div id="welcome-intro" data-continue-label="Continue">
          <div id="welcome-intro-stage"></div>
          <button id="welcome-intro-skip" type="button">Skip</button>
        </div>
        <h1 id="plan-heading">My plan</h1>
      </main>`
    const hook = {el: document.getElementById("welcome-intro")!, pushEvent}
    WelcomeIntro.mounted.call(hook)
    return {hook, pushEvent}
  }

  const welcome = () => document.getElementById("welcome-intro")!

  it("tells the server it was seen as soon as it starts", () => {
    const {pushEvent} = mount()
    expect(pushEvent).toHaveBeenCalledWith("welcome:seen", {})
    expect(welcome().hidden).toBe(false)
    expect(welcome().querySelector(".sr-only")!.textContent).toBe("Fretmonk")
  })

  it("marks data-seen only once the server has stored it", async () => {
    let reply: (value: unknown) => void = () => {}
    mount(vi.fn(() => new Promise(resolve => (reply = resolve))))
    await settle()
    expect(welcome().dataset.seen).toBeUndefined()
    reply({ok: true})
    await settle()
    expect(welcome().dataset.seen).toBe("true")
  })

  it("leaves data-seen unset when the server does not answer", async () => {
    mount(vi.fn(() => Promise.reject(new Error("disconnected"))))
    await settle()
    expect(welcome().dataset.seen).toBeUndefined()
  })

  it("starts with focus on Skip, so it is announced", () => {
    mount()
    expect(document.activeElement?.id).toBe("welcome-intro-skip")
  })

  it("Skip hides it and focuses the page's main heading", () => {
    mount()
    ;(document.getElementById("welcome-intro-skip") as HTMLButtonElement).click()
    expect(welcome().hidden).toBe(true)
    expect(document.activeElement?.id).toBe("plan-heading")
  })

  it("Escape hides it and focuses the page's main heading", () => {
    mount()
    document.dispatchEvent(new KeyboardEvent("keydown", {key: "Escape"}))
    expect(welcome().hidden).toBe(true)
    expect(document.activeElement?.id).toBe("plan-heading")
  })

  it("ends on its own after the full animation and focuses the heading", async () => {
    mount()
    await settle()
    flush(0)
    flush(T_END + 1)
    expect(welcome().hidden).toBe(true)
    expect(document.activeElement?.id).toBe("plan-heading")
  })

  it("under reduced motion shows the still lockup and waits for Continue", () => {
    reduced = true
    mount()
    expect(frames.length).toBe(0)
    expect(welcome().hidden).toBe(false)
    expect(welcome().querySelector('[data-part="word"]')!.getAttribute("opacity")).toBe("1")
    const button = document.getElementById("welcome-intro-skip")!
    expect(button.textContent).toBe("Continue")
    button.click()
    expect(welcome().hidden).toBe(true)
    expect(document.activeElement?.id).toBe("plan-heading")
  })
})

describe("SessionEndAnimationControl hook (026)", () => {
  type Reply = {ok: boolean; enabled?: boolean; seq: number}

  const mount = (reply: (payload: {enabled: boolean; seq: number}) => Reply | null) => {
    document.body.innerHTML = `
      <div id="session-end-animation-preference">
        <button id="session-end-animation-on" data-enabled="true" aria-pressed="true">On</button>
        <button id="session-end-animation-off" data-enabled="false" aria-pressed="false">Off</button>
        <p id="session-end-animation-status"></p>
      </div>`
    const pushEvent = vi.fn((_event: string, payload: {enabled: boolean; seq: number}, onReply?: (r: Reply) => void) => {
      const r = reply(payload)
      if (r && onReply) onReply(r)
    })
    const hook = {el: document.getElementById("session-end-animation-preference")!, pushEvent}
    SessionEndAnimationControl.mounted.call(hook as never)
    return {pushEvent}
  }

  const pressed = (id: string) => document.getElementById(id)!.getAttribute("aria-pressed")

  it("presses the choice and sends it", () => {
    const {pushEvent} = mount(p => ({ok: true, enabled: p.enabled, seq: p.seq}))
    document.getElementById("session-end-animation-off")!.click()
    expect(pushEvent).toHaveBeenCalledWith("session_end_animation:set", {enabled: false, seq: 1}, expect.any(Function))
    expect(pressed("session-end-animation-off")).toBe("true")
    expect(pressed("session-end-animation-on")).toBe("false")
  })

  it("puts the previous choice back when the save is refused", () => {
    mount(p => ({ok: false, seq: p.seq}))
    document.getElementById("session-end-animation-off")!.click()
    expect(pressed("session-end-animation-on")).toBe("true")
    expect(pressed("session-end-animation-off")).toBe("false")
    expect(document.getElementById("session-end-animation-status")!.textContent).not.toBe("")
  })

  it("does nothing when the pressed choice is clicked again", () => {
    const {pushEvent} = mount(p => ({ok: true, enabled: p.enabled, seq: p.seq}))
    document.getElementById("session-end-animation-on")!.click()
    expect(pushEvent).not.toHaveBeenCalled()
  })
})
