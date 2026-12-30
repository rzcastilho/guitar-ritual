// Device storage for the practice session (data-model.md § 4): the local mirror of the day's
// state and the outbox of facts not yet confirmed by the server. IndexedDB when available,
// memory otherwise (private mode, quota), so the session still works and still sends facts
// while connected.

import type {KeptWeek} from "./kept_week"
import type {StreakSnapshot} from "./streak"

export type BlockEntry = {remaining_ms: number; completed: boolean}

export type FactState = {
  focus_block_id: string | null
  blocks: Record<string, BlockEntry>
  saved_at: string
}

export type FactKind =
  | "day_state"
  | "block_completed"
  | "block_restarted"
  | "session_completed"
  | "tempo_logged"
  | "tempo_deleted"

/** The `entry` of a tempo fact (008 data-model.md § 3). */
export type TempoEntryPayload = {
  id: string
  exercise_id: string | null
  exercise_name: string
  bpm: number
  /** ISO-8601 with the device's offset. */
  logged_at: string
}

/** A pending fact as sent to the server (data-model.md § 5). */
export type Fact = {
  id: string
  kind: FactKind
  date: string
  weekday: number
  plan_id: string | null
  state?: FactState
  block_id?: string
  session_id?: string
  blocks?: {block_id: string; duration_minutes: number}[]
  entry?: TempoEntryPayload
}

/** The local mirror of one day's state; `running_since` is set while a timer runs. */
export type DayStateRecord = {
  owner_id: string
  date: string
  weekday: number
  plan_id: string | null
  focus_block_id: string | null
  blocks: Record<string, BlockEntry>
  counted_block_ids: string[]
  saved_at: string
  running_since: number | null
  checkpoint_at: number | null
}

/** A device bookkeeping record (data-model.md § 2): `sign_out_owed` is `{owner_id, at}` under `name`. */
export type DeviceRecord = {name: string; owner_id: string; at: string}

/** An outbox row. `seq` is the auto-increment key and the send order. */
export type OutboxRecord = {
  seq?: number
  owner_id: string
  attempts: number
  created_at: number
  fact: Fact
}

export interface PracticeStore {
  /** False when running on the in-memory fallback. */
  readonly persistent: boolean
  getDayState(ownerId: string, date: string, weekday: number): Promise<DayStateRecord | undefined>
  putDayState(record: DayStateRecord): Promise<void>
  /** Deletes every mirrored day state whose date is not `date` (a new day starts clean). */
  deleteOtherDates(date: string): Promise<void>
  /** Appends a fact; returns its `seq`. */
  addFact(record: Omit<OutboxRecord, "seq">): Promise<number>
  /** All pending facts in send order. */
  listFacts(): Promise<OutboxRecord[]>
  putFact(record: OutboxRecord & {seq: number}): Promise<void>
  removeFact(seq: number): Promise<void>
  /** The last streak snapshot the server sent for `ownerId` (062). */
  getStreak(ownerId: string): Promise<StreakSnapshot | null>
  putStreak(ownerId: string, snapshot: StreakSnapshot): Promise<void>
  /** The kept week of `ownerId` (data-model.md § 1), if any. */
  getKeptWeek(ownerId: string): Promise<KeptWeek | undefined>
  /** Replaces the kept week of `week.owner_id`. */
  putKeptWeek(week: KeptWeek): Promise<void>
  /** Deletes every kept week whose owner is not `ownerId` (another account signed in, FR-020). */
  deleteOtherKeptWeeks(ownerId: string): Promise<void>
  getDevice(name: string): Promise<DeviceRecord | undefined>
  putDevice(record: DeviceRecord): Promise<void>
  deleteDevice(name: string): Promise<void>
  /** Releases the connection of a store opened for one short use (the service worker). */
  close?(): void
  /**
   * Removes every day state, queued fact, streak snapshot, kept week and device record of
   * `ownerId`; other owners' records stay.
   */
  removeOwner(ownerId: string): Promise<void>
}

// Kept as "guitar-ritual": queued facts and day states written before the Fretmonk rename stay
// readable; moving them would risk losing or duplicating facts (constitution Principle I).
export const DB_NAME = "guitar-ritual"
export const DB_VERSION = 3
const DAY_STATES = "day_states"
const OUTBOX = "outbox"
const STREAKS = "streaks"
const KEPT_WEEKS = "kept_weeks"
const DEVICE = "device"

/** Marker `name` in the `device` store while a sign-out waits for a connection (FR-019). */
export const SIGN_OUT_OWED = "sign_out_owed"

/** The key of a day state: `owner|date|weekday`. */
export function dayStateKey(ownerId: string, date: string, weekday: number): string {
  return `${ownerId}|${date}|${weekday}`
}

/** Plain in-memory store: the fallback, and the test double. */
export class MemoryStore implements PracticeStore {
  readonly persistent = false
  private states = new Map<string, DayStateRecord>()
  private facts = new Map<number, OutboxRecord & {seq: number}>()
  private streaks = new Map<string, StreakSnapshot>()
  private keptWeeks = new Map<string, KeptWeek>()
  private device = new Map<string, DeviceRecord>()
  private nextSeq = 1

  async getDayState(ownerId: string, date: string, weekday: number) {
    const found = this.states.get(dayStateKey(ownerId, date, weekday))
    return found && structuredClone(found)
  }

  async putDayState(record: DayStateRecord) {
    this.states.set(dayStateKey(record.owner_id, record.date, record.weekday), structuredClone(record))
  }

  async deleteOtherDates(date: string) {
    for (const [key, record] of this.states) if (record.date !== date) this.states.delete(key)
  }

  async addFact(record: Omit<OutboxRecord, "seq">) {
    const seq = this.nextSeq++
    this.facts.set(seq, structuredClone({...record, seq}))
    return seq
  }

  async listFacts() {
    return [...this.facts.values()].sort((a, b) => a.seq - b.seq).map(r => structuredClone(r))
  }

  async putFact(record: OutboxRecord & {seq: number}) {
    this.facts.set(record.seq, structuredClone(record))
  }

  async removeFact(seq: number) {
    this.facts.delete(seq)
  }

  async getStreak(ownerId: string) {
    const found = this.streaks.get(ownerId)
    return found ? structuredClone(found) : null
  }

  async putStreak(ownerId: string, snapshot: StreakSnapshot) {
    this.streaks.set(ownerId, structuredClone(snapshot))
  }

  async getKeptWeek(ownerId: string) {
    const found = this.keptWeeks.get(ownerId)
    return found && structuredClone(found)
  }

  async putKeptWeek(week: KeptWeek) {
    this.keptWeeks.set(week.owner_id, structuredClone(week))
  }

  async deleteOtherKeptWeeks(ownerId: string) {
    for (const key of this.keptWeeks.keys()) if (key !== ownerId) this.keptWeeks.delete(key)
  }

  async getDevice(name: string) {
    const found = this.device.get(name)
    return found && structuredClone(found)
  }

  async putDevice(record: DeviceRecord) {
    this.device.set(record.name, structuredClone(record))
  }

  async deleteDevice(name: string) {
    this.device.delete(name)
  }

  async removeOwner(ownerId: string) {
    this.streaks.delete(ownerId)
    this.keptWeeks.delete(ownerId)
    for (const [name, record] of this.device) if (record.owner_id === ownerId) this.device.delete(name)
    for (const [key, record] of this.states) if (record.owner_id === ownerId) this.states.delete(key)
    for (const [seq, record] of this.facts) if (record.owner_id === ownerId) this.facts.delete(seq)
  }
}

function request<T>(req: IDBRequest<T>): Promise<T> {
  return new Promise((resolve, reject) => {
    req.onsuccess = () => resolve(req.result)
    req.onerror = () => reject(req.error)
  })
}

function done(tx: IDBTransaction): Promise<void> {
  return new Promise((resolve, reject) => {
    tx.oncomplete = () => resolve()
    tx.onerror = () => reject(tx.error)
    tx.onabort = () => reject(tx.error)
  })
}

/** IndexedDB database `guitar-ritual` v3: `day_states`, `outbox`, `streaks`, `kept_weeks` and `device` stores. */
export class IdbStore implements PracticeStore {
  readonly persistent = true

  private constructor(private readonly db: IDBDatabase) {}

  close() {
    this.db.close()
  }

  static open(factory: IDBFactory): Promise<IdbStore> {
    return new Promise((resolve, reject) => {
      const req = factory.open(DB_NAME, DB_VERSION)
      req.onupgradeneeded = () => {
        const db = req.result
        if (!db.objectStoreNames.contains(DAY_STATES)) db.createObjectStore(DAY_STATES)
        if (!db.objectStoreNames.contains(OUTBOX)) {
          db.createObjectStore(OUTBOX, {keyPath: "seq", autoIncrement: true})
        }
        if (!db.objectStoreNames.contains(STREAKS)) db.createObjectStore(STREAKS)
        if (!db.objectStoreNames.contains(KEPT_WEEKS)) db.createObjectStore(KEPT_WEEKS)
        if (!db.objectStoreNames.contains(DEVICE)) db.createObjectStore(DEVICE)
      }
      req.onsuccess = () => resolve(new IdbStore(req.result))
      req.onerror = () => reject(req.error)
      req.onblocked = () => reject(new Error("indexeddb blocked"))
    })
  }

  async getDayState(ownerId: string, date: string, weekday: number) {
    const tx = this.db.transaction(DAY_STATES, "readonly")
    return (await request(tx.objectStore(DAY_STATES).get(dayStateKey(ownerId, date, weekday)))) as
      | DayStateRecord
      | undefined
  }

  async putDayState(record: DayStateRecord) {
    const tx = this.db.transaction(DAY_STATES, "readwrite")
    tx.objectStore(DAY_STATES).put(record, dayStateKey(record.owner_id, record.date, record.weekday))
    await done(tx)
  }

  async deleteOtherDates(date: string) {
    const tx = this.db.transaction(DAY_STATES, "readwrite")
    const store = tx.objectStore(DAY_STATES)
    const cursor = store.openCursor()
    cursor.onsuccess = () => {
      const current = cursor.result
      if (!current) return
      if ((current.value as DayStateRecord).date !== date) current.delete()
      current.continue()
    }
    await done(tx)
  }

  async addFact(record: Omit<OutboxRecord, "seq">) {
    const tx = this.db.transaction(OUTBOX, "readwrite")
    const seq = (await request(tx.objectStore(OUTBOX).add(record))) as number
    await done(tx)
    return seq
  }

  async listFacts() {
    const tx = this.db.transaction(OUTBOX, "readonly")
    const all = (await request(tx.objectStore(OUTBOX).getAll())) as (OutboxRecord & {seq: number})[]
    return all.sort((a, b) => a.seq - b.seq)
  }

  async putFact(record: OutboxRecord & {seq: number}) {
    const tx = this.db.transaction(OUTBOX, "readwrite")
    tx.objectStore(OUTBOX).put(record)
    await done(tx)
  }

  async removeFact(seq: number) {
    const tx = this.db.transaction(OUTBOX, "readwrite")
    tx.objectStore(OUTBOX).delete(seq)
    await done(tx)
  }

  async getStreak(ownerId: string) {
    const tx = this.db.transaction(STREAKS, "readonly")
    return ((await request(tx.objectStore(STREAKS).get(ownerId))) as StreakSnapshot | undefined) ?? null
  }

  async putStreak(ownerId: string, snapshot: StreakSnapshot) {
    const tx = this.db.transaction(STREAKS, "readwrite")
    tx.objectStore(STREAKS).put(snapshot, ownerId)
    await done(tx)
  }

  async getKeptWeek(ownerId: string) {
    const tx = this.db.transaction(KEPT_WEEKS, "readonly")
    return (await request(tx.objectStore(KEPT_WEEKS).get(ownerId))) as KeptWeek | undefined
  }

  async putKeptWeek(week: KeptWeek) {
    const tx = this.db.transaction(KEPT_WEEKS, "readwrite")
    tx.objectStore(KEPT_WEEKS).put(week, week.owner_id)
    await done(tx)
  }

  async deleteOtherKeptWeeks(ownerId: string) {
    const tx = this.db.transaction(KEPT_WEEKS, "readwrite")
    const cursor = tx.objectStore(KEPT_WEEKS).openCursor()
    cursor.onsuccess = () => {
      const current = cursor.result
      if (!current) return
      if ((current.value as KeptWeek).owner_id !== ownerId) current.delete()
      current.continue()
    }
    await done(tx)
  }

  async getDevice(name: string) {
    const tx = this.db.transaction(DEVICE, "readonly")
    return (await request(tx.objectStore(DEVICE).get(name))) as DeviceRecord | undefined
  }

  async putDevice(record: DeviceRecord) {
    const tx = this.db.transaction(DEVICE, "readwrite")
    tx.objectStore(DEVICE).put(record, record.name)
    await done(tx)
  }

  async deleteDevice(name: string) {
    const tx = this.db.transaction(DEVICE, "readwrite")
    tx.objectStore(DEVICE).delete(name)
    await done(tx)
  }

  async removeOwner(ownerId: string) {
    const tx = this.db.transaction([DAY_STATES, OUTBOX, STREAKS, KEPT_WEEKS, DEVICE], "readwrite")
    tx.objectStore(STREAKS).delete(ownerId)
    tx.objectStore(KEPT_WEEKS).delete(ownerId)
    for (const name of [DAY_STATES, OUTBOX, DEVICE]) {
      const cursor = tx.objectStore(name).openCursor()
      cursor.onsuccess = () => {
        const current = cursor.result
        if (!current) return
        if ((current.value as {owner_id?: string}).owner_id === ownerId) current.delete()
        current.continue()
      }
    }
    await done(tx)
  }
}

export type OpenedStore = {store: PracticeStore; unavailable: boolean}

/**
 * Opens IndexedDB, or falls back to memory when it is missing or refuses (private mode,
 * quota). `unavailable` is true only on the fallback, so the caller can show the
 * "cannot store on this device" notice once.
 */
export async function openStore(
  factory: IDBFactory | undefined = typeof indexedDB === "undefined" ? undefined : indexedDB,
): Promise<OpenedStore> {
  if (!factory) return {store: new MemoryStore(), unavailable: true}
  try {
    return {store: await IdbStore.open(factory), unavailable: false}
  } catch {
    return {store: new MemoryStore(), unavailable: true}
  }
}

let shared: Promise<OpenedStore> | null = null
let noticeShown = false

/** The process-wide store, opened once and shared by the engine and the outbox. */
export function sharedStore(): Promise<OpenedStore> {
  shared ??= openStore()
  return shared
}

/** True exactly once when the store fell back to memory: show the notice then. */
export async function takeUnavailableNotice(): Promise<boolean> {
  const {unavailable} = await sharedStore()
  if (!unavailable || noticeShown) return false
  noticeShown = true
  return true
}

/** Test seam: replaces the shared store. */
export function setSharedStore(opened: OpenedStore | null): void {
  shared = opened ? Promise.resolve(opened) : null
  noticeShown = false
}
