import {describe, expect, it} from "vitest"
import {
  applyPreset,
  atLimit,
  edit,
  initial,
  MAX_CHORDS,
  move,
  parseList,
  pressCell,
  pressMarker,
  remove,
  reset,
  serialize,
  setBarreFrom,
  setBarreRow,
  setFinger,
  setName,
  setStartingFret,
  stored,
  submit,
  toggleBarre,
  toStored,
  validateDraft,
  type Chord,
  type ChordState,
} from "../js/chords/model"
import {PRESET_NAMES, PRESETS} from "../js/chords/presets"

const named = (state: ChordState, name = "Am") => setName(state, name)
const fretted = (state: ChordState, index = 1, row = 2) => pressCell(state, index, row)

const chord = (name: string): Chord => ({
  name,
  starting_fret: 1,
  strings: [{state: "muted"}, {state: "open"}, {state: "fretted", row: 2, finger: 2}, {state: "open"}, {state: "open"}, {state: "open"}],
  barre: null,
})

describe("blank draft", () => {
  it("has six muted strings, fret 1 and no barre", () => {
    const state = initial()
    expect(state.strings).toHaveLength(6)
    expect(state.strings.every((s) => s.state === "muted")).toBe(true)
    expect(state.startingFret).toBe(1)
    expect(state.barre).toBeNull()
    expect(state.touched).toBe(false)
  })
})

describe("markers", () => {
  it("switches a string between muted and open", () => {
    let state = pressMarker(initial(), 0)
    expect(state.strings[0]).toEqual({state: "open"})
    state = pressMarker(state, 0)
    expect(state.strings[0]).toEqual({state: "muted"})
  })

  it("makes a fretted string open, clears its finger and its selection", () => {
    let state = setFinger(fretted(initial()), 3)
    expect(state.strings[1]).toEqual({state: "fretted", row: 2, finger: 3})
    state = pressMarker(state, 1)
    expect(state.strings[1]).toEqual({state: "open"})
    expect(state.selected).toBeNull()
  })
})

describe("cells", () => {
  it("frets the string, clears the finger and rings it", () => {
    const state = fretted(initial(), 2, 3)
    expect(state.strings[2]).toEqual({state: "fretted", row: 3})
    expect(state.selected).toBe(2)
  })

  it("moving a note to another row drops its finger", () => {
    let state = setFinger(fretted(initial(), 2, 3), 2)
    state = pressCell(state, 2, 4)
    expect(state.strings[2]).toEqual({state: "fretted", row: 4})
    expect(state.selected).toBe(2)
  })

  it("pressing the fretted cell leaves the string open and clears the selection", () => {
    const state = pressCell(fretted(initial(), 2, 3), 2, 3)
    expect(state.strings[2]).toEqual({state: "open"})
    expect(state.selected).toBeNull()
  })

  it("ignores rows outside 1–5", () => {
    const state = initial()
    expect(pressCell(state, 0, 6)).toBe(state)
    expect(pressCell(state, 0, 0)).toBe(state)
  })
})

describe("finger", () => {
  it("sets and clears the finger of the ringed fretted note", () => {
    let state = setFinger(fretted(initial()), 4)
    expect(state.strings[1]).toEqual({state: "fretted", row: 2, finger: 4})
    state = setFinger(state, null)
    expect(state.strings[1]).toEqual({state: "fretted", row: 2})
  })

  it("does nothing without a ringed fretted note", () => {
    const state = initial()
    expect(setFinger(state, 2)).toBe(state)
    const open = pressMarker(fretted(initial()), 1)
    expect(setFinger(open, 2)).toBe(open)
  })

  it("rejects a finger outside 1–4", () => {
    const state = fretted(initial())
    expect(setFinger(state, 5)).toBe(state)
  })
})

describe("starting fret", () => {
  it("clamps to 1–15 and keeps rows and barre", () => {
    let state = toggleBarre(fretted(initial()))
    state = setStartingFret(state, 40)
    expect(state.startingFret).toBe(15)
    state = setStartingFret(state, -3)
    expect(state.startingFret).toBe(1)
    expect(state.strings[1]).toEqual({state: "fretted", row: 2})
    expect(state.barre).toEqual({row: 1, from: 6})
  })
})

describe("barre", () => {
  it("toggles on at row 1 from the 6th string and off again", () => {
    let state = toggleBarre(initial())
    expect(state.barre).toEqual({row: 1, from: 6})
    state = setBarreRow(state, 4)
    state = setBarreFrom(state, 3)
    expect(state.barre).toEqual({row: 4, from: 3})
    expect(toggleBarre(state).barre).toBeNull()
  })

  it("ignores row and string changes while off, and out-of-range values", () => {
    const off = initial()
    expect(setBarreRow(off, 2)).toBe(off)
    const on = toggleBarre(initial())
    expect(setBarreRow(on, 6)).toBe(on)
    expect(setBarreFrom(on, 1)).toBe(on)
    expect(setBarreFrom(on, 7)).toBe(on)
  })
})

describe("presets", () => {
  it("has the seven shapes of the design", () => {
    expect(PRESET_NAMES).toEqual(["C", "G", "D", "Am", "Em", "F", "Bm"])
    expect(PRESETS.F.barre).toEqual({row: 1, from: 6})
    expect(PRESETS.Bm.starting_fret).toBe(2)
    expect(PRESETS.Bm.barre).toEqual({row: 1, from: 5})
    for (const name of PRESET_NAMES) expect(validateDraft(applyPreset(initial(), PRESETS[name]))).toBeNull()
  })

  it("replaces the whole draft and keeps edit mode", () => {
    let state = submit(named(fretted(initial())))
    state = edit(state, 0)
    state = applyPreset(state, PRESETS.G)
    expect(state.editing).toBe(0)
    expect(state.name).toBe("G")
    expect(toStored(state)).toEqual(PRESETS.G)
  })

  it("copies the preset, so editing the draft leaves it unchanged", () => {
    const state = pressMarker(applyPreset(initial(), PRESETS.C), 0)
    expect(state.strings[0]).toEqual({state: "open"})
    expect(PRESETS.C.strings[0]).toEqual({state: "muted"})
  })
})

describe("validation", () => {
  it("checks the name first, then that something is marked", () => {
    expect(validateDraft(initial())).toBe("name")
    expect(validateDraft(named(initial(), "   "))).toBe("name")
    expect(validateDraft(named(initial()))).toBe("empty")
    expect(validateDraft(fretted(named(initial())))).toBeNull()
  })

  it("accepts a barre alone", () => {
    expect(validateDraft(toggleBarre(named(initial())))).toBeNull()
  })

  it("does not count open strings as marked", () => {
    expect(validateDraft(pressMarker(named(initial()), 0))).toBe("empty")
  })

  it("sets the error on a refused add and clears it on the next change", () => {
    let state = submit(initial())
    expect(state.error).toBe("name")
    expect(state.chords).toHaveLength(0)
    state = setName(state, "Am")
    expect(state.error).toBeNull()
    state = submit(state)
    expect(state.error).toBe("empty")
  })
})

describe("list", () => {
  const withChords = (...names: string[]): ChordState => initial(names.map(chord))

  it("adds the trimmed draft and starts a blank one", () => {
    const state = submit(fretted(setName(initial(), "  Am7  ")))
    expect(state.chords).toHaveLength(1)
    expect(state.chords[0].name).toBe("Am7")
    expect(state.name).toBe("")
    expect(state.strings.every((s) => s.state === "muted")).toBe(true)
    expect(state.touched).toBe(false)
  })

  it("refuses a 13th chord", () => {
    const full = initial(Array.from({length: MAX_CHORDS}, (_, i) => chord(`C${i}`)))
    expect(atLimit(full)).toBe(true)
    const next = submit(fretted(named(full)))
    expect(next.chords).toHaveLength(MAX_CHORDS)
  })

  it("saves an edited chord in place", () => {
    let state = edit(withChords("A", "B", "C"), 1)
    expect(state.editing).toBe(1)
    expect(state.name).toBe("B")
    state = submit(setName(state, "Bb"))
    expect(state.chords.map((c) => c.name)).toEqual(["A", "Bb", "C"])
    expect(state.editing).toBeNull()
  })

  it("saves an edit even at the limit", () => {
    const full = initial(Array.from({length: MAX_CHORDS}, (_, i) => chord(`C${i}`)))
    const state = submit(setName(edit(full, 3), "X"))
    expect(state.chords[3].name).toBe("X")
    expect(state.chords).toHaveLength(MAX_CHORDS)
  })

  it("Clear and Cancel reset the draft and leave the list", () => {
    const state = reset(setName(edit(withChords("A", "B"), 0), "Changed"))
    expect(state.chords.map((c) => c.name)).toEqual(["A", "B"])
    expect(state.editing).toBeNull()
    expect(state.name).toBe("")
    expect(state.touched).toBe(false)
  })

  it("editing copies the chord; the draft change does not touch the list", () => {
    const state = pressMarker(edit(withChords("A"), 0), 0)
    expect(state.chords[0].strings[0]).toEqual({state: "muted"})
    expect(state.strings[0]).toEqual({state: "open"})
  })

  it("moves earlier and later, and stops at the ends", () => {
    let state = withChords("A", "B", "C")
    state = move(state, 2, -1)
    expect(state.chords.map((c) => c.name)).toEqual(["A", "C", "B"])
    state = move(state, 0, 1)
    expect(state.chords.map((c) => c.name)).toEqual(["C", "A", "B"])
    expect(move(state, 0, -1)).toBe(state)
    expect(move(state, 2, 1)).toBe(state)
  })

  it("moving or removing ends edit mode but keeps the draft", () => {
    const editing = setName(edit(withChords("A", "B"), 0), "Draft")
    for (const next of [move(editing, 0, 1), remove(editing, 1)]) {
      expect(next.editing).toBeNull()
      expect(next.name).toBe("Draft")
    }
  })

  it("removes a chord", () => {
    expect(remove(withChords("A", "B", "C"), 1).chords.map((c) => c.name)).toEqual(["A", "C"])
  })
})

describe("touched", () => {
  it("is set by every draft change and cleared by a reset or a stored list", () => {
    const changes = [
      (s: ChordState) => setName(s, "x"),
      (s: ChordState) => pressMarker(s, 0),
      (s: ChordState) => pressCell(s, 0, 1),
      (s: ChordState) => setStartingFret(s, 3),
      toggleBarre,
      (s: ChordState) => applyPreset(s, PRESETS.C),
    ]
    for (const change of changes) {
      const state = change(initial())
      expect(state.touched).toBe(true)
      expect(reset(state).touched).toBe(false)
      expect(stored(state, [chord("A")]).touched).toBe(false)
    }
  })

  it("is set by a refused add only through the error, not the draft", () => {
    expect(submit(initial()).touched).toBe(false)
  })
})

describe("stored list", () => {
  it("is adopted with a blank draft and no edit mode", () => {
    const state = stored(setName(edit(initial([chord("A")]), 0), "x"), [chord("Z")])
    expect(state.chords.map((c) => c.name)).toEqual(["Z"])
    expect(state.editing).toBeNull()
    expect(state.name).toBe("")
  })

  it("round-trips through the compact JSON", () => {
    const list = [chord("A"), PRESETS.F]
    expect(parseList(serialize(list))).toEqual(list)
    expect(serialize([])).toBe("[]")
  })

  it("reads anything unreadable as an empty list", () => {
    expect(parseList(undefined)).toEqual([])
    expect(parseList("not json")).toEqual([])
    expect(parseList('{"a":1}')).toEqual([])
  })
})
