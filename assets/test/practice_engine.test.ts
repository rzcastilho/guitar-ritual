import {afterEach, beforeEach, describe, expect, it, vi} from "vitest"
import {Chime} from "../js/practice/chime"
import {Engine, type DayReply, type LoadReply} from "../js/practice/engine"
import type {OutboxEvent} from "../js/practice/outbox"
import {fakeFactory} from "./support/fake_video"
import {MemoryStore, type DayStateRecord, type Fact} from "../js/practice/store"

const BLOCKS = [
  {id: "b1", position: 0, duration_minutes: 10, notes: "<b>notes</b>", tools: ["metronome"], exercise_name: "Escala <i>maior</i>", category: "technique", instructions: "Linha 1\nLinha 2"},
  {id: "b2", position: 1, duration_minutes: 15, notes: null, tools: [], exercise_name: "Acordes", category: "theory", instructions: null},
  {id: "b3", position: 2, duration_minutes: 5, notes: null, tools: [], exercise_name: "Ouvido", category: "ear_training", instructions: null},
]

function okReply(overrides: Partial<Extract<LoadReply, {status: "ok"}>> = {}): LoadReply {
  return {status: "ok", plan_id: "plan-1", today_weekday: 2, rest_day: false, practiced_weekday: 2, blocks: BLOCKS, ...overrides}
}

type SetupOptions = {
  store?: MemoryStore
  unavailable?: boolean
  listeners?: ((event: OutboxEvent) => void)[]
  dayReply?: DayReply
  online?: boolean
  clipAdapter?: ReturnType<typeof fakeFactory>["factory"]
}

async function setup(reply: LoadReply = okReply(), options: SetupOptions = {}) {
  document.body.innerHTML = `<div id="practice-status"></div><div id="practice-alert"></div><div id="practice-engine"></div>`
  const root = document.getElementById("practice-engine")!
  const facts: Fact[] = []
  const pushes: {event: string; payload: object}[] = []
  const chime = new Chime({createContext: () => null})
  let n = 0
  const engine = new Engine(
    root,
    {push: (event, payload, onReply) => (pushes.push({event, payload}), onReply(event === "load_day" ? options.dayReply! : reply))},
    {
      store: options.store ?? new MemoryStore(),
      outbox: {
        enqueue: async fact => void facts.push(fact),
        subscribe: listener => (options.listeners?.push(listener), () => undefined),
      },
      unavailableNotice: async () => options.unavailable ?? false,
      chime,
      timeZone: "America/Sao_Paulo",
      ownerId: () => "owner-1",
      online: () => options.online ?? true,
      clipAdapter: options.clipAdapter,
      uuid: () => `uuid-${++n}`,
    },
  )
  engine.begin()
  await flush()
  return {engine, root, facts, pushes}
}

// Lets the async restore (device mirror lookup) finish before the test looks at the DOM.
const flush = () => vi.advanceTimersByTimeAsync(0)

const $ = (selector: string) => document.querySelector(selector) as HTMLElement | null
const click = (selector: string) => $(selector)!.click()
const text = (selector: string) => $(selector)?.textContent ?? ""

beforeEach(() => {
  vi.useFakeTimers()
  vi.setSystemTime(new Date("2026-12-08T15:00:00Z"))
})

afterEach(() => {
  vi.useRealTimers()
})

describe("engine rendering", () => {
  it("loads once with the device date and draws the header, list and focus area", async () => {
    const {pushes} = await setup()
    expect(pushes).toEqual([{event: "load", payload: {date: "2026-12-08", weekday: 2}}])
    expect($("#practice-engine")!.dataset.view).toBe("session")
    expect(text("#practice-day")).toContain("8 de dezembro")
    expect(text("#practice-block-count")).toBe("3 blocos")
    expect(text("#practice-total")).toBe("30 min")
    expect(text("#practice-progress-text")).toBe("0 de 30 min")
    expect($("#practice-progress")!.getAttribute("aria-valuetext")).toBe("0 de 30 min")
    expect(document.querySelectorAll("#practice-blocks > li")).toHaveLength(3)
    expect(text("#practice-timer")).toBe("10:00")
  })

  it("marks the focus block with aria-pressed and shows the state as text", async () => {
    await setup()
    expect($("#practice-block-b1")!.getAttribute("aria-pressed")).toBe("true")
    expect($("#practice-block-b2")!.getAttribute("aria-pressed")).toBe("false")
    expect(text("#practice-block-b1 .practice-state")).toBe("Em andamento")
    expect(text("#practice-block-b2 .practice-state")).toBe("Pendente")
  })

  it("renders exercise and notes text literally, never as markup", async () => {
    await setup()
    expect(text("#practice-focus-heading")).toBe("Escala <i>maior</i>")
    expect(text("#practice-notes")).toBe("<b>notes</b>")
    expect(text("#practice-instructions")).toBe("Linha 1\nLinha 2")
    expect(document.querySelector("#practice-focus i, #practice-focus b")).toBeNull()
  })

  it("omits instructions and notes when empty", async () => {
    await setup()
    click("#practice-block-b2")
    expect($("#practice-instructions")).toBeNull()
    expect($("#practice-notes")).toBeNull()
  })

  it("shows the rest message on a rest day and nothing from the server on no_plan", async () => {
    await setup(okReply({rest_day: true, blocks: []}))
    expect($("#practice-rest")).not.toBeNull()
    expect($("#practice-engine")!.dataset.view).toBe("rest")
  })

  it("shows the retry notice and tries again", async () => {
    document.body.innerHTML = `<div id="practice-status"></div><div id="practice-alert"></div><div id="practice-engine"></div>`
    const replies: LoadReply[] = [{status: "retry"}, okReply()]
    const engine = new Engine(
      $("#practice-engine")!,
      {push: (_e, _p, onReply) => onReply(replies.shift()!)},
      {store: new MemoryStore(), outbox: {enqueue: async () => undefined}, chime: new Chime({createContext: () => null}), ownerId: () => "o", unavailableNotice: async () => false},
    )
    engine.begin()
    expect(text("#practice-loading")).toContain("Tentando de novo")
    await vi.advanceTimersByTimeAsync(1000)
    expect($("#practice-engine")!.dataset.view).toBe("session")
  })
})

describe("engine timer and announcements", () => {
  it("starts, counts down and pauses, announcing without per-second chatter", async () => {
    const {facts} = await setup()
    click("#practice-start")
    expect(text("#practice-status")).toBe("Timer iniciado, 10:00")
    expect($("#practice-start")).toBeNull()
    expect($("#practice-pause")).not.toBeNull()

    vi.advanceTimersByTime(60_000)
    expect(text("#practice-timer")).toBe("9:00")
    expect(text("#practice-status")).toBe("Timer iniciado, 10:00")
    expect(text("#practice-block-b1 .practice-remaining")).toBe("9:00 restantes")

    click("#practice-pause")
    expect(text("#practice-status")).toBe("Timer pausado, 9:00 restantes")
    vi.advanceTimersByTime(30_000)
    expect(text("#practice-timer")).toBe("9:00")
    expect(facts.map(f => f.kind)).toEqual(["day_state", "day_state"])
  })

  it("selecting another block pauses the running timer and keeps its time", async () => {
    await setup()
    click("#practice-start")
    vi.advanceTimersByTime(120_000)
    click("#practice-block-b2")
    expect($("#practice-block-b2")!.getAttribute("aria-pressed")).toBe("true")
    expect(text("#practice-timer")).toBe("15:00")
    expect(text("#practice-block-b1 .practice-remaining")).toBe("8:00 restantes")
    vi.advanceTimersByTime(60_000)
    expect(text("#practice-block-b1 .practice-remaining")).toBe("8:00 restantes")
    expect(text("#practice-status")).toContain("Bloco selecionado: Acordes")
  })

  it("at zero shows the choice and alerts, and shows it again without sound on re-selection", async () => {
    await setup()
    click("#practice-start")
    vi.advanceTimersByTime(10 * 60_000)
    expect($("#practice-zero")).not.toBeNull()
    expect(text("#practice-timer")).toBe("0:00")
    expect(text("#practice-alert")).toContain("Tempo esgotado")
    expect($("#practice-start")!.getAttribute("aria-disabled")).toBe("true")

    click("#practice-block-b2")
    expect($("#practice-zero")).toBeNull()
    document.getElementById("practice-alert")!.textContent = ""
    click("#practice-block-b1")
    expect($("#practice-zero")).not.toBeNull()
    expect(text("#practice-alert")).toContain("Tempo esgotado")
    expect($("#practice-engine")!.dataset.sound).not.toBe("played")
  })

  it("restart returns the timer to the full duration, paused", async () => {
    await setup()
    click("#practice-start")
    vi.advanceTimersByTime(10 * 60_000)
    click("#practice-zero-restart")
    expect($("#practice-zero")).toBeNull()
    expect(text("#practice-timer")).toBe("10:00")
    expect($("#practice-start")).not.toBeNull()
    expect(text("#practice-status")).toBe("Timer reiniciado, 10:00")
  })
})

describe("engine completion", () => {
  it("completing moves to the next pending block and announces it", async () => {
    const {facts} = await setup()
    click("#practice-complete")
    expect($("#practice-block-b1")!.dataset.status).toBe("completed")
    expect($("#practice-block-b2")!.getAttribute("aria-pressed")).toBe("true")
    expect(text("#practice-status")).toBe("Bloco concluído. Próximo: Acordes")
    expect(text("#practice-progress-text")).toBe("10 de 30 min")
    expect(document.activeElement?.id).toBe("practice-focus-heading")
    expect(facts.map(f => f.kind)).toEqual(["block_completed"])
  })

  it("10 + skip 2 via 3 + return to 2 ends in the summary and queues one session_completed", async () => {
    const {facts} = await setup()
    click("#practice-complete") // 10
    click("#practice-block-b3")
    click("#practice-complete") // 5, wraps to b2
    expect($("#practice-block-b2")!.getAttribute("aria-pressed")).toBe("true")
    click("#practice-complete") // 15

    expect($("#practice-engine")!.dataset.view).toBe("summary")
    expect(text("#practice-summary-line")).toBe("3 blocos · 30 min")
    expect($("#practice-summary-plan-link")!.getAttribute("href")).toBe("/plan")
    expect(document.activeElement?.id).toBe("practice-summary-heading")

    const completions = facts.filter(f => f.kind === "session_completed")
    expect(completions).toHaveLength(1)
    expect(completions[0].blocks).toEqual([
      {block_id: "b1", duration_minutes: 10},
      {block_id: "b2", duration_minutes: 15},
      {block_id: "b3", duration_minutes: 5},
    ])
    expect(completions[0].date).toBe("2026-12-08")
  })

  it("restarting a completed block queues block_restarted and a second completion counts only it", async () => {
    const {facts} = await setup()
    click("#practice-complete")
    click("#practice-complete")
    click("#practice-complete")
    click("#practice-block-b3")
    click("#practice-restart")
    expect($("#practice-engine")!.dataset.view).toBe("session")
    expect(text("#practice-progress-text")).toBe("25 de 30 min")
    click("#practice-complete")

    const kinds = facts.map(f => f.kind)
    expect(kinds).toContain("block_restarted")
    const completions = facts.filter(f => f.kind === "session_completed")
    expect(completions).toHaveLength(2)
    expect(completions[1].blocks).toEqual([{block_id: "b3", duration_minutes: 5}])
  })

  it("never recomputes the date after reconnecting", async () => {
    const {engine, pushes} = await setup()
    vi.setSystemTime(new Date("2026-12-09T15:00:00Z"))
    engine.reconnected()
    expect(pushes).toHaveLength(1)
    expect(text("#practice-day")).toContain("8 de dezembro")
  })
})

function record(overrides: Partial<DayStateRecord> = {}): DayStateRecord {
  return {
    owner_id: "owner-1",
    date: "2026-12-08",
    weekday: 2,
    plan_id: "plan-1",
    focus_block_id: "b2",
    blocks: {
      b1: {remaining_ms: 0, completed: true},
      b2: {remaining_ms: 240_000, completed: false},
      b3: {remaining_ms: 300_000, completed: false},
    },
    counted_block_ids: [],
    saved_at: "2026-12-08T14:00:00.000Z",
    running_since: null,
    checkpoint_at: null,
    ...overrides,
  }
}

describe("engine restore", () => {
  it("restores the device mirror: completed, focus and time left", async () => {
    const store = new MemoryStore()
    await store.putDayState(record())
    await setup(okReply(), {store})
    expect($("#practice-block-b1")!.dataset.status).toBe("completed")
    expect($("#practice-block-b2")!.getAttribute("aria-pressed")).toBe("true")
    expect(text("#practice-timer")).toBe("4:00")
    expect(text("#practice-progress-text")).toBe("10 de 30 min")
  })

  it("takes the server state when it is newer than the device mirror", async () => {
    const store = new MemoryStore()
    await store.putDayState(record())
    const server = {
      focus_block_id: "b3",
      blocks: {b1: {remaining_ms: 0, completed: true}, b2: {remaining_ms: 0, completed: true}, b3: {remaining_ms: 120_000, completed: false}},
      counted_block_ids: [],
      saved_at: "2026-12-08T14:30:00.000Z",
    }
    await setup(okReply({state: server}), {store})
    expect($("#practice-block-b3")!.getAttribute("aria-pressed")).toBe("true")
    expect(text("#practice-timer")).toBe("2:00")
  })

  it("restores a timer that was running paused, one second below its checkpoint", async () => {
    const store = new MemoryStore()
    await store.putDayState(record({running_since: 1}))
    await setup(okReply(), {store})
    expect(text("#practice-timer")).toBe("3:59")
    expect($("#practice-start")).not.toBeNull()
  })

  it("ignores another owner's mirror", async () => {
    const store = new MemoryStore()
    await store.putDayState(record({owner_id: "someone-else"}))
    await setup(okReply(), {store})
    expect($("#practice-block-b1")!.dataset.status).toBe("in_progress")
    expect(text("#practice-timer")).toBe("10:00")
  })

  it("queues one completion when the saved day is all completed but not counted", async () => {
    const server = {
      focus_block_id: "b3",
      blocks: {
        b1: {remaining_ms: 0, completed: true},
        b2: {remaining_ms: 0, completed: true},
        b3: {remaining_ms: 0, completed: true},
      },
      counted_block_ids: ["b1"],
      saved_at: "2026-12-08T14:30:00.000Z",
    }
    const {facts} = await setup(okReply({state: server}))
    expect($("#practice-engine")!.dataset.view).toBe("summary")
    const completions = facts.filter(f => f.kind === "session_completed")
    expect(completions).toHaveLength(1)
    expect(completions[0].blocks?.map(b => b.block_id)).toEqual(["b2", "b3"])
  })

  it("queues nothing when the finished day was already counted", async () => {
    const server = {
      focus_block_id: "b3",
      blocks: {b1: {remaining_ms: 0, completed: true}, b2: {remaining_ms: 0, completed: true}, b3: {remaining_ms: 0, completed: true}},
      counted_block_ids: ["b1", "b2", "b3"],
      saved_at: "2026-12-08T14:30:00.000Z",
    }
    const {facts} = await setup(okReply({state: server}))
    expect(facts).toEqual([])
  })

  it("keeps working after the plan changed: removed block gone, added block pending", async () => {
    const store = new MemoryStore()
    await store.putDayState(record({blocks: {...record().blocks, gone: {remaining_ms: 1, completed: true}}}))
    await setup(okReply({blocks: [...BLOCKS.slice(0, 2), {...BLOCKS[2], id: "b4", exercise_name: "Novo"}]}), {store})
    expect($("#practice-block-gone")).toBeNull()
    expect($("#practice-block-b3")).toBeNull()
    expect($("#practice-block-b4")!.dataset.status).toBe("pending")
  })
})

describe("engine pending markers and notices", () => {
  it("shows the header marker and announces pending then saved", async () => {
    const listeners: ((event: OutboxEvent) => void)[] = []
    await setup(okReply(), {listeners})
    expect($("#practice-sync")!.hidden).toBe(true)

    listeners.forEach(l => l({type: "change", pending: 2, held: false}))
    expect($("#practice-sync")!.hidden).toBe(false)
    expect(text("#practice-sync")).toContain("Pendente de envio (2)")
    expect(text("#practice-status")).toBe("")
    vi.advanceTimersByTime(3000)
    expect(text("#practice-status")).toBe("Pendente de envio")

    listeners.forEach(l => l({type: "change", pending: 0, held: false}))
    expect($("#practice-sync")!.hidden).toBe(true)
    expect(text("#practice-status")).toBe("Tudo salvo")
  })

  it("does not announce a fact that is sent right away", async () => {
    const listeners: ((event: OutboxEvent) => void)[] = []
    await setup(okReply(), {listeners})
    click("#practice-start")
    listeners.forEach(l => l({type: "change", pending: 1, held: false}))
    listeners.forEach(l => l({type: "change", pending: 0, held: false}))
    vi.advanceTimersByTime(5000)
    expect(text("#practice-status")).toBe("Timer iniciado, 10:00")
  })

  it("marks the blocks that have an unsent fact", async () => {
    const listeners: ((event: OutboxEvent) => void)[] = []
    const store = new MemoryStore()
    await setup(okReply(), {listeners, store})
    await store.addFact({
      owner_id: "owner-1",
      attempts: 0,
      created_at: 0,
      fact: {id: "f", kind: "block_completed", date: "2026-12-08", weekday: 2, plan_id: "plan-1", block_id: "b1"},
    })
    listeners.forEach(l => l({type: "change", pending: 1, held: false}))
    await flush()
    expect(($("#practice-block-b1 .practice-pending-mark") as HTMLElement).hidden).toBe(false)
    expect(($("#practice-block-b2 .practice-pending-mark") as HTMLElement).hidden).toBe(true)
  })

  it("offers sign-in when sending is held and reports a refused fact", async () => {
    const listeners: ((event: OutboxEvent) => void)[] = []
    await setup(okReply(), {listeners})
    expect($("#practice-sign-in")!.hidden).toBe(true)
    listeners.forEach(l => l({type: "change", pending: 1, held: true}))
    expect($("#practice-sign-in")!.hidden).toBe(false)
    expect($("#practice-sign-in-link")!.getAttribute("href")).toBe("/")

    listeners.forEach(l => l({type: "rejected", fact: {id: "f", kind: "day_state", date: "2026-12-08", weekday: 2, plan_id: null}}))
    expect(text("#practice-alert")).toContain("não pôde ser salvo")
  })

  it("tells once that the device cannot store progress", async () => {
    await setup(okReply(), {unavailable: true})
    expect(text("#practice-alert")).toContain("não permite guardar o progresso")
  })
})

const COUNTS = {"1": 0, "2": 0, "3": 2, "4": 0, "5": 0, "6": 0, "7": 0}
const restReply = (overrides: Partial<Extract<LoadReply, {status: "ok"}>> = {}) =>
  okReply({rest_day: true, practiced_weekday: null, blocks: [], day_counts: COUNTS, ...overrides})
const dayOk = (blocks = BLOCKS.slice(0, 2)): DayReply => ({status: "ok", plan_id: "plan-1", practiced_weekday: 3, blocks})

describe("engine rest day", () => {
  it("lists the seven days and disables those without blocks", async () => {
    await setup(restReply())
    expect($("#practice-engine")!.dataset.view).toBe("rest")
    expect(document.querySelectorAll("#practice-rest-days button")).toHaveLength(7)
    expect($("#practice-rest-day-3")!.getAttribute("aria-disabled")).toBeNull()
    expect(text("#practice-rest-day-3")).toContain("2 blocos")
    expect($("#practice-rest-day-1")!.getAttribute("aria-disabled")).toBe("true")
    expect(text("#practice-rest-day-1")).toContain("sem blocos")
    expect($("#practice-rest-plan-link")).toBeNull()
  })

  it("does not ask the server for a disabled day", async () => {
    const {pushes} = await setup(restReply())
    click("#practice-rest-day-1")
    expect(pushes.map(p => p.event)).toEqual(["load"])
  })

  it("offers the plan when no day has blocks", async () => {
    await setup(restReply({day_counts: {}}))
    expect($("#practice-rest-plan-link")!.getAttribute("href")).toBe("/plan")
  })

  it("opens the chosen day with its name and a way back to the picker", async () => {
    const {pushes} = await setup(restReply(), {dayReply: dayOk()})
    click("#practice-rest-day-3")
    await flush()
    expect(pushes[1]).toEqual({event: "load_day", payload: {date: "2026-12-08", weekday: 3}})
    expect($("#practice-engine")!.dataset.view).toBe("session")
    expect(text("#practice-practicing")).toBe("Blocos de quarta-feira")

    click("#practice-choose-day")
    expect($("#practice-engine")!.dataset.view).toBe("rest")
    expect($("#practice-rest-days")).not.toBeNull()
  })

  it("explains that choosing needs a connection and sends nothing", async () => {
    const {pushes} = await setup(restReply(), {online: false})
    click("#practice-rest-day-3")
    expect($("#practice-rest-offline")).not.toBeNull()
    expect(pushes.map(p => p.event)).toEqual(["load"])
  })

  it("alerts when the chosen day turned out empty", async () => {
    await setup(restReply(), {dayReply: {status: "empty", message: "Dia sem blocos"}})
    click("#practice-rest-day-3")
    expect(text("#practice-alert")).toBe("Dia sem blocos")
    expect($("#practice-engine")!.dataset.view).toBe("rest")
  })

  it("keeps the header's way back on a rest day that was already practiced", async () => {
    await setup(restReply({practiced_weekday: 3, blocks: BLOCKS.slice(0, 2)}))
    expect($("#practice-choose-day")).not.toBeNull()
  })
})

describe("engine tools panel and summary on open", () => {
  it("lists a block's tools by name", async () => {
    await setup()
    expect(text("#practice-tools-list")).toContain("Metrônomo")
    expect($("#practice-tools-plan-link")).toBeNull()
  })

  it("points to the plan when the block has no tools", async () => {
    await setup()
    click("#practice-block-b2")
    expect($("#practice-tools-list")).toBeNull()
    expect($("#practice-tools-plan-link")!.getAttribute("href")).toBe("/plan")
  })

  it("opens straight on the summary when everything was completed, and restarting returns to the session", async () => {
    const saved = {
      focus_block_id: "b1",
      blocks: {b1: {remaining_ms: 0, completed: true}, b2: {remaining_ms: 0, completed: true}, b3: {remaining_ms: 0, completed: true}},
      counted_block_ids: ["b1", "b2", "b3"],
      saved_at: "2026-12-08T14:00:00.000Z",
    }
    const {facts} = await setup(okReply({state: saved}))
    expect($("#practice-engine")!.dataset.view).toBe("summary")
    expect($("#practice-summary-plan-link")).not.toBeNull()
    click("#practice-block-b3")
    click("#practice-restart")
    expect($("#practice-engine")!.dataset.view).toBe("session")
    expect(facts.some(f => f.kind === "block_restarted" && f.block_id === "b3")).toBe(true)
  })
})

describe("clip material", () => {
  const CLIP = {id: "c1", video_id: "dQw4w9WgXcQ", start_seconds: 135, end_seconds: 165, name: "Solo", loop: true}
  const withClips = () =>
    okReply({blocks: [{...BLOCKS[0]!, exercise_id: "e1", clips: [CLIP]}, BLOCKS[1]!, BLOCKS[2]!]})

  it("shows the section for a block with clips and hides it for one without", async () => {
    const fake = fakeFactory()
    await setup(withClips(), {clipAdapter: fake.factory})
    expect($("#practice-material")!.hidden).toBe(false)
    expect($("#practice-main #practice-material")).not.toBeNull()
    click("#practice-block-b2")
    expect($("#practice-material")!.hidden).toBe(true)
    click("#practice-block-b1")
    expect($("#practice-material")!.hidden).toBe(false)
  })

  it("timer start, pause and complete re-renders keep the player host and the iframe", async () => {
    const fake = fakeFactory()
    await setup(withClips(), {clipAdapter: fake.factory})
    await vi.advanceTimersByTimeAsync(100)
    const host = $("#practice-player")
    const material = $("#practice-material")
    click("#practice-start")
    await vi.advanceTimersByTimeAsync(2000)
    click("#practice-pause")
    click("#practice-start")
    expect($("#practice-player")).toBe(host)
    expect($("#practice-material")).toBe(material)
    expect(fake.adapters).toHaveLength(1)
    expect(fake.last().destroyed).toBe(false)
  })

  it("a block without clips never requests the player", async () => {
    const fake = fakeFactory()
    await setup(okReply(), {clipAdapter: fake.factory})
    await vi.advanceTimersByTimeAsync(100)
    expect($("#practice-material")!.hidden).toBe(true)
    expect(fake.adapters).toHaveLength(0)
  })

  it("focus changes send no server event", async () => {
    const fake = fakeFactory()
    const {pushes} = await setup(withClips(), {clipAdapter: fake.factory})
    const before = pushes.length
    click("#practice-block-b2")
    click("#practice-block-b1")
    expect(pushes).toHaveLength(before)
  })

  it("the summary hides the material", async () => {
    const fake = fakeFactory()
    await setup(withClips(), {clipAdapter: fake.factory})
    for (const id of ["b1", "b2", "b3"]) {
      click(`#practice-block-${id}`)
      click("#practice-complete")
    }
    expect($("#practice-engine")!.dataset.view).toBe("summary")
    expect($("#practice-material")!.hidden).toBe(true)
  })

  it("pagehide pauses a playing clip and destroy stops the player", async () => {
    const fake = fakeFactory()
    const {engine} = await setup(withClips(), {clipAdapter: fake.factory})
    await vi.advanceTimersByTimeAsync(100)
    click("#practice-player-play")
    expect($("#practice-player")!.dataset.status).toBe("playing")
    window.dispatchEvent(new Event("pagehide"))
    expect($("#practice-player")!.dataset.status).toBe("paused")
    engine.destroy()
    expect(fake.last().destroyed).toBe(true)
  })
})
