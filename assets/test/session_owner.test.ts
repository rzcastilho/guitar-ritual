import {beforeEach, describe, expect, it} from "vitest"
import {currentOwnerId, initSessionOwner, isDifferentOwner, storedOwnerId} from "../js/session_owner"

function memoryStorage(initial: Record<string, string> = {}) {
  const data = {...initial}
  return {
    getItem: (key: string) => data[key] ?? null,
    setItem: (key: string, value: string) => {
      data[key] = value
    },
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
    const storage = memoryStorage({"guitar-ritual-owner": "u-1"})
    document.body.dataset.userId = "u-2"
    expect(initSessionOwner(document, storage).changed).toBe(true)
    expect(isDifferentOwner("u-2", "u-1")).toBe(true)
    expect(isDifferentOwner("u-1", "u-1")).toBe(false)
    expect(isDifferentOwner(null, "u-1")).toBe(false)
  })
})
