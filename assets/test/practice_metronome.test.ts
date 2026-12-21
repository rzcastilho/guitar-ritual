import {describe, expect, it, vi} from "vitest"
import {PracticeAudio, type AudioContextLike, type OscillatorLike} from "../js/practice/audio"
import {BEATS, Metronome, type Beat, type Signature} from "../js/practice/metronome"
import {programFor, type TrainerSettings} from "../js/practice/speed_trainer"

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

/** Like `run`, but also paints a frame per tick so heard beats and the end are reported. */
function runFrames(env: ReturnType<typeof setup>, seconds: number, gap = 1 / 60) {
  let elapsed = 0
  while (elapsed < seconds) {
    env.ctx.advance(gap)
    elapsed += gap
    env.tick()
    env.paint()
  }
}

/** The ideal piecewise grid of a run: each bar at its program tempo, bars of `beats` beats. */
function idealGrid(first: number, beats: number, program: (bar: number) => number, count: number) {
  const out: {time: number; bpm: number; bar: number; beat: number}[] = []
  let time = first
  for (let i = 0; i < count; i++) {
    const bar = Math.floor(i / beats)
    const bpm = program(bar)
    out.push({time, bpm, bar, beat: i % beats})
    time += 60 / bpm
  }
  return out
}

const ladder = (bar: number) => [60, 90, 120, 100, 200, 40][bar % 6]
const stepProgram = (bar: number) => 60 + 5 * Math.min(Math.floor(bar / 2), 4)

describe("Metronome bar program (052)", () => {
  it("changes tempo only on a downbeat, at exactly the old grid's next beat time", async () => {
    const env = setup()
    env.metronome.setProgram(ladder)
    await env.metronome.start()
    run(env, 40)
    const t = times(env.ctx)
    const grid = idealGrid(t[0], 4, ladder, t.length)
    expect(t.length).toBeGreaterThan(40)
    grid.forEach((g, i) => expect(t[i], `click ${i}`).toBeCloseTo(g.time, 9))
    // The click that opens bar k is the previous click plus the previous bar's interval.
    for (let bar = 1; bar * 4 < t.length; bar++) {
      expect(t[bar * 4] - t[bar * 4 - 1]).toBeCloseTo(60 / ladder(bar - 1), 9)
    }
    env.ctx.clicks.forEach((c, i) => expect(c.freq).toBe(i % 4 === 0 ? 1760 : 1000))
  })

  for (const signature of ["4/4", "3/4", "6/8", "2/4"] as Signature[]) {
    it(`plays 2 × ${BEATS[signature]} clicks per step in ${signature} (US1-3)`, async () => {
      const env = setup()
      const beats = BEATS[signature]
      env.metronome.setSignature(signature)
      env.metronome.setProgram(stepProgram)
      await env.metronome.start()
      run(env, 80)
      const t = times(env.ctx)
      expect(t.length).toBeGreaterThan(10 * beats)
      for (let step = 0; step < 5; step++) {
        const interval = 60 / (60 + 5 * step)
        const inStep = t.slice(0, 10 * beats).filter((time, i) => i < t.length - 1 && Math.abs(t[i + 1] - time - interval) < 1e-9)
        expect(inStep).toHaveLength(2 * beats)
      }
    })
  }

  const settings = (over: Partial<TrainerSettings>): TrainerSettings => ({
    startBpm: 40,
    targetBpm: 240,
    increment: 1,
    barsPerStep: 1,
    atTarget: "hold",
    ...over,
  })
  for (const [label, trainer] of [
    ["40→240 +1 every bar", settings({})],
    ["60→240 +20 every 2 bars", settings({startBpm: 60, increment: 20, barsPerStep: 2})],
  ] as const) {
    it(`keeps every interval within 5 ms and drifts under one click over 600 s, ${label}, with a 60 s hidden gap (FR-009, SC-002)`, async () => {
      let hidden = false
      const env = setup({hidden: () => hidden})
      const program = programFor(trainer) as (bar: number) => number
      env.metronome.setProgram(program)
      await env.metronome.start()
      let seed = 11
      const jitter = () => ((seed = (seed * 1103515245 + 12345) % 2147483648) / 2147483648) * 0.04
      run(env, 200, 0.02, jitter)
      hidden = true
      env.visibility()
      for (const gap of [1, 30, 60, 5]) {
        env.ctx.advance(gap)
        env.tick()
      }
      hidden = false
      env.visibility()
      run(env, 300, 0.02, jitter)
      const t = times(env.ctx)
      const grid = idealGrid(t[0], 4, program, t.length)
      expect(t[t.length - 1] - t[0]).toBeGreaterThan(590)
      expect(new Set(t).size).toBe(t.length)
      for (let i = 1; i < t.length; i++) {
        expect(Math.abs(t[i] - t[i - 1] - 60 / grid[i - 1].bpm), `interval ${i}`).toBeLessThan(0.005)
      }
      const last = t.length - 1
      expect(Math.abs(t[last] - grid[last].time)).toBeLessThan(60 / grid[last].bpm)
    })
  }

  it("lands the changes on the right downbeats with 75 s scheduled ahead", async () => {
    const env = setup({hidden: () => true})
    env.metronome.setProgram(stepProgram)
    await env.metronome.start()
    env.tick()
    const t = times(env.ctx)
    expect(t[t.length - 1] - t[0]).toBeGreaterThan(70)
    const grid = idealGrid(t[0], 4, stepProgram, t.length)
    grid.forEach((g, i) => expect(t[i], `click ${i}`).toBeCloseTo(g.time, 9))
    expect(new Set(grid.map(g => g.bpm)).size).toBe(5)
  })

  it("schedules nothing at or after the end bar and fires onEnd once", async () => {
    const env = setup({hidden: () => true})
    const ended = vi.fn()
    env.metronome.onEnd(ended)
    env.metronome.setProgram(bar => (bar < 3 ? 120 : null))
    await env.metronome.start()
    env.tick()
    const t = times(env.ctx)
    expect(t).toHaveLength(12)
    const endTime = t[0] + 12 * 0.5
    runFrames(env, 2)
    expect(ended).not.toHaveBeenCalled() // the last bar is still playing
    runFrames(env, endTime - env.ctx.currentTime + 0.1)
    expect(ended).toHaveBeenCalledTimes(1)
    runFrames(env, 10)
    expect(ended).toHaveBeenCalledTimes(1)
    expect(times(env.ctx)).toHaveLength(12)
  })

  it("re-derives the end after the long horizon is trimmed when the tab shows again", async () => {
    let hidden = true
    const env = setup({hidden: () => hidden})
    const ended = vi.fn()
    env.metronome.onEnd(ended)
    env.metronome.setProgram(bar => (bar < 4 ? 120 : null))
    await env.metronome.start()
    env.tick()
    env.ctx.advance(0.3)
    hidden = false
    env.visibility()
    runFrames(env, 12)
    expect(times(env.ctx)).toHaveLength(16)
    expect(ended).toHaveBeenCalledTimes(1)
  })

  it("setProgram(null) then setBpm cancels every click after the next and rewinds the bar (FR-012, FR-013)", async () => {
    const env = setup({hidden: () => true})
    const beats: Beat[] = []
    const cancelled: number[] = []
    env.metronome.onBeat(b => beats.push(b))
    env.metronome.onCancelled(time => cancelled.push(time))
    env.metronome.setProgram(ladder)
    await env.metronome.start()
    env.tick()
    runFrames(env, 5)
    const next = env.ctx.clicks.find(c => c.start > env.ctx.currentTime)!
    env.metronome.setProgram(null)
    env.metronome.setBpm(120)
    expect(cancelled.length).toBeGreaterThan(10)
    expect(cancelled.every(time => time > next.start)).toBe(true)
    runFrames(env, 10)
    const t = times(env.ctx)
    const at = t.indexOf(next.start)
    for (let k = at + 1; k < t.length; k++) expect(t[k] - t[k - 1]).toBeCloseTo(0.5, 6)
    expect(new Set(t).size).toBe(t.length)
    beats.forEach(b => expect(b.bar).toBe(Math.floor(b.index / 4)))
    expect(beats.at(-1)!.bpm).toBe(120)
    expect(beats.at(-1)!.index).toBeGreaterThan(at)
  })

  it("applies a signature change at the next measure and keeps counting bars", async () => {
    const env = setup()
    const beats: Beat[] = []
    env.metronome.onBeat(b => beats.push(b))
    const program = (bar: number) => 120 + 20 * Math.floor(bar / 2)
    env.metronome.setProgram(program)
    await env.metronome.start()
    runFrames(env, 0.7) // mid first 4/4 measure
    env.metronome.setSignature("6/8")
    runFrames(env, 20)
    const downbeats = beats.filter(b => b.beat === 0)
    expect(downbeats.map(b => b.bar)).toEqual(downbeats.map((_, i) => i))
    expect(downbeats[0].beats).toBe(4)
    expect(downbeats[1].beats).toBe(6)
    expect(downbeats.length).toBeGreaterThan(5)
    // The step counts bars, whichever signature each has: two bars per tempo.
    beats.forEach(b => expect(b.bpm).toBe(program(b.bar)))
    const perBar = (bar: number) => beats.filter(b => b.bar === bar).length
    expect(perBar(0)).toBe(4)
    expect(perBar(1)).toBe(6)
    expect(perBar(2)).toBe(6)
  })

  it("follows the program on the blocked visual clock and keeps bar and tempo when audio starts (FR-018, US5-2)", async () => {
    const env = setup({blocked: true})
    const beats: Beat[] = []
    const program = (bar: number) => Math.min(120 + 60 * bar, 240)
    env.metronome.setProgram(program)
    env.metronome.onBeat(b => beats.push(b))
    vi.useFakeTimers()
    const started = env.metronome.start()
    await vi.advanceTimersByTimeAsync(1100)
    await started
    vi.useRealTimers()
    expect(env.metronome.soundState).toBe("blocked")
    for (let i = 0; i < 60 * 7; i++) {
      env.ctx.advance(1 / 60)
      env.paint()
    }
    expect(beats.length).toBeGreaterThan(12)
    beats.forEach((b, i) => {
      expect(b.bar).toBe(Math.floor(i / 4))
      expect(b.bpm).toBe(program(b.bar))
    })
    for (let i = 1; i < beats.length; i++) {
      expect(beats[i].heardAt! - beats[i - 1].heardAt!).toBeCloseTo(60000 / beats[i - 1].bpm, 3)
    }
    const before = beats.length
    env.ctx.release!()
    expect(env.metronome.soundState).toBe("running")
    runFrames(env, 4)
    expect(beats.length).toBeGreaterThan(before + 8)
    beats.forEach((b, i) => {
      expect(b.bar, `beat ${i}`).toBe(Math.floor(i / 4))
      expect(b.bpm).toBe(program(b.bar))
    })
    const t = times(env.ctx)
    for (let i = 1; i < t.length; i++) expect(t[i] - t[i - 1]).toBeCloseTo(0.25, 3)
  })

  it("ends the blocked visual clock at a null bar", async () => {
    const env = setup({blocked: true})
    const beats: Beat[] = []
    const ended = vi.fn()
    env.metronome.onBeat(b => beats.push(b))
    env.metronome.onEnd(ended)
    env.metronome.setProgram(bar => (bar < 2 ? 240 : null))
    vi.useFakeTimers()
    const started = env.metronome.start()
    await vi.advanceTimersByTimeAsync(1100)
    await started
    vi.useRealTimers()
    for (let i = 0; i < 60 * 6; i++) {
      env.ctx.advance(1 / 60)
      env.paint()
    }
    expect(beats).toHaveLength(8)
    expect(ended).toHaveBeenCalledTimes(1)
  })

  it("schedules the same click times muted or not (US5-1)", async () => {
    const plain = setup()
    const muted = setup()
    muted.metronome.setMuted("media", true)
    for (const env of [plain, muted]) {
      env.metronome.setProgram(ladder)
      await env.metronome.start()
      run(env, 40)
    }
    expect(times(muted.ctx)).toEqual(times(plain.ctx))
    expect(muted.ctx.busGains[0]?.value).toBe(0)
  })

  it("without a program numbers the bars and reports the fixed tempo (SC-007)", async () => {
    const env = setup()
    const beats: Beat[] = []
    env.metronome.onBeat(b => beats.push(b))
    env.metronome.setBpm(120)
    await env.metronome.start()
    runFrames(env, 10)
    expect(beats.length).toBeGreaterThan(15)
    beats.forEach(b => {
      expect(b.bar).toBe(Math.floor(b.index / 4))
      expect(b.bpm).toBe(120)
    })
  })

  it("stop clears the program and the bar counter", async () => {
    const env = setup()
    env.metronome.setProgram(ladder)
    await env.metronome.start()
    run(env, 10)
    env.metronome.stop()
    const beats: Beat[] = []
    env.metronome.onBeat(b => beats.push(b))
    env.metronome.setBpm(100)
    await env.metronome.start()
    runFrames(env, 5)
    expect(beats[0].bar).toBe(0)
    beats.forEach(b => expect(b.bpm).toBe(100))
  })
})
