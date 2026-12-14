// Device storage of the recorder (contracts/client-storage.md; research R-06, R-11): the kept
// recordings, in their own IndexedDB database. It never touches `guitar-ritual` (the practice
// store and outbox), so account deletion leaves recordings on the device, and it imports neither
// `store.ts` nor `outbox.ts`. Nothing here reaches the server.

export type RecordingRecord = {
  id: string
  owner_id: string
  exercise_id: string
  /** Epoch ms when the recording started. */
  recorded_at: number
  duration_ms: number
  mime_type: string
  audio: Blob
}

export type StoreFailure = "no_space" | "save_failed"

export interface RecordingStore {
  /** Newest first; `[]` on a read failure. */
  list(ownerId: string, exerciseId: string): Promise<RecordingRecord[]>
  /** Rejects with `{failure: StoreFailure}`. */
  add(record: RecordingRecord): Promise<void>
  remove(id: string): Promise<void>
}

export const DB_NAME = "fretmonk-recordings"
export const DB_VERSION = 1
export const STORE = "recordings"
export const INDEX = "by_owner_exercise"

const newestFirst = (a: RecordingRecord, b: RecordingRecord): number => b.recorded_at - a.recorded_at

function isQuota(error: unknown): boolean {
  return typeof error === "object" && error !== null && (error as {name?: unknown}).name === "QuotaExceededError"
}

const failure = (error: unknown): {failure: StoreFailure} => ({failure: isQuota(error) ? "no_space" : "save_failed"})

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

/** IndexedDB database `fretmonk-recordings` v1 with the `recordings` store. */
export class IdbRecordingStore implements RecordingStore {
  private constructor(private readonly db: IDBDatabase) {}

  static open(factory: IDBFactory): Promise<IdbRecordingStore> {
    return new Promise((resolve, reject) => {
      const req = factory.open(DB_NAME, DB_VERSION)
      req.onupgradeneeded = () => {
        const db = req.result
        if (!db.objectStoreNames.contains(STORE)) {
          const store = db.createObjectStore(STORE, {keyPath: "id"})
          store.createIndex(INDEX, ["owner_id", "exercise_id"])
        }
      }
      req.onsuccess = () => resolve(new IdbRecordingStore(req.result))
      req.onerror = () => reject(req.error)
      req.onblocked = () => reject(new Error("indexeddb blocked"))
    })
  }

  async list(ownerId: string, exerciseId: string): Promise<RecordingRecord[]> {
    try {
      const tx = this.db.transaction(STORE, "readonly")
      const all = (await request(tx.objectStore(STORE).index(INDEX).getAll([ownerId, exerciseId]))) as RecordingRecord[]
      return all.sort(newestFirst)
    } catch {
      return []
    }
  }

  async add(record: RecordingRecord): Promise<void> {
    try {
      const tx = this.db.transaction(STORE, "readwrite")
      const finished = done(tx)
      tx.objectStore(STORE).add(record)
      await finished
    } catch (error) {
      throw failure(error)
    }
  }

  async remove(id: string): Promise<void> {
    const tx = this.db.transaction(STORE, "readwrite")
    const finished = done(tx)
    tx.objectStore(STORE).delete(id)
    await finished
  }
}

/** In-memory store: the test double. `failNext` makes the next `add` reject once. */
export class MemoryRecordingStore implements RecordingStore {
  failNext?: StoreFailure
  private records = new Map<string, RecordingRecord>()

  async list(ownerId: string, exerciseId: string): Promise<RecordingRecord[]> {
    return [...this.records.values()]
      .filter(record => record.owner_id === ownerId && record.exercise_id === exerciseId)
      .sort(newestFirst)
  }

  async add(record: RecordingRecord): Promise<void> {
    if (this.failNext) {
      const next = this.failNext
      this.failNext = undefined
      throw {failure: next}
    }
    this.records.set(record.id, record)
  }

  async remove(id: string): Promise<void> {
    this.records.delete(id)
  }
}

let shared: Promise<RecordingStore | null> | null = null

/** The process-wide store, opened once and lazily; `null` when IndexedDB is missing or refused. */
export function recordingStore(): Promise<RecordingStore | null> {
  shared ??= (async () => {
    if (typeof indexedDB === "undefined") return null
    try {
      return await IdbRecordingStore.open(indexedDB)
    } catch {
      return null
    }
  })()
  return shared
}

/** Test seam: replaces the shared store (`null` clears it so the next call reopens). */
export function setRecordingStore(store: RecordingStore | null): void {
  shared = store ? Promise.resolve(store) : null
}
