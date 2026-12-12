import {afterEach, describe, expect, it} from "vitest"
import {registerLocale, t} from "../js/i18n/catalog"
import {formatDecimal, formatTime} from "../js/i18n/format"

// A third language needs a catalog and nothing else: `Intl` supplies its formats.
describe("stub language es-ES", () => {
  afterEach(() => {
    document.documentElement.lang = "pt-BR"
  })

  it("uses its catalog and its number and time formats", () => {
    registerLocale("es-ES", {"plan.day.monday": "Texto español"})
    document.documentElement.lang = "es-ES"

    expect(t("plan.day.monday")).toBe("Texto español")
    expect(formatDecimal(0.75, 2)).toBe("0,75")
    expect(formatTime(new Date("2026-12-12T14:32:00Z"), "UTC")).toBe("14:32")
  })

  it("falls back to pt-BR for a key the catalog lacks", () => {
    registerLocale("es-ES", {})
    document.documentElement.lang = "es-ES"
    expect(t("plan.day.monday")).not.toBe("plan.day.monday")
  })
})
