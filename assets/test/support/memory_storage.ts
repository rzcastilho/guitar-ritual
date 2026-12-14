// In-memory `Storage` for tests; `failWrites` simulates quota or privacy-mode errors.

export class MemoryStorage implements Storage {
  private data = new Map<string, string>()
  writes: string[] = []

  constructor(
    initial: Record<string, string> = {},
    private readonly failWrites = false,
  ) {
    for (const [key, value] of Object.entries(initial)) this.data.set(key, value)
  }

  get length(): number {
    return this.data.size
  }
  clear(): void {
    this.data.clear()
  }
  getItem(key: string): string | null {
    return this.data.get(key) ?? null
  }
  key(index: number): string | null {
    return Array.from(this.data.keys())[index] ?? null
  }
  removeItem(key: string): void {
    this.data.delete(key)
  }
  setItem(key: string, value: string): void {
    if (this.failWrites) throw new DOMException("quota", "QuotaExceededError")
    this.writes.push(key)
    this.data.set(key, value)
  }
}

export const seenStorage = () => new MemoryStorage({"fretmonk:tuner:explained": "1"})
