import {afterEach, beforeEach, describe, expect, it, vi} from "vitest"
import type {Change} from "../js/plan/model"
import {
  BACKOFF_SECONDS,
  NOTES_DEBOUNCE_MS,
  REPLY_TIMEOUT_MS,
  SyncQueue,
  type Reply,
  type SyncStatus,
} from "../js/plan/sync"

type Sent = {change: Change; reply: (reply: Reply) => void}

function harness() {
  const sent: Sent[] = []
  const statuses: SyncStatus[] = []
  const applied: Change[] = []
  const rejected: Array<{change: Change; reply: Reply}> = []
  const dropped: Change[][] = []
  const planGone: Array<{message: string | undefined; dropped: Change[]}> = []
  let n = 0
  const queue = new SyncQueue({
    planId: "plan-1",
    onPlanGone: (message, changes) => planGone.push({message, dropped: changes}),
    push: (change, reply) => sent.push({change, reply}),
    onStatus: status => statuses.push(status),
    onApplied: change => applied.push(change),
    onRejected: (change, reply) => rejected.push({change, reply}),
    onDropped: changes => dropped.push(changes),
    uuid: () => `change-${++n}`,
  })
  return {queue, sent, statuses, applied, rejected, dropped, planGone}
}

const ok = (): Reply => ({status: "ok"})
const update = (block_id: string, value: number | string = 20) =>
  ({op: "update", block_id, field: "duration_minutes", value}) as const

beforeEach(() => vi.useFakeTimers())
afterEach(() => vi.useRealTimers())

describe("plan scope", () => {
  it("stamps every change with the plan id", () => {
    const {queue, sent} = harness()
    queue.enqueue(update("a"))
    queue.queueNotes("b", "hello")
    queue.flushNotes("b")
    sent[0].reply(ok())
    expect(sent.map(s => s.change.plan_id)).toEqual(["plan-1", "plan-1"])
  })

  it("plan_gone drops the whole queue and the debounced notes and stops sending", () => {
    const {queue, sent, planGone, statuses} = harness()
    queue.enqueue(update("a"))
    queue.enqueue(update("b"))
    queue.queueNotes("c", "typing")

    sent[0].reply({status: "plan_gone", message: "Deleted"})

    expect(planGone).toHaveLength(1)
    expect(planGone[0].message).toBe("Deleted")
    expect(planGone[0].dropped.map(c => c.id)).toEqual(["change-1", "change-2"])
    expect(queue.isDirty()).toBe(false)
    expect(statuses).not.toContain("saved")

    queue.enqueue(update("d"))
    vi.advanceTimersByTime(NOTES_DEBOUNCE_MS * 2)
    expect(sent).toHaveLength(1)
    expect(queue.pending()).toHaveLength(0)
  })
})

describe("ordering", () => {
  it("sends one change at a time, in order", () => {
    const {queue, sent} = harness()
    queue.enqueue(update("a", 10))
    queue.enqueue(update("a", 15))
    queue.enqueue(update("b", 20))
    expect(sent.map(s => s.change.id)).toEqual(["change-1"])

    sent[0].reply(ok())
    expect(sent.map(s => s.change.id)).toEqual(["change-1", "change-2"])
    sent[1].reply(ok())
    sent[2].reply(ok())
    expect(sent.map(s => s.change.id)).toEqual(["change-1", "change-2", "change-3"])
    expect(queue.isDirty()).toBe(false)
  })

  it("is dirty from enqueue until the reply", () => {
    const {queue, sent} = harness()
    expect(queue.isDirty()).toBe(false)
    queue.enqueue(update("a"))
    expect(queue.isDirty()).toBe(true)
    sent[0].reply(ok())
    expect(queue.isDirty()).toBe(false)
  })
})

describe("failures and backoff", () => {
  it("marks the change unsaved after 10 s without a reply and resends it", () => {
    const {queue, sent, statuses} = harness()
    queue.enqueue(update("a"))
    vi.advanceTimersByTime(REPLY_TIMEOUT_MS)
    expect(statuses).toEqual(["unsaved"])
    expect(queue.pending()[0].status).toBe("failed")

    vi.advanceTimersByTime(BACKOFF_SECONDS[0] * 1000)
    expect(sent).toHaveLength(2)
    expect(sent[1].change.id).toBe("change-1")
    expect(statuses).toEqual(["unsaved", "resending"])
  })

  it("ignores a late reply to an attempt that timed out", () => {
    const {queue, sent, applied} = harness()
    queue.enqueue(update("a"))
    vi.advanceTimersByTime(REPLY_TIMEOUT_MS)
    sent[0].reply(ok())
    expect(applied).toHaveLength(0)
    expect(queue.isDirty()).toBe(true)
  })

  it("backs off 1, 2, 4, 8, 16, 30, 30 seconds after retry replies", () => {
    const {queue, sent} = harness()
    queue.enqueue(update("a"))
    const waits: number[] = []
    for (let i = 0; i < 7; i++) {
      sent[i].reply({status: "retry"})
      const before = sent.length
      let waited = 0
      while (sent.length === before && waited < 60_000) {
        vi.advanceTimersByTime(1000)
        waited += 1000
      }
      waits.push(waited / 1000)
    }
    expect(waits).toEqual([1, 2, 4, 8, 16, 30, 30])
  })

  it("resets the backoff after a confirmed change", () => {
    const {queue, sent} = harness()
    queue.enqueue(update("a"))
    sent[0].reply({status: "retry"})
    vi.advanceTimersByTime(1000)
    sent[1].reply({status: "retry"})
    vi.advanceTimersByTime(2000)
    sent[2].reply(ok())
    queue.enqueue(update("b"))
    sent[3].reply({status: "retry"})
    vi.advanceTimersByTime(1000)
    expect(sent).toHaveLength(5)
  })

  it("announces all saved once the unsaved change is confirmed", () => {
    const {queue, sent, statuses} = harness()
    queue.enqueue(update("a"))
    sent[0].reply({status: "retry"})
    vi.advanceTimersByTime(1000)
    sent[1].reply(ok())
    expect(statuses).toEqual(["unsaved", "resending", "saved"])
  })

  it("does not announce saved after an ordinary change", () => {
    const {queue, sent, statuses} = harness()
    queue.enqueue(update("a"))
    sent[0].reply(ok())
    expect(statuses).toEqual([])
  })
})

describe("connection", () => {
  it("returns the change in flight to the head and holds while disconnected", () => {
    const {queue, sent, statuses} = harness()
    queue.enqueue(update("a", 10))
    queue.enqueue(update("b", 15))
    queue.disconnected()
    expect(statuses).toEqual(["unsaved"])
    expect(queue.pending().map(c => [c.id, c.status])).toEqual([
      ["change-1", "failed"],
      ["change-2", "pending"],
    ])

    queue.enqueue(update("c", 20))
    vi.advanceTimersByTime(120_000)
    expect(sent).toHaveLength(1)
  })

  it("resends in order on reconnection without duplicating", () => {
    const {queue, sent} = harness()
    queue.enqueue(update("a", 10))
    queue.enqueue(update("b", 15))
    queue.disconnected()
    queue.reconnected()
    expect(sent.map(s => s.change.id)).toEqual(["change-1", "change-1"])
    sent[1].reply({status: "ok", duplicate: true})
    expect(sent.map(s => s.change.id)).toEqual(["change-1", "change-1", "change-2"])
    sent[2].reply(ok())
    expect(queue.isDirty()).toBe(false)
  })

  it("ignores the reply of an attempt cut off by a disconnect", () => {
    const {queue, sent, applied} = harness()
    queue.enqueue(update("a"))
    queue.disconnected()
    sent[0].reply(ok())
    expect(applied).toHaveLength(0)
    expect(queue.isDirty()).toBe(true)
  })

  it("resends immediately when the browser comes back online", () => {
    const {queue, sent} = harness()
    queue.enqueue(update("a"))
    sent[0].reply({status: "retry"})
    queue.online()
    expect(sent).toHaveLength(2)
  })
})

describe("terminal replies", () => {
  it.each([
    [{status: "invalid", errors: {value: "bad"}} as Reply],
    [{status: "full", day: 3} as Reply],
    [{status: "unavailable"} as Reply],
  ])("%j is shown and never resent", reply => {
    const {queue, sent, rejected} = harness()
    queue.enqueue(update("a"))
    queue.enqueue(update("b"))
    sent[0].reply(reply)
    expect(rejected).toHaveLength(1)
    expect(rejected[0].change.id).toBe("change-1")
    expect(sent.map(s => s.change.id)).toEqual(["change-1", "change-2"])
    sent[1].reply(ok())
    vi.advanceTimersByTime(120_000)
    expect(sent).toHaveLength(2)
  })

  it("gone drops the queued changes for the same block only", () => {
    const {queue, sent, rejected, dropped} = harness()
    queue.enqueue(update("a", 10))
    queue.enqueue(update("a", 15))
    queue.enqueue({op: "remove", block_id: "a"})
    queue.enqueue({op: "duplicate", block_id: "b", new_block_id: "a"})
    queue.enqueue(update("c", 20))
    sent[0].reply({status: "gone"})

    expect(rejected[0].reply.status).toBe("gone")
    expect(dropped[0].map(c => c.id)).toEqual(["change-2", "change-3", "change-4"])
    expect(queue.pending().map(c => c.id)).toEqual(["change-5"])
    expect(sent.map(s => s.change.id)).toEqual(["change-1", "change-5"])
  })
})

describe("notes debounce", () => {
  it("sends after one second without typing and counts as dirty meanwhile", () => {
    const {queue, sent} = harness()
    queue.queueNotes("a", "ab")
    expect(queue.isDirty()).toBe(true)
    vi.advanceTimersByTime(NOTES_DEBOUNCE_MS - 1)
    expect(sent).toHaveLength(0)
    vi.advanceTimersByTime(1)
    expect(sent).toHaveLength(1)
    expect(sent[0].change).toMatchObject({op: "update", field: "notes", value: "ab"})
  })

  it("restarts the wait while typing and keeps only the newest value", () => {
    const {queue, sent} = harness()
    queue.queueNotes("a", "a")
    vi.advanceTimersByTime(800)
    queue.queueNotes("a", "ab")
    vi.advanceTimersByTime(800)
    expect(sent).toHaveLength(0)
    vi.advanceTimersByTime(200)
    expect(sent).toHaveLength(1)
    expect(sent[0].change).toMatchObject({value: "ab"})
  })

  it("sends at once on blur", () => {
    const {queue, sent} = harness()
    queue.queueNotes("a", "text")
    queue.flushNotes("a")
    expect(sent).toHaveLength(1)
    vi.advanceTimersByTime(NOTES_DEBOUNCE_MS * 2)
    expect(sent).toHaveLength(1)
  })

  it("a newer value replaces an unsent queued one but not one already sent", () => {
    const {queue, sent} = harness()
    queue.enqueue(update("z"))
    queue.queueNotes("a", "one")
    queue.flushNotes("a")
    queue.queueNotes("a", "two")
    queue.flushNotes("a")
    const notes = queue.pending().filter(c => c.op === "update" && c.field === "notes")
    expect(notes).toHaveLength(1)
    expect(notes[0]).toMatchObject({value: "two"})

    sent[0].reply(ok())
    expect(sent[1].change).toMatchObject({value: "two"})
    queue.queueNotes("a", "three")
    queue.flushNotes("a")
    const after = queue.pending().filter(c => c.op === "update" && c.field === "notes")
    expect(after.map(c => (c.op === "update" ? c.value : null))).toEqual(["two", "three"])
  })

  it("flushes every block's notes when no id is given", () => {
    const {queue} = harness()
    queue.queueNotes("a", "x")
    queue.queueNotes("b", "y")
    queue.flushNotes()
    expect(queue.pending()).toHaveLength(2)
    expect(queue.isDirty()).toBe(true)
  })
})

describe("defaults", () => {
  it("generates uuid change ids when none is injected", () => {
    const sent: Change[] = []
    const queue = new SyncQueue({push: change => sent.push(change)})
    queue.enqueue(update("a"))
    expect(sent[0].id).toMatch(/^[0-9a-f-]{36}$/)
  })
})

describe("activity observation", () => {
  function observed() {
    const activity: string[] = []
    const sent: Sent[] = []
    const queue = new SyncQueue({
      push: (change, reply) => sent.push({change, reply}),
      onActivity: a => activity.push(a),
      uuid: () => `change-${sent.length + 1}`,
    })
    return {queue, sent, activity}
  }

  it("emits sending then idle when the queue is confirmed empty", () => {
    const {queue, sent, activity} = observed()
    queue.enqueue(update("a"))
    expect(activity).toEqual(["sending"])
    sent[0].reply(ok())
    expect(activity).toEqual(["sending", "idle"])
  })

  it("emits failed on timeout and on a retry reply", () => {
    const {queue, sent, activity} = observed()
    queue.enqueue(update("a"))
    vi.advanceTimersByTime(REPLY_TIMEOUT_MS)
    expect(activity).toEqual(["sending", "failed"])

    vi.advanceTimersByTime(BACKOFF_SECONDS[0] * 1000)
    sent[1].reply({status: "retry"})
    expect(activity).toEqual(["sending", "failed", "sending", "failed"])
  })

  it("does not emit idle while more changes wait", () => {
    const {queue, sent, activity} = observed()
    queue.enqueue(update("a", 10))
    queue.enqueue(update("a", 15))
    sent[0].reply(ok())
    expect(activity).toEqual(["sending", "sending"])
    sent[1].reply(ok())
    expect(activity.at(-1)).toBe("idle")
  })

  it("retryNow skips the back-off and isUnsaved gates correctly", () => {
    const {queue, sent} = observed()
    expect(queue.isUnsaved()).toBe(false)
    queue.enqueue(update("a"))
    expect(queue.isUnsaved()).toBe(false)
    vi.advanceTimersByTime(REPLY_TIMEOUT_MS)
    expect(queue.isUnsaved()).toBe(true)
    queue.retryNow()
    expect(sent).toHaveLength(2)
    sent[1].reply(ok())
    expect(queue.isUnsaved()).toBe(false)
  })
})
