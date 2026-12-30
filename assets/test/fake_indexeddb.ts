// A just-enough IndexedDB: keyed stores, auto-increment keyPath stores, get/put/add/delete/getAll,
// cursors and transactions, with versioned upgrades. Callbacks fire on later macrotasks.
export type FakeStore = {keyPath?: string; auto: boolean; next: number; data: Map<unknown, unknown>}
export type FakeDb = {version: number; stores: Map<string, FakeStore>}

export function fakeIndexedDB(databases = new Map<string, FakeDb>()) {
  const later = (fn: () => void) => setTimeout(fn, 0)

  function request<T>(txState: {active: number; finish: () => void}, run: () => T) {
    const req: {result?: T; error?: unknown; onsuccess?: () => void; onerror?: () => void} = {}
    txState.active++
    later(() => {
      req.result = run()
      req.onsuccess?.()
      txState.active--
      txState.finish()
    })
    return req
  }

  function transaction(db: FakeDb, names: string | string[]) {
    const list = Array.isArray(names) ? names : [names]
    const state = {
      active: 0,
      finish: () => {
        if (state.active === 0) later(() => state.active === 0 && tx.oncomplete?.())
      },
    }
    const tx: {oncomplete?: () => void; onerror?: () => void; onabort?: () => void; objectStore: (n: string) => unknown} = {
      objectStore(name: string) {
        if (!list.includes(name)) throw new Error("not in transaction")
        const store = db.stores.get(name)!
        return {
          get: (key: unknown) => request(state, () => store.data.get(key)),
          getAll: () => request(state, () => [...store.data.values()]),
          put(value: unknown, key?: unknown) {
            return request(state, () => (store.data.set(store.keyPath ? (value as Record<string, unknown>)[store.keyPath] : key, value), key))
          },
          add(value: Record<string, unknown>) {
            return request(state, () => {
              const key = store.next++
              store.data.set(key, store.keyPath ? {...value, [store.keyPath]: key} : value)
              return key
            })
          },
          delete: (key: unknown) => request(state, () => void store.data.delete(key)),
          openCursor() {
            const keys = [...store.data.keys()]
            let index = 0
            const req: {result: unknown; onsuccess?: () => void} = {result: null}
            const emit = () => {
              state.active++
              later(() => {
                req.result =
                  index < keys.length
                    ? {
                        value: store.data.get(keys[index]),
                        delete: () => store.data.delete(keys[index]),
                        continue: () => (index++, emit()),
                      }
                    : null
                req.onsuccess?.()
                state.active--
                state.finish()
              })
            }
            emit()
            return req
          },
        }
      },
    }
    state.active++
    later(() => (state.active--, state.finish()))
    return tx
  }

  return {
    databases,
    open(name: string, version: number) {
      const req: {result?: unknown; onsuccess?: () => void; onupgradeneeded?: () => void; onerror?: () => void; onblocked?: () => void} = {}
      later(() => {
        let db = databases.get(name)
        const upgrade = !db || db.version < version
        if (!db) databases.set(name, (db = {version: 0, stores: new Map()}))
        const handle = {
          objectStoreNames: {contains: (n: string) => db!.stores.has(n)},
          createObjectStore(n: string, opts?: {keyPath?: string; autoIncrement?: boolean}) {
            db!.stores.set(n, {keyPath: opts?.keyPath, auto: !!opts?.autoIncrement, next: 1, data: new Map()})
          },
          close: () => {},
          transaction: (names: string | string[]) => transaction(db!, names),
        }
        req.result = handle
        if (upgrade) {
          req.onupgradeneeded?.()
          db.version = version
        }
        req.onsuccess?.()
      })
      return req
    },
  } as unknown as IDBFactory & {databases: Map<string, FakeDb>}
}

