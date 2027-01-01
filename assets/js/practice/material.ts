// The "Videos" section of the practice screen (contracts/ui-clip-player.md § 1): the clip
// picker and the shared player of the block in focus. It owns its DOM and is never re-created
// by the engine's `render()`, so timer ticks never reload the platform iframe (R-07).
// Nothing here reaches the server (FR-017) and no failure here may reach the timer (FR-010).

import {onLanguageChanged, t} from "../i18n/catalog"
import type {AudioItem} from "../audio_player/audio_model"
import {AudioController, type AudioAdapterFactory} from "../audio_player/controller"
import {htmlAudioAdapter} from "../audio_player/html_audio_adapter"
import type {Capability} from "../pro_tools"
import {createAudioView, type AudioView} from "../audio_player/view"
import type {PeaksLoader} from "../audio_player/waveform"
import {ClipController, type AdapterFactory} from "../clip_player/controller"
import type {Clip} from "../clip_player/clip_model"
import {mediaIntervalText} from "../media_time"
import {youtubeAdapter} from "../clip_player/youtube_adapter"
import {createClipPlayerView} from "../clip_player/view"
import type {LabelMode} from "../music/chords"
import {renderChordRow} from "../chords/view"
import {fromPayload} from "../fretboard/model"
import {renderSession} from "../fretboard/view"
import {renderReadOnly} from "../tablature/staff"
import {renderSwitcher, type Switcher} from "../tablature/switcher"
import type {Variation} from "../tablature/model"
import type {Clock} from "./timer"
import type {PracticeBlock} from "./session"

export type MaterialDeps = {
  adapter?: AdapterFactory
  audioAdapter?: AudioAdapterFactory
  /** Peaks of an audio file for its waveform; `false` = progress bar only. */
  waveform?: PeaksLoader | false
  clock?: Clock
  online?: () => boolean
  /**
   * The plan comes from the kept week (065): with no connection the videos and audio are replaced
   * by a notice, and come back in place when the connection does (R-13).
   */
  keptPlan?: boolean
  /** The Pro tools this account lacks (069): clip and audio speed stay in place, marked Pro. */
  lockedTools?: ReadonlySet<Capability>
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

const interval = (clip: Clip) => mediaIntervalText(clip.start, clip.end, "clip.interval.whole")

export class Material {
  readonly el: HTMLElement
  private readonly controller: ClipController
  private readonly audioController: AudioController
  private readonly audioView: AudioView
  private readonly picker: HTMLElement
  private readonly tablatureHost: HTMLElement
  private readonly chordsHost: HTMLElement
  private readonly fretboardHost: HTMLElement
  private readonly player: HTMLElement
  private readonly heading: HTMLElement
  private readonly tablatureHeading: HTMLElement
  private readonly chordsHeading: HTMLElement
  private readonly chordsHead: HTMLElement
  private readonly chordsLabels: HTMLElement
  private readonly chordsLabelButtons: {mode: LabelMode; button: HTMLButtonElement}[]
  // Lives only here: set from the block on every show, never stored (FR-021).
  private chordMode: LabelMode = "notes"
  private readonly fretboardHeading: HTMLElement
  private readonly clipsHeading: HTMLElement
  private block: PracticeBlock | null = null
  private variation = 0
  private switcher: Switcher | null = null
  private readonly offLanguage: () => void
  private readonly keptPlan: boolean
  private readonly online: () => boolean
  private readonly mediaNotice: HTMLElement
  private readonly offOnline: () => void
  private readonly variationListeners = new Set<(blockId: string, index: number) => void>()
  private buttons = new Map<string, HTMLButtonElement>()
  private readonly playbackListeners = new Set<(playing: boolean) => void>()
  private clipPlaying = false
  private audioPlaying = false
  private playing = false

  constructor(deps: MaterialDeps = {}) {
    this.keptPlan = deps.keptPlan === true
    this.online = deps.online ?? (() => typeof navigator === "undefined" || navigator.onLine !== false)
    this.mediaNotice = el("p", {class: "practice-notice", hidden: ""})
    this.el = el("section", {
      id: "practice-material",
      class: "card clip-material",
      "aria-labelledby": "practice-material-heading",
      hidden: "",
    })
    this.picker = el("ol", {id: "practice-clips", class: "clip-picker"})
    this.heading = el("h2", {id: "practice-material-heading"}, t("clip_player.material.heading"))
    this.tablatureHost = el("div", {id: "practice-tablature-host", hidden: ""})
    // Subheads when the card holds more than one kind of material (#52).
    this.tablatureHeading = el(
      "h3",
      {id: "practice-material-tablature-heading", class: "practice-material-subhead", hidden: ""},
      t("practice.material.tablature"),
    )
    this.chordsHost = el("div", {id: "practice-chords", class: "practice-chords", hidden: ""})
    this.chordsHeading = el(
      "h3",
      {id: "practice-material-chords-heading", class: "practice-material-subhead", hidden: ""},
      t("practice.material.chords"),
    )
    this.chordsLabels = el("div", {
      id: "practice-chords-labels",
      class: "segmented practice-chords-labels",
      role: "group",
      "aria-label": t("practice.material.chords.labels"),
    })
    this.chordsLabelButtons = (["notes", "intervals"] as const).map(mode => {
      const button = el(
        "button",
        {type: "button", id: `practice-chords-labels-${mode}`, class: "segmented-option", "aria-pressed": "false"},
        t(mode === "notes" ? "editor.chords.labels.note" : "editor.chords.labels.interval"),
      )
      button.addEventListener("click", () => this.setChordMode(mode))
      return {mode, button}
    })
    this.chordsLabels.append(...this.chordsLabelButtons.map(b => b.button))
    this.chordsHead = el("div", {id: "practice-material-chords-head", class: "practice-chords-head", hidden: ""})
    this.chordsHead.append(this.chordsHeading, this.chordsLabels)
    this.fretboardHost = el("div", {id: "practice-fretboard-host", hidden: ""})
    this.fretboardHeading = el(
      "h3",
      {id: "practice-material-fretboard-heading", class: "practice-material-subhead", hidden: ""},
      t("practice.material.fretboard"),
    )
    this.clipsHeading = el(
      "h3",
      {id: "practice-material-clips-heading", class: "practice-material-subhead", hidden: ""},
      t("practice.material.clips"),
    )
    this.el.append(
      this.heading,
      this.tablatureHeading,
      this.tablatureHost,
      this.chordsHead,
      this.chordsHost,
      this.fretboardHeading,
      this.fretboardHost,
      this.clipsHeading,
      this.mediaNotice,
      this.picker,
    )

    const host = el("div")
    this.controller = new ClipController(host, {
      adapter: deps.adapter ?? youtubeAdapter,
      clock: deps.clock,
      online: deps.online,
      context: "session",
    })
    const view = createClipPlayerView("practice-player", this.controller, this.el, {layout: "design", locked: deps.lockedTools})
    view.frame.append(host)
    this.player = view.el

    const render = this.controller.onChange
    this.controller.onChange = state => {
      render?.(state)
      this.markSelected(state.clip?.key ?? null)
      this.clipPlaying = state.status === "playing"
      // One medium at a time (P9): a clip that starts pauses the audio.
      if (this.clipPlaying) this.guard(() => this.audioController.pause())
      this.syncPlaying()
    }

    this.audioController = new AudioController({
      adapter: deps.audioAdapter ?? htmlAudioAdapter,
      clock: deps.clock,
      online: deps.online,
    })
    this.audioView = createAudioView(this.audioController, this.el, {waveform: deps.waveform, locked: deps.lockedTools})
    const renderAudio = this.audioController.onChange
    this.audioController.onChange = state => {
      renderAudio?.(state)
      this.audioPlaying = state.status === "playing"
      // ...and the audio that starts pauses the clip.
      if (this.audioPlaying) this.guard(() => this.controller.pause())
      this.syncPlaying()
    }
    // The switcher keeps its labels (the author's text) and selection; only its catalog text follows.
    this.offLanguage = onLanguageChanged(() => {
      this.guard(() => this.switcher?.relabel())
      if (!this.mediaNotice.hidden) this.mediaNotice.textContent = t("practice.offline.media")
    })
    // The connection is back: the notice gives way to the players, in place (R-13).
    const onOnline = () => this.guard(() => this.restoreMedia())
    if (this.keptPlan && typeof window !== "undefined") window.addEventListener("online", onOnline)
    this.offOnline = () => {
      if (this.keptPlan && typeof window !== "undefined") window.removeEventListener("online", onOnline)
    }
  }

  // Redraws the block in focus now that its media can load; nothing to do while the notice is not shown.
  private restoreMedia(): void {
    const block = this.block
    if (!block || this.mediaNotice.hidden) return
    this.block = null
    this.show(block, this.variation)
  }

  private syncPlaying(): void {
    this.setPlaying(this.clipPlaying || this.audioPlaying)
  }

  /** Reports whether a clip or an audio item is really playing (never cued, loading or failed); returns the unsubscribe. */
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

  /** Reports a tablature chosen with the switcher (not the one the block opened on); returns the unsubscribe. */
  onVariation(cb: (blockId: string, index: number) => void): () => void {
    this.variationListeners.add(cb)
    return () => void this.variationListeners.delete(cb)
  }

  /**
   * Shows the block's tablature, clips and audio (first of each cued), or hides the section when it has none.
   * A block with several tablatures opens on `variation` (the first when it is out of range).
   */
  focus(block: PracticeBlock | undefined, variation = 0): void {
    this.guard(() => this.show(block, variation))
  }

  private show(block: PracticeBlock | undefined, variation: number): void {
    const tablature = block?.tablatures ?? null
    // A block cached before audio existed has no `audio` key: read as `[]`.
    const audio = block?.audio ?? []
    const chords = block?.chords ?? []
    const fretboard = block?.fretboard ?? null
    if (!block || (block.clips.length === 0 && audio.length === 0 && tablature === null && chords.length === 0 && fretboard === null)) {
      return this.hide()
    }
    // A re-render with the same block must not touch the player or the staff.
    if (this.block?.id === block.id && !this.el.hidden) return
    this.block = block

    this.controller.stop()
    this.controller.resetForBlock()
    this.guard(() => this.audioController.stop())
    this.guard(() => this.audioController.resetForBlock())
    this.showTablature(tablature, block.tuning, variation)
    this.chordMode = block.chordLabelMode === "intervals" ? "intervals" : "notes"
    const hasChords = this.showChords(chords)
    const hasFretboard = this.showFretboard(fretboard)

    const hasClips = block.clips.length > 0
    const hasAudio = audio.length > 0
    this.picker.hidden = !hasClips
    this.player.hidden = !hasClips
    const hasTablature = tablature !== null
    // One kind of material names the card; several share "Material do exercício" with a subhead each.
    const several = [hasClips, hasAudio, hasTablature, hasChords, hasFretboard].filter(Boolean).length > 1
    this.heading.textContent = t(
      several
        ? "practice.material.heading"
        : hasClips
          ? "clip_player.material.heading"
          : hasTablature
            ? "tablature.caption"
            : hasChords
              ? "practice.material.chords"
              : hasFretboard
                ? "practice.material.fretboard"
                : "audio_player.heading",
    )
    this.tablatureHeading.hidden = !(several && hasTablature)
    this.chordsHeading.hidden = !(several && hasChords)
    this.chordsHead.hidden = !hasChords
    this.fretboardHeading.hidden = !(several && hasFretboard)
    this.clipsHeading.hidden = !(several && hasClips)
    // Videos and audio need a connection: a kept plan with none shows a notice instead of them.
    const mediaOffline = this.keptPlan && !this.online() && (hasClips || hasAudio)
    this.mediaNotice.hidden = !mediaOffline
    if (mediaOffline) {
      this.mediaNotice.id = `practice-media-offline-${block.id}`
      this.mediaNotice.textContent = t("practice.offline.media")
      this.picker.hidden = true
      this.player.hidden = true
      this.audioView.setItems([])
      this.audioView.el.hidden = true
      this.audioView.heading.hidden = true
      this.buildPicker([])
      this.el.hidden = false
      return
    }
    this.mediaNotice.removeAttribute("id")
    this.showAudio(audio, several && hasAudio)
    this.el.hidden = false
    if (hasClips) {
      this.buildPicker(block.clips)
      this.start(block.clips[0]!, false)
    } else {
      this.buildPicker([])
    }
  }

  // Audio is cued apart from the clips: a failure of one cannot stop the other (FR-010).
  private showAudio(audio: AudioItem[], headed: boolean): void {
    this.guard(() => {
      this.audioView.setItems(audio)
      this.audioView.heading.hidden = !headed
      const first = audio[0]
      if (first) this.audioController.cue(first)
    })
  }

  // The staff is drawn apart from the player so a failure here cannot stop a clip (and vice versa).
  private showTablature(tablatures: Variation[] | null, tuning: PracticeBlock["tuning"], opening: number): void {
    this.variation = 0
    this.switcher = null
    if (tablatures === null || tablatures.length === 0) {
      this.tablatureHost.hidden = true
      this.tablatureHost.replaceChildren()
      return
    }
    try {
      const index = opening >= 0 && opening < tablatures.length ? opening : 0
      const staff = (i: number) => renderReadOnly({...tablatures[i]!, tuning}, "session")
      const figure = {el: staff(index)}
      this.variation = index
      if (tablatures.length === 1) {
        this.tablatureHost.replaceChildren(figure.el)
      } else {
        const switcher = renderSwitcher({
          idPrefix: "practice-tablature",
          labels: tablatures.map(tab => tab.label ?? ""),
          selected: index,
          controls: figure.el.id,
          onSelect: next => {
            this.variation = next
            // The staff is redrawn in place; a failure leaves the previous one and the player alone.
            this.guard(() => {
              const drawn = staff(next)
              figure.el.replaceWith(drawn)
              figure.el = drawn
            })
            const blockId = this.block?.id
            if (blockId) for (const cb of this.variationListeners) this.guard(() => cb(blockId, next))
          },
        })
        this.switcher = switcher
        this.tablatureHost.replaceChildren(switcher.el, switcher.announce, figure.el)
      }
      this.tablatureHost.hidden = false
    } catch {
      this.tablatureHost.hidden = true
      this.tablatureHost.replaceChildren()
    }
  }

  // Chords and the fretboard are drawn from memory, each in its own try/catch (Principle I).
  private showChords(chords: PracticeBlock["chords"]): boolean {
    this.chordsHost.replaceChildren()
    this.chordsHost.hidden = true
    if (chords.length === 0) return false
    for (const {mode, button} of this.chordsLabelButtons) button.setAttribute("aria-pressed", String(mode === this.chordMode))
    try {
      this.chordsHost.replaceChildren(renderChordRow(chords, "session", this.chordMode))
      this.chordsHost.hidden = false
      return true
    } catch {
      this.chordsHost.replaceChildren()
      return false
    }
  }

  // A click re-renders only the chords row; the exercise and the stored mode stay as they are.
  private setChordMode(mode: LabelMode): void {
    if (mode === this.chordMode || !this.block) return
    this.chordMode = mode
    this.guard(() => this.showChords(this.block?.chords ?? []))
  }

  private showFretboard(payload: PracticeBlock["fretboard"]): boolean {
    this.fretboardHost.replaceChildren()
    this.fretboardHost.hidden = true
    if (payload === null) return false
    try {
      const state = fromPayload(payload)
      const diagram = state?.config ? renderSession(state.config, state.tuning) : null
      if (!diagram) return false
      this.fretboardHost.replaceChildren(diagram)
      this.fretboardHost.hidden = false
      return true
    } catch {
      this.fretboardHost.replaceChildren()
      return false
    }
  }

  hide(): void {
    this.block = null
    this.mediaNotice.hidden = true
    this.switcher = null
    this.el.hidden = true
    this.tablatureHost.replaceChildren()
    this.chordsHost.replaceChildren()
    this.chordsHead.hidden = true
    this.fretboardHost.replaceChildren()
    this.guard(() => this.controller.stop())
    this.guard(() => this.audioController.stop())
    this.audioView.setItems([])
    this.clipPlaying = false
    this.audioPlaying = false
    this.setPlaying(false)
  }

  pause(): void {
    this.guard(() => this.controller.pause())
    this.guard(() => this.audioController.pause())
  }

  destroy(): void {
    this.offLanguage()
    this.offOnline()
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
      const button = el("button", {
        type: "button",
        id: `practice-clip-${clip.key}`,
        class: "clip-pick",
      })
      button.append(
        el("span", {class: "clip-pick-name"}, clip.name),
        el("span", {class: "clip-pick-interval"}, interval(clip)),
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
      // The current chip is told apart by `aria-current` and the shared selected style (R-02, R-17).
      if (clipKey === key) button.setAttribute("aria-current", "true")
      else button.removeAttribute("aria-current")
    }
  }
}
