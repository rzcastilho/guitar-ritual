import {describe, expect, it} from "vitest"
import {
  CHORDS,
  MARK_TYPES,
  SCALES,
  TUNINGS,
  accidental,
  base,
  cagedShift,
  crop,
  diagramName,
  family,
  hasSeventh,
  inRegion,
  intervalLabel,
  manualLabel,
  midiFrequency,
  nearestMidi,
  noteKey,
  npsAvailable,
  npsPattern,
  npsPerString,
  npsPositionCount,
  octaveOf,
  openMidi,
  openPitches,
  positions,
  regionFrets,
  seventhToAdd,
  spellingFor,
  stringNames,
  stringTarget,
  type Position,
  type Tuning,
} from "../js/music/theory"
import {defaultConfig, type FretboardConfig} from "../js/fretboard/model"
import {t} from "../js/i18n/catalog"
import formulas from "../js/music/formulas.json"

const formulaIntervals = (id: string): number[] =>
  (formulas.scales as Record<string, {intervals: number[]}>)[id].intervals

describe("stringNames", () => {
  it("lists the three tunings", () => {
    expect([...TUNINGS]).toEqual(["standard", "drop_d", "half_step_down"])
  })

  it("names the strings top to bottom for each tuning", () => {
    expect(stringNames("standard").join(" ")).toBe("e B G D A E")
    expect(stringNames("drop_d").join(" ")).toBe("e B G D A D")
    expect(stringNames("half_step_down").join(" ")).toBe("e♭ B♭ G♭ D♭ A♭ E♭")
  })

  it("always gives six strings", () => {
    for (const tuning of TUNINGS) expect(stringNames(tuning)).toHaveLength(6)
  })
})

// Independently written formulas (not read from formulas.json).
const SCALE_SETS: Record<string, number[]> = {
  major: [0, 2, 4, 5, 7, 9, 11],
  dorian: [0, 2, 3, 5, 7, 9, 10],
  phrygian: [0, 1, 3, 5, 7, 8, 10],
  lydian: [0, 2, 4, 6, 7, 9, 11],
  mixolydian: [0, 2, 4, 5, 7, 9, 10],
  minor: [0, 2, 3, 5, 7, 8, 10],
  locrian: [0, 1, 3, 5, 6, 8, 10],
  harmonic_minor: [0, 2, 3, 5, 7, 8, 11],
  melodic_minor: [0, 2, 3, 5, 7, 9, 11],
  minor_pentatonic: [0, 3, 5, 7, 10],
  major_pentatonic: [0, 2, 4, 7, 9],
  blues: [0, 3, 5, 6, 7, 10],
}
const CHORD_SETS: Record<string, number[]> = {
  major: [0, 4, 7],
  minor: [0, 3, 7],
  diminished: [0, 3, 6],
  augmented: [0, 4, 8],
  sus2: [0, 2, 7],
  sus4: [0, 5, 7],
  maj7: [0, 4, 7, 11],
  dom7: [0, 4, 7, 10],
  min7: [0, 3, 7, 10],
  half_dim: [0, 3, 6, 10],
  dim7: [0, 3, 6, 9],
  min_maj7: [0, 3, 7, 11],
  maj6: [0, 4, 7, 9],
  min6: [0, 3, 7, 9],
  add9: [0, 2, 4, 7],
  dom9: [0, 2, 4, 7, 10],
}
const OPEN: Record<Tuning, number[]> = {
  standard: [4, 11, 7, 2, 9, 4],
  drop_d: [4, 11, 7, 2, 9, 2],
  half_step_down: [3, 10, 6, 1, 8, 3],
}

const cfg = (over: Partial<FretboardConfig>): FretboardConfig => ({...defaultConfig("scale"), ...over})

function expectedPositions(pitches: Set<number>, tuning: Tuning, strings = [1, 2, 3, 4, 5, 6]) {
  const out: string[] = []
  for (const s of strings) {
    for (let fret = 0; fret <= 17; fret++) {
      if (pitches.has((OPEN[tuning][s - 1] + fret) % 12)) out.push(`${s}:${fret}`)
    }
  }
  return out
}

const keys = (ps: Position[]) => ps.map((p) => `${p.string}:${p.fret}`)

describe("catalog order", () => {
  it("lists 12 scales and 16 chords", () => {
    expect(SCALES).toHaveLength(12)
    expect(CHORDS).toHaveLength(16)
    expect([...SCALES].sort()).toEqual(Object.keys(SCALE_SETS).sort())
    expect([...CHORDS].sort()).toEqual(Object.keys(CHORD_SETS).sort())
  })
})

describe("openPitches and noteKey", () => {
  it("matches the open strings of each tuning", () => {
    for (const tuning of TUNINGS) expect([...openPitches(tuning)]).toEqual(OPEN[tuning])
  })

  it("names pitch classes with sharps", () => {
    expect(noteKey(0)).toBe("fretboard.note.c")
    expect(noteKey(1)).toBe("fretboard.note.cs")
    expect(noteKey(11)).toBe("fretboard.note.b")
    expect(noteKey(12)).toBe("fretboard.note.c")
  })
})

describe("positions (SC-001 sweep)", () => {
  it("marks exactly the scale pitches for every root, scale and tuning", () => {
    for (const tuning of TUNINGS) {
      for (let root = 0; root < 12; root++) {
        for (const scale of SCALES) {
          const pitches = new Set(SCALE_SETS[scale].map((i) => (root + i) % 12))
          const ps = positions(cfg({mode: "scale", root, scale}), tuning)
          expect(keys(ps)).toEqual(expectedPositions(pitches, tuning))
          expect(new Set(ps.map((p) => p.pitch))).toEqual(pitches)
        }
      }
    }
  })

  it("marks exactly the chord pitches for every root, chord and tuning", () => {
    for (const tuning of TUNINGS) {
      for (let root = 0; root < 12; root++) {
        for (const chord of CHORDS) {
          const pitches = new Set(CHORD_SETS[chord].map((i) => (root + i) % 12))
          const ps = positions(cfg({mode: "chord", root, chord}), tuning)
          expect(keys(ps)).toEqual(expectedPositions(pitches, tuning))
        }
      }
    }
  })

  it("only uses enabled strings and frets 0–17", () => {
    const ps = positions(cfg({strings: [true, true, true, true, true, false]}), "standard")
    expect(ps.some((p) => p.string === 6)).toBe(false)
    expect(Math.max(...ps.map((p) => p.fret))).toBeLessThanOrEqual(17)
    expect(positions(cfg({strings: [false, false, false, false, false, false]}), "standard")).toEqual([])
  })

  it("includes extras as kind extra", () => {
    const ps = positions(cfg({root: 9, scale: "minor_pentatonic", extras: [11]}), "standard")
    const extra = ps.filter((p) => p.kind === "extra")
    expect(extra.length).toBeGreaterThan(0)
    expect(new Set(extra.map((p) => p.interval))).toEqual(new Set([11]))
  })

  it("flags highlights, always including the root", () => {
    const ps = positions(cfg({root: 9, scale: "minor_pentatonic", highlights: [3]}), "standard")
    const flagged = new Set(ps.filter((p) => p.highlighted).map((p) => p.interval))
    expect(flagged).toEqual(new Set([0, 3]))
  })
})

describe("labels and families", () => {
  it("A minor pentatonic: ♭3 is the C, family third", () => {
    const ps = positions(cfg({root: 9, scale: "minor_pentatonic"}), "standard")
    expect(new Set(ps.map((p) => p.label))).toEqual(new Set(["1", "♭3", "4", "5", "♭7"]))
    for (const p of ps.filter((x) => x.pitch === 0)) {
      expect(p.label).toBe("♭3")
      expect(p.family).toBe("third")
    }
  })

  it("C lydian: F♯ is ♯4, family other", () => {
    const ps = positions(cfg({root: 0, scale: "lydian"}), "standard")
    for (const p of ps.filter((x) => x.pitch === 6)) {
      expect(p.label).toBe("♯4")
      expect(p.family).toBe("other")
    }
  })

  it("C augmented: G♯ is ♯5, family fifth", () => {
    const ps = positions(cfg({mode: "chord", root: 0, chord: "augmented"}), "standard")
    for (const p of ps.filter((x) => x.pitch === 8)) {
      expect(p.label).toBe("♯5")
      expect(p.family).toBe("fifth")
    }
  })

  it("C dim7: A is ♭♭7, family seventh", () => {
    const c = cfg({mode: "chord", root: 0, chord: "dim7"})
    for (const p of positions(c, "standard").filter((x) => x.pitch === 9)) {
      expect(p.label).toBe("♭♭7")
      expect(p.family).toBe("seventh")
    }
    expect(hasSeventh(c)).toBe(true)
  })

  it("add9 and dom9 label the second as 9", () => {
    expect(intervalLabel(cfg({mode: "chord", chord: "add9"}), 2)).toBe("9")
    expect(intervalLabel(cfg({mode: "chord", chord: "dom9"}), 2)).toBe("9")
    expect(family("9")).toBe("other")
  })

  it("family covers every label", () => {
    expect(family("1")).toBe("root")
    expect(["♭3", "3"].map(family)).toEqual(["third", "third"])
    expect(["♭5", "5", "♯5"].map(family)).toEqual(["fifth", "fifth", "fifth"])
    expect(["♭♭7", "♭7", "7"].map(family)).toEqual(["seventh", "seventh", "seventh"])
    expect(["♭2", "2", "4", "♭6", "6", "♯4"].map(family)).toEqual(Array(6).fill("other"))
  })
})

describe("scale + chord layers", () => {
  const both = cfg({mode: "both", root: 0, scale: "major", chord: "min7", chord_root: 9})

  it("counts intervals from the chord root, chord wins over scale", () => {
    const kinds = base(both)
    expect(kinds.get(3)).toBe("chord")
    expect(kinds.get(5)).toBe("scale")
    expect(kinds.get(2)).toBe("scale")
    const ps = positions(both, "standard")
    const c = ps.find((p) => p.pitch === 0)!
    expect(c.interval).toBe(3)
    expect(c.kind).toBe("chord")
    expect(ps.find((p) => p.pitch === 2)?.kind).toBe("scale")
    const b = ps.find((p) => p.pitch === 11)!
    expect(b.interval).toBe(2)
    expect(b.kind).toBe("scale")
    expect(b.label).toBe("2")
  })
})

describe("crop", () => {
  const at = (...frets: number[]): Position[] =>
    frets.map((fret) => ({string: 1, fret, pitch: 0, interval: 0, kind: "scale", label: "1", family: "root", highlighted: true}))

  it("keeps at least five frets", () => {
    expect(crop(at(5, 8))).toEqual({from: 5, to: 9})
    expect(crop(at(0))).toEqual({from: 0, to: 4})
  })

  it("stays inside 0–17", () => {
    expect(crop(at(15, 16))).toEqual({from: 13, to: 17})
  })

  it("keeps wide ranges", () => {
    expect(crop(at(2, 12))).toEqual({from: 2, to: 12})
  })

  it("is null without positions", () => {
    expect(crop([])).toBeNull()
  })
})

describe("diagramName", () => {
  it("names scale, chord and layers", () => {
    document.documentElement.lang = "en"
    expect(diagramName(cfg({root: 9, scale: "minor_pentatonic"}), t)).toBe("A Minor pentatonic")
    expect(diagramName(cfg({mode: "chord", root: 4, chord: "dom7"}), t)).toBe("E Dominant 7th")
    expect(
      diagramName(cfg({mode: "both", root: 0, scale: "major", chord: "min7", chord_root: 9}), t),
    ).toBe("A Minor 7th over C Major (Ionian)")
  })
})

describe("seventhToAdd and hasSeventh", () => {
  it("picks ♭7 when a minor third is shown, else 7", () => {
    const pick = (chord: string) => seventhToAdd(cfg({mode: "chord", chord: chord as never}))
    expect(pick("diminished")).toBe(10)
    expect(pick("augmented")).toBe(11)
    expect(pick("maj6")).toBe(11)
    expect(pick("min6")).toBe(10)
    expect(pick("sus4")).toBe(11)
  })

  it("detects a shown seventh", () => {
    expect(hasSeventh(cfg({mode: "chord", chord: "major"}))).toBe(false)
    expect(hasSeventh(cfg({mode: "chord", chord: "maj7"}))).toBe(true)
    expect(hasSeventh(cfg({mode: "chord", chord: "major", extras: [10]}))).toBe(true)
  })
})

describe("fret range region", () => {
  const withRegion = (region: Partial<FretboardConfig["region"]>, change: Partial<FretboardConfig> = {}) => {
    const c = defaultConfig("scale")
    return {...c, ...change, region: {...c.region, ...region}}
  }

  it("covers 0-17 for the whole neck and the stored range for frets", () => {
    expect(regionFrets(withRegion({}), "standard")).toEqual({from: 0, to: 17})
    expect(regionFrets(withRegion({kind: "frets", from: 5, to: 8}), "standard")).toEqual({from: 5, to: 8})
  })

  it("marks only the C major notes on frets 5-8", () => {
    const all = positions(withRegion({}), "standard")
    const cropped = positions(withRegion({kind: "frets", from: 5, to: 8}), "standard")
    expect(cropped.length).toBeGreaterThan(0)
    expect(cropped.every((p) => p.fret >= 5 && p.fret <= 8)).toBe(true)
    expect(cropped).toEqual(all.filter((p) => p.fret >= 5 && p.fret <= 8))
  })

  it("supports a single fret", () => {
    const ps = positions(withRegion({kind: "frets", from: 5, to: 5}), "standard")
    expect(ps.length).toBeGreaterThan(0)
    expect(ps.every((p) => p.fret === 5)).toBe(true)
  })

  it("keeps the frets when a string is off", () => {
    const c = withRegion({kind: "frets", from: 5, to: 8}, {strings: [true, true, true, true, true, false]})
    expect(regionFrets(c, "standard")).toEqual({from: 5, to: 8})
    expect(positions(c, "standard").every((p) => p.string !== 6)).toBe(true)
  })

  it("keeps the other region values stored when the kind is whole", () => {
    expect(positions(withRegion({kind: "whole", from: 5, to: 8}), "standard")).toEqual(positions(withRegion({}), "standard"))
  })
})

describe("CAGED region", () => {
  const caged = (root: number, shape: FretboardConfig["region"]["shape"], change: Partial<FretboardConfig> = {}) => {
    const c = defaultConfig("scale")
    return {...c, root, ...change, region: {...c.region, kind: "caged" as const, shape}}
  }

  it("matches the fixed cases", () => {
    expect(regionFrets(caged(7, "E"), "standard")).toEqual({from: 3, to: 7})
    expect(regionFrets(caged(9, "A", {scale: "minor"}), "standard")).toEqual({from: 0, to: 4})
    expect(regionFrets(caged(2, "C"), "standard")).toEqual({from: 2, to: 6})
    expect(regionFrets(caged(11, "A"), "standard")).toEqual({from: 2, to: 6})
    expect(regionFrets(caged(7, "G"), "standard")).toEqual({from: 0, to: 4})
  })

  it("follows the tuning", () => {
    expect(regionFrets(caged(7, "E"), "half_step_down")).toEqual({from: 4, to: 8})
    expect(regionFrets(caged(7, "E"), "drop_d")).toEqual({from: 3, to: 7})
  })

  it("uses the chord root in layers", () => {
    const c = caged(0, "A", {mode: "both", chord_root: 9})
    expect(regionFrets(c, "standard")).toEqual({from: 0, to: 4})
  })

  it("places the E shape root on fret 3 of strings 6 and 1 for G", () => {
    const roots = positions(caged(7, "E"), "standard").filter((p) => p.family === "root" && p.fret === 3)
    expect(roots.map((p) => p.string).sort()).toEqual([1, 6])
  })

  it("is allowed in every mode", () => {
    for (const mode of ["scale", "chord", "both"] as const) {
      const c = caged(7, "E", {mode, chord_root: 7})
      expect(regionFrets(c, "standard")).toEqual({from: 3, to: 7})
      expect(positions(c, "standard").every((p) => p.fret >= 3 && p.fret <= 7)).toBe(true)
    }
  })

  it("sweeps 12 roots x 5 shapes x 3 tunings (SC-001)", () => {
    for (const tuning of TUNINGS) {
      for (let root = 0; root < 12; root++) {
        for (const shape of ["C", "A", "G", "E", "D"] as const) {
          const c = caged(root, shape)
          const {from, to} = regionFrets(c, tuning)
          expect(to - from).toBe(4)
          expect(to).toBeLessThanOrEqual(15)
          expect(from).toBe(cagedShift(c, tuning))
          const whole = positions({...c, region: {...c.region, kind: "whole"}}, tuning)
          const expected = whole.filter((p) => p.fret >= from && p.fret <= to)
          expect(positions(c, tuning)).toEqual(expected)
        }
      }
    }
  })
})

describe("Notes per string region", () => {
  const nps = (root: number, scale: FretboardConfig["scale"], position: number, change: Partial<FretboardConfig> = {}) => {
    const c = defaultConfig("scale")
    return {...c, root, scale, ...change, region: {...c.region, kind: "nps" as const, position}}
  }

  it("starts F melodic minor position 7 on string 6 fret 12, frets 11–17", () => {
    const c = nps(5, "melodic_minor", 7)
    const pattern = npsPattern(c, "standard")
    expect(pattern[0]).toEqual({string: 6, fret: 12})
    expect(regionFrets(c, "standard")).toEqual({from: 11, to: 17})
    expect(npsPositionCount(c)).toBe(7)
  })

  it("plays A minor position 1 as 5, 7, 8 on string 6", () => {
    const c = nps(9, "minor", 1)
    const pattern = npsPattern(c, "standard")
    expect(pattern.filter((p) => p.string === 6).map((p) => p.fret)).toEqual([5, 7, 8])
    for (let string = 1; string <= 6; string++) expect(pattern.filter((p) => p.string === string)).toHaveLength(3)
  })

  it("uses two notes per string and five positions for pentatonics", () => {
    const c = nps(9, "minor_pentatonic", 1)
    expect(npsPerString(c)).toBe(2)
    expect(npsPositionCount(c)).toBe(5)
    expect(npsPattern(c, "standard")).toHaveLength(12)
  })

  it("is unavailable for chord, layers and blues only", () => {
    expect(npsAvailable(nps(0, "major", 1, {mode: "chord"}))).toBe(false)
    expect(npsAvailable(nps(0, "major", 1, {mode: "both"}))).toBe(false)
    expect(npsAvailable(nps(0, "blues", 1))).toBe(false)
    expect(SCALES.filter((id) => id !== "blues").every((id) => npsAvailable(nps(0, id, 1)))).toBe(true)
  })

  it("filters positions to the pattern", () => {
    const c = nps(9, "minor", 1)
    const keys = new Set(npsPattern(c, "standard").map((p) => `${p.string}:${p.fret}`))
    const marked = positions(c, "standard")
    expect(marked.length).toBeGreaterThan(0)
    expect(marked.every((p) => keys.has(`${p.string}:${p.fret}`))).toBe(true)
  })

  it("sweeps every scale, root, position and tuning (SC-001)", () => {
    for (const tuning of TUNINGS) {
      for (const scale of SCALES.filter((id) => id !== "blues")) {
        for (let root = 0; root < 12; root++) {
          const base = nps(root, scale, 1)
          const count = npsPositionCount(base)
          const perString = npsPerString(base)
          for (let position = 1; position <= count; position++) {
            const c = nps(root, scale, position)
            const pattern = npsPattern(c, tuning)
            for (let string = 1; string <= 6; string++) {
              expect(pattern.filter((p) => p.string === string)).toHaveLength(perString)
            }
            const open = openMidi(tuning)
            const midi = (p: {string: number; fret: number}) => open[6 - p.string] + p.fret
            expect(pattern.every((p) => p.fret >= 0 && p.fret <= 17)).toBe(true)
            const ascending = pattern.map(midi)
            expect(ascending.every((v, i) => i === 0 || v > ascending[i - 1])).toBe(true)
            const degree = (formulaIntervals(scale)[position - 1] + root) % 12
            expect(ascending[0] % 12).toBe(degree)
            const pitches = ascending
            expect(pitches.length).toBe(6 * perString)
          }
        }
      }
    }
  })
})

describe("manual drawings (feature 024)", () => {
  const manual = (overrides: Partial<FretboardConfig> = {}): FretboardConfig => ({
    ...defaultConfig("manual"),
    root: 9,
    ...overrides,
  })
  const one = (config: FretboardConfig, tuning: Tuning = "standard"): Position => {
    const [first] = positions(config, tuning)
    return first
  }

  it("lists the mark types in button order", () => {
    expect([...MARK_TYPES]).toEqual(["note", "root", "third", "fifth", "seventh", "highlight"])
  })

  it("manualLabel keeps ♯5 and ♭♭7 only for fifth and seventh marks", () => {
    expect(manualLabel("fifth", 8)).toBe("♯5")
    expect(manualLabel("seventh", 9)).toBe("♭♭7")
    expect(manualLabel("note", 8)).toBe("♭6")
    expect(manualLabel("third", 9)).toBe("6")
    expect(manualLabel("fifth", 7)).toBe("5")
    expect(manualLabel("seventh", 10)).toBe("♭7")
    expect(manualLabel("root", 0)).toBe("1")
  })

  it.each([
    {mark: {string: 6, fret: 5, type: "root"}, label: "1", note: 9, root: 9, tuning: "standard"},
    {mark: {string: 5, fret: 4, type: "third"}, label: "3", note: 1, root: 9, tuning: "standard"},
    {mark: {string: 3, fret: 7, type: "highlight"}, label: "4", note: 2, root: 9, tuning: "standard"},
    {mark: {string: 2, fret: 13, type: "third"}, label: "♭3", note: 0, root: 9, tuning: "standard"},
    {mark: {string: 4, fret: 6, type: "fifth"}, label: "♯5", note: 8, root: 0, tuning: "standard"},
    {mark: {string: 6, fret: 5, type: "note"}, label: "7", note: 8, root: 9, tuning: "half_step_down"},
  ] as const)("computes $label for $mark", ({mark, label, note, root, tuning}) => {
    const p = one(manual({root, marks: [{...mark}]}), tuning)
    expect(p.label).toBe(label)
    expect(p.pitch).toBe(note)
    expect(p.mark).toBe(mark.type)
    expect(p.highlighted).toBe(mark.type !== "note")
    expect(p.kind).toBe("chord")
  })

  it("orders positions string 1 first, then fret ascending, and sets the family", () => {
    const marks = [
      {string: 6, fret: 5, type: "root"},
      {string: 1, fret: 9, type: "seventh"},
      {string: 1, fret: 2, type: "highlight"},
    ] as const
    const ps = positions(manual({marks: marks.map((m) => ({...m}))}), "standard")
    expect(ps.map((p) => [p.string, p.fret])).toEqual([
      [1, 2],
      [1, 9],
      [6, 5],
    ])
    expect(ps.map((p) => p.family)).toEqual(["other", "seventh", "root"])
  })

  it("skips marks on strings that are off", () => {
    const marks = [
      {string: 1, fret: 1, type: "note"},
      {string: 2, fret: 1, type: "note"},
    ] as const
    const strings = [true, false, true, true, true, true]
    expect(positions(manual({strings, marks: marks.map((m) => ({...m}))}), "standard")).toHaveLength(1)
  })

  it("ignores the stored region and covers the whole neck", () => {
    const region = {kind: "frets", from: 3, to: 5, shape: "E", position: 1} as const
    const config = manual({region, marks: [{string: 1, fret: 12, type: "note"}]})
    expect(positions(config, "standard")).toHaveLength(1)
    expect(regionFrets(config, "standard")).toEqual({from: 0, to: 17})
    expect(inRegion(config, "standard")(3, 17)).toBe(true)
  })

  it("an empty drawing has no positions", () => {
    expect(positions(manual(), "standard")).toEqual([])
  })

  it("crop follows the marks", () => {
    const at = (fret: number) => ({string: 1, fret, type: "note"}) as const
    const crops = (frets: number[]) =>
      crop(positions(manual({marks: frets.map((f) => ({...at(f)}))}), "standard"))
    expect(crops([5, 7])).toEqual({from: 5, to: 9})
    expect(crops([16])).toEqual({from: 13, to: 17})
    expect(crops([])).toBeNull()
  })

  it("diagramName is the trimmed name or the default", () => {
    expect(diagramName(manual({name: "  Lick 1  "}), t)).toBe("Lick 1")
    expect(diagramName(manual({name: "   "}), t)).toBe(t("fretboard.manual.default_name"))
    expect(diagramName(manual(), t)).toBe(t("fretboard.manual.default_name"))
  })
})

describe("tuner targets", () => {
  // data-model.md § 3, strings 6 → 1.
  const TABLE: Record<Tuning, number[]> = {
    standard: [82.41, 110.0, 146.83, 196.0, 246.94, 329.63],
    drop_d: [73.42, 110.0, 146.83, 196.0, 246.94, 329.63],
    half_step_down: [77.78, 103.83, 138.59, 185.0, 233.08, 311.13],
  }

  it("matches the 18 string targets of the data model", () => {
    for (const tuning of TUNINGS) {
      TABLE[tuning].forEach((hz, index) => {
        const string = (6 - index) as 1 | 2 | 3 | 4 | 5 | 6
        expect(stringTarget(tuning, string).frequency).toBeCloseTo(hz, 2)
      })
    }
  })

  it("derives midi and pitch class from the open strings", () => {
    expect(stringTarget("standard", 6)).toMatchObject({midi: 40, pc: 4})
    expect(stringTarget("drop_d", 6)).toMatchObject({midi: 38, pc: 2})
    expect(stringTarget("half_step_down", 1)).toMatchObject({midi: 63, pc: 3})
  })

  it("uses flat spelling only in half-step down", () => {
    expect(spellingFor("standard")).toBe("sharp")
    expect(spellingFor("drop_d")).toBe("sharp")
    expect(spellingFor("half_step_down")).toBe("flat")
    expect(noteKey(3)).toBe("fretboard.note.ds")
    expect(noteKey(3, "sharp")).toBe("fretboard.note.ds")
    expect(noteKey(3, "flat")).toBe("fretboard.note.eb")
    expect(noteKey(4, "flat")).toBe("fretboard.note.e")
  })

  it("round-trips midi and frequency", () => {
    expect(midiFrequency(69)).toBe(440)
    for (let midi = 28; midi <= 90; midi++) expect(nearestMidi(midiFrequency(midi))).toBe(midi)
    expect(nearestMidi(445)).toBe(69)
    expect(nearestMidi(454)).toBe(70)
  })
})

describe("accidental and octaveOf (Note Reader)", () => {
  it("changes octave at C", () => {
    expect(octaveOf(59)).toBe(3)
    expect(octaveOf(60)).toBe(4)
    expect(octaveOf(40)).toBe(2)
    expect(octaveOf(69)).toBe(4)
    expect(octaveOf(12)).toBe(0)
  })

  it("spells the five accidental pitch classes with sharps", () => {
    const sharps = [1, 3, 6, 8, 10].map(pc => accidental(pc, "sharp"))
    expect(sharps).toEqual([
      {letter: "c", symbol: "♯"},
      {letter: "d", symbol: "♯"},
      {letter: "f", symbol: "♯"},
      {letter: "g", symbol: "♯"},
      {letter: "a", symbol: "♯"},
    ])
  })

  it("spells the five accidental pitch classes with flats", () => {
    const flats = [1, 3, 6, 8, 10].map(pc => accidental(pc, "flat"))
    expect(flats).toEqual([
      {letter: "d", symbol: "♭"},
      {letter: "e", symbol: "♭"},
      {letter: "g", symbol: "♭"},
      {letter: "a", symbol: "♭"},
      {letter: "b", symbol: "♭"},
    ])
  })

  it("leaves the seven naturals bare in both spellings", () => {
    const letters = [0, 2, 4, 5, 7, 9, 11]
    for (const spelling of ["sharp", "flat"] as const) {
      expect(letters.map(pc => accidental(pc, spelling))).toEqual(
        ["c", "d", "e", "f", "g", "a", "b"].map(letter => ({letter, symbol: ""})),
      )
    }
  })

  it("wraps a pitch class outside 0…11", () => {
    expect(accidental(12, "sharp")).toEqual({letter: "c", symbol: ""})
    expect(accidental(-2, "flat")).toEqual({letter: "b", symbol: "♭"})
  })
})
