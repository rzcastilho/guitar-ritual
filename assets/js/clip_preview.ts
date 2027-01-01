// Editor preview of a clip (R-13, #52): client-only, reads the draft rows from the DOM.
// The container is `phx-update="ignore"` and holds plain buttons without names, so the
// exercise form never sees the player and `isDirty()` stays false. The player is opened on
// demand from a clip's thumbnail: opening the editor shows only the clip rows and makes no
// request to the video platform.

import type {Clip} from "./clip_player/clip_model"
import {ClipController, type AdapterFactory} from "./clip_player/controller"
import {createClipPlayerView} from "./clip_player/view"
import {parseLockedTools} from "./pro_tools"
import {youtubeAdapter} from "./clip_player/youtube_adapter"

export const PREVIEW_PREFIX = "clip-preview-player"

/** The value a read-only row (template material) carries in `data-*` instead of hidden inputs. */
export function readOnlyValue(row: HTMLElement, key: string): string {
  const camel = key.replace(/_(\w)/g, (_m, c: string) => c.toUpperCase())
  return row.dataset[camel] ?? ""
}

export type ClipPreviewDeps = {adapter?: AdapterFactory}

/**
 * The draft clip of `row` as it is now, including an unsaved loop toggle. Start and end may be
 * empty (#70); the name shown is the row's own (name, video title or "Clip n").
 */
export function readClip(row: HTMLElement): Clip {
  const value = (key: string) =>
    row.querySelector<HTMLInputElement>(`input[name$="[${key}]"]`)?.value ?? readOnlyValue(row, key)
  const seconds = (key: string) => (value(key) === "" ? null : Number(value(key)))
  const shown = row.querySelector(".clip-name")?.textContent?.trim() ?? ""
  return {
    key: row.id.replace(/^clip-row-/, ""),
    videoId: value("video_id"),
    start: seconds("start_seconds"),
    end: seconds("end_seconds"),
    name: shown || value("name"),
    loop: value("loop") === "true",
  }
}

const signature = (clips: Clip[]) =>
  JSON.stringify(clips.map(c => [c.key, c.videoId, c.start, c.end, c.name]))

/** Wires `container` to the clip rows of `#clips-section`; returns the cleanup. */
export function bindClipPreview(container: HTMLElement, deps: ClipPreviewDeps = {}): () => void {
  const section = container.closest<HTMLElement>("#clips-section") ?? container.parentElement
  if (!section) return () => undefined

  const host = document.createElement("div")
  const controller = new ClipController(host, {
    adapter: deps.adapter ?? youtubeAdapter,
    context: "preview",
  })
  // The row already holds the saved "Repetir trecho" setting: the preview shows no second one.
  const view = createClipPlayerView(PREVIEW_PREFIX, controller, container, {layout: "design", loop: false, locked: parseLockedTools(container.dataset.lockedTools)})
  view.frame.append(host)

  let selected: string | null = null
  container.hidden = true

  const thumbs = () => Array.from(section.querySelectorAll<HTMLElement>("[data-preview-key]"))
  const mark = () => {
    for (const thumb of thumbs()) {
      thumb.setAttribute("aria-expanded", String(!container.hidden && thumb.dataset.previewKey === selected))
    }
  }

  const close = () => {
    controller.stop()
    container.hidden = true
    selected = null
    mark()
  }

  const open = (row: HTMLElement) => {
    const clip = readClip(row)
    selected = clip.key
    container.hidden = false
    controller.select(clip, {play: true})
    mark()
  }

  // A removed or changed row closes the preview; a re-rendered row keeps its pressed state.
  const sync = () => {
    if (selected === null) return mark()
    const row = section.querySelector<HTMLElement>(`#clip-row-${CSS.escape(selected)}`)
    if (!row) return close()
    const now = readClip(row)
    const playing = controller.state.clip
    if (playing && (playing.videoId !== now.videoId || playing.start !== now.start || playing.end !== now.end)) {
      return close()
    }
    mark()
  }

  const onClick = (event: Event) => {
    const target = event.target instanceof Element ? event.target : null
    const thumb = target?.closest<HTMLElement>("[data-preview-key]")
    if (!thumb || !section.contains(thumb)) return
    const key = thumb.dataset.previewKey ?? ""
    if (!container.hidden && key === selected) return close()
    const row = document.getElementById(`clip-row-${key}`)
    if (row) open(row)
  }

  const observer = new MutationObserver(records => {
    // The preview's own DOM changes (player) must not re-trigger a sync.
    if (records.every(r => container.contains(r.target))) return
    sync()
  })
  observer.observe(section, {childList: true, subtree: true})
  section.addEventListener("click", onClick)
  mark()

  return () => {
    section.removeEventListener("click", onClick)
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
