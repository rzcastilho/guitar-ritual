import {afterEach, beforeEach, describe, expect, it, vi} from "vitest"
import {Chime} from "../js/practice/chime"
import {Engine, type LoadReply} from "../js/practice/engine"
import {MemoryStore} from "../js/practice/store"

const BLOCKS = [
  {id: "b1", position: 0, duration_minutes: 10, notes: null, tools: [], exercise_name: "Escalas", category: "technique", instructions: null},
  {id: "b2", position: 1, duration_minutes: 15, notes: null, tools: [], exercise_name: "Acordes", category: "theory", instructions: null},
]

function okReply(overrides: Partial<Extract<LoadReply, {status: "ok"}>> = {}): LoadReply {
  return {status: "ok", plan_id: "plan-1", today_weekday: 2, rest_day: false, practiced_weekday: 2, blocks: BLOCKS, ...overrides}
}

const flush = () => vi.advanceTimersByTimeAsync(0)
const $ = (selector: string) => document.querySelector(selector) as HTMLElement | null
const text = (selector: string) => $(selector)?.textContent ?? ""
const changeLanguage = (lang: string) => {
  document.documentElement.lang = lang
  window.dispatchEvent(new CustomEvent("fm:language-changed"))
}

async function setup(reply: LoadReply) {
  document.body.innerHTML = `<div id="practice-status"></div><div id="practice-alert"></div><div id="practice-engine"></div>`
  const root = $("#practice-engine")!
  const facts: unknown[] = []
  let n = 0
  const engine = new Engine(
    root,
    {push: (_event, _payload, onReply) => onReply(reply)},
    {
      store: new MemoryStore(),
      outbox: {enqueue: async fact => void facts.push(fact), subscribe: () => () => undefined},
      unavailableNotice: async () => false,
      chime: new Chime({createContext: () => null}),
      timeZone: "America/Sao_Paulo",
      ownerId: () => "owner-1",
      online: () => true,
      waveform: false,
      uuid: () => `uuid-${++n}`,
    },
  )
  engine.begin()
  await flush()
  return {engine, facts}
}

beforeEach(() => {
  vi.useFakeTimers()
  vi.setSystemTime(new Date("2026-12-08T15:00:00Z"))
  vi.stubGlobal("requestAnimationFrame", (callback: FrameRequestCallback) => setTimeout(() => callback(performance.now()), 16))
  document.documentElement.lang = "pt-BR"
})

afterEach(() => {
  vi.unstubAllGlobals()
  vi.useRealTimers()
  document.documentElement.lang = ""
})

describe("practice re-render on language change", () => {
  it("relabels the session while the timer keeps running", async () => {
    const {engine, facts} = await setup(okReply())
    $("#practice-start")!.click()
    vi.advanceTimersByTime(30_000)
    const running = text("#practice-timer")
    const session = engine.session
    const factCount = facts.length
    expect(text("#practice-block-count")).toBe("2 blocos")

    changeLanguage("en-US")

    expect(text("#practice-block-count")).toBe("2 blocks")
    expect(text("#practice-timer")).toBe(running)
    expect(engine.session).toBe(session)
    expect($("#practice-pause")).not.toBeNull()
    expect($("#practice-block-b1")!.getAttribute("aria-pressed")).toBe("true")
    expect(facts).toHaveLength(factCount)

    vi.advanceTimersByTime(10_000)
    expect(text("#practice-timer")).not.toBe(running)
  })

  it("relabels the rest-day view", async () => {
    await setup(okReply({rest_day: true, blocks: []}))
    const before = text("#practice-rest-title")
    changeLanguage("en-US")
    expect(text("#practice-rest-title")).not.toBe(before)
    expect(text("#practice-rest-title")).toBe("Today is a rest day.")
  })

  it("stops re-rendering after destroy", async () => {
    const {engine} = await setup(okReply())
    engine.destroy()
    changeLanguage("en-US")
    expect(text("#practice-block-count")).toBe("2 blocos")
  })
})
