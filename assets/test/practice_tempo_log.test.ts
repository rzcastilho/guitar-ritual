import {describe, expect, it} from "vitest"
import type {ServerTempoEntry} from "../js/practice/session"
import type {Fact} from "../js/practice/store"
import {LogGuard, openingTempo, TempoLog} from "../js/practice/tempo_log"

const ZONE = "America/Sao_Paulo"

function server(id: string, exercise: string | null, bpm: number, at: string): ServerTempoEntry {
  return {id, exercise_id: exercise, exercise_name: `name-${exercise}`, bpm, logged_at: at}
}

function fact(kind: "tempo_logged" | "tempo_deleted", entry: ServerTempoEntry): Fact {
  return {id: `f-${kind}-${entry.id}`, kind, date: "2026-12-08", weekday: 2, plan_id: null, entry}
}

const A = "exercise-a"
const B = "exercise-b"

describe("TempoLog", () => {
  it("lists an exercise's history oldest to newest and ignores other exercises", () => {
    const log = TempoLog.from(
      [
        server("t2", A, 85, "2026-12-07T12:00:00.000000Z"),
        server("t1", A, 80, "2026-12-06T12:00:00.000000Z"),
        server("t3", B, 120, "2026-12-07T13:00:00.000000Z"),
      ],
      [],
    )
    expect(log.history(A).map(e => e.id)).toEqual(["t1", "t2"])
    expect(log.history(B).map(e => e.id)).toEqual(["t3"])
    expect(log.history("none")).toEqual([])
  })

  it("last is by logged_at then local_seq, pending entries included", () => {
    const log = TempoLog.from([server("t1", A, 80, "2026-12-07T12:00:00.000000Z")], [])
    expect(log.last(A)?.bpm).toBe(80)

    const same = "2026-12-07T12:00:00.000Z"
    log.add({id: "t2", exercise_id: A, exercise_name: "a", bpm: 90, logged_at: same})
    expect(log.last(A)).toMatchObject({id: "t2", pending: true})
    log.add({id: "t3", exercise_id: A, exercise_name: "a", bpm: 70, logged_at: same})
    expect(log.last(A)?.id).toBe("t3")
    expect(log.last("none")).toBeNull()
  })

  it("merges pending facts: a log adds a pending entry, a delete removes the entry", () => {
    const known = server("t1", A, 80, "2026-12-07T12:00:00.000000Z")
    const gone = server("t2", A, 85, "2026-12-07T13:00:00.000000Z")
    const fresh = server("t3", A, 90, "2026-12-08T09:00:00.000-03:00")

    const log = TempoLog.from([known, gone], [fact("tempo_logged", fresh), fact("tempo_deleted", gone)])

    expect(log.history(A).map(e => [e.id, e.pending])).toEqual([
      ["t1", false],
      ["t3", true],
    ])
  })

  it("a pending log of a known entry only marks it pending, a log then delete leaves nothing", () => {
    const known = server("t1", A, 80, "2026-12-07T12:00:00.000000Z")
    const added = server("t2", A, 90, "2026-12-08T09:00:00.000-03:00")
    const log = TempoLog.from([known], [fact("tempo_logged", known), fact("tempo_logged", added), fact("tempo_deleted", added)])

    expect(log.history(A).map(e => [e.id, e.pending])).toEqual([["t1", true]])
  })

  it("delete makes the previous entry the last", () => {
    const log = TempoLog.from(
      [server("t1", A, 80, "2026-12-07T12:00:00.000000Z"), server("t2", A, 95, "2026-12-07T13:00:00.000000Z")],
      [],
    )
    expect(log.last(A)?.id).toBe("t2")
    expect(log.remove("t2")?.bpm).toBe(95)
    expect(log.last(A)?.id).toBe("t1")
    expect(log.remove("t2")).toBeNull()
    log.remove("t1")
    expect(log.last(A)).toBeNull()
  })

  it("setPending marks exactly the given ids", () => {
    const log = TempoLog.from([server("t1", A, 80, "2026-12-07T12:00:00.000000Z")], [])
    log.add({id: "t2", exercise_id: A, exercise_name: "a", bpm: 90, logged_at: "2026-12-08T12:00:00.000Z"})
    expect(log.history(A).map(e => e.pending)).toEqual([false, true])

    log.setPending(new Set(["t1"]))
    expect(log.history(A).map(e => e.pending)).toEqual([true, false])
    log.setPending(new Set())
    expect(log.history(A).map(e => e.pending)).toEqual([false, false])
  })

  describe("ofDay", () => {
    const log = TempoLog.from(
      [
        server("before", A, 80, "2026-12-08T02:59:59.000Z"), // 23:59:59 on 12-07 in São Paulo
        server("start", A, 81, "2026-12-08T03:00:00.000Z"), // 00:00 on 12-08
        server("none", null, 70, "2026-12-08T15:00:00.000Z"),
        server("other", B, 100, "2026-12-08T12:00:00.000Z"),
        server("end", A, 82, "2026-12-09T02:59:59.000Z"), // 23:59:59 on 12-08
        server("after", A, 83, "2026-12-09T03:00:00.000Z"),
      ],
      [],
    )

    it("takes every exercise by local date in the zone, oldest first", () => {
      expect(log.ofDay("2026-12-08", ZONE).map(e => e.id)).toEqual(["start", "other", "none", "end"])
      expect(log.ofDay("2026-12-07", ZONE).map(e => e.id)).toEqual(["before"])
    })

    it("depends on the zone", () => {
      expect(log.ofDay("2026-12-08", "UTC").map(e => e.id)).toEqual(["before", "start", "other", "none"])
    })

    it("excludes an entry logged after midnight from the session that started the day before", () => {
      expect(log.ofDay("2026-12-07", ZONE).map(e => e.id)).not.toContain("start")
    })
  })
})

describe("openingTempo", () => {
  const block = {exercise_id: A, start_bpm: 80, target_bpm: 120}

  it("uses the block's starting tempo without entries", () => {
    expect(openingTempo(block, new TempoLog(), ZONE)).toEqual({bpm: 80, origin: "start", target: 120})
  })

  it("uses the last clean tempo of the exercise, with its local date", () => {
    const log = TempoLog.from([server("t1", A, 92, "2026-12-07T01:30:00.000Z"), server("t2", B, 50, "2026-12-08T01:00:00.000Z")], [])
    expect(openingTempo(block, log, ZONE)).toEqual({bpm: 92, origin: "last", date: "2026-12-06", target: 120})
  })

  it("uses a tempo above the target as is", () => {
    const log = TempoLog.from([server("t1", A, 140, "2026-12-07T12:00:00.000Z")], [])
    expect(openingTempo(block, log, ZONE)).toMatchObject({bpm: 140, origin: "last", target: 120})
  })

  it("counts a pending entry and falls back after a delete", () => {
    const log = TempoLog.from([server("t1", A, 92, "2026-12-07T12:00:00.000Z")], [])
    log.add({id: "t2", exercise_id: A, exercise_name: "a", bpm: 96, logged_at: "2026-12-08T12:00:00.000Z"})
    expect(openingTempo(block, log, ZONE).bpm).toBe(96)
    log.remove("t2")
    expect(openingTempo(block, log, ZONE).bpm).toBe(92)
    log.remove("t1")
    expect(openingTempo(block, log, ZONE)).toMatchObject({bpm: 80, origin: "start"})
  })

  it("keeps the opening tempo within 40-240", () => {
    const log = TempoLog.from([server("t1", A, 300, "2026-12-07T12:00:00.000Z")], [])
    expect(openingTempo(block, log, ZONE).bpm).toBe(240)
    expect(openingTempo({...block, start_bpm: 10}, new TempoLog(), ZONE).bpm).toBe(40)
  })

  it("a block without an exercise id starts at its tempo", () => {
    expect(openingTempo({...block, exercise_id: null}, new TempoLog(), ZONE).origin).toBe("start")
  })
})

describe("LogGuard", () => {
  it("ignores a second press within one second and accepts it after", () => {
    let now = 5000
    const guard = new LogGuard(() => now)
    expect(guard.accept()).toBe(true)
    now += 999
    expect(guard.accept()).toBe(false)
    now += 1
    expect(guard.accept()).toBe(true)
    now += 500
    expect(guard.accept()).toBe(false)
  })

  it("measures from the last accepted press, not from ignored ones", () => {
    let now = 0
    const guard = new LogGuard(() => now)
    guard.accept()
    now = 600
    guard.accept()
    now = 1000
    expect(guard.accept()).toBe(true)
  })
})
