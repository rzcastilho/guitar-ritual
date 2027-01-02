// Editor preview of an audio item (#70, mirrors `clip_preview.ts`): client-only, reads the
// draft row from the DOM. The container is `phx-update="ignore"` and holds plain buttons without
// names, so the exercise form never sees the player and `isDirty()` stays false. Opening the
// editor requests nothing; the player is opened from a row's play button.

import {readOnlyValue} from "./clip_preview"
import type {AudioItem, AudioKind} from "./audio_player/audio_model"
import {AudioController, type AudioAdapterFactory} from "./audio_player/controller"
import {htmlAudioAdapter} from "./audio_player/html_audio_adapter"
import {CONTROL_CAPABILITY, isLocked, openExplanation, parseLockedTools, proTag} from "./pro_tools"
import {createAudioView} from "./audio_player/view"
import type {PeaksLoader} from "./audio_player/waveform"

export const AUDIO_PREVIEW_PREFIX = "audio-preview-player"

export type AudioPreviewDeps = {adapter?: AudioAdapterFactory; waveform?: PeaksLoader | false}

/** The draft item of `row` as it is now, including an unsaved loop toggle. */
export function readAudio(row: HTMLElement): AudioItem {
  const value = (key: string) =>
    row.querySelector<HTMLInputElement>(`input[name$="[${key}]"]`)?.value ?? readOnlyValue(row, key)
  const seconds = (key: string) => (value(key) === "" ? null : Number(value(key)))
  return {
    key: row.id.replace(/^audio-row-/, ""),
    url: value("url"),
    start: seconds("start_seconds"),
    end: seconds("end_seconds"),
    // The row shows the name or the domain; the player shows the same text.
    name: row.querySelector(".audio-name")?.textContent?.trim() || value("name") || null,
    kind: (value("kind") === "reference" ? "reference" : "backing") as AudioKind,
    domain: row.querySelector(".audio-source")?.textContent?.trim() ?? "",
    loop: value("loop") === "true",
  }
}

/** Wires `container` to the audio rows of `#audio-section`; returns the cleanup. */
export function bindAudioPreview(container: HTMLElement, deps: AudioPreviewDeps = {}): () => void {
  const section = container.closest<HTMLElement>("#audio-section") ?? container.parentElement
  if (!section) return () => undefined

  const controller = new AudioController({adapter: deps.adapter ?? htmlAudioAdapter})
  // The row already holds the saved loop setting: the preview shows no second one.
  const locked = parseLockedTools(container.dataset.lockedTools)
  const view = createAudioView(controller, container, {
    prefix: AUDIO_PREVIEW_PREFIX,
    loop: false,
    waveform: deps.waveform,
    locked,
  })
  view.heading.hidden = true

  let selected: string | null = null
  container.hidden = true

  const buttons = () => Array.from(section.querySelectorAll<HTMLElement>("[data-audio-preview-key]"))
  const mark = () => {
    for (const b of buttons()) {
      b.setAttribute("aria-expanded", String(!container.hidden && b.dataset.audioPreviewKey === selected))
    }
  }

  const close = () => {
    controller.stop()
    view.setItems([])
    container.hidden = true
    selected = null
    mark()
  }

  const open = (row: HTMLElement) => {
    const item = readAudio(row)
    selected = item.key
    container.hidden = false
    // No list: the editor rows are the list. `setItems` shows the player root.
    view.setItems([item])
    view.el.querySelector<HTMLElement>(".practice-audio-list")!.hidden = true
    controller.select(item, {play: true})
    mark()
  }

  // Adding audio is Pro (069, R-08): "Add", and the type toggle and loop chip of each row, carry
  // the Pro tag and explain instead of acting. Play and remove stay. The server re-renders these
  // controls without the tag, so the tags are put back on every change of the section.
  const audioLocked = isLocked(locked, CONTROL_CAPABILITY["audio-add"])
  const proControls = () =>
    Array.from(section.querySelectorAll<HTMLElement>("#add-audio, .audio-row button[id^='audio-kind-'], .audio-row button[id^='audio-loop-']"))
  const tagLocked = () => {
    if (!audioLocked) return
    for (const control of proControls()) {
      const id = `${control.id}-pro-tag`
      if (!document.getElementById(id)) control.append(" ", proTag(id))
    }
  }

  const onLockedActivate = (event: Event) => {
    if (!audioLocked) return
    const target = event.target instanceof Element ? event.target : null
    const control = target?.closest<HTMLElement>("#add-audio, .audio-row button[id^='audio-kind-'], .audio-row button[id^='audio-loop-']")
    if (!control || !section.contains(control)) return
    event.preventDefault()
    event.stopPropagation()
    openExplanation(control, CONTROL_CAPABILITY["audio-add"])
  }

  // Enter in a field of the add form submits it: refused the same way, before LiveView sees it.
  const onLockedSubmit = (event: Event) => {
    if (!audioLocked || !(event.target instanceof HTMLFormElement) || event.target.id !== "audio-form") return
    event.preventDefault()
    event.stopPropagation()
    openExplanation(section.querySelector<HTMLElement>("#add-audio") ?? section, CONTROL_CAPABILITY["audio-add"])
  }

  // A removed or changed row closes the preview; a loop toggle follows into the player.
  const sync = () => {
    if (selected === null) return mark()
    const row = section.querySelector<HTMLElement>(`#audio-row-${CSS.escape(selected)}`)
    if (!row) return close()
    const now = readAudio(row)
    const playing = controller.state.item
    if (playing && (playing.url !== now.url || playing.start !== now.start || playing.end !== now.end)) {
      return close()
    }
    if (controller.state.loop !== now.loop) controller.setLoop(now.loop)
    mark()
  }

  const onClick = (event: Event) => {
    const target = event.target instanceof Element ? event.target : null
    const button = target?.closest<HTMLElement>("[data-audio-preview-key]")
    if (!button || !section.contains(button)) return
    const key = button.dataset.audioPreviewKey ?? ""
    if (!container.hidden && key === selected) return close()
    const row = document.getElementById(`audio-row-${key}`)
    if (row) open(row)
  }

  const observer = new MutationObserver(records => {
    // The preview's own DOM changes (player) must not re-trigger a sync.
    if (records.every(r => container.contains(r.target))) return
    tagLocked()
    sync()
  })
  observer.observe(section, {childList: true, subtree: true, attributes: true, attributeFilter: ["value"]})
  section.addEventListener("click", onClick)
  // Capture: the explanation runs before LiveView's own handlers for the same click or submit.
  section.addEventListener("click", onLockedActivate, true)
  document.addEventListener("submit", onLockedSubmit, true)
  tagLocked()
  mark()

  return () => {
    section.removeEventListener("click", onClick)
    section.removeEventListener("click", onLockedActivate, true)
    document.removeEventListener("submit", onLockedSubmit, true)
    observer.disconnect()
    controller.stop()
  }
}

export const AudioPreview = {
  mounted(this: {el: HTMLElement; cleanup?: () => void}) {
    this.cleanup = bindAudioPreview(this.el)
  },
  destroyed(this: {cleanup?: () => void}) {
    this.cleanup?.()
  },
}
