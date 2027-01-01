import {afterEach, beforeEach, describe, expect, it, vi} from "vitest"
import {Chime} from "../js/practice/chime"
import {Engine, type LoadReply} from "../js/practice/engine"
import {MemoryStore} from "../js/practice/store"
import {closeExplanation} from "../js/pro_tools"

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

// Every language listener redraws on a switch, and a redraw closes the open Pro explanation: a leftover
// engine from an earlier test would do it before the one under test.
const started: Engine[] = []

async function setup(reply: LoadReply, locked: string[] = []) {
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
      lockedTools: new Set(locked),
      uuid: () => `uuid-${++n}`,
    },
  )
  engine.begin()
  await flush()
  started.push(engine)
  return {engine, facts}
}

beforeEach(() => {
  vi.useFakeTimers()
  vi.setSystemTime(new Date("2026-12-08T15:00:00Z"))
  vi.stubGlobal("requestAnimationFrame", (callback: FrameRequestCallback) => setTimeout(() => callback(performance.now()), 16))
  document.documentElement.lang = "pt-BR"
})

afterEach(() => {
  for (const engine of started.splice(0)) {
    try {
      engine.destroy()
    } catch {
      // The fake clock has no audio context to close; the language listener is gone by then.
    }
  }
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

  describe("Pro marks (069)", () => {
    const withTools = () =>
      okReply({blocks: [{...BLOCKS[0]!, tools: ["metronome", "note_reader"], exercise_id: "ex-1", start_bpm: 60, target_bpm: 80}] as never})

    afterEach(() => closeExplanation())

    it("relabels the Pro tags and an open explanation in the new language, keeping the mode and the tempo", async () => {
      await setup(withTools(), ["speed_trainer", "note_reader"])
      expect(text("#pro-tag-speed_trainer")).toBe("Pro")
      expect(text("#pro-tag-note_reader")).toBe("Pro")
      ;($("#note-reader-allow, #note-reader-start") as HTMLElement).click()
      expect(text("#pro-explanation .notice-title")).toBe("Parte do Pro.")

      changeLanguage("en-US")

      expect(text("#pro-tag-speed_trainer")).toBe("Pro")
      expect(text("#pro-tag-note_reader")).toBe("Pro")
      expect(text("#pro-explanation .notice-title")).toBe("Part of Pro.")
      expect(text("#pro-explanation .notice-body")).toContain("Listens through the microphone")
      expect(($("#metronome-mode-fixed") as HTMLInputElement).checked).toBe(true)
    })
  })

  describe("speed trainer progress (052)", () => {
    const withTrainer = () =>
      okReply({blocks: [{...BLOCKS[0]!, tools: ["metronome"], exercise_id: "ex-1", start_bpm: 60, target_bpm: 80}] as never})

    it("relabels the progress line, the summary and the form in the new language, with plurals", async () => {
      await setup(withTrainer())
      const radio = $("#metronome-mode-trainer") as HTMLInputElement
      radio.checked = true
      radio.dispatchEvent(new Event("change", {bubbles: true}))
      expect(text("#metronome-trainer-summary")).toBe("+5 bpm a cada 4 compassos")
      $("#metronome-toggle")!.click()
      await flush()
      expect(text("#metronome-trainer-progress")).toBe("60→80 bpm · Etapa 1 de 5")

      changeLanguage("en-US")

      expect(text("#metronome-trainer-progress")).toBe("60→80 bpm · Step 1 of 5")
      expect(text("#metronome-trainer-summary")).toBe("+5 bpm every 4 bars")
      expect(text("#metronome-mode legend")).toBe("Mode")
    })
  })

  describe("tablature variations (049)", () => {
    const variations = [
      {label: "Position 5", signature: "4/4", measures: 1, tempo_hint: null, notes: [[1, 1, 5, null]]},
      {label: "Legato", signature: "4/4", measures: 1, tempo_hint: 96, notes: [[1, 1, 7, null]]},
    ]
    const withVariations = () =>
      okReply({
        blocks: [{...BLOCKS[0]!, tools: ["metronome"], exercise_id: "ex-1", start_bpm: 90, target_bpm: 120, tablatures: variations}] as never,
      })
    const tab = (index: number) => $(`#practice-tablature-tab-${index}`)!

    beforeEach(() => sessionStorage.clear())

    it("relabels the switcher name, the announcement and the tempo origin, keeping the choice", async () => {
      await setup(withVariations())
      tab(1).click()
      expect(text("#practice-tablature-announce")).toBe("Legato, 2 de 2")
      expect(text("#metronome-origin")).toBe("Tempo da variação")
      expect($("#practice-tablature-switcher")!.getAttribute("aria-label")).toBe("Variações")

      changeLanguage("en-US")

      expect($("#practice-tablature-switcher")!.getAttribute("aria-label")).toBe("Variations")
      expect(text("#practice-tablature-announce")).toBe("Legato, 2 of 2")
      expect(text("#metronome-origin")).toBe("Variation tempo")
      expect(tab(1).getAttribute("aria-selected")).toBe("true")
      expect([tab(0), tab(1)].map(node => node.textContent)).toEqual(["Position 5", "Legato"])
      expect($("#metronome-bpm")!.dataset.bpm).toBe("96")
    })

    it("does not announce anything before the player has chosen", async () => {
      await setup(withVariations())
      changeLanguage("en-US")
      expect(text("#practice-tablature-announce")).toBe("")
      expect($("#practice-tablature-switcher")!.getAttribute("aria-label")).toBe("Variations")
    })
  })

  it("stops re-rendering after destroy", async () => {
    const {engine} = await setup(okReply())
    engine.destroy()
    changeLanguage("en-US")
    expect(text("#practice-block-count")).toBe("2 blocos")
  })
})
