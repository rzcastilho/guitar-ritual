import {beforeEach, describe, expect, it} from "vitest"
import {chordAlt, stringAlt} from "../js/chords/alt"
import {realFret, type Chord} from "../js/chords/model"
import {PRESETS} from "./support/chord_presets"

beforeEach(() => {
  document.documentElement.lang = "en"
})

describe("chordAlt", () => {
  it("names all six strings, the finger and the barre", () => {
    const text = chordAlt(PRESETS.F)
    expect(text.startsWith("F: ")).toBe(true)
    for (const ordinal of ["6th", "5th", "4th", "3rd", "2nd", "1st"]) expect(text).toContain(`${ordinal} string`)
    expect(text).toContain("4th string at fret 3, F, finger 4")
    expect(text.endsWith("barre at fret 1")).toBe(true)
  })

  it("separates the phrases with semicolons", () => {
    expect(chordAlt(PRESETS.Am)).toBe(
      "Am: 6th string muted; 5th string open, A; 4th string at fret 2, E, finger 2; 3rd string at fret 2, A, finger 3; 2nd string at fret 1, C, finger 1; 1st string open, E",
    )
  })

  it("says nothing about a barre when there is none", () => {
    expect(chordAlt(PRESETS.C)).not.toContain("barre")
  })

  it("uses the real fret, starting_fret + row - 1", () => {
    expect(realFret(5, 3)).toBe(7)
    const high: Chord = {name: "B", starting_fret: 5, strings: [{state: "fretted", row: 3}, ...PRESETS.C.strings.slice(1).map(() => ({state: "open"}) as const)], barre: {row: 2, from: 6}}
    const text = chordAlt(high)
    expect(text).toContain("6th string at fret 7, B")
    expect(text).toContain("barre at fret 6")
  })

  it("has a phrase for a fretted string without a finger", () => {
    const chord: Chord = {...PRESETS.Em, strings: PRESETS.Em.strings.map((s) => (s.state === "fretted" ? {state: "fretted", row: s.row} : s))}
    expect(stringAlt(chord, 1)).toBe("5th string at fret 2, B")
  })

  it("names intervals in interval mode and the thumb", () => {
    const chord: Chord = {...PRESETS.Am, root: "A", variation: "m", strings: PRESETS.Am.strings.map((s, i) => (i === 3 ? {state: "fretted", row: 2, finger: "T"} : s)) as Chord["strings"]}
    expect(stringAlt(chord, 1, "intervals")).toBe("5th string open, 1")
    expect(stringAlt(chord, 3, "intervals")).toBe("3rd string at fret 2, 1, thumb")
    expect(stringAlt(chord, 4, "intervals")).toBe("2nd string at fret 1, ♭3, finger 1")
    expect(stringAlt(chord, 0, "intervals")).toBe("6th string muted")
  })
})
