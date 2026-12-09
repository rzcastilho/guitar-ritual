import {beforeEach, describe, expect, it} from "vitest"
import {AvatarFallback} from "../js/avatar"

function frame(complete: boolean, naturalWidth: number) {
  document.body.innerHTML = `
    <span id="av-frame"><img id="av" alt="" src="x.png"><span id="av-initials" class="avatar-initials" hidden>AS</span></span>`
  const img = document.getElementById("av") as HTMLImageElement
  Object.defineProperty(img, "complete", {value: complete, configurable: true})
  Object.defineProperty(img, "naturalWidth", {value: naturalWidth, configurable: true})
  const el = document.getElementById("av-frame") as HTMLElement
  const initials = document.getElementById("av-initials") as HTMLElement
  AvatarFallback.mounted.call({el})
  return {img, initials}
}

beforeEach(() => {
  document.body.innerHTML = ""
})

describe("AvatarFallback", () => {
  it("swaps to the initials when the image fires error", () => {
    const {img, initials} = frame(false, 0)
    expect(img.hidden).toBe(false)
    img.dispatchEvent(new Event("error"))
    expect(img.hidden).toBe(true)
    expect(initials.hidden).toBe(false)
  })

  it("swaps on mount when the image already failed", () => {
    const {img, initials} = frame(true, 0)
    expect(img.hidden).toBe(true)
    expect(initials.hidden).toBe(false)
  })

  it("does not swap when the image loaded", () => {
    const {img, initials} = frame(true, 48)
    expect(img.hidden).toBe(false)
    expect(initials.hidden).toBe(true)
  })

  it("does nothing without an image", () => {
    document.body.innerHTML = `<span id="f"><span class="avatar-initials">A</span></span>`
    expect(() => AvatarFallback.mounted.call({el: document.getElementById("f") as HTMLElement})).not.toThrow()
  })
})
