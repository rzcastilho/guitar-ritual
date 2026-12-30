// The client session model (data-model.md § 6): the plan's blocks of one day plus the state
// of each. Pure functions over an immutable value; status, totals and progress are derived,
// never stored (R-12).

import type {AudioItem, AudioKind} from "../audio_player/audio_model"
import type {Clip} from "../clip_player/clip_model"
import type {Chord} from "../chords/model"
import type {LabelMode} from "../music/chords"
import type {FretboardPayload} from "../fretboard/model"
import type {Tablature, Variation} from "../tablature/model"
import {TUNINGS, type Tuning} from "../music/theory"
import {t} from "../i18n/catalog"
import {restoreRemaining} from "./timer"

export type PracticeBlock = {
  id: string
  /** The plan the block belongs to; `null` for a reply without plan ids (an older server). */
  planId: string | null
  position: number
  durationMinutes: number
  notes: string | null
  tools: string[]
  exerciseName: string
  category: string
  instructions: string | null
  clips: Clip[]
  /** The exercise's audio links in order; `[]` when it has none. */
  audio: AudioItem[]
  /** The exercise's tablatures in order (blank ones kept); `null` when none of them has a note. */
  tablatures: Variation[] | null
  /** The exercise's chord diagrams in order; `[]` when it has none. */
  chords: Chord[]
  /** How the chord boxes label their circles at the start of the block; unknown reads as notes. */
  chordLabelMode: LabelMode
  /** The exercise's fretboard diagram with its tuning; `null` for Blank. */
  fretboard: FretboardPayload | null
  /** The exercise's tuning, which the tuner follows; `"standard"` when the reply has none. */
  tuning: Tuning
  exerciseId: string | null
  /** Both `null` for a block the server sent without tempos: no metronome area (006 tools panel). */
  startBpm: number | null
  targetBpm: number | null
}

/** A clip as sent by the `load` reply. */
export type ServerClip = {
  id: string
  video_id: string
  /** Optional since #70, like an audio item's. */
  start_seconds: number | null
  end_seconds: number | null
  name: string | null
  loop: boolean
}

/** An audio item as sent by the `load` reply (data-model § 7). */
export type ServerAudio = {
  id: string
  url: string
  start_seconds: number | null
  end_seconds: number | null
  name: string | null
  kind: AudioKind
  domain: string
  loop?: boolean
}

/** A block as sent by the `load` reply. */
export type ServerBlock = {
  id: string
  plan_id?: string | null
  position: number
  duration_minutes: number
  notes?: string | null
  tools?: string[] | null
  exercise_name: string
  category: string
  instructions?: string | null
  exercise_id?: string
  clips?: ServerClip[] | null
  audio?: ServerAudio[] | null
  tablatures?: Variation[] | null
  /** The 021 key of a payload cached before the deploy: read as one unlabeled tablature. */
  tablature?: Tablature | null
  chords?: Chord[] | null
  chord_label_mode?: string | null
  fretboard?: FretboardPayload | null
  tuning?: string | null
  start_bpm?: number | null
  target_bpm?: number | null
}

/** A tempo entry as sent by the `load` and `load_day` replies (008 protocol-delta § 1). */
export type ServerTempoEntry = {
  id: string
  exercise_id: string | null
  exercise_name: string
  bpm: number
  logged_at: string
}

/** The reply's `tempo_entries`; a missing key (an older server during a deploy) is `[]`. */
export function toTempoEntries(reply: {tempo_entries?: ServerTempoEntry[] | null}): ServerTempoEntry[] {
  return reply.tempo_entries ?? []
}

export type Entry = {remainingMs: number; completed: boolean}

export type BlockStatus = "pending" | "in_progress" | "completed"

export type ViewName = "session" | "summary"

/** A plan that contributes blocks to the session, in plan order. */
export type PlanGroup = {id: string; name: string}

export type Session = {
  date: string
  weekday: number
  /** The single contributing plan; `null` when several contribute (or none). */
  planId: string | null
  /** The contributing plans in plan order; the blocks are grouped by them. */
  plans: PlanGroup[]
  blocks: PracticeBlock[]
  entries: Record<string, Entry>
  focusBlockId: string | null
  countedBlockIds: string[]
}

export type Completion = {
  session_id: string
  /** The plan shared by every block of the completion; `null` when they span several (R-07). */
  plan_id: string | null
  blocks: {block_id: string; duration_minutes: number}[]
}

export function toPracticeBlock(block: ServerBlock): PracticeBlock {
  return {
    id: block.id,
    planId: block.plan_id ?? null,
    position: block.position,
    durationMinutes: block.duration_minutes,
    notes: block.notes ?? null,
    tools: block.tools ?? [],
    exerciseName: block.exercise_name,
    category: block.category,
    instructions: block.instructions ?? null,
    clips: (block.clips ?? []).map((clip, index) => toClip(clip, index)),
    audio: (block.audio ?? []).map(toAudio),
    tablatures: toTablatures(block),
    // A block cached before chords existed has no `chords` key: read as `[]`.
    chords: block.chords ?? [],
    chordLabelMode: block.chord_label_mode === "intervals" ? "intervals" : "notes",
    fretboard: block.fretboard ?? null,
    // Absent (an older cached reply) or unknown: standard tuning.
    tuning: TUNINGS.find(tuning => tuning === block.tuning) ?? "standard",
    exerciseId: block.exercise_id ?? null,
    startBpm: block.start_bpm ?? null,
    targetBpm: block.target_bpm ?? null,
  }
}

function toTablatures(block: ServerBlock): Variation[] | null {
  if (block.tablatures) return block.tablatures
  const legacy = block.tablature
  if (!legacy) return null
  return [{label: null, tempo_hint: null, signature: legacy.signature, measures: legacy.measures, notes: legacy.notes}]
}

function toAudio(item: ServerAudio): AudioItem {
  return {
    key: item.id,
    url: item.url,
    start: item.start_seconds,
    end: item.end_seconds,
    name: item.name,
    kind: item.kind,
    domain: item.domain,
    loop: item.loop === true,
  }
}

// An unnamed clip shows "Clip n" by its place, as in the editor (the session has no video title).
function toClip(clip: ServerClip, index: number): Clip {
  return {
    key: clip.id,
    videoId: clip.video_id,
    start: clip.start_seconds ?? null,
    end: clip.end_seconds ?? null,
    name: clip.name ?? t("clip.default_name", {n: index + 1}),
    loop: clip.loop,
  }
}

const MS_PER_MINUTE = 60_000

export function durationMs(block: PracticeBlock): number {
  return block.durationMinutes * MS_PER_MINUTE
}

/** A fresh day: every block pending with its full duration, focus on the first pending. */
export function createSession(input: {
  date: string
  weekday: number
  planId: string | null
  plans?: PlanGroup[]
  blocks: PracticeBlock[]
}): Session {
  const entries: Record<string, Entry> = {}
  for (const block of input.blocks) entries[block.id] = {remainingMs: durationMs(block), completed: false}
  const session: Session = {...input, plans: input.plans ?? [], entries, focusBlockId: null, countedBlockIds: []}
  return {...session, focusBlockId: initialFocus(session)}
}

/** First pending block (the first block when none is pending), or `null` for no blocks. */
export function initialFocus(session: Session): string | null {
  const pending = session.blocks.find(block => !session.entries[block.id]?.completed)
  return (pending ?? session.blocks[0])?.id ?? null
}

export function findBlock(session: Session, id: string | null): PracticeBlock | undefined {
  return id === null ? undefined : session.blocks.find(block => block.id === id)
}

export function entryOf(session: Session, id: string): Entry {
  return session.entries[id] ?? {remainingMs: 0, completed: false}
}

/** `completed` if flagged, `in_progress` if it is the block in focus, else `pending`. */
export function blockStatus(session: Session, id: string): BlockStatus {
  if (entryOf(session, id).completed) return "completed"
  return session.focusBlockId === id ? "in_progress" : "pending"
}

/** What the block list says: the facts plus "up next" for the block after the focused one. */
export type DisplayStatus = BlockStatus | "up_next"

/**
 * Display only (#52): the focused block reads "Em andamento"; "Próximo" marks the first
 * uncompleted block after it; the others stay "Pendente" or "Concluído".
 */
export function displayStatus(session: Session, id: string): DisplayStatus {
  const status = blockStatus(session, id)
  if (status !== "pending") return status
  const index = session.blocks.findIndex(block => block.id === session.focusBlockId)
  if (index < 0) return status
  const next = session.blocks.slice(index + 1).find(block => !entryOf(session, block.id).completed)
  return next?.id === id ? "up_next" : status
}

/** Moves the focus to `id` (unknown ids change nothing). */
export function selectBlock(session: Session, id: string): Session {
  return findBlock(session, id) ? {...session, focusBlockId: id} : session
}

/** Records the time left of a block, kept in `[0, duration]`. */
export function setRemaining(session: Session, id: string, remainingMs: number): Session {
  const block = findBlock(session, id)
  if (!block) return session
  const value = Math.min(Math.max(Math.round(remainingMs), 0), durationMs(block))
  return {...session, entries: {...session.entries, [id]: {...entryOf(session, id), remainingMs: value}}}
}

/** Marks a block completed and moves the focus to the next pending one (if any). */
export function completeBlock(session: Session, id: string): Session {
  if (!findBlock(session, id)) return session
  const completed: Session = {
    ...session,
    entries: {...session.entries, [id]: {...entryOf(session, id), completed: true}},
  }
  const next = nextPending(completed, id)
  return {...completed, focusBlockId: next?.id ?? id}
}

/**
 * Full duration again, paused and not completed; the block leaves the counted set so its
 * next completion is recorded (FR-015, FR-023). It becomes the block in focus.
 */
export function restartBlock(session: Session, id: string): Session {
  const block = findBlock(session, id)
  if (!block) return session
  return {
    ...session,
    focusBlockId: id,
    entries: {...session.entries, [id]: {remainingMs: durationMs(block), completed: false}},
    countedBlockIds: session.countedBlockIds.filter(counted => counted !== id),
  }
}

/** The block next to `focusId` in plan order; `null` at the ends (no wrap) or for an unknown id. */
export function adjacentBlock(session: Session, focusId: string | null, direction: "prev" | "next"): PracticeBlock | null {
  const index = session.blocks.findIndex(block => block.id === focusId)
  if (index < 0) return null
  return session.blocks[direction === "next" ? index + 1 : index - 1] ?? null
}

export type ToolKey = "metronome" | "tuner" | "recorder" | "note_reader"

const TOOL_ORDER: ToolKey[] = ["metronome", "tuner", "recorder", "note_reader"]

/** The tools with a built panel; the others are not shown as wells yet. */
export const BUILT_TOOLS: ToolKey[] = ["metronome", "tuner", "recorder", "note_reader"]

/** The metronome needs the tool on the block and both tempos. */
function hasMetronome(block: PracticeBlock): boolean {
  return block.tools.includes("metronome") && block.startBpm !== null && block.targetBpm !== null
}

/** The recorder files its takes under the exercise, so a block without one has no recorder well. */
function hasRecorder(block: PracticeBlock): boolean {
  return block.exerciseId !== null && block.exerciseId !== undefined
}

/** The tool wells of a block, in fixed order, limited to the built tools. */
export function toolWells(block: PracticeBlock): ToolKey[] {
  return TOOL_ORDER.filter(
    tool =>
      BUILT_TOOLS.includes(tool) &&
      block.tools.includes(tool) &&
      (tool !== "metronome" || hasMetronome(block)) &&
      (tool !== "recorder" || hasRecorder(block)),
  )
}

/** First pending block after `fromId` in plan order, wrapping to earlier ones; else `null`. */
export function nextPending(session: Session, fromId: string | null): PracticeBlock | null {
  const total = session.blocks.length
  const start = session.blocks.findIndex(block => block.id === fromId)
  for (let step = 1; step <= total; step++) {
    const block = session.blocks[(start + step + total) % total]
    if (block && block.id !== fromId && !entryOf(session, block.id).completed) return block
  }
  return null
}

export function totalMinutes(session: Session): number {
  return session.blocks.reduce((sum, block) => sum + block.durationMinutes, 0)
}

export function completedMinutes(session: Session): number {
  return session.blocks.reduce(
    (sum, block) => sum + (entryOf(session, block.id).completed ? block.durationMinutes : 0),
    0,
  )
}

export function completedCount(session: Session): number {
  return session.blocks.filter(block => entryOf(session, block.id).completed).length
}

/** The summary shows when there are blocks and none is pending. */
export function viewOf(session: Session): ViewName {
  return session.blocks.length > 0 && completedCount(session) === session.blocks.length
    ? "summary"
    : "session"
}

/**
 * Whether the screen should stay on (feature 064): the session view with the timer running, or
 * after something was started (a completed block, or one with time already used). False for no
 * session, the summary and a day where nothing was started.
 */
export function screenWakeWanted(session: Session | null, running: boolean): boolean {
  if (!session || viewOf(session) !== "session") return false
  if (running) return true
  return session.blocks.some(block => {
    const entry = session.entries[block.id]
    return !!entry && (entry.completed || entry.remainingMs < durationMs(block))
  })
}

/** What the summary reports: completed blocks and their planned minutes. */
export function summaryOf(session: Session): {blocks: number; minutes: number} {
  return {blocks: completedCount(session), minutes: completedMinutes(session)}
}

/**
 * The completion to record (R-10): when every block is completed, the completed blocks not yet
 * in the counted set, with their full planned durations; `null` when there is nothing new.
 */
export function pendingCompletion(session: Session, uuid: () => string): Completion | null {
  if (viewOf(session) !== "summary") return null
  const counted = new Set(session.countedBlockIds)
  const fresh = session.blocks.filter(block => !counted.has(block.id))
  if (fresh.length === 0) return null
  return {
    session_id: uuid(),
    plan_id: sharedPlanId(fresh) ?? (session.plans.length <= 1 ? session.planId : null),
    blocks: fresh.map(block => ({block_id: block.id, duration_minutes: block.durationMinutes})),
  }
}

/** The plan every block belongs to; `null` when they differ or any has none. */
function sharedPlanId(blocks: PracticeBlock[]): string | null {
  const first = blocks[0]?.planId ?? null
  return first !== null && blocks.every(block => block.planId === first) ? first : null
}

/** The plan ids of a session whose per-session storage keys must be cleared. */
export function sessionPlanIds(session: Session): string[] {
  const ids = new Set(session.blocks.map(block => block.planId ?? session.planId ?? ""))
  return [...ids]
}

/** The key of a session across plans: its single plan, else the contributing plans joined. */
export function sessionKey(session: Session): string {
  return session.planId ?? session.plans.map(plan => plan.id).join("+")
}

/** Adds the blocks of a recorded completion to the counted set. */
export function markCounted(session: Session, completion: Completion): Session {
  const counted = new Set(session.countedBlockIds)
  for (const {block_id} of completion.blocks) counted.add(block_id)
  return {...session, countedBlockIds: [...counted]}
}

/** A saved day: the server's `state` of the `load` reply, or the local mirror record. */
export type SavedState = {
  focus_block_id: string | null
  blocks: Record<string, {remaining_ms: number; completed: boolean}>
  counted_block_ids: string[]
  saved_at: string
  /** Set only on the local mirror, while a timer was running at the last write. */
  running_since?: number | null
}

/** The newer of two saved states by `saved_at`; the local one wins a tie (it knows more). */
export function newerState(local: SavedState | undefined, server: SavedState | null | undefined): SavedState | null {
  if (!local) return server ?? null
  if (!server) return local
  return Date.parse(server.saved_at) > Date.parse(local.saved_at) ? server : local
}

/**
 * The newer of two saved states with the older one's block entries underneath (R-05): focus and
 * `saved_at` come from the newer, and a block only the older one knows keeps its entry, so the
 * progress of a plan deactivated since comes back when it is activated again.
 */
export function overlayState(local: SavedState | undefined, server: SavedState | null | undefined): SavedState | null {
  const newer = newerState(local, server)
  if (!newer) return null
  const older = newer === local ? server : local
  return older ? {...newer, blocks: {...older.blocks, ...newer.blocks}} : newer
}

/**
 * A timer that was running when the page died is restored paused, one second below its last
 * checkpoint (R-07): it may show less than it really had, never more.
 */
export function restoreCheckpoint(saved: SavedState): SavedState {
  const id = saved.focus_block_id
  const entry = id === null ? undefined : saved.blocks[id]
  if (saved.running_since == null || id === null || !entry || entry.completed) return saved
  return {
    ...saved,
    running_since: null,
    blocks: {...saved.blocks, [id]: {...entry, remaining_ms: restoreRemaining(entry.remaining_ms)}},
  }
}

/**
 * Lays saved progress over the plan's current blocks (R-11), starting from the fresh session
 * of those blocks: blocks added since are pending, removed ones disappear, remaining time is
 * capped to the new duration, completed blocks stay completed, and a focus that no longer
 * exists falls back to the first pending block.
 */
export function mergeState(session: Session, saved: SavedState): Session {
  const entries: Record<string, Entry> = {}
  for (const block of session.blocks) {
    const old = saved.blocks[block.id]
    entries[block.id] = old
      ? {remainingMs: Math.min(Math.max(old.remaining_ms, 0), durationMs(block)), completed: old.completed}
      : entryOf(session, block.id)
  }
  const ids = new Set(session.blocks.map(block => block.id))
  const merged: Session = {
    ...session,
    entries,
    countedBlockIds: saved.counted_block_ids.filter(id => ids.has(id)),
  }
  const focus = saved.focus_block_id
  return {...merged, focusBlockId: focus !== null && ids.has(focus) ? focus : initialFocus(merged)}
}

/** Union of two counted sets, so a completion still in the outbox is not recorded twice. */
export function unionCounted(a: string[], b: string[]): string[] {
  return [...new Set([...a, ...b])]
}
