import {describe, expect, it} from "vitest"
import ptBR from "../js/i18n/locales/pt-BR.json"
import {pseudoize, pseudoizeCatalog} from "../js/i18n/pseudo"

describe("pseudoize", () => {
  it("wraps in brackets and is at least 40% longer", () => {
    for (const text of ["Plano", "Salvar alterações", "x"]) {
      const out = pseudoize(text)
      expect(out.startsWith("⟦") && out.endsWith("⟧")).toBe(true)
      expect(out.length - 2).toBeGreaterThanOrEqual(Math.ceil(1.4 * text.length))
    }
  })

  it("keeps placeholders and the plural #", () => {
    const out = pseudoize("{count} registros de {name} (# itens)")
    expect(out).toContain("{count}")
    expect(out).toContain("{name}")
    expect(out).toContain("#")
    expect(out).not.toContain("registros")
  })

  it("accents letters", () => {
    expect(pseudoize("aeiou")).toContain("àéîõü")
  })

  it("keeps every key and plural shape of a catalog", () => {
    const out = pseudoizeCatalog(ptBR as Record<string, string | Record<string, string>>)
    expect(Object.keys(out)).toEqual(Object.keys(ptBR))
    for (const [key, entry] of Object.entries(ptBR)) {
      expect(typeof out[key]).toBe(typeof entry)
    }
  })
})

describe("pseudoize padding", () => {
  it("wraps at spaces", () => {
    expect(pseudoize("Salvar alterações agora").split(" ").length).toBeGreaterThan(3)
  })
})
