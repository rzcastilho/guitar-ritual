import {describe, expect, it} from "vitest"
import {positions, regionFrets} from "../js/music/theory"
import {
  defaultConfig,
  fromPayload,
  normalize,
  serialize,
  setChord,
  setChordRoot,
  setFretFrom,
  setFretTo,
  setMode,
  setRegionKind,
  sameFretboard,
  setRoot,
  setScale,
  setPosition,
  setShape,
  stepPosition,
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
      '{"mode":"scale","root":0,"scale":"major","chord":"major","chord_root":0,"extras":[],"highlights":[0],"strings":[true,true,true,true,true,true],"label":"interval","mirrored":false,"region":{"kind":"whole","from":0,"to":17,"shape":"E","position":1}}',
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

describe("fret range region", () => {
  const scaleState = (): FretboardState => setMode(blank(), "scale")
  const region = (state: FretboardState) => config(state).region

  it("switching to Fret range starts at 0-17 and clears the notice", () => {
    const state = setRegionKind({...scaleState(), notice: "blues"}, "frets")
    expect(region(state)).toMatchObject({kind: "frets", from: 0, to: 17})
    expect(state.notice).toBeNull()
  })

  it("clamps the bounds to 0-17", () => {
    const frets = setRegionKind(scaleState(), "frets")
    expect(region(setFretFrom(frets, -1)).from).toBe(0)
    expect(region(setFretFrom(frets, 25)).from).toBe(17)
    expect(region(setFretTo(frets, 25)).to).toBe(17)
    expect(region(setFretTo(frets, -3)).to).toBe(0)
  })

  it("pushes the other bound so from never passes to", () => {
    let state = setFretTo(setFretFrom(setRegionKind(scaleState(), "frets"), 10), 17)
    state = setFretTo(state, 7)
    expect(region(state)).toMatchObject({from: 7, to: 7})
    state = setFretFrom(setFretTo(setFretFrom(state, 2), 5), 9)
    expect(region(state)).toMatchObject({from: 9, to: 9})
  })

  it("ignores non-finite values and Blank", () => {
    const frets = setRegionKind(scaleState(), "frets")
    expect(setFretFrom(frets, Number.NaN)).toBe(frets)
    expect(setFretTo(blank(), 5)).toEqual(blank())
    expect(setRegionKind(blank(), "frets")).toEqual(blank())
  })

  it("is a different diagram by value after a region change", () => {
    const whole = scaleState()
    const frets = setFretTo(setFretFrom(setRegionKind(whole, "frets"), 5), 8)
    expect(sameFretboard(config(whole), config(frets))).toBe(false)
    expect(sameFretboard(config(frets), config(setFretFrom(frets, 5)))).toBe(true)
    expect(JSON.parse(serialize(frets)).region).toEqual({kind: "frets", from: 5, to: 8, shape: "E", position: 1})
  })
})

describe("CAGED region", () => {
  const caged = (): FretboardState => setShape(setRegionKind(setMode(blank(), "scale"), "caged"), "E")

  it("sets the shape and clears the notice", () => {
    const state = setShape({...caged(), notice: "blues"}, "A")
    expect(config(state).region).toMatchObject({kind: "caged", shape: "A"})
    expect(state.notice).toBeNull()
    expect(setShape(blank(), "A")).toEqual(blank())
  })

  it("is a different diagram by value after a shape change", () => {
    const a = caged()
    expect(sameFretboard(config(a), config(setShape(a, "D")))).toBe(false)
    expect(JSON.parse(serialize(setShape(a, "D"))).region).toEqual({kind: "caged", from: 0, to: 17, shape: "D", position: 1})
  })

  it("recomputes the window on root, chord root and tuning changes", () => {
    let state = setRoot(caged(), 7)
    expect(regionFrets(config(state), state.tuning)).toEqual({from: 3, to: 7})
    state = setRoot(state, 9)
    expect(regionFrets(config(state), state.tuning)).toEqual({from: 5, to: 9})
    state = setTuning(setRoot(state, 7), "half_step_down")
    expect(regionFrets(config(state), state.tuning)).toEqual({from: 4, to: 8})
    const both = setChordRoot(setMode(caged(), "both"), 2)
    expect(regionFrets(config(both), both.tuning)).toEqual({from: 10, to: 14})
  })

  it("keeps CAGED in every mode", () => {
    for (const mode of ["chord", "both", "scale"] as const) {
      expect(config(setMode(caged(), mode)).region.kind).toBe("caged")
    }
  })
})

describe("Notes per string region", () => {
  const nps = (scale: FretboardConfig["scale"], position: number): FretboardState => {
    const state = setScale(setMode(blank(), "scale"), scale)
    const c = config(state)
    return {...state, config: {...c, region: {...c.region, kind: "nps", position}}}
  }
  const region = (state: FretboardState) => config(state).region

  it("falls back to Whole neck with a notice for blues, chord and layers", () => {
    const blues = setScale(nps("minor_pentatonic", 4), "blues")
    expect(region(blues)).toMatchObject({kind: "whole", position: 4})
    expect(blues.notice).toBe("blues")
    const chord = setMode(nps("major", 3), "chord")
    expect(region(chord).kind).toBe("whole")
    expect(chord.notice).toBe("chord")
    const both = setMode(nps("major", 3), "both")
    expect(region(both).kind).toBe("whole")
    expect(both.notice).toBe("both")
  })

  it("resets the position to 1 when a pentatonic has fewer positions, else keeps it", () => {
    const reset = setScale(nps("major", 7), "minor_pentatonic")
    expect(region(reset)).toMatchObject({kind: "nps", position: 1})
    expect(reset.notice).toBeNull()
    expect(region(setScale(nps("major", 4), "minor_pentatonic"))).toMatchObject({kind: "nps", position: 4})
  })

  it("leaves a fret range alone when the mode changes", () => {
    let state = setFretTo(setFretFrom(setRegionKind(setScale(setMode(blank(), "scale"), "major"), "frets"), 5), 8)
    const before = region(state)
    state = setMode(state, "chord")
    expect(region(state)).toEqual(before)
    expect(state.notice).toBeNull()
  })

  it("clears the notice on any region transition", () => {
    const fallen = setScale(nps("minor_pentatonic", 4), "blues")
    expect(setRegionKind(fallen, "frets").notice).toBeNull()
    expect(setShape(fallen, "A").notice).toBeNull()
    expect(setFretFrom(fallen, 2).notice).toBeNull()
  })

  it("is a different diagram after a fallback", () => {
    const before = nps("minor_pentatonic", 4)
    const after = setScale(before, "blues")
    expect(sameFretboard(before.config, after.config)).toBe(false)
  })

  it("resets a stored position beyond the pentatonic count when choosing NPS", () => {
    let state = setScale(setMode(blank(), "scale"), "minor_pentatonic")
    const c = config(state)
    state = {...state, config: {...c, region: {...c.region, kind: "frets", position: 7}}}
    expect(region(setRegionKind(state, "nps"))).toMatchObject({kind: "nps", position: 1})
  })

  it("refuses NPS in chord mode", () => {
    const state = setMode(blank(), "chord")
    expect(setRegionKind(state, "nps")).toBe(state)
  })

  it("clamps the position between 1 and the count", () => {
    const state = nps("minor_pentatonic", 1)
    expect(region(setPosition(state, 9)).position).toBe(5)
    expect(region(setPosition(state, 0)).position).toBe(1)
    expect(region(stepPosition(state, -1)).position).toBe(1)
    expect(region(stepPosition(state, 1)).position).toBe(2)
  })
})
