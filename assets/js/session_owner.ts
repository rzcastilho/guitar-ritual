// Exposes who owns this browser's device data (research R-15). The id comes
// from `body[data-user-id]` and is never cleared on session expiry (only by a confirmed
// sign-out, `clearOwner`), so
// offline-queue code can tell a returning owner from a different account.

import {migrateKey} from "./storage_migration"

const STORAGE_KEY = "fretmonk-owner"
// pre-Fretmonk key, migrated on read (feature 020)
const LEGACY_KEY = "guitar-ritual-owner"

type StorageLike = Pick<Storage, "getItem" | "setItem" | "removeItem">

// The offline shell is a cached document with no account data, so it has no `body[data-user-id]`
// and no `csrf-token` meta. It names the owner of its kept week here (065, R-06) and everything
// that asks "who is signed in" or "which token" (engine, outbox) answers from the kept week.
let shellSession: {ownerId: string; csrfToken: string | null} | null = null

/** The offline shell runs for `ownerId`, sending facts with `csrfToken`; `null` forgets it. */
export function setShellSession(session: {ownerId: string; csrfToken: string | null} | null): void {
  shellSession = session
}

/** The CSRF token of the kept week the shell runs on, or `null` outside the shell. */
export function shellCsrfToken(): string | null {
  return shellSession?.csrfToken || null
}

/** The signed-in user's id as rendered by the server (or kept by the shell), or `null` when signed out. */
export function currentOwnerId(doc: Document = document): string | null {
  return doc.body?.dataset.userId || shellSession?.ownerId || null
}

/** The owner recorded on this device, if any. */
export function storedOwnerId(storage: StorageLike = window.localStorage): string | null {
  return migrateKey(storage, LEGACY_KEY, STORAGE_KEY)
}

/** Forgets the device owner: a confirmed sign-out only, never a session that expired (FR-021). */
export function clearOwner(storage: StorageLike = window.localStorage): void {
  try {
    storage.removeItem(STORAGE_KEY)
    storage.removeItem(LEGACY_KEY)
  } catch {
    // Storage can be unavailable (private mode); there is nothing recorded then.
  }
}

/** True when a different account than the recorded owner is now signed in. */
export function isDifferentOwner(current: string | null, stored: string | null): boolean {
  return current !== null && stored !== null && current !== stored
}

/** Records the signed-in user as device owner; expiry never clears it. */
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
