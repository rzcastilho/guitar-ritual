import {afterEach, beforeEach, describe, expect, it, vi} from "vitest"
import {
  CHANNEL_NAME,
  POPUP_NAME,
  initOutcomePage,
  initSignInScreen,
  isSafeInternalPath,
  parseOutcomeMessage,
  type SignInDeps,
} from "../js/sign_in"

type Listener = (event: MessageEvent) => void

function fakeChannel() {
  const listeners: Listener[] = []
  const sent: unknown[] = []
  return {
    sent,
    receive: (data: unknown) => listeners.forEach(listener => listener({data} as MessageEvent)),
    channel: {
      postMessage: (message: unknown) => sent.push(message),
      addEventListener: (_type: "message", listener: Listener) => listeners.push(listener),
    },
  }
}

function fakePopup(closed = false) {
  return {closed, focus: vi.fn()} as unknown as Window & {closed: boolean; focus: ReturnType<typeof vi.fn>}
}

function setup(options: {returnTo?: string; outcome?: string; popup?: ReturnType<typeof fakePopup> | null; signedIn?: boolean} = {}) {
  document.body.innerHTML = `
    <section id="sign-in-card">
      <div id="sign-in-notice" role="status">
        <div id="notice-restricted" class="notice"></div>
        <div id="notice-canceled" class="notice" hidden></div>
        <div id="notice-blocked" class="notice" hidden></div>
      </div>
      <div id="sign-in-alert" role="alert">
        <div id="notice-failed" class="notice" hidden></div>
      </div>
    </section>
    <button id="google-sign-in" type="button" data-label-initial="Sign in" data-label-retry="Try again"
      data-return-to="${options.returnTo ?? ""}" data-outcome="${options.outcome ?? ""}"><span id="google-sign-in-label">Sign in</span></button>`

  const bus = fakeChannel()
  const popup = options.popup === undefined ? fakePopup() : options.popup
  const signedIn = {value: options.signedIn ?? false}
  const deps: SignInDeps = {
    navigate: vi.fn(),
    open: vi.fn(() => popup),
    fetchStatus: vi.fn(async () => signedIn.value),
    createChannel: () => bus.channel,
  }
  const screen = initSignInScreen(deps)
  const button = document.getElementById("google-sign-in") as HTMLButtonElement
  const label = () => document.getElementById("google-sign-in-label")!.textContent
  const post = (data: unknown, origin = window.location.origin) =>
    window.dispatchEvent(new MessageEvent("message", {data, origin}))
  return {deps, bus, popup, screen, button, label, post, signedIn}
}

const success = (destination = "/plan") => ({type: "sign-in-outcome", outcome: "success", destination})

describe("the account-deleted marker", () => {
  afterEach(() => window.history.replaceState(null, "", "/"))

  it("leaves the address, and the other parameters stay", () => {
    window.history.replaceState(null, "", "/sign-in?deleted=abc")
    setup()
    expect(window.location.pathname + window.location.search).toBe("/sign-in")

    window.history.replaceState(null, "", "/sign-in?return_to=%2Fplan&deleted=abc")
    setup()
    expect(window.location.pathname + window.location.search).toBe("/sign-in?return_to=%2Fplan")
  })
})

describe("isSafeInternalPath", () => {
  it.each([
    ["/plan", true],
    ["/practice?tab=1", true],
    ["/exercises/3", true],
    ["/", false],
    ["", false],
    ["plan", false],
    ["//evil.example", false],
    ["/\\evil.example", false],
    ["https://evil.example", false],
    ["javascript:alert(1)", false],
    ["/sign-in", false],
    ["/sign-in?x=1", false],
    ["/sign-in/", false],
    ["/sign-out", false],
    ["/auth", false],
    ["/auth/google", false],
    ["/auth/google/callback?code=1", false],
    ["/plan\nx", false],
    [42, false],
    [null, false],
  ])("%j → %s", (path, safe) => {
    expect(isSafeInternalPath(path)).toBe(safe)
  })
})

describe("parseOutcomeMessage", () => {
  it("accepts the three outcomes and re-validates the destination", () => {
    expect(parseOutcomeMessage(success("/practice"))).toEqual(success("/practice"))
    expect(parseOutcomeMessage(success("//evil.example"))).toEqual(success("/plan"))
    expect(parseOutcomeMessage({type: "sign-in-outcome", outcome: "canceled"})).toEqual({
      type: "sign-in-outcome",
      outcome: "canceled",
    })
    expect(parseOutcomeMessage({type: "sign-in-outcome", outcome: "failed"})).not.toBeNull()
  })

  it.each([
    null,
    "text",
    {},
    {type: "other", outcome: "success", destination: "/plan"},
    {type: "sign-in-outcome", outcome: "success"},
    {type: "sign-in-outcome", outcome: "blocked"},
    {type: "sign-in-outcome", outcome: "success", destination: 7},
  ])("ignores %j", data => {
    expect(parseOutcomeMessage(data)).toBeNull()
  })
})

describe("sign-in screen", () => {
  beforeEach(() => {
    vi.useFakeTimers()
  })
  afterEach(() => {
    vi.useRealTimers()
    vi.restoreAllMocks()
  })

  it("opens the popup on press and waits", () => {
    const {deps, button, screen} = setup()
    expect(screen.state()).toBe("idle")
    button.click()
    expect(deps.open).toHaveBeenCalledWith("/auth/google", "fretmonk-google", expect.stringContaining("popup"))
    expect(screen.state()).toBe("waiting")
    expect(button.getAttribute("aria-busy")).toBe("true")
  })

  it("passes the return_to along, encoded", () => {
    const {deps, button} = setup({returnTo: "/practice?a=1&b=2"})
    button.click()
    expect(deps.open).toHaveBeenCalledWith(
      "/auth/google?return_to=%2Fpractice%3Fa%3D1%26b%3D2",
      expect.any(String),
      expect.any(String),
    )
  })

  it("a second press focuses the open popup without a new attempt", () => {
    const {deps, button, popup} = setup()
    button.click()
    button.click()
    expect(deps.open).toHaveBeenCalledTimes(1)
    expect(popup!.focus).toHaveBeenCalledTimes(1)
  })

  it("navigates to the destination on a success message", () => {
    const {deps, button, post} = setup()
    button.click()
    post(success("/practice"))
    expect(deps.navigate).toHaveBeenCalledWith("/practice")
  })

  it("falls back to /plan when the destination is not a safe path", () => {
    const {deps, button, post} = setup()
    button.click()
    post(success("//evil.example"))
    expect(deps.navigate).toHaveBeenCalledWith("/plan")
  })

  it("ignores messages from another origin and of the wrong shape", () => {
    const {deps, button, post} = setup()
    button.click()
    post(success(), "https://evil.example")
    post({type: "sign-in-outcome", outcome: "success"})
    post("success")
    expect(deps.navigate).not.toHaveBeenCalled()
  })

  it("navigates on a success from the BroadcastChannel", () => {
    const {deps, button, bus} = setup()
    button.click()
    bus.receive(success("/exercises"))
    expect(deps.navigate).toHaveBeenCalledWith("/exercises")
  })

  it("an idle tab follows a sign-in made in another tab to its own return_to", () => {
    const {deps, bus} = setup({returnTo: "/practice"})
    bus.receive(success("/plan"))
    expect(deps.navigate).toHaveBeenCalledWith("/practice")
  })

  it("an idle tab ignores a canceled or failed outcome of another tab", () => {
    const {bus, screen} = setup()
    bus.receive({type: "sign-in-outcome", outcome: "canceled"})
    expect(screen.state()).toBe("idle")
  })

  it("a signed-in browser takes an idle tab to /plan on focus", async () => {
    const {deps, signedIn} = setup()
    signedIn.value = true
    window.dispatchEvent(new Event("focus"))
    await vi.waitFor(() => expect(deps.navigate).toHaveBeenCalledWith("/plan"))
  })
})

describe("sign-in problems", () => {
  beforeEach(() => {
    vi.useFakeTimers()
  })
  afterEach(() => {
    vi.useRealTimers()
    vi.restoreAllMocks()
  })

  const visible = () =>
    ["restricted", "canceled", "failed", "blocked"].filter(name => !document.getElementById(`notice-${name}`)!.hidden)
  const visibleInCard = () =>
    Array.from(document.querySelectorAll<HTMLElement>("#sign-in-card .notice")).filter(el => !el.hidden)

  it("a blocked popup shows the blocked notice and keeps the label", () => {
    const {button, label, screen, deps} = setup({popup: null})
    button.click()
    expect(screen.state()).toBe("blocked")
    expect(visible()).toEqual(["blocked"])
    expect(label()).toBe("Sign in")
    expect(deps.navigate).not.toHaveBeenCalled()
  })

  it("a popup that is already closed counts as blocked", () => {
    const {button, screen} = setup({popup: fakePopup(true)})
    button.click()
    expect(screen.state()).toBe("blocked")
  })

  it("pressing again after a blocked popup retries and clears the notice", () => {
    const {button, deps, screen} = setup({popup: null})
    button.click()
    ;(deps.open as ReturnType<typeof vi.fn>).mockReturnValue(fakePopup())
    button.click()
    expect(screen.state()).toBe("waiting")
    expect(visible()).toEqual([])
  })

  it("a popup closed while the window has focus, with no session, is canceled", async () => {
    const {button, popup, deps, label, screen} = setup()
    button.click()
    ;(popup as {closed: boolean}).closed = true
    vi.spyOn(document, "hasFocus").mockReturnValue(true)

    await vi.advanceTimersByTimeAsync(1100)

    expect(deps.fetchStatus).toHaveBeenCalled()
    expect(screen.state()).toBe("canceled")
    expect(visible()).toEqual(["canceled"])
    expect(label()).toBe("Try again")
  })

  it("a popup closed after a late success navigates instead of showing canceled", async () => {
    const {button, popup, deps, signedIn, screen} = setup()
    button.click()
    ;(popup as {closed: boolean}).closed = true
    signedIn.value = true
    vi.spyOn(document, "hasFocus").mockReturnValue(true)

    await vi.advanceTimersByTimeAsync(1100)

    expect(deps.navigate).toHaveBeenCalledWith("/plan")
    expect(screen.state()).toBe("waiting")
  })

  it("a failed message shows the failed notice and the retry label", () => {
    const {button, bus, label, screen} = setup()
    button.click()
    bus.receive({type: "sign-in-outcome", outcome: "failed"})
    expect(screen.state()).toBe("failed")
    expect(visible()).toEqual(["failed"])
    expect(label()).toBe("Try again")
  })

  it("retrying after a failure restores the notices and succeeds", () => {
    const {button, bus, deps, screen} = setup()
    button.click()
    bus.receive({type: "sign-in-outcome", outcome: "failed"})
    button.click()
    expect(screen.state()).toBe("waiting")
    expect(visible()).toEqual([])
    bus.receive({type: "sign-in-outcome", outcome: "success", destination: "/plan"})
    expect(deps.navigate).toHaveBeenCalledWith("/plan")
  })

  it("keeps the failed notice in the alert region only", () => {
    const {button, bus} = setup()
    button.click()
    bus.receive({type: "sign-in-outcome", outcome: "failed"})
    expect(document.querySelector("#sign-in-alert .notice:not([hidden])")?.id).toBe("notice-failed")
    expect(document.querySelectorAll("#sign-in-notice .notice:not([hidden])")).toHaveLength(0)
  })

  it("hides restricted on the first click and never restores it", () => {
    const {button, bus} = setup()
    button.click()
    expect(document.getElementById("notice-restricted")!.hidden).toBe(true)
    bus.receive({type: "sign-in-outcome", outcome: "canceled"})
    button.click()
    bus.receive({type: "sign-in-outcome", outcome: "failed"})
    expect(document.getElementById("notice-restricted")!.hidden).toBe(true)
  })

  it("every outcome transition leaves at most one visible notice in the card", () => {
    const {button, bus, deps} = setup()
    expect(visibleInCard()).toHaveLength(1)
    button.click()
    expect(visibleInCard()).toHaveLength(0)
    bus.receive({type: "sign-in-outcome", outcome: "canceled"})
    expect(visibleInCard()).toHaveLength(1)
    button.click()
    bus.receive({type: "sign-in-outcome", outcome: "failed"})
    expect(visibleInCard()).toHaveLength(1)
    ;(deps.open as ReturnType<typeof vi.fn>).mockReturnValue(null)
    button.click()
    expect(visibleInCard()).toHaveLength(1)
    expect(visibleInCard()[0].id).toBe("notice-blocked")
  })

  it("blocked after a failure keeps the retry label only for canceled/failed", () => {
    const {button, label, bus, deps} = setup()
    button.click()
    expect(label()).toBe("Sign in")
    bus.receive({type: "sign-in-outcome", outcome: "failed"})
    expect(label()).toBe("Try again")
    ;(deps.open as ReturnType<typeof vi.fn>).mockReturnValue(null)
    button.click()
    expect(label()).toBe("Sign in")
  })

  it("only one notice is visible at a time", () => {
    const {button, bus} = setup({popup: null})
    button.click()
    expect(visible()).toEqual(["blocked"])
    ;(document.getElementById("google-sign-in") as HTMLButtonElement).click()
    bus.receive({type: "sign-in-outcome", outcome: "canceled"})
    expect(visible().length).toBeLessThanOrEqual(1)
  })

  it("the notice from ?outcome= is shown on load with the retry label", () => {
    const {screen, label} = setup({outcome: "failed"})
    expect(screen.state()).toBe("failed")
    expect(visible()).toEqual(["failed"])
    expect(label()).toBe("Try again")
  })

  it("an unknown ?outcome= is ignored", () => {
    const {screen} = setup({outcome: "bogus"})
    expect(screen.state()).toBe("idle")
  })

  it("never moves focus", () => {
    const {button, bus} = setup({popup: null})
    button.focus()
    button.click()
    bus.receive({type: "sign-in-outcome", outcome: "failed"})
    expect(document.activeElement).toBe(button)
  })
})

describe("initOutcomePage", () => {
  beforeEach(() => {
    vi.useFakeTimers()
    vi.spyOn(window, "close").mockImplementation(() => {})
  })
  afterEach(() => {
    vi.useRealTimers()
    vi.restoreAllMocks()
  })

  function page(attributes: string) {
    document.body.innerHTML = `<div id="sign-in-outcome" ${attributes}></div>`
    const bus = fakeChannel()
    const navigate = vi.fn()
    initOutcomePage({navigate, open: vi.fn(), fetchStatus: vi.fn(), createChannel: () => bus.channel})
    return {bus, navigate}
  }

  it("reports success on the channel, closes, then falls back to navigating", () => {
    const {bus, navigate} = page('data-outcome="success" data-destination="/practice"')
    expect(bus.sent).toEqual([success("/practice")])
    expect(window.close).toHaveBeenCalled()
    vi.advanceTimersByTime(600)
    expect(navigate).toHaveBeenCalledWith("/practice")
  })

  it("reports a failure and falls back to the sign-in screen with the outcome", () => {
    const {bus, navigate} = page('data-outcome="failed"')
    expect(bus.sent).toEqual([{type: "sign-in-outcome", outcome: "failed"}])
    vi.advanceTimersByTime(600)
    expect(navigate).toHaveBeenCalledWith("/sign-in?outcome=failed")
  })

  it("never navigates to an unsafe destination", () => {
    const {navigate} = page('data-outcome="success" data-destination="//evil.example"')
    vi.advanceTimersByTime(600)
    expect(navigate).toHaveBeenCalledWith("/plan")
  })
})

describe("renamed transient identifiers (feature 020)", () => {
  it("uses the Fretmonk channel and popup names", () => {
    expect(CHANNEL_NAME).toBe("fretmonk-auth")
    expect(POPUP_NAME).toBe("fretmonk-google")
  })
})
