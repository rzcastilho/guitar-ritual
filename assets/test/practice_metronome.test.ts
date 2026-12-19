import {describe, expect, it, vi} from "vitest"
import {PracticeAudio, type AudioContextLike, type OscillatorLike} from "../js/practice/audio"
import {Metronome, type Beat} from "../js/practice/metronome"

type Click = {start: number; freq: number; stopped: boolean}

/** A fake audio clock the test advances by hand. */
class FakeContext implements AudioContextLike {
  currentTime = 10
  destination = {}
  state = "running"
  clicks: Click[] = []
  perf = 5000
  async resume() {
    this.state = "running"
  }
  getOutputTimestamp() {
    return {contextTime: this.currentTime, performanceTime: this.perf}
  }
  createOscillator(): OscillatorLike {
    const click: Click = {start: -1, freq: 0, stopped: false}
    const osc: OscillatorLike = {
      frequency: {value: 0},
      type: "",
      onended: null,
      connect: () => undefined,
      disconnect: () => undefined,
      start: (when = 0) => {
        click.start = when
        click.freq = osc.frequency.value
        this.clicks.push(click)
      },
      stop: (when = 0) => {
        if (when === 0) click.stopped = true
      },
    }
    return osc
  }
  busGains: {value: number; when: number}[] = []
  createGain() {
    const busGains = this.busGains
    return {
      gain: {
        setValueAtTime: (value: number, when: number) => void busGains.push({value, when}),
        linearRampToValueAtTime: () => undefined,
      },
      connect: () => undefined,
      disconnect: () => undefined,
    }
  }
  /** Moves the audio clock and the presentation clock together. */
  advance(seconds: number) {
    this.currentTime += seconds
    this.perf += seconds * 1000
  }
}

/** A context that stays suspended until the test lets it run. */
class BlockedContext extends FakeContext {
  state = "suspended"
  private readonly listeners = new Set<() => void>()
  async resume() {
    // never resolves in time: the browser keeps the context locked
    await new Promise(() => undefined)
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
}

function setup(options: {hidden?: () => boolean; blocked?: boolean} = {}) {
  const ctx = options.blocked ? new BlockedContext() : new FakeContext()
  let driverFn: (() => void) | null = null
  const frames: ((now: number) => void)[] = []
  let visibility: (() => void) | null = null
  const audio = new PracticeAudio({createContext: () => ctx})
  const metronome = new Metronome({
    audio,
    driver: {every: (_ms, fn) => ((driverFn = fn), () => (driverFn = null))},
    hidden: options.hidden ?? (() => false),
    onVisibility: cb => ((visibility = cb), () => undefined),
    frame: cb => frames.push(cb),
    cancelFrame: () => undefined,
    visualNow: () => ctx.perf,
  })
  const tick = () => driverFn?.()
  const paint = () => {
    const cb = frames.splice(0)
    for (const f of cb) f(ctx.perf)
  }
  return {ctx: ctx as FakeContext & Partial<BlockedContext>, metronome, tick, paint, visibility: () => visibility?.()}
}

/** Runs `seconds` of simulated time with the driver firing every `gap` seconds. */
function run(env: ReturnType<typeof setup>, seconds: number, gap = 0.025, jitter: () => number = () => 0) {
  let elapsed = 0
  while (elapsed < seconds) {
    const step = gap + jitter()
    env.ctx.advance(step)
    elapsed += step
    env.tick()
  }
}

/** Start times of the clicks that were not cancelled. */
const times = (ctx: FakeContext) => ctx.clicks.filter(c => !c.stopped).map(c => c.start)

describe("Metronome grid", () => {
  for (const bpm of [40, 120, 240]) {
    it(`keeps intervals within 5 ms and no drift at ${bpm} bpm over 600 s with a jittery driver`, async () => {
      const env = setup()
      env.metronome.setBpm(bpm)
      await env.metronome.start()
      let seed = 7
      const jitter = () => ((seed = (seed * 1103515245 + 12345) % 2147483648) / 2147483648) * 0.04
      run(env, 600, 0.02, jitter)
      const t = times(env.ctx)
      const interval = 60 / bpm
      expect(t.length).toBeGreaterThanOrEqual(Math.floor(600 / interval) - 1)
      for (let i = 1; i < t.length; i++) expect(Math.abs(t[i] - t[i - 1] - interval)).toBeLessThan(0.005)
      const drift = t[t.length - 1] - t[0] - (t.length - 1) * interval
      expect(Math.abs(drift)).toBeLessThan(interval)
    })
  }

  it("loses and doubles no click while hidden with driver gaps up to 60 s", async () => {
    let hidden = false
    const env = setup({hidden: () => hidden})
    await env.metronome.start()
    run(env, 5)
    hidden = true
    env.visibility()
    for (const gap of [1, 30, 60, 5, 60]) {
      env.ctx.advance(gap)
      env.tick()
    }
    hidden = false
    env.visibility()
    run(env, 5)
    const t = times(env.ctx)
    const interval = 0.6
    for (let i = 1; i < t.length; i++) expect(Math.abs(t[i] - t[i - 1] - interval)).toBeLessThan(0.005)
    expect(new Set(t).size).toBe(t.length)
  })

  it("accents beat 0 of each measure", async () => {
    const env = setup()
    env.metronome.setBpm(240)
    await env.metronome.start()
    run(env, 3)
    env.ctx.clicks.forEach((c, i) => expect(c.freq).toBe(i % 4 === 0 ? 1760 : 1000))
  })

  it("re-anchors on setBpm: the next click keeps its time, later ones use the new interval", async () => {
    const env = setup()
    env.metronome.setBpm(60)
    await env.metronome.start()
    run(env, 3.98)
    const next = env.ctx.clicks.find(c => c.start > env.ctx.currentTime)
    const before = next?.start
    env.metronome.setBpm(120)
    run(env, 5)
    const t = times(env.ctx)
    expect(t).toContain(before)
    const i = t.indexOf(before!)
    for (let k = i + 1; k < t.length; k++) expect(t[k] - t[k - 1]).toBeCloseTo(0.5, 3)
    expect(new Set(t).size).toBe(t.length)
  })

  it("keeps running across a variation tempo switch: interval within 5 ms, no drift of one click over 10 minutes (049)", async () => {
    const env = setup()
    env.metronome.setBpm(90)
    await env.metronome.start()
    run(env, 20)
    env.metronome.setBpm(96) // the player switched to a variation with a hint
    expect(env.metronome.on).toBe(true)
    const switchedAt = env.ctx.currentTime
    run(env, 600)
    const after = times(env.ctx).filter(time => time > switchedAt + 1)
    const interval = 60 / 96
    for (let k = 1; k < after.length; k++) expect(Math.abs(after[k] - after[k - 1] - interval)).toBeLessThan(0.005)
    // Clicks stay on one grid: the last one is within one click of where the first predicts it.
    const predicted = after[0] + (after.length - 1) * interval
    expect(Math.abs(after[after.length - 1] - predicted)).toBeLessThan(interval)
    expect(new Set(times(env.ctx)).size).toBe(times(env.ctx).length)
  })

  it("applies a new time signature at the next measure start", async () => {
    const env = setup()
    env.metronome.setBpm(240)
    await env.metronome.start()
    run(env, 0.6) // mid first 4/4 measure
    env.metronome.setSignature("6/8")
    run(env, 4)
    const accents = env.ctx.clicks.map((c, i) => (c.freq === 1760 ? i : -1)).filter(i => i >= 0)
    expect(accents[0]).toBe(0)
    expect(accents[1]).toBe(4) // the running 4/4 measure finished with 4 beats
    expect(accents[2] - accents[1]).toBe(6)
    expect(accents[3] - accents[2]).toBe(6)
  })

  it("stops and cancels the scheduled clicks", async () => {
    const env = setup({hidden: () => true})
    await env.metronome.start()
    env.tick()
    const count = env.ctx.clicks.length
    expect(count).toBeGreaterThan(50)
    env.metronome.stop()
    expect(env.ctx.clicks.every(c => c.stopped)).toBe(true)
    run(env, 2)
    expect(env.ctx.clicks.length).toBe(count)
  })
})

describe("Metronome indicator", () => {
  it("fires onBeat once the beat is heard, within one frame", async () => {
    const env = setup()
    const beats: {beat: Beat; at: number}[] = []
    env.metronome.onBeat(beat => beats.push({beat, at: env.ctx.perf}))
    env.metronome.setBpm(120)
    await env.metronome.start()
    for (let i = 0; i < 240; i++) {
      env.ctx.advance(1 / 60)
      env.tick()
      env.paint()
    }
    expect(beats.length).toBeGreaterThanOrEqual(7)
    const startPerf = 5000
    beats.forEach(({beat, at}, i) => {
      const heard = startPerf + (beat.time - 10) * 1000
      expect(at - heard).toBeGreaterThanOrEqual(-0.001)
      expect(at - heard).toBeLessThanOrEqual(16.7 + 0.001)
      expect(beat.beat).toBe(i % 4)
      expect(beat.beats).toBe(4)
    })
  })
})

describe("Metronome mute (R-09)", () => {
  it("changes only the bus gain, within one currentTime step, and never moves a click", async () => {
    const env = setup()
    await env.metronome.start()
    run(env, 2)
    const before = times(env.ctx)
    const startedBefore = env.ctx.clicks.length
    env.ctx.busGains.length = 0
    const at = env.ctx.currentTime
    env.metronome.setMuted("media", true)
    expect(env.ctx.busGains).toEqual([{value: 0, when: at}])
    expect(times(env.ctx)).toEqual(before)
    expect(env.ctx.clicks.length).toBe(startedBefore)
    run(env, 2)
    const t = times(env.ctx)
    for (let i = 1; i < t.length; i++) expect(Math.abs(t[i] - t[i - 1] - 0.6)).toBeLessThan(0.005)
    env.metronome.setMuted("media", false)
    expect(env.ctx.busGains.at(-1)).toEqual({value: 1, when: env.ctx.currentTime})
  })

  it("keeps the indicator running while muted", async () => {
    const env = setup()
    const beats: Beat[] = []
    env.metronome.onBeat(b => beats.push(b))
    await env.metronome.start()
    env.metronome.setMuted("media", true)
    for (let i = 0; i < 40; i++) {
      env.ctx.advance(0.05)
      env.tick()
      env.paint()
    }
    expect(beats.length).toBeGreaterThan(2)
  })

  it("starts silent when muted before the clicks begin", async () => {
    const env = setup()
    env.metronome.setMuted("media", true)
    await env.metronome.start()
    expect(env.ctx.busGains[0]?.value).toBe(0)
  })
})

describe("Metronome blocked audio (R-08)", () => {
  async function startBlocked(env: ReturnType<typeof setup>) {
    vi.useFakeTimers()
    const started = env.metronome.start()
    await vi.advanceTimersByTimeAsync(1100)
    await started
    vi.useRealTimers()
  }

  it("reports blocked and keeps the indicator running from the visual clock at tempo", async () => {
    const env = setup({blocked: true})
    const beats: Beat[] = []
    env.metronome.onBeat(b => beats.push(b))
    env.metronome.setBpm(120)
    await startBlocked(env)
    expect(env.metronome.soundState).toBe("blocked")
    for (let i = 0; i < 240; i++) {
      env.ctx.advance(1 / 60)
      env.tick()
      env.paint()
    }
    expect(env.ctx.clicks).toHaveLength(0)
    expect(beats.length).toBeGreaterThanOrEqual(7)
    expect(beats.map(b => b.beat).slice(0, 5)).toEqual([0, 1, 2, 3, 0])
    for (let i = 1; i < beats.length; i++) expect(Math.abs(beats[i].heardAt! - beats[i - 1].heardAt! - 500)).toBeLessThan(0.001)
  })

  it("re-anchors on the audio clock at the next beat when the context starts running", async () => {
    const env = setup({blocked: true})
    const beats: Beat[] = []
    env.metronome.onBeat(b => beats.push(b))
    await startBlocked(env)
    for (let i = 0; i < 70; i++) {
      env.ctx.advance(1 / 60)
      env.paint()
    }
    const last = beats.at(-1)!
    const sounds: string[] = []
    env.metronome.onSoundState(s => sounds.push(s))
    env.ctx.release!()
    expect(sounds).toEqual(["running"])
    env.tick()
    expect(env.ctx.clicks.length).toBeGreaterThan(0)
    expect(env.ctx.clicks[0].freq).toBe((last.beat + 1) % 4 === 0 ? 1760 : 1000)
  })

  it("stops the visual clock on stop", async () => {
    const env = setup({blocked: true})
    const beats: Beat[] = []
    env.metronome.onBeat(b => beats.push(b))
    await startBlocked(env)
    env.metronome.stop()
    expect(env.metronome.soundState).toBe("idle")
    env.ctx.advance(5)
    env.paint()
    expect(beats).toHaveLength(0)
  })
})
