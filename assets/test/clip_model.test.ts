import {describe, expect, it} from "vitest"
import {
  clipLength,
  decide,
  effectiveEnd,
  elapsed,
  failureOf,
  formatClipTime,
  watchUrl,
  type Clip,
} from "../js/clip_player/clip_model"

const clip = (start: number | null, end: number | null): Clip => ({key: "c", videoId: "dQw4w9WgXcQ", start, end, name: "x", loop: false})

describe("elapsed and display", () => {
  it("clip 135–165 at 147 shows 0:12 / 0:30", () => {
    const c = clip(135, 165)
    expect(`${formatClipTime(elapsed(147, c, null))} / ${formatClipTime(clipLength(c, null))}`).toBe("0:12 / 0:30")
  })

  it("clamps elapsed to [0, length]", () => {
    const c = clip(135, 165)
    expect(elapsed(100, c, null)).toBe(0)
    expect(elapsed(900, c, null)).toBe(30)
  })

  it("formats minutes and seconds", () => {
    expect(formatClipTime(12)).toBe("0:12")
    expect(formatClipTime(135)).toBe("2:15")
    expect(formatClipTime(0)).toBe("0:00")
    expect(formatClipTime(59.9)).toBe("0:59")
  })
})

describe("decide", () => {
  const c = clip(135, 165)

  it("loops at the end when loop is on", () => expect(decide("playing", 165, c, null, true)).toBe("loop"))
  it("finishes past the end when loop is off", () => expect(decide("playing", 165.2, c, null, false)).toBe("finish"))
  it("goes back to start when before it while playing", () => expect(decide("playing", 100, c, null, false)).toBe("to_start"))
  it("does nothing while paused", () => expect(decide("paused", 100, c, null, false)).toBe("none"))
  it("does nothing inside the clip", () => expect(decide("playing", 150, c, null, true)).toBe("none"))

  it("honors the real video length", () => {
    const long = clip(60, 1200)
    expect(effectiveEnd(long, 210)).toBe(210)
    expect(decide("playing", 210, long, 210, false)).toBe("finish")
    expect(decide("playing", 210, long, 210, true)).toBe("loop")
  })

  it("ignores a duration that is not past the start", () => {
    expect(effectiveEnd(c, 100)).toBe(165)
  })
})

describe("watchUrl", () => {
  it("builds the watch link at the start second", () => {
    expect(watchUrl("dQw4w9WgXcQ", 135)).toBe("https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=135s")
    expect(watchUrl("dQw4w9WgXcQ", 135.9)).toBe("https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=135s")
  })

  it("rejects an invalid id", () => {
    expect(watchUrl("bad id", 0)).toBeNull()
    expect(watchUrl("dQw4w9WgXcQ&x=1", 0)).toBeNull()
  })
})

describe("failureOf", () => {
  it("maps 100 to removed", () => {
    expect(failureOf(100)).toBe("removed")
  })

  it("maps 101 and 150 to embedding", () => {
    for (const code of [101, 150]) expect(failureOf(code)).toBe("embedding")
  })

  it("maps 2, 5 and anything else to load", () => {
    for (const code of [2, 5, 0, 999]) expect(failureOf(code)).toBe("load")
  })

  it("maps any code to offline while offline", () => {
    for (const code of [2, 5, 100, 101, 150]) expect(failureOf(code, false)).toBe("offline")
  })
})

describe("optional start and end (#70)", () => {
  it("a missing start counts as 0", () => {
    const c = clip(null, 30)
    expect(clipLength(c, null)).toBe(30)
    expect(elapsed(12, c, null)).toBe(12)
    expect(decide("playing", 30, c, null, false)).toBe("finish")
    expect(watchUrl("dQw4w9WgXcQ", null)).toBe("https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=0s")
  })

  it("a missing end is the video length, unknown until the player reports it", () => {
    const c = clip(10, null)
    expect(effectiveEnd(c, null)).toBeNull()
    expect(clipLength(c, null)).toBeNull()
    expect(elapsed(25, c, null)).toBe(15)
    expect(effectiveEnd(c, 200)).toBe(200)
    expect(clipLength(c, 200)).toBe(190)
  })

  it("without an end it never finishes on its own before the length is known", () => {
    const c = clip(null, null)
    expect(decide("playing", 5_000, c, null, false)).toBe("none")
    expect(decide("playing", 200, c, 200, false)).toBe("finish")
    expect(decide("playing", 200, c, 200, true)).toBe("loop")
  })
})
