import {afterEach, beforeEach, describe, expect, it} from "vitest"
import {MaterialView, renderMaterial} from "../js/material_view"
import {defaultConfig} from "../js/fretboard/model"
import {readClip} from "../js/clip_preview"
import {readAudio} from "../js/audio_preview"

const tablature = {
  label: null,
  tempo_hint: null,
  signature: "4/4",
  measures: 1,
  notes: [
    [6, 1, 5, null],
    [5, 3, 7, "h"],
  ],
}

const fretboard = {...defaultConfig("scale"), tuning: "standard"}

function host(attr: "tablatures" | "fretboard", value: unknown): HTMLElement {
  document.body.innerHTML = `<div id="template-${attr === "tablatures" ? "tablature" : attr}"></div>`
  const el = document.getElementById(`template-${attr === "tablatures" ? "tablature" : attr}`) as HTMLElement
  el.dataset[attr] = typeof value === "string" ? value : JSON.stringify(value)
  if (attr === "tablatures") el.dataset.tuning = "standard"
  return el
}

beforeEach(() => {
  document.documentElement.lang = "en"
})
afterEach(() => {
  document.body.innerHTML = ""
})

describe("MaterialView", () => {
  it("renders the tablature as a read-only staff on mount", () => {
    const el = host("tablatures", [tablature])
    MaterialView.mounted.call({el})

    expect(el.querySelector("figure.tab--session")).not.toBeNull()
    expect(el.querySelector("[role=img]")).not.toBeNull()
    expect(el.querySelector("button")).toBeNull()
  })

  it("shows no switcher, label or live region for one tablature, even a labeled one", () => {
    const el = host("tablatures", [{...tablature, label: "Position 5"}])
    renderMaterial(el)

    expect(el.querySelector("figure.tab--session")).not.toBeNull()
    expect(el.querySelector("#template-tablature-switcher")).toBeNull()
    expect(el.querySelector("#template-tablature-announce")).toBeNull()
    expect(el.textContent).not.toContain("Position 5")
  })

  it("shows the switcher with two or more tablatures, opening on the first", () => {
    const el = host("tablatures", [
      {...tablature, label: "Position 5"},
      {...tablature, label: "Legato", notes: [[1, 1, 12, null]]},
    ])
    renderMaterial(el)

    const tabs = [...el.querySelectorAll<HTMLElement>("#template-tablature-switcher [role=tab]")]
    expect(tabs.map(tab => tab.textContent)).toEqual(["Position 5", "Legato"])
    expect(tabs.map(tab => tab.getAttribute("aria-selected"))).toEqual(["true", "false"])
    expect(el.querySelector("#template-tablature-announce")).not.toBeNull()
    const first = el.querySelector("figure")

    tabs[1]!.click()

    expect(tabs[1]!.getAttribute("aria-selected")).toBe("true")
    expect(el.querySelector("figure")).not.toBe(first)
    expect(el.querySelector("#template-tablature-announce")?.textContent).toBe("Legato, 2 of 2")
  })

  it("renders the diagram session view", () => {
    const el = host("fretboard", fretboard)
    renderMaterial(el)

    expect(el.querySelector(".fb-session")).not.toBeNull()
    expect(el.querySelector("[role=img]")).not.toBeNull()
  })

  it("shows the catalog line when the payload cannot be drawn", () => {
    const el = host("tablatures", "{not json")
    renderMaterial(el)

    expect(el.querySelector(".material-unavailable")?.textContent).toBe(
      "This material could not be shown.",
    )
    expect(el.querySelector("figure")).toBeNull()
  })

  it("shows the same line when the structure is wrong", () => {
    const el = host("fretboard", {tuning: "standard"})
    renderMaterial(el)

    expect(el.querySelector(".material-unavailable")).not.toBeNull()
  })
})

describe("read-only rows", () => {
  it("readClip falls back to the row's data attributes", () => {
    document.body.innerHTML = `
      <li id="clip-row-c1" data-video-id="dQw4w9WgXcQ" data-start-seconds="30"
          data-end-seconds="95" data-loop="true">
        <p class="clip-name">Shape E</p>
      </li>`
    const clip = readClip(document.getElementById("clip-row-c1") as HTMLElement)

    expect(clip).toMatchObject({videoId: "dQw4w9WgXcQ", start: 30, end: 95, name: "Shape E", loop: true})
  })

  it("readAudio falls back to the row's data attributes", () => {
    document.body.innerHTML = `
      <li id="audio-row-a1" data-url="https://example.com/a.mp3" data-kind="reference"
          data-start-seconds="0" data-loop="false">
        <p class="audio-name">Backing</p><span class="audio-source">example.com</span>
      </li>`
    const item = readAudio(document.getElementById("audio-row-a1") as HTMLElement)

    expect(item).toMatchObject({url: "https://example.com/a.mp3", kind: "reference", start: 0, end: null, loop: false})
  })
})

describe("MaterialView chords", () => {
  const am = {
    name: "Am",
    starting_fret: 1,
    strings: [
      {state: "muted"},
      {state: "open"},
      {state: "fretted", row: 2, finger: 2},
      {state: "fretted", row: 2, finger: 3},
      {state: "fretted", row: 1, finger: 1},
      {state: "open"},
    ],
    barre: null,
  }

  function chordHost(value: unknown): HTMLElement {
    document.body.innerHTML = `<div id="template-chords"></div>`
    const el = document.getElementById("template-chords") as HTMLElement
    el.dataset.chords = JSON.stringify(value)
    return el
  }

  it("draws one read-only box per chord, in order", () => {
    const el = chordHost([am, {...am, name: "C"}])
    renderMaterial(el)

    expect(el.querySelectorAll("figure.chord-box")).toHaveLength(2)
    expect([...el.querySelectorAll(".chord-box__name")].map((n) => n.textContent)).toEqual(["Am", "C"])
    expect(el.querySelector("button")).toBeNull()
  })

  it("labels the circles in the stored mode (042)", () => {
    const chord = {...am, root: "A", variation: "m"}
    const notes = chordHost([chord])
    renderMaterial(notes)
    const texts = (el: HTMLElement) => [...el.querySelectorAll("svg text")].map((n) => n.textContent)
    expect(texts(notes)).not.toContain("♭3")

    const intervals = chordHost([chord])
    intervals.dataset.chordLabelMode = "intervals"
    renderMaterial(intervals)
    expect(texts(intervals)).toContain("♭3")

    const unknown = chordHost([chord])
    unknown.dataset.chordLabelMode = "fingers"
    renderMaterial(unknown)
    expect(texts(unknown)).not.toContain("♭3")
  })

  it("falls back to the unavailable line when the payload is not a list", () => {
    const el = chordHost({})
    renderMaterial(el)

    expect(el.querySelector(".material-unavailable")).not.toBeNull()
  })
})
