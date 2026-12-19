// The device's view of the clean tempo log (data-model.md § 4, R-12, R-13): the open screen's
// entries from the `load` reply merged with the facts still in the outbox, the opening tempo
// of a block, and the double-tap guard of the log button. Pure: no DOM, no network.

import {localDateFor} from "../time_zone"
import type {ServerTempoEntry} from "./session"
import type {Fact} from "./store"

export type TempoEntry = {
  id: string
  exercise_id: string | null
  exercise_name: string
  bpm: number
  logged_at: string
  pending: boolean
  /** Insertion order on this device; breaks ties between entries logged in the same instant. */
  local_seq: number
}

export type NewTempoEntry = Omit<TempoEntry, "local_seq" | "pending">

const MIN_BPM = 40
const MAX_BPM = 240

export class TempoLog {
  private entries = new Map<string, TempoEntry>()
  private seq = 0

  /**
   * The server's entries plus the outbox's `tempo_*` facts of the current owner, in queue
   * order: a pending log adds its entry (marked pending), a pending delete removes it.
   */
  static from(serverEntries: ServerTempoEntry[], pendingFacts: Fact[]): TempoLog {
    const log = new TempoLog()
    for (const entry of serverEntries) log.insert(entry, false)

    for (const fact of pendingFacts) {
      const entry = fact.entry
      if (!entry) continue
      if (fact.kind === "tempo_logged") {
        const known = log.entries.get(entry.id)
        if (known) known.pending = true
        else log.insert(entry, true)
      } else if (fact.kind === "tempo_deleted") {
        log.entries.delete(entry.id)
      }
    }
    return log
  }

  /** Entries of `exerciseId`, oldest to newest (FR-017). */
  history(exerciseId: string): TempoEntry[] {
    return this.sorted(this.all().filter(entry => entry.exercise_id === exerciseId))
  }

  /** The newest entry of `exerciseId`, whatever its value (FR-010). */
  last(exerciseId: string): TempoEntry | null {
    return this.history(exerciseId).at(-1) ?? null
  }

  /** Entries of any exercise whose local date in `zone` is `date`, oldest first (FR-020). */
  ofDay(date: string, zone?: string): TempoEntry[] {
    return this.sorted(this.all().filter(entry => localDateFor(new Date(entry.logged_at), zone).date === date))
  }

  /** Adds an entry logged on this device; it is pending until the outbox confirms it. */
  add(entry: NewTempoEntry): TempoEntry {
    return this.insert(entry, true)
  }

  /** Removes an entry; `null` when unknown. */
  remove(id: string): TempoEntry | null {
    const found = this.entries.get(id) ?? null
    this.entries.delete(id)
    return found
  }

  /** Marks exactly the entries in `ids` as pending (the outbox's `pendingEntryIds()`). */
  setPending(ids: Set<string>): void {
    for (const entry of this.entries.values()) entry.pending = ids.has(entry.id)
  }

  private insert(entry: NewTempoEntry, pending: boolean): TempoEntry {
    const stored: TempoEntry = {
      id: entry.id,
      exercise_id: entry.exercise_id,
      exercise_name: entry.exercise_name,
      bpm: entry.bpm,
      logged_at: entry.logged_at,
      pending,
      local_seq: (this.seq += 1),
    }
    this.entries.set(stored.id, stored)
    return stored
  }

  private all(): TempoEntry[] {
    return [...this.entries.values()]
  }

  private sorted(entries: TempoEntry[]): TempoEntry[] {
    return entries.sort((a, b) => Date.parse(a.logged_at) - Date.parse(b.logged_at) || a.local_seq - b.local_seq)
  }
}

export type Opening = {
  bpm: number
  origin: "last" | "start" | "variation"
  /** Local date of the last entry (`YYYY-MM-DD`), when `origin` is `"last"`. */
  date?: string
  target: number
}

/**
 * The tempo a block starts at (FR-010): the exercise's last clean tempo as logged, even above
 * the target, else the block's starting tempo.
 */
export function openingTempo(
  block: {exercise_id: string | null; start_bpm: number; target_bpm: number},
  log: TempoLog,
  zone?: string,
): Opening {
  const last = block.exercise_id ? log.last(block.exercise_id) : null
  if (!last) return {bpm: clamp(block.start_bpm), origin: "start", target: block.target_bpm}
  return {
    bpm: clamp(last.bpm),
    origin: "last",
    date: localDateFor(new Date(last.logged_at), zone).date,
    target: block.target_bpm,
  }
}

function clamp(bpm: number): number {
  return Math.min(Math.max(Math.round(bpm), MIN_BPM), MAX_BPM)
}

/** Accepts a log press only 1000 ms after the previously accepted one (FR-019). */
export class LogGuard {
  static readonly WINDOW_MS = 1000
  private lastAcceptedAt: number | null = null

  constructor(private readonly now: () => number = () => performance.now()) {}

  accept(): boolean {
    const now = this.now()
    if (this.lastAcceptedAt !== null && now - this.lastAcceptedAt < LogGuard.WINDOW_MS) return false
    this.lastAcceptedAt = now
    return true
  }
}
