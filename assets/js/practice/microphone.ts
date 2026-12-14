// Microphone adapter of the tuner (contracts/tuner-engine.md § 4; research R-02–R-04): its own
// AudioContext, a raw (unprocessed) capture and an AudioWorklet that posts 512-sample hops.
// Nothing is played back and nothing leaves the device.

import {WORKLET_NAME, WORKLET_SOURCE} from "./tuner_worklet"

export type MicError = "denied" | "missing" | "in_use" | "unsupported"
export type MicEvents = {onHop(samples: Float32Array, sampleRate: number): void; onEnded(): void}
export interface Microphone {
  stop(): void
}
/** Rejects with `{error: MicError}`. */
export type MicrophoneFactory = (events: MicEvents) => Promise<Microphone>

/** How long the context may take to reach `running` before the device counts as held elsewhere. */
const RUNNING_TIMEOUT_MS = 2000

/** Maps what `getUserMedia` rejected with to a tuner error (R-04); anything unknown reads as `missing`. */
export function classify(error: unknown): MicError {
  const name = typeof error === "object" && error !== null ? (error as {name?: unknown}).name : undefined
  switch (name) {
    case "NotAllowedError":
    case "SecurityError":
      return "denied"
    case "NotReadableError":
    case "AbortError":
      return "in_use"
    default:
      return "missing"
  }
}

type AudioContextCtor = new () => AudioContext

function audioContextCtor(): AudioContextCtor | undefined {
  const w = window as unknown as {AudioContext?: AudioContextCtor; webkitAudioContext?: AudioContextCtor}
  return w.AudioContext ?? w.webkitAudioContext
}

const fail = (error: MicError): {error: MicError} => ({error})

async function reachRunning(context: AudioContext): Promise<boolean> {
  if (context.state === "running") return true
  let timer: ReturnType<typeof setTimeout> | undefined
  const timeout = new Promise<boolean>(resolve => {
    timer = setTimeout(() => resolve(false), RUNNING_TIMEOUT_MS)
  })
  const resumed = context.resume().then(
    () => context.state === "running",
    () => false,
  )
  const ok = await Promise.race([resumed, timeout])
  clearTimeout(timer)
  return ok
}

/** Must be called synchronously from the press handler: the context is created and resumed before the first `await`. */
export const openMicrophone: MicrophoneFactory = async events => {
  const Context = audioContextCtor()
  const devices = typeof navigator === "undefined" ? undefined : navigator.mediaDevices
  if (!Context || !devices?.getUserMedia || typeof AudioWorkletNode === "undefined") throw fail("unsupported")

  const context = new Context()
  const running = reachRunning(context)
  let stream: MediaStream | undefined
  let source: MediaStreamAudioSourceNode | undefined
  let node: AudioWorkletNode | undefined
  let stopped = false

  const stop = (): void => {
    if (stopped) return
    stopped = true
    if (node) node.port.onmessage = null
    source?.disconnect()
    node?.disconnect()
    stream?.getTracks().forEach(track => track.stop())
    void context.close().catch(() => {})
  }

  try {
    try {
      stream = await devices.getUserMedia({
        audio: {echoCancellation: false, noiseSuppression: false, autoGainControl: false, channelCount: 1},
      })
    } catch (error) {
      throw fail(classify(error))
    }

    const url = URL.createObjectURL(new Blob([WORKLET_SOURCE], {type: "text/javascript"}))
    try {
      await context.audioWorklet.addModule(url)
    } catch {
      throw fail("unsupported")
    } finally {
      URL.revokeObjectURL(url)
    }

    if (!(await running)) throw fail("in_use")

    source = context.createMediaStreamSource(stream)
    node = new AudioWorkletNode(context, WORKLET_NAME, {numberOfInputs: 1, numberOfOutputs: 0, channelCount: 1})
    node.port.onmessage = message => {
      if (!stopped) events.onHop(message.data as Float32Array, context.sampleRate)
    }
    source.connect(node)
    stream.getAudioTracks().forEach(track =>
      track.addEventListener("ended", () => {
        if (stopped) return
        stop()
        events.onEnded()
      }),
    )
  } catch (error) {
    stop()
    throw error
  }

  return {stop}
}
