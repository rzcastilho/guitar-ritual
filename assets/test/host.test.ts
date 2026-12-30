import {describe, expect, it, vi} from "vitest"
import {engineIO, liveViewHost, type PracticeHost} from "../js/practice/host"
import type {DayReply, LoadReply} from "../js/practice/engine"

type Call = {event: string; payload: object; reply: (r: unknown) => void}

function hook() {
  const calls: Call[] = []
  return {calls, pushEvent: (event: string, payload: object, reply: (r: unknown) => void) => void calls.push({event, payload, reply})}
}

describe("liveViewHost", () => {
  it("pushes load, load_day and streak with the payloads the engine always sent", () => {
    const h = hook()
    const host = liveViewHost(h)
    host.load("2026-12-30", 3, () => {})
    host.loadDay("2026-12-30", 5, () => {})
    host.streak("2026-12-30", () => {})
    expect(h.calls.map(c => [c.event, c.payload])).toEqual([
      ["load", {date: "2026-12-30", weekday: 3}],
      ["load_day", {date: "2026-12-30", weekday: 5}],
      ["streak", {date: "2026-12-30"}],
    ])
  })

  it("hands each server reply to its own callback, unchanged", () => {
    const h = hook()
    const host = liveViewHost(h)
    const loaded = vi.fn()
    const day = vi.fn()
    host.load("2026-12-30", 3, loaded)
    host.loadDay("2026-12-30", 5, day)
    const noPlan = {status: "no_plan"}
    const empty = {status: "empty", message: "rest"}
    h.calls[0].reply(noPlan)
    h.calls[1].reply(empty)
    expect(loaded).toHaveBeenCalledWith(noPlan)
    expect(day).toHaveBeenCalledWith(empty)
  })

  it("signals every listener when the socket is back, until it is stopped", () => {
    const host = liveViewHost(hook())
    const first = vi.fn()
    const second = vi.fn()
    const stop = host.onConnection(first)
    host.onConnection(second)
    host.reconnected()
    stop()
    host.reconnected()
    expect(first).toHaveBeenCalledTimes(1)
    expect(second).toHaveBeenCalledTimes(2)
  })
})

describe("engineIO", () => {
  function fakeHost() {
    const seen: string[] = []
    const host: PracticeHost = {
      load: (date, weekday, onReply) => (seen.push(`load ${date} ${weekday}`), onReply({status: "no_plan"} as LoadReply)),
      loadDay: (date, weekday, onReply) => (seen.push(`load_day ${date} ${weekday}`), onReply({status: "empty"} as DayReply)),
      streak: (date, onReply) => (seen.push(`streak ${date}`), onReply({status: "ok", streak: null})),
      onConnection: () => () => {},
    }
    return {host, seen}
  }

  it("routes the engine's three events to the host and returns the replies", () => {
    const {host, seen} = fakeHost()
    const replies: unknown[] = []
    const io = engineIO(host)
    io.push("load", {date: "2026-12-30", weekday: 3}, r => replies.push(r))
    io.push("load_day", {date: "2026-12-30", weekday: 5}, r => replies.push(r))
    io.push("streak", {date: "2026-12-30"}, r => replies.push(r))
    expect(seen).toEqual(["load 2026-12-30 3", "load_day 2026-12-30 5", "streak 2026-12-30"])
    expect(replies).toEqual([{status: "no_plan"}, {status: "empty"}, {status: "ok", streak: null}])
  })

  it("refuses an event it does not know", () => {
    expect(() => engineIO(fakeHost().host).push("other", {}, () => {})).toThrow(/unknown practice event/)
  })

  it("liveViewHost through engineIO is the same pushEvent call as before the refactor", () => {
    const h = hook()
    engineIO(liveViewHost(h)).push("load", {date: "2026-12-30", weekday: 3}, () => {})
    expect(h.calls).toHaveLength(1)
    expect(h.calls[0]).toMatchObject({event: "load", payload: {date: "2026-12-30", weekday: 3}})
  })
})
