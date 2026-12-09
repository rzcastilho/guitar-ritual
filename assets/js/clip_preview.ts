// Editor preview of a clip (R-13): client-only, reads the draft rows from the DOM.
// The container is `phx-update="ignore"` and holds plain buttons without names, so the
// exercise form never sees the player and `isDirty()` stays false. Opening the editor makes
// no request to the video platform: the first clip is only cued, and the platform player is
// created on the first play or pick.

import type {Clip} from "./clip_player/clip_model"
import {formatClipTime} from "./clip_player/clip_model"
import {ClipController, type AdapterFactory} from "./clip_player/controller"
import {createClipPlayerView} from "./clip_player/view"
import {youtubeAdapter} from "./clip_player/youtube_adapter"
import {t} from "./i18n/catalog"

export const PREVIEW_PREFIX = "clip-preview-player"

export type ClipPreviewDeps = {adapter?: AdapterFactory}

/** The draft clip of `row` as it is now, including an unsaved loop toggle. */
export function readClip(row: HTMLElement): Clip {
  const value = (key: string) =>
    row.querySelector<HTMLInputElement>(`input[name$="[${key}]"]`)?.value ?? ""
  return {
    key: row.id.replace(/^clip-row-/, ""),
    videoId: value("video_id"),
    start: Number(value("start_seconds")),
    end: Number(value("end_seconds")),
    name: value("name"),
    loop: value("loop") === "true",
  }
}

const signature = (clips: Clip[]) =>
  JSON.stringify(clips.map(c => [c.key, c.videoId, c.start, c.end, c.name]))

/** Wires `container` to the clip rows of `#clips-section`; returns the cleanup. */
export function bindClipPreview(container: HTMLElement, deps: ClipPreviewDeps = {}): () => void {
  const section = container.closest<HTMLElement>("#clips-section") ?? container.parentElement
  if (!section) return () => undefined

  const selector = document.createElement("div")
  selector.id = "clip-preview-selector"
  selector.setAttribute("role", "group")
  selector.setAttribute("aria-label", t("editor.preview.clips"))

  const host = document.createElement("div")
  const controller = new ClipController(host, {
    adapter: deps.adapter ?? youtubeAdapter,
    context: "preview",
  })
  const view = createClipPlayerView(PREVIEW_PREFIX, controller, container, {layout: "design"})
  view.frame.append(host)

  let clips: Clip[] = []
  let selected: string | null = null
  let shown = ""

  const mark = () => {
    for (const b of selector.querySelectorAll<HTMLElement>("button[data-clip-key]")) {
      b.setAttribute("aria-pressed", String(b.dataset.clipKey === selected))
    }
  }

  const build = () => {
    // One clip is already named by its card, so the picker only exists with two or more.
    if (clips.length < 2) {
      selector.replaceChildren()
      selector.remove()
      return
    }
    if (!selector.isConnected) container.prepend(selector)
    selector.replaceChildren(
      ...clips.map(clip => {
        const b = document.createElement("button")
        b.type = "button"
        b.id = `clip-preview-pick-${clip.key}`
        b.dataset.clipKey = clip.key
        const name = document.createElement("span")
        name.textContent = clip.name
        const range = document.createElement("span")
        range.className = "clip-pick-range gr-numeral"
        range.textContent = `${formatClipTime(clip.start)} – ${formatClipTime(clip.end)}`
        b.append(name, range)
        return b
      }),
    )
    mark()
  }

  const sync = () => {
    const rows = Array.from(section.querySelectorAll<HTMLElement>("#clip-list .clip-row"))
    clips = rows.map(readClip)
    const first = clips[0]
    if (!first) {
      controller.stop()
      container.hidden = true
      selected = null
      shown = ""
      selector.replaceChildren()
      selector.remove()
      return
    }
    container.hidden = false
    if (!selected || !clips.some(c => c.key === selected)) {
      selected = first.key
      controller.stop()
      controller.cue(first)
    }
    const next = signature(clips)
    if (next !== shown) {
      shown = next
      build()
    }
    mark()
  }

  const onClick = (event: Event) => {
    const target = event.target instanceof Element ? event.target : null
    const pick = target?.closest<HTMLElement>("button[data-clip-key]")
    if (!pick || !selector.contains(pick)) return
    const row = document.getElementById(`clip-row-${pick.dataset.clipKey}`)
    if (!row) return
    selected = pick.dataset.clipKey ?? null
    mark()
    controller.select(readClip(row), {play: true})
  }

  const observer = new MutationObserver(records => {
    // The preview's own DOM changes (selector, player) must not re-trigger a sync.
    if (records.every(r => container.contains(r.target))) return
    sync()
  })
  observer.observe(section, {childList: true, subtree: true})
  selector.addEventListener("click", onClick)
  sync()

  return () => {
    selector.removeEventListener("click", onClick)
    observer.disconnect()
    controller.stop()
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
