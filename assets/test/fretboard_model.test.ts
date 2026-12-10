import {describe, expect, it} from "vitest"
import {t as tr} from "../js/i18n/catalog"
import {CHORDS, positions, regionFrets, SCALES, TUNINGS} from "../js/music/theory"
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
  setMarkType,
  toggleMark,
  clearMarks,
  affectsTuning,
  markCount,
  setName,
  canStart,
  startFromAuto,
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
  type FretboardPayload,
  type FretboardState,
  type Mark,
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
      '{"mode":"scale","root":0,"scale":"major","chord":"major","chord_root":0,"extras":[],"highlights":[0],"strings":[true,true,true,true,true,true],"label":"interval","mirrored":false,"region":{"kind":"whole","from":0,"to":17,"shape":"E","position":1},"marks":[],"name":""}',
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

describe("manual drawings (feature 024)", () => {
  const withMarks = (state: FretboardState, marks: Mark[], name = ""): FretboardState => ({
    ...state,
    config: {...config(state), marks, name},
  })
  const drawn = (): FretboardState => {
    const manual = setMode(blank(), "manual")
    return withMarks(manual, [
      {string: 6, fret: 5, type: "root"},
      {string: 3, fret: 7, type: "highlight"},
    ])
  }

  it("defaults have no marks and no name", () => {
    expect(defaultConfig("manual")).toMatchObject({mode: "manual", marks: [], name: ""})
  })

  it("serializes the 13 keys, marks sorted with ordered keys, and the trimmed name", () => {
    const state = withMarks(
      setMode(blank(), "manual"),
      [
        {type: "root", fret: 5, string: 6},
        {type: "note", fret: 9, string: 3},
        {type: "third", fret: 2, string: 3},
      ],
      "  Lick 1  ",
    )
    const parsed = JSON.parse(serialize(state))
    expect(Object.keys(parsed)).toEqual([
      "mode", "root", "scale", "chord", "chord_root", "extras", "highlights", "strings",
      "label", "mirrored", "region", "marks", "name",
    ])
    expect(parsed.name).toBe("Lick 1")
    expect(parsed.marks.map((m: Mark) => [m.string, m.fret])).toEqual([[3, 2], [3, 9], [6, 5]])
    expect(Object.keys(parsed.marks[0])).toEqual(["string", "fret", "type"])
  })

  it("automatic modes serialize empty marks and name too", () => {
    const parsed = JSON.parse(serialize(setMode(blank(), "scale")))
    expect(parsed.marks).toEqual([])
    expect(parsed.name).toBe("")
  })

  it("normalize leaves extras and highlights alone in Manual", () => {
    const manual = {...defaultConfig("manual"), extras: [3, 3], highlights: [7, 4]}
    expect(normalize(manual)).toEqual(manual)
  })

  it("fromPayload defaults marks and name and sets autoSource", () => {
    const legacy = {...defaultConfig("chord")} as Partial<FretboardConfig>
    delete legacy.marks
    delete legacy.name
    const state = fromPayload(legacy as FretboardPayload)
    expect(config(state).marks).toEqual([])
    expect(config(state).name).toBe("")
    expect(state.autoSource).toBe("chord")
    expect(state.mark).toBe("note")

    const saved = fromPayload({...defaultConfig("manual"), marks: [{string: 1, fret: 1, type: "note"}]})
    expect(saved.autoSource).toBeNull()
    expect(fromPayload(null).autoSource).toBeNull()
  })

  it("autoSource follows the automatic modes", () => {
    expect(setMode(blank(), "manual").autoSource).toBeNull()
    expect(setMode(setMode(blank(), "scale"), "manual").autoSource).toBe("scale")
    const chordThenManual = setMode(setMode(setMode(blank(), "scale"), "chord"), "manual")
    expect(chordThenManual.autoSource).toBe("chord")
  })

  it("entering Manual resets the brush to note and keeps marks and fields", () => {
    const state = {...drawn(), mark: "third" as const}
    const scale = setMode(state, "scale")
    expect(scale.mark).toBe("third")
    const back = setMode(scale, "manual")
    expect(back.mark).toBe("note")
    expect(config(back).marks).toEqual(config(state).marks)
  })

  it("Manual → Scale → Manual round trip keeps the scale and the drawing", () => {
    let state = setScale(setRoot(setMode(blank(), "scale"), 9), "minor_pentatonic")
    state = withMarks(setMode(state, "manual"), [{string: 6, fret: 5, type: "root"}], "X")
    const scale = setMode(state, "scale")
    expect(config(scale)).toMatchObject({mode: "scale", scale: "minor_pentatonic", root: 9})
    const manual = setMode(scale, "manual")
    expect(config(manual).marks).toEqual([{string: 6, fret: 5, type: "root"}])
    expect(config(manual).name).toBe("X")
    expect(config(manual).scale).toBe("minor_pentatonic")
  })

  it("Both → Manual takes the chord root; Manual → Both gives it back", () => {
    let state = setMode(blank(), "both")
    state = setChordRoot(setRoot(state, 2), 7)
    const manual = setMode(state, "manual")
    expect(config(manual).root).toBe(7)
    expect(config(setMode(manual, "both")).chord_root).toBe(7)
  })

  it("Blank keeps the manual drawing for later", () => {
    const state = setMode(drawn(), "blank")
    expect(state.config).toBeNull()
    expect(config(setMode(state, "manual")).marks).toHaveLength(2)
  })

  it("Notes per string does not fall back when entering Manual", () => {
    let state = setRegionKind(setMode(blank(), "scale"), "nps")
    state = setMode(state, "manual")
    expect(config(state).region.kind).toBe("nps")
    expect(state.notice).toBeNull()
    expect(regionFrets(config(state), "standard")).toEqual({from: 0, to: 17})
  })

  it("sameFretboard compares marks and name", () => {
    const a = drawn()
    expect(sameFretboard(config(a), config(a))).toBe(true)
    expect(sameFretboard(config(a), config(withMarks(a, [], "")))).toBe(false)
    expect(sameFretboard(config(withMarks(a, [], "x")), config(withMarks(a, [], " x ")))).toBe(true)
    expect(sameFretboard(config(withMarks(a, [], "x")), config(withMarks(a, [], "y")))).toBe(false)
  })

  it("positions of a drawn state come from its marks", () => {
    expect(positions(config(drawn()), "standard")).toHaveLength(2)
  })
})

describe("setMarkType and toggleMark", () => {
  const manual = (): FretboardState => setMode(blank(), "manual")

  it("setMarkType changes only the brush", () => {
    const state = manual()
    const next = setMarkType(state, "fifth")
    expect(next.mark).toBe("fifth")
    expect(next.config).toBe(state.config)
  })

  it("toggleMark outcomes", () => {
    let state = setMarkType(manual(), "root")
    let r = toggleMark(state, 6, 5)
    expect(r.outcome).toEqual({kind: "added"})
    expect(config(r.state).marks).toEqual([{string: 6, fret: 5, type: "root"}])
    state = setMarkType(r.state, "third")
    r = toggleMark(state, 6, 5)
    expect(r.outcome).toEqual({kind: "replaced", from: "root"})
    expect(config(r.state).marks).toEqual([{string: 6, fret: 5, type: "third"}])
    r = toggleMark(r.state, 6, 5)
    expect(r.outcome).toEqual({kind: "removed"})
    expect(config(r.state).marks).toEqual([])
  })

  it("a string turned off refuses the mark", () => {
    const state = toggleString(manual(), 3)
    const r = toggleMark(state, 3, 2)
    expect(r.outcome).toEqual({kind: "string_off"})
    expect(r.state).toBe(state)
  })

  it("automatic modes and Blank ignore it", () => {
    const scale = setMode(blank(), "scale")
    expect(toggleMark(scale, 1, 1)).toEqual({state: scale, outcome: {kind: "ignored"}})
    expect(toggleMark(blank(), 1, 1).outcome).toEqual({kind: "ignored"})
  })

  it("place then remove is not a change (FR-021)", () => {
    const state = manual()
    const placed = toggleMark(state, 2, 7).state
    const removed = toggleMark(placed, 2, 7).state
    expect(sameFretboard(config(removed), config(state))).toBe(true)
    expect(sameFretboard(config(placed), config(state))).toBe(false)
  })

  it("markCount skips strings turned off", () => {
    let state = manual()
    state = toggleMark(state, 1, 1).state
    state = toggleMark(state, 2, 1).state
    expect(markCount(config(state))).toBe(2)
    expect(markCount(config(toggleString(state, 2)))).toBe(1)
  })
})

describe("canStart and startFromAuto", () => {
  document.documentElement.lang = "en"
  const manualAfter = (mode: "scale" | "chord", change: (s: FretboardState) => FretboardState = (s) => s) =>
    setMode(change(setMode(blank(), mode)), "manual")
  const typeAt = (state: FretboardState, string: number, fret: number) =>
    config(state).marks.find((m) => m.string === string && m.fret === fret)?.type

  it("needs Manual and an automatic mode shown since the editor opened", () => {
    expect(canStart(setMode(blank(), "manual"))).toBe(false)
    expect(canStart(manualAfter("scale"))).toBe(true)
    expect(canStart(setMode(setMode(blank(), "scale"), "scale"))).toBe(false)
    expect(canStart(fromPayload({...defaultConfig("manual")}))).toBe(false)
    expect(canStart(fromPayload({...defaultConfig("chord")}))).toBe(false)
    expect(canStart(setMode(fromPayload({...defaultConfig("chord")}), "manual"))).toBe(true)
  })

  it("autoSource is the mode shown last", () => {
    const state = setMode(setMode(setMode(blank(), "scale"), "chord"), "manual")
    expect(state.autoSource).toBe("chord")
    expect(startFromAuto(state, "standard", tr).config?.name).toBe("C Major")
  })

  it("does nothing when it cannot start", () => {
    const state = setMode(blank(), "manual")
    expect(startFromAuto(state, "standard", tr)).toBe(state)
  })

  it("A minor pentatonic: every scale note, the root marked, the highlighted root and name kept", () => {
    const state = manualAfter("scale", (s) => setScale(setRoot(s, 9), "minor_pentatonic"))
    const started = startFromAuto(state, "standard", tr)
    const source = setMode(state, "scale").config as FretboardConfig
    expect(config(started).mode).toBe("manual")
    expect(config(started).root).toBe(9)
    expect(config(started).name).toBe("A Minor pentatonic")
    expect(config(started).marks).toHaveLength(positions(source, "standard").length)
    expect(typeAt(started, 6, 5)).toBe("root")
    expect(typeAt(started, 6, 8)).toBe("note")
    expect(started.autoSource).toBe("scale")
  })

  it("keeps a typed name and trims it", () => {
    const state = setName(manualAfter("scale"), "  Mine ")
    expect(config(startFromAuto(state, "standard", tr)).name.trim()).toBe("Mine")
  })

  it("maps highlights to third, fifth and seventh and leaves the rest highlights", () => {
    const state = manualAfter("chord", (s) => highlightFamily(highlightFamily(setChord(s, "dom7"), "third"), "fifth"))
    const started = startFromAuto(highlightFamily(state, "seventh"), "standard", tr)
    const types = new Set(config(started).marks.map((m) => m.type))
    expect([...types].sort()).toEqual(["fifth", "root", "seventh", "third"])
  })

  it("a diminished fifth and a blues flat five are fifths, an augmented fifth reads ♯5", () => {
    const dim = startFromAuto(manualAfter("chord", (s) => highlightFamily(setChord(s, "diminished"), "fifth")), "standard", tr)
    expect(config(dim).marks.some((m) => m.type === "fifth")).toBe(true)
    const blues = startFromAuto(manualAfter("scale", (s) => highlightFamily(setScale(s, "blues"), "fifth")), "standard", tr)
    expect(config(blues).marks.some((m) => m.type === "fifth")).toBe(true)
    const aug = startFromAuto(manualAfter("chord", (s) => highlightFamily(setChord(s, "augmented"), "fifth")), "standard", tr)
    const labels = positions(config(aug), "standard").filter((p) => p.mark === "fifth").map((p) => p.label)
    expect(labels).toContain("♯5")
  })

  it("a diminished seventh reads ♭♭7 and a major 6th is a plain highlight", () => {
    const dim7 = startFromAuto(manualAfter("chord", (s) => highlightFamily(setChord(s, "dim7"), "seventh")), "standard", tr)
    expect(positions(config(dim7), "standard").filter((p) => p.mark === "seventh").map((p) => p.label)).toContain("♭♭7")
    const six = startFromAuto(manualAfter("chord", (s) => highlightAll(setChord(s, "maj6"))), "standard", tr)
    expect(config(six).marks.some((m) => m.type === "highlight")).toBe(true)
  })

  it("skips strings turned off and honours a Fret range region", () => {
    const off = startFromAuto(manualAfter("scale", (s) => toggleString(s, 1)), "standard", tr)
    expect(config(off).marks.some((m) => m.string === 1)).toBe(false)
    const ranged = startFromAuto(manualAfter("scale", (s) => setFretTo(setFretFrom(setRegionKind(s, "frets"), 5), 8)), "standard", tr)
    expect(config(ranged).marks.every((m) => m.fret >= 5 && m.fret <= 8)).toBe(true)
    expect(config(ranged).marks.length).toBeGreaterThan(0)
  })

  it("SC-004: every scale and chord, root and tuning starts with the same notes", () => {
    for (const mode of ["scale", "chord"] as const) {
      for (const id of mode === "scale" ? SCALES : CHORDS) {
        for (let root = 0; root < 12; root++) {
          for (const tuning of TUNINGS) {
            const picked = mode === "scale" ? setScale(setRoot(setMode(blank(), mode), root), id as never) : setChord(setRoot(setMode(blank(), mode), root), id as never)
            const state = setTuning(setMode(picked, "manual"), tuning)
            const source = config(picked)
            const started = config(startFromAuto(state, tuning, tr))
            const expected = positions(source, tuning).map((p) => `${p.string}:${p.fret}:${p.pitch}`).sort()
            const got = positions(started, tuning).map((p) => `${p.string}:${p.fret}:${p.pitch}`).sort()
            expect(got).toEqual(expected)
          }
        }
      }
    }
  })
})

describe("clearMarks", () => {
  it("removes every mark and keeps the other fields", () => {
    let state = setMode(blank(), "manual")
    state = setName(setRoot(state, 4), "Box 1")
    state = toggleString(state, 2)
    state = toggleMark(state, 6, 5).state
    state = toggleMark(state, 2, 3).state
    const before = config(state)
    const cleared = config(clearMarks(state))
    expect(cleared.marks).toEqual([])
    expect(cleared).toEqual({...before, marks: []})
  })

  it("is a no-op when there are no marks or no drawing", () => {
    const state = setMode(blank(), "manual")
    expect(clearMarks(state)).toBe(state)
    expect(clearMarks(blank())).toEqual(blank())
  })
})

describe("affectsTuning", () => {
  const manual = (marks: Mark[], strings = [true, true, true, true, true, true]) =>
    serialize({config: {...defaultConfig("manual"), marks, strings}})
  const mark = (string: number, fret: number): Mark => ({string, fret, type: "note"})

  it("is false for blank and unreadable values", () => {
    expect(affectsTuning("blank")).toBe(false)
    expect(affectsTuning("not json")).toBe(false)
  })

  it("is true for an automatic scale configuration", () => {
    expect(affectsTuning(serialize({config: defaultConfig("scale")}))).toBe(true)
  })

  it("is false for a manual drawing without marks", () => {
    expect(affectsTuning(manual([]))).toBe(false)
  })

  it("is false when every mark is on a string that is off", () => {
    expect(affectsTuning(manual([mark(2, 3)], [true, false, true, true, true, true]))).toBe(false)
  })

  it("is true with one visible mark", () => {
    expect(affectsTuning(manual([mark(2, 3), mark(3, 4)], [true, false, true, true, true, true]))).toBe(true)
  })
})
