// One-time move of a localStorage value from its pre-Fretmonk key to the new one (feature 020,
// contracts/client-storage.md § 1). The new value always wins, and the old key is removed only
// once the new key holds a value, so a failed write loses nothing.

export type MigratableStorage = Pick<Storage, "getItem" | "setItem" | "removeItem">

/** Reads `newKey`, moving a value found only under `oldKey` to `newKey` first. Never throws. */
export function migrateKey(storage: MigratableStorage | undefined, oldKey: string, newKey: string): string | null {
  if (!storage) return null

  let value: string | null = null
  try {
    value = storage.getItem(newKey)
    const legacy = storage.getItem(oldKey)
    if (value === null && legacy !== null) {
      value = legacy
      storage.setItem(newKey, legacy)
    }
    if (legacy !== null) storage.removeItem(oldKey)
  } catch {
    // Storage can be unavailable or full; whatever was read still stands, the old key stays.
  }
  return value
}
