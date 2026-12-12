import {describe, expect, it, vi} from "vitest"
import {createPeaksLoader, downsample, drawWaveform} from "../js/audio_player/waveform"

const ok = (bytes = 8, headers: Record<string, string> = {}) =>
  vi.fn(async () => new Response(new Uint8Array(bytes), {status: 200, headers}))

describe("downsample", () => {
  it("keeps the loudest absolute sample per bucket, scaled to 1", () => {
    const left = new Float32Array([0.1, -0.5, 0.2, 0.25])
    const right = new Float32Array([0, 0, -0.1, 0.05])
    expect(downsample([left, right], 2)).toEqual([1, 0.5])
  })

  it("never makes more buckets than samples, and silence stays 0", () => {
    expect(downsample([new Float32Array([0, 0, 0])], 400)).toEqual([0, 0, 0])
    expect(downsample([], 400)).toEqual([])
  })
})

describe("createPeaksLoader", () => {
  it("fetches without credentials, decodes and caches one result per URL", async () => {
    const fetch = ok()
    const decode = vi.fn(async () => [new Float32Array([0.5, -1])])
    const load = createPeaksLoader({fetch, decode})

    expect(await load("https://site.com/a.mp3")).toEqual([0.5, 1])
    expect(await load("https://site.com/a.mp3")).toEqual([0.5, 1])
    expect(fetch).toHaveBeenCalledTimes(1)
    expect(fetch.mock.calls[0]![1]).toMatchObject({mode: "cors", credentials: "omit"})
  })

  it("gives null on a CORS or network error, and remembers it", async () => {
    const fetch = vi.fn(async () => {
      throw new TypeError("Failed to fetch")
    })
    const load = createPeaksLoader({fetch, decode: vi.fn()})
    expect(await load("https://site.com/a.mp3")).toBeNull()
    expect(await load("https://site.com/a.mp3")).toBeNull()
    expect(fetch).toHaveBeenCalledTimes(1)
  })

  it("gives null on a decode failure or an error status", async () => {
    const failing = createPeaksLoader({fetch: ok(), decode: vi.fn(async () => Promise.reject(new Error("decode")))})
    expect(await failing("https://site.com/a.mp3")).toBeNull()

    const missing = createPeaksLoader({
      fetch: vi.fn(async () => new Response("", {status: 404})),
      decode: vi.fn(),
    })
    expect(await missing("https://site.com/b.mp3")).toBeNull()
  })

  it("refuses a file over the size cap without decoding it", async () => {
    const decode = vi.fn()
    const declared = createPeaksLoader({fetch: ok(8, {"content-length": "999"}), decode, maxBytes: 100})
    expect(await declared("https://site.com/a.mp3")).toBeNull()

    const counted = createPeaksLoader({fetch: ok(200), decode, maxBytes: 100})
    expect(await counted("https://site.com/b.mp3")).toBeNull()
    expect(decode).not.toHaveBeenCalled()
  })
})

describe("drawWaveform", () => {
  it("does nothing without a 2D context or peaks", () => {
    const canvas = document.createElement("canvas")
    canvas.getContext = (() => null) as never
    expect(() => drawWaveform(canvas, [0.5], {start: 0, end: null, position: 0, duration: 10})).not.toThrow()
  })

  it("draws one bar per peak and a playhead", () => {
    const canvas = document.createElement("canvas")
    const ctx = {clearRect: vi.fn(), fillRect: vi.fn(), fillStyle: ""}
    canvas.getContext = (() => ctx) as never
    drawWaveform(canvas, [0.2, 0.4, 1], {start: 0, end: null, position: 5, duration: 10})
    expect(ctx.fillRect).toHaveBeenCalledTimes(4)
  })
})
