// DOM of the session audio list and player (contracts/practice-audio.md § 3), driven by
// `AudioState`. Names and links are untrusted: names only through `textContent`, links only
// through `href` after the `https:` re-check (P12).

import {t} from "../i18n/catalog"
import type {AudioController, AudioState} from "./controller"
import {displayName, intervalText, positionText, safeUrl, type AudioItem, type AudioStatus} from "./audio_model"

export type AudioView = {
  /** The `#practice-audio` element, ready to be inserted. */
  el: HTMLElement
  /** The heading shown above the list; the owner hides it when audio is the only material. */
  heading: HTMLElement
  /** Replaces the rows; the controller keeps the selection. */
  setItems(items: AudioItem[]): void
  render(state: AudioState): void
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

export function createAudioView(controller: AudioController, parent?: HTMLElement): AudioView {
  const root = el("div", {id: "practice-audio", class: "practice-audio", hidden: ""})
  const heading = el("h3", {id: "practice-audio-heading", class: "practice-audio-heading"}, t("audio_player.heading"))
  const list = el("ol", {id: "practice-audio-list", class: "practice-audio-list"})

  const player = el("div", {id: "practice-audio-player", class: "practice-audio-player", "data-status": "cued"})
  const title = el("p", {id: "practice-audio-title", class: "practice-audio-title"})
  player.setAttribute("aria-labelledby", "practice-audio-title")

  const play = el("button", {type: "button", id: "practice-audio-play", class: "outline-button button-compact practice-audio-play"})
  play.setAttribute("aria-pressed", "false")
  const playLabel = el("span")
  const playName = el("span", {class: "sr-only"})
  play.append(playLabel, playName)
  const restart = el("button", {
    type: "button",
    id: "practice-audio-restart",
    class: "outline-button button-compact",
  }, t("audio_player.restart"))
  const position = el("p", {id: "practice-audio-position", class: "fm-numeral"})

  const failure = el("div", {id: "practice-audio-failure", class: "practice-audio-failure", role: "status", hidden: ""})
  const failureText = el("span", {class: "practice-audio-failure-text"}, t("audio_player.failure"))
  const open = el("a", {
    id: "practice-audio-open",
    class: "practice-audio-open outline-button button-compact",
    target: "_blank",
    rel: "noopener noreferrer",
  })
  open.append(t("audio_player.open"), el("span", {class: "sr-only"}, t("audio_player.open_new_tab_hint")))
  failure.append(failureText, open)

  const status = el("p", {id: "practice-audio-status", role: "status", "aria-live": "polite", class: "sr-only"})

  const controls = el("div", {class: "practice-audio-controls"})
  controls.append(play, restart, position)
  player.append(title, controls, failure)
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
  open.addEventListener("click", () => controller.pause())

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
        id: `practice-audio-select-${item.key}`,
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
      const row = el("li", {id: `practice-audio-item-${item.key}`, class: "practice-audio-item"})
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

    announceChange(state)
    previous = state
  }

  controller.onChange = render
  render(controller.state)
  return {el: root, heading, setItems, render}
}
