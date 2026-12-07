import {afterEach, beforeEach, describe, expect, it} from "vitest"
import {ExerciseEditor, isDirty, renderSummary} from "../js/exercise_editor"

const CATEGORIES = {
  technique: {label: "Technique", token: "--color-category-technique"},
  theory: {label: "Theory", token: "--color-category-theory"},
}

function page() {
  document.body.innerHTML = `
    <form id="exercise-form">
      <input id="exercise_name" name="exercise[name]" value="">
      <input type="radio" name="exercise[category]" id="c1" value="technique" checked>
      <input type="radio" name="exercise[category]" id="c2" value="theory">
      <input id="exercise_default_duration_minutes" name="exercise[default_duration_minutes]" value="15">
      <input id="exercise_default_start_bpm" name="exercise[default_start_bpm]" value="60">
      <input id="exercise_default_target_bpm" name="exercise[default_target_bpm]" value="120">
    </form>
    <aside id="exercise-summary"
      data-categories='${JSON.stringify(CATEGORIES)}'
      data-untitled="Untitled exercise"
      data-duration-template="{count} min"
      data-tempo-template="{start} → {target} bpm">
      <p id="summary-category"><span class="category-badge">
        <span class="category-marker"></span><span class="category-name"></span></span></p>
      <p id="summary-name"></p>
      <p id="summary-duration"></p>
      <p id="summary-tempo"></p>
    </aside>`
  return {
    form: document.getElementById("exercise-form") as HTMLFormElement,
    panel: document.getElementById("exercise-summary") as HTMLElement,
  }
}

const text = (id: string) => document.getElementById(id)?.textContent?.trim()

describe("summary", () => {
  beforeEach(() => page())

  it("shows a placeholder while the name is empty", () => {
    const {form, panel} = page()
    renderSummary(form, panel)
    expect(text("summary-name")).toBe("Untitled exercise")
  })

  it("shows category marker and label, duration and tempo", () => {
    const {form, panel} = page()
    ;(document.getElementById("c2") as HTMLInputElement).checked = true
    renderSummary(form, panel)
    expect(panel.querySelector(".category-name")?.textContent).toBe("Theory")
    expect((panel.querySelector(".category-marker") as HTMLElement).style.background).toContain(
      "--color-category-theory",
    )
    expect(text("summary-duration")).toBe("15 min")
    expect(text("summary-tempo")).toBe("60 → 120 bpm")
  })

  it("trims the name", () => {
    const {form, panel} = page()
    ;(document.getElementById("exercise_name") as HTMLInputElement).value = "  Scales "
    renderSummary(form, panel)
    expect(text("summary-name")).toBe("Scales")
  })

  it("re-renders on input and change", () => {
    const {form} = page()
    const hook = Object.create(ExerciseEditor, {el: {value: form}}) as typeof ExerciseEditor & {el: HTMLFormElement}
    hook.mounted()
    const name = document.getElementById("exercise_name") as HTMLInputElement
    name.value = "Alt picking"
    name.dispatchEvent(new Event("input", {bubbles: true}))
    expect(text("summary-name")).toBe("Alt picking")

    const start = document.getElementById("exercise_default_start_bpm") as HTMLInputElement
    start.value = "80"
    start.dispatchEvent(new Event("change", {bubbles: true}))
    expect(text("summary-tempo")).toBe("80 → 120 bpm")
  })

  it("re-renders in updated()", () => {
    const {form} = page()
    const hook = Object.create(ExerciseEditor, {el: {value: form}}) as typeof ExerciseEditor & {el: HTMLFormElement}
    hook.mounted()
    ;(document.getElementById("exercise_name") as HTMLInputElement).value = "Server value"
    hook.updated()
    expect(text("summary-name")).toBe("Server value")
  })
})

describe("dirty tracking and leave guard", () => {
  const BASELINE = {
    name: "Spider walk",
    category: "technique",
    default_duration_minutes: "15",
    default_start_bpm: "60",
    default_target_bpm: "120",
    instructions: "",
  }

  const mounted: {cleanup?: () => void}[] = []
  afterEach(() => {
    while (mounted.length) mounted.pop()?.cleanup?.()
  })

  function editor() {
    const {form} = page()
    form.dataset.baseline = JSON.stringify(BASELINE)
    ;(document.getElementById("exercise_name") as HTMLInputElement).value = "Spider walk"
    form.insertAdjacentHTML("afterend", "")
    document.body.insertAdjacentHTML(
      "beforeend",
      `<a id="menu-link" href="/exercises">List</a>
       <form id="sign-out" method="post" action="/sign-out"><button id="sign-out-button">Out</button></form>
       <dialog id="unsaved-changes-dialog">
         <button id="unsaved-stay">Stay</button><button id="unsaved-discard">Discard</button>
       </dialog>`,
    )
    const dlg = document.getElementById("unsaved-changes-dialog") as HTMLDialogElement
    dlg.showModal = () => dlg.setAttribute("open", "")
    dlg.close = () => dlg.removeAttribute("open")
    const hook = Object.create(ExerciseEditor) as typeof ExerciseEditor & {
      el: HTMLFormElement
      dirty?: boolean
      cleanup?: () => void
      offline?: boolean
    }
    hook.el = form
    hook.mounted()
    mounted.push(hook)
    return {form, dlg, hook}
  }

  const name = () => document.getElementById("exercise_name") as HTMLInputElement
  const type = (value: string) => {
    name().value = value
    name().dispatchEvent(new Event("input", {bubbles: true}))
  }
  const click = (id: string) => {
    const ev = new MouseEvent("click", {bubbles: true, cancelable: true, button: 0})
    document.getElementById(id)?.dispatchEvent(ev)
    return ev
  }

  it("is clean at baseline and compares the trimmed name", () => {
    const {form} = editor()
    expect(isDirty(form)).toBe(false)
    type("  Spider walk ")
    expect(isDirty(form)).toBe(false)
  })

  it("is dirty after a change and clean after revert or a new baseline", () => {
    const {form, hook} = editor()
    type("Other")
    expect(hook.dirty).toBe(true)
    type("Spider walk")
    expect(hook.dirty).toBe(false)
    type("Other")
    form.dataset.baseline = JSON.stringify({...BASELINE, name: "Other"})
    hook.updated()
    expect(hook.dirty).toBe(false)
    hook.cleanup?.()
  })

  it("prevents beforeunload only when dirty", () => {
    const {hook} = editor()
    const clean = new Event("beforeunload", {cancelable: true})
    window.dispatchEvent(clean)
    expect(clean.defaultPrevented).toBe(false)
    type("Other")
    const dirty = new Event("beforeunload", {cancelable: true})
    window.dispatchEvent(dirty)
    expect(dirty.defaultPrevented).toBe(true)
    hook.cleanup?.()
  })

  it("intercepts link clicks only when dirty, and Stay keeps values", () => {
    const {dlg, hook} = editor()
    expect(click("menu-link").defaultPrevented).toBe(false)
    expect(dlg.open).toBe(false)
    type("Other")
    expect(click("menu-link").defaultPrevented).toBe(true)
    expect(dlg.open).toBe(true)
    click("unsaved-stay")
    expect(dlg.open).toBe(false)
    expect(name().value).toBe("Other")
    hook.cleanup?.()
  })

  it("Discard closes the dialog and follows the link", () => {
    const {dlg, hook} = editor()
    type("Other")
    click("menu-link")
    let followed = false
    document.getElementById("menu-link")?.addEventListener("click", e => {
      followed = true
      e.preventDefault()
    })
    click("unsaved-discard")
    expect(dlg.open).toBe(false)
    expect(hook.dirty).toBe(false)
    expect(followed).toBe(true)
    hook.cleanup?.()
  })

  it("intercepts sign-out forms when dirty", () => {
    const {dlg, hook} = editor()
    type("Other")
    expect(click("sign-out-button").defaultPrevented).toBe(true)
    expect(dlg.open).toBe(true)
    hook.cleanup?.()
  })

  describe("offline submit", () => {
    function offlineEditor() {
      const ctx = editor()
      ctx.form.insertAdjacentHTML(
        "beforeend",
        `<template id="exercise-offline-message">Not saved, try again.</template>`,
      )
      document.body.insertAdjacentHTML("beforeend", `<div id="exercise-alert" role="alert"></div>`)
      return ctx
    }

    it("shows the failed-save message and keeps the values while disconnected", () => {
      const {form, hook} = offlineEditor()
      hook.disconnected()
      let reachedLiveView = false
      window.addEventListener("submit", () => (reachedLiveView = true))
      const event = new Event("submit", {bubbles: true, cancelable: true})
      form.dispatchEvent(event)
      expect(event.defaultPrevented).toBe(true)
      expect(reachedLiveView).toBe(false)
      expect(text("exercise-alert")).toBe("Not saved, try again.")
      expect((document.getElementById("exercise_name") as HTMLInputElement).value).toBe(
        "Spider walk",
      )
      hook.cleanup?.()
    })

    it("lets the submit through when connected and clears the message on reconnect", () => {
      const {form, hook} = offlineEditor()
      const event = new Event("submit", {bubbles: true, cancelable: true})
      form.dispatchEvent(event)
      expect(event.defaultPrevented).toBe(false)

      hook.disconnected()
      form.dispatchEvent(new Event("submit", {bubbles: true, cancelable: true}))
      hook.reconnected()
      expect(text("exercise-alert")).toBe("")
      hook.cleanup?.()
    })
  })
})
