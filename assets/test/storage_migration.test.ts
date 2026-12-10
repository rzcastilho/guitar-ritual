import {describe, expect, it} from "vitest"
import {migrateKey} from "../js/storage_migration"

const OLD = "guitar-ritual-owner"
const NEW = "fretmonk-owner"

function memoryStorage(initial: Record<string, string> = {}) {
  const data = new Map(Object.entries(initial))
  return {
    data,
    getItem: (key: string) => data.get(key) ?? null,
    setItem: (key: string, value: string) => void data.set(key, value),
    removeItem: (key: string) => void data.delete(key),
  }
}

describe("migrateKey", () => {
  it("returns null when neither key exists", () => {
    const storage = memoryStorage()
    expect(migrateKey(storage, OLD, NEW)).toBeNull()
    expect(storage.data.size).toBe(0)
  })

  it("returns the new value and leaves it alone when only the new key exists", () => {
    const storage = memoryStorage({[NEW]: "u-1"})
    expect(migrateKey(storage, OLD, NEW)).toBe("u-1")
    expect([...storage.data]).toEqual([[NEW, "u-1"]])
  })

  it("moves an old-only value to the new key", () => {
    const storage = memoryStorage({[OLD]: "u-1"})
    expect(migrateKey(storage, OLD, NEW)).toBe("u-1")
    expect([...storage.data]).toEqual([[NEW, "u-1"]])
  })

  it("never overwrites the new value and removes the old key", () => {
    const storage = memoryStorage({[OLD]: "old", [NEW]: "new"})
    expect(migrateKey(storage, OLD, NEW)).toBe("new")
    expect([...storage.data]).toEqual([[NEW, "new"]])
  })

  it("is idempotent", () => {
    const storage = memoryStorage({[OLD]: "u-1"})
    const first = migrateKey(storage, OLD, NEW)
    const snapshot = [...storage.data]
    expect(migrateKey(storage, OLD, NEW)).toBe(first)
    expect([...storage.data]).toEqual(snapshot)
  })

  it("returns null when getItem throws", () => {
    const storage = {
      ...memoryStorage({[OLD]: "u-1"}),
      getItem: () => {
        throw new Error("denied")
      },
    }
    expect(migrateKey(storage, OLD, NEW)).toBeNull()
  })

  it("keeps the old key and returns its value when setItem throws", () => {
    const storage = {
      ...memoryStorage({[OLD]: "u-1"}),
      setItem: () => {
        throw new Error("quota")
      },
    }
    expect(() => migrateKey(storage, OLD, NEW)).not.toThrow()
    expect(migrateKey(storage, OLD, NEW)).toBe("u-1")
    expect(storage.getItem(OLD)).toBe("u-1")
  })

  it("returns null for an undefined storage", () => {
    expect(migrateKey(undefined, OLD, NEW)).toBeNull()
  })
})
