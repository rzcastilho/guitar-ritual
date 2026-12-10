import {describe, expect, it} from "vitest"
import {TUNINGS, stringNames} from "../js/music/theory"

describe("stringNames", () => {
  it("lists the three tunings", () => {
    expect([...TUNINGS]).toEqual(["standard", "drop_d", "half_step_down"])
  })

  it("names the strings top to bottom for each tuning", () => {
    expect(stringNames("standard").join(" ")).toBe("e B G D A E")
    expect(stringNames("drop_d").join(" ")).toBe("e B G D A D")
    expect(stringNames("half_step_down").join(" ")).toBe("e♭ B♭ G♭ D♭ A♭ E♭")
  })

  it("always gives six strings", () => {
    for (const tuning of TUNINGS) expect(stringNames(tuning)).toHaveLength(6)
  })
})
