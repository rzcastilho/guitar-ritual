import {describe, expect, it} from "vitest"
import {bootDecision, type BootInput} from "../js/offline_shell"
import type {KeptDay, KeptWeek} from "../js/practice/kept_week"

const days = (statuses: KeptDay["status"][]): KeptDay[] =>
  statuses.map((status, i) => ({
    date: `2026-12-${28 + i}`,
    weekday: i + 1,
    status,
    opening: null,
  }))

function week(over: Partial<KeptWeek> = {}): KeptWeek {
  return {
    owner_id: "u1",
    week_start: "2026-12-28",
    week_end: "2027-01-03",
    confirmed_at: "2026-12-30T10:00:00Z",
    locale: "en",
    time_zone: "America/Sao_Paulo",
    days: days(["ok", "ok", "ok", "empty", "ok", "ok", "ok"]),
    streak: null,
    csrf_token: "t",
    schema: 1,
    ...over,
  }
}

const input = (over: Partial<BootInput> = {}): BootInput => ({
  path: "/practice",
  week: week(),
  ownerId: "u1",
  today: "2026-12-30",
  owedMarker: undefined,
  ...over,
})

describe("bootDecision", () => {
  it("mounts the practice on /practice with a usable week and an ok today", () => {
    expect(bootDecision(input())).toEqual({kind: "practice"})
  })

  it("mounts the practice for an empty today, which shows the nothing-planned state", () => {
    expect(bootDecision(input({today: "2026-12-31"}))).toEqual({kind: "practice"})
  })

  it("shows the notice with the way back on another path when a kept plan covers today", () => {
    for (const path of ["/plan", "/plans", "/"]) {
      expect(bootDecision(input({path}))).toEqual({kind: "notice", backToPractice: true})
    }
  })

  it("shows the plain notice with no kept week", () => {
    expect(bootDecision(input({week: undefined}))).toEqual({kind: "notice", backToPractice: false})
  })

  it("shows the plain notice for another owner, a week without today, an owed sign-out or another schema", () => {
    const plain = {kind: "notice", backToPractice: false}
    expect(bootDecision(input({ownerId: "u2"}))).toEqual(plain)
    expect(bootDecision(input({ownerId: null}))).toEqual(plain)
    expect(bootDecision(input({today: "2027-01-04"}))).toEqual(plain)
    expect(bootDecision(input({owedMarker: {owner_id: "u1", at: "x"}}))).toEqual(plain)
    expect(bootDecision(input({week: week({schema: 2})}))).toEqual(plain)
  })

  it("shows the plain notice when the week was kept without an active plan", () => {
    const noPlan = week({days: days(Array(7).fill("no_plan"))})
    expect(bootDecision(input({week: noPlan}))).toEqual({kind: "notice", backToPractice: false})
    expect(bootDecision(input({week: noPlan, path: "/plan"}))).toEqual({kind: "notice", backToPractice: false})
  })
})
