import {beforeAll, describe, expect, it} from "vitest"
import en from "../js/i18n/locales/en-US.json"
import {registerLocale} from "../js/i18n/catalog"
import {
  decide,
  displayName,
  effectiveEnd,
  elapsedIn,
  intervalLength,
  intervalText,
  positionText,
  safeUrl,
  type AudioItem,
} from "../js/audio_player/audio_model"

const item = (patch: Partial<AudioItem> = {}): AudioItem => ({
  key: "a1",
  url: "https://site.com/track.mp3",
  start: 10,
  end: 40,
  name: null,
  kind: "backing",
  domain: "site.com",
  loop: false,
  ...patch,
})

beforeAll(() => {
  document.documentElement.lang = "en"
  registerLocale("en", en as never)
})

describe("effective end and length", () => {
  it("is the stored end, never past the real file length", () => {
    expect(effectiveEnd(item(), null)).toBe(40)
    expect(effectiveEnd(item(), 600)).toBe(40)
    expect(effectiveEnd(item(), 25)).toBe(25)
  })

  it("is the file length without an end, unknown while the length is unknown", () => {
    expect(effectiveEnd(item({end: null}), 90)).toBe(90)
    expect(effectiveEnd(item({end: null}), null)).toBeNull()
    expect(intervalLength(item({end: null}), null)).toBeNull()
  })

  it("ignores a length that does not reach the start", () => {
    expect(effectiveEnd(item({end: 40}), 5)).toBe(40)
  })

  it("measures the interval and the played part", () => {
    expect(intervalLength(item(), null)).toBe(30)
    expect(intervalLength(item({start: null}), 600)).toBe(40)
    expect(elapsedIn(22, item(), null)).toBe(12)
    expect(elapsedIn(2, item(), null)).toBe(0)
    expect(elapsedIn(99, item(), null)).toBe(30)
  })
})

describe("display", () => {
  it("shows the interval in its four forms", () => {
    expect(intervalText(item({start: 60, end: 150}))).toBe("1:00–2:30")
    expect(intervalText(item({end: null, start: 60}))).toBe("from 1:00")
    expect(intervalText(item({start: null, end: 150}))).toBe("until 2:30")
    expect(intervalText(item({start: null, end: null}))).toBe("whole audio")
  })

  it("shows the name, or the domain without one", () => {
    expect(displayName(item({name: "Backing A"}))).toBe("Backing A")
    expect(displayName(item())).toBe("site.com")
  })

  it("shows the position with an unknown length as a dash", () => {
    expect(positionText(22, item(), null)).toBe("0:12 / 0:30")
    expect(positionText(5, item({end: null}), null)).toBe("0:00 / –")
  })
})

describe("https re-check (P12)", () => {
  it("accepts https only", () => {
    expect(safeUrl("https://site.com/a.mp3")).toBe("https://site.com/a.mp3")
    for (const bad of ["http://site.com/a.mp3", "javascript:alert(1)", "data:audio/mp3;base64,AA", "//site.com/a", "nope", ""]) {
      expect(safeUrl(bad)).toBeNull()
    }
  })
})

describe("decide", () => {
  it("continues inside the interval, finishes at the end, clamps before the start", () => {
    expect(decide(20, item(), null)).toBe("continue")
    expect(decide(40, item(), null)).toBe("finish")
    expect(decide(41, item(), null)).toBe("finish")
    expect(decide(3, item(), null)).toBe("to_start")
    expect(decide(30, item(), 25)).toBe("finish")
    expect(decide(500, item({end: null}), null)).toBe("continue")
  })
})

describe("loop decision (#70)", () => {
  it("past the end a looping item loops, else it finishes", () => {
    expect(decide(40, item(), null, true)).toBe("loop")
    expect(decide(40, item(), null, false)).toBe("finish")
    expect(decide(40, item())).toBe("finish")
  })

  it("before the start it still goes to the start", () => {
    expect(decide(5, item(), null, true)).toBe("to_start")
  })

  it("without an end it loops only once the file length is known", () => {
    expect(decide(100, item({end: null}), null, true)).toBe("continue")
    expect(decide(100, item({end: null}), 100, true)).toBe("loop")
  })
})
