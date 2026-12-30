import {afterEach, beforeEach, describe, expect, it, vi} from "vitest"
import {bindSignOutGuard, SIGNED_OUT_SHELL_URL, type SignOutDeps} from "../js/sign_out_guard"

const flush = () => new Promise(resolve => setTimeout(resolve, 0))

function mountForm() {
  document.documentElement.lang = "en-US"
  document.body.innerHTML = `
    <div id="account-menu-panel">
      <form id="sign-out-form" action="/sign-out" method="post">
        <button id="sign-out" type="submit">Sign out</button>
        <div id="sign-out-warning" hidden>
          <p id="sign-out-warning-text" tabindex="-1"></p>
          <button id="sign-out-confirm" type="button">Sign out anyway</button>
          <button id="sign-out-cancel" type="button">Stay signed in</button>
        </div>
      </form>
    </div>`
  return document.getElementById("sign-out-form") as HTMLFormElement
}

const $ = (id: string) => document.getElementById(id) as HTMLElement

function deps(over: Partial<SignOutDeps> = {}): SignOutDeps {
  return {
    countPending: vi.fn(async () => 0),
    discard: vi.fn(async () => {}),
    markOwed: vi.fn(async () => {}),
    clearOwner: vi.fn(),
    ownerId: () => "u1",
    isOffline: () => false,
    submit: vi.fn(),
    navigate: vi.fn(),
    ...over,
  }
}

describe("sign-out guard", () => {
  let unbind: () => void
  beforeEach(() => {
    unbind = () => {}
  })
  afterEach(() => unbind())

  it("with nothing pending clears the account's data and submits at once", async () => {
    const form = mountForm()
    const d = deps()
    unbind = bindSignOutGuard(form, d)

    form.dispatchEvent(new Event("submit", {cancelable: true}))
    await flush()

    expect($("sign-out-warning").hidden).toBe(true)
    expect(d.discard).toHaveBeenCalledWith("u1")
    expect(d.clearOwner).toHaveBeenCalled()
    expect(d.submit).toHaveBeenCalledWith(form)
    expect(d.markOwed).not.toHaveBeenCalled()
  })

  it("with N > 0 shows the counted warning in place and removes nothing before confirmation", async () => {
    const form = mountForm()
    const d = deps({countPending: vi.fn(async () => 3)})
    unbind = bindSignOutGuard(form, d)

    form.dispatchEvent(new Event("submit", {cancelable: true}))
    await flush()

    expect($("sign-out-warning").hidden).toBe(false)
    expect($("sign-out").hidden).toBe(true)
    expect($("sign-out-warning-text").textContent).toContain("3 entries are not saved yet")
    expect(document.activeElement).toBe($("sign-out-warning-text"))
    expect(d.discard).not.toHaveBeenCalled()
    expect(d.submit).not.toHaveBeenCalled()

    $("sign-out-confirm").click()
    await flush()
    expect(d.discard).toHaveBeenCalledWith("u1")
    expect(d.clearOwner).toHaveBeenCalled()
    expect(d.submit).toHaveBeenCalledWith(form)
  })

  it("uses the singular form for one pending fact", async () => {
    const form = mountForm()
    unbind = bindSignOutGuard(form, deps({countPending: vi.fn(async () => 1)}))
    form.dispatchEvent(new Event("submit", {cancelable: true}))
    await flush()
    expect($("sign-out-warning-text").textContent).toContain("1 entry is not saved yet")
  })

  it("Stay signed in restores the button and its focus, changing nothing", async () => {
    const form = mountForm()
    const d = deps({countPending: vi.fn(async () => 2)})
    unbind = bindSignOutGuard(form, d)
    form.dispatchEvent(new Event("submit", {cancelable: true}))
    await flush()

    $("sign-out-cancel").click()

    expect($("sign-out-warning").hidden).toBe(true)
    expect($("sign-out").hidden).toBe(false)
    expect(document.activeElement).toBe($("sign-out"))
    expect(d.discard).not.toHaveBeenCalled()
    expect(d.submit).not.toHaveBeenCalled()
  })

  it("Escape disarms the warning", async () => {
    const form = mountForm()
    unbind = bindSignOutGuard(form, deps({countPending: vi.fn(async () => 2)}))
    form.dispatchEvent(new Event("submit", {cancelable: true}))
    await flush()

    form.dispatchEvent(new KeyboardEvent("keydown", {key: "Escape", bubbles: true}))

    expect($("sign-out-warning").hidden).toBe(true)
    expect($("sign-out").hidden).toBe(false)
  })

  it("closing the menu disarms the warning", async () => {
    const form = mountForm()
    unbind = bindSignOutGuard(form, deps({countPending: vi.fn(async () => 2)}))
    form.dispatchEvent(new Event("submit", {cancelable: true}))
    await flush()

    $("account-menu-panel").hidden = true
    await flush()

    expect($("sign-out-warning").hidden).toBe(true)
    expect($("sign-out").hidden).toBe(false)
  })

  it("offline writes the owed marker after clearing, does not submit and moves to the shell", async () => {
    const form = mountForm()
    const order: string[] = []
    const d = deps({
      isOffline: () => true,
      discard: vi.fn(async () => void order.push("discard")),
      markOwed: vi.fn(async () => void order.push("markOwed")),
    })
    unbind = bindSignOutGuard(form, d)

    form.dispatchEvent(new Event("submit", {cancelable: true}))
    await flush()

    expect(order).toEqual(["discard", "markOwed"])
    expect(d.markOwed).toHaveBeenCalledWith("u1")
    expect(d.submit).not.toHaveBeenCalled()
    expect(d.navigate).toHaveBeenCalledWith(SIGNED_OUT_SHELL_URL)
  })

  it("never submits the form natively", async () => {
    const form = mountForm()
    unbind = bindSignOutGuard(form, deps({countPending: vi.fn(async () => 2)}))
    const event = new Event("submit", {cancelable: true})
    form.dispatchEvent(event)
    expect(event.defaultPrevented).toBe(true)
  })
})
