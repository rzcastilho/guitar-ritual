import {describe, expect, it} from "vitest"
import {positions} from "../js/music/theory"
import {
  defaultConfig,
  fromPayload,
  normalize,
  serialize,
  setChord,
  setChordRoot,
  setMode,
  setRoot,
  setScale,
  setTuning,
  setLabel,
  toggleMirror,
  toggleString,
  addSeventh,
  canAddSeventh,
  canHighlightFamily,
  clearExtras,
  highlightAll,
  highlightFamily,
  moveFocus,
  toggleExtra,
  toggleHighlight,
  type FretboardConfig,
  type FretboardState,
} from "../js/fretboard/model"

const blank = (): FretboardState => fromPayload(null)
const config = (state: FretboardState): FretboardConfig => state.config as FretboardConfig

describe("setMode", () => {
  it("uses the default configuration for the first non-Blank pick", () => {
    const state = setMode(blank(), "scale")
    expect(state.config).toEqual(defaultConfig("scale"))
    expect(config(state).highlights).toEqual([0])
  })

  it("restores the same configuration after a Blank round trip", () => {
    let state = setMode(blank(), "scale")
    state = setScale(setRoot(state, 9), "minor_pentatonic")
    state = {...state, config: {...config(state), extras: [2], highlights: [0, 2]}}
    const before = config(state)
    const blanked = setMode(state, "blank")
    expect(blanked.config).toBeNull()
    expect(config(setMode(blanked, "scale"))).toEqual(before)
  })

  it("takes the root as both roots when going from scale to layers, chord major", () => {
    const state = setMode(setRoot(setMode(blank(), "scale"), 9), "both")
    expect(config(state)).toMatchObject({mode: "both", root: 9, chord_root: 9, chord: "major"})
  })

  it("takes the chord root as the root when going from layers to chord", () => {
    let state = setMode(setMode(blank(), "scale"), "both")
    state = setChordRoot(state, 4)
    expect(config(setMode(state, "chord"))).toMatchObject({mode: "chord", root: 4})
  })

  it("takes the root as the chord root when going from chord to layers", () => {
    const state = setMode(setRoot(setMode(blank(), "chord"), 7), "both")
    expect(config(state)).toMatchObject({root: 7, chord_root: 7})
  })

  it("keeps lastConfig while Blank", () => {
    const state = setMode(setMode(blank(), "chord"), "blank")
    expect(state.lastConfig).toEqual(defaultConfig("chord"))
  })
})

describe("field setters", () => {
  it("absorbs extras that become part of the base and keeps their highlight", () => {
    let state = setScale(setRoot(setMode(blank(), "scale"), 9), "minor_pentatonic")
    state = {...state, config: {...config(state), extras: [2], highlights: [0, 2]}}
    const next = setScale(state, "minor")
    expect(config(next).extras).toEqual([])
    expect(config(next).highlights).toEqual([0, 2])
  })

  it("drops highlights of intervals no longer shown", () => {
    let state = setMode(blank(), "scale")
    state = {...state, config: {...config(state), highlights: [0, 11]}}
    expect(config(setScale(state, "minor_pentatonic")).highlights).toEqual([0])
  })

  it("changes the chord root and the chord", () => {
    const state = setChord(setChordRoot(setMode(setMode(blank(), "scale"), "both"), 2), "min7")
    expect(config(state)).toMatchObject({chord_root: 2, chord: "min7"})
  })

  it("ignores pick changes while Blank", () => {
    expect(setRoot(blank(), 3).config).toBeNull()
    expect(setChord(blank(), "min7").config).toBeNull()
  })

  it("setTuning changes only the tuning", () => {
    const state = setMode(blank(), "scale")
    const next = setTuning(state, "drop_d")
    expect(next.tuning).toBe("drop_d")
    expect(next.config).toEqual(state.config)
  })
})

describe("serialize", () => {
  it("is blank for no diagram", () => {
    expect(serialize(blank())).toBe("blank")
  })

  it("equals the normalized configuration with keys in stored order", () => {
    const state = setMode(blank(), "scale")
    expect(serialize(state)).toBe(
      '{"mode":"scale","root":0,"scale":"major","chord":"major","chord_root":0,"extras":[],"highlights":[0],"strings":[true,true,true,true,true,true],"label":"interval","mirrored":false}',
    )
  })

  it("is idempotent under normalize", () => {
    const messy = {...defaultConfig("scale"), extras: [1, 1, 0], highlights: [5, 1, 0, 10]}
    const once = normalize(messy)
    expect(normalize(once)).toEqual(once)
    expect(once.extras).toEqual([1])
    expect(once.highlights).toEqual([0, 1, 5])
  })
})

const scaleState = (root: number, scale: FretboardConfig["scale"]) =>
  setScale(setRoot(setMode(blank(), "scale"), root), scale)
const chordState = (chord: FretboardConfig["chord"]) => setChord(setMode(blank(), "chord"), chord)

describe("extras and highlights", () => {
  it("drops a covered extra when the scale grows but keeps its highlight", () => {
    let state = scaleState(9, "minor_pentatonic")
    state = toggleHighlight(toggleExtra(state, 2), 2)
    expect(config(state).extras).toEqual([2])
    state = setScale(state, "minor")
    expect(config(state).extras).toEqual([])
    expect(config(state).highlights).toContain(2)
  })

  it("toggles an extra and removes its highlight with it", () => {
    let state = toggleHighlight(toggleExtra(scaleState(9, "minor_pentatonic"), 11), 11)
    expect(config(state)).toMatchObject({extras: [11], highlights: [0, 11]})
    state = toggleExtra(state, 11)
    expect(config(state)).toMatchObject({extras: [], highlights: [0]})
  })

  it("ignores toggling a base interval as an extra", () => {
    const state = scaleState(9, "minor_pentatonic")
    expect(toggleExtra(state, 3)).toBe(state)
  })

  it("keeps the root highlighted and refuses hidden intervals", () => {
    const state = scaleState(9, "minor_pentatonic")
    expect(toggleHighlight(state, 0)).toBe(state)
    expect(toggleHighlight(state, 1)).toBe(state)
    expect(config(toggleHighlight(state, 3)).highlights).toEqual([0, 3])
    expect(config(toggleHighlight(toggleHighlight(state, 3), 3)).highlights).toEqual([0])
  })

  it("highlights a family and disables the shortcut when none is shown", () => {
    const state = scaleState(9, "minor_pentatonic")
    expect(config(highlightFamily(state, "third")).highlights).toContain(3)
    const sus2 = chordState("sus2")
    expect(canHighlightFamily(sus2, "third")).toBe(false)
    expect(highlightFamily(sus2, "third")).toBe(sus2)
  })

  it("highlights all shown intervals and clears the extras", () => {
    let state = toggleExtra(scaleState(9, "minor_pentatonic"), 11)
    state = highlightAll(state)
    expect(config(state).highlights).toEqual([0, 3, 5, 7, 10, 11])
    state = clearExtras(state)
    expect(config(state)).toMatchObject({extras: [], highlights: [0]})
  })

  it("shortcuts only add highlights", () => {
    let state = toggleHighlight(scaleState(0, "major"), 4)
    state = highlightFamily(state, "fifth")
    expect(config(state).highlights).toEqual([0, 4, 7])
  })
})

describe("addSeventh", () => {
  const added = (chord: FretboardConfig["chord"]) => {
    const state = chordState(chord)
    return canAddSeventh(state) ? config(addSeventh(state)) : null
  }

  it.each([
    ["diminished", 10],
    ["augmented", 11],
    ["maj6", 11],
    ["min6", 10],
    ["sus4", 11],
  ] as const)("%s adds and highlights %i", (chord, interval) => {
    expect(added(chord)).toMatchObject({extras: [interval], highlights: [0, interval]})
  })

  it("is not offered when a seventh is already shown, dim7 included", () => {
    expect(canAddSeventh(chordState("dim7"))).toBe(false)
    expect(canAddSeventh(chordState("maj7"))).toBe(false)
    const state = chordState("dim7")
    expect(addSeventh(state)).toBe(state)
  })
})

describe("strings, label, mirror, tuning", () => {
  it("toggles strings, label and mirror and keeps the rest", () => {
    let state = setMode(blank(), "scale")
    state = toggleString(state, 3)
    expect(config(state).strings).toEqual([true, true, false, true, true, true])
    state = toggleString(state, 3)
    expect(config(state).strings.every(Boolean)).toBe(true)
    state = setLabel(toggleMirror(state), "note")
    expect(config(state)).toMatchObject({label: "note", mirrored: true, mode: "scale"})
    expect(toggleString(state, 7)).toBe(state)
  })

  it("does nothing in Blank", () => {
    const state = blank()
    expect(toggleString(state, 1)).toBe(state)
    expect(toggleMirror(state)).toBe(state)
    expect(setLabel(state, "note")).toBe(state)
  })

  it("allows every string off, giving no positions", () => {
    let state = setMode(blank(), "scale")
    for (let s = 1; s <= 6; s++) state = toggleString(state, s)
    expect(positions(config(state), state.tuning)).toHaveLength(0)
  })

  it("recomputes positions on a tuning change", () => {
    const state = setMode(blank(), "scale")
    const drop = setTuning(state, "drop_d")
    expect(config(drop)).toEqual(config(state))
    const open = (s: FretboardState) =>
      positions(config(s), s.tuning).find((p) => p.string === 6 && p.fret === 0)?.pitch
    expect(open(state)).toBe(4)
    expect(open(drop)).toBe(2)
  })
})

describe("moveFocus", () => {
  const at = (string: number, fret: number, mirrored = false): FretboardState => {
    const state = setMode(blank(), "scale")
    return {
      ...state,
      config: {...config(state), mirrored},
      focus: {string, fret},
    }
  }

  it("moves one position with the arrows, string 1 on top", () => {
    expect(moveFocus(at(2, 5), "ArrowUp").focus).toEqual({string: 1, fret: 5})
    expect(moveFocus(at(2, 5), "ArrowDown").focus).toEqual({string: 3, fret: 5})
    expect(moveFocus(at(2, 5), "ArrowLeft").focus).toEqual({string: 2, fret: 4})
    expect(moveFocus(at(2, 5), "ArrowRight").focus).toEqual({string: 2, fret: 6})
  })

  it("stops at the edges and returns the same state", () => {
    for (const [state, key] of [
      [at(1, 3), "ArrowUp"],
      [at(6, 3), "ArrowDown"],
      [at(3, 0), "ArrowLeft"],
      [at(3, 17), "ArrowRight"],
    ] as const) {
      expect(moveFocus(state, key)).toBe(state)
    }
  })

  it("swaps Left and Right when mirrored", () => {
    expect(moveFocus(at(2, 5, true), "ArrowLeft").focus.fret).toBe(6)
    expect(moveFocus(at(2, 5, true), "ArrowRight").focus.fret).toBe(4)
    expect(moveFocus(at(2, 0, true), "ArrowRight")).toEqual(at(2, 0, true))
  })
})
