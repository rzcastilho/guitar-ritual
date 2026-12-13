// The seven common chords of the design source (Exercicio.dc.html, `presets`), in the stored shape.
// Fixed fingerings: no pitch is computed from them (R-04).

import type {Chord, StringState} from "../../js/chords/model"

const M: StringState = {state: "muted"}
const O: StringState = {state: "open"}
const f = (row: number, finger?: number): StringState =>
  finger === undefined ? {state: "fretted", row} : {state: "fretted", row, finger}

export const PRESET_NAMES = ["C", "G", "D", "Am", "Em", "F", "Bm"] as const
export type PresetName = (typeof PRESET_NAMES)[number]

export const PRESETS: Record<PresetName, Chord> = {
  C: {name: "C", starting_fret: 1, strings: [M, f(3, 3), f(2, 2), O, f(1, 1), O], barre: null},
  G: {name: "G", starting_fret: 1, strings: [f(3, 2), f(2, 1), O, O, O, f(3, 3)], barre: null},
  D: {name: "D", starting_fret: 1, strings: [M, M, O, f(2, 1), f(3, 3), f(2, 2)], barre: null},
  Am: {name: "Am", starting_fret: 1, strings: [M, O, f(2, 2), f(2, 3), f(1, 1), O], barre: null},
  Em: {name: "Em", starting_fret: 1, strings: [O, f(2, 2), f(2, 3), O, O, O], barre: null},
  F: {
    name: "F",
    starting_fret: 1,
    strings: [f(1, 1), f(3, 3), f(3, 4), f(2, 2), f(1, 1), f(1, 1)],
    barre: {row: 1, from: 6},
  },
  Bm: {
    name: "Bm",
    starting_fret: 2,
    strings: [M, f(1, 1), f(3, 3), f(3, 4), f(2, 2), f(1, 1)],
    barre: {row: 1, from: 5},
  },
}
