import {afterEach, beforeEach, describe, expect, it, vi} from "vitest"
import {SaveIndicator} from "../js/states/save_indicator"
import {LoadState} from "../js/states/load_state"
import {loadFailed} from "../js/states/skeleton"
import {initConnection} from "../js/states/connection"
import {ThemeControl, type ThemeControlHook} from "../js/theme"
import {SessionEndAnimationControl} from "../js/session_end_animation"

const lang = (value: string) => {
  document.documentElement.lang = value
  window.dispatchEvent(new CustomEvent("fm:language-changed"))
}

beforeEach(() => {
  vi.useFakeTimers()
  document.documentElement.lang = "pt-BR"
  document.body.innerHTML = ""
})

afterEach(() => vi.useRealTimers())

describe("SaveIndicator", () => {
  it("redraws the current state in the new language and stops after destroy", () => {
    document.body.innerHTML = '<div id="ind"></div>'
    const region = document.getElementById("ind")!
    const indicator = new SaveIndicator({retryId: "retry", onRetry: () => {}, el: region})
    indicator.notSaved()
    expect(region.textContent).toContain("Não salvo")

    lang("en-US")
    expect(region.textContent).toContain("Not saved")
    expect(region.textContent).toContain("Try again")
    expect(indicator.state).toBe("not_saved")

    indicator.destroy()
    lang("pt-BR")
    expect(region.textContent).toContain("Not saved")
  })
})

describe("LoadState", () => {
  function setup() {
    document.body.innerHTML = '<div id="region"><p id="content">x</p></div>'
    const region = document.getElementById("region")!
    const retry = vi.fn()
    const load = new LoadState({
      region,
      label: () => (document.documentElement.lang === "en-US" ? "Loading" : "Carregando"),
      skeleton: () => document.createElement("div"),
      failure: () => loadFailed("exercises", "ex", retry),
    })
    return {region, load}
  }

  it("updates the busy label while loading and the failure block once failed", () => {
    const {region, load} = setup()
    load.start()
    expect(region.getAttribute("aria-label")).toBe("Carregando")
    lang("en-US")
    expect(region.getAttribute("aria-label")).toBe("Loading")
    expect(load.phase).toBe("pending")

    load.fail()
    expect(region.querySelector(".load-failed-text")?.textContent).toBe("Check your connection and try again.")
    lang("pt-BR")
    expect(region.querySelector(".load-failed-text")?.textContent).toBe("Verifique sua conexão e tente de novo.")
    expect(load.phase).toBe("failed")
    expect((document.getElementById("content") as HTMLElement).hidden).toBe(true)
  })

  it("stops after destroy", () => {
    const {region, load} = setup()
    load.start()
    load.destroy()
    lang("en-US")
    expect(region.hasAttribute("aria-label")).toBe(false)
  })
})

describe("connection banner", () => {
  it("re-renders the offline texts", () => {
    document.body.innerHTML =
      '<div id="offline-banner" data-offline-context="plan" hidden><p><strong class="offline-banner-title"></strong><span class="offline-banner-detail"></span></p><span id="offline-pending" hidden></span></div>'
    initConnection()
    window.dispatchEvent(new Event("offline"))
    const title = () => document.querySelector(".offline-banner-title")!.textContent
    expect(title()).toBe("Você está sem conexão.")
    lang("en-US")
    expect(title()).toBe("You're offline.")
    window.dispatchEvent(new Event("online"))
  })
})

describe("ThemeControl", () => {
  let hook: ThemeControlHook
  beforeEach(() => {
    document.body.innerHTML = `
      <div id="theme-preference">
        <button id="theme-option-system" data-theme-value="system"></button>
        <button id="theme-option-dark" data-theme-value="dark"></button>
        <div id="theme-save-status"></div>
        <p id="theme-announcement" role="status"></p>
      </div>`
    document.documentElement.setAttribute("data-theme-preference", "system")
    vi.stubGlobal("requestAnimationFrame", () => 0)
    hook = Object.assign(Object.create(ThemeControl), {
      el: document.getElementById("theme-preference"),
      pushEvent: () => undefined,
    })
    hook.mounted()
  })

  it("re-renders the announcement and the indicator, then stops after destroy", () => {
    document.getElementById("theme-option-dark")!.click()
    vi.advanceTimersByTime(300)
    const announcement = () => document.getElementById("theme-announcement")!.textContent
    const status = () => document.getElementById("theme-save-status")!.textContent
    expect(announcement()).toBe("Tema: escuro")
    expect(status()).toContain("Salvando")

    lang("en-US")
    expect(announcement()).toBe("Theme: dark")
    expect(status()).toContain("Saving")
    expect(hook.selected).toBe("dark")

    hook.destroyed()
    lang("pt-BR")
    expect(announcement()).toBe("Theme: dark")
  })

  it("leaves an empty announcement empty", () => {
    lang("en-US")
    expect(document.getElementById("theme-announcement")!.textContent).toBe("")
    hook.destroyed()
  })
})

describe("SessionEndAnimationControl", () => {
  it("re-renders the announcement", () => {
    document.body.innerHTML = `
      <div id="sea">
        <button data-enabled="true" aria-pressed="false"></button>
        <button data-enabled="false" aria-pressed="true"></button>
        <p id="session-end-animation-status"></p>
      </div>`
    const hook = Object.assign(Object.create(SessionEndAnimationControl), {
      el: document.getElementById("sea"),
      pushEvent: (_e: string, payload: {seq: number}, reply: (r: object) => void) =>
        reply({ok: true, enabled: true, seq: payload.seq}),
    })
    hook.mounted()
    ;(document.querySelector('[data-enabled="true"]') as HTMLElement).click()
    const status = () => document.getElementById("session-end-animation-status")!.textContent
    expect(status()).toBe("Animação ao fim da sessão: ligada")
    lang("en-US")
    expect(status()).toBe("Session-end animation: on")
    hook.destroyed()
    lang("pt-BR")
    expect(status()).toBe("Session-end animation: on")
  })
})
