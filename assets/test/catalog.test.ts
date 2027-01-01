import {readdirSync, readFileSync} from "node:fs"
import {join} from "node:path"
import {afterEach, beforeEach, describe, expect, it, vi} from "vitest"
import formulas from "../js/music/formulas.json"
import {registerLocale, t, tn} from "../js/i18n/catalog"
import {formatTempoRange} from "../js/i18n/format"

const LOCALES_DIR = join(__dirname, "../js/i18n/locales")

// Test-only English stub: exercises `n != 1` plural rules without shipping a language.
const EN_STUB = {
  "stub.greeting": "Hello, {name}",
  "stub.items": {one: "{count} item", other: "{count} items"},
}

function setLocale(locale: string) {
  document.documentElement.lang = locale
}

let errors: ReturnType<typeof vi.spyOn>

beforeEach(() => {
  errors = vi.spyOn(console, "error").mockImplementation(() => {})
  registerLocale("pt-BR", {
    ...JSON.parse(readFileSync(join(LOCALES_DIR, "pt-BR.json"), "utf8")),
    "stub.greeting": "Olá, {name}",
    "stub.items": {one: "{count} item", other: "{count} itens"},
  })
  registerLocale("en", EN_STUB)
  setLocale("pt-BR")
})

afterEach(() => {
  // Unknown keys / misuse are failures of the run, not just log noise.
  const logged = errors.mock.calls.length
  errors.mockRestore()
  expect(logged, "unexpected i18n error logged").toBe(0)
})

describe("t", () => {
  it("interpolates bindings", () => {
    expect(t("stub.greeting", {name: "Ana"})).toBe("Olá, Ana")
    setLocale("en")
    expect(t("stub.greeting", {name: "Ana"})).toBe("Hello, Ana")
  })

  it("leaves unbound placeholders untouched", () => {
    expect(t("stub.greeting")).toBe("Olá, {name}")
  })

  it("falls back to pt-BR for an unknown locale", () => {
    setLocale("xx")
    expect(t("stub.greeting", {name: "Ana"})).toBe("Olá, Ana")
  })
})

describe("tn plural categories", () => {
  it("pt-BR: 1 is `one`; 0 and 2 read as `other` (\"0 itens\", #52)", () => {
    expect(tn("stub.items", 0)).toBe("0 itens")
    expect(tn("stub.items", 1)).toBe("1 item")
    expect(tn("stub.items", 2)).toBe("2 itens")
  })

  it("en stub: 1 is `one`, 0 and 2 are `other`", () => {
    setLocale("en")
    expect(tn("stub.items", 1)).toBe("1 item")
    expect(tn("stub.items", 0)).toBe("0 items")
    expect(tn("stub.items", 2)).toBe("2 items")
  })

  it("shipped plural entry binds {count}", () => {
    expect(tn("offline.pending", 1)).toBe("1 registro aguardando sincronização")
    expect(tn("offline.pending", 3)).toBe("3 registros aguardando sincronização")
  })
})

describe("misuse returns the key", () => {
  it("unknown key", () => {
    expect(t("no.such_key")).toBe("no.such_key")
    expect(tn("no.such_key", 2)).toBe("no.such_key")
    expect(errors).toHaveBeenCalledTimes(2)
    errors.mockClear() // expected here; every other test must log nothing
  })

  it("singular/plural mix-up", () => {
    expect(t("stub.items")).toBe("stub.items")
    expect(tn("stub.greeting", 1)).toBe("stub.greeting")
    expect(errors).toHaveBeenCalledTimes(2)
    errors.mockClear()
  })
})

describe("locale files", () => {
  const files = readdirSync(LOCALES_DIR).filter((f) => f.endsWith(".json"))
  const load = (f: string): Record<string, string | Record<string, string>> =>
    JSON.parse(readFileSync(join(LOCALES_DIR, f), "utf8"))
  const shape = (catalog: ReturnType<typeof load>) =>
    Object.fromEntries(
      Object.entries(catalog).map(([k, v]) => [k, typeof v === "string" ? "string" : Object.keys(v).sort()]),
    )

  it("have semantic keys, and `one`/`other` for every plural", () => {
    for (const file of files) {
      for (const [key, value] of Object.entries(load(file))) {
        expect(key, `${file}: ${key}`).toMatch(/^[a-z0-9_]+(\.[a-z0-9_]+)+$/)
        if (typeof value !== "string") {
          expect(Object.keys(value), `${file}: ${key}`).toEqual(expect.arrayContaining(["one", "other"]))
        }
      }
    }
  })

  it("all have identical key sets and plural shapes", () => {
    const [reference, ...rest] = files
    for (const file of rest) {
      expect(shape(load(file)), `${file} vs ${reference}`).toEqual(shape(load(reference)))
    }
  })

  it("note names and interval labels are identical in every language (R-08)", () => {
    const notes = (file: string) =>
      Object.fromEntries(Object.entries(load(file)).filter(([key]) => key.startsWith("fretboard.note.")))
    const [reference, ...rest] = files
    // 12 sharp-spelled names plus the 5 flat spellings of half-step-down tuning (043).
    expect(Object.keys(notes(reference)).length).toBe(17)
    for (const file of rest) {
      expect(notes(file), `${file} vs ${reference}`).toEqual(notes(reference))
    }
    // Interval labels live once, in formulas.json, never in a catalog: letters and numbers only.
    expect(formulas.labels).toHaveLength(12)
    for (const label of formulas.labels) expect(label).toMatch(/^[♭♯]?\d$/)
    for (const file of files) {
      expect(Object.keys(load(file)).filter((key) => key.startsWith("fretboard.interval."))).toEqual([])
    }
  })

  it("clip_player.* keys exist in pt-BR and en with the same placeholders", () => {
    const placeholders = (value: string | Record<string, string>) =>
      (typeof value === "string" ? [value] : Object.values(value))
        .flatMap(text => text.match(/\{\w+\}/g) ?? [])
        .sort()
    const pt = load("pt-BR.json")
    const en = load("en-US.json")
    const keys = Object.keys(pt).filter(k => k.startsWith("clip_player."))
    expect(keys.length).toBeGreaterThan(0)
    expect(Object.keys(en).filter(k => k.startsWith("clip_player.")).sort()).toEqual(keys.slice().sort())
    for (const key of keys) {
      expect(placeholders(en[key]), key).toEqual(placeholders(pt[key]))
    }
  })

  it("exercise.material.* keys exist in pt-BR and en with the same placeholders and are filled", () => {
    const pt = load("pt-BR.json")
    const en = load("en-US.json")
    const keys = [
      "exercise.material.part.videos",
      "exercise.material.part.audio",
      "exercise.material.part.tablature",
      "exercise.material.part.chords",
      "exercise.material.part.fretboard",
      "exercise.material.separator",
      "exercise.material.instructions_only",
    ]
    for (const key of keys) {
      expect(pt, key).toHaveProperty(key)
      expect(en, key).toHaveProperty(key)
      expect(typeof pt[key], key).toBe(typeof en[key])
    }
    for (const key of ["exercise.material.part.videos", "exercise.material.part.audio", "exercise.material.part.chords"]) {
      expect(Object.keys(pt[key] as object).sort(), key).toEqual(["one", "other"])
      expect(Object.keys(en[key] as object).sort(), key).toEqual(["one", "other"])
    }
  })

  it("practice texts follow the screen contract", () => {
    const pt = load("pt-BR.json")
    const en = load("en-US.json")
    const removed = [
      "practice.tools.soon",
      "practice.tools.plan_link",
      "practice.metronome.state_on",
      "practice.metronome.state_off",
    ]
    for (const catalog of [pt, en]) {
      for (const key of removed) expect(catalog, key).not.toHaveProperty(key)
      expect(catalog["practice.tools.none"], "practice.tools.none").toContain("{link}")
      expect(catalog, "practice.tools.none_link").toHaveProperty("practice.tools.none_link")
    }
  })

  it("design-conformance keys exist and the renamed categories read as the design copy", () => {
    const pt = load("pt-BR.json")
    const en = load("en-US.json")
    expect(pt["plan.week.free"]).toBe("Livre")
    expect(en["plan.week.free"]).toBe("Free")
    expect(pt["practice.header.edit_plan"]).toBe("Editar plano")
    expect(en["practice.header.edit_plan"]).toBe("Edit plan")
    for (const prefix of ["category.", "practice.category."]) {
      expect(pt[`${prefix}improvisation`]).toBe("Improviso")
      expect(pt[`${prefix}ear_training`]).toBe("Ouvido")
    }
    expect(en["category.improvisation"]).toBe("Improvisation")
    expect(en["category.ear_training"]).toBe("Ear training")
    expect(en["practice.category.ear_training"]).toBe("Ear training")
    for (const catalog of [pt, en]) {
      expect(catalog, "practice.header.blocks").toHaveProperty("practice.header.blocks")
      expect(catalog, "practice.header.total").toHaveProperty("practice.header.total")
    }
  })

  it("tablature.* keys exist in pt-BR and en with the same placeholders and are filled", () => {
    const placeholders = (value: string | Record<string, string>) =>
      (typeof value === "string" ? [value] : Object.values(value))
        .flatMap(text => text.match(/\{\w+\}/g) ?? [])
        .sort()
    const pt = load("pt-BR.json")
    const en = load("en-US.json")
    const keys = Object.keys(pt).filter(k => k.startsWith("tablature."))
    expect(keys.length).toBeGreaterThan(0)
    expect(Object.keys(en).filter(k => k.startsWith("tablature.")).sort()).toEqual(keys.slice().sort())
    for (const key of keys) {
      expect(placeholders(en[key]), key).toEqual(placeholders(pt[key]))
      for (const catalog of [pt, en]) {
        const value = catalog[key]
        for (const text of typeof value === "string" ? [value] : Object.values(value)) {
          expect(text.trim(), key).not.toBe("")
        }
      }
    }
  })

  it("fretboard.* keys exist in pt-BR and en with the same placeholders and are filled", () => {
    const placeholders = (value: string | Record<string, string>) =>
      (typeof value === "string" ? [value] : Object.values(value))
        .flatMap(text => text.match(/\{\w+\}/g) ?? [])
        .sort()
    const pt = load("pt-BR.json")
    const en = load("en-US.json")
    const keys = Object.keys(pt).filter(k => k.startsWith("fretboard."))
    expect(keys.length).toBeGreaterThan(0)
    expect(Object.keys(en).filter(k => k.startsWith("fretboard.")).sort()).toEqual(keys.slice().sort())
    for (const key of keys) {
      expect(placeholders(en[key]), key).toEqual(placeholders(pt[key]))
      for (const catalog of [pt, en]) {
        const value = catalog[key]
        for (const text of typeof value === "string" ? [value] : Object.values(value)) {
          expect(text.trim(), key).not.toBe("")
        }
      }
    }
  })

  it("manual drawing keys exist in both locales with the same plural forms", () => {
    const pt = load("pt-BR.json")
    const en = load("en-US.json")
    const isManualKey = (k: string) =>
      k === "fretboard.mode.manual" || k === "fretboard.session_name" || k.startsWith("fretboard.manual.")
    const keys = Object.keys(pt).filter(isManualKey)
    expect(keys.length).toBeGreaterThanOrEqual(32)
    expect(Object.keys(en).filter(isManualKey).sort()).toEqual(keys.slice().sort())
    for (const key of ["fretboard.manual.announce.started", "fretboard.manual.confirm_start", "fretboard.session_name"]) {
      for (const catalog of [pt, en]) {
        expect(Object.keys(catalog[key] as Record<string, string>).sort(), key).toEqual(["one", "other"])
      }
    }
    expect(shape(en)).toEqual(shape(pt))
  })

  it("fretboard.region.* and region preview keys exist in both locales", () => {
    const pt = load("pt-BR.json")
    const en = load("en-US.json")
    const isRegionKey = (k: string) =>
      k.startsWith("fretboard.region.") || ["fretboard.position_outside", "fretboard.preview_frets", "fretboard.preview_empty_frets"].includes(k)
    const keys = Object.keys(pt).filter(isRegionKey)
    expect(keys.length).toBeGreaterThan(0)
    expect(Object.keys(en).filter(isRegionKey).sort()).toEqual(keys.slice().sort())
  })

  it("pro.* keys exist in both locales, filled, one explanation per Pro capability, no price (069)", () => {
    const pt = load("pt-BR.json")
    const en = load("en-US.json")
    const capabilities = [
      "add_backing_audio", "audio_speed", "clip_speed", "edit_caged",
      "edit_drawings", "edit_fretboard_regions", "note_reader", "speed_trainer",
    ]
    const required = [
      "pro.tag", "pro.close", "pro.explain.lead", "pro.error.what_to_do",
      ...capabilities.map(cap => `pro.explain.${cap}`),
    ]
    const isProKey = (k: string) => k.startsWith("pro.")
    for (const [name, catalog] of [["pt-BR", pt], ["en-US", en]] as const) {
      for (const key of required) {
        const value = catalog[key]
        expect(typeof value, `${name}: ${key} missing`).toBe("string")
        expect((value as string).trim(), `${name}: ${key}`).not.toBe("")
      }
      for (const key of Object.keys(catalog).filter(isProKey).filter(k => k.startsWith("pro.explain."))) {
        expect(key, `${name}: ${key}`).toMatch(new RegExp(`^pro\\.explain\\.(lead|${capabilities.join("|")})$`))
        expect(catalog[key] as string, `${name}: ${key}`).not.toMatch(/\$|R\$|€|price|preço|buy|compr|trial|teste grátis|assin|subscri/i)
      }
    }
    expect(Object.keys(pt).filter(isProKey).sort()).toEqual(Object.keys(en).filter(isProKey).sort())
  })

  it("practice.metronome.trainer.* and format.tempo_range exist in both locales, filled, with the same placeholders (052)", () => {
    const placeholders = (value: string | Record<string, string>) =>
      (typeof value === "string" ? [value] : Object.values(value))
        .flatMap(text => text.match(/\{\w+\}/g) ?? [])
        .filter((p, i, all) => all.indexOf(p) === i)
        .sort()
    const pt = load("pt-BR.json")
    const en = load("en-US.json")
    const isTrainerKey = (k: string) => k.startsWith("practice.metronome.trainer.") || k === "format.tempo_range"
    const keys = Object.keys(en).filter(isTrainerKey)
    expect(keys.length).toBe(31)
    expect(Object.keys(pt).filter(isTrainerKey).sort()).toEqual(keys.slice().sort())
    for (const key of keys) {
      expect(placeholders(pt[key]), key).toEqual(placeholders(en[key]))
      for (const catalog of [pt, en]) {
        const value = catalog[key]
        for (const text of typeof value === "string" ? [value] : Object.values(value)) {
          expect(text.trim(), key).not.toBe("")
        }
      }
    }
    for (const catalog of [pt, en]) {
      expect(Object.keys(catalog["practice.metronome.trainer.summary"] as object).sort()).toEqual(["one", "other"])
    }
  })

  it("trainer summary plural and the tempo range read in both languages (052)", () => {
    expect(tn("practice.metronome.trainer.summary", 1, {increment: "5"})).toBe("+5 bpm a cada compasso")
    expect(tn("practice.metronome.trainer.summary", 4, {increment: "5"})).toBe("+5 bpm a cada 4 compassos")
    expect(formatTempoRange(92, 120)).toBe("92→120 bpm")
    setLocale("en-US")
    expect(tn("practice.metronome.trainer.summary", 1, {increment: "5"})).toBe("+5 bpm every bar")
    expect(tn("practice.metronome.trainer.summary", 4, {increment: "5"})).toBe("+5 bpm every 4 bars")
    expect(formatTempoRange(92, 120)).toBe("92→120 bpm")
  })

  it("no practice value is written in capitals", () => {
    for (const file of files) {
      for (const [key, value] of Object.entries(load(file))) {
        if (!key.startsWith("practice.")) continue
        for (const text of typeof value === "string" ? [value] : Object.values(value)) {
          const letters = text.replace(/\{\w+\}/g, "").replace(/[^\p{L}]/gu, "")
          const allCaps = letters.length > 3 && letters === letters.toUpperCase()
          expect(allCaps, `${file}: ${key}`).toBe(false)
        }
      }
    }
  })

  it("every locale file is registered in LOCALES", async () => {
    const {currentLocale} = await import("../js/i18n/catalog")
    for (const file of files) {
      const code = file.replace(/\.json$/, "")
      const catalog = load(file)
      const key = Object.keys(catalog).find(k => typeof catalog[k] === "string" && catalog[k] !== load("pt-BR.json")[k])
      // Re-load the shipped file text through the module under test, not the test registry.
      vi.resetModules()
      const fresh = await import("../js/i18n/catalog")
      document.documentElement.lang = code
      expect(currentLocale()).toBe(code)
      if (key) expect(fresh.t(key), `${code}: ${key}`).toBe(catalog[key])
    }
  })

  it("every value is non-empty", () => {
    // Catalog flags: an empty value means "off" in that language (research R-10).
    const flags = new Set(["note_reader.show_solfege"])
    for (const file of files) {
      for (const [key, value] of Object.entries(load(file))) {
        if (flags.has(key)) continue
        for (const text of typeof value === "string" ? [value] : Object.values(value)) {
          expect(text.trim(), `${file}: ${key}`).not.toBe("")
        }
      }
    }
  })

  it("placeholders match across languages", () => {
    const placeholders = (value: string | Record<string, string>) =>
      (typeof value === "string" ? [value] : Object.entries(value).filter(([c]) => c !== "zero").map(([, v]) => v))
        .flatMap(text => text.match(/\{\w+\}/g) ?? [])
        .filter((p, i, all) => all.indexOf(p) === i)
        .sort()
    const [reference, ...rest] = files
    const base = load(reference)
    for (const file of rest) {
      const other = load(file)
      for (const key of Object.keys(base)) {
        expect(placeholders(other[key]), `${file}: ${key}`).toEqual(placeholders(base[key]))
      }
    }
  })

  it("fretboard.note.* are identical across languages", () => {
    const [reference, ...rest] = files
    const notes = (f: string) =>
      Object.fromEntries(Object.entries(load(f)).filter(([k]) => k.startsWith("fretboard.note.")))
    expect(Object.keys(notes(reference)).length).toBeGreaterThan(0)
    for (const file of rest) expect(notes(file), file).toEqual(notes(reference))
  })

  it("falls back to pt-BR when the active catalog lacks a key", () => {
    registerLocale("en", {})
    setLocale("en")
    expect(t("practice.header.edit_plan")).toBe("Editar plano")
    expect(tn("offline.pending", 1)).toBe("1 registro aguardando sincronização")
  })
})
