// Microphone and MediaRecorder adapter of the recorder (contracts/recorder-engine.md § 2; research
// R-01, R-02, R-05): a raw `getUserMedia` stream recorded with `MediaRecorder`, no audio graph.
// Nothing is played back and nothing leaves the device.

import {recordFeatureUse} from "../feature_use"
import {classify, type MicError} from "./microphone"
import {chooseMimeType} from "./recorder_model"

export type CaptureEvents = {
  /** MediaRecorder "start": recording began. */
  onStarted(): void
  /** The input track ended (disconnection); the chunks captured so far are kept for `stop()`. */
  onEnded(): void
}

export interface Capture {
  /** Stops the recorder, stops every track synchronously, resolves with the joined chunks. */
  stop(): Promise<{audio: Blob; mimeType: string}>
  /** Releases everything and drops the data (pagehide/destroy). */
  abort(): void
}

/** Rejects with `{error: MicError}`; "unsupported" when `getUserMedia` or `MediaRecorder` is missing. */
export type CaptureFactory = (events: CaptureEvents) => Promise<Capture>

/** One chunk per second bounds what a dying track can lose (R-05). */
export const TIMESLICE_MS = 1000
export const AUDIO_BITS_PER_SECOND = 128_000
/** How long `stop()` waits for the recorder's final events before using the chunks it has (R-05). */
export const STOP_TIMEOUT_MS = 2000

const fail = (error: MicError): {error: MicError} => ({error})

export const openCapture: CaptureFactory = async events => {
  const devices = typeof navigator === "undefined" ? undefined : navigator.mediaDevices
  if (!devices?.getUserMedia || typeof MediaRecorder === "undefined") throw fail("unsupported")

  let stream: MediaStream
  try {
    stream = await devices.getUserMedia({
      audio: {echoCancellation: false, noiseSuppression: false, autoGainControl: false, channelCount: 1},
    })
  } catch (error) {
    throw fail(classify(error))
  }

  const releaseTracks = (): void => stream.getTracks().forEach(track => track.stop())

  let recorder: MediaRecorder
  try {
    const mimeType = chooseMimeType(type => MediaRecorder.isTypeSupported(type))
    recorder = new MediaRecorder(stream, {
      ...(mimeType === "" ? {} : {mimeType}),
      audioBitsPerSecond: AUDIO_BITS_PER_SECOND,
    })
  } catch {
    releaseTracks()
    throw fail("unsupported")
  }

  const chunks: Blob[] = []
  let closed = false
  let ended = false
  let markStopped: () => void = () => {}
  const stopped = new Promise<void>(resolve => (markStopped = resolve))

  recorder.onstart = () => {
    if (!closed) events.onStarted()
  }
  recorder.ondataavailable = event => {
    if (event.data.size > 0) chunks.push(event.data)
  }
  recorder.onstop = () => markStopped()
  recorder.onerror = () => markStopped()
  const onTrackEnded = (): void => {
    if (closed || ended) return
    ended = true
    events.onEnded()
  }
  for (const track of stream.getTracks()) track.onended = onTrackEnded

  const stopRecorder = (): void => {
    try {
      if (recorder.state !== "inactive") recorder.stop()
    } catch {
      markStopped()
    }
  }

  try {
    recorder.start(TIMESLICE_MS)
  } catch {
    closed = true
    releaseTracks()
    throw fail("unsupported")
  }
  recordFeatureUse("recorder")

  let result: Promise<{audio: Blob; mimeType: string}> | null = null

  return {
    stop() {
      result ??= (async () => {
        stopRecorder()
        releaseTracks()
        let timer: ReturnType<typeof setTimeout> | undefined
        const timeout = new Promise<void>(resolve => {
          timer = setTimeout(resolve, STOP_TIMEOUT_MS)
        })
        await Promise.race([stopped, timeout])
        clearTimeout(timer)
        closed = true
        const mimeType = recorder.mimeType
        return {audio: new Blob(chunks, {type: mimeType}), mimeType}
      })()
      return result
    },
    abort() {
      if (closed) return
      closed = true
      recorder.ondataavailable = null
      recorder.onstart = null
      recorder.onstop = null
      recorder.onerror = null
      stopRecorder()
      releaseTracks()
      chunks.length = 0
    },
  }
}
