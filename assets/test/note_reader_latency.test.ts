import {describe, expect, it} from "vitest"
import {NoteReader} from "../js/practice/note_reader"
import {FakeMicrophone} from "./support/fake_microphone"
import {seenStorage} from "./support/memory_storage"
import {hops, pluck, silence} from "./support/tuner_signals"

const HOP = 512

describe("Note Reader latency (FR-010, SC-002)", () => {
  it("shows the first reading within 200 ms of audio after the pluck onset", async () => {
    for (const rate of [44100, 48000]) {
      for (const f of [82.41, 110, 196, 329.63, 1174.66]) {
        const mic = new FakeMicrophone({sampleRate: rate})
        const reader = new NoteReader({microphone: mic.factory, storage: seenStorage(), frame: cb => cb()})
        reader.start()
        await new Promise<void>(resolve => setTimeout(resolve, 0))

        const lead = silence(rate, 0.5)
        const signal = new Float32Array(lead.length + rate)
        signal.set(pluck(f, 0, rate), lead.length)
        const onset = (lead.length / rate) * 1000

        let heard = 0
        let first: number | null = null
        for (const hop of hops(signal, HOP)) {
          heard += (HOP / rate) * 1000
          mic.emit(hop)
          if (first === null && reader.viewState().reading) first = heard
        }
        expect(first, `${f} Hz at ${rate}`).not.toBeNull()
        expect(first! - onset, `${f} Hz at ${rate}`).toBeLessThanOrEqual(200)
        reader.destroy()
      }
    }
    // Ten full pitch-detection runs: about 3 s alone, so the default 5 s limit is too tight when the suite runs in parallel.
  }, 30_000)
})
