import {describe, expect, it} from "vitest"
import en from "../js/i18n/locales/en-US.json"
import ptBR from "../js/i18n/locales/pt-BR.json"
import {MutePreference, readMuteVideo, writeMuteVideo} from "../js/practice/mute_preference"

function memoryStorage(): Storage {
  const data = new Map<string, string>()
  return {
    getItem: key => data.get(key) ?? null,
    setItem: (key, value) => void data.set(key, value),
    removeItem: key => void data.delete(key),
    clear: () => data.clear(),
    key: i => [...data.keys()][i] ?? null,
    get length() {
      return data.size
    },
  }
}

const failing = (): Storage =>
  ({
    getItem: () => {
      throw new Error("denied")
    },
    setItem: () => {
      throw new Error("denied")
    },
  }) as unknown as Storage

describe("mute-during-video preference", () => {
  it("defaults to off", () => {
    expect(readMuteVideo("owner-1", memoryStorage())).toBe(false)
  })

  it("uses the key of the owner", () => {
    expect(MutePreference.key("owner-1")).toBe("fretmonk:metronome:mute-video:owner-1")
  })

  it("stores the value per owner", () => {
    const storage = memoryStorage()
    writeMuteVideo("a", true, storage)
    expect(readMuteVideo("a", storage)).toBe(true)
    expect(readMuteVideo("b", storage)).toBe(false)
    writeMuteVideo("a", false, storage)
    expect(readMuteVideo("a", storage)).toBe(false)
    expect(storage.getItem(MutePreference.key("a"))).toBe("0")
  })

  it("tolerates a storage that throws", () => {
    expect(readMuteVideo("a", failing())).toBe(false)
    expect(() => writeMuteVideo("a", true, failing())).not.toThrow()
  })

  it("reads an old-only per-owner key as on and moves it", () => {
    const storage = memoryStorage()
    storage.setItem("guitar-ritual:metronome:mute-video:a", "1")
    expect(readMuteVideo("a", storage)).toBe(true)
    expect(storage.getItem(MutePreference.key("a"))).toBe("1")
    expect(storage.getItem("guitar-ritual:metronome:mute-video:a")).toBeNull()
  })

  it("leaves another owner's old key untouched", () => {
    const storage = memoryStorage()
    storage.setItem("guitar-ritual:metronome:mute-video:b", "1")
    expect(readMuteVideo("a", storage)).toBe(false)
    expect(storage.getItem("guitar-ritual:metronome:mute-video:b")).toBe("1")
    expect(storage.getItem(MutePreference.key("b"))).toBeNull()
  })
})

describe("mute label (025)", () => {
  it("speaks of media, not video, in both languages, with the same storage key", () => {
    expect(en["practice.metronome.mute_video"]).toBe("Mute the metronome while media plays")
    expect(ptBR["practice.metronome.mute_video"]).toMatch(/mídia/)
    expect(MutePreference.key("owner-1")).toBe("fretmonk:metronome:mute-video:owner-1")
  })
})
