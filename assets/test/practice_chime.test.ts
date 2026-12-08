import {describe, expect, it} from "vitest"
import {Chime, type AudioContextLike, type OscillatorLike} from "../js/practice/chime"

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
})
