// DOM of the session audio list and player (contracts/practice-audio.md § 3), driven by
// `AudioState`. Names and links are untrusted: names only through `textContent`, links only
// through `href` after the `https:` re-check (P12).

import {onLanguageChanged, t} from "../i18n/catalog"
import {formatSpeed} from "../i18n/format"
import {SPEEDS} from "../clip_player/clip_model"
import {CONTROL_CAPABILITY, isLocked, openExplanation, proTag, type Capability} from "../pro_tools"
import type {AudioController, AudioState} from "./controller"
import {
  displayName,
  elapsedIn,
  intervalLength,
  intervalText,
  positionText,
  safeUrl,
  startOf,
  type AudioItem,
  type AudioStatus,
} from "./audio_model"
import {drawWaveform, sharedPeaksLoader, type Peaks, type PeaksLoader} from "./waveform"

export type AudioViewOptions = {
  /** Prefix of every id (`practice-audio` in the session, another one in the editor preview). */
  prefix?: string
  /** `false` leaves the Loop button out (the editor preview: the audio row holds that setting). */
  loop?: boolean
  /** Peaks of a file, or `false` for no waveform (progress bar only). */
  waveform?: PeaksLoader | false
  /** The Pro tools this account lacks (069): a locked speed control stays, marked Pro, and explains itself. */
  locked?: ReadonlySet<Capability>
}

export type AudioView = {
  /** The `#practice-audio` element, ready to be inserted. */
  el: HTMLElement
  /** The heading shown above the list; the owner hides it when audio is the only material. */
  heading: HTMLElement
  /** Replaces the rows; the controller keeps the selection. */
  setItems(items: AudioItem[]): void
  render(state: AudioState): void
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

function setDisabled(node: HTMLElement, disabled: boolean): void {
  if (disabled) node.setAttribute("aria-disabled", "true")
  else node.removeAttribute("aria-disabled")
}

/** "0,5×" in pt-BR, "0.5×" in en, as in the clip player. */
const speedOption = formatSpeed

const speedKey = (rate: number) => String(rate).replace(".", "_")

export function createAudioView(
  controller: AudioController,
  parent?: HTMLElement,
  options: AudioViewOptions = {},
): AudioView {
  const prefix = options.prefix ?? "practice-audio"
  const id = (suffix: string) => `${prefix}-${suffix}`
  const peaksOf = options.waveform === undefined ? sharedPeaksLoader : options.waveform

  const root = el("div", {id: prefix, class: "practice-audio", hidden: ""})
  const heading = el("h3", {id: id("heading"), class: "practice-audio-heading"}, t("audio_player.heading"))
  const list = el("ol", {id: id("list"), class: "practice-audio-list"})

  const player = el("div", {id: id("player"), class: "practice-audio-player", "data-status": "cued"})
  const title = el("p", {id: id("title"), class: "practice-audio-title"})
  player.setAttribute("aria-labelledby", id("title"))

  const play = el("button", {type: "button", id: id("play"), class: "outline-button button-compact practice-audio-play"})
  play.setAttribute("aria-pressed", "false")
  const playLabel = el("span")
  const playName = el("span", {class: "sr-only"})
  play.append(playLabel, playName)
  const restart = el("button", {
    type: "button",
    id: id("restart"),
    class: "outline-button button-compact",
  }, t("audio_player.restart"))
  const loop = el("button", {
    type: "button",
    id: id("loop"),
    class: "outline-button button-compact",
    "aria-pressed": "false",
  }, t("audio_player.loop"))
  const position = el("p", {id: id("position"), class: "fm-numeral"})

  // Speed: the clip player's group and options (#70).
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
  const speedLocked = options.locked !== undefined && isLocked(options.locked, CONTROL_CAPABILITY["audio-speed"])
  const proTagId = id("pro-tag")
  if (speedLocked) {
    speeds.setAttribute("data-pro-locked", "true")
    speeds.setAttribute("data-pro-row", "")
    speeds.setAttribute("aria-describedby", proTagId)
    speeds.append(proTag(proTagId))
  }
  const speedButtons = new Map<number, HTMLButtonElement>()
  for (const rate of SPEEDS) {
    const b = el("button", {
      type: "button",
      id: id(`speed-${speedKey(rate)}`),
      class: "segmented-option",
      "aria-pressed": "false",
    }, speedOption(rate))
    speedButtons.set(rate, b)
    speedOptions.append(b)
  }

  // The waveform replaces the bar when the host allows reading the file (CORS); else the bar.
  const track = el("div", {class: "practice-audio-track"})
  const waveform = el("canvas", {id: id("waveform"), class: "practice-audio-waveform", "aria-hidden": "true", hidden: ""})
  const progress = el("progress", {
    id: id("progress"),
    class: "practice-audio-progress",
    max: "0",
    value: "0",
    "aria-label": t("audio_player.progress_label"),
  })
  track.append(waveform, progress)

  const failure = el("div", {id: id("failure"), class: "practice-audio-failure", role: "status", hidden: ""})
  const failureText = el("span", {class: "practice-audio-failure-text"}, t("audio_player.failure"))
  const open = el("a", {
    id: id("open"),
    class: "practice-audio-open outline-button button-compact",
    target: "_blank",
    rel: "noopener noreferrer",
  })
  open.append(t("audio_player.open"), el("span", {class: "sr-only"}, t("audio_player.open_new_tab_hint")))
  failure.append(failureText, open)

  const status = el("p", {id: id("status"), role: "status", "aria-live": "polite", class: "sr-only"})

  const controls = el("div", {class: "practice-audio-controls"})
  controls.append(play, restart, ...(options.loop === false ? [] : [loop]), speeds, position)
  player.append(title, track, controls, failure)
  root.append(heading, list, player, status)
  parent?.append(root)

  const rows = new Map<string, HTMLElement>()
  let items: AudioItem[] = []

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
      if (speedLocked && rate !== 1) return openExplanation(b, CONTROL_CAPABILITY["audio-speed"])
      controller.setRate(rate)
      announce(t("clip_player.status.speed", {speed: rate}))
    })
  }
  open.addEventListener("click", () => controller.pause())

  // Peaks are asked for only once the user plays an item (P1: no request before play).
  let peaksUrl: string | null = null
  let peaks: Peaks | null = null

  function wantPeaks(item: AudioItem, status: AudioStatus): void {
    if (!peaksOf || !["loading", "playing", "paused", "finished"].includes(status)) return
    const url = safeUrl(item.url)
    if (url === null || url === peaksUrl) return
    peaksUrl = url
    peaks = null
    peaksOf(url)
      .then(result => {
        if (peaksUrl !== url) return
        peaks = result
        drawTrack(controller.state)
      })
      .catch(() => undefined)
  }

  function drawTrack(state: AudioState): void {
    const {item} = state
    const show = item !== null && peaks !== null && state.duration !== null
    waveform.hidden = !show
    progress.hidden = show
    if (!item) return
    const length = intervalLength(item, state.duration)
    progress.setAttribute("max", String(length ?? 0))
    progress.setAttribute("value", String(elapsedIn(state.position, item, state.duration)))
    progress.setAttribute("aria-valuetext", positionText(state.position, item, state.duration))
    if (show) {
      try {
        drawWaveform(waveform, peaks!, {
          start: startOf(item),
          end: item.end,
          position: state.position,
          duration: state.duration,
        })
      } catch {
        /* a drawing failure only hides the waveform */
        waveform.hidden = true
        progress.hidden = false
      }
    }
  }

  function announce(message: string): void {
    status.textContent = message
  }

  function select(item: AudioItem): void {
    const state = controller.state
    // Selecting the current item again only matters to retry a failure.
    if (state.item?.key === item.key && state.status !== "failed") return
    controller.select(item, {play: true})
  }

  function setItems(next: AudioItem[]): void {
    items = next
    rows.clear()
    const nodes = items.map(item => {
      const button = el("button", {
        type: "button",
        id: id(`select-${item.key}`),
        class: "practice-audio-pick",
      })
      const meta = el("span", {class: "practice-audio-meta"})
      meta.append(
        el("span", {class: "practice-audio-type"}, t(`audio.kind.${item.kind}`)),
        el("span", {class: "practice-audio-interval"}, intervalText(item)),
      )
      const selected = el("span", {class: "practice-audio-selected", hidden: ""}, t("audio_player.selected"))
      button.append(
        el("span", {class: "hero-musical-note practice-audio-icon", "aria-hidden": "true"}),
        el("span", {class: "practice-audio-name"}, displayName(item)),
        meta,
        selected,
      )
      button.addEventListener("click", () => select(item))
      const row = el("li", {id: id(`item-${item.key}`), class: "practice-audio-item"})
      row.append(button)
      rows.set(item.key, row)
      return row
    })
    list.replaceChildren(...nodes)
    root.hidden = items.length === 0
  }

  function label(s: AudioStatus): string {
    if (s === "playing" || s === "loading") return t("audio_player.pause")
    if (s === "finished") return t("audio_player.play_again")
    return t("audio_player.play")
  }

  let previous: AudioState | null = null

  function announceChange(state: AudioState): void {
    const {item} = state
    if (!item) return
    if (item.key !== previous?.item?.key) {
      announce(t("audio_player.status.selected", {name: displayName(item), type: t(`audio.kind.${item.kind}`)}))
    } else if (state.status !== previous?.status) {
      if (state.status === "playing") announce(t("audio_player.status.playing"))
      else if (state.status === "paused") announce(t("audio_player.status.paused"))
      else if (state.status === "finished") announce(t("audio_player.status.finished"))
      else if (state.status === "failed") announce(t("audio_player.failure"))
    }
  }

  function render(state: AudioState): void {
    const {item} = state
    const busy = state.status === "loading"
    const failed = state.status === "failed"

    root.dataset.status = state.status
    player.dataset.status = state.status
    player.setAttribute("aria-busy", String(busy))
    for (const [key, row] of rows) {
      const current = item?.key === key
      const button = row.firstElementChild as HTMLElement
      if (current) button.setAttribute("aria-current", "true")
      else button.removeAttribute("aria-current")
      row.classList.toggle("is-selected", current)
      row.querySelector<HTMLElement>(".practice-audio-selected")!.hidden = !current
      row.querySelector<HTMLElement>(".practice-audio-meta")!.hidden = current && failed
    }

    player.hidden = !item
    failure.hidden = !failed
    if (item) {
      title.textContent = displayName(item)
      position.textContent = positionText(state.position, item, state.duration)
      const url = failed ? safeUrl(item.url) : null
      if (url) open.setAttribute("href", url)
      else open.removeAttribute("href")
      open.hidden = url === null
      playLabel.textContent = label(state.status)
      playName.textContent = ` ${displayName(item)}`
    }
    play.setAttribute("aria-pressed", String(state.status === "playing"))
    setDisabled(play, !item)
    setDisabled(restart, !item || !["playing", "paused", "finished"].includes(state.status))
    setDisabled(loop, !item || failed)
    loop.setAttribute("aria-pressed", String(state.loop))
    for (const [rate, b] of speedButtons) {
      b.setAttribute("aria-pressed", String(state.rate === rate))
      setDisabled(b, !item || failed)
    }
    if (item) wantPeaks(item, state.status)
    drawTrack(state)

    announceChange(state)
    previous = state
  }

  // Static labels and row texts; the state-driven ones are redrawn by `render`. Rows are patched in place.
  function relabel(): void {
    heading.textContent = t("audio_player.heading")
    restart.textContent = t("audio_player.restart")
    loop.textContent = t("audio_player.loop")
    speedsLabel.textContent = t("clip_player.speed.label")
    progress.setAttribute("aria-label", t("audio_player.progress_label"))
    failureText.textContent = t("audio_player.failure")
    open.replaceChildren(t("audio_player.open"), el("span", {class: "sr-only"}, t("audio_player.open_new_tab_hint")))
    for (const item of items) {
      const row = rows.get(item.key)
      if (!row) continue
      const type = row.querySelector<HTMLElement>(".practice-audio-type")
      if (type) type.textContent = t(`audio.kind.${item.kind}`)
      const interval = row.querySelector<HTMLElement>(".practice-audio-interval")
      if (interval) interval.textContent = intervalText(item)
      const selected = row.querySelector<HTMLElement>(".practice-audio-selected")
      if (selected) selected.textContent = t("audio_player.selected")
    }
    for (const [rate, b] of speedButtons) b.textContent = speedOption(rate)
    render(controller.state)
  }

  let wasConnected = false
  const off = onLanguageChanged(() => {
    // Hosts do not all tear the view down: leaving the document ends it.
    if (root.isConnected) wasConnected = true
    else if (wasConnected) return destroy()
    relabel()
  })
  function destroy(): void {
    off()
  }

  controller.onChange = render
  render(controller.state)
  return {el: root, heading, setItems, render, destroy}
}
