import {afterEach, describe, expect, it} from "vitest"
import {
  formatBlock,
  formatConfirmedAt,
  formatCents,
  formatDayMonth,
  formatDecimal,
  formatFrequency,
  formatNoteName,
  formatOrdinal,
  formatRecordedAt,
  formatRelativeDay,
  formatSolfegeName,
  formatSpeed,
  formatTime,
  formatTotal,
  showsSolfege,
} from "../js/i18n/format"

const setLocale = (locale: string) => {
  document.documentElement.lang = locale
}

afterEach(() => setLocale("pt-BR"))

// 12 Dec 2026, 14:32 UTC; rendered in UTC so the run does not depend on the machine's zone.
const AFTERNOON = new Date("2026-12-12T14:32:00Z")
const UTC = "UTC"

describe("formatDecimal", () => {
  it("uses the language's separators", () => {
    setLocale("en-US")
    expect(formatDecimal(81.5, 1)).toBe("81.5")
    expect(formatDecimal(1234.5, 1)).toBe("1,234.5")
    setLocale("pt-BR")
    expect(formatDecimal(81.5, 1)).toBe("81,5")
    expect(formatDecimal(1234.5, 1)).toBe("1.234,5")
  })

  it("pads to the requested digits", () => {
    setLocale("en-US")
    expect(formatDecimal(3, 2)).toBe("3.00")
    setLocale("pt-BR")
    expect(formatDecimal(3, 0)).toBe("3")
  })
})

describe("formatFrequency", () => {
  it("reads one decimal and Hz in each language", () => {
    setLocale("en-US")
    expect(formatFrequency(82.41)).toBe("82.4 Hz")
    setLocale("pt-BR")
    expect(formatFrequency(82.41)).toBe("82,4 Hz")
  })
})

describe("formatSpeed", () => {
  it("reads 0.75× in English and 0,75× in Portuguese", () => {
    setLocale("en-US")
    expect(formatSpeed(0.75)).toBe("0.75×")
    expect(formatSpeed(1)).toBe("1×")
    setLocale("pt-BR")
    expect(formatSpeed(0.75)).toBe("0,75×")
    expect(formatSpeed(0.5)).toBe("0,5×")
  })
})

describe("formatTime", () => {
  it("is 12-hour in English and 24-hour in Portuguese", () => {
    setLocale("en-US")
    expect(formatTime(AFTERNOON, UTC).replace(/\s/g, " ")).toBe("2:32 PM")
    setLocale("pt-BR")
    expect(formatTime(AFTERNOON, UTC)).toBe("14:32")
  })
})

describe("formatDayMonth", () => {
  it("orders day and month by language", () => {
    setLocale("en-US")
    expect(formatDayMonth(AFTERNOON, UTC)).toBe("Dec 12")
    setLocale("pt-BR")
    expect(formatDayMonth(AFTERNOON, UTC)).toBe("12 de dez.")
  })
})

describe("formatRelativeDay", () => {
  const dayAfter = new Date("2026-12-13T09:00:00Z")
  const twoDaysAfter = new Date("2026-12-14T09:00:00Z")

  it("says Today and Yesterday, then the date", () => {
    setLocale("en-US")
    expect(formatRelativeDay(AFTERNOON, AFTERNOON, UTC).replace(/\s/g, " ")).toBe("Today, 2:32 PM")
    expect(formatRelativeDay(AFTERNOON, dayAfter, UTC).replace(/\s/g, " ")).toBe("Yesterday, 2:32 PM")
    expect(formatRelativeDay(AFTERNOON, twoDaysAfter, UTC).replace(/\s/g, " ")).toBe("Dec 12, 2:32 PM")
  })

  it("does the same in Portuguese", () => {
    setLocale("pt-BR")
    expect(formatRelativeDay(AFTERNOON, AFTERNOON, UTC)).toBe("Hoje, 14:32")
    expect(formatRelativeDay(AFTERNOON, dayAfter, UTC)).toBe("Ontem, 14:32")
    expect(formatRelativeDay(AFTERNOON, twoDaysAfter, UTC)).toBe("12 de dez., 14:32")
  })
})

describe("formatOrdinal", () => {
  it("English suffixes, including the teens", () => {
    setLocale("en-US")
    expect([1, 2, 3, 4, 11, 12, 13, 21, 22, 23, 101].map(formatOrdinal)).toEqual([
      "1st", "2nd", "3rd", "4th", "11th", "12th", "13th", "21st", "22nd", "23rd", "101st",
    ])
  })

  it("Portuguese uses one form", () => {
    setLocale("pt-BR")
    expect([1, 2, 3, 11].map(formatOrdinal)).toEqual(["1ª", "2ª", "3ª", "11ª"])
  })
})

describe("durations stay identical in both languages", () => {
  it.each(["en-US", "pt-BR"])("%s", (locale) => {
    setLocale(locale)
    expect(formatBlock(15)).toBe("15 min")
    expect(formatTotal(45)).toBe("45 min")
    expect(formatTotal(185)).toBe("3h 05")
  })
})

describe("formatRecordedAt", () => {
  const recorded = Date.parse("2026-12-14T19:42:00Z")

  it("joins the medium date and the short time with a middle dot (FR-014d)", () => {
    setLocale("en-US")
    expect(formatRecordedAt(recorded, UTC)).toBe("Dec 14, 2026 · 7:42 PM")
    setLocale("pt-BR")
    expect(formatRecordedAt(recorded, UTC)).toBe("14 de dez. de 2026 · 19:42")
  })
})

describe("formatNoteName", () => {
  it("writes the letter, accidental and octave", () => {
    setLocale("en-US")
    expect(formatNoteName(40, "sharp")).toBe("E2")
    expect(formatNoteName(39, "flat")).toBe("E♭2")
    expect(formatNoteName(51, "sharp")).toBe("D♯3")
    expect(formatNoteName(60, "sharp")).toBe("C4")
    expect(formatNoteName(59, "sharp")).toBe("B3")
    setLocale("pt-BR")
    expect(formatNoteName(40, "sharp")).toBe("E2")
    expect(formatNoteName(51, "sharp")).toBe("D♯3")
  })
})

describe("formatSolfegeName", () => {
  it("reads fixed-do syllables with accidental and octave in pt-BR", () => {
    setLocale("pt-BR")
    expect(formatSolfegeName(40, "sharp")).toBe("Mi 2")
    expect(formatSolfegeName(39, "flat")).toBe("Mi♭ 2")
    expect(formatSolfegeName(51, "flat")).toBe("Mi♭ 3")
    expect(formatSolfegeName(50, "sharp")).toBe("Ré 3")
    expect(formatSolfegeName(51, "sharp")).toBe("Ré♯ 3")
  })

  it("covers the seven syllables, their accidentals and octaves 1 to 6 (SC-008)", () => {
    setLocale("pt-BR")
    const syllables = ["Dó", "Ré", "Mi", "Fá", "Sol", "Lá", "Si"]
    const sharp = ["Dó", "Dó♯", "Ré", "Ré♯", "Mi", "Fá", "Fá♯", "Sol", "Sol♯", "Lá", "Lá♯", "Si"]
    const flat = ["Dó", "Ré♭", "Ré", "Mi♭", "Mi", "Fá", "Sol♭", "Sol", "Lá♭", "Lá", "Si♭", "Si"]
    for (let octave = 1; octave <= 6; octave++) {
      for (let pc = 0; pc < 12; pc++) {
        const midi = 12 * (octave + 1) + pc
        expect(formatSolfegeName(midi, "sharp")).toBe(`${sharp[pc]} ${octave}`)
        expect(formatSolfegeName(midi, "flat")).toBe(`${flat[pc]} ${octave}`)
      }
    }
    expect(new Set([0, 2, 4, 5, 7, 9, 11].map(pc => formatSolfegeName(48 + pc, "sharp").split(" ")[0]))).toEqual(
      new Set(syllables),
    )
  })
})

describe("formatCents", () => {
  it("signs the deviation and keeps zero bare", () => {
    setLocale("en-US")
    expect(formatCents(20)).toBe("+20 cents")
    expect(formatCents(-20)).toBe("\u221220 cents")
    expect(formatCents(0)).toBe("0 cents")
    expect(formatCents(-0)).toBe("0 cents")
    setLocale("pt-BR")
    expect(formatCents(20)).toBe("+20 cents")
    expect(formatCents(-20)).toBe("\u221220 cents")
    expect(formatCents(0)).toBe("0 cents")
  })

  it("uses the singular for one cent", () => {
    setLocale("en-US")
    expect(formatCents(1)).toBe("+1 cent")
    expect(formatCents(-1)).toBe("\u22121 cent")
    setLocale("pt-BR")
    expect(formatCents(1)).toBe("+1 cent")
  })
})

describe("showsSolfege", () => {
  it("follows the catalog flag, not the language code", () => {
    setLocale("pt-BR")
    expect(showsSolfege()).toBe(true)
    setLocale("en-US")
    expect(showsSolfege()).toBe(false)
  })
})

describe("formatConfirmedAt", () => {
  // Saturday 12 Dec 2026, 14:32 UTC.
  const NOW = new Date("2026-12-12T18:00:00Z")

  it("names the weekday and the time within six days", () => {
    expect(formatConfirmedAt("2026-12-12T14:32:00Z", NOW, "en-US", UTC)).toBe("Saturday · 2:32 PM")
    expect(formatConfirmedAt("2026-12-08T14:32:00Z", NOW, "en-US", UTC)).toBe("Tuesday · 2:32 PM")
    expect(formatConfirmedAt("2026-12-08T14:32:00Z", NOW, "pt-BR", UTC)).toBe("terça-feira · 14:32")
  })

  it("shows the date and the time after six days", () => {
    expect(formatConfirmedAt("2026-12-04T14:32:00Z", NOW, "en-US", UTC)).toBe("Dec 4, 2026 · 2:32 PM")
    expect(formatConfirmedAt("2026-12-04T14:32:00Z", NOW, "pt-BR", UTC)).toBe("4 de dez. de 2026 · 14:32")
  })

  it("renders in the given zone", () => {
    expect(formatConfirmedAt("2026-12-12T02:30:00Z", NOW, "en-US", "America/Sao_Paulo")).toBe("Friday · 11:30 PM")
  })

  it("keeps a plan confirmed a moment ahead of the clock as recent", () => {
    expect(formatConfirmedAt("2026-12-12T18:05:00Z", NOW, "en-US", UTC)).toBe("Saturday · 6:05 PM")
  })
})
