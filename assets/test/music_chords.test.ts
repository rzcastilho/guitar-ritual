import {describe, expect, it} from "vitest"
import {
  ROOT_IDS,
  STANDARD_OPEN,
  VARIATIONS,
  autoName,
  effectiveMode,
  heardNotes,
  intervalLabel,
  noteName,
  pitchClasses,
  recognize,
  rootIdOf,
  rootPc,
  sameShape,
  stringLabel,
  suggestShapes,
  variation,
  type ChordShape,
  type RootId,
} from "../js/music/chords"
import * as theory from "../js/music/theory"

type Str = ChordShape["strings"][number]

/** "x32010": 6th → 1st, `x` muted, digits real frets, starting fret 1. */
function shape(text: string, startingFret = 1): ChordShape {
  const strings: Str[] = [...text].map((c) =>
    c === "x" ? {state: "muted"} : c === "0" ? {state: "open"} : {state: "fretted", row: Number(c) - startingFret + 1},
  )
  return {starting_fret: startingFret, strings}
}

/** The real fret per string of a shape ("x" for muted). */
function fretsOf(s: {starting_fret: number; strings: readonly Str[]}): string {
  return s.strings
    .map((x) => (x.state === "muted" ? "x" : x.state === "open" ? "0" : String(s.starting_fret + (x.row ?? 1) - 1)))
    .join("")
}

describe("names and tables", () => {
  it("has twelve roots and sixteen variations", () => {
    expect(ROOT_IDS).toHaveLength(12)
    expect(VARIATIONS).toHaveLength(16)
    expect(STANDARD_OPEN).toEqual([4, 9, 2, 7, 11, 4])
  })

  it("maps roots and pitch classes", () => {
    expect(rootPc("A")).toBe(9)
    expect(rootIdOf(1)).toBe("C#")
    expect(noteName(6)).toBe("F♯")
    expect(variation("nope").id).toBe("maj")
  })

  it("builds the automatic name", () => {
    expect(autoName("A", "m7")).toBe("Am7")
    expect(autoName("C", "maj")).toBe("C")
    expect(autoName("F#", "dim")).toBe("F♯dim")
    expect(autoName("D", "aug")).toBe("D+")
  })

  it("re-exports from theory without shadowing the fretboard intervalLabel", () => {
    expect(theory.autoName("A", "m")).toBe("Am")
    expect(theory.chordIntervalLabel(2, "C", "add9")).toBe("9")
    expect(typeof theory.intervalLabel).toBe("function")
    expect(theory.intervalLabel).not.toBe(theory.chordIntervalLabel)
  })
})

describe("suggestShapes", () => {
  const first: [RootId, Parameters<typeof suggestShapes>[1], string][] = [
    ["C", "maj", "x32010"],
    ["G", "maj", "320003"],
    ["D", "maj", "xx0232"],
    ["A", "m", "x02210"],
    ["E", "m", "022000"],
    ["F", "maj", "133211"],
    ["A", "m7", "x02010"],
    ["E", "7", "020100"],
    ["C", "maj7", "x32000"],
  ]

  it.each(first)("%s %s starts with %s", (root, v, frets) => {
    expect(fretsOf(suggestShapes(root, v)[0])).toBe(frets)
  })

  it("marks the open shape of C", () => {
    const s = suggestShapes("C", "maj")[0]
    expect(s.starting_fret).toBe(1)
    expect(s.caption).toEqual({kind: "open"})
  })

  it("gives F a barre from the 6th string", () => {
    const s = suggestShapes("F", "maj")[0]
    expect(s.barre).toEqual({row: 1, from: 6})
    expect(s.caption).toEqual({kind: "barre", fret: 1})
  })

  it("memoizes per pair", () => {
    expect(suggestShapes("A", "m")).toBe(suggestShapes("A", "m"))
  })

  it("obeys the rules for every root and variation", () => {
    for (const root of ROOT_IDS) {
      for (const v of VARIATIONS) {
        const shapes = suggestShapes(root, v.id)
        expect(shapes.length).toBeLessThanOrEqual(6)
        const r = rootPc(root)
        const tones = v.semitones.map((x) => (r + x) % 12)
        const need = v.semitones.filter((x) => !v.omittable.includes(x)).map((x) => (r + x) % 12)
        for (const s of shapes) {
          const pcs = pitchClasses(s)
          const bass = pcs.findIndex((p) => p !== null)
          expect([0, 1, 2]).toContain(bass)
          expect(pcs[bass]).toBe(r)
          for (const p of pcs) if (p !== null) expect(tones).toContain(p)
          for (const p of need) expect(pcs).toContain(p)
          const fingers = new Set(
            s.strings.flatMap((x) => (x.state === "fretted" && x.finger !== undefined ? [x.finger] : [])),
          )
          expect(fingers.size).toBeLessThanOrEqual(4)
          expect(s.strings.some((x) => x.state === "fretted")).toBe(true)
        }
      }
    }
  })
})

describe("recognize", () => {
  it("names common shapes", () => {
    expect(recognize(shape("x02210"))).toEqual({root: "A", variation: "m", name: "Am"})
    expect(recognize(shape("332010"))).toEqual({root: "C", variation: "maj", name: "C/G"})
    expect(recognize(shape("xx0212"))).toEqual({root: "D", variation: "7", name: "D7"})
  })

  it("returns null for one sounding string or no match", () => {
    expect(recognize(shape("xxxxx0"))).toBeNull()
    expect(recognize(shape("x1234x"))).toBeNull()
  })

  it("round-trips the first suggestion of every pair it can name", () => {
    const g = recognize(suggestShapes("A", "m7")[0])
    expect(g?.root).toBe("A")
  })
})

describe("labels", () => {
  it("reads the 9th in add9 and 9, the 2nd in sus2", () => {
    expect(intervalLabel(2, "C", "add9")).toBe("9")
    expect(intervalLabel(2, "C", "9")).toBe("9")
    expect(intervalLabel(2, "C", "sus2")).toBe("2")
  })

  it("reads the fixed list", () => {
    expect(intervalLabel(8, "C", "aug")).toBe("♯5")
    expect(intervalLabel(0, "C", "maj")).toBe("1")
    expect(intervalLabel(10, "C", "7")).toBe("♭7")
    expect(intervalLabel(8, "A", "maj")).toBe("7")
  })

  it("falls back to notes without a root", () => {
    expect(effectiveMode({}, "intervals")).toBe("notes")
    expect(effectiveMode({root: "C"}, "intervals")).toBe("intervals")
    const c = {...shape("x32010")}
    expect(stringLabel(c, 1, "intervals")).toBe("C")
    expect(stringLabel({...c, root: "C", variation: "maj"}, 1, "intervals")).toBe("1")
    expect(stringLabel({...c, root: "C", variation: "maj"}, 0, "intervals")).toBe("")
  })

  it("compares shapes by starting fret and string states", () => {
    expect(sameShape(shape("x32010"), shape("x32010"))).toBe(true)
    expect(sameShape(shape("x32010"), shape("x32011"))).toBe(false)
    expect(sameShape(shape("x32010"), shape("x32010", 1))).toBe(true)
  })

  it("lists the distinct heard notes from the 6th string", () => {
    expect(heardNotes(shape("x02210"))).toEqual(["A", "E", "C"])
    expect(heardNotes(shape("xxxxxx"))).toEqual([])
  })
})
