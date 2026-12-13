// Chord theory for the chord editor and box (contracts/chord-theory.md, data-model.md § 2):
// pitch classes, variations, interval labels, computed suggested shapes and recognition.
// Pure functions: no DOM, no catalog lookups (only keys are returned).

import type {Barre, Finger, StringState} from "../chords/model"

export type RootId = "C" | "C#" | "D" | "D#" | "E" | "F" | "F#" | "G" | "G#" | "A" | "A#" | "B"
export type VariationId =
  | "maj" | "m" | "7" | "maj7" | "m7" | "sus2" | "sus4" | "6" | "m6"
  | "add9" | "9" | "dim" | "m7b5" | "dim7" | "aug" | "5"
export type LabelMode = "notes" | "intervals"

export type Variation = {
  id: VariationId
  symbol: string
  semitones: readonly number[]
  omittable: readonly number[]
  nameKey: string
}

/** What the theory needs of a chord: a stored chord (any finger) or a draft. */
export type ChordShape = {
  starting_fret: number
  strings: readonly {state: "muted" | "open" | "fretted"; row?: number}[]
}
export type ChordLike = ChordShape & {root?: RootId; variation?: VariationId}

export const ROOT_IDS: readonly RootId[] = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]

const NOTE_NAMES = ["C", "C♯", "D", "D♯", "E", "F", "F♯", "G", "G♯", "A", "A♯", "B"] as const
const INTERVALS = ["1", "♭2", "2", "♭3", "3", "4", "♭5", "5", "♯5", "6", "♭7", "7"] as const

const v = (
  id: VariationId,
  symbol: string,
  semitones: number[],
  omittable: number[],
  nameKey: string,
): Variation => ({id, symbol, semitones, omittable, nameKey})

/** The sixteen variations, in the order of the design (§28.7). */
export const VARIATIONS: readonly Variation[] = [
  v("maj", "", [0, 4, 7], [], "fretboard.chord.major"),
  v("m", "m", [0, 3, 7], [], "fretboard.chord.minor"),
  v("7", "7", [0, 4, 7, 10], [7], "fretboard.chord.dom7"),
  v("maj7", "maj7", [0, 4, 7, 11], [7], "fretboard.chord.maj7"),
  v("m7", "m7", [0, 3, 7, 10], [7], "fretboard.chord.min7"),
  v("sus2", "sus2", [0, 2, 7], [], "fretboard.chord.sus2"),
  v("sus4", "sus4", [0, 5, 7], [], "fretboard.chord.sus4"),
  v("6", "6", [0, 4, 7, 9], [7], "fretboard.chord.maj6"),
  v("m6", "m6", [0, 3, 7, 9], [7], "fretboard.chord.min6"),
  v("add9", "add9", [0, 4, 7, 2], [], "fretboard.chord.add9"),
  v("9", "9", [0, 4, 7, 10, 2], [7], "fretboard.chord.dom9"),
  v("dim", "dim", [0, 3, 6], [], "fretboard.chord.diminished"),
  v("m7b5", "m7♭5", [0, 3, 6, 10], [], "fretboard.chord.half_dim"),
  v("dim7", "dim7", [0, 3, 6, 9], [], "fretboard.chord.dim7"),
  v("aug", "+", [0, 4, 8], [], "fretboard.chord.augmented"),
  v("5", "5", [0, 7], [], "fretboard.chord.power"),
]

/** Open-string pitch classes in standard tuning, 6th → 1st. */
export const STANDARD_OPEN: readonly number[] = [4, 9, 2, 7, 11, 4]

const mod12 = (n: number): number => ((n % 12) + 12) % 12

export const rootPc = (id: RootId): number => Math.max(0, ROOT_IDS.indexOf(id))
export const rootIdOf = (pc: number): RootId => ROOT_IDS[mod12(pc)]
export const noteName = (pc: number): string => NOTE_NAMES[mod12(pc)]

/** An unknown id reads as major. */
export function variation(id: string): Variation {
  return VARIATIONS.find((x) => x.id === id) ?? VARIATIONS[0]
}

export function autoName(root: RootId, id: VariationId): string {
  return noteName(rootPc(root)) + variation(id).symbol
}

/** Pitch class per string (`null` when muted), standard tuning. */
export function pitchClasses(chord: ChordShape): (number | null)[] {
  return chord.strings.map((s, i) => {
    if (s.state === "muted") return null
    if (s.state === "open") return STANDARD_OPEN[i]
    return mod12(STANDARD_OPEN[i] + chord.starting_fret + (s.row ?? 1) - 1)
  })
}

/** FR-029: fixed list by semitones; 2 semitones read "9" in add9 and 9. */
export function intervalLabel(pc: number, root: RootId, id: VariationId): string {
  const d = mod12(pc - rootPc(root))
  if (d === 2 && (id === "add9" || id === "9")) return "9"
  return INTERVALS[d]
}

/** Notes mode when the chord has no root, whatever was asked (FR-009). */
export function effectiveMode(chord: {root?: RootId | null}, mode: LabelMode): LabelMode {
  return chord.root ? mode : "notes"
}

/** The text of string `i` in the effective mode, or "" when muted. */
export function stringLabel(chord: ChordLike, i: number, mode: LabelMode): string {
  const pc = pitchClasses(chord)[i]
  if (pc === null || pc === undefined) return ""
  if (effectiveMode(chord, mode) === "intervals" && chord.root) {
    return intervalLabel(pc, chord.root, chord.variation ?? "maj")
  }
  return noteName(pc)
}

/** Equal starting fret and six string states; fingers and barre are not compared. */
export function sameShape(a: ChordShape, b: ChordShape): boolean {
  return (
    a.starting_fret === b.starting_fret &&
    a.strings.length === b.strings.length &&
    a.strings.every((s, i) => {
      const t = b.strings[i]
      return s.state === t.state && (s.state !== "fretted" || s.row === t.row)
    })
  )
}

/** Distinct note names of sounding strings, from the 6th string. */
export function heardNotes(chord: ChordShape): string[] {
  const pcs = pitchClasses(chord).filter((p): p is number => p !== null)
  return pcs.filter((p, i) => pcs.indexOf(p) === i).map(noteName)
}

export type SuggestedShape = {
  starting_fret: number
  strings: StringState[]
  barre: Barre | null
  caption: {kind: "open"} | {kind: "fret"; fret: number} | {kind: "barre"; fret: number}
}

type Voicing = {
  frets: number[]
  lo: number
  hi: number
  barre: number
  fingers: number
  bucket: string
  score: number
}

const shapeCache = new Map<string, SuggestedShape[]>()

/** Up to six playable shapes: root in the bass, at most four fingers, four frets of reach. */
export function suggestShapes(rootId: RootId, id: VariationId): SuggestedShape[] {
  const key = `${rootId}:${id}`
  const cached = shapeCache.get(key)
  if (cached) return cached

  const root = rootPc(rootId)
  const q = variation(id)
  const tones = q.semitones.map((x) => mod12(root + x))
  const need = q.semitones.filter((x) => !q.omittable.includes(x)).map((x) => mod12(root + x))
  const minStrings = Math.min(4, q.semitones.length + 1)
  const found = new Set<string>()
  const out: Voicing[] = []

  for (let w = 0; w <= 9; w++) {
    for (let m = 0; m <= 2; m++) {
      for (let e = Math.max(m + minStrings - 1, 3); e <= 5; e++) {
        const opts: number[][] = []
        for (let i = m; i <= e; i++) {
          const o: number[] = []
          if (w <= 1 && tones.includes(STANDARD_OPEN[i])) o.push(0)
          for (let f = w + 1; f <= w + 4; f++) if (tones.includes((STANDARD_OPEN[i] + f) % 12)) o.push(f)
          opts.push(i === m ? o.filter((f) => (STANDARD_OPEN[i] + f) % 12 === root) : o)
        }
        if (opts.some((o) => o.length === 0)) continue

        const walk = (k: number, acc: number[]): void => {
          if (k < opts.length) {
            for (const f of opts[k]) walk(k + 1, acc.concat([f]))
            return
          }
          const frets = [-1, -1, -1, -1, -1, -1]
          acc.forEach((f, j) => {
            frets[m + j] = f
          })
          const fid = frets.join(",")
          if (found.has(fid)) return
          const pcs = frets.map((f, i) => (f < 0 ? null : (STANDARD_OPEN[i] + f) % 12))
          if (need.some((p) => !pcs.includes(p))) return
          const fretted = frets.map((f, i) => [f, i] as const).filter((x) => x[0] > 0)
          if (fretted.length === 0) return
          const lo = Math.min(...fretted.map((x) => x[0]))
          const hi = Math.max(...fretted.map((x) => x[0]))
          const opens = frets.filter((f) => f === 0).length
          if (hi - lo > 3 || (opens > 0 && hi > 4)) return
          const atLo = fretted.filter((x) => x[0] === lo)
          const start = Math.min(...atLo.map((x) => x[1]))
          const covers =
            atLo.length >= 2 && frets.every((f, i) => i < start || i > e || f >= lo) && atLo.some((x) => x[1] === e)
          const barre = covers && fretted.length >= 4
          const fingers = barre ? 1 + fretted.filter((x) => x[0] > lo).length : fretted.length
          if (fingers > 4) return
          found.add(fid)
          const sounding = e - m + 1
          out.push({
            frets,
            lo,
            hi,
            barre: barre ? start : -1,
            fingers,
            bucket: `${opens ? "o" : lo}:${m}`,
            score:
              (opens ? 0 : lo) * 1.2 +
              fingers * 0.7 +
              (hi - lo) * 0.5 -
              sounding * 1.1 -
              opens * 0.4 +
              (5 - e) * 0.8 +
              (tones.some((p) => !pcs.includes(p)) ? 1.5 : 0),
          })
        }
        walk(0, [])
      }
    }
  }

  out.sort((a, b) => a.score - b.score)
  const used = new Set<string>()
  const pick: Voicing[] = []
  for (const x of out) {
    if (pick.length < 6 && !used.has(x.bucket)) {
      used.add(x.bucket)
      pick.push(x)
    }
  }
  for (const x of out) if (pick.length < 6 && !pick.includes(x)) pick.push(x)

  const result = pick.map((x): SuggestedShape => {
    const base = x.hi <= 5 ? 1 : x.lo
    const fingerAt = new Map<number, Finger>()
    let n = x.barre >= 0 ? 2 : 1
    x.frets
      .map((f, i) => [f, i] as const)
      .filter((p) => p[0] > 0)
      .sort((a, b) => a[0] - b[0] || a[1] - b[1])
      .forEach((p) => {
        if (x.barre >= 0 && p[0] === x.lo) fingerAt.set(p[1], 1)
        else fingerAt.set(p[1], Math.min(n++, 4) as Finger)
      })
    const strings = x.frets.map((f, i): StringState => {
      if (f < 0) return {state: "muted"}
      if (f === 0) return {state: "open"}
      return {state: "fretted", row: f - base + 1, finger: fingerAt.get(i)}
    })
    const hasOpen = x.frets.some((f) => f === 0)
    const caption: SuggestedShape["caption"] = hasOpen
      ? {kind: "open"}
      : x.barre >= 0
        ? {kind: "barre", fret: x.lo}
        : {kind: "fret", fret: x.lo}
    return {
      starting_fret: base,
      strings,
      barre: x.barre >= 0 ? {row: x.lo - base + 1, from: 6 - x.barre} : null,
      caption,
    }
  })

  shapeCache.set(key, result)
  return result
}

/** Names a drawn shape from its notes: the bass is tried first as the root. */
export function recognize(chord: ChordShape): {root: RootId; variation: VariationId; name: string} | null {
  const pcs = pitchClasses(chord).filter((p): p is number => p !== null)
  if (pcs.length < 2) return null
  const set = pcs.filter((p, i) => pcs.indexOf(p) === i)
  const bass = pcs[0]
  const roots = [bass, ...set.filter((p) => p !== bass)]
  for (const r of roots) {
    for (const q of VARIATIONS) {
      const tones = q.semitones.map((x) => mod12(r + x))
      const need = q.semitones.filter((x) => !q.omittable.includes(x)).map((x) => mod12(r + x))
      if (set.every((p) => tones.includes(p)) && need.every((p) => set.includes(p))) {
        return {
          root: rootIdOf(r),
          variation: q.id,
          name: noteName(r) + q.symbol + (r !== bass ? `/${noteName(bass)}` : ""),
        }
      }
    }
  }
  return null
}
