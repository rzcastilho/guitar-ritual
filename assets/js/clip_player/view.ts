// DOM of the clip player (contracts/ui-clip-player.md § 2), driven by `PlaybackState`.
// Clip names are untrusted: only `textContent`. No form controls other than plain buttons.

import {onLanguageChanged, t} from "../i18n/catalog"
import {formatSpeed} from "../i18n/format"
import type {ClipController, PlaybackState} from "./controller"
import {CONTROL_CAPABILITY, isLocked, openExplanation, proTag, type Capability} from "../pro_tools"
import {SPEEDS, clipLength, elapsed, formatClipTime, watchUrl, type Status} from "./clip_model"

/** "0,5×" in pt-BR, "0.5×" in en: the one speed formatter. */
const speedOption = formatSpeed

export type ClipPlayerOptions = {
  /** `design`: the editor preview layout (media button over the video, elapsed/progress/length). */
  layout?: "default" | "design"
  /** `false` leaves the loop button out (the editor preview: the clip row holds that setting). */
  loop?: boolean
  /** The Pro tools this account lacks (069): a locked speed control stays, marked Pro, and explains itself. */
  locked?: ReadonlySet<Capability>
}

export type ClipPlayerView = {
  /** The `#P` element, ready to be inserted. */
  el: HTMLElement
  /** The element the platform player mounts into (`#P-frame`). */
  frame: HTMLElement
  render(state: PlaybackState): void
  /** Stops following language changes (also done once the element leaves the document). */
  destroy(): void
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

function button(id: string, label: string): HTMLButtonElement {
  return el("button", {type: "button", id}, label)
}

const speedKey = (rate: number) => String(rate)

function setDisabled(node: HTMLElement, disabled: boolean): void {
  if (disabled) node.setAttribute("aria-disabled", "true")
  else node.removeAttribute("aria-disabled")
}

/** Builds the player for `controller` under the id prefix `prefix` and keeps it in sync. */
export function createClipPlayerView(
  prefix: string,
  controller: ClipController,
  parent?: HTMLElement,
  options: ClipPlayerOptions = {},
): ClipPlayerView {
  const design = options.layout === "design"
  const id = (suffix: string) => `${prefix}-${suffix}`

  const root = el("div", {
    id: prefix,
    class: design ? "clip-player clip-player-design" : "clip-player",
    "data-status": "idle",
  })

  const video = el("div", {id: id("video"), class: "clip-player-video fm-media", "aria-busy": "true"})
  const frame = el("div", {id: id("frame")})
  const loading = el("p", {id: id("loading"), class: "clip-player-loading", tabindex: "-1"}, t("clip_player.loading"))
  const failure = el("div", {id: id("failure"), class: "clip-failure", hidden: ""})
  const failureIcon = document.createElementNS("http://www.w3.org/2000/svg", "svg")
  failureIcon.setAttribute("class", "clip-failure-icon")
  failureIcon.setAttribute("viewBox", "0 0 24 24")
  failureIcon.setAttribute("aria-hidden", "true")
  failureIcon.setAttribute("fill", "none")
  failureIcon.setAttribute("stroke", "currentColor")
  failureIcon.setAttribute("stroke-width", "2")
  failureIcon.innerHTML = '<circle cx="12" cy="12" r="9"/><path d="M12 7v6M12 16.5v.5"/>'
  const failureTitle = el(
    "p",
    {id: id("failure-title"), class: "clip-failure-title", tabindex: "-1"},
    t("media.video.unavailable.title"),
  )
  const failureText = el("p", {id: id("failure-text"), class: "clip-failure-text"})
  const retry = button(id("retry"), t("clip_player.retry"))
  retry.className = "secondary-button button-compact"
  const openYoutube = el("a", {
    id: id("open-youtube"),
    class: "clip-failure-link",
    target: "_blank",
    rel: "noopener noreferrer",
  })
  openYoutube.append(
    t("media.video.open_on_youtube"),
    el("span", {class: "sr-only"}, t("clip_player.open_new_tab_hint")),
  )
  failure.append(failureIcon, failureTitle, failureText, retry, openYoutube)
  video.append(frame, loading, failure)

  const title = el("p", {id: id("title"), class: "clip-player-title"})
  const position = el("p", {id: id("position"), class: "fm-numeral"})
  const elapsedEl = el("span", {id: id("elapsed"), class: "fm-numeral", "aria-label": t("editor.preview.elapsed_label")})
  const lengthEl = el("span", {id: id("length"), class: "fm-numeral text-tertiary", "aria-label": t("editor.preview.length_label")})
  const progress = el("progress", {
    id: id("progress"),
    max: "0",
    value: "0",
    "aria-label": t("clip_player.progress_label"),
  })

  const play = button(id("play"), t("clip_player.play"))
  const restart = button(id("restart"), t("clip_player.restart"))
  const loop = button(id("loop"), t("clip_player.loop"))
  loop.setAttribute("aria-pressed", "false")
  // The design layout's play button is an icon over the video; its text stays as a screen-reader label.
  const playIcon = el("span", {class: "hero-play", "aria-hidden": "true"})
  const playLabelEl = el("span", {class: "sr-only"}, t("clip_player.play"))
  if (design) {
    play.className = "clip-media-button"
    play.replaceChildren(playIcon, playLabelEl)
  }
  // Before the first play the poster covers the embed's own play button (019 R-17).
  const poster = el("div", {class: "clip-player-poster", "aria-hidden": "true"})
  for (const b of [restart, loop]) b.className = "outline-button button-compact"

  // The label sits outside the segmented group (#52), so the group holds only the options.
  const speeds = el("div", {
    role: "group",
    id: id("speeds"),
    class: "clip-player-speeds",
    "aria-labelledby": id("speeds-label"),
  })
  const speedOptions = el("div", {class: "segmented segmented-pill"})
  const speedsLabel = el("span", {id: id("speeds-label"), class: "clip-player-speeds-label"}, t("clip_player.speed.label"))
  speeds.append(speedsLabel, speedOptions)
  // Locked (069): the group stays, marked Pro; 1× stays selected and every other option explains the tool.
  const speedLocked = options.locked !== undefined && isLocked(options.locked, CONTROL_CAPABILITY["clip-speed"])
  const proTagId = id("pro-tag")
  if (speedLocked) {
    speeds.setAttribute("data-pro-locked", "true")
    speeds.setAttribute("data-pro-row", "")
    speeds.setAttribute("aria-describedby", proTagId)
    speeds.append(proTag(proTagId))
  }
  const speedButtons = new Map<number, HTMLButtonElement>()
  for (const rate of SPEEDS) {
    const b = button(id(`speed-${speedKey(rate)}`), speedOption(rate))
    b.className = "segmented-option"
    b.setAttribute("aria-pressed", "false")
    speedButtons.set(rate, b)
    speedOptions.append(b)
  }

  const open = el("a", {
    id: id("open"),
    class: "external-link",
    target: "_blank",
    rel: "noopener noreferrer",
  })
  open.append(
    t("clip_player.open"),
    el("span", {class: "hero-arrow-top-right-on-square", "aria-hidden": "true"}),
    el("span", {class: "sr-only"}, t("clip_player.open_new_tab_hint")),
  )
  const status = el("p", {id: id("status"), role: "status", "aria-live": "polite", class: "sr-only"})

  const controls = el("div", {class: "clip-player-controls"})
  if (design) {
    // The name and the media button sit over the 16:9 area; the bar spans only the clip.
    video.append(poster, title, play)
    const bar = el("div", {class: "clip-player-bar"})
    bar.append(elapsedEl, progress, lengthEl)
    controls.append(restart, ...(options.loop === false ? [] : [loop]), speeds, open)
    root.append(video, bar, controls, status)
  } else {
    controls.append(play, restart, loop, speeds, open)
    root.append(video, title, position, progress, controls, status)
  }
  parent?.append(root)

  // Buttons stay in the tab order while disabled: `aria-disabled` + ignoring the click.
  const guarded = (node: HTMLElement, action: () => void) =>
    node.addEventListener("click", () => {
      if (node.getAttribute("aria-disabled") !== "true") action()
    })

  guarded(play, () => controller.togglePlay())
  guarded(restart, () => controller.backToStart())
  guarded(loop, () => {
    controller.setLoop(!controller.state.loop)
    announce(t(controller.state.loop ? "clip_player.status.loop_on" : "clip_player.status.loop_off"))
  })
  for (const [rate, b] of speedButtons) {
    guarded(b, () => {
      if (speedLocked && rate !== 1) return openExplanation(b, CONTROL_CAPABILITY["clip-speed"])
      controller.setRate(rate)
      announce(t("clip_player.status.speed", {speed: rate}))
    })
  }
  retry.addEventListener("click", () => {
    controller.retry()
    // The failure box disappears: keep keyboard focus inside the video area.
    loading.focus()
  })
  open.addEventListener("click", () => controller.pause())

  function announce(message: string): void {
    status.textContent = message
  }

  let previous: PlaybackState | null = null

  function announceChange(state: PlaybackState): void {
    if (state.clip && state.clip.key !== previous?.clip?.key) {
      announce(t("clip_player.status.selected", {name: state.clip.name}))
    } else if (state.status !== previous?.status) {
      if (state.status === "playing") announce(t("clip_player.status.playing"))
      else if (state.status === "paused") announce(t("clip_player.status.paused"))
      else if (state.status === "finished") announce(t("clip_player.status.finished"))
      else if (state.status === "failed" && state.failure)
        announce(`${t("media.video.unavailable.title")} ${t(`media.video.reason.${state.failure}`)}`)
    }
  }

  function playLabel(s: Status): string {
    if (s === "playing") return t("clip_player.pause")
    if (s === "finished") return t("clip_player.play_again")
    return t("clip_player.play")
  }

  function render(state: PlaybackState): void {
    const {clip} = state
    const busy = state.status === "loading"
    const failed = state.status === "failed"
    const inactive = busy || failed || !clip || state.status === "idle"

    root.dataset.status = state.status
    video.setAttribute("aria-busy", String(busy))
    loading.hidden = !busy
    failure.hidden = !failed
    retry.hidden = state.failure !== "load"
    if (failed && state.failure) {
      failureTitle.textContent = t("media.video.unavailable.title")
      failureText.textContent = t(`media.video.reason.${state.failure}`)
    }

    title.textContent = clip?.name ?? ""
    if (clip) {
      // Without an end the length is the video's, unknown ("–") until the player reports it.
      const length = clipLength(clip, state.duration)
      const lengthText = length === null ? "–" : formatClipTime(length)
      const text = t("clip_player.position", {
        elapsed: formatClipTime(elapsed(state.position, clip, state.duration)),
        length: lengthText,
      })
      position.textContent = text
      elapsedEl.textContent = formatClipTime(elapsed(state.position, clip, state.duration))
      lengthEl.textContent = lengthText
      progress.setAttribute("max", String(length ?? 0))
      progress.setAttribute("value", String(elapsed(state.position, clip, state.duration)))
      progress.setAttribute("aria-valuetext", text)
      const url = watchUrl(clip.videoId, clip.start)
      for (const link of [open, openYoutube]) {
        if (url) link.setAttribute("href", url)
        else link.removeAttribute("href")
      }
      openYoutube.hidden = !url
    }

    if (design) {
      playLabelEl.textContent = playLabel(state.status)
      playIcon.className = state.status === "playing" ? "hero-pause" : "hero-play"
      poster.hidden = !["idle", "loading", "ready"].includes(state.status)
    } else {
      play.textContent = playLabel(state.status)
    }
    // A cued clip (idle with a clip) can be played: that is what loads the platform player.
    setDisabled(play, busy || failed || !clip)
    for (const b of [restart, loop]) setDisabled(b, inactive)
    loop.setAttribute("aria-pressed", String(state.loop))

    for (const [rate, b] of speedButtons) {
      const offered = state.availableRates.some(r => r === rate)
      b.setAttribute("aria-pressed", String(state.rate === rate))
      setDisabled(b, inactive || !offered)
      b.textContent = speedOption(rate)
      if (!offered && !failed) {
        b.append(" ", el("span", {class: "sr-only"}, t("clip_player.speed.unavailable")))
      }
    }

    announceChange(state)
    previous = state
  }

  // Static labels; the state-driven ones are redrawn by `render` from the controller's state.
  function relabel(): void {
    loading.textContent = t("clip_player.loading")
    retry.textContent = t("clip_player.retry")
    openYoutube.replaceChildren(
      t("media.video.open_on_youtube"),
      el("span", {class: "sr-only"}, t("clip_player.open_new_tab_hint")),
    )
    elapsedEl.setAttribute("aria-label", t("editor.preview.elapsed_label"))
    lengthEl.setAttribute("aria-label", t("editor.preview.length_label"))
    progress.setAttribute("aria-label", t("clip_player.progress_label"))
    restart.textContent = t("clip_player.restart")
    loop.textContent = t("clip_player.loop")
    speedsLabel.textContent = t("clip_player.speed.label")
    open.replaceChildren(
      t("clip_player.open"),
      el("span", {class: "hero-arrow-top-right-on-square", "aria-hidden": "true"}),
      el("span", {class: "sr-only"}, t("clip_player.open_new_tab_hint")),
    )
    render(controller.state)
  }

  let wasConnected = false
  const off = onLanguageChanged(() => {
    // Nobody tears the view down explicitly in every host: leaving the document ends it.
    if (root.isConnected) wasConnected = true
    else if (wasConnected) return destroy()
    relabel()
  })
  function destroy(): void {
    off()
  }

  controller.onChange = render
  render(controller.state)
  return {el: root, frame, render, destroy}
}
