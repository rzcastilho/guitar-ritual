// Editor preview of a clip (R-10, R-11): client-only, reads the draft from the DOM.
// The container is `phx-update="ignore"` and holds plain buttons without names, so the
// exercise form never sees the player and `isDirty()` stays false.

import type {Clip} from "./clip_player/clip_model"
import {ClipController, type AdapterFactory} from "./clip_player/controller"
import {createClipPlayerView} from "./clip_player/view"
import {youtubeAdapter} from "./clip_player/youtube_adapter"

export const PREVIEW_PREFIX = "clip-preview-player"

export type ClipPreviewDeps = {adapter?: AdapterFactory}

/** The draft clip of `row` as it is now, including an unsaved loop toggle. */
export function readClip(row: HTMLElement): Clip {
  const value = (key: string) =>
    row.querySelector<HTMLInputElement>(`input[name$="[${key}]"]`)?.value ?? ""
  const toggle = row.querySelector<HTMLInputElement>('input[type="checkbox"][name$="[loop]"]')
  return {
    key: row.id.replace(/^clip-row-/, ""),
    videoId: value("video_id"),
    start: Number(value("start_seconds")),
    end: Number(value("end_seconds")),
    name: value("name"),
    loop: toggle ? toggle.checked : value("loop") === "true",
  }
}

/** Wires `container` to the preview buttons of `#clips-section`; returns the cleanup. */
export function bindClipPreview(container: HTMLElement, deps: ClipPreviewDeps = {}): () => void {
  const section = container.closest<HTMLElement>("#clips-section") ?? container.parentElement
  if (!section) return () => undefined

  let controller: ClipController | null = null
  let previewed: string | null = null

  const ensure = (): ClipController => {
    if (controller) return controller
    const host = document.createElement("div")
    controller = new ClipController(host, {
      adapter: deps.adapter ?? youtubeAdapter,
      context: "preview",
    })
    const view = createClipPlayerView(PREVIEW_PREFIX, controller, container)
    view.frame.append(host)
    return controller
  }

  const close = () => {
    controller?.stop()
    container.hidden = true
    previewed = null
  }

  const onClick = (event: Event) => {
    const target = event.target instanceof Element ? event.target : null
    const button = target?.closest<HTMLElement>("[data-clip-preview]")
    if (!button || !section.contains(button)) return
    const row = button.closest<HTMLElement>(".clip-row")
    if (!row) return
    const clip = readClip(row)
    previewed = row.id
    container.hidden = false
    ensure().select(clip, {play: true})
  }

  const observer = new MutationObserver(() => {
    if (previewed && !document.getElementById(previewed)) close()
  })
  observer.observe(section, {childList: true, subtree: true})
  section.addEventListener("click", onClick)

  return () => {
    section.removeEventListener("click", onClick)
    observer.disconnect()
    controller?.stop()
    controller = null
  }
}

export const ClipPreview = {
  mounted(this: {el: HTMLElement; cleanup?: () => void}) {
    this.cleanup = bindClipPreview(this.el)
  },
  destroyed(this: {cleanup?: () => void}) {
    this.cleanup?.()
  },
}
