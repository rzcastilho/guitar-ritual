import {afterEach, beforeEach, describe, expect, it, vi} from "vitest"
import {ExerciseEditor, isDirty, renderSummary, syncSteppers} from "../js/exercise_editor"
import {defaultConfig} from "../js/fretboard/model"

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
      data-tempo-template="{start} → {target} bpm">
      <p id="summary-category"><span class="category-badge">
        <span class="category-marker"></span><span class="category-name"></span></span></p>
      <p id="summary-name"></p>
      <p id="summary-duration"></p>
      <p id="summary-tempo"></p>
      <table id="summary-material"><caption>Attached material</caption><tbody>
        <tr id="summary-clips-row"><th scope="row">Video clips</th><td id="summary-clips-count">0</td></tr>
        <tr id="summary-audio-row"><th scope="row">Audio (links)</th><td id="summary-audio-count">0</td></tr>
      </tbody></table>
    </aside>`
  return {
    form: document.getElementById("exercise-form") as HTMLFormElement,
    panel: document.getElementById("exercise-summary") as HTMLElement,
  }
}

const text = (id: string) => document.getElementById(id)?.textContent?.trim()
const state = () => document.querySelector("#exercise-save-indicator [data-state]")?.getAttribute("data-state")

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
  let pushed: Record<string, (payload?: unknown) => void> = {}
  beforeEach(() => {
    pushed = {}
  })
  afterEach(() => {
    while (mounted.length) mounted.pop()?.cleanup?.()
    vi.useRealTimers()
  })

  function editor() {
    const {form} = page()
    form.dataset.baseline = JSON.stringify(BASELINE)
    ;(document.getElementById("exercise_name") as HTMLInputElement).value = "Spider walk"
    form.insertAdjacentHTML("beforeend", `<div id="exercise-save-indicator" role="status"></div>`)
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
      handleEvent?: (event: string, cb: (payload?: unknown) => void) => void
    }
    hook.el = form
    hook.handleEvent = (event, cb) => void (pushed[event] = cb)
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

  describe("tablature", () => {
    const tab = (over: Record<string, unknown> = {}) => ({
      label: null,
      signature: "4/4",
      measures: 2,
      tempo_hint: null,
      notes: [[3, 1, 12, null], [1, 5, 7, "h"]],
      ...over,
    })
    const STORED = [tab()]
    const setup = (value: string, stored: unknown[] = STORED) => {
      const ctx = editor()
      ctx.form.insertAdjacentHTML(
        "beforeend",
        `<div id="tablature-editor">
           <input type="hidden" id="exercise_tuning" name="exercise[tuning]" value="standard">
           <input type="hidden" id="exercise_tablatures" name="exercise[tablatures]" value='${value}'>
         </div>`,
      )
      document
        .getElementById("exercise-summary")
        ?.insertAdjacentHTML("beforeend", `<p id="summary-tablature"><span id="summary-tablature-state"></span></p>`)
      ctx.form.dataset.baseline = JSON.stringify({...BASELINE, tuning: "standard", tablatures: stored})
      ctx.hook.updated()
      return ctx
    }
    const input = () => document.getElementById("exercise_tablatures") as HTMLInputElement
    const change = (form: HTMLFormElement, value: unknown[]) => {
      input().value = JSON.stringify(value)
      form.dispatchEvent(new CustomEvent("fm:tablature-change", {bubbles: true}))
    }

    it("compares by value, not by string", () => {
      // other key order and note order than the baseline
      const {hook} = setup(
        JSON.stringify([
          {notes: [[1, 5, 7, "h"], [3, 1, 12, null]], measures: 2, signature: "4/4", tempo_hint: null, label: null},
        ]),
      )
      expect(hook.dirty).toBe(false)
    })

    it("is dirty after a tablature change and runs the check on fm:tablature-change", () => {
      const {hook, form} = setup(JSON.stringify(STORED))
      expect(hook.dirty).toBe(false)
      change(form, [tab({notes: [[3, 1, 12, null]]})])
      expect(hook.dirty).toBe(true)
    })

    it("is dirty after a tuning change", () => {
      const {hook, form} = setup(JSON.stringify(STORED))
      ;(document.getElementById("exercise_tuning") as HTMLInputElement).value = "drop_d"
      form.dispatchEvent(new CustomEvent("fm:tablature-change", {bubbles: true}))
      expect(hook.dirty).toBe(true)
    })

    describe("with several tablatures", () => {
      const TWO = [tab({label: "A", tempo_hint: 90}), tab({label: "B", notes: []})]
      const dirtyAfter = (value: unknown[]) => {
        const {hook, form} = setup(JSON.stringify(TWO), TWO)
        expect(hook.dirty).toBe(false)
        change(form, value)
        return hook.dirty
      }

      it("is clean for the same list", () => {
        expect(dirtyAfter([tab({label: "A", tempo_hint: 90}), tab({label: "B", notes: []})])).toBe(false)
      })

      it("is dirty after a changed label", () => {
        expect(dirtyAfter([tab({label: "A2", tempo_hint: 90}), TWO[1]])).toBe(true)
      })

      it("is dirty after a reorder", () => {
        expect(dirtyAfter([TWO[1], TWO[0]])).toBe(true)
      })

      it("is dirty after an added or a removed tablature", () => {
        expect(dirtyAfter([...TWO, tab({label: "C", notes: []})])).toBe(true)
        expect(dirtyAfter([TWO[0]])).toBe(true)
      })

      it("is dirty after a changed tempo hint", () => {
        expect(dirtyAfter([tab({label: "A", tempo_hint: 91}), TWO[1]])).toBe(true)
        expect(dirtyAfter([tab({label: "A", tempo_hint: null}), TWO[1]])).toBe(true)
      })

      it("is dirty when the value cannot be read", () => {
        const {hook, form} = setup(JSON.stringify(TWO), TWO)
        input().value = "{"
        form.dispatchEvent(new CustomEvent("fm:tablature-change", {bubbles: true}))
        expect(hook.dirty).toBe(true)
      })
    })

    it("updates the summary row from any tablature", () => {
      document.documentElement.lang = "en"
      const {form} = setup(JSON.stringify(STORED))
      const state = () => document.getElementById("summary-tablature-state")?.textContent
      expect(state()).toBe("Written")
      change(form, [tab({notes: []})])
      expect(state()).toBe("Blank")
      change(form, [tab({label: "A", notes: []}), tab({label: "B"})])
      expect(state()).toBe("Written")
    })
  })

  describe("fretboard", () => {
    const STORED = {...defaultConfig("scale"), root: 9, scale: "minor_pentatonic" as const}
    const setup = (value: string, stored: string = JSON.stringify(STORED)) => {
      const ctx = editor()
      ctx.form.insertAdjacentHTML(
        "beforeend",
        `<div id="fretboard-editor">
           <input type="hidden" id="exercise_fretboard" name="exercise[fretboard]" value='${value}'>
         </div>`,
      )
      const panel = document.getElementById("exercise-summary") as HTMLElement
      panel.dataset.fretboardBlank = "Blank"
      panel.insertAdjacentHTML("beforeend", `<p id="summary-fretboard"><span id="summary-fretboard-state"></span></p>`)
      ctx.form.dataset.baseline = JSON.stringify({...BASELINE, fretboard: stored})
      ctx.hook.updated()
      return ctx
    }
    const input = () => document.getElementById("exercise_fretboard") as HTMLInputElement
    const change = (form: HTMLFormElement) =>
      form.dispatchEvent(new CustomEvent("fm:fretboard-change", {bubbles: true}))

    it("compares by value, not by string", () => {
      const reordered = {mirrored: false, ...STORED, highlights: [0], extras: []}
      const {hook} = setup(JSON.stringify(reordered))
      expect(hook.dirty).toBe(false)
    })

    it("is dirty after a change and runs the check on fm:fretboard-change", () => {
      const {hook, form} = setup(JSON.stringify(STORED))
      expect(hook.dirty).toBe(false)
      input().value = JSON.stringify({...STORED, scale: "dorian"})
      change(form)
      expect(hook.dirty).toBe(true)
      input().value = JSON.stringify(STORED)
      change(form)
      expect(hook.dirty).toBe(false)
    })

    it("is dirty when the diagram becomes Blank, and clean when Blank matches a Blank baseline", () => {
      const {hook, form} = setup(JSON.stringify(STORED))
      input().value = "blank"
      change(form)
      expect(hook.dirty).toBe(true)
      form.dataset.baseline = JSON.stringify({...BASELINE, fretboard: "blank"})
      hook.updated()
      expect(hook.dirty).toBe(false)
    })

    it("updates #summary-fretboard with the diagram name or Blank", () => {
      document.documentElement.lang = "en"
      const {form} = setup(JSON.stringify(STORED))
      const state = () => document.getElementById("summary-fretboard-state")?.textContent
      expect(state()).toContain("Minor pentatonic")
      input().value = "blank"
      change(form)
      expect(state()).toBe("Blank")
    })
  })

  describe("clips", () => {
    const row = (key: string, name: string) => `
      <li class="clip-row" id="clip-row-${key}">
        <input type="hidden" name="exercise[clips][0][key]" value="${key}">
        <input type="hidden" name="exercise[clips][0][video_id]" value="dQw4w9WgXcQ">
        <input type="hidden" name="exercise[clips][0][start_seconds]" value="135">
        <input type="hidden" name="exercise[clips][0][end_seconds]" value="180">
        <input type="hidden" name="exercise[clips][0][name]" value="${name}">
        <input type="hidden" name="exercise[clips][0][loop]" value="false">
      </li>`

    it("adding a clip makes the editor dirty", () => {
      const {form, hook} = editor()
      expect(isDirty(form)).toBe(false)
      form.insertAdjacentHTML("beforeend", `<ol id="clip-list">${row("c-1", "Clip 1")}</ol>`)
      hook.updated()
      expect(hook.dirty).toBe(true)
    })

    it("is clean when the clips match the stored list", () => {
      const {form, hook} = editor()
      form.insertAdjacentHTML("beforeend", `<ol id="clip-list">${row("c-1", "Clip 1")}</ol>`)
      form.dataset.baseline = JSON.stringify({...BASELINE, clips: [["dQw4w9WgXcQ", 135, 180, "Clip 1", false]]})
      hook.updated()
      expect(hook.dirty).toBe(false)
    })

    it("an unnamed clip without start or end compares as nulls (#70)", () => {
      const {form, hook} = editor()
      form.insertAdjacentHTML(
        "beforeend",
        `<ol id="clip-list"><li class="clip-row" id="clip-row-c-2">
          <input type="hidden" name="exercise[clips][0][key]" value="c-2">
          <input type="hidden" name="exercise[clips][0][video_id]" value="dQw4w9WgXcQ">
          <input type="hidden" name="exercise[clips][0][start_seconds]" value="">
          <input type="hidden" name="exercise[clips][0][end_seconds]" value="">
          <input type="hidden" name="exercise[clips][0][name]" value="">
          <input type="hidden" name="exercise[clips][0][loop]" value="false">
        </li></ol>`,
      )
      form.dataset.baseline = JSON.stringify({...BASELINE, clips: [["dQw4w9WgXcQ", null, null, null, false]]})
      hook.updated()
      expect(hook.dirty).toBe(false)
    })

    const loopRow = (checked: boolean) => `
      <li class="clip-row" id="clip-row-c-1">
        <input type="hidden" name="exercise[clips][0][key]" value="c-1">
        <input type="hidden" name="exercise[clips][0][video_id]" value="dQw4w9WgXcQ">
        <input type="hidden" name="exercise[clips][0][start_seconds]" value="135">
        <input type="hidden" name="exercise[clips][0][end_seconds]" value="180">
        <input type="hidden" name="exercise[clips][0][name]" value="Clip 1">
        <input type="hidden" name="exercise[clips][0][loop]" value="false">
        <input type="checkbox" id="clip-loop-c-1" name="exercise[clips][0][loop]" value="true" ${checked ? "checked" : ""}>
      </li>`

    it("toggling loop makes the editor dirty and toggling back makes it clean", () => {
      const {form, hook} = editor()
      form.insertAdjacentHTML("beforeend", `<ol id="clip-list">${loopRow(false)}</ol>`)
      form.dataset.baseline = JSON.stringify({...BASELINE, clips: [["dQw4w9WgXcQ", 135, 180, "Clip 1", false]]})
      hook.updated()
      expect(hook.dirty).toBe(false)

      const toggle = document.getElementById("clip-loop-c-1") as HTMLInputElement
      toggle.checked = true
      hook.updated()
      expect(hook.dirty).toBe(true)

      toggle.checked = false
      hook.updated()
      expect(hook.dirty).toBe(false)
    })

    it("removing a stored clip makes the editor dirty", () => {
      const {form, hook} = editor()
      form.dataset.baseline = JSON.stringify({...BASELINE, clips: [["dQw4w9WgXcQ", 135, 180, "Clip 1", false]]})
      hook.updated()
      expect(hook.dirty).toBe(true)
    })

    it("text typed in the add-clip fields alone does not make it dirty", () => {
      const {form, hook} = editor()
      form.insertAdjacentHTML(
        "beforeend",
        `<fieldset id="clip-fields"><input id="clip_url" name="clip[url]" form="clip-form"></fieldset>`,
      )
      const url = document.getElementById("clip_url") as HTMLInputElement
      url.value = "https://youtu.be/dQw4w9WgXcQ"
      url.dispatchEvent(new Event("input", {bubbles: true}))
      expect(hook.dirty).toBe(false)
    })
  })

  describe("audio", () => {
    const row = (kind: string, loop = "false") => `
      <li class="audio-row" id="audio-row-a-1">
        <input type="hidden" name="exercise[audio_items][0][loop]" value="${loop}">
        <input type="hidden" name="exercise[audio_items][0][key]" value="a-1">
        <input type="hidden" name="exercise[audio_items][0][url]" value="https://site.com/a.mp3">
        <input type="hidden" name="exercise[audio_items][0][start_seconds]" value="30">
        <input type="hidden" name="exercise[audio_items][0][end_seconds]" value="">
        <input type="hidden" name="exercise[audio_items][0][name]" value="">
        <input type="hidden" name="exercise[audio_items][0][kind]" value="${kind}">
      </li>`
    const stored = (kind: string, loop = false) => [["https://site.com/a.mp3", 30, null, null, kind, loop]]

    it("toggling the loop makes it dirty and toggling back makes it clean (#70)", () => {
      const {form, hook} = editor()
      form.insertAdjacentHTML("beforeend", `<ol id="audio-list">${row("backing")}</ol>`)
      form.dataset.baseline = JSON.stringify({...BASELINE, audio_items: stored("backing")})
      hook.updated()
      expect(hook.dirty).toBe(false)

      const loop = form.querySelector<HTMLInputElement>('input[name$="[loop]"]') as HTMLInputElement
      loop.value = "true"
      hook.updated()
      expect(hook.dirty).toBe(true)

      loop.value = "false"
      hook.updated()
      expect(hook.dirty).toBe(false)
    })

    it("is clean when the audio matches the stored list", () => {
      const {form, hook} = editor()
      form.insertAdjacentHTML("beforeend", `<ol id="audio-list">${row("backing")}</ol>`)
      form.dataset.baseline = JSON.stringify({...BASELINE, audio_items: stored("backing")})
      hook.updated()
      expect(hook.dirty).toBe(false)
    })

    it("toggling the type makes it dirty and toggling back makes it clean", () => {
      const {form, hook} = editor()
      form.insertAdjacentHTML("beforeend", `<ol id="audio-list">${row("backing")}</ol>`)
      form.dataset.baseline = JSON.stringify({...BASELINE, audio_items: stored("backing")})
      hook.updated()
      expect(hook.dirty).toBe(false)

      const kind = form.querySelector<HTMLInputElement>('input[name$="[kind]"]') as HTMLInputElement
      kind.value = "reference"
      hook.updated()
      expect(hook.dirty).toBe(true)

      kind.value = "backing"
      hook.updated()
      expect(hook.dirty).toBe(false)
    })

    it("adding an item makes it dirty", () => {
      const {form, hook} = editor()
      expect(isDirty(form)).toBe(false)
      form.insertAdjacentHTML("beforeend", `<ol id="audio-list">${row("backing")}</ol>`)
      hook.updated()
      expect(hook.dirty).toBe(true)
    })

    it("removing a stored item makes it dirty", () => {
      const {form, hook} = editor()
      form.dataset.baseline = JSON.stringify({...BASELINE, audio_items: stored("backing")})
      hook.updated()
      expect(hook.dirty).toBe(true)
    })

    it("text typed in the add-audio fields alone does not make it dirty", () => {
      const {form, hook} = editor()
      form.insertAdjacentHTML(
        "beforeend",
        `<fieldset id="audio-fields"><input id="audio_url" name="audio[url]" form="audio-form"></fieldset>`,
      )
      const url = document.getElementById("audio_url") as HTMLInputElement
      url.value = "https://site.com/a.mp3"
      url.dispatchEvent(new Event("input", {bubbles: true}))
      expect(hook.dirty).toBe(false)
    })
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

  describe("save indicator", () => {
    const submit = (form: HTMLFormElement) => form.dispatchEvent(new Event("submit", {bubbles: true, cancelable: true}))

    it("goes Saving on submit and Saved on a saved result, which stays until the next edit", () => {
      vi.useFakeTimers()
      const {form} = editor()
      submit(form)
      expect(state()).toBe("saving")
      pushed["exercise:save_result"]({status: "saved"})
      expect(state()).toBe("saved")
      vi.advanceTimersByTime(3000)
      expect(state()).toBe("saved")
      const name = document.getElementById("exercise_name") as HTMLInputElement
      name.dispatchEvent(new Event("input", {bubbles: true}))
      expect(state()).toBeUndefined()
    })

    it("shows Not saved on a failed result and keeps the fields", () => {
      const {form} = editor()
      submit(form)
      pushed["exercise:save_result"]({status: "failed"})
      expect(state()).toBe("not-saved")
      expect((document.getElementById("exercise_name") as HTMLInputElement).value).toBe("Spider walk")
    })

    it.each(["invalid", "stale", "deleted_elsewhere"])("clears on a %s result", status => {
      const {form} = editor()
      submit(form)
      pushed["exercise:save_result"]({status})
      expect(state()).toBeUndefined()
    })

    it("shows Not saved after 10 s without a result", () => {
      vi.useFakeTimers()
      const {form} = editor()
      submit(form)
      vi.advanceTimersByTime(9999)
      expect(state()).toBe("saving")
      vi.advanceTimersByTime(1)
      expect(state()).toBe("not-saved")
    })

    it("a result stops the timeout", () => {
      vi.useFakeTimers()
      const {form} = editor()
      submit(form)
      pushed["exercise:save_result"]({status: "saved"})
      vi.advanceTimersByTime(10_000)
      expect(state()).toBe("saved")
    })

    it("Try again submits the form again", () => {
      const {form} = editor()
      form.requestSubmit = vi.fn()
      pushed["exercise:save_result"]({status: "failed"})
      ;(document.getElementById("exercise-save-retry") as HTMLButtonElement).click()
      expect(form.requestSubmit).toHaveBeenCalled()
    })
  })

  describe("offline submit", () => {
    function offlineEditor() {
      const ctx = editor()
      document.body.insertAdjacentHTML("beforeend", `<div id="exercise-alert" role="alert"></div>`)
      return ctx
    }

    it("shows Not saved and keeps the values while disconnected", () => {
      const {form, hook} = offlineEditor()
      hook.disconnected()
      let reachedLiveView = false
      window.addEventListener("submit", () => (reachedLiveView = true))
      const event = new Event("submit", {bubbles: true, cancelable: true})
      form.dispatchEvent(event)
      expect(event.defaultPrevented).toBe(true)
      expect(reachedLiveView).toBe(false)
      expect(state()).toBe("not-saved")
      expect((document.getElementById("exercise_name") as HTMLInputElement).value).toBe(
        "Spider walk",
      )
      hook.cleanup?.()
    })

    it("lets the submit through when connected, showing Saving", () => {
      const {form, hook} = offlineEditor()
      const event = new Event("submit", {bubbles: true, cancelable: true})
      form.dispatchEvent(event)
      expect(event.defaultPrevented).toBe(false)
      expect(state()).toBe("saving")

      hook.disconnected()
      form.dispatchEvent(new Event("submit", {bubbles: true, cancelable: true}))
      hook.reconnected()
      expect(text("exercise-alert")).toBe("")
      hook.cleanup?.()
    })

    it("blocks adding a clip while disconnected, keeps the typed values and clears on reconnect", () => {
      const {hook} = offlineEditor()
      document.body.insertAdjacentHTML(
        "beforeend",
        `<form id="clip-form"></form>
         <input id="clip_url" form="clip-form" value="https://youtu.be/dQw4w9WgXcQ">
         <div id="clip-alert" role="alert"></div>
         <template id="clip-offline-message">Clip not added: no connection.</template>`,
      )
      hook.disconnected()
      let reachedLiveView = false
      window.addEventListener("submit", () => (reachedLiveView = true))
      const event = new Event("submit", {bubbles: true, cancelable: true})
      document.getElementById("clip-form")!.dispatchEvent(event)
      expect(event.defaultPrevented).toBe(true)
      expect(reachedLiveView).toBe(false)
      expect(text("clip-alert")).toBe("Clip not added: no connection.")
      expect((document.getElementById("clip_url") as HTMLInputElement).value).toContain("dQw4w9WgXcQ")

      hook.reconnected()
      expect(text("clip-alert")).toBe("")
      hook.cleanup?.()
    })
  })
})

describe("summary material (#52)", () => {
  const addRow = (form: HTMLFormElement, className: "clip-row" | "audio-row") => {
    const row = document.createElement("li")
    row.className = className
    form.appendChild(row)
  }

  it("counts the clip and audio rows on mount and on updated()", () => {
    const {form, panel} = page()
    renderSummary(form, panel)
    expect(text("summary-clips-count")).toBe("0")
    expect(text("summary-audio-count")).toBe("0")

    const hook = Object.assign(Object.create(ExerciseEditor), {el: form})
    addRow(form, "clip-row")
    addRow(form, "audio-row")
    addRow(form, "audio-row")
    hook.updated()
    expect(text("summary-clips-count")).toBe("1")
    expect(text("summary-audio-count")).toBe("2")

    form.querySelectorAll(".audio-row").forEach((row) => row.remove())
    hook.updated()
    expect(text("summary-audio-count")).toBe("0")
  })

  it("writes the counts on mount", () => {
    const {form} = page()
    addRow(form, "clip-row")
    const hook = Object.assign(Object.create(ExerciseEditor), {el: form})
    hook.mounted()
    expect(text("summary-clips-count")).toBe("1")
    hook.cleanup?.()
  })
})

describe("steppers in the form", () => {
  const stepperPage = () => {
    document.body.innerHTML = `
      <form id="exercise-form">
        <button type="button" id="dec" data-stepper-step="-1" aria-controls="dur">−</button>
        <input type="number" id="dur" name="exercise[default_duration_minutes]" min="5" max="120" step="5" value="15">
        <button type="button" id="inc" data-stepper-step="1" aria-controls="dur">+</button>
      </form>`
    return document.getElementById("exercise-form") as HTMLFormElement
  }

  it("presses change the value and dispatch input", () => {
    const form = stepperPage()
    const hook = Object.assign(Object.create(ExerciseEditor), {el: form})
    hook.mounted()
    const seen = vi.fn()
    form.addEventListener("input", seen)
    document.getElementById("inc")?.click()
    expect((document.getElementById("dur") as HTMLInputElement).value).toBe("20")
    expect(seen).toHaveBeenCalled()
    hook.cleanup?.()
  })

  it("disables − and + at the limits", () => {
    const form = stepperPage()
    const input = document.getElementById("dur") as HTMLInputElement
    input.value = "5"
    syncSteppers(form)
    expect((document.getElementById("dec") as HTMLButtonElement).disabled).toBe(true)
    expect((document.getElementById("inc") as HTMLButtonElement).disabled).toBe(false)
    input.value = "120"
    syncSteppers(form)
    expect((document.getElementById("dec") as HTMLButtonElement).disabled).toBe(false)
    expect((document.getElementById("inc") as HTMLButtonElement).disabled).toBe(true)
  })

  it("typing after a save clears the sticky Saved message", () => {
    const form = stepperPage()
    form.insertAdjacentHTML("afterend", '<div id="exercise-save-indicator" data-view-href="/exercises"></div>')
    const hook = Object.assign(Object.create(ExerciseEditor), {
      el: form,
      handleEvent: (name: string, cb: (payload?: unknown) => void) => {
        if (name === "exercise:save_result") (hook as {saved?: typeof cb}).saved = cb
      },
    })
    hook.mounted()
    hook.saved({status: "saved"})
    expect(document.getElementById("exercise-saved-view")?.getAttribute("href")).toBe("/exercises")
    const input = document.getElementById("dur") as HTMLInputElement
    input.dispatchEvent(new Event("input", {bubbles: true}))
    expect(document.getElementById("exercise-saved-view")).toBeNull()
    hook.cleanup?.()
  })
})
