// The "Videos" section of the practice screen (contracts/ui-clip-player.md § 1): the clip
// picker and the shared player of the block in focus. It owns its DOM and is never re-created
// by the engine's `render()`, so timer ticks never reload the platform iframe (R-07).
// Nothing here reaches the server (FR-017) and no failure here may reach the timer (FR-010).

import {t} from "../i18n/catalog"
import {ClipController, type AdapterFactory} from "../clip_player/controller"
import {clipLength, formatClipTime, type Clip} from "../clip_player/clip_model"
import {youtubeAdapter} from "../clip_player/youtube_adapter"
import {createClipPlayerView} from "../clip_player/view"
import type {Clock} from "./timer"
import type {PracticeBlock} from "./session"

export type MaterialDeps = {
  adapter?: AdapterFactory
  clock?: Clock
  online?: () => boolean
}

function el<K extends keyof HTMLElementTagNameMap>(
  tag: K,
  attrs: Record<string, string> = {},
  text?: string,
): HTMLElementTagNameMap[K] {
  const node = document.createElement(tag)
  for (const [name, value] of Object.entries(attrs)) node.setAttribute(name, value)
  if (text !== undefined) node.textContent = text
  return node
}

const interval = (clip: Clip) => `${formatClipTime(clip.start)}–${formatClipTime(clip.end)}`

export class Material {
  readonly el: HTMLElement
  private readonly controller: ClipController
  private readonly picker: HTMLElement
  private block: PracticeBlock | null = null
  private buttons = new Map<string, HTMLButtonElement>()
  private readonly playbackListeners = new Set<(playing: boolean) => void>()
  private playing = false

  constructor(deps: MaterialDeps = {}) {
    this.el = el("section", {
      id: "practice-material",
      class: "card clip-material",
      "aria-labelledby": "practice-material-heading",
      hidden: "",
    })
    this.picker = el("ol", {id: "practice-clips", class: "clip-picker"})
    this.el.append(el("h2", {id: "practice-material-heading"}, t("clip_player.material.heading")), this.picker)

    const host = el("div")
    this.controller = new ClipController(host, {
      adapter: deps.adapter ?? youtubeAdapter,
      clock: deps.clock,
      online: deps.online,
      context: "session",
    })
    const view = createClipPlayerView("practice-player", this.controller, this.el, {layout: "design"})
    view.frame.append(host)

    const render = this.controller.onChange
    this.controller.onChange = state => {
      render?.(state)
      this.markSelected(state.clip?.key ?? null)
      this.setPlaying(state.status === "playing")
    }
  }

  /** Reports whether a clip is really playing (never `cued`, loading or failed); returns the unsubscribe. */
  onPlayback(cb: (playing: boolean) => void): () => void {
    this.playbackListeners.add(cb)
    return () => void this.playbackListeners.delete(cb)
  }

  private setPlaying(playing: boolean): void {
    if (this.playing === playing) return
    this.playing = playing
    for (const cb of this.playbackListeners) {
      try {
        cb(playing)
      } catch {
        /* a listener must not break the player */
      }
    }
  }

  /** Shows the block's clips with the first cued, or hides the section when it has none. */
  focus(block: PracticeBlock | undefined): void {
    this.guard(() => this.show(block))
  }

  private show(block: PracticeBlock | undefined): void {
    if (!block || block.clips.length === 0) return this.hide()
    // A re-render with the same block must not touch the player.
    if (this.block?.id === block.id && !this.el.hidden) return
    this.block = block

    this.controller.stop()
    this.controller.resetForBlock()
    this.buildPicker(block.clips)
    this.el.hidden = false
    this.start(block.clips[0]!, false)
  }

  hide(): void {
    this.block = null
    this.el.hidden = true
    this.guard(() => this.controller.stop())
    this.setPlaying(false)
  }

  pause(): void {
    this.guard(() => this.controller.pause())
  }

  destroy(): void {
    this.hide()
  }

  private start(clip: Clip, play: boolean): void {
    this.guard(() => this.controller.select(clip, {play}))
  }

  // A failure of the player must never break the session around it (FR-010).
  private guard(action: () => void): void {
    try {
      action()
    } catch {
      /* the controller reports failures through its own state */
    }
  }

  private buildPicker(clips: Clip[]): void {
    this.buttons.clear()
    const items = clips.map(clip => {
      const length = formatClipTime(clipLength(clip, null))
      const button = el("button", {
        type: "button",
        id: `practice-clip-${clip.key}`,
        class: "clip-pick",
      })
      button.append(
        el("span", {class: "clip-pick-name"}, clip.name),
        el("span", {class: "clip-pick-interval"}, interval(clip)),
        el("span", {class: "clip-pick-duration"}, length),
      )
      button.addEventListener("click", () => {
        if (this.controller.state.clip?.key !== clip.key) this.start(clip, true)
      })
      this.buttons.set(clip.key, button)
      const item = el("li")
      item.append(button)
      return item
    })
    this.picker.replaceChildren(...items)
  }

  private markSelected(key: string | null): void {
    for (const [clipKey, button] of this.buttons) {
      const selected = clipKey === key
      const badge = button.querySelector(".clip-pick-selected")
      if (selected) {
        button.setAttribute("aria-current", "true")
        if (!badge) button.append(el("span", {class: "clip-pick-selected"}, t("clip_player.selected")))
      } else {
        button.removeAttribute("aria-current")
        badge?.remove()
      }
    }
  }
}
