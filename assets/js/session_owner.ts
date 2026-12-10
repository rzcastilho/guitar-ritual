// Exposes who owns this browser's device data (research R-15). The id comes
// from `body[data-user-id]` and is never cleared on session expiry, so
// offline-queue code can tell a returning owner from a different account.

import {migrateKey} from "./storage_migration"

const STORAGE_KEY = "fretmonk-owner"
// pre-Fretmonk key, migrated on read (feature 020)
const LEGACY_KEY = "guitar-ritual-owner"

type StorageLike = Pick<Storage, "getItem" | "setItem" | "removeItem">

/** The signed-in user's id as rendered by the server, or `null` when signed out. */
export function currentOwnerId(doc: Document = document): string | null {
  return doc.body?.dataset.userId || null
}

/** The owner recorded on this device, if any. */
export function storedOwnerId(storage: StorageLike = window.localStorage): string | null {
  return migrateKey(storage, LEGACY_KEY, STORAGE_KEY)
}

/** True when a different account than the recorded owner is now signed in. */
export function isDifferentOwner(current: string | null, stored: string | null): boolean {
  return current !== null && stored !== null && current !== stored
}

/** Records the signed-in user as device owner; signing out or expiry never clears it. */
export function initSessionOwner(doc: Document = document, storage: StorageLike = window.localStorage) {
  const current = currentOwnerId(doc)
  if (current === null) return {owner: storedOwnerId(storage), changed: false}

  const changed = isDifferentOwner(current, storedOwnerId(storage))
  try {
    storage.setItem(STORAGE_KEY, current)
  } catch {
    // Storage can be unavailable (private mode); the owner id is then session-only.
  }
  return {owner: current, changed}
}
