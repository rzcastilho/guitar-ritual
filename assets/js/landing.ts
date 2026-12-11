// The landing page demo (017, data-model.md § 2-3): a silent picture of the practice screen.
// A pure state model drives the timer and the beat; nothing is stored, sent or played, and
// nothing here imports from ./practice.

import {mountLogoAnimation, prefersReducedMotion} from "./logo_animation"

export const TIMER_START_MS = 462_000
export const BPM = 104
export const BEATS = 4
export const BEAT_MS = 60_000 / BPM

export type DemoState = {
  running: boolean
  remainingMs: number
  beat: number
  beatElapsedMs: number
}

export function initialState(reducedMotion: boolean): DemoState {
  return {running: !reducedMotion, remainingMs: TIMER_START_MS, beat: 0, beatElapsedMs: 0}
}

export function advance(state: DemoState, dt: number): DemoState {
  if (!state.running || dt <= 0) return state

  let remainingMs = state.remainingMs - dt
  while (remainingMs <= 0) remainingMs += TIMER_START_MS

  let beatElapsedMs = state.beatElapsedMs + dt
  const beats = Math.floor(beatElapsedMs / BEAT_MS)
  beatElapsedMs -= beats * BEAT_MS

  return {...state, remainingMs, beat: (state.beat + beats) % BEATS, beatElapsedMs}
}

export function toggle(state: DemoState): DemoState {
  return {...state, running: !state.running}
}

export function formatTimer(ms: number): string {
  const total = Math.ceil(ms / 1000)
  const minutes = Math.floor(total / 60)
  const seconds = total % 60
  return `${String(minutes).padStart(2, "0")}:${String(seconds).padStart(2, "0")}`
}

function render(doc: Document, state: DemoState, toggleButton: HTMLElement | null) {
  const timer = doc.getElementById("landing-demo-timer")
  const text = formatTimer(state.remainingMs)
  if (timer && timer.textContent !== text) timer.textContent = text

  for (let n = 1; n <= BEATS; n++) {
    const mark = doc.getElementById(`landing-demo-beat-${n}`)
    if (!mark) continue
    if (n - 1 === state.beat) mark.setAttribute("data-current", "")
    else mark.removeAttribute("data-current")
  }

  if (toggleButton) {
    toggleButton.setAttribute("aria-pressed", String(!state.running))
    const label = state.running ? toggleButton.dataset.labelPause : toggleButton.dataset.labelResume
    if (label && toggleButton.textContent !== label) toggleButton.textContent = label
  }
}

function initDemo(doc: Document) {
  const win = doc.defaultView as Window
  const toggleButton = doc.getElementById("landing-demo-toggle")
  const reduced = win.matchMedia("(prefers-reduced-motion: reduce)").matches
  let state = initialState(reduced)
  let last: number | null = null
  let frame: number | null = null

  const tick = (now: number) => {
    frame = null
    if (doc.hidden) return
    if (last !== null) state = advance(state, now - last)
    last = now
    render(doc, state, toggleButton)
    if (state.running) frame = win.requestAnimationFrame(tick)
  }

  const start = () => {
    last = null
    if (frame === null && state.running && !doc.hidden) frame = win.requestAnimationFrame(tick)
  }

  if (toggleButton) {
    toggleButton.hidden = false
    toggleButton.addEventListener("click", () => {
      state = toggle(state)
      render(doc, state, toggleButton)
      start()
    })
  }

  // Hidden time never counts: the next frame after returning measures one frame only.
  doc.addEventListener("visibilitychange", () => {
    if (doc.hidden) {
      if (frame !== null) win.cancelAnimationFrame(frame)
      frame = null
      last = null
    } else start()
  })

  render(doc, state, toggleButton)
  start()
}

// "Start free" shows only while neither primary call to action is on screen (data-model.md § 3).
function initStartFree(doc: Document) {
  const startFree = doc.getElementById("landing-start-free")
  const win = doc.defaultView as Window
  if (!startFree || !("IntersectionObserver" in win)) return

  const targets: Array<[string, string]> = [["landing-hero-cta", "hero"], ["landing-closing-cta", "closing"]]
  const inView = new Set<string>()
  const bar = doc.getElementById("landing-top-bar")
  const margin = Math.round(bar?.getBoundingClientRect().height ?? 0)

  const observer = new IntersectionObserver(entries => {
    for (const entry of entries) {
      const name = entry.target.getAttribute("data-landing-cta")
      if (!name) continue
      if (entry.isIntersecting) inView.add(name)
      else inView.delete(name)
    }
    startFree.hidden = inView.size > 0
  }, {rootMargin: `-${margin}px 0px 0px 0px`})

  for (const [id, name] of targets) {
    const el = doc.getElementById(id)
    if (!el) continue
    el.setAttribute("data-landing-cta", name)
    observer.observe(el)
  }
}

// First-visit intro (026, 05-brand.md § 3). Remembered per browser; a browser whose storage
// cannot be read or written counts as a return visit, and so does one asking for reduced motion
// (the top bar already shows the still lockup). The hero's content is in the document and the
// accessibility tree from the start and keeps its box while transparent, so nothing shifts when
// the intro ends.
export const INTRO_SEEN_KEY = "fretmonk:landing-intro-seen"

function firstVisit(win: Window): boolean {
  try {
    if (win.localStorage.getItem(INTRO_SEEN_KEY)) return false
    win.localStorage.setItem(INTRO_SEEN_KEY, "1")
    return true
  } catch {
    return false
  }
}

export function initIntro(doc: Document) {
  const hero = doc.getElementById("landing-hero")
  const stage = doc.getElementById("landing-intro")
  const skipButton = doc.getElementById("landing-intro-skip")
  const win = doc.defaultView as Window
  if (!hero || !stage || !skipButton) return
  if (prefersReducedMotion(win) || !firstVisit(win)) return

  let ended = false
  // Skip and Escape move focus to the heading; a natural end does so only when focus would
  // otherwise be lost with the Skip button.
  const end = (moveFocus: boolean) => {
    if (ended) return
    ended = true
    doc.removeEventListener("keydown", onKey)
    hero.removeEventListener("focusin", onFocusIn)
    const focusOnSkip = doc.activeElement === skipButton
    hero.classList.remove("is-intro")
    stage.hidden = true
    skipButton.hidden = true
    handle.destroy()
    if (moveFocus || focusOnSkip) {
      const heading = doc.getElementById("landing-hero-title")
      heading?.setAttribute("tabindex", "-1")
      heading?.focus()
    }
  }
  function onKey(event: KeyboardEvent) {
    if (event.key === "Escape") end(true)
  }
  // The hero's content stays readable by assistive technology while the intro plays; keyboard
  // focus reaching any of it ends the intro, so nothing focused is ever invisible.
  const onFocusIn = (event: FocusEvent) => {
    const target = event.target as Node | null
    if (target && target !== skipButton && !stage.contains(target)) end(false)
  }

  hero.classList.add("is-intro")
  stage.hidden = false
  skipButton.hidden = false
  skipButton.addEventListener("click", () => end(true))
  doc.addEventListener("keydown", onKey)
  hero.addEventListener("focusin", onFocusIn)
  // The name is never translated (05-brand.md § 1.3).
  const handle = mountLogoAnimation(stage, {variant: "full", label: "Fretmonk", onDone: () => end(false)})
}

export function initLanding(doc: Document = document) {
  initIntro(doc)
  if (!doc.getElementById("landing-demo")) return
  initDemo(doc)
  initStartFree(doc)
}
