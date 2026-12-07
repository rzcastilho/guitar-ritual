import {beforeEach, describe, expect, it, vi} from "vitest"
import {t} from "../js/i18n/catalog"
import {initOfflineIndicator} from "../js/offline_indicator"

describe("offline indicator", () => {
  beforeEach(() => {
    document.documentElement.lang = "pt-BR"
    document.body.innerHTML =
      '<div id="offline-indicator" role="status" aria-live="polite" hidden></div><main id="main"><p>content</p></main>'
  })

  const banner = () => document.getElementById("offline-indicator")!

  it("shows the catalog text on `offline` and hides on `online`", () => {
    initOfflineIndicator()
    window.dispatchEvent(new Event("offline"))
    expect(banner().hidden).toBe(false)
    expect(banner().textContent).toBe(t("offline.indicator"))

    window.dispatchEvent(new Event("online"))
    expect(banner().hidden).toBe(true)
    expect(banner().textContent).toBe("")
  })

  it("leaves the existing content untouched", () => {
    initOfflineIndicator()
    const before = document.getElementById("main")!.outerHTML
    window.dispatchEvent(new Event("offline"))
    expect(document.getElementById("main")!.outerHTML).toBe(before)
  })

  it("follows LiveSocket errors while offline and reconnects", () => {
    let onError = () => {}
    let onOpen = () => {}
    initOfflineIndicator({
      onError: cb => { onError = cb },
      onOpen: cb => { onOpen = cb },
    })
    vi.spyOn(navigator, "onLine", "get").mockReturnValue(false)
    onError()
    expect(banner().hidden).toBe(false)
    onOpen()
    expect(banner().hidden).toBe(true)
  })
})
