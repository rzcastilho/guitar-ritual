import {t, tn} from "../i18n/catalog"

export type DayNumber = 1 | 2 | 3 | 4 | 5 | 6 | 7

export const DAYS: readonly DayNumber[] = [1, 2, 3, 4, 5, 6, 7]

/** More than four hours on a day is flagged (R-15). */
export const OVER_LIMIT_MINUTES = 240

export const MAX_BLOCKS_PER_DAY = 30

const FALLBACK_TIME_ZONE = "America/Sao_Paulo"

/** A block as the server sends it (contracts/plan-sync-protocol.md `load`). */
export type ServerBlock = {
  id: string
  day: number
  position: number
  exercise_id: string
  exercise_name: string
  category: string
  duration_minutes: number
  start_bpm: number
  target_bpm: number
  tools: string[]
  notes: string
}

export type ServerPlan = {id: string; name: string; blocks: ServerBlock[]}

export type BlockView = {
  id: string
  exerciseId: string
  exerciseName: string
  category: string
  duration: number
  startBpm: number
  targetBpm: number
  tools: string[]
  notes: string
}

export type PlanState = {
  planId: string
  days: Record<DayNumber, BlockView[]>
  selectedDay: DayNumber
  selectedBlockId: string | null
  today: DayNumber
  /** Block ids and `day:N` markers with an unsaved change. */
  unsaved: Set<string>
}

export type UpdateField = "duration_minutes" | "start_bpm" | "target_bpm" | "notes"
export type Direction = "up" | "down" | "prev_day" | "next_day"

/** A change as sent to the server (data-model.md § 5); `id` is its idempotency key. */
export type Change = {id: string} & (
  | {op: "add"; block_id: string; exercise_id: string; day: DayNumber}
  | {op: "duplicate"; block_id: string; new_block_id: string}
  | {op: "update"; block_id: string; field: UpdateField; value: number | string}
  | {op: "set_tool"; block_id: string; tool: "metronome"; on: boolean}
  | {op: "move"; block_id: string; direction: Direction}
  | {op: "remove"; block_id: string}
)

export type ChangeStatus = "pending" | "inflight" | "failed"
export type QueuedChange = Change & {status: ChangeStatus}

const WEEKDAYS: Record<string, DayNumber> = {Mon: 1, Tue: 2, Wed: 3, Thu: 4, Fri: 5, Sat: 6, Sun: 7}

function weekdayIn(now: Date, timeZone: string): DayNumber | undefined {
  const short = new Intl.DateTimeFormat("en-US", {timeZone, weekday: "short"}).format(now)
  return WEEKDAYS[short]
}

/**
 * Today's day number (Monday = 1) in the browser's time zone, falling back to
 * America/Sao_Paulo when the zone is empty or unknown (R-07).
 */
export function todayFor(
  now: Date = new Date(),
  timeZone: string | undefined = Intl.DateTimeFormat().resolvedOptions().timeZone,
): DayNumber {
  for (const zone of [timeZone, FALLBACK_TIME_ZONE]) {
    if (!zone) continue
    try {
      const day = weekdayIn(now, zone)
      if (day) return day
    } catch (error) {
      if (!(error instanceof RangeError)) throw error
    }
  }
  return 1
}

export function emptyDays(): Record<DayNumber, BlockView[]> {
  return {1: [], 2: [], 3: [], 4: [], 5: [], 6: [], 7: []}
}

export function toBlockView(block: ServerBlock): BlockView {
  return {
    id: block.id,
    exerciseId: block.exercise_id,
    exerciseName: block.exercise_name,
    category: block.category,
    duration: block.duration_minutes,
    startBpm: block.start_bpm,
    targetBpm: block.target_bpm,
    tools: [...block.tools],
    notes: block.notes,
  }
}

export function isDay(value: number): value is DayNumber {
  return Number.isInteger(value) && value >= 1 && value <= 7
}

/**
 * The state for a loaded snapshot: blocks grouped by day in stored order, today's day
 * selected and no block selected (FR-004).
 */
export function applySnapshot(plan: ServerPlan, today: DayNumber): PlanState {
  const days = emptyDays()
  const ordered = [...plan.blocks].sort((a, b) => a.day - b.day || a.position - b.position)
  for (const block of ordered) {
    if (isDay(block.day)) days[block.day].push(toBlockView(block))
  }
  return {planId: plan.id, days, selectedDay: today, selectedBlockId: null, today, unsaved: new Set()}
}

export function dayTotal(state: PlanState, day: DayNumber): number {
  return state.days[day].reduce((sum, block) => sum + block.duration, 0)
}

export function weekTotal(state: PlanState): number {
  return DAYS.reduce((sum, day) => sum + dayTotal(state, day), 0)
}

export function studyDays(state: PlanState): number {
  return DAYS.filter(day => state.days[day].length > 0).length
}

export function isOverLimit(minutes: number): boolean {
  return minutes > OVER_LIMIT_MINUTES
}

/** "45 min", "1 h", "4 h 5 min" (R-15). */
export function formatMinutes(minutes: number): string {
  const hours = Math.floor(minutes / 60)
  const rest = minutes % 60
  if (hours === 0) return tn("plan.minutes", rest)
  if (rest === 0) return tn("plan.hours", hours)
  return t("plan.hours_minutes", {hours: tn("plan.hours", hours), minutes: tn("plan.minutes", rest)})
}

/** The day holding `blockId`, or undefined. */
export function dayOfBlock(state: PlanState, blockId: string): DayNumber | undefined {
  return DAYS.find(day => state.days[day].some(block => block.id === blockId))
}

export function findBlock(state: PlanState, blockId: string): BlockView | undefined {
  for (const day of DAYS) {
    const block = state.days[day].find(candidate => candidate.id === blockId)
    if (block) return block
  }
  return undefined
}

/** Selecting a block selects its day too. An unknown id changes nothing. */
export function selectBlock(state: PlanState, blockId: string): PlanState {
  const day = dayOfBlock(state, blockId)
  if (day === undefined) return state
  return {...state, selectedDay: day, selectedBlockId: blockId}
}

/** Selecting a day clears the selected block. */
export function selectDay(state: PlanState, day: DayNumber): PlanState {
  return {...state, selectedDay: day, selectedBlockId: null}
}

const DAY_KEYS: Record<DayNumber, string> = {
  1: "plan.day.monday",
  2: "plan.day.tuesday",
  3: "plan.day.wednesday",
  4: "plan.day.thursday",
  5: "plan.day.friday",
  6: "plan.day.saturday",
  7: "plan.day.sunday",
}

/** The translated name of a day. */
export function dayName(day: DayNumber): string {
  return t(DAY_KEYS[day])
}

/** The CSS custom property holding a category colour (`warm_up` → `--color-category-warm-up`). */
export function categoryToken(category: string): string {
  return `--color-category-${category.replaceAll("_", "-")}`
}

/** Appends `block` to the end of `day` and selects it (an add changes the selection, FR-004). */
export function addBlock(state: PlanState, day: DayNumber, block: BlockView): PlanState {
  const days = {...state.days, [day]: [...state.days[day], block]}
  return {...state, days, selectedDay: day, selectedBlockId: block.id}
}

/**
 * Removes a block. When it was the selected one, its day stays selected with no block.
 * An unknown id changes nothing.
 */
export function removeBlock(state: PlanState, blockId: string): PlanState {
  const day = dayOfBlock(state, blockId)
  if (day === undefined) return state
  const days = {...state.days, [day]: state.days[day].filter(block => block.id !== blockId)}
  const selected = state.selectedBlockId === blockId
  return {...state, days, selectedBlockId: selected ? null : state.selectedBlockId}
}

/** Fields of a block edited from the panel, with their storage key on the server. */
export const NUMERIC_FIELDS = {
  duration_minutes: "duration",
  start_bpm: "startBpm",
  target_bpm: "targetBpm",
} as const

export const MAX_NOTES_LENGTH = 2000

export type FieldValidation = {ok: true; value: number | string} | {ok: false; message: string}

/** Characters as the server counts them: Unicode code points, not UTF-16 units. */
export function codePoints(text: string): number {
  return [...text].length
}

/**
 * The same rules as the server (data-model.md `Block`): duration 5–120 in steps of 5,
 * tempos whole numbers 40–240, notes up to 2,000 code points. The server stays the authority.
 */
export function validateField(field: UpdateField, raw: string | number): FieldValidation {
  if (field === "notes") {
    const text = String(raw)
    if (codePoints(text) > MAX_NOTES_LENGTH) return {ok: false, message: t("plan.error.notes_too_long")}
    return {ok: true, value: text}
  }

  const text = String(raw).trim()
  const value = text === "" ? Number.NaN : Number(text)

  if (field === "duration_minutes") {
    const valid = Number.isInteger(value) && value >= 5 && value <= 120 && value % 5 === 0
    return valid ? {ok: true, value} : {ok: false, message: t("exercise.error.duration_invalid")}
  }
  if (!Number.isInteger(value)) return {ok: false, message: t("exercise.error.tempo_whole_number")}
  if (value < 40 || value > 240) return {ok: false, message: t("exercise.error.tempo_range")}
  return {ok: true, value}
}

/** The current value of an editable field of a block. */
export function fieldValue(block: BlockView, field: UpdateField): number | string {
  return field === "notes" ? block.notes : block[NUMERIC_FIELDS[field]]
}

/** Replaces one block with `patch` applied. An unknown id changes nothing. */
export function patchBlock(
  state: PlanState,
  blockId: string,
  patch: Partial<Pick<BlockView, "duration" | "startBpm" | "targetBpm" | "notes" | "tools">>,
): PlanState {
  const day = dayOfBlock(state, blockId)
  if (day === undefined) return state
  const days = {
    ...state.days,
    [day]: state.days[day].map(block => (block.id === blockId ? {...block, ...patch} : block)),
  }
  return {...state, days}
}

/** Sets one editable field of a block locally. */
export function updateField(state: PlanState, blockId: string, field: UpdateField, value: number | string): PlanState {
  return patchBlock(state, blockId, field === "notes" ? {notes: String(value)} : {[NUMERIC_FIELDS[field]]: Number(value)})
}

/** Switches a tool of a block on or off, keeping the order of the other tools. */
export function setBlockTool(state: PlanState, blockId: string, tool: string, on: boolean): PlanState {
  const block = findBlock(state, blockId)
  if (!block) return state
  const others = block.tools.filter(existing => existing !== tool)
  return patchBlock(state, blockId, {tools: on ? [...others, tool] : others})
}

/** The catalog key of why a move cannot be done, or null when it can (FR-010). */
export function moveUnavailableKey(state: PlanState, blockId: string, direction: Direction): string | null {
  const day = dayOfBlock(state, blockId)
  if (day === undefined) return null
  const index = state.days[day].findIndex(block => block.id === blockId)

  switch (direction) {
    case "up":
      return index === 0 ? "plan.block.unavailable.first" : null
    case "down":
      return index === state.days[day].length - 1 ? "plan.block.unavailable.last" : null
    case "prev_day":
      if (day === 1) return "plan.block.unavailable.no_prev_day"
      return state.days[(day - 1) as DayNumber].length >= MAX_BLOCKS_PER_DAY ? "plan.error.day_full" : null
    case "next_day":
      if (day === 7) return "plan.block.unavailable.no_next_day"
      return state.days[(day + 1) as DayNumber].length >= MAX_BLOCKS_PER_DAY ? "plan.error.day_full" : null
  }
}

/**
 * Moves a block one place or one day. Within a day it swaps with the neighbour; to another
 * day it goes to the end. The block stays selected and its (new) day becomes the selected
 * day. An impossible move or an unknown id changes nothing.
 */
export function moveBlock(state: PlanState, blockId: string, direction: Direction): PlanState {
  const day = dayOfBlock(state, blockId)
  if (day === undefined || moveUnavailableKey(state, blockId, direction) !== null) return state
  const blocks = [...state.days[day]]
  const index = blocks.findIndex(block => block.id === blockId)

  if (direction === "up" || direction === "down") {
    const other = direction === "up" ? index - 1 : index + 1
    ;[blocks[index], blocks[other]] = [blocks[other], blocks[index]]
    return {...state, days: {...state.days, [day]: blocks}, selectedDay: day, selectedBlockId: blockId}
  }

  const [block] = blocks.splice(index, 1)
  const destination = (direction === "prev_day" ? day - 1 : day + 1) as DayNumber
  const days = {...state.days, [day]: blocks, [destination]: [...state.days[destination], block]}
  return {...state, days, selectedDay: destination, selectedBlockId: blockId}
}

/** Inserts `copy` just below `sourceId` and selects it. A full day or unknown id changes nothing. */
export function duplicateBlock(state: PlanState, sourceId: string, copy: BlockView): PlanState {
  const day = dayOfBlock(state, sourceId)
  if (day === undefined || state.days[day].length >= MAX_BLOCKS_PER_DAY) return state
  const blocks = [...state.days[day]]
  blocks.splice(blocks.findIndex(block => block.id === sourceId) + 1, 0, copy)
  return {...state, days: {...state.days, [day]: blocks}, selectedDay: day, selectedBlockId: copy.id}
}
