// Export screen hook (contracts/ui-export-screen.md § 3). It posts the real form with `fetch`,
// saves the response as a file and owns the state attributes of the controls. Texts stay
// server-rendered: the hook only reads the announcements from `data-*` attributes.

export type ExportState = "idle" | "busy" | "failed" | "offline"

// Whether a submit starts an export: never while one runs or while offline (FR-014).
export const canStart = (state: ExportState): boolean => state === "idle" || state === "failed"

// The state after the connection changes; `previous` is what comes back when it returns.
export function connectionChanged(state: ExportState, previous: ExportState, online: boolean): {state: ExportState; previous: ExportState} {
  if (!online) return state === "offline" ? {state, previous} : {state: "offline", previous: state === "busy" ? "failed" : state}
  return state === "offline" ? {state: previous, previous} : {state, previous}
}

// The file name from a `content-disposition` header, or the UTC-date fallback.
export function filenameFrom(header: string | null, now: Date = new Date()): string {
  const match = header?.match(/filename="?([^";]+)"?/i)
  return match?.[1] ?? `fretmonk-data-${now.toISOString().slice(0, 10)}.json`
}

export type DataExportHook = {
  el: HTMLElement
  state?: ExportState
  previous?: ExportState
  onSubmit?: (event: Event) => void
  onRetry?: () => void
  onOnline?: () => void
  onOffline?: () => void
  mounted: () => void
  updated: () => void
  destroyed: () => void
  disconnected: () => void
  reconnected: () => void
}

const part = (hook: DataExportHook, id: string) => hook.el.querySelector<HTMLElement>(`#${id}`)

function render(hook: DataExportHook): void {
  const state = hook.state ?? "idle"
  const locked = state === "busy" || state === "offline"
  hook.el.setAttribute("data-export-state", state)

  const submit = part(hook, "data-export-submit") as HTMLButtonElement | null
  if (submit) {
    submit.disabled = locked
    submit.setAttribute("aria-disabled", String(locked))
    submit.setAttribute("aria-busy", String(state === "busy"))
  }

  const visible: Record<string, ExportState> = {"data-export-busy": "busy", "data-export-error": "failed", "data-export-offline": "offline"}
  for (const [id, shownIn] of Object.entries(visible)) {
    const el = part(hook, id)
    if (el) el.hidden = state !== shownIn
  }
}

function setState(hook: DataExportHook, state: ExportState): void {
  hook.state = state
  render(hook)
}

function announce(hook: DataExportHook, attribute: "busyText" | "doneText"): void {
  const status = part(hook, "data-export-status")
  if (status) status.textContent = status.dataset[attribute] ?? ""
}

function save(blob: Blob, filename: string): void {
  const url = URL.createObjectURL(blob)
  const link = document.createElement("a")
  link.href = url
  link.download = filename
  link.hidden = true
  document.body.appendChild(link)
  link.click()
  link.remove()
  URL.revokeObjectURL(url)
}

async function run(hook: DataExportHook): Promise<void> {
  if (!canStart(hook.state ?? "idle")) return
  setState(hook, "busy")
  announce(hook, "busyText")

  const token = document.querySelector("meta[name='csrf-token']")?.getAttribute("content") ?? ""
  try {
    const response = await fetch(hook.el.getAttribute("action") ?? "/account/export", {
      method: "POST",
      headers: {"x-csrf-token": token, accept: "application/json"},
      credentials: "same-origin",
    })

    if (response.status === 401) {
      window.location.assign(hook.el.dataset.signinUrl ?? "/sign-in")
      return
    }
    if (response.status !== 200) throw new Error(`export ${response.status}`)

    save(await response.blob(), filenameFrom(response.headers.get("content-disposition")))
    setState(hook, navigator.onLine ? "idle" : "offline")
    announce(hook, "doneText")
  } catch {
    setState(hook, navigator.onLine ? "failed" : "offline")
    if (!navigator.onLine) hook.previous = "failed"
    part(hook, "data-export-submit")?.focus()
  }
}

function connection(hook: DataExportHook, online: boolean): void {
  const next = connectionChanged(hook.state ?? "idle", hook.previous ?? "idle", online)
  hook.previous = next.previous
  setState(hook, next.state)
}

export const DataExport = {
  mounted(this: DataExportHook) {
    const hook = this
    hook.previous = "idle"
    hook.state = navigator.onLine ? "idle" : "offline"
    render(hook)

    hook.onSubmit = event => {
      event.preventDefault()
      void run(hook)
    }
    hook.onRetry = () => void run(hook)
    hook.onOnline = () => connection(hook, true)
    hook.onOffline = () => connection(hook, false)

    hook.el.addEventListener("submit", hook.onSubmit)
    part(hook, "data-export-retry")?.addEventListener("click", hook.onRetry)
    window.addEventListener("online", hook.onOnline)
    window.addEventListener("offline", hook.onOffline)
  },

  updated(this: DataExportHook) {
    render(this)
  },

  disconnected(this: DataExportHook) {
    connection(this, false)
  },

  reconnected(this: DataExportHook) {
    connection(this, navigator.onLine)
  },

  destroyed(this: DataExportHook) {
    if (this.onSubmit) this.el.removeEventListener("submit", this.onSubmit)
    if (this.onOnline) window.removeEventListener("online", this.onOnline)
    if (this.onOffline) window.removeEventListener("offline", this.onOffline)
  },
}
