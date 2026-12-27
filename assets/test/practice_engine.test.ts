import {afterEach, beforeEach, describe, expect, it, vi} from "vitest"
import {recordFeatureUse} from "../js/feature_use"
import {PracticeAudio} from "../js/practice/audio"
import {Chime} from "../js/practice/chime"
import {Metronome} from "../js/practice/metronome"
import {MutePreference, WithTimerPreference} from "../js/practice/mute_preference"
import {Engine, type DayReply, type LoadReply} from "../js/practice/engine"
import type {OutboxEvent} from "../js/practice/outbox"
import {Recorder} from "../js/practice/recorder"
import {NoteReader} from "../js/practice/note_reader"
import {Tuner} from "../js/practice/tuner"
import {ExplainedFlag} from "../js/practice/tuner_explained"
import {FakeCapture} from "./support/fake_capture"
import {MemoryRecordingStore} from "../js/practice/recorder_store"
import {FakeMicrophone} from "./support/fake_microphone"
import {MemoryStorage} from "./support/memory_storage"
import {fakeFactory} from "./support/fake_video"
import {fakeAudioFactory} from "./support/fake_audio"
import {MemoryStore, type DayStateRecord, type Fact} from "../js/practice/store"

vi.mock("../js/feature_use", () => ({recordFeatureUse: vi.fn()}))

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
  audioAdapter?: ReturnType<typeof fakeAudioFactory>["factory"]
  metronome?: Metronome
  tuner?: Tuner
  noteReader?: NoteReader
  recorder?: Recorder
  animateSessionEnd?: boolean
}

async function setup(reply: LoadReply = okReply(), options: SetupOptions = {}) {
  document.body.innerHTML = `<div id="practice-status"></div><div id="practice-alert"></div><div id="practice-engine"></div>`
  const root = document.getElementById("practice-engine")!
  if (options.animateSessionEnd !== undefined) root.dataset.animateSessionEnd = String(options.animateSessionEnd)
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
      audioAdapter: options.audioAdapter,
      waveform: false,
      metronome: options.metronome,
      tuner: options.tuner,
      noteReader: options.noteReader,
      recorder: options.recorder,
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
  // One "frame" is 16 ms of the fake clock.
  vi.stubGlobal("requestAnimationFrame", (callback: FrameRequestCallback) => setTimeout(() => callback(performance.now()), 16))
})

afterEach(() => {
  vi.unstubAllGlobals()
  vi.useRealTimers()
})

describe("engine with several plans", () => {
  const plans = [
    {id: "pa", name: "Alpha <b>plan</b>"},
    {id: "pb", name: "Beta"},
  ]
  const multiBlocks = [
    {...BLOCKS[0], plan_id: "pa"},
    {...BLOCKS[1], plan_id: "pa"},
    {...BLOCKS[2], plan_id: "pb"},
  ]
  const multiReply = () => okReply({plan_id: null, plans, blocks: multiBlocks})

  it("renders one labelled group per plan with continuous numbers", async () => {
    await setup(multiReply())
    const groups = document.querySelectorAll("#practice-blocks section.practice-plan-group")
    expect(groups).toHaveLength(2)
    expect(groups[0].getAttribute("aria-label")).toBe("Blocos de Alpha <b>plan</b>")
    expect(groups[0].querySelector("h3")!.textContent).toBe("Alpha <b>plan</b>")
    expect(groups[0].querySelector("h3 b")).toBeNull()
    expect(groups[0].querySelectorAll(".practice-block-item")).toHaveLength(2)
    expect(groups[1].querySelectorAll(".practice-block-item")).toHaveLength(1)
    expect(text("#practice-block-b3 .practice-block-number")).toBe("3")
    expect(text("#practice-block-count")).toBe("3 blocos")
  })

  it("renders a single plan without a group heading", async () => {
    await setup(okReply({plans: [{id: "plan-1", name: "Only"}], blocks: BLOCKS.map(b => ({...b, plan_id: "plan-1"}))}))
    expect(document.querySelector(".practice-plan-group")).toBeNull()
    expect(document.querySelectorAll("#practice-blocks > li")).toHaveLength(3)
  })

  it("block facts carry the block's plan, day_state the contributing plan or null", async () => {
    const {facts} = await setup(multiReply())
    click("#practice-complete")
    click("#practice-block-b3")
    click("#practice-complete")
    const completed = facts.filter(f => f.kind === "block_completed")
    expect(completed.map(f => f.plan_id)).toEqual(["pa", "pb"])
    expect(facts.filter(f => f.kind === "day_state").every(f => f.plan_id === null)).toBe(true)
  })

  it("completing a combined session queues one session_completed with a null plan_id", async () => {
    const {facts} = await setup(multiReply())
    click("#practice-complete")
    click("#practice-complete")
    click("#practice-complete")
    expect($("#practice-engine")!.dataset.view).toBe("summary")
    const completions = facts.filter(f => f.kind === "session_completed")
    expect(completions).toHaveLength(1)
    expect(completions[0].plan_id).toBeNull()
    expect(completions[0].blocks).toHaveLength(3)
  })

  it("a one-plan reply completes with that plan_id", async () => {
    const {facts} = await setup()
    click("#practice-complete")
    click("#practice-complete")
    click("#practice-complete")
    expect(facts.find(f => f.kind === "session_completed")!.plan_id).toBe("plan-1")
  })
})

describe("engine rendering", () => {
  it("loads once with the device date and draws the header, list and focus area", async () => {
    const {pushes} = await setup()
    expect(pushes).toEqual([{event: "load", payload: {date: "2026-12-08", weekday: 2}}])
    expect($("#practice-engine")!.dataset.view).toBe("session")
    expect(text("#practice-day")).toBe("Terça-feira")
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
    expect(text("#practice-block-b1 .practice-block-meta")).toContain("Em andamento")
    expect($("#practice-block-b1")!.dataset.status).toBe("in_progress")
    expect(text("#practice-block-b2 .practice-block-meta")).toContain("Próximo")
  })

  it("keeps Em andamento on the focused block through start, pause and restart (#52)", async () => {
    await setup()
    click("#practice-start")
    vi.advanceTimersByTime(60_000)
    expect(text("#practice-block-b1 .practice-block-meta")).toContain("Em andamento")
    click("#practice-pause")
    expect(text("#practice-block-b1 .practice-block-meta")).toContain("Em andamento")
    click("#practice-restart")
    expect(text("#practice-block-b1 .practice-block-meta")).toContain("Em andamento")
    expect(text("#practice-block-b2 .practice-block-meta")).toContain("Próximo")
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

  function loadHarness(replies: LoadReply[] | null) {
    document.body.innerHTML = `<div id="practice-status"></div><div id="practice-alert"></div><div id="practice-engine"></div>`
    const pending: ((reply: LoadReply) => void)[] = []
    const engine = new Engine(
      $("#practice-engine")!,
      {push: (_e, _p, onReply) => (replies ? onReply(replies.shift()!) : pending.push(onReply as (reply: LoadReply) => void))},
      {store: new MemoryStore(), outbox: {enqueue: async () => undefined}, chime: new Chime({createContext: () => null}), ownerId: () => "o", unavailableNotice: async () => false},
    )
    engine.begin()
    return {engine, pending}
  }

  it("shows the failure block on retry, retries on its own and opens the session", async () => {
    loadHarness([{status: "retry"}, okReply()])
    expect($("#practice-load-failed")).not.toBeNull()
    expect($("#practice-load-retry")).not.toBeNull()
    await vi.advanceTimersByTimeAsync(1000)
    expect($("#practice-load-failed")).toBeNull()
    expect($("#practice-engine")!.dataset.view).toBe("session")
  })

  it("Try again loads now, cancelling the pending back-off", async () => {
    const replies: LoadReply[] = [{status: "retry"}, okReply()]
    loadHarness(replies)
    click("#practice-load-retry")
    await flush()
    expect($("#practice-engine")!.dataset.view).toBe("session")
    expect(replies).toHaveLength(0)
    await vi.advanceTimersByTimeAsync(60_000)
    expect($("#practice-load-failed")).toBeNull()
  })

  it("shows the skeleton only after 300 ms and never for a fast load", async () => {
    const {pending} = loadHarness(null)
    expect($("#practice-engine")!.getAttribute("aria-busy")).toBe("true")
    await vi.advanceTimersByTimeAsync(299)
    expect($("[data-skeleton]")).toBeNull()
    await vi.advanceTimersByTimeAsync(1)
    expect($("[data-skeleton]")).not.toBeNull()
    pending[0](okReply())
    await flush()
    expect($("[data-skeleton]")).toBeNull()
    expect($("#practice-engine")!.hasAttribute("aria-busy")).toBe(false)

    const fast = loadHarness(null)
    await vi.advanceTimersByTimeAsync(100)
    fast.pending[0](okReply())
    await vi.advanceTimersByTimeAsync(1000)
    expect($("[data-skeleton]")).toBeNull()
  })

  it("shows the failure block after 10 s without a reply", async () => {
    loadHarness(null)
    await vi.advanceTimersByTimeAsync(10_000)
    expect($("#practice-load-failed")).not.toBeNull()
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
    expect(text("#practice-timer")).toBe("09:00")
    expect(text("#practice-status")).toBe("Timer iniciado, 10:00")
    expect(text("#practice-block-b1 .practice-remaining")).toBe("09:00 restantes")

    click("#practice-pause")
    expect(text("#practice-status")).toBe("Timer pausado, 09:00 restantes")
    vi.advanceTimersByTime(30_000)
    expect(text("#practice-timer")).toBe("09:00")
    expect(facts.map(f => f.kind)).toEqual(["day_state", "day_state"])
  })

  it("selecting another block pauses the running timer and keeps its time", async () => {
    await setup()
    click("#practice-start")
    vi.advanceTimersByTime(120_000)
    click("#practice-block-b2")
    expect($("#practice-block-b2")!.getAttribute("aria-pressed")).toBe("true")
    expect(text("#practice-timer")).toBe("15:00")
    expect(text("#practice-block-b1 .practice-remaining")).toBe("08:00 restantes")
    vi.advanceTimersByTime(60_000)
    expect(text("#practice-block-b1 .practice-remaining")).toBe("08:00 restantes")
    expect(text("#practice-status")).toContain("Bloco selecionado: Acordes")
  })

  it("at zero inserts the notice empty, fills it on the next frame and never writes the alert", async () => {
    await setup()
    click("#practice-start")
    vi.advanceTimersByTime(10 * 60_000)
    expect($("#practice-zero")).not.toBeNull()
    expect($("#practice-zero")!.childNodes.length).toBe(0)
    await vi.advanceTimersByTimeAsync(20)
    expect(text("#practice-zero .notice-title")).toBe("Tempo esgotado.")
    expect(text("#practice-timer")).toBe("00:00")
    expect(text("#practice-alert")).toBe("")
    expect($("#practice-start")!.getAttribute("aria-disabled")).toBe("true")
    expect($("#practice-block-b1")!.closest("li")).not.toBeNull()
  })

  it("re-rendering at zero inserts the notice pre-filled; the flag resets on block change", async () => {
    await setup()
    click("#practice-start")
    vi.advanceTimersByTime(10 * 60_000)
    await vi.advanceTimersByTimeAsync(20)

    click("#practice-block-b2")
    expect($("#practice-zero")).toBeNull()
    click("#practice-block-b1")
    expect($("#practice-zero")!.childNodes.length).toBe(0)
    await vi.advanceTimersByTimeAsync(20)
    expect(text("#practice-zero .notice-title")).toBe("Tempo esgotado.")

    click("#practice-restart")
    expect($("#practice-zero")).toBeNull()
    expect(text("#practice-alert")).toBe("")
  })

  it("restart returns the timer to the full duration, paused", async () => {
    await setup()
    click("#practice-start")
    vi.advanceTimersByTime(10 * 60_000)
    await vi.advanceTimersByTimeAsync(20)
    click("#practice-zero-restart")
    expect($("#practice-zero")).toBeNull()
    expect(text("#practice-timer")).toBe("10:00")
    expect($("#practice-start")).not.toBeNull()
    expect(text("#practice-status")).toBe("Timer reiniciado, 10:00")
  })

  it("prev and next pause the running timer, keep its time and never wrap", async () => {
    await setup()
    click("#practice-start")
    vi.advanceTimersByTime(120_000)
    click("#practice-next")
    expect($("#practice-block-b2")!.getAttribute("aria-pressed")).toBe("true")
    expect(text("#practice-block-b1 .practice-remaining")).toBe("08:00 restantes")
    expect($("#practice-pause")).toBeNull()
    expect(document.activeElement?.id).toBe("practice-next")
    click("#practice-next")
    expect($("#practice-block-b3")!.getAttribute("aria-pressed")).toBe("true")
    // At the end the activated button is disabled, so focus goes to the heading.
    expect($("#practice-next")!.getAttribute("aria-disabled")).toBe("true")
    expect(document.activeElement?.id).toBe("practice-focus-heading")
    click("#practice-next")
    expect($("#practice-block-b3")!.getAttribute("aria-pressed")).toBe("true")
    click("#practice-prev")
    click("#practice-prev")
    expect($("#practice-block-b1")!.getAttribute("aria-pressed")).toBe("true")
    expect($("#practice-prev")!.getAttribute("aria-disabled")).toBe("true")
    expect(text("#practice-timer")).toBe("08:00")
    click("#practice-prev")
    expect($("#practice-block-b1")!.getAttribute("aria-pressed")).toBe("true")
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
    expect(text("#practice-day")).toBe("Terça-feira")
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
    expect(text("#practice-timer")).toBe("04:00")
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
    expect(text("#practice-timer")).toBe("02:00")
  })

  it("lays the newer mirror over the older server entries per block, so a reactivated plan's progress returns", async () => {
    const store = new MemoryStore()
    // The mirror is newer but was saved while the plan of b1 was inactive: it lacks b1.
    await store.putDayState(
      record({focus_block_id: "b2", blocks: {b2: {remaining_ms: 100_000, completed: false}, b3: {remaining_ms: 300_000, completed: false}}}),
    )
    const server = {
      focus_block_id: "b1",
      blocks: {b1: {remaining_ms: 0, completed: true}, b2: {remaining_ms: 800_000, completed: false}},
      counted_block_ids: [],
      saved_at: "2026-12-08T13:00:00.000Z",
    }
    await setup(okReply({state: server}), {store})
    expect($("#practice-block-b1")!.dataset.status).toBe("completed")
    expect($("#practice-block-b2")!.getAttribute("aria-pressed")).toBe("true")
    expect(text("#practice-timer")).toBe("01:40")
  })

  it("drops saved entries of blocks that are not in today's session", async () => {
    const store = new MemoryStore()
    await store.putDayState(record())
    const server = {
      focus_block_id: "gone",
      blocks: {gone: {remaining_ms: 0, completed: true}},
      counted_block_ids: [],
      saved_at: "2026-12-08T13:00:00.000Z",
    }
    await setup(okReply({state: server}), {store})
    expect($("#practice-block-gone")).toBeNull()
    expect(document.querySelectorAll("#practice-blocks .practice-block-item")).toHaveLength(3)
    expect($("#practice-block-b2")!.getAttribute("aria-pressed")).toBe("true")
  })

  it("restores a timer that was running paused, one second below its checkpoint", async () => {
    const store = new MemoryStore()
    await store.putDayState(record({running_since: 1}))
    await setup(okReply(), {store})
    expect(text("#practice-timer")).toBe("03:59")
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
    expect(text("#practice-sync")).toMatch(/^2 /)
    expect($("#practice-sync")!.classList.contains("offline-pending")).toBe(true)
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
    expect($("#practice-block-b1")!.closest("li")!.dataset.pending).toBe("true")
    expect($("#practice-block-b2")!.closest("li")!.dataset.pending).toBeUndefined()
    expect(text("#practice-block-b1 .pending-meta")).toContain("ainda não salvo")
  })

  it("offers sign-in when sending is held and reports a refused fact", async () => {
    const listeners: ((event: OutboxEvent) => void)[] = []
    await setup(okReply(), {listeners})
    expect($("#practice-sign-in")!.hidden).toBe(true)
    listeners.forEach(l => l({type: "change", pending: 1, held: true}))
    expect($("#practice-sign-in")!.hidden).toBe(false)
    expect($("#practice-sign-in-link")!.getAttribute("href")).toBe("/sign-in")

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
  it("shows no tab for a metronome block without tempos (nothing usable to show)", async () => {
    await setup()
    expect($("#practice-tool-wells")).toBeNull()
    expect($("#practice-tools-none")).not.toBeNull()
  })

  it("points to the plan when the block has no tools", async () => {
    await setup()
    click("#practice-block-b2")
    expect($("#practice-tool-wells")).toBeNull()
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
    expect($("#practice-summary")!.matches(".card.card-emphasis")).toBe(true)
    for (const id of ["practice-focus-slot", "practice-log-slot", "practice-tools-column", "practice-material"]) {
      expect(document.getElementById(id)!.hidden || document.getElementById(id)!.childElementCount === 0).toBe(true)
    }
    expect($("#practice-focus")).toBeNull()
    click("#practice-block-b3")
    click("#practice-restart")
    expect($("#practice-engine")!.dataset.view).toBe("session")
    expect($("#practice-focus")).not.toBeNull()
    expect($("#practice-summary")).toBeNull()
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

describe("metronome area (008)", () => {
  const METRO_BLOCKS = [
    {...BLOCKS[0], id: "m1", exercise_id: "ex-1", start_bpm: 90, target_bpm: 120},
    {...BLOCKS[1], id: "m2", tools: ["metronome", "tuner"], exercise_id: "ex-2", start_bpm: 60, target_bpm: 80},
    {...BLOCKS[2], id: "m3", tools: ["metronome"]}, // no tempos: 006 panel
    {...BLOCKS[2], id: "m4", exercise_id: "ex-4"},
  ]
  const metro = () => okReply({blocks: METRO_BLOCKS})

  it("renders only for blocks with the tool and both tempos, off on the first block", async () => {
    await setup(metro())
    expect($("#metronome")).not.toBeNull()
    expect($("#metronome-bpm")!.dataset.bpm).toBe("90")
    expect($("#metronome-toggle")!.hasAttribute("aria-pressed")).toBe(false)
    expect($("#metronome-state")).toBeNull()
    expect(text("#metronome-toggle")).toBe("Ligar metrônomo")
    expect($("#practice-engine")!.dataset.metronome).toBe("off")
    expect(text("#practice-tool-metronome h3")).toContain("Metrônomo")
    expect($("#practice-tool-tabs")).toBeNull()
    expect($("#practice-tool-wells #practice-tool-metronome #metronome")).not.toBeNull()
    expect($("#practice-tools-column #practice-material")).toBeNull()
    expect($("#practice-log-slot #tempo-log")).not.toBeNull()
    expect($("#practice-material")!.nextElementSibling!.id).toBe("practice-log-slot")
    expect(Array.from($("#practice-main")!.children).map(node => node.id)).toEqual([
      "practice-summary-slot",
      "practice-focus-slot",
      "practice-tools-column",
      "practice-material",
      "practice-log-slot",
    ])

    click("#practice-block-m3")
    expect($("#metronome")).toBeNull()
    expect($("#tempo-log")).toBeNull()
    expect($("#practice-tools-none")).not.toBeNull()
    click("#practice-block-m4")
    expect($("#metronome")).toBeNull()
    expect($("#practice-tools-none")).not.toBeNull()
  })

  it("shows only built tools, each in a well, metronome first; legacy and unknown tool values are ignored", async () => {
    await setup(metro())
    click("#practice-block-m2")
    expect($("#metronome")).not.toBeNull()
    expect($("#practice-tool-tabs")).toBeNull()
    expect($("#practice-tool-metronome")!.dataset.tool).toBe("metronome")
    expect(Array.from($("#practice-tool-wells")!.children).map(well => (well as HTMLElement).dataset.tool)).toEqual(["metronome", "tuner"])
    expect($("#tuner")).not.toBeNull()
    expect($("[data-tool=fretboard_scales]")).toBeNull()
    expect(document.body.textContent).not.toMatch(/em breve/i)
    expect($("#metronome-bpm")!.dataset.bpm).toBe("60")
  })

  it("steps the tempo, disabling a step at the limit", async () => {
    await setup(metro())
    click("#metronome-step-p5")
    expect($("#metronome-bpm")!.dataset.bpm).toBe("95")
    click("#metronome-step-m1")
    expect($("#metronome-bpm")!.dataset.bpm).toBe("94")
    for (let i = 0; i < 40; i++) click("#metronome-step-p5")
    expect($("#metronome-bpm")!.dataset.bpm).toBe("240")
    expect($("#metronome-step-p5")!.getAttribute("aria-disabled")).toBe("true")
    expect($("#metronome-step-p1")!.getAttribute("aria-disabled")).toBe("true")
    click("#metronome-step-p1")
    expect($("#metronome-bpm")!.dataset.bpm).toBe("240")
  })

  it("toggles on and off, the toggle text carrying the state", async () => {
    await setup(metro())
    click("#metronome-toggle")
    expect(text("#metronome-toggle")).toBe("Parar metrônomo")
    expect($("#practice-engine")!.dataset.metronome).toBe("on")
    click("#metronome-toggle")
    expect(text("#metronome-toggle")).toBe("Ligar metrônomo")
    expect($("#practice-engine")!.dataset.metronome).toBe("off")
  })

  it("keeps the signature and stops when focus moves to a block without the metronome", async () => {
    await setup(metro())
    const radio = $("#metronome-signature-6-8") as HTMLInputElement
    radio.checked = true
    radio.dispatchEvent(new Event("change", {bubbles: true}))
    expect(document.querySelectorAll("#metronome-indicator li")).toHaveLength(6)
    click("#metronome-toggle")
    click("#practice-block-m2")
    expect(($("#metronome-signature-6-8") as HTMLInputElement).checked).toBe(true)
    expect($("#practice-engine")!.dataset.metronome).toBe("on")
    click("#practice-block-m4")
    expect($("#practice-engine")!.dataset.metronome).toBe("off")
    click("#practice-block-m1")
    expect(text("#metronome-toggle")).toBe("Ligar metrônomo")
  })

  it("is independent of the timer", async () => {
    await setup(metro())
    click("#metronome-toggle")
    click("#practice-start")
    expect($("#practice-engine")!.dataset.metronome).toBe("on")
    click("#practice-pause")
    expect($("#practice-engine")!.dataset.metronome).toBe("on")
    click("#metronome-toggle")
    click("#practice-start")
    expect($("#practice-engine")!.dataset.metronome).toBe("off")
  })
})

describe("metronome blocked audio (008 US5)", () => {
  it("shows the polite message and publishes data-metronome-sound, then clears on stop", async () => {
    const audio = new PracticeAudio({createContext: () => null})
    const metronome = new Metronome({audio, frame: () => 1, cancelFrame: () => undefined})
    await setup(okReply({blocks: [{...BLOCKS[0], id: "m1", exercise_id: "ex-1", start_bpm: 90, target_bpm: 120}]}), {metronome})
    expect($("#practice-engine")!.dataset.metronomeSound).toBe("idle")
    expect($("#metronome-sound-message")!.getAttribute("role")).toBe("status")
    expect(text("#metronome-sound-message")).toBe("")
    click("#metronome-toggle")
    await flush()
    expect($("#practice-engine")!.dataset.metronomeSound).toBe("blocked")
    expect(text("#metronome-sound-message")).not.toBe("")
    expect($("#practice-engine")!.dataset.metronome).toBe("on")
    click("#metronome-toggle")
    expect($("#practice-engine")!.dataset.metronomeSound).toBe("idle")
    expect(text("#metronome-sound-message")).toBe("")
  })
})

describe("metronome speed trainer (052 US1)", () => {
  const TRAINER_BLOCKS = [
    {...BLOCKS[0], id: "m1", exercise_id: "ex-1", start_bpm: 60, target_bpm: 80},
    {...BLOCKS[1], id: "m2", tools: ["metronome"], exercise_id: "ex-2", start_bpm: 90, target_bpm: 120},
  ]

  /** A metronome on the blocked-sound visual clock that the test advances by hand. */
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

  const choose = (selector: string) => {
    const radio = $(selector) as HTMLInputElement
    radio.checked = true
    radio.dispatchEvent(new Event("change", {bubbles: true}))
  }
  const type = (selector: string, value: string) => {
    const input = $(selector) as HTMLInputElement
    input.value = value
    input.dispatchEvent(new Event("input", {bubbles: true}))
  }
  const bpm = () => $("#metronome-bpm")!.dataset.bpm

  it("opens in fixed mode with the form hidden and behaves as before (FR-001)", async () => {
    await setup(okReply({blocks: TRAINER_BLOCKS}))
    expect($("#practice-engine")!.dataset.metronomeMode).toBe("fixed")
    expect(($("#metronome-mode-fixed") as HTMLInputElement).checked).toBe(true)
    expect($("#metronome-trainer")!.hasAttribute("hidden")).toBe(true)
    click("#metronome-toggle")
    expect($("#practice-engine")!.dataset.metronome).toBe("on")
    expect(bpm()).toBe("60")
  })

  it("shows the form prefilled from the focused block's range when trainer is chosen (FR-004)", async () => {
    await setup(okReply({blocks: TRAINER_BLOCKS}))
    choose("#metronome-mode-trainer")
    expect($("#practice-engine")!.dataset.metronomeMode).toBe("trainer")
    expect($("#metronome-trainer")!.hasAttribute("hidden")).toBe(false)
    const values = ["start", "target", "increment", "bars"].map(field => ($(`#metronome-trainer-${field}`) as HTMLInputElement).value)
    expect(values).toEqual(["60", "80", "5", "4"])
    click("#practice-block-m2")
    expect(($("#metronome-trainer-start") as HTMLInputElement).value).toBe("90")
    expect(($("#metronome-trainer-target") as HTMLInputElement).value).toBe("120")
  })

  it("starts a run from the toggle with the draft's program, at the start tempo, and stops with it", async () => {
    const {metronome} = driven()
    const setProgram = vi.spyOn(metronome, "setProgram")
    await setup(okReply({blocks: TRAINER_BLOCKS}), {metronome})
    choose("#metronome-mode-trainer")
    type("#metronome-trainer-bars", "2")
    click("#metronome-toggle")
    await flush()
    expect($("#practice-engine")!.dataset.metronome).toBe("on")
    expect(text("#metronome-toggle")).toBe("Parar treino")
    const program = setProgram.mock.calls.at(-1)![0]!
    expect([0, 1, 2, 3, 4, 7, 8, 100].map(bar => program(bar))).toEqual([60, 60, 65, 65, 70, 75, 80, 80])
    expect(bpm()).toBe("60")
    click("#metronome-toggle")
    expect(metronome.on).toBe(false)
    expect($("#practice-engine")!.dataset.metronome).toBe("off")
    expect(bpm()).toBe("60")
  })

  it("follows the heard beats and begins again at the start tempo after a stop (US1-5)", async () => {
    const {metronome, advance} = driven()
    await setup(okReply({blocks: TRAINER_BLOCKS}), {metronome})
    choose("#metronome-mode-trainer")
    type("#metronome-trainer-bars", "1")
    click("#metronome-toggle")
    await flush()
    // Bar 0 plays at 60 bpm (1000 ms a beat); bar 1 starts after four beats at 65 bpm.
    advance(0)
    expect(bpm()).toBe("60")
    for (let i = 0; i < 4; i++) advance(1000)
    advance(1)
    expect(bpm()).toBe("65")
    expect(text("#tempo-log-add")).toContain("65")
    click("#metronome-toggle")
    expect(bpm()).toBe("65")
    click("#metronome-toggle")
    await flush()
    advance(0)
    expect(bpm()).toBe("60")
  })

  it("does not start when the draft is invalid (errors are shown by US4)", async () => {
    const {metronome} = driven()
    const setProgram = vi.spyOn(metronome, "setProgram")
    await setup(okReply({blocks: TRAINER_BLOCKS}), {metronome})
    choose("#metronome-mode-trainer")
    type("#metronome-trainer-target", "50")
    click("#metronome-toggle")
    await flush()
    expect(metronome.on).toBe(false)
    expect(setProgram).not.toHaveBeenCalled()
    expect($("#practice-engine")!.dataset.metronome).toBe("off")
  })

  it("keeps what the player typed across a run, whose settings are read-only while it plays (FR-021, #122)", async () => {
    const {metronome, advance} = driven()
    const setProgram = vi.spyOn(metronome, "setProgram")
    await setup(okReply({blocks: TRAINER_BLOCKS}), {metronome})
    choose("#metronome-mode-trainer")
    type("#metronome-trainer-increment", "10")
    click("#metronome-toggle")
    await flush()
    // During the run the fields give way to a summary of the settings it plays.
    expect($("#metronome-trainer-increment")).toBeNull()
    expect(text("#metronome-trainer-summary")).toBe("+10 bpm a cada 4 compassos")
    expect(text("#metronome-trainer-plan")).toBe("Até 80 bpm, mantendo no alvo")
    const program = setProgram.mock.calls.at(-1)![0]!
    advance(0)
    expect(setProgram).toHaveBeenCalledTimes(1)
    expect(program(4)).toBe(70)
    click("#metronome-toggle")
    expect(($("#metronome-trainer-increment") as HTMLInputElement).value).toBe("10")
  })

  it("Edit stops a run and brings the form back, focused on its first field (#122)", async () => {
    const {metronome} = driven()
    await setup(okReply({blocks: TRAINER_BLOCKS}), {metronome})
    choose("#metronome-mode-trainer")
    click("#metronome-toggle")
    await flush()
    expect($("#metronome-trainer-meter")).not.toBeNull()
    click("#metronome-trainer-edit")
    expect(metronome.on).toBe(false)
    expect($("#practice-engine")!.dataset.trainer).toBe("idle")
    expect($("#metronome-trainer-meter")).toBeNull()
    expect(document.activeElement?.id).toBe("metronome-trainer-start")
    expect(text("#metronome-toggle")).toBe("Iniciar treino")
  })

  it("choosing the trainer while the metronome plays starts the run at once (#122)", async () => {
    const {metronome} = driven()
    const setProgram = vi.spyOn(metronome, "setProgram")
    await setup(okReply({blocks: TRAINER_BLOCKS}), {metronome})
    click("#metronome-toggle")
    await flush()
    expect(metronome.on).toBe(true)
    choose("#metronome-mode-trainer")
    await flush()
    expect(setProgram).toHaveBeenCalledTimes(1)
    expect(metronome.on).toBe(true)
    expect($("#practice-engine")!.dataset.trainer).toBe("climbing")
    expect(bpm()).toBe("60")
  })
})

describe("metronome speed trainer progress and announcements (052 US2)", () => {
  const TRAINER_BLOCKS = [{...BLOCKS[0], id: "m1", exercise_id: "ex-1", start_bpm: 60, target_bpm: 80}]

  /** A metronome on the blocked-sound visual clock that the test advances by hand. */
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

  const choose = (selector: string) => {
    const radio = $(selector) as HTMLInputElement
    radio.checked = true
    radio.dispatchEvent(new Event("change", {bubbles: true}))
  }
  const type = (selector: string, value: string) => {
    const input = $(selector) as HTMLInputElement
    input.value = value
    input.dispatchEvent(new Event("input", {bubbles: true}))
  }
  const bpm = () => $("#metronome-bpm")!.dataset.bpm
  const status = () => text("#practice-status")

  async function startRun(fields: Record<string, string>) {
    const run = driven()
    await setup(okReply({blocks: TRAINER_BLOCKS}), {metronome: run.metronome})
    choose("#metronome-mode-trainer")
    for (const [field, value] of Object.entries(fields)) type(`#metronome-trainer-${field}`, value)
    click("#metronome-toggle")
    await flush()
    return run
  }

  /** Steps the presentation clock 50 ms at a time and returns every distinct status text seen. */
  function climb(advance: (ms: number) => void, until: () => boolean, limitMs = 300_000) {
    const seen: string[] = [status()]
    for (let elapsed = 0; elapsed < limitMs && !until(); elapsed += 50) {
      advance(50)
      if (status() !== seen.at(-1)) seen.push(status())
    }
    return seen
  }

  it("is idle outside a run and has no progress line", async () => {
    await setup(okReply({blocks: TRAINER_BLOCKS}))
    expect($("#practice-engine")!.dataset.trainer).toBe("idle")
    expect($("#practice-engine")!.dataset.trainerStep).toBeUndefined()
    expect($("#metronome-trainer-progress")!.hasAttribute("hidden")).toBe(true)
  })

  it("announces the start once and shows step 1 of 5 as climbing", async () => {
    const {advance} = await startRun({bars: "1"})
    advance(0)
    expect(status()).toBe("Treino de velocidade: 60→80 bpm, 5 etapas")
    expect($("#practice-engine")!.dataset.trainer).toBe("climbing")
    expect($("#practice-engine")!.dataset.trainerStep).toBe("1")
    expect($("#metronome-trainer-progress")!.hasAttribute("hidden")).toBe(false)
    expect(text("#metronome-trainer-progress")).toBe("60→80 bpm · Etapa 1 de 5")
  })

  it("shows 70 and 'Step 3 of 5' on the third step of 60→80, and announces it (US2-1)", async () => {
    const {advance} = await startRun({bars: "1"})
    climb(advance, () => text("#metronome-trainer-progress").includes("Etapa 3"))
    expect(bpm()).toBe("70")
    expect(text("#metronome-trainer-progress")).toBe("70→80 bpm · Etapa 3 de 5")
    expect(status()).toBe("70 bpm · etapa 3 de 5")
    expect($("#practice-engine")!.dataset.trainerStep).toBe("3")
  })

  it("changes the display and the announcement once per tempo change across a 20-step climb (SC-006, FR-015)", async () => {
    const {advance} = await startRun({target: "80", increment: "1", bars: "1"})
    const seen = climb(advance, () => $("#practice-engine")!.dataset.trainer === "holding")
    // Let the held target play a bar more: nothing is announced between or after the changes.
    const afterReached = status()
    for (let i = 0; i < 100; i++) advance(50)
    expect(status()).toBe(afterReached)
    // Started once, then 20 tempo changes: 19 steps and the last one "target reached".
    expect(seen).toHaveLength(1 + 20)
    expect(seen[0]).toBe("Treino de velocidade: 60→80 bpm, 21 etapas")
    expect(seen[1]).toBe("61 bpm · etapa 2 de 21")
    expect(seen.at(-1)).toBe("Alvo alcançado: 80 bpm")
    expect(seen.filter(message => message.startsWith("Alvo alcançado"))).toHaveLength(1)
  })

  it("shows 'target reached' while holding and keeps data-trainer on holding (US2-4)", async () => {
    const {advance} = await startRun({bars: "1"})
    climb(advance, () => $("#practice-engine")!.dataset.trainer === "holding")
    expect(bpm()).toBe("80")
    expect(text("#metronome-trainer-progress")).toBe("Alvo alcançado · mantendo")
    expect($("#practice-engine")!.dataset.trainerStep).toBe("5")
    expect(status()).toBe("Alvo alcançado: 80 bpm")
    // Bars at the held target are not new steps.
    for (let i = 0; i < 200; i++) advance(50)
    expect($("#practice-engine")!.dataset.trainer).toBe("holding")
    expect(status()).toBe("Alvo alcançado: 80 bpm")
  })

  it("never lets the pending manual tempo announcement talk over the trainer's", async () => {
    const {advance} = await startRun({bars: "1"})
    // A pending "Tempo N bpm" timer from before the run must not fire during it.
    click("#metronome-toggle")
    click("#metronome-step-p1")
    click("#metronome-toggle")
    await flush()
    advance(0)
    expect(status()).toContain("Treino de velocidade")
    vi.advanceTimersByTime(1000)
    expect(status()).toContain("Treino de velocidade")
  })

  it("clears the run attributes when the run stops", async () => {
    const {advance} = await startRun({bars: "1"})
    advance(0)
    click("#metronome-toggle")
    expect($("#practice-engine")!.dataset.trainer).toBe("idle")
    expect($("#practice-engine")!.dataset.trainerStep).toBeUndefined()
    expect($("#metronome-trainer-progress")!.hasAttribute("hidden")).toBe(true)
  })

  it("keeps the progress line through a redraw of the panel during the run", async () => {
    const {advance} = await startRun({bars: "1"})
    advance(0)
    choose("#metronome-signature-3-4")
    expect(text("#metronome-trainer-progress")).toBe("60→80 bpm · Etapa 1 de 5")
  })
})

describe("metronome speed trainer at the target (052 US3)", () => {
  const TRAINER_BLOCKS = [{...BLOCKS[0], id: "m1", exercise_id: "ex-1", start_bpm: 60, target_bpm: 80}]

  /** A metronome on the blocked-sound visual clock that the test advances by hand. */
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

  const choose = (selector: string) => {
    const radio = $(selector) as HTMLInputElement
    radio.checked = true
    radio.dispatchEvent(new Event("change", {bubbles: true}))
  }
  const type = (selector: string, value: string) => {
    const input = $(selector) as HTMLInputElement
    input.value = value
    input.dispatchEvent(new Event("input", {bubbles: true}))
  }
  const bpm = () => $("#metronome-bpm")!.dataset.bpm
  const status = () => text("#practice-status")

  async function startRun(atTarget: "hold" | "stop") {
    const run = driven()
    await setup(okReply({blocks: TRAINER_BLOCKS}), {metronome: run.metronome})
    choose("#metronome-mode-trainer")
    type("#metronome-trainer-bars", "1")
    choose(`#metronome-trainer-${atTarget}`)
    click("#metronome-toggle")
    await flush()
    return run
  }

  const play = (advance: (ms: number) => void, until: () => boolean, limitMs = 300_000) => {
    for (let elapsed = 0; elapsed < limitMs && !until(); elapsed += 50) advance(50)
  }

  it("defaults to holding at the target", async () => {
    await setup(okReply({blocks: TRAINER_BLOCKS}))
    choose("#metronome-mode-trainer")
    expect(($("#metronome-trainer-hold") as HTMLInputElement).checked).toBe(true)
  })

  it("keeps the end-of-run choice in the draft across a redraw", async () => {
    await setup(okReply({blocks: TRAINER_BLOCKS}))
    choose("#metronome-mode-trainer")
    choose("#metronome-trainer-stop")
    choose("#metronome-signature-3-4")
    expect(($("#metronome-trainer-stop") as HTMLInputElement).checked).toBe(true)
  })

  it("holds at the target and keeps playing with Hold (US3-1)", async () => {
    const {advance} = await startRun("hold")
    play(advance, () => $("#practice-engine")!.dataset.trainer === "holding")
    for (let i = 0; i < 400; i++) advance(50)
    expect($("#practice-engine")!.dataset.metronome).toBe("on")
    expect($("#practice-engine")!.dataset.trainer).toBe("holding")
    expect(bpm()).toBe("80")
  })

  it("stops after the target step with Stop, showing the target and announcing once (US3-2, FR-010, FR-024)", async () => {
    const {advance} = await startRun("stop")
    const seen = [status()]
    for (let elapsed = 0; elapsed < 300_000 && $("#practice-engine")!.dataset.metronome !== "off"; elapsed += 50) {
      advance(50)
      if (status() !== seen.at(-1)) seen.push(status())
    }
    for (let i = 0; i < 200; i++) {
      advance(50)
      if (status() !== seen.at(-1)) seen.push(status())
    }
    expect($("#practice-engine")!.dataset.metronome).toBe("off")
    expect($("#practice-engine")!.dataset.trainer).toBe("idle")
    expect($("#practice-engine")!.dataset.metronomeMode).toBe("trainer")
    expect(bpm()).toBe("80")
    expect(status()).toBe("Treino de velocidade concluído em 80 bpm")
    expect(seen.filter(message => message.startsWith("Treino de velocidade concluído"))).toHaveLength(1)
    expect(($("#metronome-mode-trainer") as HTMLInputElement).checked).toBe(true)
    expect($("#metronome-trainer-progress")!.hasAttribute("hidden")).toBe(true)
  })

  it("plays the whole target step before stopping (US3-2)", async () => {
    const {advance} = await startRun("stop")
    play(advance, () => $("#practice-engine")!.dataset.trainer === "holding")
    // The target step is one 4/4 bar at 80 bpm (3 s): still playing a little before it ends.
    advance(2000)
    expect($("#practice-engine")!.dataset.metronome).toBe("on")
    play(advance, () => $("#practice-engine")!.dataset.metronome === "off")
    expect($("#practice-engine")!.dataset.metronome).toBe("off")
  })

  it("starts again from the start tempo after a finished run (US3-2)", async () => {
    const {advance} = await startRun("stop")
    play(advance, () => $("#practice-engine")!.dataset.metronome === "off")
    click("#metronome-toggle")
    await flush()
    expect($("#practice-engine")!.dataset.metronome).toBe("on")
    expect(bpm()).toBe("60")
    expect($("#practice-engine")!.dataset.trainerStep).toBe("1")
  })
})

describe("metronome speed trainer safe settings and interruption (052 US4)", () => {
  const variations = [
    {label: "Position 5", signature: "4/4", measures: 1, tempo_hint: null, notes: [[1, 1, 5, null]]},
    {label: "Legato", signature: "4/4", measures: 1, tempo_hint: 96, notes: [[1, 1, 7, null]]},
  ]
  const TRAINER_BLOCKS = [
    {...BLOCKS[0], id: "m1", exercise_id: "ex-1", start_bpm: 60, target_bpm: 80, tablatures: variations},
    {...BLOCKS[1], id: "m2", tools: ["metronome"], exercise_id: "ex-2", start_bpm: 90, target_bpm: 120},
    {...BLOCKS[2], id: "m3", tools: [], exercise_id: "ex-3"},
  ]

  /** A metronome on the blocked-sound visual clock that the test advances by hand. */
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

  const choose = (selector: string) => {
    const radio = $(selector) as HTMLInputElement
    radio.checked = true
    radio.dispatchEvent(new Event("change", {bubbles: true}))
  }
  const type = (selector: string, value: string) => {
    const input = $(selector) as HTMLInputElement
    input.value = value
    input.dispatchEvent(new Event("input", {bubbles: true}))
  }
  const bpm = () => $("#metronome-bpm")!.dataset.bpm
  const status = () => text("#practice-status")
  const root = () => $("#practice-engine")!
  const value = (field: string) => ($(`#metronome-trainer-${field}`) as HTMLInputElement).value
  const ENDED = "Treino de velocidade encerrado"

  /** Every text the polite region takes from now on, in order (the region holds only the last one). */
  function recordStatus() {
    const messages: string[] = []
    const region = document.getElementById("practice-status")!
    const write = Object.getOwnPropertyDescriptor(Node.prototype, "textContent")!
    Object.defineProperty(region, "textContent", {
      configurable: true,
      get: () => write.get!.call(region),
      set: (value: string) => {
        messages.push(value)
        write.set!.call(region, value)
      },
    })
    return messages
  }

  /** Starts a 60→80, +5 every bar run and lets it reach the 65 bpm step. */
  async function climbing() {
    const run = driven()
    await setup(okReply({blocks: TRAINER_BLOCKS}), {metronome: run.metronome})
    choose("#metronome-mode-trainer")
    type("#metronome-trainer-bars", "1")
    click("#metronome-toggle")
    await flush()
    run.advance(0)
    for (let i = 0; i < 4; i++) run.advance(1000)
    run.advance(1)
    expect(bpm()).toBe("65")
    return run
  }

  describe("invalid settings", () => {
    it("refuses to start, shows every error, focuses the first invalid field and alerts (FR-005, SC-004, US4-1, US4-2)", async () => {
      const {metronome} = driven()
      const setProgram = vi.spyOn(metronome, "setProgram")
      const start = vi.spyOn(metronome, "start")
      await setup(okReply({blocks: TRAINER_BLOCKS}), {metronome})
      choose("#metronome-mode-trainer")
      type("#metronome-trainer-target", "50")
      type("#metronome-trainer-increment", "abc")
      type("#metronome-trainer-bars", "65")
      click("#metronome-toggle")
      await flush()
      expect(metronome.on).toBe(false)
      expect(start).not.toHaveBeenCalled()
      expect(setProgram).not.toHaveBeenCalled()
      expect(root().dataset.metronome).toBe("off")
      expect(root().dataset.trainer).toBe("idle")
      expect(text("#metronome-trainer-target-error")).toContain("O alvo deve ser maior")
      expect(text("#metronome-trainer-increment-error")).toContain("número inteiro")
      expect(text("#metronome-trainer-bars-error")).toContain("1 a 64")
      expect($("#metronome-trainer-start-error")).toBeNull()
      expect($("#metronome-trainer-target")!.getAttribute("aria-invalid")).toBe("true")
      expect(document.activeElement?.id).toBe("metronome-trainer-target")
      expect(text("#practice-alert")).toBe("O treino de velocidade não começou. Corrija os campos destacados.")
      // Nothing is silently corrected.
      expect([value("start"), value("target"), value("increment"), value("bars")]).toEqual(["60", "50", "abc", "65"])
    })

    it("refuses a BPM outside the range and clears the error on the next valid input", async () => {
      await setup(okReply({blocks: TRAINER_BLOCKS}))
      choose("#metronome-mode-trainer")
      type("#metronome-trainer-start", "300")
      click("#metronome-toggle")
      await flush()
      expect(text("#metronome-trainer-start-error")).toContain("40 a 240")
      expect(document.activeElement?.id).toBe("metronome-trainer-start")
      type("#metronome-trainer-start", "30")
      expect($("#metronome-trainer-start-error")).not.toBeNull()
      type("#metronome-trainer-start", "70")
      expect($("#metronome-trainer-start-error")).toBeNull()
      expect($("#metronome-trainer-start")!.hasAttribute("aria-invalid")).toBe(false)
      expect($("#metronome-trainer-start")!.hasAttribute("aria-describedby")).toBe(false)
      expect(value("start")).toBe("70")
    })

    it("keeps the errors through a redraw and starts once the draft is valid", async () => {
      const {metronome} = driven()
      await setup(okReply({blocks: TRAINER_BLOCKS}), {metronome})
      choose("#metronome-mode-trainer")
      type("#metronome-trainer-target", "50")
      click("#metronome-toggle")
      await flush()
      choose("#metronome-signature-3-4")
      expect($("#metronome-trainer-target-error")).not.toBeNull()
      type("#metronome-trainer-target", "80")
      expect($("#metronome-trainer-target-error")).toBeNull()
      click("#metronome-toggle")
      await flush()
      expect(metronome.on).toBe(true)
      expect(root().dataset.trainer).toBe("climbing")
    })
  })

  describe("interruption", () => {
    it("a tempo step ends the run, keeps the chosen tempo and announces the end before the tempo (FR-012, SC-005, US4-3)", async () => {
      const {metronome} = await climbing()
      click("#metronome-step-p5")
      expect(status()).toBe(ENDED)
      expect(root().dataset.trainer).toBe("idle")
      expect(root().dataset.trainerStep).toBeUndefined()
      expect(metronome.on).toBe(true)
      expect(bpm()).toBe("70")
      vi.advanceTimersByTime(1000)
      expect(status()).toBe("Andamento 70 bpm")
    })

    it("tap tempo ends the run at the tapped tempo (FR-012)", async () => {
      const {metronome} = await climbing()
      click("#metronome-tap")
      vi.advanceTimersByTime(500)
      click("#metronome-tap")
      expect(status()).toBe(ENDED)
      expect(root().dataset.trainer).toBe("idle")
      expect(metronome.on).toBe(true)
      expect(bpm()).toBe("120")
    })

    it("a program that has ended no longer moves the tempo", async () => {
      const {advance} = await climbing()
      click("#metronome-step-m1")
      expect(bpm()).toBe("64")
      for (let i = 0; i < 40; i++) advance(1000)
      expect(bpm()).toBe("64")
      expect(root().dataset.trainer).toBe("idle")
    })

    it("switching to Fixed keeps playing at the heard tempo and hides the form (FR-013, US4-4)", async () => {
      const {metronome, advance} = await climbing()
      choose("#metronome-mode-fixed")
      expect(status()).toBe(ENDED)
      expect(root().dataset.metronomeMode).toBe("fixed")
      expect(root().dataset.trainer).toBe("idle")
      expect($("#metronome-trainer")!.hasAttribute("hidden")).toBe(true)
      expect(metronome.on).toBe(true)
      for (let i = 0; i < 40; i++) advance(1000)
      expect(bpm()).toBe("65")
    })

    it("stopping ends the run, announces it and keeps the heard tempo (FR-011)", async () => {
      const {metronome} = await climbing()
      click("#metronome-toggle")
      expect(metronome.on).toBe(false)
      expect(status()).toBe(ENDED)
      expect(root().dataset.trainer).toBe("idle")
      expect(bpm()).toBe("65")
    })

    it("stopping a fixed metronome announces nothing about the trainer", async () => {
      await setup(okReply({blocks: TRAINER_BLOCKS}))
      click("#metronome-toggle")
      click("#metronome-toggle")
      expect(status()).not.toBe(ENDED)
    })

    it("moving focus to another block ends the run, opens at that block's tempo and prefills the form (FR-025, US4-5)", async () => {
      const {metronome} = await climbing()
      const messages = recordStatus()
      click("#practice-block-m2")
      await flush()
      expect(messages[0]).toBe(ENDED)
      expect(root().dataset.trainer).toBe("idle")
      expect(metronome.on).toBe(true)
      expect(bpm()).toBe("90")
      expect([value("start"), value("target"), value("increment"), value("bars")]).toEqual(["90", "120", "5", "4"])
    })

    it("moving focus to a block without a metronome ends the run and stops the clicks", async () => {
      const {metronome} = await climbing()
      const messages = recordStatus()
      click("#practice-block-m3")
      await flush()
      expect(metronome.on).toBe(false)
      expect(root().dataset.trainer).toBe("idle")
      expect(messages[0]).toBe(ENDED)
    })

    it("choosing another tablature variation ends the run at the variation's tempo and prefills the form (FR-025)", async () => {
      const {metronome} = await climbing()
      const messages = recordStatus()
      $("#practice-tablature-tab-1")!.click()
      await flush()
      expect(messages).toEqual([ENDED, "Andamento 96 bpm"])
      expect(root().dataset.trainer).toBe("idle")
      expect(metronome.on).toBe(true)
      expect(bpm()).toBe("96")
      expect([value("start"), value("target")]).toEqual(["60", "80"])
    })

    it("a time signature change does not end the run", async () => {
      const {advance} = await climbing()
      choose("#metronome-signature-3-4")
      expect(root().dataset.trainer).toBe("climbing")
      expect(status()).not.toBe(ENDED)
      for (let i = 0; i < 20; i++) advance(1000)
      expect(Number(bpm())).toBeGreaterThan(65)
    })
  })
})

describe("metronome speed trainer sound rules (052 US5)", () => {
  const TRAINER_BLOCKS = [{...BLOCKS[0], id: "m1", exercise_id: "ex-1", start_bpm: 60, target_bpm: 80}]

  /** A fake audio context on a clock the test advances by hand; `blocked` keeps it suspended until `release`. */
  class Context {
    currentTime = 10
    destination = {}
    state: string
    perf = 5000
    readonly clicks: number[] = []
    readonly bus: {value: number; when: number}[] = []
    private readonly listeners = new Set<() => void>()
    constructor(blocked: boolean) {
      this.state = blocked ? "suspended" : "running"
    }
    async resume() {
      if (this.state !== "running") await new Promise(() => undefined)
    }
    getOutputTimestamp() {
      return {contextTime: this.currentTime, performanceTime: this.perf}
    }
    addEventListener(_type: "statechange", cb: () => void) {
      this.listeners.add(cb)
    }
    removeEventListener(_type: "statechange", cb: () => void) {
      this.listeners.delete(cb)
    }
    release() {
      this.state = "running"
      for (const cb of this.listeners) cb()
    }
    createOscillator() {
      const osc = {
        frequency: {value: 0},
        type: "",
        onended: null as (() => void) | null,
        connect: () => undefined,
        disconnect: () => undefined,
        start: (when = 0) => void this.clicks.push(when),
        stop: () => undefined,
      }
      return osc
    }
    createGain() {
      const bus = this.bus
      return {
        gain: {setValueAtTime: (value: number, when: number) => void bus.push({value, when}), linearRampToValueAtTime: () => undefined},
        connect: () => undefined,
        disconnect: () => undefined,
      }
    }
  }

  function driven(blocked: boolean) {
    const ctx = new Context(blocked)
    let driver: (() => void) | null = null
    let frames: ((now: number) => void)[] = []
    const audio = new PracticeAudio({createContext: () => ctx})
    const metronome = new Metronome({
      audio,
      driver: {every: (_ms, fn) => ((driver = fn), () => (driver = null))},
      hidden: () => false,
      onVisibility: () => () => undefined,
      frame: cb => frames.push(cb),
      cancelFrame: () => undefined,
      visualNow: () => ctx.perf,
    })
    /** Moves the audio clock and the presentation clock together, then ticks and paints. */
    const advance = (ms: number) => {
      ctx.currentTime += ms / 1000
      ctx.perf += ms
      driver?.()
      const due = frames
      frames = []
      for (const frame of due) frame(ctx.perf)
    }
    return {ctx, metronome, advance}
  }

  const choose = (selector: string) => {
    const radio = $(selector) as HTMLInputElement
    radio.checked = true
    radio.dispatchEvent(new Event("change", {bubbles: true}))
  }
  const type = (selector: string, value: string) => {
    const input = $(selector) as HTMLInputElement
    input.value = value
    input.dispatchEvent(new Event("input", {bubbles: true}))
  }
  const root = () => $("#practice-engine")!
  const bpm = () => $("#metronome-bpm")!.dataset.bpm
  const status = () => text("#practice-status")

  async function startRun(run: ReturnType<typeof driven>, muted: boolean) {
    await setup(okReply({blocks: TRAINER_BLOCKS}), {metronome: run.metronome})
    if (muted) run.metronome.setMuted("media", true)
    choose("#metronome-mode-trainer")
    type("#metronome-trainer-bars", "1")
    click("#metronome-toggle")
    // A context that stays suspended gives up after the 1 s unlock timeout.
    await vi.advanceTimersByTimeAsync(1100)
  }

  /** Steps 50 ms at a time and returns every distinct status text seen. */
  function climb(advance: (ms: number) => void, until: () => boolean, limitMs = 300_000) {
    const seen: string[] = [status()]
    for (let elapsed = 0; elapsed < limitMs && !until(); elapsed += 50) {
      advance(50)
      if (status() !== seen.at(-1)) seen.push(status())
    }
    return seen
  }

  it("keeps stepping and announcing while muted, with the same clicks scheduled (US5-1, FR-015, FR-018)", async () => {
    const muted = driven(false)
    await startRun(muted, true)
    expect(muted.metronome.muted).toBe(true)
    const seen = climb(muted.advance, () => root().dataset.trainer === "holding")
    expect(root().dataset.trainer).toBe("holding")
    expect(bpm()).toBe("80")
    expect(seen).toEqual([
      "Treino de velocidade: 60→80 bpm, 5 etapas",
      "65 bpm · etapa 2 de 5",
      "70 bpm · etapa 3 de 5",
      "75 bpm · etapa 4 de 5",
      "Alvo alcançado: 80 bpm",
    ])
    // The click bus (the first gain written) is silent from the start; the clicks are scheduled all the same.
    expect(muted.ctx.bus[0]?.value).toBe(0)
    expect(muted.ctx.clicks.length).toBeGreaterThan(16)

    const audible = driven(false)
    await startRun(audible, false)
    climb(audible.advance, () => root().dataset.trainer === "holding")
    expect(audible.ctx.bus[0]?.value).toBe(1)
    const horizon = Math.min(muted.ctx.clicks.length, audible.ctx.clicks.length)
    expect(muted.ctx.clicks.slice(0, horizon)).toEqual(audible.ctx.clicks.slice(0, horizon))
  })

  it("shows the blocked state and still follows the steps on the visual clock (US5-2, FR-018)", async () => {
    const run = driven(true)
    await startRun(run, false)
    expect(root().dataset.metronomeSound).toBe("blocked")
    expect(text("#metronome-sound-message")).not.toBe("")
    const seen = climb(run.advance, () => root().dataset.trainer === "holding")
    expect(run.ctx.clicks).toHaveLength(0)
    expect(seen).toHaveLength(5)
    expect(bpm()).toBe("80")
    expect(root().dataset.metronomeSound).toBe("blocked")
    expect(root().dataset.metronome).toBe("on")
  })

  it("continues at the same step and tempo when audio later starts running (US5-2)", async () => {
    const run = driven(true)
    await startRun(run, false)
    climb(run.advance, () => text("#metronome-trainer-progress").includes("Etapa 3"))
    const announced = status()
    expect(announced).toBe("70 bpm · etapa 3 de 5")
    expect(bpm()).toBe("70")

    run.ctx.release()
    expect(root().dataset.metronomeSound).toBe("running")
    expect(text("#metronome-sound-message")).toBe("")
    // The run was not reset to step 1: no new "started" message, same tempo, same step.
    expect(root().dataset.trainer).toBe("climbing")
    expect(root().dataset.trainerStep).toBe("3")
    expect(bpm()).toBe("70")
    expect(status()).toBe(announced)

    const seen = climb(run.advance, () => root().dataset.trainer === "holding")
    expect(seen.slice(1)).toEqual(["75 bpm · etapa 4 de 5", "Alvo alcançado: 80 bpm"])
    expect(run.ctx.clicks.length).toBeGreaterThan(0)
    expect(bpm()).toBe("80")
  })
})

describe("metronome opening tempo (008 US2)", () => {
  const BLOCKS_US2 = [
    {...BLOCKS[0], id: "m1", exercise_id: "ex-1", start_bpm: 90, target_bpm: 120},
    {...BLOCKS[1], id: "m2", tools: ["metronome"], exercise_id: "ex-1", start_bpm: 70, target_bpm: 100},
    {...BLOCKS[1], id: "m3", tools: ["metronome"], exercise_id: "ex-2", start_bpm: 60, target_bpm: 80},
    {...BLOCKS[2], id: "m4", exercise_id: "ex-4"},
  ]
  const entry = (id: string, exercise_id: string, bpm: number, logged_at: string) => ({id, exercise_id, exercise_name: "x", bpm, logged_at})
  const reply = () =>
    okReply({blocks: BLOCKS_US2, tempo_entries: [entry("e1", "ex-1", 85, "2026-12-01T12:00:00Z"), entry("e2", "ex-1", 92, "2026-12-05T12:00:00Z")]})

  it("opens at the last clean tempo of the exercise, with origin and target", async () => {
    await setup(reply())
    expect($("#metronome-bpm")!.dataset.bpm).toBe("92")
    expect(text("#metronome-origin")).toContain("último andamento limpo")
    expect(text("#metronome-target")).toContain("120")
  })

  it("uses the block's starting tempo when the exercise has no entries", async () => {
    await setup(reply())
    click("#practice-block-m3")
    expect($("#metronome-bpm")!.dataset.bpm).toBe("60")
    expect(text("#metronome-origin")).toContain("Andamento inicial")
    expect(text("#metronome-target")).toContain("80")
  })

  it("uses the entry logged from another block of the same exercise", async () => {
    await setup(reply())
    click("#practice-block-m2")
    expect($("#metronome-bpm")!.dataset.bpm).toBe("92")
  })

  it("re-derives on every focus change but keeps an adjusted tempo while focused", async () => {
    await setup(reply())
    click("#metronome-step-p5")
    expect($("#metronome-bpm")!.dataset.bpm).toBe("97")
    click("#practice-start")
    click("#practice-pause")
    expect($("#metronome-bpm")!.dataset.bpm).toBe("97")
    click("#practice-block-m3")
    click("#practice-block-m1")
    expect($("#metronome-bpm")!.dataset.bpm).toBe("92")
  })

  it("keeps playing between metronome blocks and stops on one without it", async () => {
    await setup(reply())
    click("#metronome-toggle")
    click("#practice-block-m3")
    expect($("#practice-engine")!.dataset.metronome).toBe("on")
    click("#practice-block-m4")
    expect($("#practice-engine")!.dataset.metronome).toBe("off")
    click("#practice-block-m1")
    expect(text("#metronome-toggle")).toBe("Ligar metrônomo")
  })

  it("uses a tempo above the target as logged", async () => {
    await setup(okReply({blocks: BLOCKS_US2, tempo_entries: [entry("e3", "ex-1", 130, "2026-12-05T12:00:00Z")]}))
    expect($("#metronome-bpm")!.dataset.bpm).toBe("130")
  })
})

describe("clean tempo log (008 US3)", () => {
  const BLOCKS_US3 = [
    {...BLOCKS[0], id: "m1", exercise_id: "ex-1", exercise_name: "Escala", start_bpm: 80, target_bpm: 120},
    {...BLOCKS[1], id: "m2", tools: ["metronome"], exercise_id: "ex-1", exercise_name: "Escala", start_bpm: 80, target_bpm: 120},
  ]
  const entry = (id: string, bpm: number, logged_at: string) => ({id, exercise_id: "ex-1", exercise_name: "Escala", bpm, logged_at})

  const open = (entries: ReturnType<typeof entry>[] = []) => setup(okReply({blocks: BLOCKS_US3, tempo_entries: entries}))
  const ids = () => [...document.querySelectorAll("#tempo-log-list > li")].map(li => li.id)
  const press = async () => {
    click("#tempo-log-add")
    await vi.advanceTimersByTimeAsync(1100)
  }

  it("shows the empty state and the add button with the current tempo", async () => {
    await open()
    expect($("#tempo-log-empty")).not.toBeNull()
    expect(text("#tempo-log-add")).toContain("80")
    click("#metronome-step-p5")
    expect(text("#tempo-log-add")).toContain("85")
  })

  it("logs at once, enqueues tempo_logged with an offset timestamp, and lists pending", async () => {
    const {facts} = await open()
    click("#tempo-log-add")
    expect(ids()).toHaveLength(1)
    expect($("#tempo-log-empty")).toBeNull()
    expect(text("#practice-status")).toContain("80")
    const fact = facts.at(-1)!
    expect(fact.kind).toBe("tempo_logged")
    expect(fact.entry).toMatchObject({exercise_id: "ex-1", exercise_name: "Escala", bpm: 80})
    expect(fact.entry!.logged_at).toMatch(/^2026-12-08T12:00:00\.000-03:00$/)
    const token = document.querySelector("#tempo-log-list .tempo-token") as HTMLElement
    expect(token.dataset.pending).toBe("true")
    expect(token.querySelector(".pending-meta")?.textContent).toContain("ainda não salvo")
  })

  it("ignores a second press within one second", async () => {
    const {facts} = await open()
    click("#tempo-log-add")
    click("#tempo-log-add")
    expect(facts.filter(f => f.kind === "tempo_logged")).toHaveLength(1)
    await vi.advanceTimersByTimeAsync(1100)
    click("#tempo-log-add")
    expect(ids()).toHaveLength(2)
  })

  it("lists the exercise's history oldest to newest, including other blocks", async () => {
    await open([entry("e2", 90, "2026-12-05T12:00:00Z"), entry("e1", 85, "2026-12-01T12:00:00Z")])
    expect(ids()).toEqual(["tempo-entry-e1", "tempo-entry-e2"])
    await press()
    expect(ids()).toEqual(["tempo-entry-e1", "tempo-entry-e2", expect.stringMatching(/^tempo-entry-/)])
  })

  it("deletes at once, announces, moves focus and calls withdraw", async () => {
    document.body.innerHTML = ""
    const {facts} = await open([entry("e1", 80, "2026-12-01T12:00:00Z"), entry("e2", 85, "2026-12-02T12:00:00Z"), entry("e3", 90, "2026-12-03T12:00:00Z")])
    click("#tempo-entry-delete-e2")
    expect(ids()).toEqual(["tempo-entry-e1", "tempo-entry-e3"])
    expect(document.activeElement?.id).toBe("tempo-entry-delete-e3")
    expect(text("#practice-status")).toContain("85")
    expect(facts.at(-1)).toMatchObject({kind: "tempo_deleted", entry: {id: "e2"}})
    click("#tempo-entry-delete-e3")
    expect(document.activeElement?.id).toBe("tempo-entry-delete-e1")
    click("#tempo-entry-delete-e1")
    expect(document.activeElement?.id).toBe("tempo-log-add")
    expect($("#tempo-log-empty")).not.toBeNull()
  })

  describe("save indicator", () => {
    const state = () => $("#tempo-log-save-indicator [data-state]")?.getAttribute("data-state")
    const fact = (kind = "tempo_logged") => ({id: "f1", kind, date: "2026-12-08", weekday: 2, plan_id: null}) as Fact
    const emit = (listeners: ((event: OutboxEvent) => void)[], event: OutboxEvent) => listeners.forEach(l => l(event))
    const opened = async () => {
      const listeners: ((event: OutboxEvent) => void)[] = []
      const view = await setup(okReply({blocks: BLOCKS_US3, tempo_entries: []}), {listeners})
      return {...view, listeners}
    }

    it("sits right after the add button and is empty at first", async () => {
      await opened()
      expect($("#tempo-log-add + #tempo-log-save-indicator")).not.toBeNull()
      expect(state()).toBeUndefined()
    })

    it("goes Saving, then Saved once the last tempo fact is sent, then clears after 3 s", async () => {
      const {listeners} = await opened()
      emit(listeners, {type: "sending", fact: fact()})
      expect(state()).toBe("saving")
      emit(listeners, {type: "outcome", fact: fact(), outcome: "sent"})
      emit(listeners, {type: "change", pending: 0, ownerPending: 0, held: false})
      expect(state()).toBe("saved")
      await vi.advanceTimersByTimeAsync(3000)
      expect(state()).toBeUndefined()
    })

    it("ignores facts that are not tempo facts", async () => {
      const {listeners} = await opened()
      emit(listeners, {type: "sending", fact: fact("block_completed")})
      expect(state()).toBeUndefined()
    })

    it("shows Not saved on a retry while online and Try again resends", async () => {
      const retryNow = vi.fn()
      document.body.innerHTML = ""
      const listeners: ((event: OutboxEvent) => void)[] = []
      document.body.innerHTML = `<div id="practice-status"></div><div id="practice-alert"></div><div id="practice-engine"></div>`
      const engine = new Engine(
        $("#practice-engine")!,
        {push: (_e, _p, onReply) => onReply(okReply({blocks: BLOCKS_US3, tempo_entries: []}))},
        {
          store: new MemoryStore(),
          outbox: {enqueue: async () => undefined, retryNow, subscribe: l => (listeners.push(l), () => undefined)},
          unavailableNotice: async () => false,
          chime: new Chime({createContext: () => null}),
          timeZone: "America/Sao_Paulo",
          ownerId: () => "owner-1",
        },
      )
      engine.begin()
      await flush()
      emit(listeners, {type: "sending", fact: fact()})
      emit(listeners, {type: "outcome", fact: fact(), outcome: "retry"})
      expect(state()).toBe("not-saved")
      await vi.advanceTimersByTimeAsync(10_000)
      expect(state()).toBe("not-saved")
      click("#tempo-log-save-retry")
      expect(retryNow).toHaveBeenCalled()
    })

    it("clears on held and dropped, and never shows Not saved while offline", async () => {
      const {listeners} = await opened()
      emit(listeners, {type: "sending", fact: fact()})
      emit(listeners, {type: "outcome", fact: fact(), outcome: "held"})
      expect(state()).toBeUndefined()
      emit(listeners, {type: "sending", fact: fact()})
      emit(listeners, {type: "outcome", fact: fact(), outcome: "dropped"})
      expect(state()).toBeUndefined()

      document.body.innerHTML = ""
      const offline: ((event: OutboxEvent) => void)[] = []
      await setup(okReply({blocks: BLOCKS_US3, tempo_entries: []}), {listeners: offline, online: false})
      emit(offline, {type: "sending", fact: fact()})
      emit(offline, {type: "outcome", fact: fact(), outcome: "retry"})
      expect(state()).not.toBe("not-saved")
    })

    it("survives the log section being redrawn", async () => {
      const {listeners} = await opened()
      emit(listeners, {type: "sending", fact: fact()})
      click("#metronome-step-p5")
      expect(state()).toBe("saving")
    })
  })

  it("heading carries the plural count", async () => {
    await open([entry("e1", 80, "2026-12-01T12:00:00Z")])
    expect(text("#tempo-log-heading")).toContain("1 registro")
    await press()
    expect(text("#tempo-log-heading")).toContain("2 registros")
  })

  it("lists the day's tempos in the summary, or says none", async () => {
    await open([entry("e1", 80, "2026-12-08T12:00:00Z"), entry("e0", 70, "2026-12-01T12:00:00Z")])
    click("#practice-complete")
    click("#practice-block-m2")
    click("#practice-complete")
    expect($("#practice-engine")!.dataset.view).toBe("summary")
    expect($("#practice-summary-tempos-count")).not.toBeNull()
    expect(document.querySelectorAll("#practice-summary-tempos-list li")).toHaveLength(1)
  })

  it("says none were logged when the day has no entries", async () => {
    await open([entry("e0", 70, "2026-12-01T12:00:00Z")])
    click("#practice-complete")
    click("#practice-block-m2")
    click("#practice-complete")
    expect($("#practice-summary-no-tempos")).not.toBeNull()
    expect($("#practice-summary-tempos-list")).toBeNull()
  })
})

describe("mute while a clip plays (008)", () => {
  const CLIP = {id: "c1", video_id: "dQw4w9WgXcQ", start_seconds: 135, end_seconds: 165, name: "Solo", loop: false}
  const blocks = () =>
    okReply({
      blocks: [
        {...BLOCKS[0]!, id: "m1", exercise_id: "ex-1", start_bpm: 90, target_bpm: 120, clips: [CLIP]},
        {...BLOCKS[0]!, id: "m2", exercise_id: "ex-2", start_bpm: 60, target_bpm: 80, clips: [CLIP]},
        BLOCKS[2]!,
      ],
    })

  async function open(preference: boolean) {
    localStorage.clear()
    if (preference) localStorage.setItem(MutePreference.key("owner-1"), "1")
    const metronome = new Metronome({audio: new PracticeAudio({createContext: () => null})})
    const calls: boolean[] = []
    const real = metronome.setMuted.bind(metronome)
    metronome.setMuted = (reason, muted) => (calls.push(muted), real(reason, muted))
    const fake = fakeFactory()
    const env = await setup(blocks(), {clipAdapter: fake.factory, metronome})
    await vi.advanceTimersByTimeAsync(100)
    return {...env, metronome, calls, fake}
  }

  it("shows the switch off by default and never mutes", async () => {
    const {metronome} = await open(false)
    expect($("#metronome-mute-video")!.classList.contains("chip")).toBe(true)
    expect($("#metronome-mute-video")!.getAttribute("aria-pressed")).toBe("false")
    click("#practice-player-play")
    expect($("#practice-player")!.dataset.status).toBe("playing")
    expect(metronome.muted).toBe(false)
  })

  it("mutes while the clip plays and clears on pause", async () => {
    const {metronome} = await open(true)
    expect($("#metronome-mute-video")!.getAttribute("aria-pressed")).toBe("true")
    click("#practice-player-play")
    expect(metronome.muted).toBe(true)
    click("#practice-player-play")
    expect($("#practice-player")!.dataset.status).toBe("paused")
    expect(metronome.muted).toBe(false)
  })

  it("toggling the switch persists the preference and applies at once", async () => {
    const {metronome} = await open(false)
    click("#metronome-mute-video")
    expect(localStorage.getItem(MutePreference.key("owner-1"))).toBe("1")
    expect($("#metronome-mute-video")!.getAttribute("aria-pressed")).toBe("true")
    click("#practice-player-play")
    expect(metronome.muted).toBe(true)
    click("#metronome-mute-video")
    expect(metronome.muted).toBe(false)
    expect(localStorage.getItem(MutePreference.key("owner-1"))).toBe("0")
  })

  it("clears the mute when the block changes", async () => {
    const {metronome} = await open(true)
    click("#practice-player-play")
    expect(metronome.muted).toBe(true)
    click("#practice-block-m2")
    expect(metronome.muted).toBe(false)
  })
})

describe("mute while audio plays (025)", () => {
  const CLIP = {id: "c1", video_id: "dQw4w9WgXcQ", start_seconds: 135, end_seconds: 165, name: "Solo", loop: false}
  const AUDIO = {
    id: "a1", url: "https://site.com/track.mp3", start_seconds: 10, end_seconds: 20,
    name: "Backing A", kind: "backing", domain: "site.com",
  }
  const blocks = () =>
    okReply({
      blocks: [
        {...BLOCKS[0]!, id: "m1", exercise_id: "ex-1", start_bpm: 90, target_bpm: 120, clips: [CLIP], audio: [AUDIO]},
        {...BLOCKS[0]!, id: "m2", exercise_id: "ex-2", start_bpm: 60, target_bpm: 80, audio: [{...AUDIO, id: "a2"}]},
        BLOCKS[2]!,
      ],
    } as never)

  async function open(preference: boolean, audioOptions = {}) {
    localStorage.clear()
    if (preference) localStorage.setItem(MutePreference.key("owner-1"), "1")
    const metronome = new Metronome({audio: new PracticeAudio({createContext: () => null})})
    const fake = fakeFactory()
    const audioFake = fakeAudioFactory(audioOptions)
    const env = await setup(blocks(), {clipAdapter: fake.factory, audioAdapter: audioFake.factory, metronome})
    await vi.advanceTimersByTimeAsync(100)
    return {...env, metronome, fake, audioFake}
  }

  const playAudio = async () => {
    click("#practice-audio-play")
    await vi.advanceTimersByTimeAsync(500)
  }

  it("lists the block's audio with the first item selected and nothing requested", async () => {
    const {audioFake} = await open(true)
    expect($("#practice-audio-item-a1")).not.toBeNull()
    expect($("#practice-audio-select-a1")!.getAttribute("aria-current")).toBe("true")
    expect(audioFake.instances).toHaveLength(0)
  })

  it("never mutes with the preference off", async () => {
    const {metronome} = await open(false)
    await playAudio()
    expect($("#practice-audio-player")!.dataset.status).toBe("playing")
    expect(metronome.muted).toBe(false)
  })

  it("mutes while audio plays and clears within 1 s of a pause", async () => {
    const {metronome} = await open(true)
    await playAudio()
    expect(metronome.muted).toBe(true)
    expect($("#practice-root, #practice-engine")!.dataset.metronomeMuted).toBe("true")
    click("#practice-audio-play")
    expect(metronome.muted).toBe(false)
  })

  it("clears the mute within 1 s of the interval ending", async () => {
    const {metronome} = await open(true)
    await playAudio()
    await vi.advanceTimersByTimeAsync(11_000)
    expect($("#practice-audio-player")!.dataset.status).toBe("finished")
    expect(metronome.muted).toBe(false)
  })

  it("clears the mute when the audio fails", async () => {
    const {metronome} = await open(true, {playingAfterMs: Infinity})
    click("#practice-audio-play")
    await vi.advanceTimersByTimeAsync(11_000)
    expect($("#practice-audio-player")!.dataset.status).toBe("failed")
    expect(metronome.muted).toBe(false)
  })

  it("clears the mute when the block changes and stops the audio", async () => {
    const {metronome, audioFake} = await open(true)
    await playAudio()
    expect(metronome.muted).toBe(true)
    click("#practice-block-m2")
    expect(metronome.muted).toBe(false)
    expect(audioFake.instances[0]!.destroyed).toBe(true)
  })

  it("stays muted while either medium plays (video + audio combined)", async () => {
    const {metronome} = await open(true)
    click("#practice-player-play")
    expect(metronome.muted).toBe(true)
    await playAudio()
    // Starting the audio paused the clip; the metronome stays muted by the audio.
    expect($("#practice-player")!.dataset.status).toBe("paused")
    expect(metronome.muted).toBe(true)
    click("#practice-player-play")
    expect($("#practice-audio-player")!.dataset.status).toBe("paused")
    expect(metronome.muted).toBe(true)
    click("#practice-player-play")
    expect(metronome.muted).toBe(false)
  })
})

describe("fretboard as session material (022, 041)", () => {
  const cfg = (change: Record<string, unknown> = {}) => ({
    mode: "scale", root: 0, scale: "major", chord: "major", chord_root: 0, extras: [], highlights: [0],
    strings: [true, true, true, true, true, true], label: "interval", mirrored: false, tuning: "standard", ...change,
  })
  const reply = (fretboard: unknown, extra: Record<string, unknown> = {}) =>
    okReply({
      blocks: [
        {...BLOCKS[0], id: "f1", tools: [], exercise_id: "ex-1", fretboard},
        {...BLOCKS[1], id: "f2", tools: [], exercise_id: "ex-2", fretboard: null, ...extra},
        {...BLOCKS[2], id: "f3", tools: []},
      ],
    } as never)

  it("draws the whole-neck diagram in the material card with no tool on", async () => {
    const {pushes} = await setup(reply(cfg()))
    expect($("#practice-material")!.hidden).toBe(false)
    expect($("#practice-material-fretboard-heading")!.hidden).toBe(true)
    expect($("#practice-fretboard-host #practice-fretboard")!.getAttribute("role")).toBe("img")
    expect($("#practice-fretboard-legend")).not.toBeNull()
    expect(text("#practice-fretboard-frets")).toContain("0–17")
    expect($("[data-tool=fretboard_scales]")).toBeNull()

    click("#practice-block-f2")
    click("#practice-block-f1")
    expect(pushes.filter(p => p.event !== "load")).toEqual([])
  })

  it("crops to the marked frets for chord C major on string 1 only", async () => {
    await setup(reply(cfg({mode: "chord", strings: [true, false, false, false, false, false]})))
    expect(text("#practice-fretboard-frets")).toContain("0–15")
  })

  const region = (kind: string, from: number, to: number, extra: Record<string, unknown> = {}) => ({
    kind, from, to, shape: "E", position: 1, ...extra,
  })

  it("crops the session to the stored fret range", async () => {
    await setup(reply(cfg({region: region("frets", 5, 8)})))
    expect(text("#practice-fretboard-frets")).toContain("5–9")
  })

  it("keeps the window inside the neck for a range at the far end", async () => {
    await setup(reply(cfg({region: region("frets", 15, 16)})))
    expect(text("#practice-fretboard-frets")).toContain("13–17")
  })

  it("widens a range at the nut to five frets", async () => {
    await setup(reply(cfg({region: region("frets", 0, 0)})))
    expect(text("#practice-fretboard-frets")).toContain("0–4")
  })

  it("shows no fretboard block when the region holds no notes", async () => {
    await setup(reply(cfg({mode: "chord", strings: [true, false, false, false, false, false], region: region("frets", 1, 1)})))
    expect($("#practice-fretboard")).toBeNull()
    expect($("#practice-fretboard-empty")).toBeNull()
    expect($("#practice-fretboard-host")!.hidden).toBe(true)
  })

  it("draws the whole neck when the payload has no region", async () => {
    await setup(reply(cfg()))
    expect(text("#practice-fretboard-frets")).toContain("0–17")
  })

  it("shows no fretboard block, notice or edit link for Blank", async () => {
    await setup(reply(cfg()))
    click("#practice-block-f2")
    expect($("#practice-fretboard")).toBeNull()
    expect($("#practice-fretboard-empty")).toBeNull()
    expect($("#practice-fretboard-edit")).toBeNull()
  })

  it("draws a manual drawing with its name caption, and nothing when it has no marks", async () => {
    const manual = (marks: unknown[]) => cfg({mode: "manual", name: "My lick", marks, region: undefined})
    await setup(reply(manual([{string: 1, fret: 5, type: "root"}, {string: 2, fret: 7, type: "note"}])))
    expect(text("#practice-fretboard-name")).toMatch(/^My lick · 2 not/)
  })

  it("shows no fretboard block for a manual drawing without marks", async () => {
    await setup(reply(cfg({mode: "manual", name: "Empty", marks: []})))
    expect($("#practice-fretboard")).toBeNull()
    expect($("#practice-fretboard-host")!.hidden).toBe(true)
  })

  it("shows no fretboard block when every string is off", async () => {
    await setup(reply(cfg({strings: [false, false, false, false, false, false]})))
    expect($("#practice-fretboard")).toBeNull()
  })

  it("a render error leaves no block and the timer keeps working", async () => {
    await setup(reply({mode: "bogus", scale: "nope"}))
    expect($("#practice-fretboard")).toBeNull()
    click("#practice-start")
    vi.advanceTimersByTime(5_000)
    expect(text("#practice-timer")).toBe("09:55")
  })
})

describe("session-end mark (026)", () => {
  const finish = () => {
    click("#practice-complete")
    click("#practice-complete")
    click("#practice-complete")
  }

  beforeEach(() => window.sessionStorage.clear())

  it("plays the short logo animation above the summary heading once", async () => {
    vi.stubGlobal("matchMedia", () => ({matches: false, addEventListener: () => {}}))
    ;(window as unknown as Record<string, unknown>).matchMedia = globalThis.matchMedia
    await setup(okReply(), {animateSessionEnd: true})
    finish()
    const mark = $("#practice-summary-mark")
    expect(mark).not.toBeNull()
    expect(mark!.getAttribute("aria-hidden")).toBe("true")
    expect(mark!.nextElementSibling?.id).toBe("practice-summary-heading")
    expect(document.activeElement?.id).toBe("practice-summary-heading")
    // A redraw keeps the same element, so the animation is not restarted.
    click("#practice-summary-heading")
    expect($("#practice-summary-mark")).toBe(mark)
  })

  it("does not replay when the summary is shown again in the same browser session", async () => {
    await setup(okReply(), {animateSessionEnd: true})
    finish()
    expect($("#practice-summary-mark")).not.toBeNull()
    await setup(okReply(), {animateSessionEnd: true})
    finish()
    expect($("#practice-summary-mark")).toBeNull()
  })

  it("stays off when the account's preference is off", async () => {
    await setup(okReply(), {animateSessionEnd: false})
    finish()
    expect($("#practice-summary-heading")).not.toBeNull()
    expect($("#practice-summary-mark")).toBeNull()
  })

  it("adds nothing under reduced motion", async () => {
    vi.stubGlobal("matchMedia", () => ({matches: true, addEventListener: () => {}}))
    ;(window as unknown as Record<string, unknown>).matchMedia = globalThis.matchMedia
    await setup(okReply(), {animateSessionEnd: true})
    finish()
    expect($("#practice-summary-heading")).not.toBeNull()
    expect($("#practice-summary-mark")).toBeNull()
  })
})

describe("tuner lifecycle (US2)", () => {
  const TUNER_BLOCKS = [
    {...BLOCKS[0], id: "t1", tools: ["tuner"], tuning: "drop_d"},
    {...BLOCKS[1], id: "t2", tools: ["tuner"]},
    {...BLOCKS[2], id: "t3", tools: []},
  ]

  function tunerSetup(flag = false) {
    const mic = new FakeMicrophone()
    const storage = new MemoryStorage(flag ? {"fretmonk:tuner:explained": "1"} : {})
    const tuner = new Tuner({microphone: mic.factory, storage, frame: cb => cb()})
    return {mic, storage, tuner}
  }

  it("shows the explanation first and asks for no microphone until Allow is pressed", async () => {
    const {mic, storage, tuner} = tunerSetup()
    await setup(okReply({blocks: TUNER_BLOCKS}), {tuner})
    expect($("#tuner")!.dataset.phase).toBe("explain")
    expect($("#tuner-allow")).not.toBeNull()
    expect(mic.calls).toBe(0)
    click("#tuner-allow")
    expect(storage.getItem("fretmonk:tuner:explained")).toBe("1")
    expect(mic.calls).toBe(1)
    await flush()
    expect($("#tuner")!.dataset.phase).toBe("listening")
    expect(document.activeElement!.id).toBe("tuner-stop")
  })

  it("shows only Start tuner once the explanation was seen", async () => {
    const {mic, tuner} = tunerSetup(true)
    await setup(okReply({blocks: TUNER_BLOCKS}), {tuner})
    expect($("#tuner")!.dataset.phase).toBe("start")
    expect($("#tuner-allow")).toBeNull()
    expect(mic.calls).toBe(0)
  })

  it("Stop moves focus to Start tuner", async () => {
    const {mic, tuner} = tunerSetup(true)
    await setup(okReply({blocks: TUNER_BLOCKS}), {tuner})
    click("#tuner-start")
    await flush()
    click("#tuner-stop")
    expect(mic.open).toBe(false)
    expect(document.activeElement!.id).toBe("tuner-start")
  })

  it("a block change releases the microphone and applies the tuning of the new block", async () => {
    const {mic, tuner} = tunerSetup(true)
    await setup(okReply({blocks: TUNER_BLOCKS}), {tuner})
    expect(tuner.viewState().tuning).toBe("drop_d")
    click("#tuner-start")
    await flush()
    expect(mic.open).toBe(true)
    click("#practice-block-t2")
    expect(mic.open).toBe(false)
    expect(tuner.viewState().phase).toBe("start")
    expect(tuner.viewState().tuning).toBe("standard")
  })

  it("pagehide and destroy release the microphone", async () => {
    const {mic, tuner} = tunerSetup(true)
    const {engine} = await setup(okReply({blocks: TUNER_BLOCKS}), {tuner})
    click("#tuner-start")
    await flush()
    window.dispatchEvent(new Event("pagehide"))
    expect(mic.open).toBe(false)
    click("#tuner-start")
    await flush()
    expect(mic.open).toBe(true)
    engine.destroy()
    expect(mic.open).toBe(false)
  })
})

describe("tuner failures and ambient sound (US4)", () => {
  const BLOCKS_T = [{...BLOCKS[0], id: "m1", tools: ["metronome", "tuner"], exercise_id: "ex-1", start_bpm: 60, target_bpm: 80}, BLOCKS[2]]

  function tunerSetup(options: ConstructorParameters<typeof FakeMicrophone>[0] = {}) {
    const mic = new FakeMicrophone(options)
    const storage = new MemoryStorage({"fretmonk:tuner:explained": "1"})
    const tuner = new Tuner({microphone: mic.factory, storage, frame: cb => cb()})
    const metronome = new Metronome({audio: new PracticeAudio({createContext: () => null})})
    return {mic, tuner, metronome}
  }

  it("an error shows the alert and moves focus to Try again, which reopens the microphone", async () => {
    const {mic, tuner, metronome} = tunerSetup({reject: "denied"})
    await setup(okReply({blocks: BLOCKS_T}), {tuner, metronome})
    click("#tuner-start")
    await flush()
    expect($("#tuner")!.dataset.phase).toBe("error")
    expect($("#tuner-error")!.getAttribute("role")).toBe("alert")
    expect(document.activeElement!.id).toBe("tuner-retry")
    mic.reject = undefined
    click("#tuner-retry")
    await flush()
    expect(mic.calls).toBe(2)
    expect($("#tuner")!.dataset.phase).toBe("listening")
    expect(document.activeElement!.id).toBe("tuner-stop")
  })

  it("the metronome and the timer keep working after an error", async () => {
    const {tuner, metronome} = tunerSetup({reject: "missing"})
    await setup(okReply({blocks: BLOCKS_T}), {tuner, metronome})
    click("#tuner-start")
    await flush()
    click("#metronome-toggle")
    expect(metronome.on).toBe(true)
    expect($("#practice-timer")).not.toBeNull()
  })

  it("a disconnected microphone shows the notice in the start state", async () => {
    const {mic, tuner, metronome} = tunerSetup()
    await setup(okReply({blocks: BLOCKS_T}), {tuner, metronome})
    click("#tuner-start")
    await flush()
    mic.end()
    expect($("#tuner")!.dataset.phase).toBe("start")
    expect($("#tuner-disconnected")).not.toBeNull()
  })

  it("the ambient notice follows the metronome while listening", async () => {
    const {tuner, metronome} = tunerSetup()
    await setup(okReply({blocks: BLOCKS_T}), {tuner, metronome})
    click("#tuner-start")
    await flush()
    expect($("#tuner-ambient")).toBeNull()
    click("#metronome-toggle")
    expect(tuner.viewState().ambient).toBe(true)
    expect($("#tuner-ambient")).not.toBeNull()
    click("#metronome-toggle")
    expect(tuner.viewState().ambient).toBe(false)
    expect($("#tuner-ambient")).toBeNull()
  })
})

describe("recorder microphone permission (US2)", () => {
  const BLOCKS_BOTH = [{...BLOCKS[0], id: "r1", exercise_id: "ex-1", tools: ["tuner", "recorder"]}]

  function shared(flag = false) {
    const storage = new MemoryStorage(flag ? {"fretmonk:tuner:explained": "1"} : {})
    const explained = new ExplainedFlag(storage)
    const mic = new FakeMicrophone()
    const capture = new FakeCapture()
    const tuner = new Tuner({microphone: mic.factory, explained, frame: cb => cb()})
    const recorder = new Recorder({capture: capture.factory, store: async () => new MemoryRecordingStore(), explained})
    return {storage, mic, capture, tuner, recorder}
  }

  it("shows the explanation and opens no microphone until Allow is pressed", async () => {
    const {storage, capture, tuner, recorder} = shared()
    await setup(okReply({blocks: BLOCKS_BOTH}), {tuner, recorder})
    expect($("#recorder")!.dataset.phase).toBe("explain")
    expect(capture.calls).toBe(0)
    click("#recorder-allow")
    expect(storage.getItem("fretmonk:tuner:explained")).toBe("1")
    expect(capture.calls).toBe(1)
  })

  it("hides the recorder's explanation when the tuner's Allow is pressed", async () => {
    const {capture, tuner, recorder} = shared()
    await setup(okReply({blocks: BLOCKS_BOTH}), {tuner, recorder})
    click("#tuner-allow")
    await flush()
    expect($("#recorder")!.dataset.phase).toBe("ready")
    expect($("#recorder-allow")).toBeNull()
    expect(capture.calls).toBe(0)
  })
})

describe("recorder and tuner arbitrate the microphone (US6)", () => {
  const CLIP = {id: "c1", video_id: "dQw4w9WgXcQ", start_seconds: 135, end_seconds: 165, name: "Solo", loop: false}
  const AUDIO = {id: "a1", url: "https://site.com/track.mp3", start_seconds: 10, end_seconds: 20, name: "Backing A", kind: "backing", domain: "site.com"}
  const BLOCKS_ALL = [
    {...BLOCKS[0], id: "r1", exercise_id: "ex-1", start_bpm: 90, target_bpm: 120, tools: ["metronome", "tuner", "recorder"], clips: [CLIP], audio: [AUDIO]},
  ]

  async function open() {
    // The suite's fake requestAnimationFrame is a timeout, so the metronome's visual needs its pair.
    vi.stubGlobal("cancelAnimationFrame", (id: number) => clearTimeout(id))
    const explained = new ExplainedFlag(new MemoryStorage({"fretmonk:tuner:explained": "1"}))
    const mic = new FakeMicrophone()
    const capture = new FakeCapture()
    const tuner = new Tuner({microphone: mic.factory, explained, frame: cb => cb()})
    const recorder = new Recorder({capture: capture.factory, store: async () => new MemoryRecordingStore(), explained})
    const fake = fakeFactory()
    const audioFake = fakeAudioFactory()
    const env = await setup(okReply({blocks: BLOCKS_ALL} as never), {tuner, recorder, clipAdapter: fake.factory, audioAdapter: audioFake.factory})
    await vi.advanceTimersByTimeAsync(100)
    return {...env, tuner, recorder, capture, mic}
  }

  it("starting the recorder stops a listening tuner", async () => {
    const {tuner, capture} = await open()
    click("#tuner-start")
    await flush()
    expect(tuner.viewState().phase).toBe("listening")
    click("#recorder-start")
    await flush()
    expect(capture.calls).toBe(1)
    expect(tuner.viewState().phase).not.toBe("listening")
  })

  it("starting the tuner interrupts a recording into review", async () => {
    const {tuner, recorder, capture} = await open()
    click("#recorder-start")
    await flush()
    capture.started()
    expect(recorder.viewState().phase).toBe("recording")
    click("#tuner-start")
    await flush()
    expect(recorder.viewState().phase).toBe("review")
    expect(capture.open).toBe(false)
    expect(tuner.viewState().phase).toBe("listening")
  })

  it("starting a recording pauses the clip and the audio player", async () => {
    const {capture} = await open()
    click("#practice-player-play")
    expect($("#practice-player")!.dataset.status).toBe("playing")
    click("#recorder-start")
    await flush()
    expect($("#practice-player")!.dataset.status).toBe("paused")
    capture.started()
    click("#recorder-stop")
    await flush()
    click("#practice-audio-play")
    await vi.advanceTimersByTimeAsync(500)
    expect($("#practice-audio-player")!.dataset.status).toBe("playing")
    click("#recorder-discard")
    click("#recorder-start")
    await flush()
    expect($("#practice-audio-player")!.dataset.status).toBe("paused")
  })

  it("the metronome keeps running during a recording and the notice follows it", async () => {
    const {capture} = await open()
    click("#metronome-toggle")
    expect($("#practice-engine")!.dataset.metronome).toBe("on")
    click("#recorder-start")
    await flush()
    capture.started()
    expect($("#practice-engine")!.dataset.metronome).toBe("on")
    expect($("#recorder-metronome-notice")).not.toBeNull()
    click("#metronome-toggle")
    expect($("#recorder-metronome-notice")).toBeNull()
  })

  it("a refused microphone shows the cause, focuses Try again, and Try again records", async () => {
    const {capture} = await open()
    capture.reject = "denied"
    click("#recorder-start")
    await flush()
    expect($("#recorder-error")!.dataset.cause).toBe("denied")
    expect(document.activeElement?.id).toBe("recorder-retry")
    capture.reject = undefined
    click("#recorder-retry")
    await flush()
    capture.started()
    expect($("#recorder")!.dataset.phase).toBe("recording")
  })
})

describe("note reader lifecycle (101 US1)", () => {
  const READER_BLOCKS = [
    {...BLOCKS[0], id: "n1", tools: ["note_reader"], tuning: "half_step_down"},
    {...BLOCKS[1], id: "n2", tools: ["note_reader"], tuning: "drop_d"},
    {...BLOCKS[2], id: "n3", tools: ["note_reader"]},
    {...BLOCKS[0], id: "n4", tools: []},
  ]

  function readerSetup() {
    const mic = new FakeMicrophone()
    const noteReader = new NoteReader({microphone: mic.factory, storage: new MemoryStorage({"fretmonk:tuner:explained": "1"}), frame: cb => cb()})
    return {mic, noteReader}
  }

  it("shows the well only for a block with the tool, with Start and no microphone yet", async () => {
    const {mic, noteReader} = readerSetup()
    await setup(okReply({blocks: READER_BLOCKS}), {noteReader})
    expect($("#practice-tool-note_reader")).not.toBeNull()
    expect($("#note-reader")!.dataset.phase).toBe("start")
    expect($("#note-reader-start")).not.toBeNull()
    expect(mic.calls).toBe(0)
    click("#practice-block-n4")
    expect($("#practice-tool-note_reader")).toBeNull()
  })

  it("Start listens and moves focus to Stop; Stop releases and moves focus to Start", async () => {
    const {mic, noteReader} = readerSetup()
    await setup(okReply({blocks: READER_BLOCKS}), {noteReader})
    click("#note-reader-start")
    expect(mic.calls).toBe(1)
    await flush()
    expect($("#note-reader")!.dataset.phase).toBe("listening")
    expect(document.activeElement!.id).toBe("note-reader-stop")
    click("#note-reader-stop")
    expect(mic.open).toBe(false)
    expect($("#note-reader")!.dataset.phase).toBe("start")
    expect(document.activeElement!.id).toBe("note-reader-start")
  })

  it("names notes in the spelling of the block's tuning", async () => {
    const {noteReader} = readerSetup()
    await setup(okReply({blocks: READER_BLOCKS}), {noteReader})
    // half-step down → flats
    expect(noteReader.viewState().spelling).toBe("flat")
    click("#practice-block-n2") // drop D → sharps
    expect(noteReader.viewState().spelling).toBe("sharp")
    click("#practice-block-n3") // no tuning → standard → sharps
    expect(noteReader.viewState().spelling).toBe("sharp")
    click("#practice-block-n1")
    expect(noteReader.viewState().spelling).toBe("flat")
  })

  it("a block change releases the microphone", async () => {
    const {mic, noteReader} = readerSetup()
    await setup(okReply({blocks: READER_BLOCKS}), {noteReader})
    click("#note-reader-start")
    await flush()
    expect(mic.open).toBe(true)
    click("#practice-block-n2")
    expect(mic.open).toBe(false)
    expect(noteReader.viewState().phase).toBe("start")
  })

  it("destroy releases the microphone", async () => {
    const {mic, noteReader} = readerSetup()
    const {engine} = await setup(okReply({blocks: READER_BLOCKS}), {noteReader})
    click("#note-reader-start")
    await flush()
    expect(mic.open).toBe(true)
    engine.destroy()
    expect(mic.open).toBe(false)
  })
})

describe("note reader first-use explanation (101 US3)", () => {
  const BLOCKS_SHARED = [{...BLOCKS[0], id: "s1", exercise_id: "ex-1", tools: ["tuner", "recorder", "note_reader"]}]

  function shared(flag = false) {
    const storage = new MemoryStorage(flag ? {"fretmonk:tuner:explained": "1"} : {})
    const explained = new ExplainedFlag(storage)
    const mic = new FakeMicrophone()
    const capture = new FakeCapture()
    const tuner = new Tuner({microphone: mic.factory, explained, frame: cb => cb()})
    const recorder = new Recorder({capture: capture.factory, store: async () => new MemoryRecordingStore(), explained})
    const noteReaderMic = new FakeMicrophone()
    const noteReader = new NoteReader({microphone: noteReaderMic.factory, explained, frame: cb => cb()})
    return {storage, mic, noteReaderMic, capture, tuner, recorder, noteReader}
  }

  it("shows the explanation and requests no microphone when the block opens", async () => {
    const {noteReaderMic, tuner, recorder, noteReader} = shared()
    await setup(okReply({blocks: BLOCKS_SHARED}), {tuner, recorder, noteReader})
    expect($("#note-reader")!.dataset.phase).toBe("explain")
    expect($("#note-reader-allow")).not.toBeNull()
    expect($("#note-reader-start")).toBeNull()
    expect(noteReaderMic.calls).toBe(0)
  })

  it("Allow stores the flag, listens and moves focus to Stop", async () => {
    const {storage, noteReaderMic, tuner, recorder, noteReader} = shared()
    await setup(okReply({blocks: BLOCKS_SHARED}), {tuner, recorder, noteReader})
    click("#note-reader-allow")
    expect(storage.getItem("fretmonk:tuner:explained")).toBe("1")
    expect(noteReaderMic.calls).toBe(1)
    await flush()
    expect($("#note-reader")!.dataset.phase).toBe("listening")
    expect(document.activeElement!.id).toBe("note-reader-stop")
  })

  it("moves to Start when the tuner's Allow marks the flag", async () => {
    const {noteReaderMic, tuner, recorder, noteReader} = shared()
    await setup(okReply({blocks: BLOCKS_SHARED}), {tuner, recorder, noteReader})
    click("#tuner-allow")
    await flush()
    expect($("#note-reader")!.dataset.phase).toBe("start")
    expect($("#note-reader-allow")).toBeNull()
    expect(noteReaderMic.calls).toBe(0)
  })

  it("moves to Start when the recorder's Allow marks the flag", async () => {
    const {noteReaderMic, tuner, recorder, noteReader} = shared()
    await setup(okReply({blocks: BLOCKS_SHARED}), {tuner, recorder, noteReader})
    click("#recorder-allow")
    await flush()
    expect($("#note-reader")!.dataset.phase).toBe("start")
    expect(noteReaderMic.calls).toBe(0)
  })

  it("the tuner skips its explanation after Note Reader's Allow", async () => {
    const {tuner, recorder, noteReader} = shared()
    await setup(okReply({blocks: BLOCKS_SHARED}), {tuner, recorder, noteReader})
    click("#note-reader-allow")
    await flush()
    expect($("#tuner")!.dataset.phase).toBe("start")
    expect($("#recorder")!.dataset.phase).not.toBe("explain")
  })
})

describe("note reader failures and ambient sound (101 US4)", () => {
  const BLOCKS_N = [
    {...BLOCKS[0], id: "m1", tools: ["metronome", "note_reader"], exercise_id: "ex-1", start_bpm: 60, target_bpm: 80},
    {...BLOCKS[2], id: "m2", tools: ["note_reader"]},
  ]

  function readerSetup(options: ConstructorParameters<typeof FakeMicrophone>[0] = {}) {
    const mic = new FakeMicrophone(options)
    const noteReader = new NoteReader({microphone: mic.factory, storage: new MemoryStorage({"fretmonk:tuner:explained": "1"}), frame: cb => cb()})
    const metronome = new Metronome({audio: new PracticeAudio({createContext: () => null})})
    return {mic, noteReader, metronome}
  }

  it("an error shows the alert and moves focus to Try again, which reopens the microphone", async () => {
    const {mic, noteReader, metronome} = readerSetup({reject: "denied"})
    await setup(okReply({blocks: BLOCKS_N}), {noteReader, metronome})
    click("#note-reader-start")
    await flush()
    expect($("#note-reader")!.dataset.phase).toBe("error")
    expect($("#note-reader-error")!.getAttribute("role")).toBe("alert")
    expect($("#note-reader-error")!.dataset.cause).toBe("denied")
    expect(document.activeElement!.id).toBe("note-reader-retry")
    mic.reject = undefined
    click("#note-reader-retry")
    await flush()
    expect(mic.calls).toBe(2)
    expect($("#note-reader")!.dataset.phase).toBe("listening")
    expect(document.activeElement!.id).toBe("note-reader-stop")
  })

  it("the metronome and the timer keep working after an error", async () => {
    const {noteReader, metronome} = readerSetup({reject: "missing"})
    await setup(okReply({blocks: BLOCKS_N}), {noteReader, metronome})
    click("#note-reader-start")
    await flush()
    click("#metronome-toggle")
    expect(metronome.on).toBe(true)
    expect($("#practice-timer")).not.toBeNull()
  })

  it("a disconnected microphone shows the notice in the start state and does not restart", async () => {
    const {mic, noteReader, metronome} = readerSetup()
    await setup(okReply({blocks: BLOCKS_N}), {noteReader, metronome})
    click("#note-reader-start")
    await flush()
    mic.end()
    expect($("#note-reader")!.dataset.phase).toBe("start")
    expect($("#note-reader-disconnected")).not.toBeNull()
    await flush()
    expect(mic.calls).toBe(1)
  })

  it("the ambient notice follows the metronome while listening and never stops it", async () => {
    const {noteReader, metronome} = readerSetup()
    await setup(okReply({blocks: BLOCKS_N}), {noteReader, metronome})
    click("#note-reader-start")
    await flush()
    expect($("#note-reader-ambient")).toBeNull()
    click("#metronome-toggle")
    expect(noteReader.viewState().ambient).toBe(true)
    expect($("#note-reader-ambient")).not.toBeNull()
    expect(metronome.on).toBe(true)
    click("#metronome-toggle")
    expect(noteReader.viewState().ambient).toBe(false)
    expect($("#note-reader-ambient")).toBeNull()
  })

  it("a focus change resets the reader and drops an error", async () => {
    const {noteReader, metronome} = readerSetup({reject: "in_use"})
    await setup(okReply({blocks: BLOCKS_N}), {noteReader, metronome})
    click("#note-reader-start")
    await flush()
    expect($("#note-reader")!.dataset.phase).toBe("error")
    click("#practice-block-m2")
    expect($("#note-reader")!.dataset.phase).toBe("start")
    expect($("#note-reader-error")).toBeNull()
  })

  it("pagehide stops the microphone", async () => {
    const {mic, noteReader, metronome} = readerSetup()
    await setup(okReply({blocks: BLOCKS_N}), {noteReader, metronome})
    click("#note-reader-start")
    await flush()
    expect(mic.open).toBe(true)
    window.dispatchEvent(new Event("pagehide"))
    expect(mic.open).toBe(false)
  })

  it("the session summary stops the microphone", async () => {
    const {mic, noteReader, metronome} = readerSetup()
    await setup(okReply({blocks: BLOCKS_N}), {noteReader, metronome})
    click("#note-reader-start")
    await flush()
    expect(mic.open).toBe(true)
    click("#practice-complete")
    click("#practice-complete")
    expect($("#practice-engine")!.dataset.view).toBe("summary")
    expect(mic.open).toBe(false)
    expect(noteReader.viewState().phase).toBe("start")
  })
})

describe("tuner, recorder and note reader arbitrate the microphone (101 US5)", () => {
  const BLOCKS_TRIO = [{...BLOCKS[0], id: "t1", exercise_id: "ex-1", tools: ["tuner", "recorder", "note_reader"]}]

  async function open() {
    const explained = new ExplainedFlag(new MemoryStorage({"fretmonk:tuner:explained": "1"}))
    const mic = new FakeMicrophone()
    const capture = new FakeCapture()
    const noteReaderMic = new FakeMicrophone()
    const tuner = new Tuner({microphone: mic.factory, explained, frame: cb => cb()})
    const recorder = new Recorder({capture: capture.factory, store: async () => new MemoryRecordingStore(), explained})
    const noteReader = new NoteReader({microphone: noteReaderMic.factory, explained, frame: cb => cb()})
    await setup(okReply({blocks: BLOCKS_TRIO} as never), {tuner, recorder, noteReader})
    await vi.advanceTimersByTimeAsync(100)
    return {mic, capture, noteReaderMic, tuner, recorder, noteReader}
  }

  type Env = Awaited<ReturnType<typeof open>>

  /** How many tools hold the microphone, from the three controllers' own states. */
  function listening(env: Env): number {
    return [
      env.tuner.viewState().phase === "listening",
      env.recorder.viewState().phase === "recording",
      env.noteReader.viewState().phase === "listening",
    ].filter(Boolean).length
  }

  async function press(env: Env, selector: string) {
    click(selector)
    await flush()
    if (selector.startsWith("#recorder-")) env.capture.started()
  }

  it("Note Reader start stops a listening tuner without an error", async () => {
    const env = await open()
    await press(env, "#tuner-start")
    expect(env.tuner.viewState().phase).toBe("listening")
    await press(env, "#note-reader-start")
    expect(env.noteReader.viewState().phase).toBe("listening")
    expect(env.tuner.viewState().phase).toBe("start")
    expect(env.mic.open).toBe(false)
    expect($("#tuner-error")).toBeNull()
    expect(listening(env)).toBe(1)
  })

  it("Note Reader start interrupts a recording into review", async () => {
    const env = await open()
    await press(env, "#recorder-start")
    expect(env.recorder.viewState().phase).toBe("recording")
    await press(env, "#note-reader-start")
    expect(env.recorder.viewState().phase).toBe("review")
    expect(env.recorder.viewState().take).not.toBeNull()
    expect(env.capture.open).toBe(false)
    expect(env.noteReader.viewState().phase).toBe("listening")
    expect(listening(env)).toBe(1)
  })

  it("the tuner's start stops Note Reader and clears its trail", async () => {
    const env = await open()
    await press(env, "#note-reader-start")
    await press(env, "#tuner-start")
    expect(env.noteReader.viewState().phase).toBe("start")
    expect(env.noteReader.viewState().trail).toEqual([])
    expect(env.noteReaderMic.open).toBe(false)
    expect(env.tuner.viewState().phase).toBe("listening")
    expect($("#note-reader-error")).toBeNull()
    expect(listening(env)).toBe(1)
  })

  it("starting a recording stops Note Reader", async () => {
    const env = await open()
    await press(env, "#note-reader-start")
    await press(env, "#recorder-start")
    expect(env.noteReader.viewState().phase).toBe("start")
    expect(env.noteReaderMic.open).toBe(false)
    expect(env.recorder.viewState().phase).toBe("recording")
    expect(listening(env)).toBe(1)
  })

  it("tuner → Note Reader → recorder → Note Reader leaves exactly one tool listening each time", async () => {
    const env = await open()
    for (const selector of ["#tuner-start", "#note-reader-start", "#recorder-start", "#note-reader-start"]) {
      await press(env, selector)
      expect(listening(env)).toBe(1)
      expect($("#tuner-error, #note-reader-error, #recorder-error")).toBeNull()
    }
    expect(env.recorder.viewState().phase).toBe("review")
    expect(env.noteReader.viewState().phase).toBe("listening")
  })

  it("Try again on Note Reader also displaces the tuner", async () => {
    const env = await open()
    env.noteReaderMic.reject = "in_use"
    await press(env, "#note-reader-start")
    expect(env.noteReader.viewState().phase).toBe("error")
    await press(env, "#tuner-start")
    expect(env.tuner.viewState().phase).toBe("listening")
    env.noteReaderMic.reject = undefined
    await press(env, "#note-reader-retry")
    expect(env.noteReader.viewState().phase).toBe("listening")
    expect(env.tuner.viewState().phase).toBe("start")
    expect(listening(env)).toBe(1)
  })
})

describe("tablature variations and the metronome (049)", () => {
  const variations = [
    {label: "Position 5", signature: "4/4", measures: 1, tempo_hint: null, notes: [[1, 1, 5, null]]},
    {label: "Legato", signature: "4/4", measures: 1, tempo_hint: 96, notes: [[1, 1, 7, null]]},
  ]
  const VARIATION_BLOCKS = [
    {...BLOCKS[0], id: "v1", exercise_id: "ex-1", start_bpm: 90, target_bpm: 120, tablatures: variations},
    {...BLOCKS[1], id: "v2", tools: ["metronome"], exercise_id: "ex-2", start_bpm: 60, target_bpm: 80, tablatures: variations},
    {...BLOCKS[2], id: "v3", tools: [], tablatures: variations},
  ]
  const open = (extra: Partial<Extract<LoadReply, {status: "ok"}>> = {}, options: SetupOptions = {}) =>
    setup(okReply({blocks: VARIATION_BLOCKS, ...extra}), options)
  const tab = (index: number) => $(`#practice-tablature-tab-${index}`)!
  const selected = () => [0, 1].map(i => tab(i).getAttribute("aria-selected"))

  beforeEach(() => sessionStorage.clear())

  it("opens on the first tablature, with the block's own tempo when it has no hint", async () => {
    await open()
    expect($("#practice-tablature-switcher")).not.toBeNull()
    expect(selected()).toEqual(["true", "false"])
    expect($("#metronome-bpm")!.dataset.bpm).toBe("90")
    expect(text("#metronome-origin")).toBe("Andamento inicial do bloco")
  })

  it("applies the hint of the selected tablature and falls back to the opening tempo", async () => {
    await open()
    tab(1).click()
    expect($("#metronome-bpm")!.dataset.bpm).toBe("96")
    expect(text("#metronome-origin")).toBe("Tempo da variação")
    expect(text("#tempo-log-add")).toContain("96")
    tab(0).click()
    expect($("#metronome-bpm")!.dataset.bpm).toBe("90")
    expect(text("#metronome-origin")).toBe("Andamento inicial do bloco")
  })

  it("falls back to the last clean tempo of the exercise, not the start tempo", async () => {
    const entry = {id: "e1", exercise_id: "ex-1", exercise_name: "Escala", bpm: 85, logged_at: "2026-12-01T12:00:00Z"}
    await open({tempo_entries: [entry]})
    expect($("#metronome-bpm")!.dataset.bpm).toBe("85")
    tab(1).click()
    expect($("#metronome-bpm")!.dataset.bpm).toBe("96")
    tab(0).click()
    expect($("#metronome-bpm")!.dataset.bpm).toBe("85")
  })

  it("ignores hints in a block without the metronome", async () => {
    await open()
    click("#practice-block-v3")
    expect($("#metronome")).toBeNull()
    tab(1).click()
    expect($("#metronome")).toBeNull()
    expect(selected()).toEqual(["false", "true"])
  })

  it("remembers the choice per block while the player moves to another block and back", async () => {
    await open()
    tab(1).click()
    click("#practice-block-v2")
    expect(selected()).toEqual(["true", "false"])
    expect($("#metronome-bpm")!.dataset.bpm).toBe("60")
    click("#practice-block-v1")
    expect(selected()).toEqual(["false", "true"])
    expect($("#metronome-bpm")!.dataset.bpm).toBe("96")
    expect(sessionStorage.getItem("fretmonk:variation:plan-1:2026-12-08:v1")).toBe("legato")
  })

  it("never writes the tempo log on a switch", async () => {
    const {facts} = await open()
    tab(1).click()
    tab(0).click()
    expect(facts.filter(fact => fact.kind === "tempo_logged" || fact.kind === "tempo_deleted")).toEqual([])
    expect(document.querySelectorAll("#tempo-log-list > li")).toHaveLength(0)
  })

  it("keeps a manual tempo change until the next switch", async () => {
    await open()
    tab(1).click()
    click("#metronome-step-p5")
    expect($("#metronome-bpm")!.dataset.bpm).toBe("101")
    tab(0).click()
    expect($("#metronome-bpm")!.dataset.bpm).toBe("90")
  })

  it("keeps a running metronome running across a switch and hands it the new tempo", async () => {
    const audio = new PracticeAudio({createContext: () => null})
    const metronome = new Metronome({audio, frame: () => 1, cancelFrame: () => undefined})
    const setBpm = vi.spyOn(metronome, "setBpm")
    const stop = vi.spyOn(metronome, "stop")
    await open({}, {metronome})
    click("#metronome-toggle")
    await flush()
    expect($("#practice-engine")!.dataset.metronome).toBe("on")
    stop.mockClear()
    tab(1).click()
    expect($("#practice-engine")!.dataset.metronome).toBe("on")
    expect(setBpm).toHaveBeenLastCalledWith(96)
    expect(stop).not.toHaveBeenCalled()
    expect(metronome.bpm).toBe(96)
  })
})

describe("metronome design review (#122)", () => {
  const BLOCKS_122 = [{...BLOCKS[0], id: "m1", exercise_id: "ex-1", start_bpm: 60, target_bpm: 80}]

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

  const bpm = () => $("#metronome-bpm")!.dataset.bpm
  const key = (target: EventTarget, k: string, init: KeyboardEventInit = {}) =>
    target.dispatchEvent(new KeyboardEvent("keydown", {key: k, bubbles: true, cancelable: true, ...init}))

  beforeEach(() => localStorage.clear())

  it("paints the toggle as running: accent fill and a stop icon, back to play when stopped", async () => {
    const {metronome} = driven()
    await setup(okReply({blocks: BLOCKS_122}), {metronome})
    expect($("#metronome-toggle")!.classList.contains("secondary-button")).toBe(true)
    expect($("#metronome-toggle .hero-play-solid")).not.toBeNull()
    click("#metronome-toggle")
    await flush()
    expect($("#metronome-toggle")!.classList.contains("primary-button")).toBe(true)
    expect($("#metronome-toggle")!.hasAttribute("data-running")).toBe(true)
    expect($("#metronome-toggle .hero-stop-solid")).not.toBeNull()
    click("#metronome-toggle")
    expect($("#metronome-toggle")!.classList.contains("secondary-button")).toBe(true)
  })

  it("changes the tempo from the numeral's keys, the wheel and the slider, in place", async () => {
    await setup(okReply({blocks: BLOCKS_122}))
    const dial = $("#metronome-bpm-edit")!
    expect(dial.getAttribute("role")).toBe("spinbutton")
    key(dial, "ArrowUp")
    expect(bpm()).toBe("61")
    key(dial, "ArrowDown", {shiftKey: true})
    expect(bpm()).toBe("56")
    key(dial, "End")
    expect(bpm()).toBe("240")
    expect(dial.getAttribute("aria-valuenow")).toBe("240")
    expect($("#metronome-step-p1")!.getAttribute("aria-disabled")).toBe("true")
    // The numeral was written in place, not redrawn.
    expect($("#metronome-bpm-edit")).toBe(dial)
    dial.dispatchEvent(new WheelEvent("wheel", {deltaY: 100, bubbles: true, cancelable: true}))
    expect(bpm()).toBe("239")
    const slider = $("#metronome-slider") as HTMLInputElement
    expect(slider.value).toBe("239")
    slider.value = "120"
    slider.dispatchEvent(new Event("input", {bubbles: true}))
    expect(bpm()).toBe("120")
    expect($("#metronome-slider")).toBe(slider)
    expect(text("#tempo-log-add")).toContain("120")
  })

  it("types a tempo: a click opens the field, Enter applies it clamped, Escape keeps the old one", async () => {
    await setup(okReply({blocks: BLOCKS_122}))
    click("#metronome-bpm-edit")
    const input = $("#metronome-bpm-input") as HTMLInputElement
    expect(document.activeElement).toBe(input)
    expect($("#metronome-bpm-edit")!.hidden).toBe(true)
    input.value = "140"
    key(input, "Enter")
    expect(bpm()).toBe("140")
    expect($("#metronome-bpm-input")).toBeNull()
    expect(document.activeElement?.id).toBe("metronome-bpm-edit")

    key($("#metronome-bpm-edit")!, "Enter")
    const again = $("#metronome-bpm-input") as HTMLInputElement
    again.value = "999"
    key(again, "Enter")
    expect(bpm()).toBe("240")

    key($("#metronome-bpm-edit")!, "Enter")
    const cancelled = $("#metronome-bpm-input") as HTMLInputElement
    cancelled.value = "50"
    key(cancelled, "Escape")
    expect(bpm()).toBe("240")
  })

  it("answers the keyboard shortcuts only while no control has the focus", async () => {
    const {metronome} = driven()
    await setup(okReply({blocks: BLOCKS_122}), {metronome})
    ;(document.activeElement as HTMLElement | null)?.blur()
    key(document.body, "ArrowUp", {shiftKey: true})
    expect(bpm()).toBe("65")
    key(document.body, "ArrowLeft")
    expect(bpm()).toBe("64")
    key(document.body, " ")
    await flush()
    expect(metronome.on).toBe(true)
    key(document.body, " ")
    expect(metronome.on).toBe(false)
    // A focused button keeps its own Space.
    $("#metronome-tap")!.focus()
    key($("#metronome-tap")!, "ArrowUp")
    expect(bpm()).toBe("64")
  })

  it("starts the metronome with the timer and stops it on pause when the option is on (stored per owner)", async () => {
    const {metronome} = driven()
    await setup(okReply({blocks: BLOCKS_122}), {metronome})
    expect($("#metronome-with-timer")!.getAttribute("aria-pressed")).toBe("false")
    click("#practice-start")
    await flush()
    expect(metronome.on).toBe(false)
    click("#practice-pause")

    click("#metronome-with-timer")
    expect($("#metronome-with-timer")!.getAttribute("aria-pressed")).toBe("true")
    expect(localStorage.getItem(WithTimerPreference.key("owner-1"))).toBe("1")
    click("#practice-start")
    await flush()
    expect(metronome.on).toBe(true)
    click("#practice-pause")
    expect(metronome.on).toBe(false)
  })

  it("shows the run's meter and counts down the bars to the next step", async () => {
    const {metronome, advance} = driven()
    await setup(okReply({blocks: BLOCKS_122}), {metronome})
    const mode = $("#metronome-mode-trainer") as HTMLInputElement
    mode.checked = true
    mode.dispatchEvent(new Event("change", {bubbles: true}))
    expect(text("#metronome-toggle")).toBe("Iniciar treino")
    click("#metronome-toggle")
    await flush()
    advance(0)
    expect(text("#metronome-trainer-next")).toBe("+5 bpm em 4 compassos")
    expect($("#metronome-trainer-meter")!.style.getPropertyValue("--trainer-progress")).toBe("0.2")
    for (let i = 0; i < 4; i++) advance(1000)
    expect(text("#metronome-trainer-next")).toBe("+5 bpm em 3 compassos")
    expect($("#practice-tool-metronome")!.dataset.downbeat).toBeDefined()
  })
})

describe("feature use signals (058)", () => {
  const used = () => vi.mocked(recordFeatureUse).mock.calls.map(call => call[0])
  const TRAINER_BLOCKS = [{...BLOCKS[0], id: "m1", exercise_id: "ex-1", start_bpm: 60, target_bpm: 80}]
  const choose = (selector: string) => {
    const radio = $(selector) as HTMLInputElement
    radio.checked = true
    radio.dispatchEvent(new Event("change", {bubbles: true}))
  }

  beforeEach(() => vi.mocked(recordFeatureUse).mockClear())

  it("records speed_trainer when a trainer run starts, not for the fixed metronome", async () => {
    const audio = new PracticeAudio({createContext: () => null})
    const metronome = new Metronome({audio, frame: () => undefined, cancelFrame: () => undefined, visualNow: () => 0})
    await setup(okReply({blocks: TRAINER_BLOCKS}), {metronome})

    click("#metronome-toggle")
    expect(used()).toEqual([])
    click("#metronome-toggle")

    choose("#metronome-mode-trainer")
    click("#metronome-toggle")
    await flush()
    expect(used()).toEqual(["speed_trainer"])
  })

  it("records nothing for a refused trainer start", async () => {
    await setup(okReply({blocks: TRAINER_BLOCKS}))
    choose("#metronome-mode-trainer")
    const start = $("#metronome-trainer-start") as HTMLInputElement
    start.value = "5"
    start.dispatchEvent(new Event("input", {bubbles: true}))
    click("#metronome-toggle")
    await flush()
    expect(used()).toEqual([])
  })

  it("records multiple_active_plans only for a session loaded from more than one plan", async () => {
    const plans = [
      {id: "pa", name: "Alpha"},
      {id: "pb", name: "Beta"},
    ]
    await setup(okReply({plan_id: null, plans, blocks: BLOCKS.map((b, i) => ({...b, plan_id: i < 2 ? "pa" : "pb"}))}))
    expect(used()).toEqual(["multiple_active_plans"])

    vi.mocked(recordFeatureUse).mockClear()
    await setup(okReply({plans: [{id: "plan-1", name: "Only"}], blocks: BLOCKS.map(b => ({...b, plan_id: "plan-1"}))}))
    expect(used()).toEqual([])

    await setup(okReply())
    expect(used()).toEqual([])
  })
})
