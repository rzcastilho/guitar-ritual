import {afterEach, beforeEach, describe, expect, it} from "vitest"
import {fillZeroNotice, renderBlockItem, renderHeader, renderRecorderPanel, renderMetronomePanel, trainerFraction, renderSummary, renderTempoLog, renderTimerCard, renderToolsColumn, renderTunerPanel, paintTunerReading, renderNoteReaderPanel, paintNoteReaderReading, paintNoteReaderTrail, type MetronomeViewState} from "../js/practice/render"
import {completeBlock, createSession, selectBlock, setRemaining, type PracticeBlock, type Session} from "../js/practice/session"
import type {RecorderViewState} from "../js/practice/recorder"
import {t} from "../js/i18n/catalog"
import {prefillTrainer, type TrainerDraft} from "../js/practice/speed_trainer"
import {readingFor} from "../js/practice/tuner_model"
import {noteReadingFor} from "../js/practice/note_reader_model"
import type {NoteReaderViewState} from "../js/practice/note_reader"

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
    expect(idleCard.querySelector("#practice-start .hero-play-solid[aria-hidden='true']")).not.toBeNull()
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
      "metronome-indicator",
      "metronome-tempo",
      "metronome-slider",
      "metronome-steps",
      "metronome-actions",
      "metronome-signature",
      "metronome-mode",
      "metronome-trainer",
      "metronome-switches",
      "metronome-shortcuts",
      "metronome-beat-text",
      "metronome-sound-message",
      "metronome-mini",
    ])
    // The well's heading names the metronome: the section has no second heading (#122).
    expect(panel.querySelector("h3")).toBeNull()
    expect(panel.hasAttribute("aria-labelledby")).toBe(false)
  })

  it("disables a step at the tempo limit", () => {
    const panel = renderMetronomePanel({...METRO, bpm: 240})
    expect(panel.querySelector("#metronome-step-p5")!.getAttribute("aria-disabled")).toBe("true")
    expect(panel.querySelector("#metronome-step-m5")!.hasAttribute("aria-disabled")).toBe(false)
  })
})

describe("renderMetronomePanel speed trainer (052)", () => {
  const trainerView = (mode: "fixed" | "trainer") => ({mode, draft: prefillTrainer(80, 120)})

  it("draws the mode control with Fixed checked by default and the form hidden", () => {
    const panel = renderMetronomePanel(METRO)
    const mode = panel.querySelector("fieldset#metronome-mode")!
    expect(mode.querySelector("legend")!.textContent).toBe("Modo")
    const radios = mode.querySelectorAll<HTMLInputElement>("input[type=radio][name=metronome-mode]")
    expect(Array.from(radios).map(radio => radio.value)).toEqual(["fixed", "trainer"])
    expect((panel.querySelector("#metronome-mode-fixed") as HTMLInputElement).checked).toBe(true)
    expect((panel.querySelector("#metronome-mode-trainer") as HTMLInputElement).checked).toBe(false)
    expect(panel.querySelector("#metronome-trainer")!.hasAttribute("hidden")).toBe(true)
  })

  it("shows the form with four labelled numeric text fields in trainer mode, filled from the draft", () => {
    const panel = renderMetronomePanel({...METRO, trainer: trainerView("trainer")})
    expect((panel.querySelector("#metronome-mode-trainer") as HTMLInputElement).checked).toBe(true)
    const form = panel.querySelector("#metronome-trainer")!
    expect(form.hasAttribute("hidden")).toBe(false)
    const expected = {start: "80", target: "120", increment: "5", bars: "4"}
    for (const [field, value] of Object.entries(expected)) {
      const input = form.querySelector<HTMLInputElement>(`input#metronome-trainer-${field}`)!
      expect(input.type).toBe("text")
      expect(input.getAttribute("inputmode")).toBe("numeric")
      expect(input.getAttribute("autocomplete")).toBe("off")
      expect(input.value).toBe(value)
      const label = form.querySelector(`label[for="metronome-trainer-${field}"]`)!
      expect(label.textContent).not.toBe("")
    }
  })

  it("keeps the mode control between the signature and the mute chip", () => {
    const panel = renderMetronomePanel(METRO)
    const ids = Array.from(panel.children).map(node => node.id)
    expect(ids.indexOf("metronome-mode")).toBe(ids.indexOf("metronome-signature") + 1)
    expect(ids.indexOf("metronome-trainer")).toBe(ids.indexOf("metronome-mode") + 1)
  })
})

describe("renderMetronomePanel speed trainer end of run (052 US3)", () => {
  const view = (atTarget: "hold" | "stop") => ({mode: "trainer" as const, draft: {...prefillTrainer(80, 120), atTarget}})

  it("draws the end-of-run radio group inside the form with Hold checked by default", () => {
    const panel = renderMetronomePanel({...METRO, trainer: {mode: "trainer", draft: prefillTrainer(80, 120)}})
    const group = panel.querySelector("#metronome-trainer fieldset#metronome-trainer-at-target")!
    expect(group.querySelector("legend")!.textContent).toBe("No alvo")
    const radios = group.querySelectorAll<HTMLInputElement>("input[type=radio][name=metronome-trainer-at-target]")
    expect(Array.from(radios).map(radio => radio.id)).toEqual(["metronome-trainer-hold", "metronome-trainer-stop"])
    expect(Array.from(radios).map(radio => radio.value)).toEqual(["hold", "stop"])
    expect((panel.querySelector("#metronome-trainer-hold") as HTMLInputElement).checked).toBe(true)
    expect((panel.querySelector("#metronome-trainer-stop") as HTMLInputElement).checked).toBe(false)
    expect(group.querySelector('label[for="metronome-trainer-stop"]')!.textContent).toBe("Parar")
  })

  it("checks Stop when the draft says so", () => {
    const panel = renderMetronomePanel({...METRO, trainer: view("stop")})
    expect((panel.querySelector("#metronome-trainer-stop") as HTMLInputElement).checked).toBe(true)
    expect((panel.querySelector("#metronome-trainer-hold") as HTMLInputElement).checked).toBe(false)
  })
})

describe("renderMetronomePanel speed trainer errors (052 US4)", () => {
  const view = (errors: TrainerDraft["errors"]) => ({mode: "trainer" as const, draft: {...prefillTrainer(80, 120), errors}})

  it("draws no error paragraph content and no aria-invalid when the draft is valid", () => {
    const panel = renderMetronomePanel({...METRO, trainer: view({})})
    for (const field of ["start", "target", "increment", "bars"]) {
      const input = panel.querySelector(`#metronome-trainer-${field}`)!
      expect(input.hasAttribute("aria-invalid")).toBe(false)
      expect(input.hasAttribute("aria-describedby")).toBe(false)
      expect(panel.querySelector(`#metronome-trainer-${field}-error`)).toBeNull()
    }
  })

  it("marks each invalid field and points it at its own error with an icon and text", () => {
    const panel = renderMetronomePanel({...METRO, trainer: view({target: "target_above_start", bars: "bars_range"})})
    const target = panel.querySelector("#metronome-trainer-target")!
    const error = panel.querySelector("p#metronome-trainer-target-error")!
    expect(target.getAttribute("aria-invalid")).toBe("true")
    expect(target.getAttribute("aria-describedby")).toBe("metronome-trainer-target-error")
    expect(error.textContent).toBe(t("practice.metronome.trainer.error.target_above_start"))
    expect(error.querySelector("[aria-hidden=true]")).not.toBeNull()
    expect(panel.querySelector("#metronome-trainer-bars")!.getAttribute("aria-describedby")).toBe("metronome-trainer-bars-error")
    expect(panel.querySelector("#metronome-trainer-bars-error")!.textContent).toBe(t("practice.metronome.trainer.error.bars_range"))
    for (const field of ["start", "increment"]) {
      expect(panel.querySelector(`#metronome-trainer-${field}`)!.hasAttribute("aria-invalid")).toBe(false)
      expect(panel.querySelector(`#metronome-trainer-${field}-error`)).toBeNull()
    }
  })

  it("keeps the typed text in an invalid field", () => {
    const draft = {...prefillTrainer(80, 120), start: "abc", errors: {start: "whole" as const}}
    const panel = renderMetronomePanel({...METRO, trainer: {mode: "trainer", draft}})
    expect((panel.querySelector("#metronome-trainer-start") as HTMLInputElement).value).toBe("abc")
    expect(panel.querySelector("#metronome-trainer-start-error")!.textContent).toBe(t("practice.metronome.trainer.error.whole"))
  })
})

describe("renderMetronomePanel speed trainer progress (052 US2)", () => {
  const view = (progress?: string | null) => ({mode: "trainer" as const, draft: prefillTrainer(80, 120), progress})

  it("draws a hidden progress paragraph that is not a live region when there is no run", () => {
    const panel = renderMetronomePanel({...METRO, trainer: view()})
    const progress = panel.querySelector("p#metronome-trainer-progress")!
    expect(progress.hasAttribute("hidden")).toBe(true)
    expect(progress.getAttribute("aria-live")).toBeNull()
    expect(progress.getAttribute("role")).toBeNull()
    expect(progress.textContent).toBe("")
    expect(panel.querySelector("#metronome-trainer")!.contains(progress)).toBe(true)
  })

  it("shows the tempo range and the step during a run", () => {
    const panel = renderMetronomePanel({...METRO, trainer: view("70→80 bpm · Etapa 3 de 5")})
    const progress = panel.querySelector("#metronome-trainer-progress")!
    expect(progress.hasAttribute("hidden")).toBe(false)
    expect(progress.textContent).toBe("70→80 bpm · Etapa 3 de 5")
  })

  it("summarises the draft with the singular form for one bar and the plural otherwise", () => {
    const one = renderMetronomePanel({...METRO, trainer: {...view(), draft: {...prefillTrainer(80, 120), bars: "1"}}})
    expect(one.querySelector("#metronome-trainer-summary")!.textContent).toBe("+5 bpm a cada compasso")
    const many = renderMetronomePanel({...METRO, trainer: view()})
    expect(many.querySelector("#metronome-trainer-summary")!.textContent).toBe("+5 bpm a cada 4 compassos")
  })

  it("leaves the summary empty while the increment or the length is not a whole number", () => {
    const draft = {...prefillTrainer(80, 120), increment: "abc"}
    const panel = renderMetronomePanel({...METRO, trainer: {...view(), draft}})
    expect(panel.querySelector("#metronome-trainer-summary")!.textContent).toBe("")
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
    const head = log.querySelector(".tempo-log-head")!
    expect(head.querySelector("#tempo-log-heading")!.textContent).toMatch(/^Registro de andamento/)
    expect(head.contains(log.querySelector("#tempo-log-add"))).toBe(true)
    expect(head.nextElementSibling).toBe(hint)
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

  it("puts the title and the note in one head row", () => {
    const card = renderToolsColumn({tools: ["metronome"], panels: {}})
    const head = card.querySelector(".practice-tools-head")!
    expect(head.querySelector("#practice-tools-heading")).not.toBeNull()
    expect(head.querySelector(".practice-tools-note")).not.toBeNull()
  })

  it("puts the tuner well after the metronome and only when the tool is listed", () => {
    const both = renderToolsColumn({tools: ["metronome", "tuner"], panels: {}})
    const ids = Array.from(both.querySelectorAll("#practice-tool-wells > .practice-tool-well")).map(w => w.id)
    expect(ids).toEqual(["practice-tool-metronome", "practice-tool-tuner"])
    const only = renderToolsColumn({tools: ["metronome"], panels: {}})
    expect(only.querySelector("#practice-tool-tuner")).toBeNull()
  })

  it("puts the recorder well after the tuner and omits it without the tool", () => {
    const all = renderToolsColumn({tools: ["metronome", "tuner", "recorder"], panels: {}})
    const ids = Array.from(all.querySelectorAll("#practice-tool-wells > .practice-tool-well")).map(w => w.id)
    expect(ids).toEqual(["practice-tool-metronome", "practice-tool-tuner", "practice-tool-recorder"])
    const without = renderToolsColumn({tools: ["metronome", "tuner"], panels: {}})
    expect(without.querySelector("#practice-tool-recorder")).toBeNull()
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
    const progress = card.querySelector("#practice-summary-progress-link")!
    expect(progress.getAttribute("href")).toBe("/progress")
    expect(progress.classList.contains("secondary-button")).toBe(true)
    expect(progress.textContent).toBe("Ver progresso")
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
    expect(root.querySelector("#tuner-allow")!.classList.contains("secondary-button")).toBe(true)
    expect(root.querySelector("#tuner-allow")!.classList.contains("primary-button")).toBe(false)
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
      expect(alert.querySelector(".notice-icon")!.getAttribute("aria-hidden")).toBe("true")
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

describe("renderRecorderPanel (US1)", () => {
  const base: RecorderViewState = {
    phase: "ready",
    error: null,
    notice: null,
    storageError: null,
    metronome: false,
    elapsedMs: 0,
    limitMs: 120_000,
    take: null,
    recordings: [],
    armedId: null,
    keeping: false,
  }

  it("ready: a start button that is not pressed, and the device notice", () => {
    const root = renderRecorderPanel(base)
    expect(root.id).toBe("recorder")
    expect(root.dataset.phase).toBe("ready")
    const start = root.querySelector("#recorder-start")!
    expect(start.getAttribute("aria-pressed")).toBe("false")
    expect(start.classList.contains("record-button")).toBe(true)
    expect(root.querySelector("#recorder-indicator")!.getAttribute("aria-hidden")).toBe("true")
    expect(root.querySelector("#recorder-stop")).toBeNull()
    expect(root.querySelector("#recorder-status")!.getAttribute("role")).toBe("status")
    expect(root.querySelector("#recorder-device-notice")).not.toBeNull()
  })

  it("recording: a pressed stop button with the elapsed time, the limit and the bar", () => {
    const root = renderRecorderPanel({...base, phase: "recording", elapsedMs: 42_000})
    expect(root.dataset.phase).toBe("recording")
    const stop = root.querySelector("#recorder-stop")!
    expect(stop.getAttribute("aria-pressed")).toBe("true")
    expect(root.querySelector("#recorder-start")).toBeNull()
    expect(root.querySelector("#recorder-elapsed")!.textContent).toBe("0:42")
    expect(root.querySelector("#recorder-limit")!.textContent).toContain("2:00")
    const bar = root.querySelector<HTMLElement>("#recorder-limit-bar")!
    expect(bar.getAttribute("role")).toBe("presentation")
    expect(Number(bar.style.getPropertyValue("--recorder-fill"))).toBeCloseTo(0.35)
  })

  it("starting: the button is disabled", () => {
    const root = renderRecorderPanel({...base, phase: "starting"})
    expect(root.querySelector<HTMLButtonElement>("#recorder-start")!.disabled).toBe(true)
  })

  it("review: play, position, keep and discard", () => {
    const take = {durationMs: 12_000, positionMs: 5000, playing: false}
    const root = renderRecorderPanel({...base, phase: "review", take})
    expect(root.dataset.phase).toBe("review")
    expect(root.querySelector("#recorder-review")).not.toBeNull()
    expect(root.querySelector("#recorder-review-play")).not.toBeNull()
    expect(root.querySelector("#recorder-review-time")!.textContent).toContain("0:05")
    expect(root.querySelector("#recorder-review-time")!.textContent).toContain("0:12")
    expect(root.querySelector("#recorder-keep")).not.toBeNull()
    expect(root.querySelector("#recorder-discard")).not.toBeNull()
    expect(root.querySelector("#recorder-start")).toBeNull()
  })

  it("review: the play button switches to pause while playing", () => {
    const idle = renderRecorderPanel({...base, phase: "review", take: {durationMs: 3000, positionMs: 0, playing: false}})
    const playing = renderRecorderPanel({...base, phase: "review", take: {durationMs: 3000, positionMs: 0, playing: true}})
    expect(idle.querySelector("#recorder-review-play .hero-play-solid")).not.toBeNull()
    expect(playing.querySelector("#recorder-review-play .hero-pause")).not.toBeNull()
    expect(idle.querySelector("#recorder-review-play")!.getAttribute("aria-label")).not.toBe(
      playing.querySelector("#recorder-review-play")!.getAttribute("aria-label"),
    )
  })

  it("keep and discard are disabled while keeping", () => {
    const root = renderRecorderPanel({...base, phase: "review", keeping: true, take: {durationMs: 3000, positionMs: 0, playing: false}})
    expect(root.querySelector<HTMLButtonElement>("#recorder-keep")!.disabled).toBe(true)
    expect(root.querySelector<HTMLButtonElement>("#recorder-discard")!.disabled).toBe(true)
  })

  it("limit notice shows in review and is a status", () => {
    const take = {durationMs: 120_000, positionMs: 0, playing: false}
    const root = renderRecorderPanel({...base, phase: "review", notice: "limit", take})
    const notice = root.querySelector("#recorder-limit-notice")!
    expect(notice.getAttribute("role")).toBe("status")
    expect(notice.textContent).toContain("2:00")
    expect(renderRecorderPanel({...base, phase: "review", take}).querySelector("#recorder-limit-notice")).toBeNull()
  })

  it("storage errors are alerts with their cause; no_space disables Start", () => {
    const take = {durationMs: 3000, positionMs: 0, playing: false}
    const full = renderRecorderPanel({...base, phase: "review", storageError: "no_space", take})
    const alert = full.querySelector("#recorder-storage-error")!
    expect(alert.getAttribute("role")).toBe("alert")
    expect(alert.getAttribute("data-cause")).toBe("no_space")
    expect(full.querySelector<HTMLButtonElement>("#recorder-start")!.disabled).toBe(true)
    expect(full.querySelector("#recorder-keep")).not.toBeNull()
    const failed = renderRecorderPanel({...base, phase: "review", storageError: "save_failed", take})
    expect(failed.querySelector("#recorder-storage-error")!.getAttribute("data-cause")).toBe("save_failed")
    expect(failed.querySelector("#recorder-start")).toBeNull()
  })

})

describe("renderRecorderPanel explain phase (US2)", () => {
  const explain: RecorderViewState = {
    phase: "explain",
    error: null,
    notice: null,
    storageError: null,
    metronome: false,
    elapsedMs: 0,
    limitMs: 120_000,
    take: null,
    recordings: [],
    armedId: null,
    keeping: false,
  }

  it("shows the icon, the explanation and Allow, and no record button", () => {
    const root = renderRecorderPanel(explain)
    expect(root.dataset.phase).toBe("explain")
    expect(root.querySelector("#recorder-mic-icon")!.getAttribute("aria-hidden")).toBe("true")
    expect(root.querySelector("#recorder-explain")).not.toBeNull()
    expect(root.querySelector("#recorder-allow")!.classList.contains("secondary-button")).toBe(true)
    expect(root.querySelector("#recorder-allow")!.classList.contains("primary-button")).toBe(false)
    expect(root.querySelector("#recorder-start")).toBeNull()
  })
})

describe("renderRecorderPanel recordings (US3)", () => {
  const base: RecorderViewState = {
    phase: "ready",
    error: null,
    notice: null,
    storageError: null,
    metronome: false,
    elapsedMs: 0,
    limitMs: 120_000,
    take: null,
    recordings: [],
    armedId: null,
    keeping: false,
  }
  const rows = [
    {id: "r2", label: "Dec 14, 2026 · 7:42 PM", duration: "0:12", playing: false, unplayable: false},
    {id: "r1", label: "Dec 13, 2026 · 6:00 PM", duration: "0:05", playing: true, unplayable: true},
  ]

  it("shows the empty state and no list without recordings", () => {
    const root = renderRecorderPanel(base)
    expect(root.querySelector("#recorder-empty")).not.toBeNull()
    expect(root.querySelector("#recorder-recordings")).toBeNull()
  })

  it("lists one row per recording in the given order with play and delete buttons", () => {
    const root = renderRecorderPanel({...base, recordings: rows})
    expect(root.querySelector("#recorder-empty")).toBeNull()
    const items = [...root.querySelectorAll("#recorder-recordings > li")].map(item => item.id)
    expect(items).toEqual(["recording-r2", "recording-r1"])
    expect(root.querySelector("li#recording-r2 [data-recording-play='r2']")).not.toBeNull()
    expect(root.querySelector("li#recording-r2 [data-recording-delete='r2']")).not.toBeNull()
    expect(root.querySelector("li#recording-r2")!.textContent).toContain("0:12")
  })

  it("marks the delete button armed only for the armed row", () => {
    const root = renderRecorderPanel({...base, recordings: rows, armedId: "r1"})
    expect(root.querySelector("[data-recording-delete='r1']")!.getAttribute("data-state")).toBe("armed")
    expect(root.querySelector("[data-recording-delete='r2']")!.getAttribute("data-state")).toBe("idle")
  })

  it("keeps an unplayable row deletable with its play button disabled", () => {
    const root = renderRecorderPanel({...base, recordings: rows})
    expect(root.querySelector("li#recording-r1 .recording-unplayable")).not.toBeNull()
    expect(root.querySelector<HTMLButtonElement>("[data-recording-play='r1']")!.disabled).toBe(true)
    expect(root.querySelector<HTMLButtonElement>("[data-recording-delete='r1']")!.disabled).toBe(false)
  })

  it("lists recordings in the review phase too", () => {
    const root = renderRecorderPanel({...base, phase: "review", take: {durationMs: 5000, positionMs: 0, playing: false}, recordings: rows})
    expect(root.querySelector("#recorder-recordings")).not.toBeNull()
  })
})

describe("renderRecorderPanel device notice (US4)", () => {
  const base: RecorderViewState = {
    phase: "ready",
    error: null,
    notice: null,
    storageError: null,
    metronome: false,
    elapsedMs: 0,
    limitMs: 120_000,
    take: null,
    recordings: [],
    armedId: null,
    keeping: false,
  }
  const take = {durationMs: 5000, positionMs: 0, playing: false}

  it("shows the device notice in every phase after explain", () => {
    const phases: RecorderViewState[] = [
      base,
      {...base, phase: "starting"},
      {...base, phase: "recording", elapsedMs: 1000},
      {...base, phase: "review", take},
    ]
    for (const state of phases) {
      expect(renderRecorderPanel(state).querySelector("#recorder-device-notice"), state.phase).not.toBeNull()
    }
  })

  it("explains other devices inside the empty state", () => {
    const empty = renderRecorderPanel(base).querySelector("#recorder-empty")!
    expect(empty.textContent).toContain(t("recorder.other_devices"))
  })
})

describe("renderRecorderPanel (US6)", () => {
  const base: RecorderViewState = {
    phase: "ready",
    error: null,
    notice: null,
    storageError: null,
    metronome: false,
    elapsedMs: 0,
    limitMs: 120_000,
    take: null,
    recordings: [],
    armedId: null,
    keeping: false,
  }

  for (const cause of ["denied", "missing", "in_use", "unsupported"] as const) {
    it(`error ${cause}: an alert with the cause and Try again, no record button`, () => {
      const root = renderRecorderPanel({...base, phase: "error", error: cause})
      expect(root.dataset.phase).toBe("error")
      const error = root.querySelector("#recorder-error")!
      expect(error.getAttribute("data-cause")).toBe(cause)
      expect(error.getAttribute("role")).toBe("alert")
      expect(error.querySelector(".notice-icon")!.getAttribute("aria-hidden")).toBe("true")
      expect(root.querySelector("#recorder-retry")).not.toBeNull()
      expect(root.querySelector("#recorder-start")).toBeNull()
      expect(root.querySelector("#recorder-device-notice")).not.toBeNull()
    })
  }

  it("keeps the kept recordings listed in the error phase", () => {
    const row = {id: "r1", label: "x", duration: "0:05", playing: false, unplayable: false}
    const root = renderRecorderPanel({...base, phase: "error", error: "missing", recordings: [row]})
    expect(root.querySelector("[data-recording-play='r1']")).not.toBeNull()
  })

  it("review after a disconnection shows the disconnected notice", () => {
    const take = {durationMs: 4000, positionMs: 0, playing: false}
    const root = renderRecorderPanel({...base, phase: "review", notice: "disconnected", take})
    expect(root.querySelector("#recorder-disconnected-notice")!.getAttribute("role")).toBe("status")
    expect(renderRecorderPanel({...base, phase: "review", take}).querySelector("#recorder-disconnected-notice")).toBeNull()
  })

  it("recording with the metronome on shows the click notice", () => {
    const on = renderRecorderPanel({...base, phase: "recording", metronome: true})
    expect(on.querySelector("#recorder-metronome-notice")!.getAttribute("role")).toBe("status")
    expect(renderRecorderPanel({...base, phase: "recording"}).querySelector("#recorder-metronome-notice")).toBeNull()
  })
})

describe("renderNoteReaderPanel (US1)", () => {
  const base: NoteReaderViewState = {phase: "listening", error: null, notice: null, ambient: false, spelling: "sharp", reading: null, trail: [], announced: null}
  const e2 = noteReadingFor(82.41, 0, "sharp")

  describe("en-US", () => {
    beforeEach(() => {
      document.documentElement.lang = "en-US"
    })
    afterEach(() => {
      document.documentElement.lang = "pt-BR"
    })

    it("renders the listening state with no reading", () => {
      const root = renderNoteReaderPanel(base)
      expect(root.id).toBe("note-reader")
      expect(root.tagName).toBe("SECTION")
      expect(root.getAttribute("aria-labelledby")).toBe("practice-tool-note_reader-heading")
      expect(root.dataset.phase).toBe("listening")
      expect(root.dataset.hasReading).toBe("false")
      const note = root.querySelector("#note-reader-note")!
      expect(note.tagName).toBe("OUTPUT")
      expect(note.textContent).toBe("—")
      expect(note.classList.contains("note-reader-note-empty")).toBe(true)
      expect(note.hasAttribute("aria-live")).toBe(false)
      expect(root.querySelector("#note-reader-detail")!.textContent).toBe(t("note_reader.listening"))
      expect(root.querySelector("#note-reader-solfege")).toBeNull()
      const stop = root.querySelector("#note-reader-stop")!
      expect(stop.classList.contains("outline-button")).toBe(true)
      expect(root.querySelector("#note-reader-start")).toBeNull()
      const announce = root.querySelector("#note-reader-announce")!
      expect(announce.getAttribute("role")).toBe("status")
      expect(announce.getAttribute("aria-live")).toBe("polite")
      expect(announce.textContent).toBe("")
    })

    it("renders the start phase with a secondary Start button", () => {
      const root = renderNoteReaderPanel({...base, phase: "start"})
      expect(root.dataset.phase).toBe("start")
      const start = root.querySelector("#note-reader-start")!
      expect(start.classList.contains("secondary-button")).toBe(true)
      expect(start.textContent).toBe("Start Note Reader")
      expect(root.querySelector("#note-reader-stop")).toBeNull()
      expect(root.querySelector("#note-reader-note")!.textContent).toBe("—")
    })

    it("renders the starting phase with the Stop button", () => {
      const root = renderNoteReaderPanel({...base, phase: "starting"})
      expect(root.dataset.phase).toBe("starting")
      expect(root.querySelector("#note-reader-stop")).not.toBeNull()
      expect(root.querySelector("#note-reader-start")).toBeNull()
    })

    it("shows the reading, in place of the dash", () => {
      const root = renderNoteReaderPanel({...base, reading: e2})
      expect(root.dataset.hasReading).toBe("true")
      expect(root.querySelector("#note-reader-note")!.textContent).toBe("E2")
      expect(root.querySelector("#note-reader-note")!.classList.contains("note-reader-note-empty")).toBe(false)
      expect(root.querySelector("#note-reader-detail")!.textContent).toBe("82.4 Hz · 0 cents")
      expect(root.querySelector("#note-reader-solfege")).toBeNull()
    })

    it("paints a reading in place and back to the dash", () => {
      const root = renderNoteReaderPanel(base)
      const note = root.querySelector("#note-reader-note")!
      const detail = root.querySelector("#note-reader-detail")!
      paintNoteReaderReading(root, e2, base)
      expect(root.querySelector("#note-reader-note")).toBe(note)
      expect(root.querySelector("#note-reader-detail")).toBe(detail)
      expect(note.textContent).toBe("E2")
      expect(detail.textContent).toBe("82.4 Hz · 0 cents")
      expect(root.dataset.hasReading).toBe("true")
      paintNoteReaderReading(root, noteReadingFor(440 * Math.pow(2, -20 / 1200), 0, "sharp"), base)
      expect(note.textContent).toBe("A4")
      expect(detail.textContent).toBe("434.9 Hz · −20 cents")
      paintNoteReaderReading(root, null, base)
      expect(note.textContent).toBe("—")
      expect(note.classList.contains("note-reader-note-empty")).toBe(true)
      expect(detail.textContent).toBe(t("note_reader.listening"))
      expect(root.dataset.hasReading).toBe("false")
    })

    it("names flats in the flat spelling", () => {
      const flat = noteReadingFor(77.78, 0, "flat")
      const root = renderNoteReaderPanel({...base, spelling: "flat", reading: flat})
      expect(root.querySelector("#note-reader-note")!.textContent).toBe("E♭2")
    })
  })

  describe("pt-BR", () => {
    it("shows the solfege line below the note and the comma frequency", () => {
      const root = renderNoteReaderPanel({...base, reading: e2})
      expect(root.querySelector("#note-reader-note")!.textContent).toBe("E2")
      expect(root.querySelector("#note-reader-solfege")!.textContent).toBe("Mi 2")
      expect(root.querySelector("#note-reader-detail")!.textContent).toBe("82,4 Hz · 0 cents")
    })

    it("paints the solfege line when a reading arrives and hides it when it clears", () => {
      const root = renderNoteReaderPanel(base)
      const solfege = root.querySelector<HTMLElement>("#note-reader-solfege")!
      expect(solfege.hidden).toBe(true)
      paintNoteReaderReading(root, noteReadingFor(77.78, 0, "flat"), {...base, spelling: "flat"})
      expect(solfege.hidden).toBe(false)
      expect(solfege.textContent).toBe("Mi♭ 2")
      paintNoteReaderReading(root, null, base)
      expect(solfege.hidden).toBe(true)
    })
  })
})

describe("renderNoteReaderPanel explain phase (US3)", () => {
  beforeEach(() => {
    document.documentElement.lang = "en-US"
  })
  afterEach(() => {
    document.documentElement.lang = "pt-BR"
  })

  it("shows the icon, the explanation and Allow, without display or trail", () => {
    const root = renderNoteReaderPanel({phase: "explain", error: null, notice: null, ambient: false, spelling: "sharp", reading: null, trail: [], announced: null})
    expect(root.id).toBe("note-reader")
    expect(root.dataset.phase).toBe("explain")
    const icon = root.querySelector("span.hero-microphone")!
    expect(icon.getAttribute("aria-hidden")).toBe("true")
    expect(root.querySelector("p#note-reader-explanation")!.textContent).toBe(t("note_reader.permission.text"))
    const allow = root.querySelector("button#note-reader-allow")!
    expect(allow.classList.contains("secondary-button")).toBe(true)
    expect(allow.textContent).toBe(t("note_reader.permission.allow"))
    expect(root.querySelector("#note-reader-note")).toBeNull()
    expect(root.querySelector("#note-reader-detail")).toBeNull()
    expect(root.querySelector("#note-reader-trail")).toBeNull()
    expect(root.querySelector("#note-reader-start")).toBeNull()
    expect(root.querySelector("#note-reader-stop")).toBeNull()
  })

  it("keeps the polite announcement region registered", () => {
    const root = renderNoteReaderPanel({phase: "explain", error: null, notice: null, ambient: false, spelling: "sharp", reading: null, trail: [], announced: null})
    expect(root.querySelector("#note-reader-announce")!.getAttribute("aria-live")).toBe("polite")
  })
})

describe("renderNoteReaderPanel trail and announcement (US2)", () => {
  const base: NoteReaderViewState = {phase: "listening", error: null, notice: null, ambient: false, spelling: "sharp", reading: null, trail: [], announced: null}
  const entries = (root: ParentNode) => [...root.querySelectorAll("#note-reader-trail > li.note-reader-trail-entry")].map(li => li.textContent)

  describe("en-US", () => {
    beforeEach(() => {
      document.documentElement.lang = "en-US"
    })
    afterEach(() => {
      document.documentElement.lang = "pt-BR"
    })

    it("renders the empty trail as a labeled ordered list in start, starting and listening", () => {
      for (const phase of ["start", "starting", "listening"] as const) {
        const root = renderNoteReaderPanel({...base, phase})
        const trail = root.querySelector("ol#note-reader-trail")!
        expect(trail.getAttribute("aria-label")).toBe(t("note_reader.trail_label"))
        expect(trail.classList.contains("note-reader-trail")).toBe(true)
        expect(entries(root)).toEqual([])
      }
    })

    it("has no trail in the explain phase", () => {
      expect(renderNoteReaderPanel({...base, phase: "explain"}).querySelector("#note-reader-trail")).toBeNull()
    })

    it("lists the entries oldest first, named with the spelling", () => {
      const root = renderNoteReaderPanel({...base, trail: [45, 47, 45]})
      expect(entries(root)).toEqual(["A2", "B2", "A2"])
      const flat = renderNoteReaderPanel({...base, spelling: "flat", trail: [39, 40]})
      expect(entries(flat)).toEqual(["E♭2", "E2"])
    })

    it("keeps the trail visible after a reading clears", () => {
      const root = renderNoteReaderPanel({...base, trail: [45], reading: null})
      expect(entries(root)).toEqual(["A2"])
    })

    it("writes the announcement from the announced note only", () => {
      expect(renderNoteReaderPanel({...base, trail: [45]}).querySelector("#note-reader-announce")!.textContent).toBe("")
      const root = renderNoteReaderPanel({...base, trail: [45], announced: 45, reading: noteReadingFor(440, 0, "sharp")})
      expect(root.querySelector("#note-reader-announce")!.textContent).toBe("A2")
    })

    it("redraws the trail and the announcement in place", () => {
      const root = renderNoteReaderPanel(base)
      const announce = root.querySelector("#note-reader-announce")!
      const trail = root.querySelector("#note-reader-trail")!
      paintNoteReaderTrail(root, {...base, trail: [45, 47], announced: 47})
      expect(root.querySelector("#note-reader-announce")).toBe(announce)
      expect(root.querySelector("#note-reader-trail")).toBe(trail)
      expect(entries(root)).toEqual(["A2", "B2"])
      expect(announce.textContent).toBe("B2")
      paintNoteReaderTrail(root, {...base, trail: [], announced: null})
      expect(entries(root)).toEqual([])
      expect(announce.textContent).toBe("")
    })
  })

  describe("pt-BR", () => {
    it("adds the solfege line to the announcement after a comma", () => {
      const root = renderNoteReaderPanel({...base, trail: [45], announced: 45})
      expect(root.querySelector("#note-reader-announce")!.textContent).toBe("A2, Lá 2")
      expect(entries(root)).toEqual(["A2"])
    })
  })
})

describe("renderNoteReaderPanel failures (101 US4)", () => {
  const base: NoteReaderViewState = {phase: "error", error: "denied", notice: null, ambient: false, spelling: "sharp", reading: null, trail: [], announced: null}

  beforeEach(() => {
    document.documentElement.lang = "en-US"
  })
  afterEach(() => {
    document.documentElement.lang = "pt-BR"
  })

  it("shows an alert with a distinct text per cause, a retry button, and no display or Start", () => {
    const texts = new Set<string>()
    for (const error of ["denied", "missing", "in_use", "unsupported"] as const) {
      const root = renderNoteReaderPanel({...base, error})
      expect(root.dataset.phase).toBe("error")
      const alert = root.querySelector("div#note-reader-error")!
      expect(alert.classList.contains("notice")).toBe(true)
      expect(alert.classList.contains("notice-error")).toBe(true)
      expect(alert.getAttribute("role")).toBe("alert")
      expect(alert.getAttribute("data-cause")).toBe(error)
      expect(alert.querySelector(".notice-icon")!.getAttribute("aria-hidden")).toBe("true")
      expect(alert.textContent).toContain(t(`note_reader.${error}.title`))
      expect(alert.textContent).toContain(t(`note_reader.${error}.text`))
      texts.add(alert.textContent!)
      const retry = root.querySelector("button#note-reader-retry")!
      expect(retry.classList.contains("outline-button")).toBe(true)
      expect(retry.textContent).toBe(t("note_reader.retry"))
      for (const id of ["note-reader-note", "note-reader-trail", "note-reader-start", "note-reader-stop", "note-reader-allow"]) {
        expect(root.querySelector(`#${id}`)).toBeNull()
      }
      expect(root.querySelector("#note-reader-announce")).not.toBeNull()
    }
    expect(texts.size).toBe(4)
  })

  it("shows the disconnection notice only in the start phase", () => {
    const start = renderNoteReaderPanel({...base, phase: "start", error: null, notice: "disconnected"})
    const notice = start.querySelector("p#note-reader-disconnected")!
    expect(notice.getAttribute("role")).toBe("status")
    expect(notice.classList.contains("notice-neutral")).toBe(true)
    expect(notice.textContent).toBe(t("note_reader.disconnected.text"))
    expect(start.querySelector("#note-reader-start")).not.toBeNull()
    expect(renderNoteReaderPanel({...base, phase: "start", error: null}).querySelector("#note-reader-disconnected")).toBeNull()
    expect(renderNoteReaderPanel({...base, phase: "listening", error: null, notice: "disconnected"}).querySelector("#note-reader-disconnected")).toBeNull()
  })

  it("shows the ambient notice only while listening", () => {
    const listening: NoteReaderViewState = {...base, phase: "listening", error: null, ambient: true}
    const ambient = renderNoteReaderPanel(listening).querySelector("p#note-reader-ambient")!
    expect(ambient.classList.contains("notice-neutral")).toBe(true)
    expect(ambient.textContent).toBe(t("note_reader.ambient"))
    expect(renderNoteReaderPanel({...listening, ambient: false}).querySelector("#note-reader-ambient")).toBeNull()
    expect(renderNoteReaderPanel({...listening, phase: "start"}).querySelector("#note-reader-ambient")).toBeNull()
    expect(renderNoteReaderPanel({...listening, phase: "starting"}).querySelector("#note-reader-ambient")).toBeNull()
  })
})

describe("renderMetronomePanel design review (#122)", () => {
  it("names each trainer field by its short label and the unit written inside it", () => {
    const panel = renderMetronomePanel({...METRO, trainer: {mode: "trainer", draft: prefillTrainer(80, 120)}})
    const start = panel.querySelector("#metronome-trainer-start")!
    expect(panel.querySelector("#metronome-trainer-start-label")!.textContent).toBe("Início")
    expect(start.getAttribute("aria-labelledby")).toBe("metronome-trainer-start-label metronome-trainer-start-unit")
    expect(panel.querySelector("#metronome-trainer-start-unit")!.textContent).toBe("bpm")
    expect(panel.querySelector("#metronome-trainer-bars")!.hasAttribute("aria-labelledby")).toBe(false)
  })

  it("replaces the fields with read-only settings, a meter and Edit during a run", () => {
    const run = {startBpm: 80, targetBpm: 120, increment: 10, barsPerStep: 2, atTarget: "stop" as const, stepIndex: 1, steps: 5, holding: false}
    const panel = renderMetronomePanel({...METRO, on: true, trainer: {mode: "trainer", draft: prefillTrainer(80, 120), progress: "90→120 bpm · Etapa 2 de 5", run}})
    expect(panel.querySelector("#metronome-trainer-start")).toBeNull()
    expect(panel.querySelector("#metronome-trainer-at-target")).toBeNull()
    expect(panel.querySelector("#metronome-trainer-summary")!.textContent).toBe("+10 bpm a cada 2 compassos")
    expect(panel.querySelector("#metronome-trainer-plan")!.textContent).toBe("Até 120 bpm, parando no alvo")
    expect(panel.querySelector<HTMLElement>("#metronome-trainer-meter")!.style.getPropertyValue("--trainer-progress")).toBe("0.4")
    expect(panel.querySelector("#metronome-trainer-edit")).not.toBeNull()
    expect(panel.querySelector("#metronome-toggle")!.textContent).toBe("Parar treino")
  })

  it("labels the idle toggle for the trainer and keeps the mini bar's buttons in step with the tempo", () => {
    const panel = renderMetronomePanel({...METRO, bpm: 40, trainer: {mode: "trainer", draft: prefillTrainer(80, 120)}})
    expect(panel.querySelector("#metronome-toggle")!.textContent).toBe("Iniciar treino")
    expect(panel.querySelector("#metronome-mini-m1")!.getAttribute("aria-disabled")).toBe("true")
    expect(panel.querySelector("#metronome-mini-bpm")!.textContent).toBe("40")
    expect(panel.querySelector("#metronome-with-timer")!.getAttribute("aria-pressed")).toBe("false")
  })

  it("fills the meter one share per step, full at the target", () => {
    expect(trainerFraction(0, 5)).toBe(0.2)
    expect(trainerFraction(4, 5)).toBe(1)
    expect(trainerFraction(0, 1)).toBe(1)
  })
})
