import {afterEach, beforeEach, describe, expect, it, vi} from "vitest"
import {recordFeatureUse} from "../js/feature_use"
import {PracticeAudio} from "../js/practice/audio"
import {Chime} from "../js/practice/chime"
import {Metronome} from "../js/practice/metronome"
import {Engine, mountPracticeEngine, type LoadReply} from "../js/practice/engine"
import {NoteReader} from "../js/practice/note_reader"
import {MemoryStore} from "../js/practice/store"
import {registerLocale} from "../js/i18n/catalog"
import {closeExplanation} from "../js/pro_tools"
import en from "../js/i18n/locales/en-US.json"
import ptBR from "../js/i18n/locales/pt-BR.json"
import {FakeMicrophone} from "./support/fake_microphone"
import {MemoryStorage} from "./support/memory_storage"

vi.mock("../js/feature_use", () => ({recordFeatureUse: vi.fn()}))

const shared = vi.hoisted(() => ({store: null as unknown}))

vi.mock("../js/practice/store", async importOriginal => {
  const original = await importOriginal<typeof import("../js/practice/store")>()
  return {...original, sharedStore: async () => ({store: shared.store ?? new original.MemoryStore()})}
})

vi.mock("../js/practice/outbox", () => ({
  getOutbox: async () => ({enqueue: async () => undefined, subscribe: () => () => undefined, stop: () => undefined}),
}))

// FR-017, SC-009: what a session has when it mounts is what it keeps. A change of tier reaches the page
// attribute (`data-locked-tools`) only through a new page, so a session in progress never re-reads it.

const BLOCKS = [
  {id: "m1", position: 0, duration_minutes: 10, notes: null, tools: ["metronome", "note_reader"], exercise_name: "Escala", category: "technique", instructions: null, exercise_id: "ex-1", start_bpm: 80, target_bpm: 100},
  {id: "m2", position: 1, duration_minutes: 5, notes: null, tools: ["metronome"], exercise_name: "Acordes", category: "theory", instructions: null, exercise_id: "ex-2"},
]

const reply = (): LoadReply => ({status: "ok", plan_id: "plan-1", today_weekday: 2, rest_day: false, practiced_weekday: 2, blocks: BLOCKS})

const $ = (selector: string) => document.querySelector(selector) as HTMLElement | null
const click = (selector: string) => $(selector)!.click()

function choose(selector: string) {
  const radio = $(selector) as HTMLInputElement
  radio.checked = true
  radio.dispatchEvent(new Event("change", {bubbles: true}))
}

function page(locked: string[]) {
  document.body.innerHTML = `<div id="practice-status"></div><div id="practice-alert"></div><div id="practice-engine" data-locked-tools='${JSON.stringify(locked)}'></div>`
  return document.getElementById("practice-engine")!
}

/** The attribute a reloaded page would carry after a change of tier: this session never sees it. */
function tierChanges(root: HTMLElement, locked: string[]) {
  root.dataset.lockedTools = JSON.stringify(locked)
}

function driven() {
  let now = 0
  let frames: (() => void)[] = []
  const audio = new PracticeAudio({createContext: () => null})
  const metronome = new Metronome({audio, frame: cb => frames.push(() => cb(now)), cancelFrame: () => undefined, visualNow: () => now})
  const advance = (ms: number) => {
    now += ms
    const due = frames
    frames = []
    for (const frame of due) frame()
  }
  return {metronome, advance}
}

function engineOn(root: HTMLElement, locked: string[], extra: {noteReader?: NoteReader; metronome?: Metronome} = {}) {
  const engine = new Engine(
    root,
    {push: (_event, _payload, onReply) => onReply(reply() as never)},
    {
      store: new MemoryStore(),
      outbox: {enqueue: async () => undefined, subscribe: () => () => undefined},
      unavailableNotice: async () => false,
      chime: new Chime({createContext: () => null}),
      timeZone: "America/Sao_Paulo",
      ownerId: () => "owner-1",
      online: () => true,
      waveform: false,
      lockedTools: new Set(locked),
      ...extra,
    },
  )
  engine.begin()
  return engine
}

beforeEach(() => {
  vi.useFakeTimers()
  vi.setSystemTime(new Date("2026-12-08T15:00:00Z"))
  vi.stubGlobal("requestAnimationFrame", (callback: FrameRequestCallback) => setTimeout(() => callback(performance.now()), 16))
  registerLocale("en", en as never)
  registerLocale("pt-BR", ptBR as never)
  document.documentElement.lang = "en"
  vi.mocked(recordFeatureUse).mockClear()
  shared.store = null
})

afterEach(() => {
  closeExplanation()
  vi.unstubAllGlobals()
  vi.useRealTimers()
})

describe("a session mounted with a locked list keeps it", () => {
  async function mount(locked: string[]) {
    const root = page(locked)
    const host = {
      load: (_date: string, _weekday: number, onReply: (r: LoadReply) => void) => onReply(reply()),
      loadDay: () => undefined,
      streak: () => undefined,
      onConnection: () => () => undefined,
    }
    const mounted = await mountPracticeEngine(root, host as never)
    await vi.advanceTimersByTimeAsync(0)
    return {root, mounted: mounted!}
  }

  it("a locked session stays locked when the attribute turns to nothing locked (Free → Pro mid-session)", async () => {
    const {root, mounted} = await mount(["speed_trainer", "note_reader"])
    tierChanges(root, [])

    const trainer = $("#metronome-mode-trainer") as HTMLInputElement
    expect(trainer.getAttribute("data-pro-locked")).toBe("true")
    trainer.click()
    expect(root.dataset.metronomeMode).toBe("fixed")
    expect($("#pro-explanation")!.dataset.capability).toBe("speed_trainer")
    expect($("#pro-tag-note_reader")).not.toBeNull()
    mounted.destroy()
  })

  it("an unlocked session stays unlocked when the attribute turns to locked (Pro → Free mid-session)", async () => {
    const {root, mounted} = await mount([])
    tierChanges(root, ["speed_trainer", "note_reader"])

    choose("#metronome-mode-trainer")
    expect(root.dataset.metronomeMode).toBe("trainer")
    expect($("#pro-tag-speed_trainer")).toBeNull()
    expect($("#pro-tag-note_reader")).toBeNull()
    expect($("#pro-explanation")).toBeNull()
    mounted.destroy()
  })
})

describe("a session mounted unlocked is never interrupted", () => {
  it("keeps its trainer run, its tempo and its facts until the session ends", async () => {
    const root = page([])
    const {metronome, advance} = driven()
    const setProgram = vi.spyOn(metronome, "setProgram")
    engineOn(root, [], {metronome})
    await vi.advanceTimersByTimeAsync(0)

    choose("#metronome-mode-trainer")
    click("#metronome-toggle")
    await vi.advanceTimersByTimeAsync(0)
    advance(0)
    expect(metronome.on).toBe(true)
    expect(root.dataset.trainer).not.toBe("idle")
    const bpm = $("#metronome-bpm")!.dataset.bpm
    const programs = setProgram.mock.calls.length
    vi.mocked(recordFeatureUse).mockClear()

    tierChanges(root, ["speed_trainer", "note_reader", "clip_speed", "audio_speed"])
    advance(16)
    await vi.advanceTimersByTimeAsync(1000)

    expect(metronome.on).toBe(true)
    expect(root.dataset.trainer).not.toBe("idle")
    expect(root.dataset.metronomeMode).toBe("trainer")
    expect($("#metronome-bpm")!.dataset.bpm).toBe(bpm)
    expect(setProgram.mock.calls.length).toBe(programs)
    expect($("#pro-tag-speed_trainer")).toBeNull()
    expect($("#pro-explanation")).toBeNull()
  })

  it("keeps the Note Reader open, listening, with no mark and no explanation", async () => {
    const root = page([])
    const mic = new FakeMicrophone()
    const noteReader = new NoteReader({microphone: mic.factory, storage: new MemoryStorage({"fretmonk:tuner:explained": "1"}), frame: cb => cb()})
    engineOn(root, [], {noteReader})
    await vi.advanceTimersByTimeAsync(0)

    click("#note-reader-start")
    await vi.advanceTimersByTimeAsync(0)
    expect(mic.calls).toBe(1)
    const phase = $("#note-reader")!.dataset.phase
    expect(phase).not.toBe("start")

    tierChanges(root, ["note_reader"])
    // A redraw of the panel (the engine's own, here by a block change and back) reads its own set.
    click("#practice-block-m2")
    click("#practice-block-m1")
    await vi.advanceTimersByTimeAsync(1000)

    expect($("#pro-tag-note_reader")).toBeNull()
    expect($("#pro-explanation")).toBeNull()
    expect(mic.calls).toBe(1)
  })
})
