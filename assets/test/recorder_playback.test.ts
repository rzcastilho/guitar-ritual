import {afterEach, beforeEach, describe, expect, it, vi} from "vitest"
import {RecorderPlayback, type PlaybackSource} from "../js/practice/recorder_playback"

/** An `<audio>` double: an EventTarget with the members the playback uses. */
class FakeElement extends EventTarget {
  paused = true
  currentTime = 0
  src = ""
  playError: {name: string} | null = null
  pauses = 0
  removeAttribute(): void {
    this.src = ""
  }
  pause(): void {
    this.paused = true
    this.pauses += 1
    this.dispatchEvent(new Event("pause"))
  }
  async play(): Promise<void> {
    if (this.playError) throw this.playError
    this.paused = false
    this.dispatchEvent(new Event("playing"))
  }
}

const blob = (n = 4): Blob => new Blob([new Uint8Array(n)])
const take: PlaybackSource = {kind: "take"}
const row = (id: string): PlaybackSource => ({kind: "recording", id})

let element: FakeElement
let created: number
let revoked: string[]
let playback: RecorderPlayback
const events = {onChange: vi.fn(), onUnplayable: vi.fn()}

beforeEach(() => {
  element = new FakeElement()
  created = 0
  revoked = []
  events.onChange.mockClear()
  events.onUnplayable.mockClear()
  vi.stubGlobal("URL", {createObjectURL: () => `blob:${++created}`, revokeObjectURL: (url: string) => revoked.push(url)})
  playback = new RecorderPlayback(events, () => element as unknown as HTMLAudioElement)
})

afterEach(() => vi.unstubAllGlobals())

describe("RecorderPlayback", () => {
  it("plays a source and reports it as current and playing", () => {
    playback.toggle(take, blob())
    expect(playback.current()).toEqual(take)
    expect(playback.playing()).toBe(true)
    expect(element.src).toBe("blob:1")
  })

  it("plays one source at a time: a second source stops the first and revokes its URL", () => {
    playback.toggle(row("a"), blob())
    playback.toggle(row("b"), blob())
    expect(playback.current()).toEqual(row("b"))
    expect(revoked).toEqual(["blob:1"])
    expect(element.src).toBe("blob:2")
  })

  it("toggling the current source pauses it, and again resumes it", () => {
    playback.toggle(take, blob())
    playback.toggle(take, blob())
    expect(playback.playing()).toBe(false)
    expect(playback.current()).toEqual(take)
    playback.toggle(take, blob())
    expect(playback.playing()).toBe(true)
    expect(created).toBe(1)
  })

  it("stop() pauses, revokes the object URL and clears the current source", () => {
    playback.toggle(take, blob())
    playback.stop()
    expect(playback.current()).toBeNull()
    expect(playback.playing()).toBe(false)
    expect(revoked).toEqual(["blob:1"])
  })

  it("resets when the audio ends", () => {
    playback.toggle(take, blob())
    element.dispatchEvent(new Event("ended"))
    expect(playback.current()).toBeNull()
    expect(revoked).toEqual(["blob:1"])
  })

  it("reports the source as unplayable on an audio error", () => {
    playback.toggle(row("a"), blob())
    element.dispatchEvent(new Event("error"))
    expect(events.onUnplayable).toHaveBeenCalledWith(row("a"))
    expect(playback.current()).toBeNull()
  })

  it("reports the source as unplayable when play() rejects with NotSupportedError", async () => {
    element.playError = {name: "NotSupportedError"}
    playback.toggle(row("a"), blob())
    await Promise.resolve()
    await Promise.resolve()
    expect(events.onUnplayable).toHaveBeenCalledWith(row("a"))
  })

  it("does not report an interrupted play() (AbortError) as unplayable", async () => {
    element.playError = {name: "AbortError"}
    playback.toggle(row("a"), blob())
    await Promise.resolve()
    await Promise.resolve()
    expect(events.onUnplayable).not.toHaveBeenCalled()
  })

  it("reads the position in milliseconds", () => {
    expect(playback.positionMs()).toBe(0)
    playback.toggle(take, blob())
    element.currentTime = 1.5
    expect(playback.positionMs()).toBe(1500)
  })

  it("destroy releases the URL", () => {
    playback.toggle(take, blob())
    playback.destroy()
    expect(revoked).toEqual(["blob:1"])
    expect(playback.current()).toBeNull()
  })
})
