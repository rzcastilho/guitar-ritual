// Editor preview of an audio item (#70, mirrors `clip_preview.ts`): client-only, reads the
// draft row from the DOM. The container is `phx-update="ignore"` and holds plain buttons without
// names, so the exercise form never sees the player and `isDirty()` stays false. Opening the
// editor requests nothing; the player is opened from a row's play button.

import {readOnlyValue} from "./clip_preview"
import type {AudioItem, AudioKind} from "./audio_player/audio_model"
import {AudioController, type AudioAdapterFactory} from "./audio_player/controller"
import {htmlAudioAdapter} from "./audio_player/html_audio_adapter"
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
  const view = createAudioView(controller, container, {
    prefix: AUDIO_PREVIEW_PREFIX,
    loop: false,
    waveform: deps.waveform,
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
    sync()
  })
  observer.observe(section, {childList: true, subtree: true, attributes: true, attributeFilter: ["value"]})
  section.addEventListener("click", onClick)
  mark()

  return () => {
    section.removeEventListener("click", onClick)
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
