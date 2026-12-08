import {afterEach, beforeEach, describe, expect, it, vi} from "vitest"
import {bindClipEvents, focusById, focusFirstInvalid} from "../js/video_clips"

describe("clip focus", () => {
  beforeEach(() => {
    document.body.innerHTML = `
      <fieldset id="clip-fields">
        <input id="clip_url">
        <input id="clip_end" aria-invalid="true">
        <input id="clip_name" aria-invalid="true">
      </fieldset>
      <button id="clip-remove-c-1">Remove</button>`
    vi.stubGlobal("requestAnimationFrame", (cb: FrameRequestCallback) => {
      cb(0)
      return 0
    })
  })

  afterEach(() => vi.unstubAllGlobals())

  it("focuses the element with the given id", () => {
    focusById("clip_url")
    expect(document.activeElement?.id).toBe("clip_url")
  })

  it("ignores a missing id or element", () => {
    focusById(undefined)
    focusById("nope")
    expect(document.activeElement).toBe(document.body)
  })

  it("focuses the first invalid clip field", () => {
    focusFirstInvalid()
    expect(document.activeElement?.id).toBe("clip_end")
  })

  it("registers clip:focus and clip:focus_invalid on a hook", () => {
    const handlers: Record<string, (payload?: unknown) => void> = {}
    bindClipEvents({
      el: document.body,
      handleEvent: (event, cb) => {
        handlers[event] = cb
      },
    })

    handlers["clip:focus"]({id: "clip-remove-c-1"})
    expect(document.activeElement?.id).toBe("clip-remove-c-1")

    handlers["clip:focus_invalid"]()
    expect(document.activeElement?.id).toBe("clip_end")
  })
})
