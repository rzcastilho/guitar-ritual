import {describe, expect, it} from "vitest"
import {PRACTICE_RACE_MS, swRoute, type RouteRequest} from "../js/sw_route"

const origin = "https://fretmonk.test"
const request = (path: string, over: Partial<RouteRequest> = {}): RouteRequest => ({
  method: "GET",
  mode: "navigate",
  url: `${origin}${path}`,
  origin,
  ...over,
})
const idle = {signOutOwed: false}
const owed = {signOutOwed: true}

describe("swRoute", () => {
  it("races /practice against 5 000 ms, whatever the query", () => {
    expect(PRACTICE_RACE_MS).toBe(5000)
    expect(swRoute(request("/practice"), idle)).toEqual({kind: "race", ms: 5000})
    expect(swRoute(request("/practice?plan=1#x"), idle)).toEqual({kind: "race", ms: 5000})
  })

  it("answers every other navigation from the network, the cached shell only on error", () => {
    for (const path of ["/", "/plan", "/plans", "/practice/week", "/practices", "/offline", "/exercises/1"]) {
      expect(swRoute(request(path), idle)).toEqual({kind: "network-or-shell"})
    }
  })

  it("leaves non-GET requests alone", () => {
    expect(swRoute(request("/practice", {method: "POST"}), idle)).toEqual({kind: "ignore"})
    expect(swRoute(request("/practice", {method: "POST"}), owed)).toEqual({kind: "ignore"})
  })

  it("serves same-origin non-navigation GETs cache-first and ignores other origins", () => {
    expect(swRoute(request("/assets/js/app.js", {mode: "no-cors"}), idle)).toEqual({kind: "cache-first"})
    expect(swRoute(request("/practice/week?date=2026-12-30", {mode: "cors"}), idle)).toEqual({kind: "cache-first"})
    expect(
      swRoute({method: "GET", mode: "no-cors", url: "https://www.youtube.com/iframe_api", origin}, idle),
    ).toEqual({kind: "ignore"})
  })

  it("signs out first when a sign-out is owed, for every navigation", () => {
    for (const path of ["/practice", "/plan", "/"]) {
      expect(swRoute(request(path), owed)).toEqual({kind: "sign-out-first", then: "network-or-shell"})
    }
  })

  it("does not let an owed sign-out touch non-navigation requests", () => {
    expect(swRoute(request("/assets/css/app.css", {mode: "no-cors"}), owed)).toEqual({kind: "cache-first"})
  })
})
