// The device outbox of practice facts (contracts/practice-protocol.md § 3, R-08, R-14).
//
// Facts are appended in the order they are produced and sent one at a time, in order, over
// `POST /practice/facts` from any signed-in page, by a single sender across tabs (a Web
// Lock). A fact is removed only after the server answered `200` or `422`.

import {BACKOFF_SECONDS} from "../plan/sync"
import {pendingChanged, registerPendingSource} from "../states/connection"
import {currentOwnerId, shellCsrfToken} from "../session_owner"
import {sharedStore, type Fact, type OutboxRecord, type PracticeStore} from "./store"

export const FACTS_URL = "/practice/facts"
export const LOCK_NAME = "fretmonk-outbox"
export const REQUEST_TIMEOUT_MS = 10_000

export type OutboxEvent =
  | {type: "change"; pending: number; ownerPending: number; held: boolean}
  /** Refused for good (`422`): dropped, never resent. */
  | {type: "rejected"; fact: Fact}
  /** A fact goes on the wire (observation only). */
  | {type: "sending"; fact: Fact}
  /** How a send ended (observation only). */
  | {type: "outcome"; fact: Fact; outcome: Outcome}

/** What `withdraw` did: dropped the unsent log, or queued a `tempo_deleted`. */
export type WithdrawResult = "withdrawn" | "queued_delete"

export type LockLike = {
  request<T>(name: string, callback: () => Promise<T>): Promise<T>
}

export type OutboxOptions = {
  store: PracticeStore
  /** The signed-in user's id, or `null` when signed out. */
  ownerId?: () => string | null
  csrfToken?: () => string | null
  fetch?: typeof fetch
  /** `null` disables the lock: the tab then sends only while visible. */
  locks?: LockLike | null
  visible?: () => boolean
  /** Whether the browser says there is a connection; no request is made while it says there is none. */
  online?: () => boolean
  now?: () => number
  timeoutMs?: number
}

export type Outcome = "sent" | "dropped" | "held" | "retry"

function defaultLocks(): LockLike | null {
  const locks = typeof navigator === "undefined" ? undefined : navigator.locks
  return locks ? (locks as unknown as LockLike) : null
}

// A page has the token in its meta tag; the offline shell has none and uses the one stored with
// the owner's kept week (065, R-06). A refused token (`403`) holds the facts like a `401`.
function defaultCsrfToken(): string | null {
  return document.querySelector("meta[name='csrf-token']")?.getAttribute("content") ?? shellCsrfToken()
}

export class Outbox {
  private readonly store: PracticeStore
  private readonly ownerId: () => string | null
  private readonly csrfToken: () => string | null
  private readonly fetchFn: typeof fetch
  private readonly locks: LockLike | null
  private readonly visible: () => boolean
  private readonly online: () => boolean
  private readonly now: () => number
  private readonly timeoutMs: number

  private listeners = new Set<(event: OutboxEvent) => void>()
  private pending = 0
  private ownerPending = 0
  private entryIds = new Set<string>()
  private held = false
  private running = false
  private rerun = false
  private failures = 0
  private inflightSeq: number | null = null
  private backoffTimer: ReturnType<typeof setTimeout> | null = null
  // A retry asked for while a send was in flight: that send may still fail and schedule a
  // backoff, which must not swallow the retry.
  private retryRequested = false
  private tail: Promise<unknown> = Promise.resolve()
  private started = false

  constructor(options: OutboxOptions) {
    this.store = options.store
    this.ownerId = options.ownerId ?? (() => currentOwnerId())
    this.csrfToken = options.csrfToken ?? defaultCsrfToken
    this.fetchFn = options.fetch ?? ((...args) => fetch(...args))
    this.locks = options.locks === undefined ? defaultLocks() : options.locks
    this.visible = options.visible ?? (() => document.visibilityState === "visible")
    this.online = options.online ?? (() => typeof navigator === "undefined" || navigator.onLine !== false)
    this.now = options.now ?? Date.now
    this.timeoutMs = options.timeoutMs ?? REQUEST_TIMEOUT_MS
  }

  /** True while any fact (of any owner) has not been confirmed. */
  hasPending(): boolean {
    return this.pending > 0
  }

  /** Facts of the signed-in owner still waiting (what the offline banner counts). */
  ownerPendingCount(): number {
    return this.ownerPending
  }

  /** True while sending is paused by `401`/`403` until the next page load. */
  isHeld(): boolean {
    return this.held
  }

  /**
   * Entry ids referenced by tempo facts still queued for the signed-in owner; refreshed
   * before every `change` event (drives the "pending" markers).
   */
  pendingEntryIds(): Set<string> {
    return new Set(this.entryIds)
  }

  subscribe(listener: (event: OutboxEvent) => void): () => void {
    this.listeners.add(listener)
    return () => this.listeners.delete(listener)
  }

  /** Loads the stored queue, wires the browser events and sends what is waiting. */
  async start(): Promise<void> {
    if (!this.started) {
      this.started = true
      window.addEventListener("online", this.onOnline)
      document.addEventListener("visibilitychange", this.onVisibility)
      window.addEventListener("beforeunload", this.onBeforeUnload)
    }
    // A new page load retries even after `401`/`403`.
    this.held = false
    await this.refresh()
    await this.flush()
  }

  stop(): void {
    window.removeEventListener("online", this.onOnline)
    document.removeEventListener("visibilitychange", this.onVisibility)
    window.removeEventListener("beforeunload", this.onBeforeUnload)
    if (this.backoffTimer) clearTimeout(this.backoffTimer)
    this.backoffTimer = null
    this.started = false
  }

  /**
   * Appends a fact under the signed-in owner and sends it when the line is free. A
   * `day_state` right behind an unsent `day_state` of the same day replaces it.
   */
  async enqueue(fact: Fact): Promise<void> {
    const owner = this.ownerId()
    if (!owner) return

    await this.serial(async () => {
      const all = await this.store.listFacts()
      const last = all[all.length - 1]

      if (last && last.seq !== this.inflightSeq && coalescible(last, fact, owner)) {
        await this.store.putFact({...last, fact, attempts: 0, created_at: this.now()} as OutboxRecord & {
          seq: number
        })
      } else {
        await this.store.addFact({owner_id: owner, attempts: 0, created_at: this.now(), fact})
      }
    })

    await this.refresh()
    void this.flush()
  }

  /**
   * Deletes a tempo entry without a round trip when the server never saw it: removes the
   * unsent, not-in-flight `tempo_logged` of the owner and returns `"withdrawn"`; otherwise
   * queues the fact built by `makeDelete` and returns `"queued_delete"`. Runs under the
   * sender's Web Lock (or the in-tab serial queue), so a fact is never both removed and sent.
   * Without a signed-in owner nothing is queued and the result is `"withdrawn"`.
   */
  async withdraw(entryId: string, makeDelete: () => Fact): Promise<WithdrawResult> {
    const owner = this.ownerId()
    if (!owner) return "withdrawn"

    const run = () =>
      this.serial<WithdrawResult>(async () => {
        const all = await this.store.listFacts()
        const unsent = all.find(
          r =>
            r.owner_id === owner &&
            r.seq !== undefined &&
            r.seq !== this.inflightSeq &&
            r.fact.kind === "tempo_logged" &&
            r.fact.entry?.id === entryId,
        )
        if (unsent) {
          await this.store.removeFact(unsent.seq!)
          return "withdrawn"
        }
        await this.store.addFact({owner_id: owner, attempts: 0, created_at: this.now(), fact: makeDelete()})
        return "queued_delete"
      })

    const result = await (this.locks ? this.locks.request(LOCK_NAME, run) : run())
    await this.refresh()
    if (result === "queued_delete") void this.flush()
    return result
  }

  /**
   * Drops every queued fact and mirrored day state of `ownerId` (the account was deleted, so the
   * server would refuse them). Other owners' records stay; recordings are never touched.
   */
  async discardOwner(ownerId: string): Promise<void> {
    await this.serial(() => this.store.removeOwner(ownerId))
    await this.refresh()
  }

  /** Retries now: the hook reconnected or the browser came back online. */
  retryNow(): void {
    if (this.backoffTimer) clearTimeout(this.backoffTimer)
    this.backoffTimer = null
    if (this.running) this.retryRequested = true
    void this.flush()
  }

  /** Sends every sendable fact, one at a time; resolves when the line is idle or paused. */
  async flush(): Promise<void> {
    if (this.running) {
      this.rerun = true
      return
    }
    if (this.held || !this.ownerId()) return
    if (!this.locks && !this.visible()) return
    // Offline the facts wait on the device without a request that can only fail; the browser's
    // `online` event sends them (R-06, 065).
    if (!this.online()) return

    this.running = true
    try {
      do {
        this.rerun = false
        await (this.locks ? this.locks.request(LOCK_NAME, () => this.drain()) : this.drain())
        if (this.retryRequested) {
          this.retryRequested = false
          if (this.backoffTimer) clearTimeout(this.backoffTimer)
          this.backoffTimer = null
          this.rerun = true
        }
      } while (this.rerun && !this.held && !this.backoffTimer)
    } finally {
      this.running = false
    }
  }

  private async drain(): Promise<void> {
    for (;;) {
      const owner = this.ownerId()
      if (!owner || this.held) return

      const next = await this.serial(async () => {
        const all = await this.store.listFacts()
        this.update(all)
        const found = all.find(r => r.owner_id === owner && r.seq !== undefined)
        this.inflightSeq = found?.seq ?? null
        return found
      })
      if (!next) return

      this.emit({type: "sending", fact: next.fact})
      const outcome = await this.send(next)
      this.emit({type: "outcome", fact: next.fact, outcome})

      if (outcome === "sent" || outcome === "dropped") {
        this.failures = 0
        await this.remove(next)
        if (outcome === "dropped") this.emit({type: "rejected", fact: next.fact})
        continue
      }

      this.inflightSeq = null
      if (outcome === "held") {
        this.held = true
        this.emitChange()
        return
      }

      await this.serial(() =>
        this.store.putFact({...next, attempts: next.attempts + 1} as OutboxRecord & {seq: number}),
      )
      this.scheduleBackoff()
      return
    }
  }

  private async send(record: OutboxRecord): Promise<Outcome> {
    const controller = new AbortController()
    const timer = setTimeout(() => controller.abort(), this.timeoutMs)
    try {
      const headers: Record<string, string> = {
        "content-type": "application/json",
        accept: "application/json",
      }
      const token = this.csrfToken()
      if (token) headers["x-csrf-token"] = token

      const response = await this.fetchFn(FACTS_URL, {
        method: "POST",
        headers,
        body: JSON.stringify(record.fact),
        credentials: "same-origin",
        signal: controller.signal,
      })

      if (response.status === 200) return "sent"
      // 413 can never succeed either: dropped like a malformed fact.
      if (response.status === 422 || response.status === 413) return "dropped"
      if (response.status === 401 || response.status === 403) return "held"
      return "retry"
    } catch {
      // Network failure or the 10 s timeout: the fact stays, resending is idempotent.
      return "retry"
    } finally {
      clearTimeout(timer)
    }
  }

  // Removes the confirmed fact unless another tab replaced it with a newer one meanwhile.
  private async remove(sent: OutboxRecord): Promise<void> {
    await this.serial(async () => {
      this.inflightSeq = null
      const current = (await this.store.listFacts()).find(r => r.seq === sent.seq)
      if (current && current.fact.id === sent.fact.id) await this.store.removeFact(sent.seq!)
    })
    await this.refresh()
  }

  private scheduleBackoff(): void {
    const index = Math.min(this.failures, BACKOFF_SECONDS.length - 1)
    this.failures += 1
    if (this.backoffTimer) clearTimeout(this.backoffTimer)
    this.backoffTimer = setTimeout(() => {
      this.backoffTimer = null
      void this.flush()
    }, BACKOFF_SECONDS[index] * 1000)
  }

  private async refresh(): Promise<void> {
    this.update(await this.store.listFacts())
  }

  // Count and tempo entry ids of the queue; `change` fires when either moved.
  private update(all: OutboxRecord[]): void {
    const owner = this.ownerId()
    const ids = new Set<string>()
    let mine = 0
    for (const record of all) {
      if (record.owner_id === owner) mine += 1
      const entry = record.fact.entry
      if (record.owner_id === owner && entry && record.fact.kind.startsWith("tempo_")) ids.add(entry.id)
    }
    const idsChanged = ids.size !== this.entryIds.size || [...ids].some(id => !this.entryIds.has(id))
    if (all.length === this.pending && mine === this.ownerPending && !idsChanged) return
    this.pending = all.length
    this.ownerPending = mine
    this.entryIds = ids
    this.emitChange()
  }

  private emitChange(): void {
    this.emit({type: "change", pending: this.pending, ownerPending: this.ownerPending, held: this.held})
  }

  private emit(event: OutboxEvent): void {
    for (const listener of this.listeners) listener(event)
  }

  // Store mutations run one after another, so a coalescing write never races a send.
  private serial<T>(task: () => Promise<T>): Promise<T> {
    const result = this.tail.then(task, task)
    this.tail = result.catch(() => undefined)
    return result
  }

  private onOnline = () => this.retryNow()

  private onVisibility = () => {
    if (this.visible()) void this.flush()
  }

  // Closing the browser with unsent facts asks for confirmation (R-14).
  private onBeforeUnload = (event: BeforeUnloadEvent) => {
    if (!this.hasPending()) return
    event.preventDefault()
    event.returnValue = ""
  }
}

function coalescible(last: OutboxRecord, fact: Fact, owner: string): boolean {
  return (
    fact.kind === "day_state" &&
    last.fact.kind === "day_state" &&
    last.owner_id === owner &&
    last.fact.date === fact.date &&
    last.fact.weekday === fact.weekday
  )
}

let instance: Promise<Outbox> | null = null
let unregisterSource: (() => void) | null = null

/** The page's outbox, created on first use over the shared store. */
export function getOutbox(): Promise<Outbox> {
  instance ??= sharedStore().then(({store}) => new Outbox({store}))
  return instance
}

/** Starts the outbox on a signed-in page (`body[data-user-id]`). */
export async function startOutbox(): Promise<Outbox> {
  const outbox = await getOutbox()
  if (!unregisterSource) {
    unregisterSource = registerPendingSource("outbox", () => outbox.ownerPendingCount())
    outbox.subscribe(event => {
      if (event.type === "change") pendingChanged()
    })
  }
  await outbox.start()
  return outbox
}

/** Test seam: forgets the page's outbox. */
export function resetOutbox(): void {
  unregisterSource?.()
  unregisterSource = null
  instance = null
}
