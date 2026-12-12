import {onLanguageChanged} from "../i18n/catalog"

export const SKELETON_DELAY_MS = 300
export const LOAD_TIMEOUT_MS = 10_000

type Phase = "idle" | "pending" | "skeleton" | "failed"

/**
 * Loading and failure presentation of one region (data-model.md § 4).
 *
 * The skeleton appears only after `SKELETON_DELAY_MS`; the host's content is hidden, never removed,
 * while a placeholder or the failure block stands in for it.
 */
export class LoadState {
  phase: Phase = "idle"

  private attempt = 0
  private skeletonTimer: ReturnType<typeof setTimeout> | undefined
  private timeoutTimer: ReturnType<typeof setTimeout> | undefined
  private overlay: HTMLElement | null = null
  private hidden: HTMLElement[] = []

  private readonly region: HTMLElement
  private readonly label: string | (() => string)
  private offLanguage: (() => void) | undefined
  private readonly skeleton: () => HTMLElement
  private readonly failure: () => HTMLElement
  private readonly onTimeout?: () => void

  constructor(options: {
    region: HTMLElement
    /** A function is re-read on a language change, so the busy label follows the language. */
    label: string | (() => string)
    skeleton: () => HTMLElement
    failure: () => HTMLElement
    onTimeout?: () => void
  }) {
    this.region = options.region
    this.label = options.label
    this.skeleton = options.skeleton
    this.failure = options.failure
    this.onTimeout = options.onTimeout
    this.offLanguage = onLanguageChanged(() => this.relabel())
  }

  private labelText(): string {
    return typeof this.label === "function" ? this.label() : this.label
  }

  // Re-renders what is on screen for the current phase; timers, attempt and hidden content are untouched.
  private relabel(): void {
    if (this.phase === "pending" || this.phase === "skeleton") {
      this.region.setAttribute("aria-label", this.labelText())
    } else if (this.phase === "failed" && this.overlay) {
      const hadFocus = this.overlay.contains(document.activeElement)
      const next = this.failure()
      this.overlay.replaceWith(next)
      this.overlay = next
      if (hadFocus) next.querySelector<HTMLElement>(".load-failed-title")?.focus()
    }
  }

  start(): number {
    this.clearTimers()
    this.removeOverlay()
    this.attempt += 1
    this.phase = "pending"
    this.region.setAttribute("aria-busy", "true")
    this.region.setAttribute("aria-label", this.labelText())

    const attempt = this.attempt
    this.skeletonTimer = setTimeout(() => {
      if (this.attempt === attempt && this.phase === "pending") this.show("skeleton", this.skeleton())
    }, SKELETON_DELAY_MS)
    this.timeoutTimer = setTimeout(() => {
      if (this.attempt !== attempt || (this.phase !== "pending" && this.phase !== "skeleton")) return
      this.onTimeout?.()
      this.fail(attempt)
    }, LOAD_TIMEOUT_MS)

    return attempt
  }

  succeed(attempt?: number): void {
    if (!this.current(attempt) || this.phase === "idle") return
    this.finish("idle")
    this.removeOverlay()
    for (const el of this.hidden) el.hidden = false
    this.hidden = []
  }

  fail(attempt?: number): void {
    if (!this.current(attempt) || this.phase === "idle" || this.phase === "failed") return
    this.finish("failed")
    this.removeOverlay()
    this.show("failed", this.failure())
    this.overlay?.querySelector<HTMLElement>(".load-failed-title")?.focus()
  }

  destroy(): void {
    this.offLanguage?.()
    this.offLanguage = undefined
    this.clearTimers()
    this.attempt += 1
    this.removeOverlay()
    for (const el of this.hidden) el.hidden = false
    this.hidden = []
    this.region.removeAttribute("aria-busy")
    this.region.removeAttribute("aria-label")
    this.phase = "idle"
  }

  private current(attempt?: number): boolean {
    return attempt === undefined || attempt === this.attempt
  }

  private finish(phase: Phase): void {
    this.clearTimers()
    this.phase = phase
    this.region.removeAttribute("aria-busy")
    this.region.removeAttribute("aria-label")
  }

  private show(phase: "skeleton" | "failed", node: HTMLElement): void {
    this.phase = phase
    if (this.hidden.length === 0) {
      this.hidden = Array.from(this.region.children).filter(
        (el): el is HTMLElement => el instanceof HTMLElement && !el.hidden,
      )
      for (const el of this.hidden) el.hidden = true
    }
    this.overlay = node
    this.region.append(node)
  }

  private removeOverlay(): void {
    this.overlay?.remove()
    this.overlay = null
  }

  private clearTimers(): void {
    clearTimeout(this.skeletonTimer)
    clearTimeout(this.timeoutTimer)
    this.skeletonTimer = undefined
    this.timeoutTimer = undefined
  }
}
