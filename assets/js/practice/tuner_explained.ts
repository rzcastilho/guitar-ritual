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
