import {beforeEach, describe, expect, it, vi} from "vitest"
import {initConnection, isOffline, pendingChanged, registerPendingSource} from "../js/states/connection"

const BANNER = (context: string) =>
  `<div id="offline-banner" data-offline-context="${context}" hidden>` +
  '<div class="offline-banner-box"><p><strong class="offline-banner-title"></strong><span class="offline-banner-detail"></span></p>' +
  '<span id="offline-pending" hidden></span></div></div><main id="main"><p>content</p></main>'

describe("connection", () => {
  const banner = () => document.getElementById("offline-banner")!
  const tag = () => document.getElementById("offline-pending")!

  function mount(context: string, lang = "en") {
    document.documentElement.lang = lang
    document.body.innerHTML = BANNER(context)
    initConnection()
  }

  beforeEach(() => {
    vi.restoreAllMocks()
    window.dispatchEvent(new Event("online"))
  })

  it("shows the banner with the context text on `offline` and hides it on `online`", () => {
    mount("plan")
    window.dispatchEvent(new Event("offline"))
    expect(banner().hidden).toBe(false)
    expect(isOffline()).toBe(true)
    expect(banner().querySelector(".offline-banner-title")!.textContent).toBe("You're offline.")
    expect(banner().querySelector(".offline-banner-detail")!.textContent).toContain("plan changes")

    window.dispatchEvent(new Event("online"))
    expect(banner().hidden).toBe(true)
    expect(isOffline()).toBe(false)
  })

  it("uses the practice and general texts of the context", () => {
    mount("practice")
    window.dispatchEvent(new Event("offline"))
    expect(banner().querySelector(".offline-banner-detail")!.textContent).toContain("Timer, metronome, tuner, recorder")

    mount("general")
    window.dispatchEvent(new Event("offline"))
    expect(banner().querySelector(".offline-banner-detail")!.textContent).toContain("What's on screen")
  })

  it("names all six practice tools in both languages", () => {
    const tools = {
      en: ["timer", "metronome", "tuner", "recorder", "tablature", "fretboard"],
      pt: ["cronômetro", "metrônomo", "afinador", "gravador", "tablatura", "braço"],
    }
    for (const [lang, words] of [["en", tools.en], ["pt-BR", tools.pt]] as const) {
      mount("practice", lang)
      window.dispatchEvent(new Event("offline"))
      const text = banner().querySelector(".offline-banner-detail")!.textContent!.toLowerCase()
      for (const word of words) expect(text, `${lang}: ${word}`).toContain(word)
    }
  })

  it("leaves the existing content untouched", () => {
    mount("general")
    const before = document.getElementById("main")!.outerHTML
    window.dispatchEvent(new Event("offline"))
    expect(document.getElementById("main")!.outerHTML).toBe(before)
  })

  it("follows LiveSocket errors only while offline and reconnects on open", () => {
    let onError = () => {}
    let onOpen = () => {}
    document.documentElement.lang = "en"
    document.body.innerHTML = BANNER("general")
    initConnection({
      onError: cb => { onError = cb },
      onOpen: cb => { onOpen = cb },
    })

    onError()
    expect(banner().hidden).toBe(true)

    vi.spyOn(navigator, "onLine", "get").mockReturnValue(false)
    onError()
    expect(banner().hidden).toBe(false)
    onOpen()
    expect(banner().hidden).toBe(true)
  })

  describe("waiting tag", () => {
    it("is hidden at zero and pluralizes in en", () => {
      mount("practice")
      let count = 0
      const unregister = registerPendingSource("outbox", () => count)
      window.dispatchEvent(new Event("offline"))
      expect(tag().hidden).toBe(true)

      count = 1
      pendingChanged()
      expect(tag().hidden).toBe(false)
      expect(tag().textContent).toBe("1 entry waiting to sync")

      count = 2
      pendingChanged()
      expect(tag().textContent).toBe("2 entries waiting to sync")
      unregister()
    })

    it("pluralizes in pt-BR", () => {
      mount("practice", "pt-BR")
      let count = 1
      const unregister = registerPendingSource("outbox", () => count)
      window.dispatchEvent(new Event("offline"))
      expect(tag().textContent).toMatch(/^1 /)
      count = 2
      pendingChanged()
      expect(tag().textContent).toMatch(/^2 /)
      unregister()
    })

    it("sums the registered sources and drops unregistered ones", () => {
      mount("plan")
      const off1 = registerPendingSource("outbox", () => 1)
      const off2 = registerPendingSource("plan", () => 2)
      window.dispatchEvent(new Event("offline"))
      expect(tag().textContent).toBe("3 entries waiting to sync")

      off2()
      expect(tag().textContent).toBe("1 entry waiting to sync")
      off1()
      expect(tag().hidden).toBe(true)
    })
  })
})
