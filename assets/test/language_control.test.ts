import {afterEach, beforeEach, describe, expect, it, vi} from "vitest"
import {LanguageControl, type LanguageControlHook} from "../js/i18n/language_control"
import {initConnection, isOffline} from "../js/states/connection"

type Push = {event: string; payload: {language: string; seq: number}; reply: (r: object) => void}

describe("LanguageControl hook", () => {
  let pushes: Push[]
  let hook: LanguageControlHook
  let changes: Array<{language: string; previous: string}>
  let disconnect: ReturnType<typeof vi.fn>
  let connect: ReturnType<typeof vi.fn>

  const option = (code: string) => document.getElementById(`language-option-${code}`) as HTMLButtonElement
  const status = () => document.getElementById("language-save-status") as HTMLElement
  const announcement = () => document.getElementById("language-announcement") as HTMLElement
  const onChange = (event: Event) => changes.push((event as CustomEvent).detail)

  beforeEach(() => {
    vi.useFakeTimers()
    document.documentElement.lang = "pt-BR"
    document.body.innerHTML = `
      <div id="language-control" data-seq-start="0">
        <p id="language-control-label">Idioma</p>
        <div>
          <button id="language-option-pt-BR" data-language-value="pt-BR" aria-pressed="true"></button>
          <button id="language-option-en-US" data-language-value="en-US" aria-pressed="false"></button>
        </div>
        <div id="language-save-status"></div>
        <p id="language-announcement" aria-live="polite"></p>
      </div>`
    pushes = []
    changes = []
    disconnect = vi.fn((callback?: () => void) => callback?.())
    connect = vi.fn()
    ;(window as unknown as {liveSocket: unknown}).liveSocket = {disconnect, connect}
    window.addEventListener("fm:language-changed", onChange)
    hook = Object.assign(Object.create(LanguageControl), {
      el: document.getElementById("language-control"),
      pushEvent: (event: string, payload: Push["payload"], reply: Push["reply"]) =>
        pushes.push({event, payload, reply}),
    })
    hook.mounted()
  })

  afterEach(() => {
    hook.destroyed()
    window.removeEventListener("fm:language-changed", onChange)
    vi.useRealTimers()
    document.body.innerHTML = ""
    document.documentElement.lang = "pt-BR"
  })

  it("changes the interface at once and pushes language:set with a seq", () => {
    option("en-US").click()

    expect(document.documentElement.lang).toBe("en-US")
    expect(option("en-US").getAttribute("aria-pressed")).toBe("true")
    expect(option("pt-BR").getAttribute("aria-pressed")).toBe("false")
    expect(changes).toEqual([{language: "en-US", previous: "pt-BR"}])
    expect(document.getElementById("language-control-label")!.textContent).toBe("Language")
    expect(announcement().textContent).toBe("Language changed")
    expect(pushes).toHaveLength(1)
    expect(pushes[0].event).toBe("language:set")
    expect(pushes[0].payload).toEqual({language: "en-US", seq: 1})
  })

  it("sends nothing for the selected option", () => {
    option("pt-BR").click()

    expect(pushes).toHaveLength(0)
    expect(changes).toHaveLength(0)
  })

  it("shows the saving indicator only after 300 ms", () => {
    option("en-US").click()
    vi.advanceTimersByTime(299)
    expect(status().querySelector("[data-state=saving]")).toBeNull()
    vi.advanceTimersByTime(1)
    expect(status().querySelector("[data-state=saving]")).not.toBeNull()
  })

  it("on ok:true rejoins the LiveView without showing the offline banner", () => {
    document.body.insertAdjacentHTML("beforeend", '<div id="offline-banner" hidden></div>')
    const errors: Array<() => void> = []
    initConnection({onOpen: () => undefined, onError: cb => errors.push(cb)} as never)

    option("en-US").click()
    pushes[0].reply({ok: true, language: "en-US", seq: 1})

    expect(disconnect).toHaveBeenCalledTimes(1)
    expect(connect).toHaveBeenCalledTimes(1)
    expect(document.documentElement.lang).toBe("en-US")
    expect(status().querySelector("[data-state=saved]")).not.toBeNull()

    // A transport error inside the rejoin window must not read as going offline.
    vi.spyOn(navigator, "onLine", "get").mockReturnValue(false)
    errors.forEach(cb => cb())
    expect(isOffline()).toBe(false)
    vi.restoreAllMocks()
  })

  it("rolls back on ok:false and announces the failure in the restored language", () => {
    option("en-US").click()
    pushes[0].reply({ok: false, seq: 1})

    expect(document.documentElement.lang).toBe("pt-BR")
    expect(option("pt-BR").getAttribute("aria-pressed")).toBe("true")
    expect(option("en-US").getAttribute("aria-pressed")).toBe("false")
    expect(changes.map(c => c.language)).toEqual(["en-US", "pt-BR"])
    expect(announcement().textContent).toBe("Não foi possível salvar o idioma. Tente de novo.")
    expect(disconnect).not.toHaveBeenCalled()
  })

  it("rolls back when no reply arrives within 5 s", () => {
    option("en-US").click()
    vi.advanceTimersByTime(4999)
    expect(document.documentElement.lang).toBe("en-US")
    vi.advanceTimersByTime(1)

    expect(document.documentElement.lang).toBe("pt-BR")
    expect(disconnect).not.toHaveBeenCalled()
  })

  it("rolls back when the push throws (LiveView disconnected)", () => {
    hook.pushEvent = () => {
      throw new Error("disconnected")
    }
    option("en-US").click()

    expect(document.documentElement.lang).toBe("pt-BR")
    expect(option("pt-BR").getAttribute("aria-pressed")).toBe("true")
  })

  it("ignores the reply of a superseded request", () => {
    option("en-US").click()
    option("pt-BR").click()
    expect(pushes.map(p => p.payload.seq)).toEqual([1, 2])

    pushes[0].reply({ok: false, seq: 1})
    expect(document.documentElement.lang).toBe("pt-BR")
    expect(announcement().textContent).toBe("Idioma alterado")

    pushes[1].reply({ok: true, language: "pt-BR", seq: 2})
    expect(disconnect).toHaveBeenCalledTimes(1)
  })

  it("stops listening after destroy", () => {
    hook.destroyed()
    option("en-US").click()
    expect(pushes).toHaveLength(0)
  })
})
