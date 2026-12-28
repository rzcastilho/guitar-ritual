import {afterEach, beforeEach, describe, expect, it} from "vitest"
import {projectStreak, renderStreak, type StreakSnapshot} from "../js/practice/streak"
import {t, tn} from "../js/i18n/catalog"
import enUS from "../js/i18n/locales/en-US.json"
import ptBR from "../js/i18n/locales/pt-BR.json"

// 2026-12-28 is a Monday.
function snap(over: Partial<StreakSnapshot> = {}): StreakSnapshot {
  return {week: "2026-12-28", practiced: [], run_before: 0, longest: 0, last_run: 0, ever: false, ...over}
}

function figures(view: ReturnType<typeof projectStreak>) {
  if (view.kind !== "figures") throw new Error("expected figures")
  return view
}

beforeEach(() => {
  document.documentElement.lang = "en-US"
})

afterEach(() => {
  document.documentElement.lang = "pt-BR"
})

describe("projectStreak", () => {
  it("is saved without a snapshot", () => {
    expect(projectStreak(null, "2026-12-30", [])).toEqual({kind: "saved"})
  })

  it("is saved when the snapshot is older than the previous week", () => {
    expect(projectStreak(snap({week: "2026-12-14", run_before: 4}), "2026-12-30", [])).toEqual({kind: "saved"})
  })

  it("is saved when the device clock is behind the snapshot", () => {
    expect(projectStreak(snap({week: "2026-12-28"}), "2026-12-20", [])).toEqual({kind: "saved"})
  })

  it("is saved for a malformed device date", () => {
    expect(projectStreak(snap(), "nope", [])).toEqual({kind: "saved"})
  })

  it("same week: the session just finished extends the run before", () => {
    const view = figures(projectStreak(snap({run_before: 4, longest: 4, last_run: 4, ever: true}), "2026-12-30", []))
    expect(view.current).toBe(5)
    expect(view.longest).toBe(5)
    expect(view.days.find(d => d.today)?.weekday).toBe(3)
    expect(view.days.filter(d => d.practiced).map(d => d.weekday)).toEqual([3])
  })

  it("same week already counted: the streak is unchanged and the practiced days are kept", () => {
    const view = figures(projectStreak(snap({practiced: [1], run_before: 4, longest: 9, ever: true}), "2026-12-30", []))
    expect(view.current).toBe(5)
    expect(view.longest).toBe(9)
    expect(view.days.filter(d => d.practiced).map(d => d.weekday)).toEqual([1, 3])
  })

  it("a second session on the same day keeps the count", () => {
    const view = figures(projectStreak(snap({practiced: [3], run_before: 4, ever: true}), "2026-12-30", ["2026-12-30"]))
    expect(view.current).toBe(5)
  })

  it("previous-week snapshot where that week counted: the run continues", () => {
    const view = figures(projectStreak(snap({week: "2026-12-21", practiced: [2], run_before: 3, ever: true}), "2026-12-28", []))
    expect(view.current).toBe(5)
    expect(view.days.filter(d => d.practiced).map(d => d.weekday)).toEqual([1])
  })

  it("previous-week snapshot where that week did not count: a new streak of one", () => {
    const view = figures(projectStreak(snap({week: "2026-12-21", practiced: [], run_before: 3, longest: 6, ever: true}), "2026-12-28", []))
    expect(view.current).toBe(1)
    expect(view.longest).toBe(6)
  })

  it("Sunday 23:59 stays in the old week, Monday 00:01 opens the next", () => {
    const base = snap({week: "2026-12-21", practiced: [2], run_before: 3, ever: true})
    expect(figures(projectStreak(base, "2026-12-27", [])).current).toBe(4)
    expect(figures(projectStreak(base, "2026-12-27", [])).days.find(d => d.today)?.weekday).toBe(7)
    expect(figures(projectStreak(base, "2026-12-28", [])).current).toBe(5)
  })

  it("crosses the year turn", () => {
    const view = figures(projectStreak(snap({week: "2026-12-28", practiced: [2], run_before: 2, ever: true}), "2027-01-04", []))
    expect(view.current).toBe(4)
    expect(view.days.find(d => d.today)?.weekday).toBe(1)
  })

  it("never lets longest fall below current", () => {
    expect(figures(projectStreak(snap({run_before: 20, longest: 12}), "2026-12-30", [])).longest).toBe(21)
  })

  it("counts pending sessions of this week on their days", () => {
    const view = figures(projectStreak(snap({run_before: 1, ever: true}), "2026-12-30", ["2026-12-29"]))
    expect(view.days.filter(d => d.practiced).map(d => d.weekday)).toEqual([2, 3])
  })
})

describe("Sunday to Monday (FR-012, FR-013)", () => {
  it("a pending fact dated Sunday on a Monday device date counts for the previous week", () => {
    const base = snap({week: "2026-12-21", practiced: [], run_before: 3, longest: 3, last_run: 3, ever: true})
    const view = figures(projectStreak(base, "2026-12-28", ["2026-12-27"]))
    // Sunday's week joins the run of 3, then Monday's session opens a fifth week.
    expect(view.current).toBe(5)
    expect(view.days.filter(d => d.practiced).map(d => d.weekday)).toEqual([1])
    expect(view.days.find(d => d.today)?.weekday).toBe(1)
  })

  it("the same Sunday fact does not count for the new week", () => {
    const base = snap({week: "2026-12-28", run_before: 4, ever: true})
    const view = figures(projectStreak(base, "2026-12-28", ["2026-12-27"]))
    expect(view.days.filter(d => d.practiced).map(d => d.weekday)).toEqual([1])
    expect(view.current).toBe(5)
  })

  it("a Sunday fact with a Sunday device date stays in its week", () => {
    const base = snap({week: "2026-12-21", practiced: [2], run_before: 3, ever: true})
    const view = figures(projectStreak(base, "2026-12-27", ["2026-12-27"]))
    expect(view.current).toBe(4)
    expect(view.days.filter(d => d.practiced).map(d => d.weekday)).toEqual([2, 7])
  })

  it("holds across the year turn, a 53-week year and a device zone far from the server", () => {
    // 2026 has 53 ISO weeks: Sunday 2027-01-03 closes the week of Monday 2026-12-28.
    const base = snap({week: "2026-12-28", practiced: [], run_before: 6, ever: true})
    const sunday = figures(projectStreak(base, "2027-01-03", ["2027-01-03"]))
    expect(sunday.current).toBe(7)
    expect(sunday.days.find(d => d.today)?.weekday).toBe(7)
    // Device dates are plain calendar dates, so a Pacific/Kiritimati or Pacific/Pago_Pago
    // device lands on the same weeks as any other zone.
    const monday = figures(projectStreak(base, "2027-01-04", ["2027-01-03"]))
    expect(monday.current).toBe(8)
    expect(monday.days.find(d => d.today)?.weekday).toBe(1)
  })

  it("a Sunday fact does not bridge a gap of one empty week", () => {
    const base = snap({week: "2026-12-14", practiced: [], run_before: 5, longest: 5, ever: true})
    expect(projectStreak(base, "2026-12-28", ["2026-12-27"])).toEqual({kind: "saved"})
  })
})

describe("renderStreak", () => {
  it("renders the figures with the contract ids", () => {
    const node = renderStreak(projectStreak(snap({run_before: 4, longest: 9, ever: true}), "2026-12-30", []), "compact")
    expect(node.id).toBe("practice-summary-streak")
    expect(node.dataset.kind).toBe("figures")
    expect(node.querySelector("#practice-summary-streak-current")?.textContent).toBe("5 weeks in a row")
    expect(node.querySelector("#practice-summary-streak-longest")?.textContent).toBe("Longest streak: 9 weeks")
    expect(node.querySelector("#practice-summary-streak-days")?.getAttribute("aria-label")).toBe("This week")
    for (let n = 1; n <= 7; n++) expect(node.querySelector(`#practice-summary-streak-day-${n}`)).not.toBeNull()
    const today = node.querySelector("#practice-summary-streak-day-3")!
    expect(today.getAttribute("data-today")).toBe("true")
    expect(today.getAttribute("data-practiced")).toBe("true")
    expect(today.textContent).toContain("Wednesday, today, practiced")
    expect(node.querySelector("#practice-summary-streak-day-1")!.textContent).toContain("Monday")
    expect(node.querySelector("#practice-summary-streak-saved")).toBeNull()
  })

  it("uses the singular form for one week", () => {
    const node = renderStreak(projectStreak(snap({ever: true}), "2026-12-30", []), "compact")
    expect(node.querySelector("#practice-summary-streak-current")?.textContent).toBe("1 week in a row")
  })

  it("renders the saved message without a number", () => {
    const node = renderStreak({kind: "saved"}, "compact")
    expect(node.dataset.kind).toBe("saved")
    expect(node.querySelector("#practice-summary-streak-saved")?.textContent).toBe(t("practice.summary.streak.saved"))
    expect(node.querySelector("#practice-summary-streak-current")).toBeNull()
    expect(node.textContent).not.toMatch(/\d/)
  })

  it("uses the Portuguese catalog", () => {
    document.documentElement.lang = "pt-BR"
    expect(tn("practice.summary.streak.current", 3)).toContain("3")
  })
})

describe("streak copy", () => {
  const BANNED = {
    "en-US": ["lost", "lose", "broken", "break", "failed", "fail", "reset", "behind", "risk"],
    "pt-BR": ["perdeu", "perdida", "perder", "quebrou", "quebrada", "falhou", "zerou", "zerada", "atrasado", "risco"],
  } as const
  const CATALOGS = {"en-US": enUS as Record<string, unknown>, "pt-BR": ptBR as Record<string, unknown>}

  for (const locale of ["en-US", "pt-BR"] as const) {
    it(`has no banned word or exclamation mark in ${locale}`, () => {
      const keys = Object.keys(CATALOGS[locale]).filter(key => key.startsWith("practice.summary.streak."))
      expect(keys.length).toBeGreaterThanOrEqual(7)
      for (const key of keys) {
        const entry = CATALOGS[locale][key]
        const texts = typeof entry === "string" ? [entry] : Object.values(entry as Record<string, string>)
        for (const text of texts) {
          expect(text).not.toContain("!")
          for (const word of BANNED[locale]) expect(text.toLowerCase(), `${key}: ${word}`).not.toMatch(new RegExp(`\\b${word}\\b`))
        }
      }
    })
  }

  it("has the same streak keys in both locales", () => {
    const pick = (c: Record<string, unknown>) => Object.keys(c).filter(k => k.startsWith("practice.summary.streak.")).sort()
    expect(pick(CATALOGS["pt-BR"])).toEqual(pick(CATALOGS["en-US"]))
  })
})
