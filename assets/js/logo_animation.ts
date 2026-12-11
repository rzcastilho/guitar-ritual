// The Fretmonk logo animation (026, docs/system-design/05-brand.md § 3). One implementation for
// the landing first visit, the first sign-in welcome and the session-end mark. The geometry and
// the timeline come from docs/system-design/brand/logo-animation.html; colors come from tokens
// (lines take the current text color, the dot and beat marks the accent) and the wordmark uses the
// self-hosted display font. Nothing here plays sound.

export type Variant = "full" | "short"

export const BEAT = 577
export const T_DRAW = 1500
export const T_PLAY = 4700
export const T_ZOOM = 1300
export const T_HOLD = 250
export const T_SETTLE = 950
export const T_END = T_PLAY + T_ZOOM + T_HOLD + T_SETTLE + 200

const SVG_NS = "http://www.w3.org/2000/svg"

// Start pose: whole figure centered. Zoom pose: the hood fills the frame. End pose: the hood as
// the symbol, left of the name.
const S0 = 3
const X0 = 640 - 32 * S0
const Y0 = 350 - 89 * S0
const SZ = 6.2
const XZ = 640 - 32 * SZ
const YZ = 360 - 32 * SZ
const S1 = 3.4
const GAP = 44
const SYMW = 44 * S1
const Y1 = 360 - 32 * S1
const WORD_WIDTH_FALLBACK = 690

// Static markup: the geometry of brand/logo-animation.html. The head is the full symbol of
// shell_components.ex (hood_symbol/1) unchanged.
const MARKUP = `
<g data-part="floor" opacity="0"><ellipse cx="640" cy="606" rx="260" ry="16" fill="currentColor" opacity=".08"/></g>
<g data-part="cam">
  <g data-part="body">
    <path class="logo-animation-line" pathLength="1" d="M17 59C0 68-12 96-17 128"/>
    <path class="logo-animation-line" pathLength="1" d="M47 59C64 68 76 96 81 128"/>
    <path class="logo-animation-line" pathLength="1" d="M-36 150c0-16 26-24 68-24s68 8 68 24-26 22-68 22-68-6-68-22z"/>
    <path class="logo-animation-line logo-animation-thin" pathLength="1" d="M-8 150c14 8 30 10 40 10s26-2 40-10"/>
    <path class="logo-animation-line" pathLength="1" d="M34 96c9-4 17 0 20 7 12-1 22 8 22 19s-10 21-24 21c-16 0-28-10-28-24 0-9 3-18 10-23z"/>
    <circle cx="50" cy="120" r="6" class="logo-animation-line logo-animation-thin" pathLength="1"/>
    <path class="logo-animation-line" pathLength="1" d="M33 101L-22 74"/>
    <path class="logo-animation-line" pathLength="1" d="M-22 74l-13-2 5-10 12 4z"/>
    <path class="logo-animation-line logo-animation-thin" pathLength="1" d="M-18 76l66 44"/>
    <path class="logo-animation-line" pathLength="1" d="M10 70C-2 72-10 76-12 84"/>
    <g data-part="arm"><path class="logo-animation-line" pathLength="1" d="M54 70c12 6 16 22 8 42"/></g>
    <g data-part="beats" class="logo-animation-accent" opacity="0">
      <circle cx="96" cy="92" r="2.4"/><circle cx="106" cy="92" r="2.4"/><circle cx="116" cy="92" r="2.4"/><circle cx="126" cy="92" r="2.4"/>
    </g>
  </g>
  <g data-part="head">
    <path class="logo-animation-line" pathLength="1" transform="matrix(1 0 0 -1 0 64)" d="M32 7c13 0 22 7 22 18 0 13-13 26-22 32-9-6-22-19-22-32C10 14 19 7 32 7z"/>
    <path class="logo-animation-line" pathLength="1" d="M21 49v-9a11 11 0 0 1 22 0v9"/>
    <circle data-part="dot" class="logo-animation-accent" cx="32" cy="41" r="4"/>
  </g>
</g>
<text data-part="word" class="logo-animation-word" x="0" y="360" font-size="150" dominant-baseline="central" opacity="0">Fretmonk</text>
`

export const clamp = (v: number) => Math.max(0, Math.min(1, v))
export const ease = (p: number) => (p < 0.5 ? 4 * p * p * p : 1 - Math.pow(-2 * p + 2, 3) / 2)
export const lerp = (a: number, b: number, p: number) => a + (b - a) * p

export function startTime(variant: Variant): number {
  return variant === "short" ? T_PLAY : 0
}

export function duration(variant: Variant): number {
  return T_END - startTime(variant)
}

export function prefersReducedMotion(win: Window): boolean {
  try {
    return win.matchMedia("(prefers-reduced-motion: reduce)").matches
  } catch {
    return false
  }
}

export type Drawing = {
  svg: SVGSVGElement
  cam: SVGGElement
  body: SVGGElement
  arm: SVGGElement
  dot: SVGCircleElement
  word: SVGTextElement
  beats: SVGGElement
  floor: SVGGElement
  headLines: SVGElement[]
  bodyLines: SVGElement[]
  x1: number
}

function part<T extends Element>(svg: SVGSVGElement, name: string): T {
  return svg.querySelector(`[data-part="${name}"]`) as T
}

export function createDrawing(doc: Document): Drawing {
  const svg = doc.createElementNS(SVG_NS, "svg") as SVGSVGElement
  svg.setAttribute("viewBox", "0 0 1280 720")
  svg.setAttribute("class", "logo-animation-svg")
  svg.setAttribute("aria-hidden", "true")
  svg.setAttribute("focusable", "false")
  svg.innerHTML = MARKUP

  const body = part<SVGGElement>(svg, "body")
  const lines = Array.from(svg.querySelectorAll<SVGElement>(".logo-animation-line"))
  for (const line of lines) line.style.strokeDasharray = "1"

  const drawing: Drawing = {
    svg,
    cam: part(svg, "cam"),
    body,
    arm: part(svg, "arm"),
    dot: part(svg, "dot"),
    word: part(svg, "word"),
    beats: part(svg, "beats"),
    floor: part(svg, "floor"),
    headLines: lines.filter(l => !body.contains(l)),
    bodyLines: lines.filter(l => body.contains(l)),
    x1: 0,
  }
  layout(drawing)
  return drawing
}

// Centers the symbol and the name as one lockup; the name's width is measured, so this runs
// again once the display font has loaded.
export function layout(d: Drawing) {
  let width = WORD_WIDTH_FALLBACK
  try {
    width = d.word.getBBox().width || width
  } catch {
    // Not rendered yet (or no layout engine): keep the fallback width.
  }
  const x0 = (1280 - (SYMW + GAP + width)) / 2
  d.x1 = x0 - 10 * S1
  d.word.setAttribute("x", String(x0 + SYMW + GAP))
}

// Draws frame `t` (ms on the full timeline). Pure apart from the attributes it writes.
export function renderAt(d: Drawing, t: number) {
  d.headLines.forEach((l, i) => {
    l.style.strokeDashoffset = String(1 - ease(clamp((t - i * 120) / 700)))
  })
  d.bodyLines.forEach((l, i) => {
    l.style.strokeDashoffset = String(1 - ease(clamp((t - 350 - i * 90) / 800)))
  })
  d.dot.setAttribute("opacity", String(clamp((t - 300) / 300)))
  d.floor.setAttribute("opacity", String(clamp((t - 600) / 600) * (1 - clamp((t - T_PLAY) / 500))))

  // Play: the arm strums and the dot pulses on the beat.
  const playing = clamp((t - T_DRAW) / 300) * (1 - clamp((t - T_PLAY + 200) / 300))
  const phase = (t - T_DRAW) / BEAT
  d.arm.setAttribute("transform", `rotate(${(Math.sin(phase * Math.PI) * 7 * playing).toFixed(2)} 54 70)`)
  const pulse = Math.pow(1 - (phase - Math.floor(phase)), 3) * playing
  d.dot.setAttribute("r", (4 + pulse * 1.6).toFixed(2))
  d.beats.setAttribute("opacity", String(playing))
  const current = ((Math.floor(phase) % 4) + 4) % 4
  Array.from(d.beats.children).forEach((mark, i) => {
    mark.setAttribute("r", i === current ? "3.6" : "2.2")
    mark.setAttribute("opacity", i === current ? "1" : "0.35")
  })
  const breathe = 1 + Math.sin(t / 900) * 0.006 * (1 - clamp((t - T_PLAY) / 400))

  // Zoom into the hood, then settle it as the symbol while the name arrives.
  const z = ease(clamp((t - T_PLAY) / T_ZOOM))
  const k = ease(clamp((t - T_PLAY - T_ZOOM - T_HOLD) / T_SETTLE))
  const s = lerp(lerp(S0, SZ, z), S1, k) * breathe
  const x = lerp(lerp(X0, XZ, z), d.x1, k)
  const y = lerp(lerp(Y0, YZ, z), Y1, k)
  d.cam.setAttribute("transform", `translate(${x.toFixed(2)} ${y.toFixed(2)}) scale(${s.toFixed(4)})`)
  d.body.setAttribute("opacity", String(1 - clamp((t - T_PLAY) / 700)))
  const w = ease(clamp((t - T_PLAY - T_ZOOM - T_HOLD - 520) / (T_SETTLE - 320)))
  d.word.setAttribute("opacity", String(w))
  d.word.setAttribute("transform", `translate(${((1 - w) * 110).toFixed(2)} 0)`)
}

export type MountOptions = {
  variant: Variant
  // One text alternative for assistive technology; omit when the mark is pure decoration.
  label?: string
  onDone?: () => void
}

export type Handle = {
  skip: () => void
  destroy: () => void
  readonly done: boolean
}

// Mounts the drawing into `container` and plays it once. Under reduced motion the end frame is
// drawn and `onDone` runs before this returns. The frame loop stops when finished, pauses while
// the tab is hidden, and never starts before the display font is ready.
export function mountLogoAnimation(container: HTMLElement, options: MountOptions): Handle {
  const doc = container.ownerDocument
  const win = doc.defaultView as Window
  const drawing = createDrawing(doc)

  container.classList.add("logo-animation")
  container.replaceChildren(drawing.svg)
  if (options.label) {
    const label = doc.createElement("span")
    label.className = "sr-only"
    label.textContent = options.label
    container.append(label)
  } else {
    container.setAttribute("aria-hidden", "true")
  }

  const from = startTime(options.variant)
  let elapsed = 0
  let last: number | null = null
  let frame: number | null = null
  let done = false
  let destroyed = false

  const stopFrames = () => {
    if (frame !== null) win.cancelAnimationFrame(frame)
    frame = null
    last = null
  }

  const finish = () => {
    if (done) return
    done = true
    stopFrames()
    doc.removeEventListener("visibilitychange", onVisibility)
    layout(drawing)
    renderAt(drawing, T_END)
    container.dataset.state = "done"
    options.onDone?.()
  }

  const tick = (now: number) => {
    frame = null
    if (done || destroyed) return
    if (last !== null) elapsed += now - last
    last = now
    const t = from + elapsed
    if (t >= T_END) return finish()
    renderAt(drawing, t)
    frame = win.requestAnimationFrame(tick)
  }

  const run = () => {
    if (done || destroyed || doc.hidden || frame !== null) return
    last = null
    frame = win.requestAnimationFrame(tick)
  }

  function onVisibility() {
    if (doc.hidden) stopFrames()
    else run()
  }

  renderAt(drawing, from)

  if (prefersReducedMotion(win)) {
    finish()
  } else {
    container.dataset.state = "playing"
    doc.addEventListener("visibilitychange", onVisibility)
    const fonts = (doc as Document & {fonts?: FontFaceSet}).fonts
    const begin = () => {
      layout(drawing)
      run()
    }
    if (fonts?.ready) fonts.ready.then(begin, begin)
    else begin()
  }

  return {
    skip: finish,
    destroy() {
      destroyed = true
      stopFrames()
      doc.removeEventListener("visibilitychange", onVisibility)
    },
    get done() {
      return done
    },
  }
}
