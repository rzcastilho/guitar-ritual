import {afterEach, beforeEach, describe, expect, it} from "vitest"
import {installLeaveGuard} from "../js/leave_guard"

let dirty = false
let uninstall: (() => void) | null = null
let discarded = 0

function page() {
  document.body.innerHTML = `
    <a id="menu-link" href="/exercises">Exercises</a>
    <a id="anchor-link" href="#top">Top</a>
    <form id="sign-out" method="post" action="/sign-out">
      <button id="sign-out-button" type="submit">Sign out</button>
    </form>
    <form id="own-form" method="post" action="/save">
      <button id="own-submit" type="submit">Save</button>
    </form>
    <dialog id="leave-dialog">
      <button id="leave-stay">Stay</button>
      <button id="leave-discard">Leave anyway</button>
    </dialog>`
  // happy-dom lacks a working modal dialog on some versions; keep `open` in step.
  const dlg = document.getElementById("leave-dialog") as HTMLDialogElement
  dlg.showModal = () => dlg.setAttribute("open", "")
  dlg.close = () => dlg.removeAttribute("open")
  return dlg
}

const click = (id: string) => {
  const event = new MouseEvent("click", {bubbles: true, cancelable: true, button: 0})
  document.getElementById(id)?.dispatchEvent(event)
  return event
}

function install(options: Partial<Parameters<typeof installLeaveGuard>[0]> = {}) {
  uninstall = installLeaveGuard({
    isDirty: () => dirty,
    dialogId: "leave-dialog",
    stayId: "leave-stay",
    discardId: "leave-discard",
    onDiscard: () => {
      discarded += 1
    },
    ...options,
  })
}

describe("leave guard", () => {
  let dlg: HTMLDialogElement

  beforeEach(() => {
    dirty = false
    discarded = 0
    dlg = page()
  })

  afterEach(() => {
    uninstall?.()
    uninstall = null
  })

  it("does not interfere while clean", () => {
    install()
    expect(click("menu-link").defaultPrevented).toBe(false)
    expect(click("sign-out-button").defaultPrevented).toBe(false)
    expect(dlg.open).toBe(false)
  })

  it("prompts on a link click when dirty and Stay keeps the page", () => {
    install()
    dirty = true
    expect(click("menu-link").defaultPrevented).toBe(true)
    expect(dlg.open).toBe(true)
    click("leave-stay")
    expect(dlg.open).toBe(false)
    expect(discarded).toBe(0)
  })

  it("prompts on the sign-out form when dirty", () => {
    install()
    dirty = true
    expect(click("sign-out-button").defaultPrevented).toBe(true)
    expect(dlg.open).toBe(true)
  })

  it("leaves in-page anchors and ignored forms alone", () => {
    install({ignoreForm: document.getElementById("own-form") as HTMLFormElement})
    dirty = true
    expect(click("anchor-link").defaultPrevented).toBe(false)
    expect(click("own-submit").defaultPrevented).toBe(false)
    expect(dlg.open).toBe(false)
  })

  it("Leave anyway closes the dialog, reports it and lets the link through", () => {
    install()
    dirty = true
    click("menu-link")
    let followed = false
    document.getElementById("menu-link")?.addEventListener("click", event => {
      followed = true
      event.preventDefault()
    })
    click("leave-discard")
    expect(dlg.open).toBe(false)
    expect(discarded).toBe(1)
    expect(followed).toBe(true)
  })

  it("uses navigate for LiveView links", () => {
    const visited: string[] = []
    install({navigate: (href, kind) => visited.push(`${kind}:${href}`)})
    document.getElementById("menu-link")?.setAttribute("data-phx-link", "redirect")
    dirty = true
    click("menu-link")
    click("leave-discard")
    expect(visited).toEqual(["redirect:/exercises"])
  })

  it("replays a patch link with the patch kind", () => {
    const visited: string[] = []
    install({navigate: (href, kind) => visited.push(`${kind}:${href}`)})
    document.getElementById("menu-link")?.setAttribute("data-phx-link", "patch")
    dirty = true
    click("menu-link")
    click("leave-discard")
    expect(visited).toEqual(["patch:/exercises"])
  })

  it("asks the browser to confirm unload only when dirty", () => {
    install()
    const clean = new Event("beforeunload", {cancelable: true})
    window.dispatchEvent(clean)
    expect(clean.defaultPrevented).toBe(false)
    dirty = true
    const unsaved = new Event("beforeunload", {cancelable: true})
    window.dispatchEvent(unsaved)
    expect(unsaved.defaultPrevented).toBe(true)
  })

  it("uninstall removes every listener", () => {
    install()
    dirty = true
    uninstall?.()
    uninstall = null
    expect(click("menu-link").defaultPrevented).toBe(false)
    const unload = new Event("beforeunload", {cancelable: true})
    window.dispatchEvent(unload)
    expect(unload.defaultPrevented).toBe(false)
    expect(dlg.open).toBe(false)
  })
})
