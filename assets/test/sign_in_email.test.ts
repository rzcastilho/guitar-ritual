import {beforeEach, describe, expect, it, vi} from "vitest"
import {initEmailForm, initSendAgain, initSignIn} from "../js/sign_in"

function setup() {
  document.body.innerHTML = `
    <form id="email-sign-in-form" action="/sign-in/email" method="post">
      <input id="email-sign-in-address" name="email" type="email" value="ana@example.com">
      <div id="notice-email-offline" hidden></div>
      <button id="email-sign-in-submit" type="submit">Send</button>
    </form>`
  const form = document.getElementById("email-sign-in-form") as HTMLFormElement
  const notice = document.getElementById("notice-email-offline") as HTMLElement
  const field = document.getElementById("email-sign-in-address") as HTMLInputElement
  return {form, notice, field}
}

function submit(form: HTMLFormElement): boolean {
  const event = new Event("submit", {cancelable: true, bubbles: true})
  form.dispatchEvent(event)
  return event.defaultPrevented
}

describe("initEmailForm", () => {
  beforeEach(() => {
    document.body.innerHTML = ""
  })

  it("cancels the post offline, shows the notice and keeps the typed address", () => {
    const {form, notice, field} = setup()
    initEmailForm(() => false)

    expect(submit(form)).toBe(true)
    expect(notice.hidden).toBe(false)
    expect(field.value).toBe("ana@example.com")
  })

  it("lets the form post online and hides a notice shown earlier", () => {
    const {form, notice} = setup()
    let online = false
    initEmailForm(() => online)

    submit(form)
    expect(notice.hidden).toBe(false)

    online = true
    expect(submit(form)).toBe(false)
    expect(notice.hidden).toBe(true)
  })

  it("does nothing on a page without the email form", () => {
    document.body.innerHTML = "<p>no form</p>"
    expect(() => initEmailForm(() => false)).not.toThrow()
  })
})

describe("the Google account page of an emailed link", () => {
  beforeEach(() => {
    document.body.innerHTML = `
      <div id="email-link-google-account"></div>
      <button id="google-sign-in" type="button" data-return-to="/plan/week" data-label-initial="Continue with Google" data-label-retry="Try again">
        <span id="google-sign-in-label">Continue with Google</span>
      </button>`
  })

  it("binds the popup flow on #google-sign-in with the saved destination", () => {
    const open = vi.fn(() => null)
    initSignIn({open, createChannel: () => null, fetchStatus: async () => false, navigate: () => {}})

    ;(document.getElementById("google-sign-in") as HTMLButtonElement).click()

    expect(open).toHaveBeenCalledTimes(1)
    expect(open.mock.calls[0]?.[0]).toBe("/auth/google?return_to=%2Fplan%2Fweek")
  })
})

describe("initSendAgain", () => {
  function sentScreen(seconds: number | null) {
    document.body.innerHTML = `
      <form id="email-send-again" ${seconds === null ? "" : `data-wait-seconds="${seconds}"`}
        data-wait-label="Send again in %{count} s" data-ready-label="Send again"
        data-ready-text="You can send the link again.">
        <button id="email-send-again-submit" type="submit" ${seconds === null ? "" : "disabled aria-disabled=\"true\""}>${
          seconds === null ? "Send again" : `Send again in ${seconds} s`
        }</button>
        <span id="email-send-again-status" role="status"></span>
      </form>
      <a id="email-use-another" href="/sign-in?email=focus">Use another address</a>`
    const ticks: Array<() => void> = []
    const stop = vi.fn()
    const deps = {
      every: (tick: () => void) => {
        ticks.push(tick)
        return stop
      },
    }
    const button = document.getElementById("email-send-again-submit") as HTMLButtonElement
    const status = document.getElementById("email-send-again-status") as HTMLElement
    return {deps, ticks, stop, button, status}
  }

  beforeEach(() => {
    window.matchMedia = ((query: string) => ({matches: false, media: query})) as unknown as typeof window.matchMedia
  })

  it("counts the seconds down in the label and enables the button at 0 without moving focus", () => {
    const {deps, ticks, stop, button, status} = sentScreen(3)
    ;(document.getElementById("email-use-another") as HTMLElement).focus()
    initSendAgain(deps)

    ticks[0]()
    expect(button.textContent).toBe("Send again in 2 s")
    expect(button.disabled).toBe(true)

    ticks[0]()
    expect(button.textContent).toBe("Send again in 1 s")

    ticks[0]()
    expect(button.disabled).toBe(false)
    expect(button.hasAttribute("aria-disabled")).toBe(false)
    expect(button.textContent).toBe("Send again")
    expect(status.textContent).toBe("You can send the link again.")
    expect(stop).toHaveBeenCalledTimes(1)
    expect(document.activeElement?.id).toBe("email-use-another")
  })

  it("keeps the first label under reduced motion and still enables the button at 0", () => {
    window.matchMedia = ((query: string) => ({matches: true, media: query})) as unknown as typeof window.matchMedia
    const {deps, ticks, button} = sentScreen(2)
    initSendAgain(deps)

    ticks[0]()
    expect(button.textContent).toBe("Send again in 2 s")
    ticks[0]()
    expect(button.disabled).toBe(false)
  })

  it("does nothing when no wait applies or the screen has no such form", () => {
    const {deps, ticks} = sentScreen(null)
    initSendAgain(deps)
    expect(ticks).toHaveLength(0)

    document.body.innerHTML = "<p>nothing</p>"
    expect(() => initSendAgain(deps)).not.toThrow()
  })
})
