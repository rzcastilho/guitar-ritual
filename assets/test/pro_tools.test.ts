import {readFileSync} from "node:fs"
import {join} from "node:path"
import {afterEach, beforeEach, describe, expect, it, vi} from "vitest"
import {
  closeExplanation,
  isLocked,
  openExplanation,
  parseLockedTools,
  proTag,
} from "../js/pro_tools"
import * as featureUse from "../js/feature_use"

const LOCALES_DIR = join(__dirname, "../js/i18n/locales")
const CAPABILITIES = [
  "add_backing_audio", "audio_speed", "clip_speed", "edit_caged",
  "edit_drawings", "edit_fretboard_regions", "note_reader", "speed_trainer",
]

function mount() {
  document.body.innerHTML = `
    <section id="well">
      <div id="row-a" data-pro-row><button id="anchor-a" type="button">Speed trainer</button></div>
      <div id="row-b"><button id="anchor-b" type="button">Other</button></div>
      <button id="plain" type="button">Plain control</button>
    </section>`
  return {
    anchorA: document.getElementById("anchor-a")!,
    anchorB: document.getElementById("anchor-b")!,
    plain: document.getElementById("plain")!,
  }
}

beforeEach(() => {
  document.documentElement.lang = "en-US"
})

afterEach(() => {
  closeExplanation()
  document.body.innerHTML = ""
  vi.restoreAllMocks()
})

describe("parseLockedTools", () => {
  it("reads a JSON array of capability names", () => {
    const locked = parseLockedTools('["speed_trainer","note_reader"]')
    expect([...locked].sort()).toEqual(["note_reader", "speed_trainer"])
    expect(parseLockedTools(["clip_speed"])).toEqual(new Set(["clip_speed"]))
  })

  it("takes invalid or missing input as nothing locked", () => {
    for (const raw of [undefined, null, "", "not json", "{}", '"speed_trainer"', 7, {a: 1}]) {
      expect(parseLockedTools(raw).size, String(raw)).toBe(0)
    }
  })

  it("keeps strings only", () => {
    expect([...parseLockedTools('["clip_speed", 3, null, "", "note_reader"]')].sort()).toEqual([
      "clip_speed",
      "note_reader",
    ])
  })

  it("isLocked asks the set", () => {
    const locked = parseLockedTools('["speed_trainer"]')
    expect(isLocked(locked, "speed_trainer")).toBe(true)
    expect(isLocked(locked, "clip_speed")).toBe(false)
    expect(isLocked(parseLockedTools(undefined), "speed_trainer")).toBe(false)
  })
})

describe("proTag", () => {
  it("is a Tag with the id and the text of the active language", () => {
    const tag = proTag("pro-tag-speed_trainer")
    expect(tag.id).toBe("pro-tag-speed_trainer")
    expect(tag.classList.contains("tag")).toBe(true)
    expect(tag.textContent).toBe("Pro")

    document.documentElement.lang = "pt-BR"
    expect(proTag("x").textContent).toBe("Pro")
  })
})

describe("openExplanation", () => {
  it("opens inline right after the anchor's row, as a status notice", () => {
    const {anchorA} = mount()
    openExplanation(anchorA, "speed_trainer")

    const well = document.getElementById("pro-explanation")!
    expect(well).not.toBeNull()
    expect(well.getAttribute("role")).toBe("status")
    expect(well.dataset.capability).toBe("speed_trainer")
    expect(document.getElementById("row-a")!.nextElementSibling).toBe(well)
    expect(well.textContent).toContain("Part of Pro.")
    expect(well.textContent).toContain("tempo")
  })

  it("follows the anchor itself when it has no marked row", () => {
    const {anchorB} = mount()
    openExplanation(anchorB, "note_reader")
    expect(anchorB.nextElementSibling?.id).toBe("pro-explanation")
  })

  it("reads in the active language", () => {
    const {anchorA} = mount()
    document.documentElement.lang = "pt-BR"
    openExplanation(anchorA, "clip_speed")
    const well = document.getElementById("pro-explanation")!
    expect(well.textContent).toContain("Parte do Pro.")
    expect(document.getElementById("pro-explanation-close")!.getAttribute("aria-label")).toBe("Fechar")
  })

  it("keeps at most one open", () => {
    const {anchorA, anchorB} = mount()
    openExplanation(anchorA, "speed_trainer")
    openExplanation(anchorB, "clip_speed")

    const wells = document.querySelectorAll("#pro-explanation")
    expect(wells).toHaveLength(1)
    expect((wells[0] as HTMLElement).dataset.capability).toBe("clip_speed")
  })

  it("closes with the close button", () => {
    const {anchorA} = mount()
    openExplanation(anchorA, "speed_trainer")
    document.getElementById("pro-explanation-close")!.click()
    expect(document.getElementById("pro-explanation")).toBeNull()
  })

  it("closes on Escape", () => {
    const {anchorA} = mount()
    openExplanation(anchorA, "speed_trainer")
    document.dispatchEvent(new KeyboardEvent("keydown", {key: "Escape", bubbles: true}))
    expect(document.getElementById("pro-explanation")).toBeNull()
  })

  it("keeps Escape from reaching window-level handlers while it is open", () => {
    const {anchorA} = mount()
    openExplanation(anchorA, "speed_trainer")
    const reached = vi.fn()
    window.addEventListener("keydown", reached)
    document.dispatchEvent(new KeyboardEvent("keydown", {key: "Escape", bubbles: true}))
    window.removeEventListener("keydown", reached)
    expect(reached).not.toHaveBeenCalled()
  })

  it("ignores other keys", () => {
    const {anchorA} = mount()
    openExplanation(anchorA, "speed_trainer")
    document.dispatchEvent(new KeyboardEvent("keydown", {key: "a", bubbles: true}))
    expect(document.getElementById("pro-explanation")).not.toBeNull()
  })

  it("closes when any other control is activated, but not on a click inside it", () => {
    const {anchorA, plain} = mount()
    openExplanation(anchorA, "speed_trainer")
    document.querySelector<HTMLElement>("#pro-explanation p")!.click()
    expect(document.getElementById("pro-explanation")).not.toBeNull()

    plain.click()
    expect(document.getElementById("pro-explanation")).toBeNull()
  })

  it("is not closed by the click that opened it", () => {
    const {anchorA} = mount()
    anchorA.addEventListener("click", () => openExplanation(anchorA, "speed_trainer"))
    anchorA.click()
    expect(document.getElementById("pro-explanation")).not.toBeNull()
  })

  it("activating the same anchor again leaves one explanation open", () => {
    const {anchorA} = mount()
    anchorA.addEventListener("click", () => openExplanation(anchorA, "speed_trainer"))
    anchorA.click()
    anchorA.click()
    expect(document.querySelectorAll("#pro-explanation")).toHaveLength(1)
  })

  it("never moves focus off the anchor", () => {
    const {anchorA} = mount()
    anchorA.focus()
    const focusCalls = vi.spyOn(HTMLElement.prototype, "focus")
    openExplanation(anchorA, "speed_trainer")
    expect(focusCalls).not.toHaveBeenCalled()
    expect(document.activeElement).toBe(anchorA)
  })

  it("does not record any feature use", () => {
    const spies = Object.entries(featureUse)
      .filter(([, value]) => typeof value === "function")
      .map(([name]) => vi.spyOn(featureUse as Record<string, never>, name as never))
    const {anchorA} = mount()
    openExplanation(anchorA, "speed_trainer")
    closeExplanation()
    for (const spy of spies) expect(spy).not.toHaveBeenCalled()
  })
})

describe("closeExplanation", () => {
  it("is safe with nothing open and stops listening afterwards", () => {
    expect(() => closeExplanation()).not.toThrow()
    const {anchorA} = mount()
    openExplanation(anchorA, "speed_trainer")
    closeExplanation()
    const remove = vi.spyOn(document, "removeEventListener")
    closeExplanation()
    expect(remove).not.toHaveBeenCalled()
  })
})

describe("the explanation texts", () => {
  for (const file of ["en-US.json", "pt-BR.json"]) {
    it(`${file}: one sentence per capability, no price, purchase or trial`, () => {
      const catalog: Record<string, string> = JSON.parse(readFileSync(join(LOCALES_DIR, file), "utf8"))
      for (const cap of CAPABILITIES) {
        const text = catalog[`pro.explain.${cap}`]
        expect(text, `${file}: ${cap}`).toBeTruthy()
        expect(text, `${file}: ${cap}`).not.toMatch(/[$€]|price|pric|preço|buy|purchase|upgrade|trial|compr|assin|teste|grátis|free/i)
      }
    })
  }
})
