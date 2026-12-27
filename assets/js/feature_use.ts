// Feature-use signals (feature 058, contracts/client-feature-use.md).
//
// `recordFeatureUse(feature)` notes that the signed-in account used an advanced feature today.
// It returns at once and never throws: the fact is stored on the device (one record per owner,
// feature and day) and sent over `POST /metrics/feature-use` in a detached promise, so practice
// never waits on, or notices, the measurement (FR-006). The body is exactly `{feature, date}`.
//
// Offline or failing, the record stays on the device and is sent once, with the day of use
// (FR-007): one sender across tabs (a Web Lock), retries with the practice outbox's backoff,
// nothing shown to the user and nothing registered as a pending source (G9).

import {BACKOFF_SECONDS} from "./plan/sync"
import type {LockLike} from "./practice/outbox"
import {currentOwnerId} from "./session_owner"
import {localDateFor} from "./time_zone"

export type FeatureName =
  | "speed_trainer"
  | "note_reader"
  | "recorder"
  | "backing_audio"
  | "speed_control"
  | "tab_variation_switching"
  | "fretboard_editing"
  | "multiple_active_plans"
  | "older_history"

export const FEATURE_USE_URL = "/metrics/feature-use"
export const DB_NAME = "fretmonk-feature-use"
export const STORE_NAME = "events"
export const LOCK_NAME = "fretmonk-feature-use"
export const REQUEST_TIMEOUT_MS = 10_000
/** A `pending` record older than this many days (device time) is deleted. */
export const PENDING_MAX_AGE_DAYS = 31
/** A `sent` record (kept as a "done today" marker) older than this many days is deleted. */
export const SENT_MAX_AGE_DAYS = 2

/** How a send ended: `sent` (done, even when refused for good), `held` (until the next page) or `retry`. */
export type SendOutcome = "sent" | "held" | "retry"

/** `401`/`403` hold; `5xx`, `408`, `429` and anything unexpected retry; every other `4xx` is final. */
export function outcomeFor(status: number): SendOutcome {
  if (status === 401 || status === 403) return "held"
  if (status === 408 || status === 429 || status >= 500) return "retry"
  return (status >= 200 && status < 300) || (status >= 400 && status < 500) ? "sent" : "retry"
}

function shiftDate(date: string, days: number): string {
  const moment = new Date(`${date}T00:00:00Z`)
  moment.setUTCDate(moment.getUTCDate() + days)
  return moment.toISOString().slice(0, 10)
}

/** One device record (data-model.md § 3). */
export type FeatureUseRecord = {
  /** `owner|feature|date` */
  key: string
  owner: string
  feature: FeatureName
  date: string
  state: "pending" | "sent"
  createdAt: number
}

export interface FeatureUseStore {
  get(key: string): Promise<FeatureUseRecord | undefined>
  put(record: FeatureUseRecord): Promise<void>
  list(): Promise<FeatureUseRecord[]>
  delete(key: string): Promise<void>
}

/** In-memory store: the test double and the fallback when IndexedDB is unavailable. */
export class MemoryFeatureUseStore implements FeatureUseStore {
  private readonly records = new Map<string, FeatureUseRecord>()

  async get(key: string) {
    return this.records.get(key)
  }

  async put(record: FeatureUseRecord) {
    this.records.set(record.key, record)
  }

  async list() {
    return [...this.records.values()]
  }

  async delete(key: string) {
    this.records.delete(key)
  }
}

function request<T>(req: IDBRequest<T>): Promise<T> {
  return new Promise((resolve, reject) => {
    req.onsuccess = () => resolve(req.result)
    req.onerror = () => reject(req.error)
  })
}

/** IndexedDB `fretmonk-feature-use` v1, store `events` keyed by `key`. */
export class IndexedDbFeatureUseStore implements FeatureUseStore {
  private opening: Promise<IDBDatabase> | null = null

  private db(): Promise<IDBDatabase> {
    this.opening ??= new Promise((resolve, reject) => {
      const open = indexedDB.open(DB_NAME, 1)
      open.onupgradeneeded = () => open.result.createObjectStore(STORE_NAME, {keyPath: "key"})
      open.onsuccess = () => resolve(open.result)
      open.onerror = () => reject(open.error)
      open.onblocked = () => reject(new Error("blocked"))
    })
    return this.opening
  }

  private async store(mode: IDBTransactionMode): Promise<IDBObjectStore> {
    return (await this.db()).transaction(STORE_NAME, mode).objectStore(STORE_NAME)
  }

  async get(key: string) {
    return (await request((await this.store("readonly")).get(key))) as FeatureUseRecord | undefined
  }

  async put(record: FeatureUseRecord) {
    await request((await this.store("readwrite")).put(record))
  }

  async list() {
    return (await request((await this.store("readonly")).getAll())) as FeatureUseRecord[]
  }

  async delete(key: string) {
    await request((await this.store("readwrite")).delete(key))
  }
}

export type FeatureUseOptions = {
  store: FeatureUseStore
  /** The signed-in user's id, or `null` when signed out. */
  owner?: () => string | null
  /** The device time zone; `undefined` means the browser's. */
  zone?: () => string | undefined
  now?: () => Date
  fetch?: typeof fetch
  csrfToken?: () => string | null
  timeoutMs?: number
  /** `null` disables the lock: the tab then sends only while visible. */
  locks?: LockLike | null
  visible?: () => boolean
}

function defaultLocks(): LockLike | null {
  const locks = typeof navigator === "undefined" ? undefined : navigator.locks
  return locks ? (locks as unknown as LockLike) : null
}

function defaultCsrfToken(): string | null {
  return document.querySelector("meta[name='csrf-token']")?.getAttribute("content") ?? null
}

export class FeatureUseQueue {
  private readonly store: FeatureUseStore
  private readonly owner: () => string | null
  private readonly zone: () => string | undefined
  private readonly now: () => Date
  private readonly fetchFn: typeof fetch
  private readonly csrfToken: () => string | null
  private readonly timeoutMs: number
  private readonly locks: LockLike | null
  private readonly visible: () => boolean

  // Keys already handled by this page: a burst of calls costs one record and one store read.
  private readonly seen = new Set<string>()
  // Records whose write failed (quota, IndexedDB unavailable): they live for this page only (G8).
  private readonly memory = new Map<string, FeatureUseRecord>()
  private tail: Promise<unknown> = Promise.resolve()
  private flushing = false
  private reflush = false
  private retryRequested = false
  private held = false
  private failures = 0
  private backoffTimer: ReturnType<typeof setTimeout> | null = null
  private listening = false

  constructor(options: FeatureUseOptions) {
    this.store = options.store
    this.owner = options.owner ?? (() => currentOwnerId())
    this.zone = options.zone ?? (() => undefined)
    this.now = options.now ?? (() => new Date())
    this.fetchFn = options.fetch ?? ((...args) => fetch(...args))
    this.csrfToken = options.csrfToken ?? defaultCsrfToken
    this.timeoutMs = options.timeoutMs ?? REQUEST_TIMEOUT_MS
    this.locks = options.locks === undefined ? defaultLocks() : options.locks
    this.visible = options.visible ?? (() => typeof document === "undefined" || document.visibilityState === "visible")
  }

  /** Synchronous and never throwing: owner and date are fixed now, all I/O is detached (G1-G4). */
  record(feature: FeatureName): void {
    try {
      const owner = this.owner()
      if (!owner) return

      const moment = this.now()
      const date = localDateFor(moment, this.zone()).date
      const key = `${owner}|${feature}|${date}`
      if (this.seen.has(key)) return
      this.seen.add(key)

      void this.serial(async () => {
        if (this.memory.has(key) || (await this.store.get(key))) return
        await this.write({key, owner, feature, date, state: "pending", createdAt: moment.getTime()})
      })
        .then(() => this.flush())
        .catch(() => undefined)
    } catch {
      // Measuring must never reach the caller.
    }
  }

  /**
   * Once per page: forgets what must not be sent (another owner's records, or all when signed
   * out; stale ones), listens for the browser coming back, and sends what waits. Never rejects.
   */
  async start(): Promise<void> {
    try {
      this.listen()
      await this.serial(() => this.tidy())
      await this.retryNow()
    } catch {
      // Nothing to report: the records stay for the next page.
    }
  }

  /** Stops the listeners and the retry timer (page teardown, tests). */
  stop(): void {
    this.clearBackoff()
    if (!this.listening || typeof window === "undefined") return
    this.listening = false
    window.removeEventListener("online", this.onOnline)
    document.removeEventListener("visibilitychange", this.onVisibility)
  }

  /** Deletes every record of `ownerId` (the account was deleted). Never rejects. */
  async discard(ownerId: string): Promise<void> {
    try {
      for (const key of [...this.seen]) if (key.startsWith(`${ownerId}|`)) this.seen.delete(key)
      await this.serial(async () => {
        for (const record of await this.all()) if (record.owner === ownerId) await this.remove(record.key)
      })
    } catch {
      // Best effort: the account is already gone.
    }
  }

  /** Retries now: a page loaded, the browser came back online or the tab became visible. */
  async retryNow(): Promise<void> {
    this.clearBackoff()
    if (this.flushing) this.retryRequested = true
    await this.flush()
  }

  private listen(): void {
    if (this.listening || typeof window === "undefined") return
    this.listening = true
    window.addEventListener("online", this.onOnline)
    document.addEventListener("visibilitychange", this.onVisibility)
  }

  private readonly onOnline = () => void this.retryNow().catch(() => undefined)

  private readonly onVisibility = () => {
    if (this.visible()) void this.retryNow().catch(() => undefined)
  }

  // Wrong-owner and stale records go (FR-018); `pending` ones outlive the `sent` markers.
  private async tidy(): Promise<void> {
    const owner = this.owner()
    const today = localDateFor(this.now(), this.zone()).date
    const pendingCutoff = shiftDate(today, -PENDING_MAX_AGE_DAYS)
    const sentCutoff = shiftDate(today, -SENT_MAX_AGE_DAYS)

    for (const record of await this.all()) {
      const cutoff = record.state === "pending" ? pendingCutoff : sentCutoff
      if (!owner || record.owner !== owner || record.date < cutoff) await this.remove(record.key)
    }
  }

  /** One request at a time, oldest first, only the signed-in owner's records, by one tab. */
  private async flush(): Promise<void> {
    if (this.flushing) {
      this.reflush = true
      return
    }
    if (this.held || this.backoffTimer || !this.owner()) return
    if (!this.locks && !this.visible()) return

    this.flushing = true
    try {
      do {
        this.reflush = false
        await (this.locks ? this.locks.request(LOCK_NAME, () => this.drain()) : this.drain())
        if (this.retryRequested) {
          // A retry asked for during a send that then failed must not be swallowed by its backoff.
          this.retryRequested = false
          this.clearBackoff()
          this.reflush = true
        }
      } while (this.reflush && !this.held && !this.backoffTimer)
    } finally {
      this.flushing = false
    }
  }

  private async drain(): Promise<void> {
    for (;;) {
      const owner = this.owner()
      if (!owner || this.held) return

      const next = (await this.all())
        .filter(r => r.owner === owner && r.state === "pending")
        .sort((a, b) => a.createdAt - b.createdAt)[0]
      if (!next) return

      switch (await this.send(next)) {
        case "sent":
          this.failures = 0
          await this.serial(() => this.write({...next, state: "sent"}))
          break
        case "held":
          // `401`/`403`: nothing more until a page loads under the same owner.
          this.held = true
          return
        case "retry":
          this.failures += 1
          this.scheduleRetry()
          return
      }
    }
  }

  private scheduleRetry(): void {
    this.clearBackoff()
    const seconds = BACKOFF_SECONDS[Math.min(this.failures, BACKOFF_SECONDS.length) - 1]
    this.backoffTimer = setTimeout(() => {
      this.backoffTimer = null
      void this.flush().catch(() => undefined)
    }, seconds * 1000)
  }

  private clearBackoff(): void {
    if (this.backoffTimer) clearTimeout(this.backoffTimer)
    this.backoffTimer = null
  }

  private async send(record: FeatureUseRecord): Promise<SendOutcome> {
    const controller = new AbortController()
    const timer = setTimeout(() => controller.abort(), this.timeoutMs)
    try {
      const headers: Record<string, string> = {"content-type": "application/json", accept: "application/json"}
      const token = this.csrfToken()
      if (token) headers["x-csrf-token"] = token

      const response = await this.fetchFn(FEATURE_USE_URL, {
        method: "POST",
        headers,
        body: JSON.stringify({feature: record.feature, date: record.date}),
        credentials: "same-origin",
        signal: controller.signal,
      })
      return outcomeFor(response.status)
    } catch {
      return "retry"
    } finally {
      clearTimeout(timer)
    }
  }

  // The device store, with this page's in-memory records laid over it (G8).
  private async all(): Promise<FeatureUseRecord[]> {
    let stored: FeatureUseRecord[] = []
    try {
      stored = await this.store.list()
    } catch {
      // IndexedDB unavailable: only this page's memory is left.
    }
    const records = new Map(stored.map(r => [r.key, r]))
    for (const [key, record] of this.memory) records.set(key, record)
    return [...records.values()]
  }

  private async write(record: FeatureUseRecord): Promise<void> {
    try {
      await this.store.put(record)
      this.memory.delete(record.key)
    } catch {
      // Quota or no IndexedDB: kept for this page, silently.
      this.memory.set(record.key, record)
    }
  }

  private async remove(key: string): Promise<void> {
    this.memory.delete(key)
    try {
      await this.store.delete(key)
    } catch {
      // Nothing to do: pruning is retried on the next page.
    }
  }

  // Store mutations run one after another, so a burst never interleaves its reads and writes.
  private serial<T>(task: () => Promise<T>): Promise<T> {
    const result = this.tail.then(task, task)
    this.tail = result.catch(() => undefined)
    return result
  }
}

let instance: FeatureUseQueue | null = null

function defaultStore(): FeatureUseStore {
  return typeof indexedDB === "undefined" ? new MemoryFeatureUseStore() : new IndexedDbFeatureUseStore()
}

function queue(): FeatureUseQueue {
  instance ??= new FeatureUseQueue({store: defaultStore()})
  return instance
}

/** Fire and forget. Never throws, never returns a promise, never touches the DOM. */
export function recordFeatureUse(feature: FeatureName): void {
  try {
    queue().record(feature)
  } catch {
    // Measuring must never reach the caller.
  }
}

/** Called once per page from app.ts: prunes, drops other owners' records, sends what waits. */
export function startFeatureUse(): void {
  try {
    void queue().start()
  } catch {
    // Measuring must never reach the page.
  }
}

/** Called by `discardOwnerData` when the account was deleted: removes the owner's device records. */
export async function discardFeatureUse(ownerId: string): Promise<void> {
  await queue().discard(ownerId)
}

/** Test seam: forgets the page's queue. */
export function resetFeatureUse(): void {
  instance?.stop()
  instance = null
}
