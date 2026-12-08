import {describe, expect, it} from "vitest"
import {Chime} from "../js/practice/chime"
import {PracticeAudio, type AudioContextLike, type OscillatorLike} from "../js/practice/audio"

class FakeContext implements AudioContextLike {
  currentTime = 100
  destination = {}
  oscillators: (OscillatorLike & {starts: number[]; stops: number[]})[] = []
  resumed = 0
  constructor(public state: string) {}
  async resume() {
    this.resumed += 1
    this.state = "running"
  }
  createOscillator() {
    const osc = {
      frequency: {value: 0},
      type: "",
      onended: null as (() => void) | null,
      starts: [] as number[],
      stops: [] as number[],
      connect: () => undefined,
      disconnect: () => undefined,
      start: (when = 0) => void osc.starts.push(when),
      stop: (when = 0) => void osc.stops.push(when),
    }
    this.oscillators.push(osc)
    return osc
  }
  createGain() {
    return {
      gain: {setValueAtTime: () => undefined, linearRampToValueAtTime: () => undefined},
      connect: () => undefined,
      disconnect: () => undefined,
    }
  }
}

function chimeWith(ctx: FakeContext | null) {
  const statuses: string[] = []
  const chime = new Chime({createContext: () => ctx, onStatus: s => statuses.push(s)})
  return {chime, statuses}
}

describe("Chime", () => {
  it("is scheduled at the deadline on the audio clock", () => {
    const ctx = new FakeContext("running")
    const {chime} = chimeWith(ctx)
    chime.unlock()
    chime.schedule(90_000)
    expect(chime.status).toBe("scheduled")
    expect(ctx.oscillators[0].starts[0]).toBe(190)
  })

  it("is cancelled by pause, selection, completion and restart", () => {
    const ctx = new FakeContext("running")
    const {chime, statuses} = chimeWith(ctx)
    chime.unlock()
    chime.schedule(60_000)
    chime.cancel()
    expect(ctx.oscillators.every(o => o.stops.includes(0))).toBe(true)
    expect(chime.status).toBe("idle")
    expect(statuses).toEqual(["scheduled", "idle"])
  })

  it("reports played when the last tone ends", () => {
    const ctx = new FakeContext("running")
    const {chime} = chimeWith(ctx)
    chime.unlock()
    chime.schedule(1000)
    ctx.oscillators.at(-1)!.onended?.()
    expect(chime.status).toBe("played")
  })

  it("is blocked when the context is not running or missing", () => {
    const suspended = new FakeContext("suspended")
    suspended.resume = async () => undefined
    const a = chimeWith(suspended)
    a.chime.unlock()
    a.chime.schedule(1000)
    expect(a.chime.status).toBe("blocked")
    expect(suspended.oscillators).toHaveLength(0)

    const b = chimeWith(null)
    b.chime.unlock()
    b.chime.schedule(1000)
    expect(b.chime.status).toBe("blocked")
  })

  it("uses the shared audio context instead of creating its own", () => {
    const ctx = new FakeContext("running")
    const audio = new PracticeAudio({createContext: () => ctx})
    const chime = new Chime({audio, createContext: () => null})
    chime.unlock()
    chime.schedule(1000)
    expect(chime.status).toBe("scheduled")
    expect(audio.context).toBe(ctx)
  })
})

describe("PracticeAudio", () => {
  it("creates the context lazily, once, and resumes it on unlock", async () => {
    let created = 0
    const ctx = new FakeContext("suspended")
    const audio = new PracticeAudio({createContext: () => (created += 1, ctx)})
    expect(audio.context).toBeNull()
    expect(await audio.unlock()).toBe(true)
    expect(await audio.unlock()).toBe(true)
    expect(created).toBe(1)
    expect(ctx.resumed).toBe(1)
    expect(audio.running).toBe(true)
  })

  it("resolves false when the context never reaches running within the timeout", async () => {
    const ctx = new FakeContext("suspended")
    ctx.resume = () => new Promise(() => undefined)
    const audio = new PracticeAudio({createContext: () => ctx})
    expect(await audio.unlock(20)).toBe(false)
    expect(audio.running).toBe(false)
  })

  it("resolves false without Web Audio", async () => {
    expect(await new PracticeAudio({createContext: () => null}).unlock()).toBe(false)
  })

  it("reports statechange events until unsubscribed", async () => {
    const ctx = new FakeContext("suspended") as FakeContext & {
      addEventListener: (type: string, cb: () => void) => void
    }
    let fire = () => {}
    ctx.addEventListener = (_type, cb) => void (fire = cb)
    const audio = new PracticeAudio({createContext: () => ctx})
    const seen: boolean[] = []
    const off = audio.onStateChange(running => seen.push(running))
    await audio.unlock()
    fire()
    ctx.state = "suspended"
    fire()
    off()
    fire()
    expect(seen).toEqual([true, false])
  })
})
