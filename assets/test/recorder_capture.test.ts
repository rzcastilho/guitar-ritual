import {afterEach, beforeEach, describe, expect, it, vi} from "vitest"
import {recordFeatureUse} from "../js/feature_use"
import {openCapture, STOP_TIMEOUT_MS} from "../js/practice/recorder_capture"
import {FakeMediaRecorder, fakeStream, fakeTrack, type FakeStream} from "./support/fake_media_recorder"

vi.mock("../js/feature_use", () => ({recordFeatureUse: vi.fn()}))

type Constraints = {audio: Record<string, unknown>}

let restoreRecorder: () => void
let getUserMedia: ReturnType<typeof vi.fn>
let stream: FakeStream
const events = {onStarted: vi.fn(), onEnded: vi.fn()}

function setMediaDevices(value: unknown): void {
  Object.defineProperty(navigator, "mediaDevices", {value, configurable: true})
}

const recorder = (): FakeMediaRecorder => FakeMediaRecorder.instances[0]

beforeEach(() => {
  restoreRecorder = FakeMediaRecorder.install()
  stream = fakeStream(fakeTrack())
  getUserMedia = vi.fn(async () => stream)
  setMediaDevices({getUserMedia})
  events.onStarted.mockClear()
  events.onEnded.mockClear()
})

afterEach(() => {
  restoreRecorder()
  setMediaDevices(undefined)
  vi.useRealTimers()
})

describe("openCapture", () => {
  it("asks for raw audio: echo cancellation, noise suppression and AGC off", async () => {
    await openCapture(events)
    const constraints = getUserMedia.mock.calls[0][0] as Constraints
    expect(constraints.audio).toMatchObject({
      echoCancellation: false,
      noiseSuppression: false,
      autoGainControl: false,
    })
  })

  it("starts the recorder with a one-second timeslice and the chosen container", async () => {
    await openCapture(events)
    expect(recorder().timeslice).toBe(1000)
    expect(recorder().options.mimeType).toBe("audio/webm;codecs=opus")
    expect(recorder().options.audioBitsPerSecond).toBe(128_000)
  })

  it("reports the recorder's start", async () => {
    await openCapture(events)
    expect(events.onStarted).toHaveBeenCalledTimes(1)
  })

  it("joins the chunks on stop and stops every track", async () => {
    const capture = await openCapture(events)
    recorder().mimeType = "audio/webm;codecs=opus"
    recorder().feed(3)
    recorder().feed(5)
    const take = await capture.stop()
    expect(take.audio.size).toBe(8)
    expect(take.mimeType).toBe("audio/webm;codecs=opus")
    expect(stream.tracks[0].stopped).toBe(true)
  })

  it("keeps the chunks when the track ends", async () => {
    const capture = await openCapture(events)
    recorder().feed(4)
    recorder().endTrack()
    expect(events.onEnded).toHaveBeenCalledTimes(1)
    recorder().stop()
    const take = await capture.stop()
    expect(take.audio.size).toBe(4)
  })

  it("resolves after the 2 s safety timeout when the recorder never reports stop", async () => {
    vi.useFakeTimers()
    FakeMediaRecorder.swallowStop = true
    const capture = await openCapture(events)
    recorder().feed(6)
    const pending = capture.stop()
    await vi.advanceTimersByTimeAsync(STOP_TIMEOUT_MS)
    expect((await pending).audio.size).toBe(6)
  })

  it("abort releases the tracks and drops the data", async () => {
    const capture = await openCapture(events)
    recorder().feed(4)
    capture.abort()
    expect(stream.tracks[0].stopped).toBe(true)
    expect(recorder().state).toBe("inactive")
  })

  it("rejects with unsupported when getUserMedia is missing", async () => {
    setMediaDevices({})
    await expect(openCapture(events)).rejects.toEqual({error: "unsupported"})
  })

  it("rejects with unsupported when MediaRecorder is missing", async () => {
    restoreRecorder()
    const target = globalThis as unknown as {MediaRecorder?: unknown}
    const previous = target.MediaRecorder
    delete target.MediaRecorder
    try {
      await expect(openCapture(events)).rejects.toEqual({error: "unsupported"})
    } finally {
      target.MediaRecorder = previous
    }
  })

  it.each([
    ["NotAllowedError", "denied"],
    ["NotReadableError", "in_use"],
    ["NotFoundError", "missing"],
  ])("maps %s to %s through classify", async (name, error) => {
    getUserMedia.mockRejectedValueOnce({name})
    await expect(openCapture(events)).rejects.toEqual({error})
  })
})

describe("feature use signal (058)", () => {
  beforeEach(() => vi.mocked(recordFeatureUse).mockClear())

  it("fires after MediaRecorder.start succeeds, and still counts when the take is discarded", async () => {
    const capture = await openCapture(events)
    expect(recordFeatureUse).toHaveBeenCalledExactlyOnceWith("recorder")
    capture.stop()
    expect(recordFeatureUse).toHaveBeenCalledTimes(1)
  })

  it("does not fire when the microphone is refused", async () => {
    getUserMedia.mockRejectedValue(new DOMException("denied", "NotAllowedError"))
    await expect(openCapture(events)).rejects.toBeDefined()
    expect(recordFeatureUse).not.toHaveBeenCalled()
  })
})
