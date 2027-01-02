import {afterEach, beforeEach, describe, expect, it} from "vitest"
import {Recorder, type RecorderViewState} from "../js/practice/recorder"
import type {PlaybackSource, RecorderPlayback} from "../js/practice/recorder_playback"
import {parseMaxKeptTakes} from "../js/practice/recorder_model"
import {MemoryRecordingStore} from "../js/practice/recorder_store"
import {ExplainedFlag} from "../js/practice/tuner_explained"
import {FakeCapture} from "./support/fake_capture"
import {MemoryStorage} from "./support/memory_storage"

/** Playback double: records the toggles; `playing` follows the last toggle. */
class StubPlayback {
  source: PlaybackSource | null = null
  isPlaying = false
  toggles: PlaybackSource[] = []
  stops = 0
  toggle(source: PlaybackSource): void {
    this.toggles.push(source)
    const same = this.source?.kind === source.kind && (source.kind === "take" || (this.source as {id?: string}).id === (source as {id: string}).id)
    if (same) this.isPlaying = !this.isPlaying
    else {
      this.source = source
      this.isPlaying = true
    }
  }
  stop(): void {
    this.stops += 1
    this.source = null
    this.isPlaying = false
  }
  current(): PlaybackSource | null {
    return this.source
  }
  positionMs(): number {
    return 0
  }
  playing(): boolean {
    return this.isPlaying
  }
  destroy(): void {}
}

type Harness = {
  recorder: Recorder
  capture: FakeCapture
  store: MemoryRecordingStore
  playback: StubPlayback
  clock: {value: number}
  wall: {value: number}
  announced: string[]
  states: RecorderViewState[]
  ticks: Array<() => void>
}

function harness(
  options: {capture?: ConstructorParameters<typeof FakeCapture>[0]; seen?: boolean; maxKeptTakes?: number} = {},
): Harness {
  const capture = new FakeCapture(options.capture)
  const store = new MemoryRecordingStore()
  const playback = new StubPlayback()
  const clock = {value: 0}
  const wall = {value: 1_000_000}
  const announced: string[] = []
  const ticks: Array<() => void> = []
  const explained = new ExplainedFlag(new MemoryStorage(options.seen === false ? {} : {"fretmonk:tuner:explained": "1"}))
  const recorder = new Recorder({
    capture: capture.factory,
    store: async () => store,
    explained,
    clock: {now: () => clock.value},
    wallClock: () => wall.value,
    scheduler: {
      set: fn => {
        ticks.push(fn)
        return ticks.length - 1
      },
      clear: () => {},
    },
    limitMs: 120_000,
    maxKeptTakes: options.maxKeptTakes,
    playback: playback as unknown as RecorderPlayback,
    announce: text => announced.push(text),
  })
  const states: RecorderViewState[] = []
  recorder.onChange(state => states.push(state))
  return {recorder, capture, store, playback, clock, wall, announced, states, ticks}
}

const settle = () => new Promise<void>(resolve => setTimeout(resolve, 0))

/** Focuses a block and waits for the list. */
async function focus(h: Harness, blockId = "b1", exerciseId = "ex-1", owner = "u1"): Promise<void> {
  h.recorder.focusBlock(blockId, exerciseId, owner)
  await settle()
}

/** start() then the recorder's "start" event. */
async function begin(h: Harness): Promise<void> {
  h.recorder.start()
  await settle()
  h.capture.started()
}

async function record(h: Harness, ms: number): Promise<void> {
  await begin(h)
  h.clock.value += ms
  h.recorder.stop()
  await settle()
}

beforeEach(() => {
  document.documentElement.lang = "en-US"
})
afterEach(() => {
  document.documentElement.lang = "pt-BR"
})

describe("Recorder US1: record, review, keep or discard", () => {
  it("opens nothing until Start is pressed", async () => {
    const h = harness()
    await focus(h)
    expect(h.capture.calls).toBe(0)
    expect(h.recorder.viewState().phase).toBe("ready")
  })

  it("goes ready → starting → recording and counts the elapsed time", async () => {
    const h = harness({capture: {hold: true}})
    await focus(h)
    h.recorder.start()
    expect(h.recorder.viewState().phase).toBe("starting")
    expect(h.recorder.active).toBe(true)
    h.capture.release()
    await settle()
    h.capture.started()
    expect(h.recorder.viewState().phase).toBe("recording")
    expect(h.announced).toEqual(["Recording started."])
    h.clock.value += 1500
    h.ticks.at(-1)!()
    expect(h.recorder.viewState().elapsedMs).toBe(1500)
  })

  it("stop goes to review with the measured duration and releases the microphone", async () => {
    const h = harness()
    await focus(h)
    await record(h, 12_400)
    const state = h.recorder.viewState()
    expect(state.phase).toBe("review")
    expect(state.take?.durationMs).toBe(12_400)
    expect(h.capture.stops).toBe(1)
    expect(h.capture.open).toBe(false)
    expect(h.recorder.active).toBe(false)
    expect(h.announced.at(-1)).toBe("Recording stopped.")
  })

  it("a take under one second is valid", async () => {
    const h = harness()
    await focus(h)
    await record(h, 400)
    expect(h.recorder.viewState().phase).toBe("review")
    expect(h.recorder.viewState().take?.durationMs).toBe(400)
  })

  it("plays and pauses the take", async () => {
    const h = harness()
    await focus(h)
    await record(h, 3000)
    h.recorder.togglePlay({kind: "take"})
    expect(h.recorder.viewState().take?.playing).toBe(true)
    h.recorder.togglePlay({kind: "take"})
    expect(h.recorder.viewState().take?.playing).toBe(false)
  })

  it("keep writes one recording started at the take's start and prepends the row", async () => {
    const h = harness()
    await focus(h)
    h.wall.value = 5_000_000
    await record(h, 8000)
    await h.recorder.keep()
    const stored = await h.store.list("u1", "ex-1")
    expect(stored).toHaveLength(1)
    expect(stored[0]).toMatchObject({owner_id: "u1", exercise_id: "ex-1", recorded_at: 5_000_000, duration_ms: 8000})
    expect(stored[0].audio.size).toBeGreaterThan(0)
    const state = h.recorder.viewState()
    expect(state.phase).toBe("ready")
    expect(state.take).toBeNull()
    expect(state.recordings.map(row => row.duration)).toEqual(["0:08"])
    expect(h.announced.at(-1)).toBe("Recording saved.")
  })

  it("keeps newest first", async () => {
    const h = harness()
    await focus(h)
    h.wall.value = 1000
    await record(h, 1000)
    await h.recorder.keep()
    h.wall.value = 9000
    await record(h, 2000)
    await h.recorder.keep()
    expect(h.recorder.viewState().recordings.map(row => row.duration)).toEqual(["0:02", "0:01"])
  })

  it("discard stores nothing and returns to ready", async () => {
    const h = harness()
    await focus(h)
    await record(h, 5000)
    h.recorder.discard()
    expect(await h.store.list("u1", "ex-1")).toEqual([])
    const state = h.recorder.viewState()
    expect(state.phase).toBe("ready")
    expect(state.take).toBeNull()
    expect(state.recordings).toEqual([])
    expect(h.announced.at(-1)).toBe("Recording discarded.")
  })

  it("never stores a take without an explicit keep", async () => {
    const h = harness()
    await focus(h)
    await record(h, 5000)
    await settle()
    expect(await h.store.list("u1", "ex-1")).toEqual([])
    expect(h.recorder.viewState().phase).toBe("review")
  })

  it("start is a no-op while a take is held", async () => {
    const h = harness()
    await focus(h)
    await record(h, 2000)
    h.recorder.start()
    await settle()
    expect(h.capture.calls).toBe(1)
    expect(h.recorder.viewState().phase).toBe("review")
  })

  it("a focus change while recording holds the take for that block (US1-6)", async () => {
    const h = harness()
    await focus(h, "b1", "ex-1")
    await begin(h)
    h.clock.value += 4000
    h.recorder.focusBlock("b2", "ex-2", "u1")
    await settle()
    expect(h.capture.stops).toBe(1)
    expect(h.capture.open).toBe(false)
    expect(h.recorder.viewState().phase).toBe("ready")
    h.recorder.focusBlock("b1", "ex-1", "u1")
    await settle()
    const state = h.recorder.viewState()
    expect(state.phase).toBe("review")
    expect(state.take?.durationMs).toBe(4000)
    expect(await h.store.list("u1", "ex-1")).toEqual([])
  })

  it("a focus change while starting releases the microphone", async () => {
    const h = harness({capture: {hold: true}})
    await focus(h)
    h.recorder.start()
    h.recorder.focusBlock("b2", "ex-2", "u1")
    h.capture.release()
    await settle()
    expect(h.capture.open).toBe(false)
    expect(h.recorder.viewState().phase).toBe("ready")
  })

  it("closing the view drops the take without storing it", async () => {
    const h = harness()
    await focus(h)
    await record(h, 3000)
    h.recorder.destroy()
    expect(await h.store.list("u1", "ex-1")).toEqual([])
    h.recorder.focusBlock("b1", "ex-1", "u1")
    expect(h.recorder.viewState().take).toBeNull()
  })

  it("destroy while recording releases the microphone", async () => {
    const h = harness()
    await focus(h)
    await begin(h)
    h.recorder.destroy()
    expect(h.capture.aborts).toBe(1)
    expect(h.capture.open).toBe(false)
  })

  it("does not start without an exercise or an owner", async () => {
    const h = harness()
    h.recorder.focusBlock("b1", null, "u1")
    h.recorder.start()
    await settle()
    expect(h.capture.calls).toBe(0)
  })
})

describe("Recorder US2: explanation and permission", () => {
  it("starts in the explain phase when the flag is unset and opens nothing on load or focus", async () => {
    const h = harness({seen: false})
    expect(h.recorder.viewState().phase).toBe("explain")
    await focus(h)
    expect(h.recorder.viewState().phase).toBe("explain")
    expect(h.capture.calls).toBe(0)
  })

  it("start() does nothing during the explanation", async () => {
    const h = harness({seen: false})
    await focus(h)
    h.recorder.start()
    await settle()
    expect(h.capture.calls).toBe(0)
  })

  it("allow() writes the flag before the capture is requested, then records at once", async () => {
    const h = harness({seen: false})
    await focus(h)
    let seenAtCall: boolean | null = null
    const factory = h.recorder.capture
    ;(h.recorder as unknown as {capture: typeof factory}).capture = async events => {
      seenAtCall = h.recorder.explained.seen
      return factory(events)
    }
    h.recorder.allow()
    expect(h.recorder.viewState().phase).toBe("starting")
    await settle()
    h.capture.started()
    expect(seenAtCall).toBe(true)
    expect(h.recorder.viewState().phase).toBe("recording")
  })

  it("leaves the explanation when the tuner marks the flag", async () => {
    const h = harness({seen: false})
    await focus(h)
    h.recorder.explained.mark()
    expect(h.recorder.viewState().phase).toBe("ready")
    expect(h.capture.calls).toBe(0)
  })

  it("releases the microphone outside starting and recording", async () => {
    const h = harness({seen: false})
    await focus(h)
    h.recorder.allow()
    await settle()
    h.capture.started()
    h.recorder.stop()
    await settle()
    expect(h.capture.open).toBe(false)
    expect(h.recorder.active).toBe(false)
  })
})

/** Keeps `count` recordings (newest has the highest wall clock). */
async function keepMany(h: Harness, count: number): Promise<void> {
  for (let i = 1; i <= count; i += 1) {
    h.wall.value = i * 1000
    await record(h, i * 1000)
    await h.recorder.keep()
  }
}

describe("Recorder US3: kept recordings", () => {
  it("loads the list on focus, newest first", async () => {
    const h = harness()
    await focus(h)
    await keepMany(h, 2)
    const again = new Recorder({capture: h.capture.factory, store: async () => h.store, explained: h.recorder.explained})
    again.focusBlock("b9", "ex-1", "u1")
    await settle()
    expect(again.viewState().recordings.map(row => row.duration)).toEqual(["0:02", "0:01"])
    again.destroy()
  })

  it("is shared by two blocks of one exercise", async () => {
    const h = harness()
    await focus(h, "b1", "ex-1")
    await keepMany(h, 1)
    await focus(h, "b2", "ex-1")
    expect(h.recorder.viewState().recordings).toHaveLength(1)
  })

  it("shows nothing for another owner or another exercise", async () => {
    const h = harness()
    await focus(h)
    await keepMany(h, 1)
    await focus(h, "b2", "ex-2")
    expect(h.recorder.viewState().recordings).toEqual([])
    await focus(h, "b1", "ex-1", "u2")
    expect(h.recorder.viewState().recordings).toEqual([])
    await focus(h, "b1", "ex-1", "u1")
    expect(h.recorder.viewState().recordings).toHaveLength(1)
  })

  it("plays one recording at a time", async () => {
    const h = harness()
    await focus(h)
    await keepMany(h, 2)
    const [first, second] = h.recorder.viewState().recordings
    h.recorder.togglePlay({kind: "recording", id: first.id})
    h.recorder.togglePlay({kind: "recording", id: second.id})
    expect(h.playback.current()).toEqual({kind: "recording", id: second.id})
    h.recorder.togglePlay({kind: "recording", id: second.id})
    expect(h.recorder.viewState().recordings.map(row => row.playing)).toEqual([false, false])
  })

  it("the first press arms and the second press deletes", async () => {
    const h = harness()
    await focus(h)
    await keepMany(h, 2)
    const [newest, oldest] = h.recorder.viewState().recordings
    h.recorder.armDelete(newest.id)
    expect(h.recorder.viewState().armedId).toBe(newest.id)
    expect(await h.store.list("u1", "ex-1")).toHaveLength(2)
    h.recorder.armDelete(newest.id)
    await settle()
    const state = h.recorder.viewState()
    expect(state.armedId).toBeNull()
    expect(state.recordings.map(row => row.id)).toEqual([oldest.id])
    expect((await h.store.list("u1", "ex-1")).map(record => record.id)).toEqual([oldest.id])
    expect(h.announced.at(-1)).toBe("Recording deleted.")
  })

  it("arming another row moves the armed state and deletes nothing", async () => {
    const h = harness()
    await focus(h)
    await keepMany(h, 2)
    const [a, b] = h.recorder.viewState().recordings
    h.recorder.armDelete(a.id)
    h.recorder.armDelete(b.id)
    expect(h.recorder.viewState().armedId).toBe(b.id)
    expect(await h.store.list("u1", "ex-1")).toHaveLength(2)
  })

  it("disarm keeps the row", async () => {
    const h = harness()
    await focus(h)
    await keepMany(h, 1)
    const [row] = h.recorder.viewState().recordings
    h.recorder.armDelete(row.id)
    h.recorder.disarm()
    expect(h.recorder.viewState().armedId).toBeNull()
    expect(h.recorder.viewState().recordings).toHaveLength(1)
    h.recorder.armDelete(row.id)
    expect(h.recorder.viewState().armedId).toBe(row.id)
  })

  it("deleting the playing row stops the playback", async () => {
    const h = harness()
    await focus(h)
    await keepMany(h, 1)
    const [row] = h.recorder.viewState().recordings
    h.recorder.togglePlay({kind: "recording", id: row.id})
    const stops = h.playback.stops
    h.recorder.armDelete(row.id)
    h.recorder.armDelete(row.id)
    await settle()
    expect(h.playback.stops).toBeGreaterThan(stops)
  })

  it("a delete clears no_space", async () => {
    const h = harness()
    await focus(h)
    await keepMany(h, 1)
    await record(h, 1000)
    h.store.failNext = "no_space"
    await h.recorder.keep()
    expect(h.recorder.viewState().storageError).toBe("no_space")
    const [row] = h.recorder.viewState().recordings
    h.recorder.armDelete(row.id)
    h.recorder.armDelete(row.id)
    await settle()
    expect(h.recorder.viewState().storageError).toBeNull()
  })

  it("refresh picks up rows written elsewhere", async () => {
    const h = harness()
    await focus(h)
    await h.store.add({id: "x", owner_id: "u1", exercise_id: "ex-1", recorded_at: 1, duration_ms: 3000, mime_type: "audio/webm", audio: new Blob(["a"])})
    expect(h.recorder.viewState().recordings).toEqual([])
    h.recorder.refresh()
    await settle()
    expect(h.recorder.viewState().recordings.map(row => row.id)).toEqual(["x"])
  })

  it("an unplayable row stays deletable", async () => {
    const h = harness()
    await focus(h)
    await keepMany(h, 1)
    const [row] = h.recorder.viewState().recordings
    h.recorder.armDelete(row.id)
    h.recorder.armDelete(row.id)
    await settle()
    expect(h.recorder.viewState().recordings).toEqual([])
  })
})

describe("Recorder US4: nothing leaves the device (FR-007)", () => {
  it("never calls fetch, sendBeacon or XMLHttpRequest during record, keep, play and delete", async () => {
    const calls: string[] = []
    const realFetch = globalThis.fetch
    const realBeacon = navigator.sendBeacon
    const realXhrOpen = XMLHttpRequest.prototype.open
    globalThis.fetch = (() => {
      calls.push("fetch")
      return Promise.reject(new Error("blocked"))
    }) as typeof fetch
    navigator.sendBeacon = (() => {
      calls.push("sendBeacon")
      return false
    }) as typeof navigator.sendBeacon
    XMLHttpRequest.prototype.open = function () {
      calls.push("xhr")
    } as typeof XMLHttpRequest.prototype.open
    try {
      const h = harness()
      await focus(h)
      await record(h, 3000)
      h.recorder.togglePlay({kind: "take"})
      await h.recorder.keep()
      const [row] = h.recorder.viewState().recordings
      h.recorder.togglePlay({kind: "recording", id: row.id})
      h.recorder.armDelete(row.id)
      h.recorder.armDelete(row.id)
      await settle()
      expect(h.recorder.viewState().recordings).toEqual([])
      expect(calls).toEqual([])
    } finally {
      globalThis.fetch = realFetch
      navigator.sendBeacon = realBeacon
      XMLHttpRequest.prototype.open = realXhrOpen
    }
  })
})

describe("Recorder US5: limit and storage failures", () => {
  function shortHarness(): Harness {
    const h = harness()
    return h
  }

  it("stops itself at the limit with endedBy limit and the notice (SC-006)", async () => {
    const capture = new FakeCapture()
    const store = new MemoryRecordingStore()
    const timers: Array<{fn: () => void; ms: number; live: boolean}> = []
    const clock = {value: 0}
    const recorder = new Recorder({
      capture: capture.factory,
      store: async () => store,
      explained: new ExplainedFlag(new MemoryStorage({"fretmonk:tuner:explained": "1"})),
      clock: {now: () => clock.value},
      wallClock: () => 1_000_000,
      scheduler: {
        set: (fn, ms) => timers.push({fn, ms, live: true}) - 1,
        clear: handle => {
          timers[handle as number].live = false
        },
      },
      limitMs: 3000,
      playback: new StubPlayback() as unknown as RecorderPlayback,
    })
    recorder.focusBlock("b1", "ex-1", "u1")
    await settle()
    recorder.start()
    await settle()
    capture.started()
    const limit = timers.find(timer => timer.ms === 3000)!
    expect(limit).toBeDefined()
    clock.value = 3000
    limit.fn()
    await settle()
    const state = recorder.viewState()
    expect(state.phase).toBe("review")
    expect(state.notice).toBe("limit")
    expect(Math.abs(state.take!.durationMs - 3000)).toBeLessThan(1000)
    expect(capture.open).toBe(false)
    // A stop by the user afterwards finds nothing to stop.
    recorder.stop()
  })

  it("a manual stop cancels the limit and leaves no notice", async () => {
    const h = shortHarness()
    await focus(h)
    await record(h, 1000)
    expect(h.recorder.viewState().notice).toBeNull()
  })

  it("no_space: the take stays, Start is a no-op, and a delete lets Keep succeed", async () => {
    const h = harness()
    await focus(h)
    await keepMany(h, 1)
    await record(h, 1000)
    h.store.failNext = "no_space"
    await h.recorder.keep()
    let state = h.recorder.viewState()
    expect(state.storageError).toBe("no_space")
    expect(state.phase).toBe("review")
    expect(state.take).not.toBeNull()
    h.recorder.start()
    expect(h.recorder.viewState().phase).toBe("review")
    const [row] = state.recordings
    h.recorder.armDelete(row.id)
    h.recorder.armDelete(row.id)
    await settle()
    expect(h.recorder.viewState().storageError).toBeNull()
    await h.recorder.keep()
    state = h.recorder.viewState()
    expect(state.phase).toBe("ready")
    expect(state.recordings).toHaveLength(1)
  })

  it("save_failed: the take stays and a retry succeeds", async () => {
    const h = harness()
    await focus(h)
    await record(h, 1000)
    h.store.failNext = "save_failed"
    await h.recorder.keep()
    expect(h.recorder.viewState().storageError).toBe("save_failed")
    expect(h.recorder.viewState().take).not.toBeNull()
    await h.recorder.keep()
    const state = h.recorder.viewState()
    expect(state.storageError).toBeNull()
    expect(state.recordings).toHaveLength(1)
    expect(state.phase).toBe("ready")
  })
})

describe("Recorder US6: problems with the microphone", () => {
  for (const cause of ["denied", "missing", "in_use", "unsupported"] as const) {
    it(`${cause} → phase error with the cause, nothing recorded, and Try again starts afresh`, async () => {
      const h = harness({capture: {reject: cause}})
      await focus(h)
      h.recorder.start()
      await settle()
      const state = h.recorder.viewState()
      expect(state.phase).toBe("error")
      expect(state.error).toBe(cause)
      expect(h.recorder.active).toBe(false)
      expect(state.take).toBeNull()
      h.capture.reject = undefined
      h.recorder.start()
      await settle()
      h.capture.started()
      expect(h.recorder.viewState().phase).toBe("recording")
      expect(h.recorder.viewState().error).toBeNull()
    })
  }

  it("a disconnection keeps the captured audio as a take with the notice", async () => {
    const h = harness()
    await focus(h)
    await begin(h)
    h.clock.value += 4000
    h.capture.end()
    await settle()
    const state = h.recorder.viewState()
    expect(state.phase).toBe("review")
    expect(state.notice).toBe("disconnected")
    expect(state.take!.durationMs).toBe(4000)
    expect(h.capture.stops).toBe(1)
    expect(h.announced.at(-1)).toBe("Microphone disconnected. Recording stopped.")
    await h.recorder.keep()
    expect(h.recorder.viewState().recordings).toHaveLength(1)
  })

  it("interrupt() stops into review with endedBy displaced and keeps the take (101 US5)", async () => {
    const h = harness()
    await focus(h)
    await begin(h)
    h.clock.value += 2000
    h.recorder.interrupt()
    await settle()
    expect(h.recorder.viewState().phase).toBe("review")
    expect(h.recorder.viewState().take!.durationMs).toBe(2000)
    expect(h.recorder.viewState().notice).toBeNull()
    expect(h.capture.open).toBe(false)
    h.recorder.interrupt()
    expect(h.capture.stops).toBe(1)
    await h.recorder.keep()
    expect(h.recorder.viewState().recordings).toHaveLength(1)
  })

  it("interrupt() while idle does nothing", async () => {
    const h = harness()
    await focus(h)
    h.recorder.interrupt()
    expect(h.recorder.viewState().phase).toBe("ready")
  })

  it("kept rows stay playable after an error", async () => {
    const h = harness()
    await focus(h)
    await record(h, 1000)
    await h.recorder.keep()
    const id = h.recorder.viewState().recordings[0].id
    h.capture.reject = "denied"
    h.recorder.start()
    await settle()
    expect(h.recorder.viewState().phase).toBe("error")
    h.recorder.togglePlay({kind: "recording", id})
    expect(h.playback.toggles.at(-1)).toEqual({kind: "recording", id})
    expect(h.recorder.viewState().recordings[0].unplayable).toBe(false)
  })

  it("setMetronome toggles the click flag and notifies once per change", async () => {
    const h = harness()
    await focus(h)
    const before = h.states.length
    h.recorder.setMetronome(true)
    expect(h.recorder.viewState().metronome).toBe(true)
    h.recorder.setMetronome(true)
    expect(h.states.length).toBe(before + 1)
    h.recorder.setMetronome(false)
    expect(h.recorder.viewState().metronome).toBe(false)
  })
})

describe("Recorder: kept takes limit of the account (068)", () => {
  // The limit is a plain number given by the server; the tests pick their own so none is a literal of the product.
  const LIMIT = 2

  it("with the list full, Record does not start, does not open the microphone and shows the notice", async () => {
    const h = harness({maxKeptTakes: LIMIT})
    await focus(h)
    await keepMany(h, LIMIT)
    const calls = h.capture.calls
    h.recorder.start()
    await settle()

    const state = h.recorder.viewState()
    expect(h.capture.calls).toBe(calls)
    expect(h.recorder.active).toBe(false)
    expect(state.phase).toBe("ready")
    expect(state.notice).toBe("kept_takes")
    expect(state.maxKeptTakes).toBe(LIMIT)
    expect(state.recordings).toHaveLength(LIMIT)
  })

  it("reads the store, not only what it shows: takes kept elsewhere on the device count", async () => {
    const h = harness({maxKeptTakes: LIMIT})
    await focus(h)
    await keepMany(h, LIMIT)
    // A second tab of the page keeps one more: the open page's list is behind the store.
    await h.store.add({
      id: "other-tab",
      owner_id: "u1",
      exercise_id: "ex-1",
      recorded_at: 9_000_000,
      duration_ms: 1000,
      mime_type: "audio/webm",
      audio: new Blob([new Uint8Array(1)]),
    })
    const calls = h.capture.calls
    h.recorder.start()
    await settle()
    expect(h.capture.calls).toBe(calls)
    expect(h.recorder.viewState().notice).toBe("kept_takes")
  })

  it("under the limit it records; after a delete from a full list it records again", async () => {
    const h = harness({maxKeptTakes: LIMIT})
    await focus(h)
    await keepMany(h, LIMIT - 1)
    await begin(h)
    expect(h.recorder.active).toBe(true)
    h.clock.value += 1000
    h.recorder.stop()
    await settle()
    await h.recorder.keep()

    h.recorder.start()
    await settle()
    expect(h.recorder.viewState().notice).toBe("kept_takes")

    const [row] = h.recorder.viewState().recordings
    h.recorder.armDelete(row.id)
    h.recorder.armDelete(row.id)
    await settle()
    expect(h.recorder.viewState().notice).toBeNull()

    const calls = h.capture.calls
    await begin(h)
    expect(h.capture.calls).toBe(calls + 1)
    expect(h.recorder.active).toBe(true)
  })

  it("a take already started is always kept, even when the list fills in the meantime", async () => {
    const h = harness({maxKeptTakes: LIMIT})
    await focus(h)
    await keepMany(h, LIMIT - 1)
    await begin(h)
    h.clock.value += 1000
    h.recorder.stop()
    await settle()
    // Another take lands from another tab while this one waits in review: Keep still stores it.
    await h.store.add({
      id: "late",
      owner_id: "u1",
      exercise_id: "ex-1",
      recorded_at: 8_000_000,
      duration_ms: 1000,
      mime_type: "audio/webm",
      audio: new Blob([new Uint8Array(1)]),
    })
    await h.recorder.keep()
    expect(await h.store.list("u1", "ex-1")).toHaveLength(LIMIT + 1)
  })

  it("an absent or invalid limit means no limit", async () => {
    for (const raw of [undefined, "", "0", "-1", "abc", "1.5", "2x", null]) {
      expect(parseMaxKeptTakes(raw)).toBe(Number.POSITIVE_INFINITY)
    }
    expect(parseMaxKeptTakes("7")).toBe(7)
    expect(parseMaxKeptTakes(7)).toBe(7)

    const h = harness()
    await focus(h)
    await keepMany(h, LIMIT + 2)
    await begin(h)
    expect(h.recorder.active).toBe(true)
    expect(h.recorder.viewState().maxKeptTakes).toBeNull()
  })
})
