import {afterEach, beforeEach, describe, expect, it, vi} from "vitest"
import {DataExport, canStart, connectionChanged, filenameFrom, type DataExportHook} from "../js/data_export"

const html = `
  <meta name="csrf-token" content="tok">
  <form id="data-export-form" action="/account/export" method="post" data-signin-url="/sign-in?return_to=%2Faccount%2Fexport">
    <button id="data-export-submit" type="submit">Export</button>
    <p id="data-export-status" role="status" data-busy-text="Preparing your file…" data-done-text="Your file is ready."></p>
    <p id="data-export-busy" hidden>Preparing</p>
    <div id="data-export-error" hidden><button id="data-export-retry" type="button">Try again</button></div>
    <div id="data-export-offline" hidden>Offline</div>
  </form>`

const el = (id: string) => document.getElementById(id) as HTMLElement
const form = () => el("data-export-form") as HTMLFormElement

const response = (status: number, headers: Record<string, string> = {}, body = "{}") =>
  ({status, headers: new Headers(headers), blob: async () => new Blob([body])}) as Response

describe("data_export pure helpers", () => {
  it("only idle and failed can start", () => {
    expect(canStart("idle")).toBe(true)
    expect(canStart("failed")).toBe(true)
    expect(canStart("busy")).toBe(false)
    expect(canStart("offline")).toBe(false)
  })

  it("remembers the state to restore after offline", () => {
    expect(connectionChanged("idle", "idle", false)).toEqual({state: "offline", previous: "idle"})
    expect(connectionChanged("failed", "idle", false)).toEqual({state: "offline", previous: "failed"})
    expect(connectionChanged("offline", "failed", true)).toEqual({state: "failed", previous: "failed"})
  })

  it("reads the file name from the header and falls back to the UTC date", () => {
    expect(filenameFrom('attachment; filename="fretmonk-data-2026-12-12.json"')).toBe("fretmonk-data-2026-12-12.json")
    expect(filenameFrom(null, new Date("2026-12-12T23:30:00Z"))).toBe("fretmonk-data-2026-12-12.json")
  })
})

describe("DataExport hook", () => {
  let hook: DataExportHook
  let saved: Array<{download: string}>
  let fetchMock: ReturnType<typeof vi.fn>

  const flush = async () => {
    for (let i = 0; i < 5; i++) await Promise.resolve()
  }

  beforeEach(() => {
    document.body.innerHTML = html
    saved = []
    fetchMock = vi.fn()
    vi.stubGlobal("fetch", fetchMock)
    vi.stubGlobal("URL", {createObjectURL: () => "blob:x", revokeObjectURL: () => {}})
    vi.spyOn(HTMLAnchorElement.prototype, "click").mockImplementation(function (this: HTMLAnchorElement) {
      saved.push({download: this.download})
    })
    hook = {...DataExport, el: form()} as DataExportHook
    hook.mounted()
  })

  afterEach(() => {
    hook.destroyed()
    vi.restoreAllMocks()
    vi.unstubAllGlobals()
  })

  const submit = () => form().dispatchEvent(new Event("submit", {cancelable: true}))

  it("saves the response under the header's file name and returns to idle", async () => {
    fetchMock.mockResolvedValue(response(200, {"content-disposition": 'attachment; filename="fretmonk-data-2026-12-12.json"'}))

    submit()
    expect(form().dataset.exportState).toBe("busy")
    expect(el("data-export-busy").hidden).toBe(false)
    expect((el("data-export-submit") as HTMLButtonElement).disabled).toBe(true)
    expect(el("data-export-status").textContent).toBe("Preparing your file…")

    await flush()

    expect(saved).toEqual([{download: "fretmonk-data-2026-12-12.json"}])
    expect(form().dataset.exportState).toBe("idle")
    expect(el("data-export-busy").hidden).toBe(true)
    expect(el("data-export-status").textContent).toBe("Your file is ready.")

    const [url, init] = fetchMock.mock.calls[0]
    expect(url).toBe("/account/export")
    expect(init.method).toBe("POST")
    expect(init.headers["x-csrf-token"]).toBe("tok")
  })

  it("falls back to a dated file name without the header", async () => {
    fetchMock.mockResolvedValue(response(200))
    submit()
    await flush()
    expect(saved[0].download).toMatch(/^fretmonk-data-\d{4}-\d{2}-\d{2}\.json$/)
  })

  it("ignores a second submit while busy", async () => {
    fetchMock.mockResolvedValue(response(200))
    submit()
    submit()
    await flush()
    expect(fetchMock).toHaveBeenCalledTimes(1)
    expect(saved).toHaveLength(1)
  })

  it("prevents the native form post", () => {
    fetchMock.mockResolvedValue(response(200))
    const event = new Event("submit", {cancelable: true})
    form().dispatchEvent(event)
    expect(event.defaultPrevented).toBe(true)
  })

  it("navigates to the sign-in address on a 401 and saves nothing", async () => {
    const assign = vi.fn()
    vi.stubGlobal("location", {assign})
    fetchMock.mockResolvedValue(response(401))
    submit()
    await flush()
    expect(assign).toHaveBeenCalledWith("/sign-in?return_to=%2Faccount%2Fexport")
    expect(saved).toHaveLength(0)
  })

  describe("failure and recovery", () => {
    it("shows the alert and keeps focus on the action after a non-200", async () => {
      fetchMock.mockResolvedValue(response(500))
      submit()
      await flush()

      expect(form().dataset.exportState).toBe("failed")
      expect(el("data-export-error").hidden).toBe(false)
      expect(el("data-export-busy").hidden).toBe(true)
      expect((el("data-export-submit") as HTMLButtonElement).disabled).toBe(false)
      expect(document.activeElement).toBe(el("data-export-submit"))
      expect(saved).toHaveLength(0)
    })

    it("treats a network error like a failure", async () => {
      fetchMock.mockRejectedValue(new TypeError("network"))
      submit()
      await flush()

      expect(form().dataset.exportState).toBe("failed")
      expect(el("data-export-error").hidden).toBe(false)
      expect(document.activeElement).toBe(el("data-export-submit"))
    })

    it("retry succeeds, saves the file and clears the message", async () => {
      fetchMock.mockResolvedValueOnce(response(500)).mockResolvedValueOnce(response(200))
      submit()
      await flush()
      expect(el("data-export-error").hidden).toBe(false)

      el("data-export-retry").click()
      expect(form().dataset.exportState).toBe("busy")
      expect(el("data-export-error").hidden).toBe(true)
      await flush()

      expect(fetchMock).toHaveBeenCalledTimes(2)
      expect(saved).toHaveLength(1)
      expect(form().dataset.exportState).toBe("idle")
      expect(el("data-export-error").hidden).toBe(true)
    })

    it("offline disables the action and shows the notice; online restores the state", () => {
      window.dispatchEvent(new Event("offline"))
      expect(form().dataset.exportState).toBe("offline")
      expect(el("data-export-offline").hidden).toBe(false)
      expect((el("data-export-submit") as HTMLButtonElement).disabled).toBe(true)

      submit()
      expect(fetchMock).not.toHaveBeenCalled()

      window.dispatchEvent(new Event("online"))
      expect(form().dataset.exportState).toBe("idle")
      expect(el("data-export-offline").hidden).toBe(true)
      expect((el("data-export-submit") as HTMLButtonElement).disabled).toBe(false)
    })

    it("restores the failed state, with its message, when the connection returns", async () => {
      fetchMock.mockResolvedValue(response(500))
      submit()
      await flush()

      window.dispatchEvent(new Event("offline"))
      expect(el("data-export-error").hidden).toBe(true)
      expect(el("data-export-offline").hidden).toBe(false)

      window.dispatchEvent(new Event("online"))
      expect(form().dataset.exportState).toBe("failed")
      expect(el("data-export-error").hidden).toBe(false)
    })
  })
})
