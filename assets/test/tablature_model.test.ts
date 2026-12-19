import {afterEach, beforeEach, describe as suite, expect, it} from "vitest"
import {
  addMeasure,
  canAddMeasure,
  canRemoveMeasure,
  clear,
  defaultState,
  describe,
  digit,
  erase,
  fromPayload,
  hiddenAfter,
  hiddenCount,
  move,
  needsClearConfirm,
  needsTuningConfirm,
  tuningWarningKey,
  noteAt,
  removeMeasure,
  select,
  serialize,
  setSignature,
  setTuning,
  techniquesEnabled,
  toggleMuted,
  toggleTechnique,
  type TablaturePayload,
  type TabState,
  type Variation,
} from "../js/tablature/model"
import {stringNames} from "../js/music/theory"

const typed = (state: TabState, digits: string): TabState =>
  [...digits].reduce((acc, d) => digit(acc, Number(d)), state)

const at = (string: number, position: number): TabState =>
  select(defaultState(), string, position)

const fret = (state: TabState, string = 3, position = 1) => noteAt(state, string, position)?.fret

beforeEach(() => {
  document.documentElement.lang = "en"
})
afterEach(() => {
  document.documentElement.lang = ""
})

suite("digits", () => {
  it.each([
    ["12", 12, null],
    ["24", 24, null],
    ["25", 5, 5],
    ["34", 4, 4],
    ["123", 3, 3],
    ["0", 0, 0],
  ])("types %s as fret %i", (input, expected, first) => {
    const state = typed(at(3, 1), input)
    expect(fret(state)).toBe(expected)
    expect(state.sequence?.first ?? null).toBe(first)
  })

  it("starts a new sequence after moving away and back", () => {
    let state = typed(at(3, 1), "1")
    state = move(move(state, "right"), "left")
    state = digit(state, 2)
    expect(fret(state)).toBe(2)
    expect(state.sequence?.first).toBe(2)
  })

  it("clears the mute", () => {
    let state = at(3, 1)
    state = {...state, notes: new Map([["3:1", {string: 3, position: 1, fret: null, muted: true, technique: null}]])}
    state = digit(state, 7)
    expect(noteAt(state, 3, 1)).toMatchObject({fret: 7, muted: false})
  })

  it("keeps the technique", () => {
    let state = at(3, 1)
    state = {...state, notes: new Map([["3:1", {string: 3, position: 1, fret: 5, muted: false, technique: "h"}]])}
    expect(noteAt(digit(state, 9), 3, 1)).toMatchObject({fret: 9, technique: "h"})
  })

  it("does nothing without a selection", () => {
    const state = defaultState()
    expect(digit(state, 5)).toBe(state)
  })

  it("never moves the selection", () => {
    expect(typed(at(3, 1), "12").selection).toEqual({string: 3, position: 1})
  })
})

suite("moves", () => {
  it("stops at the edges", () => {
    expect(move(at(3, 1), "left").selection).toEqual({string: 3, position: 1})
    expect(move(at(1, 5), "up").selection).toEqual({string: 1, position: 5})
    expect(move(at(6, 5), "down").selection).toEqual({string: 6, position: 5})
    expect(move(at(2, 32), "right").selection).toEqual({string: 2, position: 32})
  })

  it("crosses into the next measure", () => {
    expect(move(at(3, 16), "right").selection).toEqual({string: 3, position: 17})
  })

  it("ends the sequence", () => {
    expect(move(typed(at(3, 1), "1"), "right").sequence).toBeNull()
  })
})

suite("erase", () => {
  it("deletes the note at the selection", () => {
    const state = erase(typed(at(3, 1), "12"))
    expect(noteAt(state, 3, 1)).toBeUndefined()
    expect(state.sequence).toBeNull()
  })
})

suite("measures and clear", () => {
  it("adds and stops at 16", () => {
    let state = defaultState()
    expect(addMeasure(state).measures).toBe(3)
    state = {...state, measures: 16}
    expect(addMeasure(state).measures).toBe(16)
    expect(canAddMeasure(state)).toBe(false)
  })

  it("keeps at least one measure", () => {
    const state = {...defaultState(), measures: 1}
    expect(removeMeasure(state).measures).toBe(1)
    expect(canRemoveMeasure(state)).toBe(false)
  })

  it("deletes the notes of the removed measure and keeps the rest", () => {
    const state = fromPayload({
      signature: "4/4",
      measures: 2,
      notes: [
        [1, 5, 3, null],
        [1, 20, 4, null],
      ],
    })
    const next = removeMeasure(state)
    expect(next.measures).toBe(1)
    expect([...next.notes.keys()]).toEqual(["1:5"])
  })

  it("deletes hidden notes when a measure is removed", () => {
    const state = {
      ...fromPayload({signature: "3/4", measures: 2, notes: [[1, 30, 3, null]]}),
      signature: "3/4" as const,
    }
    expect(removeMeasure(state).notes.size).toBe(0)
  })

  it("clamps the selection of a removed position", () => {
    const next = removeMeasure(at(4, 30))
    expect(next.selection).toEqual({string: 4, position: 16})
  })

  it("clears every note and keeps the rest", () => {
    const state = clear({...typed(at(3, 1), "12"), measures: 5, tuning: "drop_d"})
    expect(state.notes.size).toBe(0)
    expect(state).toMatchObject({measures: 5, tuning: "drop_d", signature: "4/4"})
  })

  it("asks to confirm a clear only with notes", () => {
    expect(needsClearConfirm(defaultState())).toBe(false)
    expect(needsClearConfirm(typed(at(3, 1), "1"))).toBe(true)
  })
})

suite("serialize", () => {
  it("lists the visible notes sorted by position then string", () => {
    let state = typed(at(6, 2), "3")
    state = typed(select(state, 1, 17), "7")
    state = typed(select(state, 2, 2), "1")
    expect(JSON.parse(serialize(state))).toEqual({
      signature: "4/4",
      measures: 2,
      notes: [
        [2, 2, 1, null],
        [6, 2, 3, null],
        [1, 17, 7, null],
      ],
    })
  })
})

suite("describe", () => {
  const state = {
    ...fromPayload({signature: "4/4", measures: 2, notes: [[1, 6, 17, "h"]]}),
    selection: {string: 1, position: 6},
  }

  it("names the cell in English", () => {
    expect(describe(state)).toBe("String e, measure 1, position 6, fret 17, Hammer-on")
  })

  it("names the cell in Portuguese", () => {
    document.documentElement.lang = "pt-BR"
    expect(describe(state)).toBe("Corda e, compasso 1, posição 6, casa 17, Ligado ascendente")
  })

  it("says empty or muted", () => {
    expect(describe({...state, selection: {string: 2, position: 1}})).toContain("empty")
    const muted = fromPayload({signature: "4/4", measures: 2, notes: [[2, 1, "x", null]]})
    expect(describe({...muted, selection: {string: 2, position: 1}})).toContain("muted")
  })

  it("is empty without a selection", () => {
    expect(describe(defaultState())).toBe("")
  })
})

suite("techniques and mute", () => {
  const at = (notes: Parameters<typeof fromPayload>[0]["notes"], string = 1, position = 1) => ({
    ...fromPayload({signature: "4/4", measures: 2, notes}),
    selection: {string, position},
  })

  it("hammer-on sets and a second press clears", () => {
    const on = toggleTechnique(at([[1, 1, 7, null]]), "h")
    expect(noteAt(on, 1, 1)?.technique).toBe("h")
    expect(noteAt(toggleTechnique(on, "h"), 1, 1)?.technique).toBeNull()
  })

  it("another technique replaces the current one", () => {
    const next = toggleTechnique(at([[1, 1, 7, "h"]]), "/")
    expect(noteAt(next, 1, 1)).toMatchObject({fret: 7, technique: "/"})
  })

  it("is disabled and a no-op on an empty or muted cell", () => {
    const empty = at([])
    expect(techniquesEnabled(empty)).toBe(false)
    expect(toggleTechnique(empty, "b")).toBe(empty)
    const muted = at([[1, 1, "x", null]])
    expect(techniquesEnabled(muted)).toBe(false)
    expect(toggleTechnique(muted, "~")).toBe(muted)
    expect(techniquesEnabled(at([[1, 1, 3, null]]))).toBe(true)
    expect(techniquesEnabled({...empty, selection: null})).toBe(false)
  })

  it("muted marks an empty cell and erases on a second press", () => {
    const x = toggleMuted(at([]))
    expect(noteAt(x, 1, 1)).toMatchObject({muted: true, fret: null, technique: null})
    expect(noteAt(toggleMuted(x), 1, 1)).toBeUndefined()
  })

  it("muted drops the fret and the technique", () => {
    const x = toggleMuted(at([[1, 1, 7, "h"]]))
    expect(noteAt(x, 1, 1)).toMatchObject({muted: true, fret: null, technique: null})
    expect(serialize(x)).toContain('[1,1,"x",null]')
  })

  it("a digit on a muted cell writes the fret; on a fretted cell it keeps the technique", () => {
    expect(noteAt(digit(at([[1, 1, "x", null]]), 5), 1, 1)).toMatchObject({fret: 5, muted: false})
    expect(noteAt(digit(at([[1, 1, 7, "p"]]), 5), 1, 1)).toMatchObject({fret: 5, technique: "p"})
  })
})

const withNotes = (positions: number[]): TabState =>
  positions.reduce((acc, p) => digit(select(acc, 3, p), 5), defaultState())
const eight = () => withNotes([14, 25, 26, 27, 28, 29, 30, 31, 32])

suite("signature", () => {
  it("counts the notes a signature would hide", () => {
    const state = eight()
    expect(hiddenAfter(state, "3/4")).toBe(8)
    expect(hiddenAfter(state, "4/4")).toBe(0)
  })

  it("reflows, hides, serializes only visible notes and restores", () => {
    const three = setSignature(eight(), "3/4")
    expect(hiddenCount(three)).toBe(8)
    expect(JSON.parse(serialize(three)).notes).toEqual([[3, 14, 5, null]])
    const back = setSignature(three, "4/4")
    expect(hiddenCount(back)).toBe(0)
    expect(JSON.parse(serialize(back)).notes).toHaveLength(9)
  })

  it("adding a measure restores hidden notes", () => {
    const three = setSignature(eight(), "3/4")
    const more = addMeasure(three)
    expect(hiddenCount(more)).toBe(0)
  })

  it("6/8 and 4/4 from 3/4 hide nothing", () => {
    const three = setSignature(withNotes([14, 24]), "3/4")
    expect(hiddenAfter(three, "6/8")).toBe(0)
    expect(hiddenAfter(three, "4/4")).toBe(0)
  })

  it("clamps the selection", () => {
    const state = setSignature(select(defaultState(), 4, 30), "3/4")
    expect(state.selection).toEqual({string: 4, position: 24})
  })
})

suite("tuning", () => {
  it("asks for confirmation only with notes, hidden ones included", () => {
    expect(needsTuningConfirm(defaultState())).toBe(false)
    expect(needsTuningConfirm(eight())).toBe(true)
    expect(needsTuningConfirm(setSignature(withNotes([30]), "3/4"))).toBe(true)
  })

  it("asks for confirmation for the fretboard too, with the matching warning", () => {
    expect(needsTuningConfirm(defaultState(), true)).toBe(true)
    expect(needsTuningConfirm(defaultState(), false)).toBe(false)
    expect(needsTuningConfirm(eight(), false)).toBe(true)
    expect(needsTuningConfirm(eight(), true)).toBe(true)
    expect(tuningWarningKey(defaultState(), true)).toBe("tablature.warning.tuning_fretboard")
    expect(tuningWarningKey(eight(), true)).toBe("tablature.warning.tuning_both")
    expect(tuningWarningKey(eight(), false)).toBe("tablature.warning.tuning")
  })

  it("keeps frets and renames the string", () => {
    const state = setTuning(digit(select(defaultState(), 6, 1), 3), "drop_d")
    expect(noteAt(state, 6, 1)?.fret).toBe(3)
    expect(stringNames(state.tuning)[5]).toBe("D")
  })
})

suite("variation wire types", () => {
  const variation: Variation = {
    label: "Position 5",
    signature: "3/4",
    measures: 1,
    tempo_hint: 90,
    notes: [[3, 1, 7, "h"], [2, 5, "x", null]],
  }

  it("builds a state from a variation of the payload", () => {
    const payload: TablaturePayload = {tuning: "drop_d", tablatures: [variation]}
    const state = fromPayload({...payload.tablatures[0], tuning: payload.tuning})
    expect(state.signature).toBe("3/4")
    expect(state.measures).toBe(1)
    expect(state.tuning).toBe("drop_d")
    expect(noteAt(state, 3, 1)).toMatchObject({fret: 7, technique: "h"})
    expect(noteAt(state, 2, 5)).toMatchObject({fret: null, muted: true})
  })

  it("keeps the label and the tempo hint nullable", () => {
    const blank: Variation = {label: null, signature: "4/4", measures: 2, tempo_hint: null, notes: []}
    expect(fromPayload(blank).notes.size).toBe(0)
    expect(blank.label).toBeNull()
    expect(blank.tempo_hint).toBeNull()
  })
})
