import {afterEach, beforeEach, describe, expect, it} from "vitest"
import {classify} from "../js/practice/microphone"
import {Tuner} from "../js/practice/tuner"
import {ExplainedFlag} from "../js/practice/tuner_explained"
import type {TunerReading} from "../js/practice/tuner_model"
import {FakeMicrophone} from "./support/fake_microphone"
import {MemoryStorage, seenStorage} from "./support/memory_storage"
import {hops, pluck, silence} from "./support/tuner_signals"

const RATE = 48000

type Harness = {tuner: Tuner; mic: FakeMicrophone; now: {value: number}; readings: Array<TunerReading | null>}

function harness(options: ConstructorParameters<typeof FakeMicrophone>[0] = {}): Harness {
  const mic = new FakeMicrophone({sampleRate: RATE, ...options})
  const now = {value: 0}
  const tuner = new Tuner({microphone: mic.factory, storage: seenStorage(), clock: {now: () => now.value}, frame: cb => cb()})
  const readings: Array<TunerReading | null> = []
  tuner.onReading(r => readings.push(r))
  return {tuner, mic, now, readings}
}

/** Feeds hops, advancing the clock by the hop duration. */
function feed(h: Harness, signal: Float32Array): void {
  for (const hop of hops(signal)) {
    h.now.value += (hop.length / RATE) * 1000
    h.mic.emit(hop)
  }
}

/** Lets the microphone promise settle. */
const settle = () => new Promise<void>(resolve => setTimeout(resolve, 0))

beforeEach(() => {
  document.documentElement.lang = "en-US"
})
afterEach(() => {
  document.documentElement.lang = "pt-BR"
})

describe("Tuner listening path", () => {
  it("opens nothing until started", () => {
    const h = harness()
    expect(h.mic.calls).toBe(0)
    expect(h.tuner.viewState().phase).toBe("start")
  })

  it("goes start → starting → listening", async () => {
    const h = harness({hold: true})
    const phases: string[] = []
    h.tuner.onChange(s => phases.push(s.phase))
    h.tuner.start()
    expect(h.tuner.viewState().phase).toBe("starting")
    h.mic.release()
    await settle()
    expect(h.tuner.viewState().phase).toBe("listening")
    expect(phases).toEqual(["starting", "listening"])
  })

  it("delivers readings from hops", async () => {
    const h = harness()
    h.tuner.start()
    await settle()
    feed(h, pluck(81.0, 0, RATE, {seconds: 0.5}))
    const last = h.tuner.viewState().reading
    expect(last).not.toBeNull()
    expect(last!.status).toBe("flat")
    expect(last!.rounded).toBeLessThan(-25)
    expect(last!.rounded).toBeGreaterThan(-35)
    expect(h.readings.length).toBeGreaterThan(0)
  })

  it("emits at most one reading per animation frame", async () => {
    const mic = new FakeMicrophone({sampleRate: RATE})
    const queue: Array<() => void> = []
    const tuner = new Tuner({microphone: mic.factory, storage: seenStorage(), clock: {now: () => 0}, frame: cb => queue.push(cb)})
    const seen: unknown[] = []
    tuner.onReading(r => seen.push(r))
    tuner.start()
    await settle()
    for (const hop of hops(pluck(110, 0, RATE, {seconds: 0.5}))) mic.emit(hop)
    expect(queue.length).toBe(1)
    queue.shift()!()
    expect(seen).toHaveLength(1)
  })

  it("clears the reading after one second without pitch", async () => {
    const h = harness()
    h.tuner.start()
    await settle()
    feed(h, pluck(110, 0, RATE, {seconds: 0.3}))
    expect(h.tuner.viewState().reading).not.toBeNull()
    feed(h, silence(RATE, 1.5))
    expect(h.tuner.viewState().reading).toBeNull()
    expect(h.readings.at(-1)).toBeNull()
  })

  it("stop releases the microphone and returns to start", async () => {
    const h = harness()
    h.tuner.start()
    await settle()
    expect(h.mic.open).toBe(true)
    h.tuner.stop()
    expect(h.mic.open).toBe(false)
    expect(h.mic.stops).toBe(1)
    expect(h.tuner.viewState().phase).toBe("start")
  })

  it("stopping while starting releases the microphone that arrives later", async () => {
    const h = harness({hold: true})
    h.tuner.start()
    h.tuner.stop()
    h.mic.release()
    await settle()
    expect(h.mic.open).toBe(false)
    expect(h.mic.stops).toBe(1)
    expect(h.tuner.viewState().phase).toBe("start")
  })

  it("a rejected microphone moves to error", async () => {
    const h = harness({reject: "denied"})
    h.tuner.start()
    await settle()
    expect(h.tuner.viewState().phase).toBe("error")
    expect(h.tuner.viewState().error).toBe("denied")
  })

  it("follows the tuning of the block", () => {
    const h = harness()
    h.tuner.setTuning("drop_d")
    expect(h.tuner.viewState().tuning).toBe("drop_d")
  })

  it("reset stops and keeps nothing", async () => {
    const h = harness()
    h.tuner.start()
    await settle()
    h.tuner.reset()
    expect(h.mic.open).toBe(false)
    expect(h.tuner.viewState().reading).toBeNull()
  })
})

describe("Tuner first-use explanation (US2)", () => {
  const make = (storage: Storage, options: ConstructorParameters<typeof FakeMicrophone>[0] = {}) => {
    const mic = new FakeMicrophone({sampleRate: RATE, ...options})
    const tuner = new Tuner({microphone: mic.factory, storage, clock: {now: () => 0}, frame: cb => cb()})
    return {mic, tuner}
  }

  it("starts in explain without the flag and in start with it", () => {
    expect(make(new MemoryStorage()).tuner.viewState().phase).toBe("explain")
    expect(make(seenStorage()).tuner.viewState().phase).toBe("start")
  })

  it("never requests the microphone before a press", async () => {
    const {mic, tuner} = make(new MemoryStorage())
    tuner.start()
    await settle()
    expect(mic.calls).toBe(0)
    expect(tuner.viewState().phase).toBe("explain")
  })

  it("allow writes the flag before the microphone request", async () => {
    const storage = new MemoryStorage()
    let flagAtRequest: string | null = "unset"
    const mic = new FakeMicrophone({sampleRate: RATE})
    const tuner = new Tuner({
      microphone: events => {
        flagAtRequest = storage.getItem("fretmonk:tuner:explained")
        return mic.factory(events)
      },
      storage,
      clock: {now: () => 0},
      frame: cb => cb(),
    })
    tuner.allow()
    expect(flagAtRequest).toBe("1")
    expect(tuner.viewState().phase).toBe("starting")
    await settle()
    expect(tuner.viewState().phase).toBe("listening")
    expect(mic.calls).toBe(1)
  })

  it("keeps the explanation as seen in memory when the write fails", async () => {
    const {tuner, mic} = make(new MemoryStorage({}, true), {reject: "denied"})
    tuner.allow()
    await settle()
    expect(mic.calls).toBe(1)
    tuner.reset()
    expect(tuner.viewState().phase).toBe("start")
  })

  it("reset stops listening and returns to start", async () => {
    const {tuner, mic} = make(new MemoryStorage())
    tuner.allow()
    await settle()
    tuner.reset()
    expect(mic.open).toBe(false)
    expect(tuner.viewState().phase).toBe("start")
  })

  it("reset before any press stays on the explanation", () => {
    const {tuner} = make(new MemoryStorage())
    tuner.reset()
    expect(tuner.viewState().phase).toBe("explain")
  })
})

describe("Tuner shared explanation flag (R-08)", () => {
  it("leaves the explanation once the shared flag is set elsewhere", () => {
    const flag = new ExplainedFlag(new MemoryStorage())
    const tuner = new Tuner({microphone: new FakeMicrophone({sampleRate: RATE}).factory, explained: flag})
    const phases: string[] = []
    tuner.onChange(s => phases.push(s.phase))
    expect(tuner.viewState().phase).toBe("explain")
    flag.mark()
    expect(tuner.viewState().phase).toBe("start")
    expect(phases).toEqual(["start"])
  })

  it("starts in start when the shared flag is already set, and marks it on allow", async () => {
    const flag = new ExplainedFlag(new MemoryStorage())
    const fresh = new Tuner({microphone: new FakeMicrophone({sampleRate: RATE}).factory, explained: flag})
    fresh.allow()
    expect(flag.seen).toBe(true)
    await settle()
    const next = new Tuner({microphone: new FakeMicrophone({sampleRate: RATE}).factory, explained: flag})
    expect(next.viewState().phase).toBe("start")
  })
})

describe("Tuner string choice (US3)", () => {
  it("starts chromatic, toggles on and clears on a second press", () => {
    const h = harness()
    expect(h.tuner.viewState().string).toBeNull()
    h.tuner.chooseString(6)
    expect(h.tuner.viewState().string).toBe(6)
    h.tuner.chooseString(6)
    expect(h.tuner.viewState().string).toBeNull()
  })

  it("switching strings updates the next reading's reference", async () => {
    const h = harness()
    h.tuner.setTuning("drop_d")
    h.tuner.start()
    await settle()
    h.tuner.chooseString(6)
    feed(h, pluck(110, 0, RATE))
    const last = h.readings.filter(Boolean).at(-1)!
    expect(last.status).toBe("sharp")
    h.tuner.chooseString(5)
    feed(h, pluck(110, 0, RATE))
    expect(Math.abs(h.readings.filter(Boolean).at(-1)!.rounded)).toBeLessThan(3)
  })

  it("redoes the reading on screen when the string changes", async () => {
    const h = harness()
    h.tuner.start()
    await settle()
    feed(h, pluck(110, 0, RATE))
    h.tuner.chooseString(6)
    expect(h.tuner.viewState().reading!.rounded).toBeGreaterThan(5)
  })

  it("defaults to the standard tuning and forgets the string on reset", () => {
    const h = harness()
    expect(h.tuner.viewState().tuning).toBe("standard")
    h.tuner.chooseString(2)
    h.tuner.reset()
    expect(h.tuner.viewState().string).toBeNull()
  })

  it("keeps the chosen string across stop and start", async () => {
    const h = harness()
    h.tuner.chooseString(3)
    h.tuner.start()
    await settle()
    h.tuner.stop()
    expect(h.tuner.viewState().string).toBe(3)
  })
})

describe("classify (US4)", () => {
  const named = (name: string) => ({name})

  it("reads permission refusals as denied", () => {
    expect(classify(named("NotAllowedError"))).toBe("denied")
    expect(classify(named("SecurityError"))).toBe("denied")
  })

  it("reads a missing device, constraints and unknown failures as missing", () => {
    for (const name of ["NotFoundError", "OverconstrainedError", "TypeError", "SomethingElse"]) {
      expect(classify(named(name))).toBe("missing")
    }
    expect(classify(undefined)).toBe("missing")
    expect(classify("boom")).toBe("missing")
  })

  it("reads a device held elsewhere as in use", () => {
    expect(classify(named("NotReadableError"))).toBe("in_use")
    expect(classify(named("AbortError"))).toBe("in_use")
  })
})

describe("Tuner failures (US4)", () => {
  it.each(["denied", "missing", "in_use", "unsupported"] as const)("%s is kept as the error cause", async cause => {
    const h = harness({reject: cause})
    h.tuner.start()
    await settle()
    expect(h.tuner.viewState()).toMatchObject({phase: "error", error: cause})
    expect(h.mic.open).toBe(false)
  })

  it("retry reopens the microphone and clears the error", async () => {
    const h = harness({reject: "denied"})
    h.tuner.start()
    await settle()
    h.mic.reject = undefined
    h.tuner.start()
    expect(h.tuner.viewState()).toMatchObject({phase: "starting", error: null})
    await settle()
    expect(h.mic.calls).toBe(2)
    expect(h.tuner.viewState().phase).toBe("listening")
  })

  it("a disconnected device returns to start with a notice and does not restart", async () => {
    const h = harness()
    h.tuner.start()
    await settle()
    h.mic.end()
    expect(h.tuner.viewState()).toMatchObject({phase: "start", notice: "disconnected", reading: null})
    await settle()
    expect(h.mic.calls).toBe(1)
    h.tuner.start()
    await settle()
    expect(h.tuner.viewState()).toMatchObject({phase: "listening", notice: null})
  })

  it("the ambient flag is stored and notifies only while listening", async () => {
    const h = harness()
    const states: boolean[] = []
    h.tuner.onChange(s => states.push(s.ambient))
    h.tuner.setAmbient(true)
    expect(h.tuner.viewState().ambient).toBe(true)
    expect(states).toEqual([])
    h.tuner.start()
    await settle()
    states.length = 0
    h.tuner.setAmbient(true)
    expect(states).toEqual([])
    h.tuner.setAmbient(false)
    expect(states).toEqual([false])
  })
})
