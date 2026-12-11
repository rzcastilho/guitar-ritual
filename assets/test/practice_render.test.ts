import {describe, expect, it} from "vitest"
import {fillZeroNotice, renderBlockItem, renderHeader, renderMetronomePanel, renderSummary, renderTempoLog, renderTimerCard, renderToolsColumn, type MetronomeViewState} from "../js/practice/render"
import {completeBlock, createSession, selectBlock, setRemaining, type PracticeBlock, type Session} from "../js/practice/session"

function block(id: string, position: number, extra: Partial<PracticeBlock> = {}): PracticeBlock {
  return {
    id,
    position,
    durationMinutes: 15,
    notes: null,
    tools: [],
    exerciseName: `Exercício ${id}`,
    category: "technique",
    instructions: null,
    clips: [],
    exerciseId: null,
    startBpm: null,
    targetBpm: null,
    ...extra,
  }
}

function session(blocks: PracticeBlock[]): Session {
  return createSession({date: "2026-12-08", weekday: 2, planId: "p", blocks})
}

const FULL = [block("b1", 0, {instructions: "Linha 1", notes: "Anotação"}), block("b2", 1), block("b3", 2)]
const idle = {running: false, zeroFilled: false}
const order = (root: HTMLElement) => Array.from(root.children).map(node => node.id || node.className)

describe("renderTimerCard", () => {
  it("orders overline, heading, instructions, notes well, timer, transport, zero notice, actions", () => {
    const root = renderTimerCard(setRemaining(session(FULL), "b1", 0), idle)
    expect(order(root)).toEqual([
      "practice-overline",
      "practice-focus-heading",
      "practice-instructions",
      "practice-notes-well well",
      "practice-timer",
      "practice-transport",
      "practice-zero",
      "practice-timer-actions",
    ].map(entry => (entry === "practice-notes-well well" ? "practice-notes-well" : entry)))
  })

  it("omits instructions, the notes well and the zero notice when not needed", () => {
    const root = renderTimerCard(selectBlock(session(FULL), "b2"), idle)
    expect(order(root)).toEqual(["practice-overline", "practice-focus-heading", "practice-timer", "practice-transport", "practice-timer-actions"])
  })

  it("writes the overline, an inert live timer and the transport labels", () => {
    const root = renderTimerCard(session(FULL), idle)
    expect(root.id).toBe("practice-focus")
    expect(root.querySelector("#practice-overline")!.textContent).toBe("Técnica · 15 min")
    expect(root.querySelector("#practice-timer")!.getAttribute("aria-live")).toBe("off")
    expect(root.querySelector("#practice-timer")!.textContent).toBe("15:00")
    expect(root.querySelector("#practice-prev")!.getAttribute("aria-label")).toBe("Bloco anterior")
    expect(root.querySelector("#practice-next")!.getAttribute("aria-label")).toBe("Próximo bloco")
    expect(root.querySelector("#practice-zero")).toBeNull()
  })

  it("marks prev aria-disabled on the first block and next on the last, never `disabled`", () => {
    const first = renderTimerCard(session(FULL), idle)
    expect(first.querySelector("#practice-prev")!.getAttribute("aria-disabled")).toBe("true")
    expect(first.querySelector("#practice-next")!.hasAttribute("aria-disabled")).toBe(false)

    const last = renderTimerCard(selectBlock(session(FULL), "b3"), idle)
    expect(last.querySelector("#practice-next")!.getAttribute("aria-disabled")).toBe("true")
    expect(last.querySelector("#practice-prev")!.hasAttribute("aria-disabled")).toBe(false)
    expect(last.querySelector("button[disabled]")).toBeNull()
  })

  it("draws the transport buttons with aria-hidden Heroicons and keeps their labels", () => {
    const idleCard = renderTimerCard(session(FULL), idle)
    const running = renderTimerCard(session(FULL), {running: true, zeroFilled: false})
    expect(idleCard.querySelector("#practice-prev .hero-backward[aria-hidden='true']")).not.toBeNull()
    expect(idleCard.querySelector("#practice-next .hero-forward[aria-hidden='true']")).not.toBeNull()
    expect(idleCard.querySelector("#practice-start .hero-play[aria-hidden='true']")).not.toBeNull()
    expect(running.querySelector("#practice-pause .hero-pause[aria-hidden='true']")).not.toBeNull()
    expect(idleCard.querySelector("#practice-start")!.textContent).toBe("Iniciar")
    expect(idleCard.querySelector("#practice-start")!.classList.contains("practice-primary-large")).toBe(true)
    expect(running.querySelector("#practice-pause")!.classList.contains("practice-primary-large")).toBe(true)
    expect(idleCard.querySelector(".practice-icon-play, .practice-icon-prev")).toBeNull()
  })

  it("shows pause while running and start otherwise", () => {
    expect(renderTimerCard(session(FULL), {running: true, zeroFilled: false}).querySelector("#practice-pause")).not.toBeNull()
    expect(renderTimerCard(session(FULL), idle).querySelector("#practice-start")).not.toBeNull()
  })

  it("shows .practice-completed instead of start/pause/complete for a completed block", () => {
    const s = selectBlock(completeBlock(session(FULL), "b1"), "b1")
    const root = renderTimerCard(s, idle)
    expect(root.querySelector(".practice-completed")).not.toBeNull()
    expect(root.querySelector("#practice-start, #practice-pause, #practice-complete")).toBeNull()
    expect(root.querySelector("#practice-restart")).not.toBeNull()
  })

  it("inserts the zero notice empty, or filled when already announced", () => {
    const zero = setRemaining(session(FULL), "b1", 0)
    const empty = renderTimerCard(zero, idle).querySelector<HTMLElement>("#practice-zero")!
    expect(empty.getAttribute("role")).toBe("status")
    expect(empty.childNodes.length).toBe(0)
    fillZeroNotice(empty)
    expect(empty.querySelector(".notice-title")!.textContent).toBe("Tempo esgotado.")
    expect(empty.querySelector("#practice-zero-complete")).not.toBeNull()
    expect(empty.querySelector("#practice-zero-restart")).not.toBeNull()

    const filled = renderTimerCard(zero, {running: false, zeroFilled: true}).querySelector("#practice-zero")!
    expect(filled.querySelector(".notice-title")).not.toBeNull()
  })
})

describe("renderBlockItem", () => {
  const state = {number: 2, focused: false, remaining: "", pending: false}

  it("renders a pending block as a button with number, name and meta", () => {
    const item = renderBlockItem(block("b2", 1), "pending", state)
    const button = item.querySelector<HTMLButtonElement>("button#practice-block-b2")!
    expect(button.getAttribute("aria-pressed")).toBe("false")
    expect(button.dataset.status).toBe("pending")
    expect(button.querySelector(".practice-block-number")!.textContent).toBe("2")
    expect(button.querySelector(".practice-block-meta")!.textContent).toBe("Técnica · 15 min · Pendente")
    expect(button.querySelector(".practice-swatch")).toBeNull()
  })

  it("marks the focused block in progress and pressed", () => {
    const button = renderBlockItem(block("b1", 0), "in_progress", {...state, focused: true}).querySelector("button")!
    expect(button.getAttribute("aria-pressed")).toBe("true")
    expect(button.querySelector(".practice-block-meta")!.textContent).toBe("Técnica · 15 min · Em andamento")
  })

  it("shows the display status in the meta while data-status keeps the fact", () => {
    const button = renderBlockItem(block("b1", 0), "in_progress", {...state, focused: true, display: "up_next"}).querySelector("button")!
    expect(button.dataset.status).toBe("in_progress")
    expect(button.querySelector(".practice-block-meta")!.textContent).toBe("Técnica · 15 min · Próximo")
  })

  it("shows a check instead of the number for a completed block", () => {
    const button = renderBlockItem(block("b1", 0), "completed", state).querySelector("button")!
    const number = button.querySelector(".practice-block-number")!
    expect(number.querySelector(".practice-icon-completed")).not.toBeNull()
    expect(number.textContent).toBe("")
    expect(button.querySelector(".practice-block-meta")!.textContent).toContain("Concluído")
  })

  it("shows the remaining time and the pending data flag", () => {
    const item = renderBlockItem(block("b3", 2), "pending", {...state, remaining: "10:00 restantes", pending: true})
    expect(item.querySelector(".practice-remaining")!.textContent).toBe("10:00 restantes")
    expect(item.dataset.pending).toBe("true")
  })
})

describe("renderHeader", () => {
  it("renders the progress bar with label, value, valuetext and text", () => {
    const done = completeBlock(session(FULL), "b1")
    const header = renderHeader(done)
    const progress = header.querySelector<HTMLProgressElement>("progress#practice-progress")!
    expect(progress.getAttribute("max")).toBe("45")
    expect(progress.getAttribute("value")).toBe("15")
    expect(progress.getAttribute("aria-valuetext")).toBe("15 de 45 min")
    expect(progress.getAttribute("aria-labelledby")).toBe("practice-progress-label")
    expect(header.querySelector("#practice-progress-text")!.textContent).toBe("15 de 45 min")
    expect(header.querySelector("#practice-progress-label")!.textContent).toBe("Progresso")
    expect(header.querySelector(".practice-progress > progress")).not.toBeNull()
  })

  it("renders one meta line: weekday, block count, total and the Editar plano link", () => {
    const header = renderHeader(session(FULL))
    const meta = header.querySelector("p#practice-meta")!
    expect(meta.querySelector("#practice-day")!.textContent).toBe("Terça-feira")
    expect(meta.querySelector("#practice-block-count")!.textContent).toBe("3 blocos")
    expect(meta.querySelector("#practice-total")!.textContent).toBe("45 min")
    const edit = meta.querySelector("a#practice-edit-plan")!
    expect(edit.getAttribute("href")).toBe("/plan")
    expect(edit.textContent).toBe("Editar plano")
    expect(header.querySelector(".practice-day")).toBeNull()
    expect(Array.from(header.children).map(node => node.id || node.className)).toEqual(["practice-meta", "practice-progress"])
  })
})

const METRO: MetronomeViewState = {bpm: 100, on: false, beats: 4, beat: null, signature: "4/4", muteVideo: false, soundBlocked: false}

describe("renderMetronomePanel", () => {
  it("draws one mark per beat of the signature", () => {
    expect(renderMetronomePanel(METRO).querySelectorAll(".metronome-mark")).toHaveLength(4)
    expect(renderMetronomePanel({...METRO, beats: 3, signature: "3/4"}).querySelectorAll(".metronome-mark")).toHaveLength(3)
  })

  it("marks the current beat and hides the indicator from assistive tech", () => {
    const panel = renderMetronomePanel({...METRO, beat: 1})
    const indicator = panel.querySelector("#metronome-indicator")!
    expect(indicator.getAttribute("aria-hidden")).toBe("true")
    expect(indicator.querySelectorAll("[data-current]")).toHaveLength(1)
    expect(indicator.children[1].hasAttribute("data-current")).toBe(true)
  })

  it("carries the state in the toggle text, with no aria-pressed and no state element", () => {
    const off = renderMetronomePanel(METRO)
    const toggle = off.querySelector("#metronome-toggle")!
    expect(toggle.textContent).toBe("Ligar metrônomo")
    expect(toggle.hasAttribute("aria-pressed")).toBe(false)
    expect(toggle.getAttribute("aria-describedby")).toBe("metronome-beat-text")
    expect(off.querySelector("#metronome-state")).toBeNull()
    expect(renderMetronomePanel({...METRO, on: true}).querySelector("#metronome-toggle")!.textContent).toBe("Parar metrônomo")
  })

  it("keeps tap, four steps, signature radios, mute switch, beat text and sound message in order", () => {
    const panel = renderMetronomePanel(METRO)
    expect(panel.querySelector("#metronome-tap")).not.toBeNull()
    expect(panel.querySelectorAll(".metronome-steps button")).toHaveLength(4)
    expect(panel.querySelectorAll("#metronome-signature input[type=radio]")).toHaveLength(4)
    expect(panel.querySelector("#metronome-origin")).toBeNull()
    expect(panel.querySelector("#metronome-mute-video")!.getAttribute("aria-checked")).toBe("false")
    expect(Array.from(panel.children).map(node => node.id || node.className)).toEqual([
      "metronome-heading",
      "metronome-indicator",
      "metronome-tempo",
      "metronome-steps",
      "metronome-actions",
      "metronome-signature",
      "metronome-mute-video",
      "metronome-beat-text",
      "metronome-sound-message",
    ])
  })

  it("disables a step at the tempo limit", () => {
    const panel = renderMetronomePanel({...METRO, bpm: 240})
    expect(panel.querySelector("#metronome-step-p5")!.getAttribute("aria-disabled")).toBe("true")
    expect(panel.querySelector("#metronome-step-m5")!.hasAttribute("aria-disabled")).toBe(false)
  })
})

describe("renderTempoLog", () => {
  const LOG = {bpm: 85, origin: "Andamento inicial", target: "Meta: 120 bpm", entries: []}

  it("holds origin and target in the hint and the add button with the tempo", () => {
    const log = renderTempoLog(LOG)
    const hint = log.querySelector("#tempo-log-hint")!
    expect(hint.querySelector("#metronome-origin")!.textContent).toBe("Andamento inicial")
    expect(hint.querySelector("#metronome-target")!.textContent).toBe("Meta: 120 bpm")
    expect(log.querySelector("#tempo-log-add")!.textContent).toBe("Registrar 85 bpm limpo")
    expect(log.querySelector("#tempo-log-empty")).not.toBeNull()
    expect(log.querySelector("#tempo-log-list")).toBeNull()
  })

  it("lists tokens oldest to newest with date, value, delete and pending state", () => {
    const log = renderTempoLog({
      ...LOG,
      entries: [
        {id: "e1", bpm: 80, date: "5 de dez. de 2026", pending: false},
        {id: "e2", bpm: 90, date: "8 de dez. de 2026", pending: true},
      ],
    })
    const tokens = log.querySelectorAll<HTMLElement>("li.tempo-token")
    expect(Array.from(tokens).map(token => token.id)).toEqual(["tempo-entry-e1", "tempo-entry-e2"])
    expect(tokens[0].querySelector(".tempo-token-date")!.textContent).toBe("5 de dez. de 2026")
    expect(tokens[0].querySelector(".tempo-token-value")!.textContent).toBe("80 bpm")
    expect(tokens[0].dataset.pending).toBeUndefined()
    expect(tokens[1].dataset.pending).toBe("true")
    expect(tokens[1].querySelector(".pending-meta")).not.toBeNull()
    expect(log.querySelector("#tempo-entry-delete-e2")!.getAttribute("aria-label")).toContain("90")
    expect(log.querySelector("#tempo-log-empty")).toBeNull()
  })
})

describe("renderToolsColumn", () => {
  it("renders one tab with roving tabindex and its panel", () => {
    const panel = document.createElement("section")
    const card = renderToolsColumn({tools: ["metronome"], selected: "metronome", panels: {metronome: panel}})
    document.body.replaceChildren(card)
    const tablist = card.querySelector("#practice-tool-tabs")!
    expect(tablist.getAttribute("role")).toBe("tablist")
    expect(tablist.querySelectorAll("[role=tab]")).toHaveLength(1)
    const tab = card.querySelector("#practice-tool-tab-metronome")!
    expect(tab.getAttribute("aria-selected")).toBe("true")
    expect(tab.classList.contains("practice-tool-tab")).toBe(true)
    expect(tab.getAttribute("aria-controls")).toBe("practice-tool-panel-metronome")
    expect(tab.getAttribute("tabindex")).toBe("0")
    const body = card.querySelector("#practice-tool-panel-metronome")!
    expect(body.getAttribute("role")).toBe("tabpanel")
    expect(body.getAttribute("aria-labelledby")).toBe("practice-tool-tab-metronome")
    expect(body.getAttribute("tabindex")).toBe("0")
    expect(body.contains(panel)).toBe(true)
  })

  it("renders the one-sentence no-tools state with an inline plan link", () => {
    const card = renderToolsColumn({tools: [], selected: "metronome", panels: {}})
    const none = card.querySelector("p#practice-tools-none")!
    expect(none.querySelector("a#practice-tools-plan-link")!.getAttribute("href")).toBe("/plan")
    expect(none.childNodes.length).toBeGreaterThan(1)
    expect(card.querySelector("[role=tablist]")).toBeNull()
    expect(card.querySelector("#practice-tools-list")).toBeNull()
    expect(card.textContent).not.toMatch(/em breve/i)
    expect(none.querySelector("a#practice-tools-plan-link")!.classList.contains("inline-link")).toBe(true)
  })

  it("says the videos come from the exercise when the block has clips and no tools", () => {
    const plain = renderToolsColumn({tools: [], selected: "metronome", panels: {}})
    const withVideo = renderToolsColumn({tools: [], selected: "metronome", panels: {}, hasClips: true})
    expect(withVideo.querySelector("#practice-tools-none")!.textContent).toContain("vídeos")
    expect(plain.querySelector("#practice-tools-none")!.textContent).not.toContain("vídeos")
    expect(withVideo.querySelector("a#practice-tools-plan-link")!.getAttribute("href")).toBe("/plan")
  })
})

describe("renderSummary", () => {
  it("is an emphasis card keeping the summary ids", () => {
    const s = completeBlock(completeBlock(session([block("a", 1), block("b", 2)]), "a"), "b")
    const tempos = document.createElement("div")
    tempos.id = "practice-summary-tempos"
    const card = renderSummary(s, tempos)
    expect(card.matches("section#practice-summary.card.card-emphasis")).toBe(true)
    for (const id of ["practice-summary-heading", "practice-summary-line", "practice-summary-tempos", "practice-summary-plan-link"]) {
      expect(card.querySelector(`#${id}`)).not.toBeNull()
    }
    expect(card.querySelector("#practice-summary-plan-link")!.getAttribute("href")).toBe("/plan")
    expect(card.querySelector("#practice-summary-progress-link")!.getAttribute("href")).toBe("/progress")
  })
})
