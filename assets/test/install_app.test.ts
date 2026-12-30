import {afterEach, beforeEach, describe, expect, it, vi} from "vitest"
import {InstallApp, modeOf, resetInstall, type InstallAppHook, type InstallOffer} from "../js/install_app"

const html = `
  <div id="account-menu">
    <button id="account-menu-trigger" aria-expanded="true">Menu</button>
    <div id="account-menu-panel">
      <div id="account-install" class="account-install" hidden>
        <button id="account-install-button" type="button" aria-expanded="false" aria-controls="account-install-help">Install app</button>
        <div id="account-install-help" hidden><ol><li>One</li><li>Two</li><li>Three</li></ol><p>Other</p></div>
      </div>
    </div>
  </div>`

const el = (id: string) => document.getElementById(id) as HTMLElement
const button = () => el("account-install-button") as HTMLButtonElement

const flush = async () => {
  for (let i = 0; i < 6; i++) await Promise.resolve()
}

function offer(outcome: "accepted" | "dismissed" = "accepted") {
  const event = new Event("beforeinstallprompt", {cancelable: true}) as InstallOffer
  event.prompt = vi.fn(async () => {})
  event.userChoice = Promise.resolve({outcome})
  return event
}

function standalone(matches: boolean) {
  window.matchMedia = vi.fn((query: string) => ({matches: matches && query === "(display-mode: standalone)"})) as unknown as typeof window.matchMedia
}

describe("InstallApp hook", () => {
  let hook: InstallAppHook
  let fetchMock: ReturnType<typeof vi.fn>

  const mount = () => {
    hook = Object.create(InstallApp) as InstallAppHook
    hook.el = el("account-install")
    hook.mounted()
  }

  beforeEach(() => {
    resetInstall()
    standalone(false)
    document.body.innerHTML = html
    fetchMock = vi.fn()
    vi.stubGlobal("fetch", fetchMock)
  })

  afterEach(() => {
    hook?.destroyed()
    vi.unstubAllGlobals()
    delete (navigator as {standalone?: boolean}).standalone
  })

  it("shows the manual mode when the browser made no offer", () => {
    mount()
    expect(modeOf()).toBe("manual")
    expect(el("account-install").hidden).toBe(false)
    expect(button().getAttribute("aria-expanded")).toBe("false")
    expect(el("account-install-help").hidden).toBe(true)
  })

  it("toggles the explanation and aria-expanded in the manual mode", () => {
    mount()
    button().click()
    expect(button().getAttribute("aria-expanded")).toBe("true")
    expect(el("account-install-help").hidden).toBe(false)
    button().click()
    expect(button().getAttribute("aria-expanded")).toBe("false")
    expect(el("account-install-help").hidden).toBe(true)
  })

  it("collapses the explanation when the menu closes", async () => {
    mount()
    button().click()
    expect(el("account-install-help").hidden).toBe(false)
    el("account-menu-panel").setAttribute("hidden", "hidden")
    await new Promise(resolve => setTimeout(resolve, 0))
    expect(el("account-install-help").hidden).toBe(true)
    expect(button().getAttribute("aria-expanded")).toBe("false")
  })

  it("keeps the offer, switches to the prompt mode and uses it once", async () => {
    mount()
    const event = offer()
    window.dispatchEvent(event)
    expect(event.defaultPrevented).toBe(true)
    expect(modeOf()).toBe("prompt")
    expect(button().hasAttribute("aria-expanded")).toBe(false)
    expect(el("account-install-help").hidden).toBe(true)

    button().click()
    await flush()
    expect(event.prompt).toHaveBeenCalledTimes(1)
    button().click()
    await flush()
    expect(event.prompt).toHaveBeenCalledTimes(1)
  })

  it("picks the offer up when it came before the menu was mounted", () => {
    window.dispatchEvent(offer())
    mount()
    expect(modeOf()).toBe("prompt")
    expect(el("account-install").hidden).toBe(false)
  })

  it("falls back to the manual mode and keeps the entry after a dismissal (FR-008)", async () => {
    mount()
    window.dispatchEvent(offer("dismissed"))
    button().click()
    await flush()
    expect(modeOf()).toBe("manual")
    expect(el("account-install").hidden).toBe(false)
    expect(button().getAttribute("aria-expanded")).toBe("false")
  })

  it("hides after an accepted choice and after appinstalled", async () => {
    mount()
    window.dispatchEvent(offer("accepted"))
    button().click()
    await flush()
    expect(el("account-install").hidden).toBe(true)

    resetInstall()
    hook.updated()
    expect(el("account-install").hidden).toBe(false)
    window.dispatchEvent(new Event("appinstalled"))
    expect(el("account-install").hidden).toBe(true)
    expect(modeOf()).toBe("hidden")
  })

  it("is hidden in a standalone window (display-mode)", () => {
    standalone(true)
    mount()
    expect(modeOf()).toBe("hidden")
    expect(el("account-install").hidden).toBe(true)
  })

  it("is hidden in a standalone iOS home-screen app", () => {
    Object.defineProperty(navigator, "standalone", {value: true, configurable: true})
    mount()
    expect(el("account-install").hidden).toBe(true)
  })

  it("re-applies the state after a server patch and after a reconnect", () => {
    mount()
    button().click()
    // A language re-render resets the server attributes.
    el("account-install").hidden = true
    el("account-install-help").hidden = true
    button().setAttribute("aria-expanded", "false")

    hook.updated()
    expect(el("account-install").hidden).toBe(false)
    expect(el("account-install-help").hidden).toBe(false)
    expect(button().getAttribute("aria-expanded")).toBe("true")

    el("account-install").hidden = true
    hook.reconnected()
    expect(el("account-install").hidden).toBe(false)
  })

  it("sends no request and writes no storage in any mode (FR-019)", async () => {
    const local = vi.spyOn(Storage.prototype, "setItem")
    mount()
    button().click()
    window.dispatchEvent(offer())
    button().click()
    await flush()
    window.dispatchEvent(new Event("appinstalled"))
    expect(fetchMock).not.toHaveBeenCalled()
    expect(local).not.toHaveBeenCalled()
    expect(document.cookie).toBe("")
    local.mockRestore()
  })
})
