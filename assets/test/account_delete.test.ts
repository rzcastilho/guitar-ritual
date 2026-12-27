import {afterEach, beforeEach, describe, expect, it, vi} from "vitest"
import {
  AccountDelete,
  canSubmit,
  connectionChanged,
  discardOwnerData,
  inputChanged,
  matches,
  outcome,
  type AccountDeleteHook,
  type DiscardDeps,
} from "../js/account_delete"

const outboxStop = vi.hoisted(() => vi.fn())
const discardOwner = vi.hoisted(() => vi.fn(async () => {}))
const removeOwner = vi.hoisted(() => vi.fn(async () => {}))

vi.mock("../js/practice/outbox", () => ({getOutbox: async () => ({stop: outboxStop, discardOwner})}))
vi.mock("../js/practice/store", () => ({sharedStore: async () => ({store: {removeOwner}})}))

const html = `
  <meta name="csrf-token" content="tok">
  <form id="account-delete-form" action="/account/delete" method="post" data-confirm-word="DELETE" data-signin-url="/sign-in">
    <input id="account-delete-confirmation" name="confirmation" type="text">
    <p id="account-delete-mismatch" data-mismatch-text="No match"></p>
    <button id="account-delete-submit" type="submit" disabled>Delete</button>
    <p id="account-delete-status" data-armed-text="Ready" data-busy-text="Deleting" data-offline-text="Offline"></p>
    <p id="account-delete-busy" hidden>Deleting</p>
    <div id="account-delete-error" hidden><button id="account-delete-retry" type="button">Try again</button></div>
    <div id="account-delete-offline" hidden>Offline</div>
  </form>`

const el = (id: string) => document.getElementById(id) as HTMLElement
const form = () => el("account-delete-form") as HTMLFormElement
const field = () => el("account-delete-confirmation") as HTMLInputElement
const submitButton = () => el("account-delete-submit") as HTMLButtonElement

describe("account_delete pure helpers", () => {
  it("matches the word ignoring case and surrounding space", () => {
    expect(matches("delete", "DELETE")).toBe(true)
    expect(matches("  Delete ", "DELETE")).toBe(true)
    expect(matches("DELET", "DELETE")).toBe(false)
    expect(matches("EXCLUIR", "DELETE")).toBe(false)
    expect(matches("", "DELETE")).toBe(false)
    expect(matches("", "")).toBe(false)
  })

  it("moves idle and armed with the match", () => {
    expect(inputChanged("idle", true)).toBe("armed")
    expect(inputChanged("armed", false)).toBe("idle")
    expect(inputChanged("armed", true)).toBe("armed")
  })

  it("leaves busy and offline unchanged and handles failed", () => {
    expect(inputChanged("busy", true)).toBe("busy")
    expect(inputChanged("offline", false)).toBe("offline")
    expect(inputChanged("failed", true)).toBe("failed")
    expect(inputChanged("failed", false)).toBe("idle")
  })

  it("submits only when armed or failed and matched", () => {
    expect(canSubmit("armed", true)).toBe(true)
    expect(canSubmit("failed", true)).toBe(true)
    expect(canSubmit("armed", false)).toBe(false)
    expect(canSubmit("idle", true)).toBe(false)
    expect(canSubmit("busy", true)).toBe(false)
    expect(canSubmit("offline", true)).toBe(false)
  })

  it("remembers the state to restore after offline", () => {
    expect(connectionChanged("armed", "idle", false)).toEqual({state: "offline", previous: "armed"})
    expect(connectionChanged("offline", "armed", true)).toEqual({state: "armed", previous: "armed"})
    expect(connectionChanged("idle", "idle", true)).toEqual({state: "idle", previous: "idle"})
  })

  it("keeps a failure while the word matches and allows a retry only then", () => {
    expect(inputChanged("failed", true)).toBe("failed")
    expect(inputChanged("failed", false)).toBe("idle")
    expect(canSubmit("failed", true)).toBe(true)
    expect(canSubmit("failed", false)).toBe(false)
  })

  it("turns a busy request into a failure to retry when the connection is lost", () => {
    expect(connectionChanged("busy", "idle", false)).toEqual({state: "offline", previous: "failed"})
    expect(connectionChanged("offline", "failed", true)).toEqual({state: "failed", previous: "failed"})
  })

  it("returns to the previous state when the connection comes back", () => {
    for (const previous of ["idle", "armed", "failed"] as const) {
      const off = connectionChanged(previous, "idle", false)
      expect(off.state).toBe("offline")
      expect(connectionChanged("offline", off.previous, true).state).toBe(previous)
    }
    expect(connectionChanged("offline", "armed", false)).toEqual({state: "offline", previous: "armed"})
  })

  it("maps 503 to a failure", () => {
    expect(outcome(503)).toBe("failed")
  })

  it("maps responses to outcomes", () => {
    expect(outcome(200)).toBe("deleted")
    expect(outcome(401)).toBe("signed_out")
    expect(outcome(422)).toBe("mismatch")
    expect(outcome(503)).toBe("failed")
    expect(outcome(403)).toBe("failed")
    expect(outcome(500)).toBe("failed")
  })
})

describe("discardOwnerData", () => {
  const storage = (value: string | null) => {
    const removed: string[] = []
    return {
      removed,
      getItem: (key: string) => (key === "fretmonk-owner" ? value : null),
      removeItem: (key: string) => void removed.push(key),
    }
  }

  const deps = (overrides: Partial<DiscardDeps> = {}, owner: string | null = "owner-1") => {
    const store = storage(owner)
    return {
      store,
      deps: {
        discardOutbox: vi.fn(async () => {}),
        removeOwner: vi.fn(async () => {}),
        discardFeatureUse: vi.fn(async () => {}),
        storage: store,
        ...overrides,
      } as DiscardDeps,
    }
  }

  it("discards the outbox, the store records and the owner marker", async () => {
    const {deps: d, store} = deps()
    await discardOwnerData("owner-1", d)
    expect(d.discardOutbox).toHaveBeenCalledWith("owner-1")
    expect(d.removeOwner).toHaveBeenCalledWith("owner-1")
    expect(d.discardFeatureUse).toHaveBeenCalledWith("owner-1")
    expect(store.removed).toEqual(["fretmonk-owner"])
  })

  it("a failing feature-use discard blocks nothing, and a failing earlier step does not block it", async () => {
    const failing = deps({
      discardFeatureUse: async () => {
        throw new Error("boom")
      },
    })
    await expect(discardOwnerData("owner-1", failing.deps)).resolves.toBeUndefined()
    expect(failing.deps.discardOutbox).toHaveBeenCalled()
    expect(failing.deps.removeOwner).toHaveBeenCalled()
    expect(failing.store.removed).toEqual(["fretmonk-owner"])

    const earlier = deps({
      discardOutbox: async () => {
        throw new Error("boom")
      },
    })
    await discardOwnerData("owner-1", earlier.deps)
    expect(earlier.deps.discardFeatureUse).toHaveBeenCalledWith("owner-1")
  })

  it("keeps the marker of another owner", async () => {
    const {deps: d, store} = deps({}, "owner-2")
    await discardOwnerData("owner-1", d)
    expect(store.removed).toEqual([])
  })

  it("never throws and still runs the remaining steps", async () => {
    const {deps: d, store} = deps({
      discardOutbox: async () => {
        throw new Error("boom")
      },
      removeOwner: async () => {
        throw new Error("boom")
      },
    })
    await expect(discardOwnerData("owner-1", d)).resolves.toBeUndefined()
    expect(store.removed).toEqual(["fretmonk-owner"])
  })

  it("does nothing without an owner", async () => {
    const {deps: d} = deps()
    await discardOwnerData(null, d)
    expect(d.discardOutbox).not.toHaveBeenCalled()
  })
})

describe("AccountDelete hook", () => {
  let hook: AccountDeleteHook
  let fetchMock: ReturnType<typeof vi.fn>
  let assign: ReturnType<typeof vi.fn>

  const flush = async () => {
    for (let i = 0; i < 10; i++) await new Promise(resolve => setTimeout(resolve, 0))
  }
  const type = (text: string) => {
    field().value = text
    field().dispatchEvent(new Event("input"))
  }
  const submit = () => form().dispatchEvent(new Event("submit", {cancelable: true}))
  const reply = (status: number, body: unknown = {}) => ({status, json: async () => body}) as Response

  beforeEach(() => {
    document.body.innerHTML = html
    document.body.dataset.userId = "owner-1"
    fetchMock = vi.fn()
    assign = vi.fn()
    vi.stubGlobal("fetch", fetchMock)
    vi.stubGlobal("location", {assign})
    discardOwner.mockClear()
    removeOwner.mockClear()
    outboxStop.mockClear()
    hook = {...AccountDelete, el: form()} as AccountDeleteHook
    hook.mounted()
  })

  afterEach(() => {
    hook.destroyed()
    delete document.body.dataset.userId
    vi.restoreAllMocks()
    vi.unstubAllGlobals()
  })

  it("starts idle with the submit disabled", () => {
    expect(form().dataset.deleteState).toBe("idle")
    expect(submitButton().disabled).toBe(true)
    expect(submitButton().dataset.armed).toBe("false")
  })

  it("arms on the word and announces it, then disarms", () => {
    type("delete")
    expect(form().dataset.deleteState).toBe("armed")
    expect(submitButton().disabled).toBe(false)
    expect(submitButton().dataset.armed).toBe("true")
    expect(el("account-delete-status").textContent).toBe("Ready")

    type("delet")
    expect(form().dataset.deleteState).toBe("idle")
    expect(submitButton().disabled).toBe(true)
  })

  it("never posts without a match", async () => {
    type("nope")
    submit()
    await flush()
    expect(fetchMock).not.toHaveBeenCalled()
  })

  it("posts the form, discards device data and goes to the redirect on 200", async () => {
    fetchMock.mockResolvedValue(reply(200, {status: "deleted", redirect: "/sign-in"}))
    type("DELETE")
    submit()
    expect(form().dataset.deleteState).toBe("busy")
    expect(el("account-delete-busy").hidden).toBe(false)
    expect(el("account-delete-status").textContent).toBe("Deleting")
    await flush()

    const [url, init] = fetchMock.mock.calls[0]
    expect(url).toBe("/account/delete")
    expect(init.method).toBe("POST")
    expect(init.headers["x-csrf-token"]).toBe("tok")
    expect(String(init.body)).toBe("confirmation=DELETE")
    expect(discardOwner).toHaveBeenCalledWith("owner-1")
    expect(removeOwner).toHaveBeenCalledWith("owner-1")
    expect(outboxStop).toHaveBeenCalled()
    expect(assign).toHaveBeenCalledWith("/sign-in")
  })

  it("ignores repeated submits while busy", async () => {
    fetchMock.mockResolvedValue(reply(200))
    type("DELETE")
    submit()
    submit()
    await flush()
    expect(fetchMock).toHaveBeenCalledTimes(1)
  })

  it("goes to sign-in without discarding on 401", async () => {
    fetchMock.mockResolvedValue(reply(401))
    type("DELETE")
    submit()
    await flush()
    expect(assign).toHaveBeenCalledWith("/sign-in")
    expect(discardOwner).not.toHaveBeenCalled()
  })

  it("marks the field invalid on 422 and returns to the match state", async () => {
    fetchMock.mockResolvedValue(reply(422))
    type("DELETE")
    submit()
    await flush()
    expect(field().getAttribute("aria-invalid")).toBe("true")
    expect(el("account-delete-mismatch").textContent).toBe("No match")
    expect(assign).not.toHaveBeenCalled()
    type("DELETE")
    expect(field().hasAttribute("aria-invalid")).toBe(false)
  })

  it("shows the error and focuses retry on 503, then retries", async () => {
    fetchMock.mockResolvedValueOnce(reply(503)).mockResolvedValueOnce(reply(200))
    type("DELETE")
    submit()
    await flush()
    expect(form().dataset.deleteState).toBe("failed")
    expect(el("account-delete-error").hidden).toBe(false)
    expect(assign).not.toHaveBeenCalled()

    el("account-delete-retry").click()
    await flush()
    expect(fetchMock).toHaveBeenCalledTimes(2)
    expect(assign).toHaveBeenCalledWith("/sign-in")
  })

  it("treats a network error as a failure", async () => {
    fetchMock.mockRejectedValue(new Error("network"))
    type("DELETE")
    submit()
    await flush()
    expect(form().dataset.deleteState).toBe("failed")
  })

  it("returns to the failed state when the word is cleared, then to idle", async () => {
    fetchMock.mockResolvedValue(reply(503))
    type("DELETE")
    submit()
    await flush()
    expect(form().dataset.deleteState).toBe("failed")
    expect(submitButton().disabled).toBe(false)

    type("DEL")
    expect(form().dataset.deleteState).toBe("idle")
    expect(el("account-delete-error").hidden).toBe(true)
    expect(submitButton().disabled).toBe(true)
  })

  it("disables the submit while offline and restores the armed state when back online", () => {
    type("DELETE")
    window.dispatchEvent(new Event("offline"))
    expect(form().dataset.deleteState).toBe("offline")
    expect(submitButton().disabled).toBe(true)
    expect(el("account-delete-offline").hidden).toBe(false)
    expect(el("account-delete-status").textContent).toBe("Offline")

    window.dispatchEvent(new Event("online"))
    expect(form().dataset.deleteState).toBe("armed")
    expect(submitButton().disabled).toBe(false)
    expect(el("account-delete-offline").hidden).toBe(true)
  })

  it("moves a busy request to offline when the connection drops during it", async () => {
    let resolve!: (value: Response) => void
    fetchMock.mockReturnValue(new Promise<Response>(r => (resolve = r)))
    type("DELETE")
    submit()
    expect(form().dataset.deleteState).toBe("busy")

    window.dispatchEvent(new Event("offline"))
    expect(form().dataset.deleteState).toBe("offline")
    expect(submitButton().disabled).toBe(true)

    window.dispatchEvent(new Event("online"))
    expect(form().dataset.deleteState).toBe("failed")
    resolve(reply(503))
    await flush()
  })

  it("re-reads the word after a language switch", () => {
    type("EXCLUIR")
    expect(form().dataset.deleteState).toBe("idle")
    form().dataset.confirmWord = "EXCLUIR"
    hook.updated()
    expect(form().dataset.deleteState).toBe("armed")
  })
})
