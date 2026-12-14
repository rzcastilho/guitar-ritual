import {describe, expect, it} from "vitest"
import {Tuner} from "../js/practice/tuner"
import {FakeMicrophone} from "./support/fake_microphone"
import {seenStorage} from "./support/memory_storage"
import {hops, pluck, silence} from "./support/tuner_signals"

const RATE = 48000
const HOP_MS = (512 / RATE) * 1000

describe("latency (SC-002)", () => {
  it("shows the first pitched reading within 200 ms of audio after the pluck onset", async () => {
    for (const f of [82.41, 110, 196, 329.63]) {
      const mic = new FakeMicrophone({sampleRate: RATE})
      let now = 0
      const tuner = new Tuner({microphone: mic.factory, storage: seenStorage(), clock: {now: () => now}, frame: cb => cb()})
      tuner.start()
      await new Promise<void>(resolve => setTimeout(resolve, 0))

      // Half a second of silence, then the pluck.
      const lead = silence(RATE, 0.5)
      const signal = new Float32Array(lead.length + RATE)
      signal.set(pluck(f, 0, RATE), lead.length)
      const onset = lead.length / RATE * 1000

      let first: number | null = null
      for (const hop of hops(signal)) {
        now += HOP_MS
        mic.emit(hop)
        if (first === null && tuner.viewState().reading) first = now
      }
      expect(first, `${f} Hz`).not.toBeNull()
      expect(first! - onset, `${f} Hz`).toBeLessThanOrEqual(200)
    }
  })
})
