import {afterEach, beforeEach, describe, expect, it, vi} from "vitest"
import {bindAddGoogle, type AddGoogleDeps} from "../js/add_google"
import {POPUP_FEATURES, POPUP_NAME} from "../js/sign_in"

type Listener = (event: MessageEvent) => void

function setup(popup: Partial<Window> | null = {closed: false, focus: vi.fn()} as Partial<Window>) {
  document.body.innerHTML = `<a id="sign-in-method-google-add" href="/auth/google?intent=add">Add with Google</a>`
  const link = document.getElementById("sign-in-method-google-add") as HTMLAnchorElement
  const listeners: Listener[] = []
  const deps: AddGoogleDeps = {
    open: vi.fn(() => popup as Window | null),
    navigate: vi.fn(),
    createChannel: () => ({addEventListener: (_type, listener) => listeners.push(listener), close: vi.fn()}),
  }
  const unbind = bindAddGoogle(link, deps)
  return {link, deps, unbind, receive: (data: unknown) => listeners.forEach(l => l({data} as MessageEvent))}
}

describe("bindAddGoogle", () => {
  let unbind: (() => void) | undefined

  beforeEach(() => {
    unbind = undefined
  })

  afterEach(() => unbind?.())

  it("opens the add flow in the sign-in popup instead of following the link", () => {
    const ctx = setup()
    unbind = ctx.unbind

    const event = new MouseEvent("click", {bubbles: true, cancelable: true})
    ctx.link.dispatchEvent(event)

    expect(event.defaultPrevented).toBe(true)
    expect(ctx.deps.open).toHaveBeenCalledWith(expect.stringContaining("/auth/google?intent=add"), POPUP_NAME, POPUP_FEATURES)
    expect(ctx.deps.navigate).not.toHaveBeenCalled()
  })

  it("focuses the popup that is already open", () => {
    const popup = {closed: false, focus: vi.fn()}
    const ctx = setup(popup)
    unbind = ctx.unbind

    ctx.link.click()
    ctx.link.click()

    expect(ctx.deps.open).toHaveBeenCalledTimes(1)
    expect(popup.focus).toHaveBeenCalledTimes(1)
  })

  it("sends the whole window through the flow when the popup is blocked", () => {
    const ctx = setup(null)
    unbind = ctx.unbind

    ctx.link.click()

    expect(ctx.deps.navigate).toHaveBeenCalledWith("/auth/google?intent=add")
  })

  it("leaves a modified click to the browser", () => {
    const ctx = setup()
    unbind = ctx.unbind

    const event = new MouseEvent("click", {bubbles: true, cancelable: true, ctrlKey: true})
    ctx.link.dispatchEvent(event)

    expect(event.defaultPrevented).toBe(false)
    expect(ctx.deps.open).not.toHaveBeenCalled()
  })

  it("reloads the screen when the popup reports success", () => {
    const ctx = setup()
    unbind = ctx.unbind

    ctx.receive({type: "sign-in-outcome", outcome: "success", destination: "/account/sign-in-methods"})

    expect(ctx.deps.navigate).toHaveBeenCalledWith("/account/sign-in-methods")
  })

  it("ignores other outcomes and unknown messages", () => {
    const ctx = setup()
    unbind = ctx.unbind

    ctx.receive({type: "sign-in-outcome", outcome: "failed"})
    ctx.receive({type: "other"})

    expect(ctx.deps.navigate).not.toHaveBeenCalled()
  })

  it("never navigates to an address outside the site", () => {
    const ctx = setup()
    unbind = ctx.unbind

    ctx.receive({type: "sign-in-outcome", outcome: "success", destination: "//evil.example"})

    expect(ctx.deps.navigate).toHaveBeenCalledWith("/plan")
  })
})
