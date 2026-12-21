// The "mute the metronome while a video plays" preference (data-model.md § 4, R-09): kept on the
// device per owner, off by default. A storage failure never reaches the screen: the engine keeps
// the value in memory for as long as it is open.

import {migrateKey} from "../storage_migration"

const KEY = "fretmonk:metronome:mute-video"
// pre-Fretmonk key prefix, migrated on read (feature 020)
const LEGACY_KEY = "guitar-ritual:metronome:mute-video"

/** `MutePreference.key` for one owner (signed-out use shares the `anonymous` slot). */
export const MutePreference = {
  key: (ownerId: string | null): string => `${KEY}:${ownerId ?? "anonymous"}`,
}

function defaultStorage(): Storage | undefined {
  try {
    return typeof localStorage === "undefined" ? undefined : localStorage
  } catch {
    return undefined
  }
}

export function readMuteVideo(ownerId: string | null, storage: Storage | undefined = defaultStorage()): boolean {
  try {
    return migrateKey(storage, `${LEGACY_KEY}:${ownerId ?? "anonymous"}`, MutePreference.key(ownerId)) === "1"
  } catch {
    return false
  }
}

export function writeMuteVideo(ownerId: string | null, on: boolean, storage: Storage | undefined = defaultStorage()): void {
  try {
    storage?.setItem(MutePreference.key(ownerId), on ? "1" : "0")
  } catch {
    // quota or privacy mode: the in-memory value stays in effect
  }
}

// "Start the metronome with the timer" (#122): the same device-and-owner storage, off by default.
const WITH_TIMER_KEY = "fretmonk:metronome:with-timer"

export const WithTimerPreference = {
  key: (ownerId: string | null): string => `${WITH_TIMER_KEY}:${ownerId ?? "anonymous"}`,
}

export function readWithTimer(ownerId: string | null, storage: Storage | undefined = defaultStorage()): boolean {
  try {
    return storage?.getItem(WithTimerPreference.key(ownerId)) === "1"
  } catch {
    return false
  }
}

export function writeWithTimer(ownerId: string | null, on: boolean, storage: Storage | undefined = defaultStorage()): void {
  try {
    storage?.setItem(WithTimerPreference.key(ownerId), on ? "1" : "0")
  } catch {
    // quota or privacy mode: the in-memory value stays in effect
  }
}
