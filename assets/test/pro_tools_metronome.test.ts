import {afterEach, beforeEach, describe, expect, it, vi} from "vitest"
import {recordFeatureUse} from "../js/feature_use"
import {PracticeAudio} from "../js/practice/audio"
import {Chime} from "../js/practice/chime"
import {Metronome} from "../js/practice/metronome"
import {Engine, type LoadReply} from "../js/practice/engine"
import {NoteReader} from "../js/practice/note_reader"
import {MemoryStore} from "../js/practice/store"
import {registerLocale} from "../js/i18n/catalog"
import {closeExplanation} from "../js/pro_tools"
import en from "../js/i18n/locales/en-US.json"
import ptBR from "../js/i18n/locales/pt-BR.json"
import {FakeMicrophone} from "./support/fake_microphone"
import {MemoryStorage} from "./support/memory_storage"

vi.mock("../js/feature_use", () => ({recordFeatureUse: vi.fn()}))

const BLOCKS = [
  {id: "m1", position: 0, duration_minutes: 10, notes: null, tools: ["metronome", "note_reader"], exercise_name: "Escala", category: "technique", instructions: null, exercise_id: "ex-1", start_bpm: 80, target_bpm: 100},
  {id: "m2", position: 1, duration_minutes: 5, notes: null, tools: ["metronome"], exercise_name: "Acordes", category: "theory", instructions: null, exercise_id: "ex-2"},
]

const reply = (): LoadReply => ({status: "ok", plan_id: "plan-1", today_weekday: 2, rest_day: false, practiced_weekday: 2, blocks: BLOCKS})

async function setup(locked: string[], extra: {noteReader?: NoteReader; metronome?: Metronome} = {}) {
  document.body.innerHTML = `<div id="practice-status"></div><div id="practice-alert"></div><div id="practice-engine"></div>`
  const root = document.getElementById("practice-engine")!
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
  await vi.advanceTimersByTimeAsync(0)
  return {engine, root}
}

const $ = (selector: string) => document.querySelector(selector) as HTMLElement | null

beforeEach(() => {
  vi.useFakeTimers()
  vi.setSystemTime(new Date("2026-12-08T15:00:00Z"))
  vi.stubGlobal("requestAnimationFrame", (callback: FrameRequestCallback) => setTimeout(() => callback(performance.now()), 16))
  registerLocale("en", en as never)
  registerLocale("pt-BR", ptBR as never)
  document.documentElement.lang = "en"
  vi.mocked(recordFeatureUse).mockClear()
})

afterEach(() => {
  closeExplanation()
  vi.unstubAllGlobals()
  vi.useRealTimers()
})

describe("speed trainer locked on Free", () => {
  it("keeps the option in place, marked Pro, with the control pointing to the mark", async () => {
    await setup(["speed_trainer"])
    const trainer = $("#metronome-mode-trainer") as HTMLInputElement
    expect(trainer).not.toBeNull()
    expect(trainer.getAttribute("data-pro-locked")).toBe("true")
    expect(trainer.getAttribute("aria-describedby")).toBe("pro-tag-speed_trainer")
    expect($("#pro-tag-speed_trainer")!.textContent).toBe("Pro")
  })

  it("marks the option in Portuguese too", async () => {
    document.documentElement.lang = "pt-BR"
    await setup(["speed_trainer"])
    expect($("#pro-tag-speed_trainer")!.textContent).toBe("Pro")
  })

  it("explains on a click and leaves mode, tempo, engine and usage signal alone", async () => {
    const metronome = new Metronome({audio: new PracticeAudio()})
    const setProgram = vi.spyOn(metronome, "setProgram")
    const start = vi.spyOn(metronome, "start")
    const {root} = await setup(["speed_trainer"], {metronome})
    const bpm = $("#metronome-bpm")!.dataset.bpm
    const trainer = $("#metronome-mode-trainer") as HTMLInputElement

    trainer.click()

    expect(trainer.checked).toBe(false)
    expect(($("#metronome-mode-fixed") as HTMLInputElement).checked).toBe(true)
    expect(root.dataset.metronomeMode).toBe("fixed")
    expect($("#metronome-bpm")!.dataset.bpm).toBe(bpm)
    expect($("#pro-explanation")!.dataset.capability).toBe("speed_trainer")
    expect($("#pro-explanation")!.getAttribute("role")).toBe("status")
    expect($("#metronome")!.contains($("#pro-explanation"))).toBe(true)
    expect(setProgram).not.toHaveBeenCalled()
    expect(start).not.toHaveBeenCalled()
    expect(recordFeatureUse).not.toHaveBeenCalled()
  })

  it("explains on the radio's own click (Space and arrow keys arrive that way) and Escape closes it", async () => {
    const {root} = await setup(["speed_trainer"])
    const trainer = $("#metronome-mode-trainer") as HTMLInputElement
    trainer.focus()
    trainer.dispatchEvent(new MouseEvent("click", {bubbles: true, cancelable: true}))
    expect(root.dataset.metronomeMode).toBe("fixed")
    expect($("#pro-explanation")).not.toBeNull()
    expect(document.activeElement).toBe(trainer)
    trainer.dispatchEvent(new KeyboardEvent("keydown", {key: "Escape", bubbles: true}))
    expect($("#pro-explanation")).toBeNull()
  })

  it("refuses a change event that reaches the trainer another way", async () => {
    const {root} = await setup(["speed_trainer"])
    const trainer = $("#metronome-mode-trainer") as HTMLInputElement
    trainer.checked = true
    trainer.dispatchEvent(new Event("change", {bubbles: true}))
    expect(root.dataset.metronomeMode).toBe("fixed")
    expect(trainer.checked).toBe(false)
  })

  it("keeps the explanation when the panel redraws, and closes it on a block change", async () => {
    await setup(["speed_trainer"])
    ;($("#metronome-mode-trainer") as HTMLInputElement).click()
    expect($("#pro-explanation")).not.toBeNull()
    ;(document.getElementById("metronome-step-p1") as HTMLButtonElement).click()
    expect($("#pro-explanation")).toBeNull()
    ;($("#metronome-mode-trainer") as HTMLInputElement).click()
    ;(document.getElementById("practice-block-m2") as HTMLButtonElement).click()
    expect($("#pro-explanation")).toBeNull()
  })

  it("renders nothing when nothing is locked (Pro)", async () => {
    await setup([])
    const trainer = $("#metronome-mode-trainer") as HTMLInputElement
    expect(trainer.hasAttribute("data-pro-locked")).toBe(false)
    expect($("#pro-tag-speed_trainer")).toBeNull()
    trainer.checked = true
    trainer.dispatchEvent(new Event("change", {bubbles: true}))
    expect($("#practice-engine")!.dataset.metronomeMode).toBe("trainer")
    expect($("#pro-explanation")).toBeNull()
  })
})

describe("Note Reader locked on Free", () => {
  const reader = () => {
    const mic = new FakeMicrophone()
    const noteReader = new NoteReader({microphone: mic.factory, storage: new MemoryStorage({"fretmonk:tuner:explained": "1"}), frame: cb => cb()})
    return {mic, noteReader}
  }

  it("marks the well, opens the explanation on Start and asks for no microphone", async () => {
    const {mic, noteReader} = reader()
    await setup(["note_reader"], {noteReader})
    expect($("#pro-tag-note_reader")).not.toBeNull()
    const start = $("#note-reader-start")!
    expect(start.getAttribute("aria-describedby")).toBe("pro-tag-note_reader")
    start.click()
    expect($("#pro-explanation")!.dataset.capability).toBe("note_reader")
    expect($("#note-reader")!.dataset.phase).toBe("start")
    expect(mic.calls).toBe(0)
    expect(recordFeatureUse).not.toHaveBeenCalled()
  })

  it("starts as before when nothing is locked", async () => {
    const {mic, noteReader} = reader()
    await setup([], {noteReader})
    expect($("#pro-tag-note_reader")).toBeNull()
    $("#note-reader-start")!.click()
    await vi.advanceTimersByTimeAsync(0)
    expect(mic.calls).toBe(1)
    expect($("#pro-explanation")).toBeNull()
  })
})
