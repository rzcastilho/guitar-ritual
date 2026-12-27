import {beforeEach, describe, expect, it} from "vitest"
import {tn} from "../js/i18n/catalog"
import {readMax} from "../js/tablature/editor"
import {digit, select as selectCell, type Variation} from "../js/tablature/model"
import {
  addBlank,
  addCopy,
  canAdd,
  canRemove,
  current,
  defaultLabel,
  fromPayload,
  move,
  parseTempo,
  remove,
  rename,
  sameVariations,
  select,
  serialize,
  setTempoHint,
  setTuning,
  tuningWarningKey,
  updateTab,
  validate,
  anyNotes,
  type VariationsState,
} from "../js/tablature/variations"

const variation = (over: Partial<Variation> = {}): Variation => ({
  label: null,
  signature: "4/4",
  measures: 2,
  tempo_hint: null,
  notes: [],
  ...over,
})

const load = (...tablatures: Variation[]): VariationsState => loadWithMax(8, ...tablatures)

const loadWithMax = (max: number, ...tablatures: Variation[]): VariationsState =>
  fromPayload({tuning: "standard", tablatures}, max)

const labels = (state: VariationsState) => state.items.map((item) => item.label)

/** Types fret 5 at string 1, position 1 of the selected tablature. */
function withNote(state: VariationsState): VariationsState {
  const tab = digit(selectCell(current(state).tab, 1, 1), 5)
  return updateTab(state, tab)
}

beforeEach(() => {
  document.documentElement.lang = "en"
})

describe("fromPayload", () => {
  it("keeps the order, labels and hints and selects the first", () => {
    const state = load(variation({label: "A", tempo_hint: 90}), variation({label: "B"}))
    expect(labels(state)).toEqual(["A", "B"])
    expect(state.items[0].tempoHint).toBe(90)
    expect(state.selected).toBe(0)
  })

  it("reads an unlabeled tablature as an empty label", () => {
    expect(labels(load(variation()))).toEqual([""])
  })
})

describe("add", () => {
  it("gives an unlabeled original 'Variation 1' and the new one 'Variation 2' when going from one to two", () => {
    const state = addBlank(load(variation()))
    expect(labels(state)).toEqual(["Variation 1", "Variation 2"])
    expect(state.selected).toBe(1)
  })

  it("keeps the label of a labeled original", () => {
    expect(labels(addBlank(load(variation({label: "Legato"}))))).toEqual(["Legato", "Variation 1"])
  })

  it("assigns the lowest free 'Variation N', ignoring case and spaces", () => {
    const state = load(variation({label: " variation 1 "}), variation({label: "Variation 3"}))
    expect(labels(addBlank(state))).toEqual([" variation 1 ", "Variation 3", "Variation 2"])
    expect(defaultLabel(["Variation 1", "VARIATION 2"])).toBe("Variation 3")
  })

  it("adds a blank tablature with the shared tuning, 4/4, two measures and no hint", () => {
    const base = setTuning(load(variation({label: "A", signature: "3/4", measures: 4, tempo_hint: 80})), "drop_d")
    const added = current(addBlank(base))
    expect(added.tab.tuning).toBe("drop_d")
    expect(added.tab.signature).toBe("4/4")
    expect(added.tab.measures).toBe(2)
    expect(added.tab.notes.size).toBe(0)
    expect(added.tempoHint).toBeNull()
  })

  it("copies the selected tablature and its hint, independent from the original", () => {
    const base = withNote(load(variation({label: "A", signature: "6/8", measures: 3, tempo_hint: 96})))
    const copied = addCopy(base)
    const copy = current(copied)
    expect(copy.tempoHint).toBe(96)
    expect(copy.tab.signature).toBe("6/8")
    expect(copy.tab.measures).toBe(3)
    expect(copy.tab.notes.size).toBe(1)
    expect(copy.label).toBe("Variation 1")
    const edited = updateTab(copied, digit(selectCell(copy.tab, 2, 2), 7))
    expect(copied.items[0].tab.notes.size).toBe(1)
    expect(edited.items[0].tab.notes.size).toBe(1)
    expect(edited.items[1].tab.notes.size).toBe(2)
  })

  it("stops at 8 tablatures", () => {
    let state = load(variation({label: "A"}))
    for (let i = 0; i < 10; i += 1) state = addBlank(state)
    expect(state.items).toHaveLength(8)
    expect(canAdd(state)).toBe(false)
    expect(addCopy(state)).toBe(state)
  })
})

describe("the server's limit", () => {
  it("cuts off at the max the state carries, with no other edit", () => {
    for (const max of [2, 5, 12]) {
      let state = loadWithMax(max, variation({label: "A"}))
      for (let i = 0; i < 20; i += 1) state = addBlank(state)
      expect(state.items).toHaveLength(max)
      expect(canAdd(state)).toBe(false)
    }
  })

  it("never refuses sooner than the server when the max is missing", () => {
    let state = fromPayload({tuning: "standard", tablatures: [variation({label: "A"})]})
    expect(state.max).toBe(Number.POSITIVE_INFINITY)
    for (let i = 0; i < 20; i += 1) state = addBlank(state)
    expect(state.items).toHaveLength(21)
    expect(canAdd(state)).toBe(true)
  })

  it("reads the max from data-max-tablatures; a missing or invalid value has no cut-off", () => {
    const el = (value?: string) => {
      const node = document.createElement("div")
      if (value !== undefined) node.dataset.maxTablatures = value
      return node
    }
    expect(readMax(el("8"))).toBe(8)
    expect(readMax(el("3"))).toBe(3)
    for (const bad of [undefined, "", "abc", "0", "-2"]) {
      expect(readMax(el(bad))).toBe(Number.POSITIVE_INFINITY)
    }
  })

  it("renders today's text for 8 in both locales", () => {
    const setLocale = (locale: string) => {
      document.documentElement.lang = locale
    }
    setLocale("en-US")
    expect(tn("tablature.variations.limit", 8)).toBe("You've reached the limit of 8 tablatures.")
    expect(tn("tablature.variations.limit", 1)).toBe("You've reached the limit of 1 tablature.")
    setLocale("pt-BR")
    expect(tn("tablature.variations.limit", 8)).toBe("Você atingiu o limite de 8 tablaturas.")
    expect(tn("tablature.variations.limit", 1)).toBe("Você atingiu o limite de 1 tablatura.")
    setLocale("en")
  })
})

describe("edit", () => {
  it("renames one tablature", () => {
    const state = rename(load(variation({label: "A"}), variation({label: "B"})), 1, "Legato")
    expect(labels(state)).toEqual(["A", "Legato"])
  })

  it("sets the tempo hint from the field text", () => {
    const state = load(variation({label: "A"}))
    expect(setTempoHint(state, 0, "96").items[0].tempoHint).toBe(96)
    expect(setTempoHint(state, 0, "").items[0].tempoHint).toBeNull()
    expect(setTempoHint(state, 0, "1.5").items[0].tempoHint).toBe("1.5")
    expect(parseTempo(" 120 ")).toBe(120)
  })

  it("keeps the edits of the other tablatures when switching", () => {
    let state = load(variation({label: "A"}), variation({label: "B"}))
    state = withNote(state)
    state = select(state, 1)
    state = withNote(state)
    state = select(state, 0)
    expect(state.items[0].tab.notes.size).toBe(1)
    expect(state.items[1].tab.notes.size).toBe(1)
    expect(anyNotes(state)).toBe(true)
  })

  it("applies the tuning to every tablature", () => {
    const state = setTuning(load(variation({label: "A"}), variation({label: "B"})), "half_step_down")
    expect(state.items.map((item) => item.tab.tuning)).toEqual(["half_step_down", "half_step_down"])
  })
})

describe("move", () => {
  const three = () => load(variation({label: "A"}), variation({label: "B"}), variation({label: "C"}))

  it("moves a tablature and the selection follows it", () => {
    const state = move(select(three(), 1), 1, 0)
    expect(labels(state)).toEqual(["B", "A", "C"])
    expect(state.selected).toBe(0)
  })

  it("keeps the selection on its tablature when another one moves", () => {
    const state = move(three(), 1, 2)
    expect(labels(state)).toEqual(["A", "C", "B"])
    expect(state.selected).toBe(0)
    expect(move(select(three(), 2), 0, 1).selected).toBe(2)
  })

  it("does nothing past the ends", () => {
    const state = three()
    expect(move(state, 0, -1)).toBe(state)
    expect(move(state, 2, 3)).toBe(state)
  })

  it("does not change any label", () => {
    expect(labels(move(three(), 0, 2)).sort()).toEqual(["A", "B", "C"])
  })
})

describe("remove", () => {
  const three = () => load(variation({label: "A"}), variation({label: "B"}), variation({label: "C"}))

  it("selects min(i, n - 2)", () => {
    expect(remove(three(), 0).selected).toBe(0)
    expect(remove(select(three(), 2), 2).selected).toBe(1)
    expect(labels(remove(three(), 1))).toEqual(["A", "C"])
  })

  it("never removes the last tablature", () => {
    const state = load(variation())
    expect(canRemove(state)).toBe(false)
    expect(remove(state, 0)).toBe(state)
  })
})

describe("validate", () => {
  const problems = (state: VariationsState) => validate(state).map((p) => `${p.index}:${p.key}`)

  it("accepts a valid list", () => {
    expect(validate(load(variation({label: "A", tempo_hint: 40}), variation({label: "B", tempo_hint: 240})))).toEqual([])
    expect(validate(load(variation()))).toEqual([])
  })

  it("limits a label to 40 code points", () => {
    expect(validate(load(variation({label: "a".repeat(40)})))).toEqual([])
    expect(problems(load(variation({label: "a".repeat(41)})))).toEqual(["0:label_long"])
    expect(validate(load(variation({label: "🎸".repeat(40)})))).toEqual([])
    expect(problems(load(variation({label: "🎸".repeat(41)})))).toEqual(["0:label_long"])
  })

  it("requires a label with two or more tablatures, a space-only label counting as empty", () => {
    expect(problems(load(variation({label: "A"}), variation({label: "  "})))).toEqual(["1:label_required"])
    expect(problems(load(variation({label: "A"}), variation()))).toEqual(["1:label_required"])
  })

  it("refuses a duplicate label ignoring case and spaces", () => {
    expect(problems(load(variation({label: "Legato"}), variation({label: " legato "})))).toEqual([
      "0:label_duplicate",
      "1:label_duplicate",
    ])
  })

  it("accepts a whole tempo from 40 to 240 only", () => {
    const check = (text: string) => validate(setTempoHint(load(variation()), 0, text)).length
    expect(check("40")).toBe(0)
    expect(check("240")).toBe(0)
    expect(check("")).toBe(0)
    expect(check("39")).toBe(1)
    expect(check("241")).toBe(1)
    expect(check("1.5")).toBe(1)
    expect(check("fast")).toBe(1)
  })
})

describe("serialize", () => {
  it("writes the wire list with null for an empty label and the visible notes", () => {
    const state = withNote(load(variation({tempo_hint: 90})))
    expect(JSON.parse(serialize(state))).toEqual([
      {label: null, signature: "4/4", measures: 2, tempo_hint: 90, notes: [[1, 1, 5, null]]},
    ])
  })

  it("sends an invalid tempo as typed so that the server refuses it", () => {
    const state = setTempoHint(load(variation({label: "A"})), 0, "1.5")
    expect(JSON.parse(serialize(state))[0].tempo_hint).toBe("1.5")
  })

  it("keeps the list order", () => {
    const state = move(load(variation({label: "A"}), variation({label: "B"})), 0, 1)
    expect(JSON.parse(serialize(state)).map((v: Variation) => v.label)).toEqual(["B", "A"])
  })
})

describe("sameVariations", () => {
  const base = [variation({label: "A", tempo_hint: 90, notes: [[1, 1, 5, null]]}), variation({label: "B"})]

  it("is true for equal lists whatever the note order", () => {
    const other = [
      variation({label: "A", tempo_hint: 90, notes: [[1, 1, 5, null]]}),
      variation({label: "B"}),
    ]
    expect(sameVariations(base, other)).toBe(true)
  })

  it("is false after a changed label, order, hint, count or note", () => {
    expect(sameVariations(base, [{...base[0], label: "C"}, base[1]])).toBe(false)
    expect(sameVariations(base, [base[1], base[0]])).toBe(false)
    expect(sameVariations(base, [{...base[0], tempo_hint: 91}, base[1]])).toBe(false)
    expect(sameVariations(base, [base[0]])).toBe(false)
    expect(sameVariations(base, [{...base[0], notes: []}, base[1]])).toBe(false)
  })
})

describe("tuningWarningKey", () => {
  it("names the whole exercise when there are several tablatures", () => {
    expect(tuningWarningKey(load(variation({label: "A"}), variation({label: "B"})), false)).toBe(
      "tablature.variations.warning.tuning",
    )
    expect(tuningWarningKey(load(variation()), false)).toBe("tablature.warning.tuning")
    expect(tuningWarningKey(withNote(load(variation())), true)).toBe("tablature.warning.tuning_both")
  })
})
