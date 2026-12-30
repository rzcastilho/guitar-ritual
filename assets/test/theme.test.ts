import {afterEach, beforeEach, describe, expect, it, vi} from "vitest"
import {applyPreference, initTheme, ThemeControl, type ThemeControlHook} from "../js/theme"

const root = document.documentElement

describe("theme", () => {
  let frames: FrameRequestCallback[]
  let listeners: Array<() => void>

  const flushFrame = () => {
    const pending = frames
    frames = []
    pending.forEach(cb => cb(0))
  }

  beforeEach(() => {
    root.removeAttribute("data-theme")
    root.removeAttribute("data-theme-preference")
    root.removeAttribute("data-theme-switching")
    frames = []
    listeners = []
    vi.stubGlobal("requestAnimationFrame", (cb: FrameRequestCallback) => frames.push(cb))
    vi.stubGlobal("matchMedia", () => ({
      matches: false,
      addEventListener: (_type: string, cb: () => void) => listeners.push(cb),
    }))
  })

  it("applyPreference sets data-theme and the preference inside a switching window", () => {
    applyPreference("light")
    expect(root.getAttribute("data-theme")).toBe("light")
    expect(root.getAttribute("data-theme-preference")).toBe("light")
    expect(root.hasAttribute("data-theme-switching")).toBe(true)

    flushFrame()
    expect(root.hasAttribute("data-theme-switching")).toBe(true)
    flushFrame()
    expect(root.hasAttribute("data-theme-switching")).toBe(false)
  })

  it("applyPreference removes data-theme for system", () => {
    applyPreference("dark")
    applyPreference("system")
    expect(root.hasAttribute("data-theme")).toBe(false)
    expect(root.getAttribute("data-theme-preference")).toBe("system")
  })

  describe("window color (theme-color tags)", () => {
    const tags = () => Array.from(document.head.querySelectorAll<HTMLMetaElement>('meta[name="theme-color"]'))

    beforeEach(() => {
      document.head.querySelectorAll('meta[name="theme-color"]').forEach(meta => meta.remove())
      document.head.insertAdjacentHTML(
        "beforeend",
        `<meta name="theme-color" media="(prefers-color-scheme: dark)" content="#111111"
           data-theme-color-dark="#111111" data-theme-color-light="#eeeeee">
         <meta name="theme-color" media="(prefers-color-scheme: light)" content="#eeeeee">`,
      )
    })

    afterEach(() => {
      document.head.querySelectorAll('meta[name="theme-color"]').forEach(meta => meta.remove())
    })

    it("dark and light leave one tag with the matching value", () => {
      applyPreference("light")
      expect(tags().map(tag => [tag.getAttribute("content"), tag.getAttribute("media")])).toEqual([["#eeeeee", null]])
      applyPreference("dark")
      expect(tags().map(tag => [tag.getAttribute("content"), tag.getAttribute("media")])).toEqual([["#111111", null]])
    })

    it("system writes two media-scoped tags and the first keeps both values", () => {
      applyPreference("dark")
      applyPreference("system")
      expect(tags().map(tag => [tag.getAttribute("content"), tag.getAttribute("media")])).toEqual([
        ["#111111", "(prefers-color-scheme: dark)"],
        ["#eeeeee", "(prefers-color-scheme: light)"],
      ])
      expect(tags()[0].dataset.themeColorDark).toBe("#111111")
      expect(tags()[0].dataset.themeColorLight).toBe("#eeeeee")
    })

    it("does nothing when the page has no theme-color tag", () => {
      document.head.querySelectorAll('meta[name="theme-color"]').forEach(meta => meta.remove())
      applyPreference("light")
      expect(tags()).toHaveLength(0)
    })

    it("has no hex literal in the source", async () => {
      const {readFileSync} = await import("node:fs")
      const source = readFileSync(`${process.cwd()}/js/theme.ts`, "utf8")
      expect(source).not.toMatch(/#[0-9a-fA-F]{3,8}\b/)
    })
  })

  it("initTheme wraps a prefers-color-scheme change in the same window", () => {
    initTheme()
    expect(listeners).toHaveLength(1)
    expect(root.hasAttribute("data-theme-switching")).toBe(false)

    // The styles are applied while transitions are off, so color transitions that a style read
    // started before the change event are cancelled at once.
    let switchingWhenFlushed: boolean | undefined
    const flush = vi.spyOn(HTMLElement.prototype, "offsetWidth", "get").mockImplementation(() => {
      switchingWhenFlushed = root.hasAttribute("data-theme-switching")
      return 0
    })
    listeners[0]()
    expect(flush).toHaveBeenCalled()
    expect(switchingWhenFlushed).toBe(true)
    flush.mockRestore()
    expect(root.hasAttribute("data-theme-switching")).toBe(true)
    flushFrame()
    flushFrame()
    expect(root.hasAttribute("data-theme-switching")).toBe(false)
  })

  describe("ThemeControl hook", () => {
    type Push = {event: string; payload: {theme: string; seq: number}; reply: (r: object) => void}
    let pushes: Push[]
    let hook: ThemeControlHook

    const item = (value: string) => document.getElementById(`theme-option-${value}`) as HTMLButtonElement
    const status = () => document.getElementById("theme-save-status") as HTMLElement
    const announcement = () => document.getElementById("theme-announcement") as HTMLElement

    beforeEach(() => {
      vi.useFakeTimers()
      document.documentElement.lang = "en"
      document.body.innerHTML = `
        <div id="theme-preference">
          <div id="theme-options">
            <button id="theme-option-system" data-theme-value="system" aria-pressed="true"></button>
            <button id="theme-option-dark" data-theme-value="dark" aria-pressed="false"></button>
            <button id="theme-option-light" data-theme-value="light" aria-pressed="false"></button>
          </div>
          <div id="theme-save-status"></div>
          <p id="theme-announcement" role="status"></p>
        </div>`
      root.setAttribute("data-theme-preference", "system")
      pushes = []
      hook = Object.assign(Object.create(ThemeControl), {
        el: document.getElementById("theme-preference"),
        pushEvent: (event: string, payload: Push["payload"], reply: Push["reply"]) =>
          pushes.push({event, payload, reply}),
      })
      hook.mounted()
    })

    afterEach(() => {
      hook.destroyed()
      vi.useRealTimers()
      document.body.innerHTML = ""
    })

    it("applies the choice, moves aria-pressed, announces and pushes theme:set", () => {
      item("dark").click()

      expect(root.getAttribute("data-theme")).toBe("dark")
      expect(item("dark").getAttribute("aria-pressed")).toBe("true")
      expect(item("system").getAttribute("aria-pressed")).toBe("false")
      expect(announcement().textContent).toBe("Theme: dark")
      expect(pushes).toHaveLength(1)
      expect(pushes[0].event).toBe("theme:set")
      expect(pushes[0].payload).toEqual({theme: "dark", seq: 1})

      item("light").click()
      expect(pushes[1].payload).toEqual({theme: "light", seq: 2})
    })

    it("does nothing when the pressed item is selected again", () => {
      item("system").click()
      expect(pushes).toHaveLength(0)
      expect(announcement().textContent).toBe("")

      item("dark").click()
      item("dark").click()
      expect(pushes).toHaveLength(1)
    })

    it("shows Saving only after 300 ms without a reply", () => {
      item("dark").click()
      vi.advanceTimersByTime(299)
      expect(status().textContent).toBe("")
      vi.advanceTimersByTime(1)
      expect(status().textContent).toBe("Saving…")
    })

    it("a fast reply skips Saving, shows Saved and clears it after 3 s", () => {
      item("dark").click()
      vi.advanceTimersByTime(100)
      pushes[0].reply({ok: true, theme: "dark", seq: 1})
      expect(status().textContent).toBe("Saved")

      vi.advanceTimersByTime(3000)
      expect(status().textContent).toBe("")
      vi.advanceTimersByTime(1000)
      expect(status().textContent).toBe("")
    })

    it("a reply after Saving replaces it with Saved", () => {
      item("light").click()
      vi.advanceTimersByTime(400)
      expect(status().textContent).toBe("Saving…")
      pushes[0].reply({ok: true, theme: "light", seq: 1})
      expect(status().textContent).toBe("Saved")
    })

    it("ignores the reply of a superseded request", () => {
      item("dark").click()
      item("light").click()
      pushes[0].reply({ok: true, theme: "dark", seq: 1})
      expect(status().textContent).toBe("")
      pushes[1].reply({ok: true, theme: "light", seq: 2})
      expect(status().textContent).toBe("Saved")
    })

    describe("failure handling (part 3)", () => {
      const retry = () => document.getElementById("theme-save-retry") as HTMLButtonElement | null
      const cookie = () => document.cookie

      beforeEach(() => {
        document.body.dataset.userId = "u-1"
      })

      afterEach(() => {
        root.removeAttribute("data-theme-unsaved")
        document.cookie = "_fm_theme_visit=; Path=/; Max-Age=0; Expires=Thu, 01 Jan 1970 00:00:00 GMT"
        delete document.body.dataset.userId
      })

      it("ok:false shows Not saved in an alert with the retry button", () => {
        item("dark").click()
        pushes[0].reply({ok: false, seq: 1})

        expect(status().textContent).toContain("Not saved. Your changes are still on screen.")
        expect(status().querySelector('[role="alert"]')).not.toBeNull()
        expect(retry()?.textContent).toBe("Try again")
        // Same markup as every other save indicator (contracts/ui-states.md § 3).
        expect(status().querySelector('[data-state="not-saved"] .save-icon')).not.toBeNull()
        expect(retry()?.classList.contains("outline-button-danger")).toBe(true)
        expect(root.getAttribute("data-theme")).toBe("dark")
        vi.advanceTimersByTime(10000)
        expect(retry()).not.toBeNull()
      })

      it("a rejected pushEvent (not connected) shows Not saved", async () => {
        hook.destroyed()
        hook.pushEvent = () => Promise.reject(new Error("not connected"))
        hook.mounted()
        item("dark").click()
        await vi.advanceTimersByTimeAsync(0)
        expect(retry()).not.toBeNull()
      })

      it("a synchronous throw shows Not saved", () => {
        hook.destroyed()
        hook.pushEvent = () => {
          throw new Error("not connected")
        }
        hook.mounted()
        item("dark").click()
        expect(retry()).not.toBeNull()
      })

      it("no reply within 5 s shows Not saved", () => {
        item("dark").click()
        vi.advanceTimersByTime(4999)
        expect(retry()).toBeNull()
        vi.advanceTimersByTime(1)
        expect(retry()).not.toBeNull()
      })

      it("only the latest seq drives the indicator", () => {
        item("dark").click()
        item("light").click()
        pushes[0].reply({ok: false, seq: 1})
        expect(retry()).toBeNull()
        pushes[1].reply({ok: true, theme: "light", seq: 2})
        expect(status().textContent).toBe("Saved")
        pushes[0].reply({ok: false, seq: 1})
        expect(status().textContent).toBe("Saved")
      })

      it("Try again sends the currently selected value and success clears Not saved", () => {
        item("dark").click()
        pushes[0].reply({ok: false, seq: 1})
        retry()!.click()

        expect(pushes).toHaveLength(2)
        expect(pushes[1].payload).toEqual({theme: "dark", seq: 2})
        pushes[1].reply({ok: true, theme: "dark", seq: 2})
        expect(status().textContent).toBe("Saved")
        expect(retry()).toBeNull()
        expect(root.hasAttribute("data-theme-unsaved")).toBe(false)
      })

      it("writes the visit cookie on a same-origin link click only while unsaved", () => {
        document.body.insertAdjacentHTML("beforeend", '<a id="in" href="/plan">x</a><a id="out" href="https://example.test/">y</a>')
        const link = (id: string) => document.getElementById(id) as HTMLAnchorElement
        link("in").addEventListener("click", e => e.preventDefault())
        link("out").addEventListener("click", e => e.preventDefault())

        item("dark").click()
        link("in").click()
        expect(cookie()).not.toContain("_fm_theme_visit")

        pushes[0].reply({ok: false, seq: 1})
        link("out").click()
        expect(cookie()).not.toContain("_fm_theme_visit")
        link("in").click()
        expect(cookie()).toContain("_fm_theme_visit=u-1.dark")

        retry()!.click()
        pushes[1].reply({ok: true, theme: "dark", seq: 2})
        expect(cookie()).not.toContain("_fm_theme_visit")
      })

      it("clears the visit cookie after phx:page-loading-stop", () => {
        document.body.insertAdjacentHTML("beforeend", '<a id="in" href="/plan">x</a>')
        const link = document.getElementById("in") as HTMLAnchorElement
        link.addEventListener("click", e => e.preventDefault())
        item("light").click()
        pushes[0].reply({ok: false, seq: 1})
        link.click()
        expect(cookie()).toContain("_fm_theme_visit=u-1.light")

        window.dispatchEvent(new CustomEvent("phx:page-loading-stop"))
        expect(cookie()).not.toContain("_fm_theme_visit")
      })

      it("data-theme-unsaved on load starts in Not saved", () => {
        hook.destroyed()
        root.setAttribute("data-theme-unsaved", "")
        root.setAttribute("data-theme-preference", "light")
        hook.mounted()
        expect(retry()).not.toBeNull()
        retry()!.click()
        expect(pushes.at(-1)!.payload.theme).toBe("light")
      })
    })
  })
})
