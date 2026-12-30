import {describe, expect, it, vi} from "vitest"
import {ScreenWake, type WakeLock} from "../js/practice/wake_lock"

function fakeSentinel() {
  const listeners: Array<() => void> = []
  return {
    release: vi.fn(() => Promise.resolve()),
    addEventListener: (_type: "release", listener: () => void) => listeners.push(listener),
    fire: () => listeners.forEach(listener => listener()),
  }
}

function setup() {
  const sentinels: Array<ReturnType<typeof fakeSentinel>> = []
  const request = vi.fn(() => {
    const sentinel = fakeSentinel()
    sentinels.push(sentinel)
    return Promise.resolve(sentinel)
  })
  const wakeLock = {request} as unknown as WakeLock
  const doc = document.implementation.createHTMLDocument("t")
  let visibility = "visible"
  Object.defineProperty(doc, "visibilityState", {get: () => visibility})
  const show = (value: "visible" | "hidden") => {
    visibility = value
    doc.dispatchEvent(new Event("visibilitychange"))
  }
  return {request, sentinels, wakeLock, doc, show}
}

const flush = () => new Promise(resolve => setTimeout(resolve, 0))

describe("ScreenWake", () => {
  it("requests once while a request is pending or held", async () => {
    const {request, wakeLock, doc} = setup()
    const wake = new ScreenWake({wakeLock, document: doc})
    wake.want(true)
    wake.want(true)
    expect(request).toHaveBeenCalledTimes(1)
    expect(request).toHaveBeenCalledWith("screen")
    await flush()
    wake.want(true)
    expect(request).toHaveBeenCalledTimes(1)
  })

  it("releases on want(false) and on destroy, and stops listening", async () => {
    const {request, sentinels, wakeLock, doc, show} = setup()
    const wake = new ScreenWake({wakeLock, document: doc})
    wake.want(true)
    await flush()
    wake.want(false)
    expect(sentinels[0]?.release).toHaveBeenCalledTimes(1)

    wake.want(true)
    await flush()
    wake.destroy()
    expect(sentinels[1]?.release).toHaveBeenCalledTimes(1)
    show("visible")
    expect(request).toHaveBeenCalledTimes(2)
  })

  it("requests again on return to visible when wanted and the lock is gone", async () => {
    const {request, sentinels, wakeLock, doc, show} = setup()
    const wake = new ScreenWake({wakeLock, document: doc})
    wake.want(true)
    await flush()
    show("hidden")
    sentinels[0]?.fire()
    show("visible")
    expect(request).toHaveBeenCalledTimes(2)
  })

  it("does not request while hidden, nor on visible when not wanted", async () => {
    const {request, wakeLock, doc, show} = setup()
    const wake = new ScreenWake({wakeLock, document: doc})
    show("hidden")
    wake.want(true)
    expect(request).not.toHaveBeenCalled()
    show("visible")
    expect(request).toHaveBeenCalledTimes(1)
    await flush()
    wake.want(false)
    show("visible")
    expect(request).toHaveBeenCalledTimes(1)
  })

  it("releases a lock that arrives after want(false)", async () => {
    const {sentinels, wakeLock, doc} = setup()
    const wake = new ScreenWake({wakeLock, document: doc})
    wake.want(true)
    wake.want(false)
    await flush()
    expect(sentinels[0]?.release).toHaveBeenCalledTimes(1)
  })

  it("swallows a missing API, a rejection and a throw without console output", async () => {
    const error = vi.spyOn(console, "error").mockImplementation(() => {})
    const warn = vi.spyOn(console, "warn").mockImplementation(() => {})
    const doc = document.implementation.createHTMLDocument("t")

    const missing = new ScreenWake({wakeLock: undefined, document: doc})
    missing.want(true)
    missing.want(false)
    missing.destroy()

    const rejecting = new ScreenWake({
      wakeLock: {request: () => Promise.reject(new Error("NotAllowedError"))} as unknown as WakeLock,
      document: doc,
    })
    rejecting.want(true)
    await flush()
    rejecting.destroy()

    const throwing = new ScreenWake({
      wakeLock: {request: () => { throw new Error("boom") }} as unknown as WakeLock,
      document: doc,
    })
    expect(() => throwing.want(true)).not.toThrow()
    throwing.destroy()

    expect(error).not.toHaveBeenCalled()
    expect(warn).not.toHaveBeenCalled()
    error.mockRestore()
    warn.mockRestore()
  })
})
