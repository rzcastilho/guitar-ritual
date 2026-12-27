import {afterEach, beforeEach, describe, expect, it, vi} from "vitest"
import {recordFeatureUse} from "../js/feature_use"
import {NoteReader} from "../js/practice/note_reader"
import type {NoteReading} from "../js/practice/note_reader_model"
import {FakeMicrophone} from "./support/fake_microphone"
import {ExplainedFlag} from "../js/practice/tuner_explained"
import {MemoryStorage, seenStorage} from "./support/memory_storage"
import {hops, pluck, silence} from "./support/tuner_signals"

vi.mock("../js/feature_use", () => ({recordFeatureUse: vi.fn()}))

const RATE = 48000

type Harness = {reader: NoteReader; mic: FakeMicrophone; readings: Array<NoteReading | null>}

function harness(options: ConstructorParameters<typeof FakeMicrophone>[0] = {}): Harness {
  const mic = new FakeMicrophone({sampleRate: RATE, ...options})
  const reader = new NoteReader({microphone: mic.factory, storage: seenStorage(), frame: cb => cb()})
  const readings: Array<NoteReading | null> = []
  reader.onReading(r => readings.push(r))
  return {reader, mic, readings}
}

function feed(h: Harness, signal: Float32Array): void {
  for (const hop of hops(signal)) h.mic.emit(hop)
}

const settle = () => new Promise<void>(resolve => setTimeout(resolve, 0))

beforeEach(() => {
  document.documentElement.lang = "en-US"
})
afterEach(() => {
  document.documentElement.lang = "pt-BR"
})

describe("NoteReader listening path", () => {
  it("opens nothing until started", () => {
    const h = harness()
    expect(h.mic.calls).toBe(0)
    expect(h.reader.viewState().phase).toBe("start")
  })

  it("goes start → starting → listening on the press", async () => {
    const h = harness({hold: true})
    const phases: string[] = []
    h.reader.onChange(s => phases.push(s.phase))
    h.reader.start()
    expect(h.reader.viewState().phase).toBe("starting")
    h.mic.release()
    await settle()
    expect(h.reader.viewState().phase).toBe("listening")
    expect(phases).toEqual(["starting", "listening"])
  })

  it("reads the note, frequency and cents of a pitched signal", async () => {
    const h = harness()
    h.reader.start()
    await settle()
    feed(h, pluck(82.41, 0, RATE, {seconds: 0.5}))
    const reading = h.reader.viewState().reading
    expect(reading).not.toBeNull()
    expect(reading!.midi).toBe(40)
    expect(reading!.octave).toBe(2)
    expect(Math.abs(reading!.cents)).toBeLessThan(3)
    expect(Math.abs(reading!.frequency - 82.41)).toBeLessThan(0.5)
    expect(h.readings.at(-1)).toEqual(reading)
  })

  it("reads above the tuner's 1,000 Hz ceiling, up to 1,400 Hz", async () => {
    const h = harness()
    h.reader.start()
    await settle()
    feed(h, pluck(1174.66, 0, RATE, {seconds: 0.5}))
    const reading = h.reader.viewState().reading
    expect(reading).not.toBeNull()
    expect(reading!.midi).toBe(86)
    expect(reading!.octave).toBe(6)
  })

  it("emits no reading below 70 Hz or above 1,400 Hz", async () => {
    for (const f of [65, 1450]) {
      const h = harness()
      h.reader.start()
      await settle()
      feed(h, pluck(f, 0, RATE, {seconds: 0.5}))
      expect(h.reader.viewState().reading, `${f} Hz`).toBeNull()
      expect(h.readings.filter(Boolean), `${f} Hz`).toHaveLength(0)
    }
  })

  it("clears a reading 1,000 ms of audio time after the last pitched hop", async () => {
    const h = harness()
    h.reader.start()
    await settle()
    feed(h, pluck(110, 0, RATE, {seconds: 0.3}))
    expect(h.reader.viewState().reading).not.toBeNull()
    // Audio time, not wall time: no timer runs while the samples are fed.
    feed(h, silence(RATE, 0.5))
    expect(h.reader.viewState().reading).not.toBeNull()
    feed(h, silence(RATE, 1.2))
    expect(h.reader.viewState().reading).toBeNull()
    expect(h.readings.at(-1)).toBeNull()
  })

  it("emits at most one reading per animation frame", async () => {
    const mic = new FakeMicrophone({sampleRate: RATE})
    const queue: Array<() => void> = []
    const reader = new NoteReader({microphone: mic.factory, storage: seenStorage(), frame: cb => queue.push(cb)})
    const seen: unknown[] = []
    reader.onReading(r => seen.push(r))
    reader.start()
    await settle()
    for (const hop of hops(pluck(110, 0, RATE, {seconds: 0.5}))) mic.emit(hop)
    expect(queue.length).toBe(1)
    queue.shift()!()
    expect(seen).toHaveLength(1)
  })

  it("takes its clock from the received samples", async () => {
    const h = harness()
    h.reader.start()
    await settle()
    const signal = pluck(110, 0, RATE, {seconds: 0.5})
    const all = hops(signal)
    feed(h, signal)
    const reading = h.reader.viewState().reading
    expect(reading).not.toBeNull()
    const received = (all.length * 512 * 1000) / RATE
    expect(reading!.at).toBeLessThanOrEqual(received + 1e-6)
    expect(reading!.at).toBeGreaterThan(received - 100)
  })

  it("stop releases the microphone and returns to start", async () => {
    const h = harness()
    h.reader.start()
    await settle()
    feed(h, pluck(110, 0, RATE, {seconds: 0.3}))
    h.reader.stop()
    expect(h.mic.open).toBe(false)
    expect(h.mic.stops).toBe(1)
    expect(h.reader.viewState().phase).toBe("start")
    expect(h.reader.viewState().reading).toBeNull()
  })

  it("stopping while starting releases the microphone that arrives later", async () => {
    const h = harness({hold: true})
    h.reader.start()
    h.reader.stop()
    h.mic.release()
    await settle()
    expect(h.mic.open).toBe(false)
    expect(h.mic.stops).toBe(1)
    expect(h.reader.viewState().phase).toBe("start")
  })

  it("destroy releases the microphone", async () => {
    const h = harness()
    h.reader.start()
    await settle()
    h.reader.destroy()
    expect(h.mic.open).toBe(false)
  })

  it("follows the spelling of the block", async () => {
    const h = harness()
    h.reader.setSpelling("flat")
    expect(h.reader.viewState().spelling).toBe("flat")
    h.reader.start()
    await settle()
    feed(h, pluck(77.78, 0, RATE, {seconds: 0.5}))
    expect(h.reader.viewState().reading?.spelling).toBe("flat")
  })
})

describe("NoteReader first-use explanation (US3)", () => {
  const KEY = "fretmonk:tuner:explained"

  function fresh(options: ConstructorParameters<typeof FakeMicrophone>[0] = {}) {
    const storage = new MemoryStorage()
    const explained = new ExplainedFlag(storage)
    const mic = new FakeMicrophone({sampleRate: RATE, ...options})
    const reader = new NoteReader({microphone: mic.factory, explained, frame: cb => cb()})
    return {storage, explained, mic, reader}
  }

  it("starts in explain with no flag and requests no microphone", () => {
    const {mic, reader} = fresh()
    expect(reader.viewState().phase).toBe("explain")
    expect(mic.calls).toBe(0)
  })

  it("never opens the microphone from start() while explaining", () => {
    const {mic, reader} = fresh()
    reader.start()
    expect(reader.viewState().phase).toBe("explain")
    expect(mic.calls).toBe(0)
  })

  it("allow() marks the shared flag and then starts listening", async () => {
    const {storage, explained, mic, reader} = fresh()
    const phases: string[] = []
    reader.onChange(s => phases.push(s.phase))
    reader.allow()
    expect(explained.seen).toBe(true)
    expect(storage.getItem(KEY)).toBe("1")
    expect(mic.calls).toBe(1)
    await settle()
    expect(reader.viewState().phase).toBe("listening")
    expect(phases).toEqual(["starting", "listening"])
  })

  it("allow() outside the explain phase does nothing", async () => {
    const h = harness()
    h.reader.allow()
    expect(h.mic.calls).toBe(0)
    expect(h.reader.viewState().phase).toBe("start")
  })

  it("with the flag set the phase is start and nothing opens until start()", async () => {
    const mic = new FakeMicrophone({sampleRate: RATE})
    const reader = new NoteReader({microphone: mic.factory, storage: seenStorage(), frame: cb => cb()})
    expect(reader.viewState().phase).toBe("start")
    expect(mic.calls).toBe(0)
    reader.start()
    expect(mic.calls).toBe(1)
  })

  it("leaves explain at once when another tool marks the flag", () => {
    const {explained, mic, reader} = fresh()
    const phases: string[] = []
    reader.onChange(s => phases.push(s.phase))
    explained.mark()
    expect(reader.viewState().phase).toBe("start")
    expect(phases).toEqual(["start"])
    expect(mic.calls).toBe(0)
  })

  it("stop() releases the microphone and returns to start, never to explain", async () => {
    const {mic, reader} = fresh()
    reader.allow()
    await settle()
    reader.stop()
    expect(mic.open).toBe(false)
    expect(reader.viewState().phase).toBe("start")
  })

  it("stop() before the flag is marked returns to explain", () => {
    const {reader} = fresh()
    reader.stop()
    expect(reader.viewState().phase).toBe("explain")
  })

  it("a new controller never restarts by itself", async () => {
    const {explained, mic, reader} = fresh()
    reader.allow()
    await settle()
    reader.destroy()
    const next = new NoteReader({microphone: mic.factory, explained, frame: cb => cb()})
    await settle()
    expect(next.viewState().phase).toBe("start")
    expect(mic.calls).toBe(1)
  })

  it("writes nothing to storage but the flag", async () => {
    const {storage, mic, reader} = fresh()
    reader.allow()
    await settle()
    for (const hop of hops(pluck(82.41, 0, RATE, {seconds: 0.5}))) mic.emit(hop)
    reader.stop()
    expect(storage.writes).toEqual([KEY])
  })

  it("a destroyed controller ignores later marks of the flag", () => {
    const {explained, reader} = fresh()
    const phases: string[] = []
    reader.onChange(s => phases.push(s.phase))
    reader.destroy()
    explained.mark()
    expect(phases).toEqual([])
  })
})

describe("NoteReader trail (US2)", () => {
  // A tone of 0.3 s followed by a pause: stable after 150 ms of audio time.
  function note(h: Harness, f: number, seconds = 0.3, pause = 0.2): void {
    feed(h, pluck(f, 0, RATE, {seconds}))
    feed(h, silence(RATE, pause))
  }
  const A2 = 110
  const B2 = 123.47
  const A3 = 220

  async function listening(): Promise<Harness> {
    const h = harness()
    h.reader.start()
    await settle()
    return h
  }

  it("starts with an empty trail and no announcement", async () => {
    const h = await listening()
    expect(h.reader.viewState().trail).toEqual([])
    expect(h.reader.viewState().announced).toBeNull()
  })

  it("adds a stable note to the trail and notifies once", async () => {
    const h = await listening()
    const states: Array<readonly number[]> = []
    h.reader.onChange(s => states.push(s.trail))
    feed(h, pluck(A2, 0, RATE, {seconds: 0.6}))
    expect(h.reader.viewState().trail).toEqual([45])
    expect(h.reader.viewState().announced).toBe(45)
    expect(states).toEqual([[45]])
  })

  it("never lets a passing note under 150 ms into the trail", async () => {
    const h = await listening()
    note(h, A2, 0.08)
    expect(h.reader.viewState().trail).toEqual([])
    expect(h.reader.viewState().announced).toBeNull()
  })

  it("keeps A2 B2 A2 in full and announces only when the note differs", async () => {
    const h = await listening()
    const announced: Array<number | null> = []
    h.reader.onChange(s => announced.push(s.announced))
    note(h, A2)
    note(h, B2)
    note(h, A2)
    expect(h.reader.viewState().trail).toEqual([45, 47, 45])
    expect(announced).toEqual([45, 47, 45])
  })

  it("does not repeat the newest entry nor announce it twice", async () => {
    const h = await listening()
    let calls = 0
    h.reader.onChange(() => calls++)
    note(h, A2)
    note(h, A2)
    expect(h.reader.viewState().trail).toEqual([45])
    expect(calls).toBe(1)
  })

  it("adds A2 then A3", async () => {
    const h = await listening()
    note(h, A2)
    note(h, A3)
    expect(h.reader.viewState().trail).toEqual([45, 57])
  })

  it("leaves the trail intact when the reading clears after silence (US2-8)", async () => {
    const h = await listening()
    note(h, A2)
    feed(h, silence(RATE, 1.5))
    expect(h.reader.viewState().reading).toBeNull()
    expect(h.reader.viewState().trail).toEqual([45])
    expect(h.reader.viewState().announced).toBe(45)
  })

  it("clears the trail and the announcement on stop()", async () => {
    const h = await listening()
    note(h, A2)
    h.reader.stop()
    expect(h.reader.viewState().trail).toEqual([])
    expect(h.reader.viewState().announced).toBeNull()
  })

  it("clears the trail and the announcement on reset()", async () => {
    const h = await listening()
    note(h, A2)
    h.reader.reset()
    expect(h.reader.viewState().trail).toEqual([])
    expect(h.reader.viewState().announced).toBeNull()
  })

  it("clears the trail on destroy()", async () => {
    const h = await listening()
    note(h, A2)
    h.reader.destroy()
    expect(h.reader.viewState().trail).toEqual([])
    expect(h.reader.viewState().announced).toBeNull()
  })

  it("announces the same note again after a stop and a new start", async () => {
    const h = await listening()
    note(h, A2)
    h.reader.stop()
    h.reader.start()
    await settle()
    note(h, A2)
    expect(h.reader.viewState().trail).toEqual([45])
    expect(h.reader.viewState().announced).toBe(45)
  })

  it("keeps midi numbers, so a spelling change renames the entries", async () => {
    const h = await listening()
    note(h, 77.78)
    expect(h.reader.viewState().trail).toEqual([39])
    h.reader.setSpelling("flat")
    expect(h.reader.viewState().trail).toEqual([39])
    expect(h.reader.viewState().spelling).toBe("flat")
  })
})

describe("NoteReader failures (US4)", () => {
  it.each(["denied", "missing", "in_use", "unsupported"] as const)("%s is kept as the error cause", async cause => {
    const h = harness({reject: cause})
    h.reader.start()
    await settle()
    expect(h.reader.viewState()).toMatchObject({phase: "error", error: cause, reading: null, trail: []})
    expect(h.mic.open).toBe(false)
  })

  it("start() from error retries and clears the error", async () => {
    const h = harness({reject: "denied"})
    h.reader.start()
    await settle()
    h.mic.reject = undefined
    h.reader.start()
    expect(h.reader.viewState()).toMatchObject({phase: "starting", error: null})
    await settle()
    expect(h.mic.calls).toBe(2)
    expect(h.reader.viewState().phase).toBe("listening")
  })

  it("a refusal on the first allow() shows the error, never the explanation", async () => {
    const mic = new FakeMicrophone({sampleRate: RATE, reject: "denied"})
    const reader = new NoteReader({microphone: mic.factory, storage: new MemoryStorage(), frame: cb => cb()})
    expect(reader.viewState().phase).toBe("explain")
    reader.allow()
    await settle()
    expect(reader.viewState()).toMatchObject({phase: "error", error: "denied"})
  })

  it("a disconnected device returns to start with a notice and does not restart", async () => {
    const h = harness()
    h.reader.start()
    await settle()
    h.mic.end()
    expect(h.reader.viewState()).toMatchObject({phase: "start", notice: "disconnected", reading: null, trail: []})
    expect(h.mic.open).toBe(false)
    await settle()
    expect(h.mic.calls).toBe(1)
    h.reader.start()
    await settle()
    expect(h.reader.viewState()).toMatchObject({phase: "listening", notice: null})
  })

  it("reset() clears the error and the notice", async () => {
    const h = harness({reject: "missing"})
    h.reader.start()
    await settle()
    h.reader.reset()
    expect(h.reader.viewState()).toMatchObject({phase: "start", error: null})

    const g = harness()
    g.reader.start()
    await settle()
    g.mic.end()
    g.reader.reset()
    expect(g.reader.viewState()).toMatchObject({phase: "start", notice: null})
  })

  it("the ambient flag is stored and notifies only while listening", async () => {
    const h = harness()
    const states: boolean[] = []
    h.reader.onChange(s => states.push(s.ambient))
    h.reader.setAmbient(true)
    expect(h.reader.viewState().ambient).toBe(true)
    expect(states).toEqual([])
    h.reader.start()
    await settle()
    states.length = 0
    h.reader.setAmbient(true)
    expect(states).toEqual([])
    h.reader.setAmbient(false)
    expect(states).toEqual([false])
    expect(h.reader.viewState().ambient).toBe(false)
  })

  it("touches no other tool: only the microphone factory is called", async () => {
    const h = harness({reject: "denied"})
    h.reader.start()
    await settle()
    expect(h.mic.calls).toBe(1)
    expect(h.readings).toEqual([])
  })
})

describe("feature use signal (058)", () => {
  beforeEach(() => vi.mocked(recordFeatureUse).mockClear())

  it("fires once when listening begins, not before the press", async () => {
    const h = harness({hold: true})
    expect(recordFeatureUse).not.toHaveBeenCalled()
    h.reader.start()
    expect(recordFeatureUse).not.toHaveBeenCalled()
    h.mic.release()
    await settle()
    expect(recordFeatureUse).toHaveBeenCalledExactlyOnceWith("note_reader")
  })

  it("does not fire when the microphone is denied", async () => {
    const h = harness({reject: "denied"})
    h.reader.start()
    await settle()
    expect(h.reader.viewState().phase).toBe("error")
    expect(recordFeatureUse).not.toHaveBeenCalled()
  })
})
