import {beforeEach, describe, expect, it} from "vitest"
import {clearOwner, currentOwnerId, initSessionOwner, isDifferentOwner, storedOwnerId} from "../js/session_owner"

function memoryStorage(initial: Record<string, string> = {}) {
  const data = {...initial}
  return {
    getItem: (key: string) => data[key] ?? null,
    setItem: (key: string, value: string) => {
      data[key] = value
    },
    removeItem: (key: string) => {
      delete data[key]
    },
    snapshot: () => ({...data}),
  }
}

describe("session owner", () => {
  beforeEach(() => {
    delete document.body.dataset.userId
  })

  it("reads the owner id from body[data-user-id]", () => {
    expect(currentOwnerId()).toBeNull()
    document.body.dataset.userId = "u-1"
    expect(currentOwnerId()).toBe("u-1")
  })

  it("records the owner and keeps it after the session expires", () => {
    const storage = memoryStorage()
    document.body.dataset.userId = "u-1"
    expect(initSessionOwner(document, storage)).toEqual({owner: "u-1", changed: false})

    delete document.body.dataset.userId
    expect(initSessionOwner(document, storage)).toEqual({owner: "u-1", changed: false})
    expect(storedOwnerId(storage)).toBe("u-1")
  })

  it("detects a different owner", () => {
    const storage = memoryStorage({"fretmonk-owner": "u-1"})
    document.body.dataset.userId = "u-2"
    expect(initSessionOwner(document, storage).changed).toBe(true)
    expect(isDifferentOwner("u-2", "u-1")).toBe(true)
    expect(isDifferentOwner("u-1", "u-1")).toBe(false)
    expect(isDifferentOwner(null, "u-1")).toBe(false)
  })

  it("migrates an old-only device to the new key and keeps the owner", () => {
    const storage = memoryStorage({"guitar-ritual-owner": "u-1"})
    expect(storedOwnerId(storage)).toBe("u-1")
    expect(storage.snapshot()).toEqual({"fretmonk-owner": "u-1"})
    document.body.dataset.userId = "u-1"
    expect(initSessionOwner(document, storage)).toEqual({owner: "u-1", changed: false})
  })

  it("clears the owner on a confirmed sign-out, both keys", () => {
    const storage = memoryStorage({"fretmonk-owner": "u-1", "guitar-ritual-owner": "u-1"})
    clearOwner(storage)
    expect(storage.snapshot()).toEqual({})
    expect(storedOwnerId(storage)).toBeNull()
  })

  it("an expired session never clears the owner (FR-021)", () => {
    const storage = memoryStorage({"fretmonk-owner": "u-1"})
    delete document.body.dataset.userId
    expect(initSessionOwner(document, storage)).toEqual({owner: "u-1", changed: false})
    expect(storage.snapshot()).toEqual({"fretmonk-owner": "u-1"})
  })

  it("after a sign-out the next account is not reported as a change", () => {
    const storage = memoryStorage({"fretmonk-owner": "u-1"})
    clearOwner(storage)
    document.body.dataset.userId = "u-2"
    expect(initSessionOwner(document, storage)).toEqual({owner: "u-2", changed: false})
  })
})
