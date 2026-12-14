import {describe, expect, it} from "vitest"
import {fillZeroNotice, renderBlockItem, renderHeader, renderMetronomePanel, renderSummary, renderTempoLog, renderTimerCard, renderToolsColumn, renderTunerPanel, paintTunerReading, type MetronomeViewState} from "../js/practice/render"
import {completeBlock, createSession, selectBlock, setRemaining, type PracticeBlock, type Session} from "../js/practice/session"
import {readingFor} from "../js/practice/tuner_model"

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
    expect(panel.querySelector("#metronome-mute-video")!.getAttribute("aria-pressed")).toBe("false")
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
  it("renders each tool as a well with a heading over its panel, no tabs", () => {
    const panel = document.createElement("section")
    const card = renderToolsColumn({tools: ["metronome"], panels: {metronome: panel}})
    document.body.replaceChildren(card)
    expect(card.querySelector("#practice-tool-tabs")).toBeNull()
    expect(card.querySelector("[role=tab]")).toBeNull()
    expect(card.querySelector("[role=tablist]")).toBeNull()
    const well = card.querySelector("#practice-tool-wells > #practice-tool-metronome")!
    expect(well.getAttribute("data-tool")).toBe("metronome")
    const heading = well.querySelector("h3")!
    expect(heading.textContent).toContain("Metrônomo")
    expect(well.getAttribute("aria-labelledby")).toBe(heading.id)
    expect(well.contains(panel)).toBe(true)
    expect(card.querySelector("#practice-tools-none")).toBeNull()
  })

  it("puts the tuner well after the metronome and only when the tool is listed", () => {
    const both = renderToolsColumn({tools: ["metronome", "tuner"], panels: {}})
    const ids = Array.from(both.querySelectorAll("#practice-tool-wells > .practice-tool-well")).map(w => w.id)
    expect(ids).toEqual(["practice-tool-metronome", "practice-tool-tuner"])
    const only = renderToolsColumn({tools: ["metronome"], panels: {}})
    expect(only.querySelector("#practice-tool-tuner")).toBeNull()
  })

  it("renders the one-sentence no-tools state with an inline plan link", () => {
    const card = renderToolsColumn({tools: [], panels: {}})
    const none = card.querySelector("p#practice-tools-none")!
    expect(none.querySelector("a#practice-tools-plan-link")!.getAttribute("href")).toBe("/plan")
    expect(none.childNodes.length).toBeGreaterThan(1)
    expect(card.querySelector("[role=tablist]")).toBeNull()
    expect(card.querySelector("#practice-tools-list")).toBeNull()
    expect(card.textContent).not.toMatch(/em breve/i)
    expect(none.querySelector("a#practice-tools-plan-link")!.classList.contains("inline-link")).toBe(true)
  })

  it("says the videos come from the exercise when the block has clips and no tools", () => {
    const plain = renderToolsColumn({tools: [], panels: {}})
    const withVideo = renderToolsColumn({tools: [], panels: {}, hasClips: true})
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

describe("renderTunerPanel (US1)", () => {
  const base = {phase: "listening" as const, error: null, notice: null, string: null, tuning: "standard" as const, ambient: false, reading: null}
  const flat = readingFor(81.0, 0, "standard", null)
  const inTune = readingFor(82.4069, 0, "standard", null)

  it("renders the listening state with no reading", () => {
    const root = renderTunerPanel(base)
    expect(root.id).toBe("tuner")
    expect(root.dataset.phase).toBe("listening")
    expect(root.dataset.status).toBe("none")
    expect(root.querySelector("#tuner-dial")!.getAttribute("aria-hidden")).toBe("true")
    expect((root.querySelector("#tuner-needle") as HTMLElement).hidden).toBe(true)
    expect(root.querySelector("#tuner-note")!.textContent).toBe("—")
    expect(root.querySelector("#tuner-status")!.getAttribute("role")).toBe("status")
    expect(root.querySelector("#tuner-stop")).not.toBeNull()
    expect(root.querySelector("#tuner-start")).toBeNull()
  })

  it("renders a flat reading: needle left, note, frequency, status", () => {
    document.documentElement.lang = "en-US"
    const root = renderTunerPanel({...base, reading: flat})
    document.documentElement.lang = "pt-BR"
    expect(root.dataset.status).toBe("flat")
    const needle = root.querySelector<HTMLElement>("#tuner-needle")!
    expect(needle.hidden).toBe(false)
    expect(Number(needle.style.getPropertyValue("--tuner-needle"))).toBeLessThan(0)
    expect(root.querySelector("#tuner-note")!.textContent).toBe("E")
    expect(root.querySelector("#tuner-frequency")!.textContent).toContain("81")
    expect((root.querySelector("#tuner-status .tuner-status-icon") as HTMLElement).hidden).toBe(true)
  })

  it("shows the check icon when in tune", () => {
    const root = renderTunerPanel({...base, reading: inTune})
    expect(root.dataset.status).toBe("in_tune")
    expect((root.querySelector("#tuner-status .tuner-status-icon") as HTMLElement).hidden).toBe(false)
  })

  it("paints a changed reading in place without replacing the status node", () => {
    const root = renderTunerPanel(base)
    const status = root.querySelector("#tuner-status")
    paintTunerReading(root, {...base, reading: flat})
    expect(root.dataset.status).toBe("flat")
    expect(root.querySelector("#tuner-status")).toBe(status)
    paintTunerReading(root, base)
    expect(root.dataset.status).toBe("none")
    expect((root.querySelector("#tuner-needle") as HTMLElement).hidden).toBe(true)
  })

  it("start state offers Start tuner, not Stop", () => {
    const root = renderTunerPanel({...base, phase: "start"})
    expect(root.querySelector("#tuner-start")).not.toBeNull()
    expect(root.querySelector("#tuner-stop")).toBeNull()
    expect(root.querySelector("#tuner-status")).toBeNull()
  })
})

describe("renderTunerPanel (US2)", () => {
  const base = {phase: "explain" as const, error: null, notice: null, string: null, tuning: "standard" as const, ambient: false, reading: null}

  it("explain: icon, explanation and Allow; no dial, chips or other actions", () => {
    const root = renderTunerPanel(base)
    expect(root.dataset.phase).toBe("explain")
    expect(root.querySelector("#tuner-mic-icon")!.getAttribute("aria-hidden")).toBe("true")
    expect(root.querySelector("#tuner-explanation")!.textContent!.length).toBeGreaterThan(0)
    expect(root.querySelector("#tuner-allow")).not.toBeNull()
    for (const id of ["tuner-dial", "tuner-strings", "tuner-start", "tuner-stop", "tuner-retry", "tuner-status"]) {
      expect(root.querySelector(`#${id}`), id).toBeNull()
    }
  })

  it("start: Start tuner and the help naming the tuning, no explanation", () => {
    const root = renderTunerPanel({...base, phase: "start", tuning: "drop_d"})
    expect(root.querySelector("#tuner-start")).not.toBeNull()
    expect(root.querySelector("#tuner-allow")).toBeNull()
    expect(root.querySelector("#tuner-explanation")).toBeNull()
    expect(root.querySelector("#tuner-mic-icon")).toBeNull()
    expect(root.querySelector("#tuner-help")!.textContent).not.toBe(renderTunerPanel({...base, phase: "start"}).querySelector("#tuner-help")!.textContent)
  })
})

describe("renderTunerPanel strings (US3)", () => {
  const base = {phase: "start" as const, error: null, notice: null, string: null, tuning: "standard" as const, ambient: false, reading: null}
  const chips = (root: HTMLElement) => [...root.querySelectorAll<HTMLButtonElement>("#tuner-strings button")]

  it("shows six chips ordered 6 → 1 with labels and aria-pressed", () => {
    const root = renderTunerPanel({...base, string: 5})
    const group = root.querySelector("#tuner-strings")!
    expect(group.getAttribute("role")).toBe("group")
    expect(chips(root).map(c => c.id)).toEqual([6, 5, 4, 3, 2, 1].map(n => `tuner-string-${n}`))
    expect(chips(root).map(c => c.textContent)).toEqual(["E", "A", "D", "G", "B", "E"])
    expect(chips(root)[0].getAttribute("aria-label")).toBe("Corda 6, E")
    expect(chips(root).map(c => c.getAttribute("aria-pressed"))).toEqual(["false", "true", "false", "false", "false", "false"])
  })

  it("names the drop D low string D and half-step down with flats", () => {
    expect(chips(renderTunerPanel({...base, tuning: "drop_d"}))[0].textContent).toBe("D")
    expect(chips(renderTunerPanel({...base, tuning: "half_step_down"})).map(c => c.textContent)).toEqual(["E♭", "A♭", "D♭", "G♭", "B♭", "E♭"])
  })

  it("is shown while starting and listening, not in explain", () => {
    for (const phase of ["start", "starting", "listening"] as const) {
      expect(renderTunerPanel({...base, phase}).querySelector("#tuner-strings")).not.toBeNull()
    }
    expect(renderTunerPanel({...base, phase: "explain"}).querySelector("#tuner-strings")).toBeNull()
  })
})

describe("renderTunerPanel failures (US4)", () => {
  const base = {phase: "error" as const, error: "denied" as const, notice: null, string: null, tuning: "standard" as const, ambient: false, reading: null}

  it("shows an alert with a distinct text per cause, a retry button and no chips", () => {
    const titles = new Set<string>()
    for (const error of ["denied", "missing", "in_use", "unsupported"] as const) {
      const root = renderTunerPanel({...base, error})
      const alert = root.querySelector("#tuner-error")!
      expect(alert.getAttribute("role")).toBe("alert")
      expect(alert.textContent!.length).toBeGreaterThan(0)
      titles.add(alert.textContent!)
      expect(root.querySelector("#tuner-retry")).not.toBeNull()
      for (const id of ["tuner-strings", "tuner-start", "tuner-stop", "tuner-allow"]) expect(root.querySelector(`#${id}`)).toBeNull()
    }
    expect(titles.size).toBe(4)
  })

  it("shows the disconnection notice only in the start phase", () => {
    const start = renderTunerPanel({...base, phase: "start", error: null, notice: "disconnected"})
    expect(start.querySelector("#tuner-disconnected")!.getAttribute("role")).toBe("status")
    expect(start.querySelector("#tuner-start")).not.toBeNull()
    expect(renderTunerPanel({...base, phase: "start", error: null}).querySelector("#tuner-disconnected")).toBeNull()
  })

  it("shows the ambient notice only while listening", () => {
    const listening = {...base, phase: "listening" as const, error: null, ambient: true}
    expect(renderTunerPanel(listening).querySelector("#tuner-ambient")).not.toBeNull()
    expect(renderTunerPanel({...listening, ambient: false}).querySelector("#tuner-ambient")).toBeNull()
    expect(renderTunerPanel({...listening, phase: "start"}).querySelector("#tuner-ambient")).toBeNull()
  })
})
