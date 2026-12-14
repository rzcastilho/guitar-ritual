// The "explanation seen" flag of the tuner (contracts/client-storage.md): kept on the device, not per
// owner. A storage failure never reaches the screen: reads fall back to "not seen" and the
// controller keeps an in-memory copy for as long as the engine is open.

export const EXPLAINED_KEY = "fretmonk:tuner:explained"

function defaultStorage(): Storage | undefined {
  try {
    return typeof localStorage === "undefined" ? undefined : localStorage
  } catch {
    return undefined
  }
}

export function readExplained(storage: Storage | undefined = defaultStorage()): boolean {
  try {
    return storage?.getItem(EXPLAINED_KEY) === "1"
  } catch {
    return false
  }
}

export function writeExplained(storage: Storage | undefined = defaultStorage()): void {
  try {
    storage?.setItem(EXPLAINED_KEY, "1")
  } catch {
    // quota or privacy mode: the in-memory value stays in effect
  }
}

/**
 * The flag held in memory and shared by the tuner and the recorder (research R-08): it reads the
 * device storage once, writes through without ever throwing, and tells subscribers when it is set, so
 * "Allow microphone" in either tool hides the explanation of both at once. The in-memory value keeps
 * the explanation hidden when the storage refuses writes.
 */
export class ExplainedFlag {
  private value: boolean
  private readonly storage: Storage | undefined
  private readonly listeners = new Set<() => void>()

  constructor(storage?: Storage) {
    this.storage = storage
    this.value = storage ? readExplained(storage) : readExplained()
  }

  get seen(): boolean {
    return this.value
  }

  /** Marks the explanation as seen (memory first, then the device). Notifies only on the first mark. */
  mark(): void {
    if (this.storage) writeExplained(this.storage)
    else writeExplained()
    if (this.value) return
    this.value = true
    for (const listener of [...this.listeners]) listener()
  }

  /** Returns the unsubscribe function. */
  subscribe(listener: () => void): () => void {
    this.listeners.add(listener)
    return () => this.listeners.delete(listener)
  }
}
