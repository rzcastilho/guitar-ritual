import type {Change, QueuedChange} from "./model"

/** The server's answer to one `change` event (contracts/plan-sync-protocol.md). */
export type Reply =
  | {status: "ok"; block?: unknown; duplicate?: boolean}
  | {status: "invalid"; errors: Record<string, string>}
  | {status: "full"; day: number; message?: string}
  | {status: "unavailable"; message?: string}
  | {status: "gone"; message?: string}
  | {status: "retry"; message?: string}
  | {status: "plan_gone"; message?: string}

export type SyncStatus = "saved" | "unsaved" | "resending"

export type ChangeInput = Change extends infer C ? (C extends Change ? Omit<C, "id" | "plan_id"> : never) : never

export type Activity = "sending" | "idle" | "failed"

export type SyncOptions = {
  /** The plan every change belongs to. */
  planId: string
  /** Sends one change; `onReply` receives the server's answer. */
  push: (change: Change, onReply: (reply: Reply) => void) => void
  /** Called whenever the queue or its statuses change. */
  onQueueChange?: () => void
  onStatus?: (status: SyncStatus) => void
  /** Observation only: a change goes in flight, the queue is confirmed empty, or a send failed. */
  onActivity?: (activity: Activity) => void
  /** Confirmed by the server (`ok`). */
  onApplied?: (change: Change, reply: Extract<Reply, {status: "ok"}>) => void
  /** Refused for good: `invalid`, `full`, `unavailable` or `gone`. Never resent. */
  onRejected?: (change: Change, reply: Reply) => void
  /** Queued changes discarded because they reference an item that is gone. */
  onDropped?: (changes: Change[]) => void
  /**
   * The plan no longer exists: every pending change and debounced note was discarded and
   * nothing more is sent (contracts/plan-sync-protocol-delta.md).
   */
  onPlanGone?: (message: string | undefined, dropped: Change[]) => void
  /** Change ids; defaults to `crypto.randomUUID`. */
  uuid?: () => string
}

export const REPLY_TIMEOUT_MS = 10_000
export const NOTES_DEBOUNCE_MS = 1_000
/** Seconds to wait after the n-th consecutive failure; the last value repeats (R-05). */
export const BACKOFF_SECONDS = [1, 2, 4, 8, 16, 30] as const

type PendingNotes = {value: string; timer: ReturnType<typeof setTimeout>}

function referencedIds(change: Change): string[] {
  return change.op === "duplicate" ? [change.block_id, change.new_block_id] : [change.block_id]
}

/**
 * The in-memory queue that sends plan changes one at a time, in order, and keeps them
 * until the server confirms or refuses them (contracts/plan-sync-protocol.md, R-03, R-05).
 * Nothing is persisted on the device.
 */
export class SyncQueue {
  private queue: QueuedChange[] = []
  private notes = new Map<string, PendingNotes>()
  private connected = true
  private failures = 0
  private attempt = 0
  private replyTimer: ReturnType<typeof setTimeout> | null = null
  private backoffTimer: ReturnType<typeof setTimeout> | null = null
  private everUnsaved = false
  private planGone = false

  constructor(private readonly options: SyncOptions) {}

  /** True while there is anything unsaved, including a notes value still debouncing. */
  isDirty(): boolean {
    return this.queue.length > 0 || this.notes.size > 0
  }

  /** True between the first failure (or an offline edit) and the queue emptying. */
  isUnsaved(): boolean {
    return this.everUnsaved && this.queue.length > 0
  }

  /** Entries not confirmed yet: queued changes plus notes values still debouncing. */
  pendingCount(): number {
    return this.queue.length + this.notes.size
  }

  /** The changes not yet confirmed, in send order. */
  pending(): readonly QueuedChange[] {
    return this.queue
  }

  /** Queues a change with a fresh id and sends it when the line is free. */
  enqueue(input: ChangeInput): Change {
    // A deleted plan takes nothing more: the change is not even queued.
    if (this.planGone) return {...input, id: this.newId(), plan_id: this.options.planId} as Change
    // Repeated stepper presses on one field replace the value still waiting to be sent.
    if (input.op === "update" && input.field !== "notes") {
      const waiting = this.queue.find(
        queued =>
          queued.op === "update" && queued.status === "pending" && queued.block_id === input.block_id && queued.field === input.field,
      )
      if (waiting && waiting.op === "update") {
        waiting.value = input.value
        this.changed()
        this.pump()
        return waiting
      }
    }
    const change = {...input, id: this.newId(), plan_id: this.options.planId} as Change
    this.queue.push({...change, status: "pending"} as QueuedChange)
    this.changed()
    // Made while the socket is down, or the browser knows it is offline before the socket
    // notices: the unsaved state is announced right away.
    if (!this.connected || navigator.onLine === false) this.signalUnsaved()
    this.pump()
    return change
  }

  /**
   * Records a notes value: sent after 1 s without typing, or at once on `flushNotes`.
   * A newer value replaces one that is still waiting.
   */
  queueNotes(blockId: string, value: string): void {
    if (this.planGone) return
    const waiting = this.notes.get(blockId)
    if (waiting) clearTimeout(waiting.timer)
    const timer = setTimeout(() => this.flushNotes(blockId), NOTES_DEBOUNCE_MS)
    this.notes.set(blockId, {value, timer})
  }

  /** Sends the debounced notes of `blockId`, or of every block when omitted (blur, leave). */
  flushNotes(blockId?: string): void {
    const ids = blockId === undefined ? [...this.notes.keys()] : [blockId]
    for (const id of ids) {
      const waiting = this.notes.get(id)
      if (!waiting) continue
      clearTimeout(waiting.timer)
      this.notes.delete(id)
      this.enqueueNotes(id, waiting.value)
    }
  }

  /** The socket dropped: the change in flight goes back to the head of the line. */
  disconnected(): void {
    this.connected = false
    this.clearReplyTimer()
    this.clearBackoff()
    this.attempt += 1
    this.failInflight()
    if (this.queue.length > 0) this.signalUnsaved()
  }

  /** The socket is back (the screen has reloaded and re-applied the queue): resend now. */
  reconnected(): void {
    this.connected = true
    this.failures = 0
    this.retryNow()
  }

  /** The browser came back online: try at once. */
  online(): void {
    this.retryNow()
  }

  /** Stops every timer; used when the screen is destroyed. */
  destroy(): void {
    this.clearReplyTimer()
    this.clearBackoff()
    for (const waiting of this.notes.values()) clearTimeout(waiting.timer)
    this.notes.clear()
    this.attempt += 1
  }

  private enqueueNotes(blockId: string, value: string): void {
    const unsent = this.queue.find(
      queued =>
        queued.status === "pending" &&
        queued.op === "update" &&
        queued.field === "notes" &&
        queued.block_id === blockId,
    )
    // A change that may already have reached the server keeps its id; only one that was
    // never sent can take the newer value.
    if (unsent && unsent.op === "update") {
      unsent.value = value
      this.changed()
      return
    }
    this.enqueue({op: "update", block_id: blockId, field: "notes", value})
  }

  private newId(): string {
    return (this.options.uuid ?? (() => crypto.randomUUID()))()
  }

  private changed(): void {
    this.options.onQueueChange?.()
  }

  private signalUnsaved(): void {
    this.everUnsaved = true
    this.options.onStatus?.("unsaved")
    this.changed()
  }

  /** Sends the head of the line now, skipping the back-off. */
  retryNow(): void {
    this.clearBackoff()
    this.pump()
  }

  private pump(): void {
    if (this.planGone || !this.connected || this.backoffTimer !== null) return
    if (this.queue.some(queued => queued.status === "inflight")) return
    const head = this.queue[0]
    if (!head) return

    if (head.status === "failed") this.options.onStatus?.("resending")
    head.status = "inflight"
    this.changed()
    this.options.onActivity?.("sending")

    const attempt = ++this.attempt
    const {status: _status, ...change} = head
    this.replyTimer = setTimeout(() => {
      if (attempt === this.attempt) this.fail()
    }, REPLY_TIMEOUT_MS)

    this.options.push(change as Change, reply => {
      // A late answer to an attempt that already timed out is ignored: the resend will
      // be acknowledged by the ledger instead.
      if (attempt === this.attempt) this.handleReply(change as Change, reply)
    })
  }

  private handleReply(change: Change, reply: Reply): void {
    this.clearReplyTimer()
    this.attempt += 1

    switch (reply.status) {
      case "ok":
        this.failures = 0
        this.remove(change)
        this.options.onApplied?.(change, reply)
        break
      case "retry":
        this.fail()
        return
      case "plan_gone":
        this.discardAll(reply.message)
        return
      case "gone":
        this.remove(change)
        this.options.onRejected?.(change, reply)
        this.dropDependents(change)
        break
      default:
        this.remove(change)
        this.options.onRejected?.(change, reply)
    }

    this.changed()
    if (reply.status === "ok" && this.queue.length === 0) this.options.onActivity?.("idle")
    // "All saved" is announced only after an unsaved state, not after every quick change.
    if (this.queue.length === 0 && this.notes.size === 0 && this.everUnsaved) {
      this.everUnsaved = false
      this.options.onStatus?.("saved")
    }
    this.pump()
  }

  // Timeout or `retry`: the change stays at the head and is resent after the backoff.
  private fail(): void {
    this.clearReplyTimer()
    this.attempt += 1
    this.failInflight()
    this.failures += 1
    this.signalUnsaved()
    this.options.onActivity?.("failed")
    if (!this.connected) return
    const seconds = BACKOFF_SECONDS[Math.min(this.failures, BACKOFF_SECONDS.length) - 1]
    this.backoffTimer = setTimeout(() => {
      this.backoffTimer = null
      this.pump()
    }, seconds * 1000)
  }

  private failInflight(): void {
    for (const queued of this.queue) if (queued.status === "inflight") queued.status = "failed"
  }

  private remove(change: Change): void {
    this.queue = this.queue.filter(queued => queued.id !== change.id)
  }

  // The plan is gone: nothing queued or debouncing can ever be saved.
  private discardAll(message: string | undefined): void {
    this.planGone = true
    this.clearReplyTimer()
    this.clearBackoff()
    this.attempt += 1
    for (const waiting of this.notes.values()) clearTimeout(waiting.timer)
    this.notes.clear()
    const dropped = this.queue.map(({status: _status, ...change}) => change as Change)
    this.queue = []
    this.everUnsaved = false
    this.changed()
    this.options.onPlanGone?.(message, dropped)
  }

  private dropDependents(gone: Change): void {
    const ids = new Set(referencedIds(gone))
    const dropped = this.queue.filter(queued => referencedIds(queued).some(id => ids.has(id)))
    if (dropped.length === 0) return
    this.queue = this.queue.filter(queued => !dropped.includes(queued))
    this.options.onDropped?.(dropped.map(({status: _status, ...change}) => change as Change))
  }

  private clearReplyTimer(): void {
    if (this.replyTimer !== null) clearTimeout(this.replyTimer)
    this.replyTimer = null
  }

  private clearBackoff(): void {
    if (this.backoffTimer !== null) clearTimeout(this.backoffTimer)
    this.backoffTimer = null
  }
}
