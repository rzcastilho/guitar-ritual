import {describe, expect, it, vi} from "vitest"
import {
  KEPT_WEEK_SCHEMA,
  fetchKeptWeek,
  refreshKeptWeek,
  readKeptWeek,
  removeOthers,
  saveKeptWeek,
  usableForToday,
  type KeptWeek,
} from "../js/practice/kept_week"
import {keptWeekHost} from "../js/practice/host"
import {MemoryStore} from "../js/practice/store"

function week(owner = "owner-1", extra: Partial<KeptWeek> = {}): KeptWeek {
  return {
    owner_id: owner,
    week_start: "2026-12-28",
    week_end: "2027-01-03",
    confirmed_at: "2026-12-30T13:42:05Z",
    locale: "pt-BR",
    time_zone: "America/Sao_Paulo",
    days: [],
    streak: {week: "2026-12-28", practiced: [1], run_before: 2, longest: 3, last_run: 2, ever: true},
    csrf_token: "tok",
    schema: KEPT_WEEK_SCHEMA,
    ...extra,
  }
}

const reply = (status: number, body: unknown = {}) => async () =>
  new Response(JSON.stringify(body), {status, headers: {"content-type": "application/json"}})

describe("fetchKeptWeek", () => {
  it("returns the body of a 200 and asks with date and tz", async () => {
    let url = ""
    const body = {status: "ok", ...week()}
    const result = await fetchKeptWeek("2026-12-30", "America/Sao_Paulo", {
      fetch: async input => {
        url = input
        return new Response(JSON.stringify(body), {status: 200})
      },
    })
    expect(result?.owner_id).toBe("owner-1")
    expect(url).toBe("/practice/week?date=2026-12-30&tz=America%2FSao_Paulo")
  })

  it.each([401, 422, 503])("returns null on %i", async status => {
    expect(await fetchKeptWeek("2026-12-30", "UTC", {fetch: reply(status, {status: "x"})})).toBeNull()
  })

  it("returns null on a network error or a body of another schema", async () => {
    expect(await fetchKeptWeek("2026-12-30", "UTC", {fetch: async () => Promise.reject(new TypeError("offline"))})).toBeNull()
    expect(await fetchKeptWeek("2026-12-30", "UTC", {fetch: reply(200, week("o", {schema: 2}))})).toBeNull()
  })
})

describe("saveKeptWeek / readKeptWeek", () => {
  it("replaces the record on a 200 of the current owner and mirrors the streak", async () => {
    const store = new MemoryStore()
    expect(await saveKeptWeek(week(), "owner-1", {store})).toBe(true)
    expect(await saveKeptWeek(week("owner-1", {confirmed_at: "2026-12-30T15:00:00Z"}), "owner-1", {store})).toBe(true)
    expect((await readKeptWeek("owner-1", {store}))?.confirmed_at).toBe("2026-12-30T15:00:00Z")
    expect((await store.getStreak("owner-1"))?.longest).toBe(3)
  })

  it("leaves the record unchanged for a failed refresh, another owner or no owner", async () => {
    const store = new MemoryStore()
    await saveKeptWeek(week(), "owner-1", {store})
    expect(await saveKeptWeek(null, "owner-1", {store})).toBe(false)
    expect(await saveKeptWeek(week("owner-2"), "owner-1", {store})).toBe(false)
    expect(await saveKeptWeek(week(), null, {store})).toBe(false)
    expect((await readKeptWeek("owner-1", {store}))?.confirmed_at).toBe("2026-12-30T13:42:05Z")
    expect(await readKeptWeek("owner-2", {store})).toBeUndefined()
  })

  it("ignores a stored record of another schema", async () => {
    const store = new MemoryStore()
    await store.putKeptWeek(week("owner-1", {schema: 2}))
    expect(await readKeptWeek("owner-1", {store})).toBeUndefined()
  })
})

describe("removeOthers", () => {
  it("keeps only the current owner's record", async () => {
    const store = new MemoryStore()
    await store.putKeptWeek(week("owner-1"))
    await store.putKeptWeek(week("owner-2"))
    await removeOthers("owner-2", {store})
    expect(await readKeptWeek("owner-1", {store})).toBeUndefined()
    expect(await readKeptWeek("owner-2", {store})).toBeDefined()
  })
})

describe("usableForToday", () => {
  const today = "2026-12-30"
  it.each([
    ["same owner, today in the week", week(), "owner-1", today, undefined, true],
    ["first day of the week", week(), "owner-1", "2026-12-28", undefined, true],
    ["last day of the week", week(), "owner-1", "2027-01-03", undefined, true],
    ["other owner", week(), "owner-2", today, undefined, false],
    ["no signed-in owner", week(), null, today, undefined, false],
    ["today before the week", week(), "owner-1", "2026-12-27", undefined, false],
    ["today after the week", week(), "owner-1", "2027-01-04", undefined, false],
    ["sign-out owed", week(), "owner-1", today, {name: "sign_out_owed"}, false],
    ["wrong schema", week("owner-1", {schema: 2}), "owner-1", today, undefined, false],
    ["no record", undefined, "owner-1", today, undefined, false],
  ])("%s", (_name, kept, owner, day, marker, expected) => {
    expect(usableForToday(kept, owner, day, marker)).toBe(expected)
  })

  it.each(["empty", "no_plan", "ok"] as const)("does not look at a day status (%s)", status => {
    const kept = week("owner-1", {days: [{date: today, weekday: 3, status, opening: null}]})
    expect(usableForToday(kept, "owner-1", today, undefined)).toBe(true)
  })
})

describe("refreshKeptWeek", () => {
  function refresh(extra: Parameters<typeof refreshKeptWeek>[0] = {}) {
    const store = new MemoryStore()
    const fetch = vi.fn(async (_input: string, _init?: RequestInit) => new Response(JSON.stringify(week("owner-1")), {status: 200}))
    const done = new Promise<boolean>(resolve => {
      refreshKeptWeek({
        store,
        fetch,
        ownerId: () => "owner-1",
        online: () => true,
        now: () => new Date("2026-12-30T15:00:00Z"),
        timeZone: () => "America/Sao_Paulo",
        idle: task => task(),
        delayMs: 0,
        done: resolve,
        ...extra,
      })
    })
    return {store, fetch, done}
  }

  it("fetches the week of the device date with no-store and keeps it", async () => {
    const {store, fetch, done} = refresh()
    expect(await done).toBe(true)
    expect(fetch).toHaveBeenCalledOnce()
    expect(fetch.mock.calls[0]![0]).toBe("/practice/week?date=2026-12-30&tz=America%2FSao_Paulo")
    expect(fetch.mock.calls[0]![1]?.cache).toBe("no-store")
    expect((await readKeptWeek("owner-1", {store}))?.owner_id).toBe("owner-1")
  })

  it("does nothing while offline or signed out", async () => {
    for (const extra of [{online: () => false}, {ownerId: () => null}]) {
      const {fetch, done} = refresh(extra)
      expect(await done).toBe(false)
      expect(fetch).not.toHaveBeenCalled()
    }
  })

  it("keeps the record when the server answers 503", async () => {
    const store = new MemoryStore()
    await saveKeptWeek(week("owner-1", {confirmed_at: "2026-12-29T10:00:00Z"}), "owner-1", {store})
    const {done} = refresh({store, fetch: reply(503, {status: "retry"})})
    expect(await done).toBe(false)
    expect((await readKeptWeek("owner-1", {store}))?.confirmed_at).toBe("2026-12-29T10:00:00Z")
  })

  it("debounces calls that follow each other into one request", async () => {
    vi.useFakeTimers()
    try {
      const fetch = vi.fn(async (_input: string, _init?: RequestInit) => new Response(JSON.stringify(week("owner-1")), {status: 200}))
      const options = {
        store: new MemoryStore(),
        fetch,
        ownerId: () => "owner-1",
        online: () => true,
        timeZone: () => "UTC",
        idle: (task: () => void) => task(),
      }
      refreshKeptWeek(options)
      await vi.advanceTimersByTimeAsync(1000)
      refreshKeptWeek(options)
      await vi.advanceTimersByTimeAsync(1999)
      expect(fetch).not.toHaveBeenCalled()
      await vi.advanceTimersByTimeAsync(1)
      expect(fetch).toHaveBeenCalledOnce()
    } finally {
      vi.useRealTimers()
    }
  })
})

describe("the kept takes limit travels with the kept week (068)", () => {
  // A plain number given by the server in the week; the tests pick their own.
  const LIMIT = 2

  it("is stored with the week, as a number or absent, and read back unchanged", async () => {
    const store = new MemoryStore()
    await saveKeptWeek(week("owner-1", {max_kept_takes: LIMIT}), "owner-1", {store})
    expect((await readKeptWeek("owner-1", {store}))?.max_kept_takes).toBe(LIMIT)

    await saveKeptWeek(week("owner-1"), "owner-1", {store})
    expect((await readKeptWeek("owner-1", {store}))?.max_kept_takes).toBeUndefined()
  })

  it("an offline start uses it; an absent or invalid value means no limit", () => {
    expect(keptWeekHost(week("owner-1", {max_kept_takes: LIMIT})).maxKeptTakes?.()).toBe(LIMIT)
    expect(keptWeekHost(week("owner-1")).maxKeptTakes?.()).toBe(Number.POSITIVE_INFINITY)
    expect(keptWeekHost(week("owner-1", {max_kept_takes: 0})).maxKeptTakes?.()).toBe(Number.POSITIVE_INFINITY)
  })

  it("the next online refresh replaces it", () => {
    const host = keptWeekHost(week("owner-1", {max_kept_takes: LIMIT}))
    host.replaceWeek(week("owner-1"))
    expect(host.maxKeptTakes?.()).toBe(Number.POSITIVE_INFINITY)
  })
})

describe("the locked Pro tools travel with the kept week (069)", () => {
  const LOCKED = ["note_reader", "speed_trainer"]

  it("are stored with the week, as a list or absent, and read back unchanged", async () => {
    const store = new MemoryStore()
    await saveKeptWeek(week("owner-1", {locked_tools: LOCKED}), "owner-1", {store})
    expect((await readKeptWeek("owner-1", {store}))?.locked_tools).toEqual(LOCKED)

    await saveKeptWeek(week("owner-1"), "owner-1", {store})
    expect((await readKeptWeek("owner-1", {store}))?.locked_tools).toBeUndefined()
  })

  it("an offline start uses them; an absent or invalid field means nothing locked", () => {
    expect([...(keptWeekHost(week("owner-1", {locked_tools: LOCKED})).lockedTools?.() ?? [])].sort()).toEqual(LOCKED)
    expect(keptWeekHost(week("owner-1")).lockedTools?.().size).toBe(0)
    const invalid = week("owner-1", {locked_tools: "note_reader" as unknown as string[]})
    expect(keptWeekHost(invalid).lockedTools?.().size).toBe(0)
  })

  it("the next online refresh replaces them", () => {
    const host = keptWeekHost(week("owner-1", {locked_tools: LOCKED}))
    host.replaceWeek(week("owner-1"))
    expect(host.lockedTools?.().size).toBe(0)
  })
})
