import {beforeEach, describe, expect, it} from "vitest"
import {closeDialog, initDialogs, openDialog} from "../js/dialog"

initDialogs()

function page() {
  document.body.innerHTML = `<button id="opener">Open</button><dialog id="d"><button>x</button></dialog>`
  const dlg = document.getElementById("d") as HTMLDialogElement
  dlg.showModal = () => dlg.setAttribute("open", "")
  dlg.close = () => {
    dlg.removeAttribute("open")
    dlg.dispatchEvent(new Event("close"))
  }
  return {dlg, opener: document.getElementById("opener") as HTMLButtonElement}
}

describe("dialog", () => {
  let ctx: ReturnType<typeof page>
  beforeEach(() => {
    ctx = page()
  })

  it("records focus on open and restores it on close", () => {
    ctx.opener.focus()
    openDialog(ctx.dlg)
    expect(ctx.dlg.open).toBe(true)
    ctx.dlg.querySelector("button")?.focus()
    closeDialog(ctx.dlg)
    expect(ctx.dlg.open).toBe(false)
    expect(document.activeElement).toBe(ctx.opener)
  })

  it("restores focus when closed by Esc (native close event)", () => {
    ctx.opener.focus()
    openDialog(ctx.dlg)
    ctx.dlg.querySelector("button")?.focus()
    ctx.dlg.close()
    expect(document.activeElement).toBe(ctx.opener)
  })

  it("opens and closes through gr:* events", () => {
    ctx.opener.focus()
    ctx.dlg.dispatchEvent(new Event("gr:open-dialog", {bubbles: true}))
    expect(ctx.dlg.open).toBe(true)
    ctx.dlg.dispatchEvent(new Event("gr:close-dialog", {bubbles: true}))
    expect(ctx.dlg.open).toBe(false)
  })
})
