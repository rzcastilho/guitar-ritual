// "Install app" entry of the account menu (contracts/ui-install-entry.md, data-model.md § 3).
// Module memory only: no push event, no request and no storage write (FR-019). The listeners are
// registered at module load because the browser fires `beforeinstallprompt` once, early, and the
// account menu may not be mounted yet.

export type InstallMode = "hidden" | "prompt" | "manual"

type InstallChoice = {outcome: "accepted" | "dismissed"}

export type InstallOffer = Event & {
  prompt: () => Promise<void>
  userChoice: Promise<InstallChoice>
}

type InstallState = {
  deferred: InstallOffer | null
  installedThisLoad: boolean
  expanded: boolean
}

const state: InstallState = {deferred: null, installedThisLoad: false, expanded: false}

const hooks = new Set<InstallAppHook>()

export const standalone = (): boolean =>
  (typeof window.matchMedia === "function" && window.matchMedia("(display-mode: standalone)").matches) ||
  (navigator as Navigator & {standalone?: boolean}).standalone === true

// The derived mode of the state machine.
export function modeOf(): InstallMode {
  if (standalone() || state.installedThisLoad) return "hidden"
  return state.deferred ? "prompt" : "manual"
}

// Forget everything this page load learned (tests only).
export function resetInstall(): void {
  state.deferred = null
  state.installedThisLoad = false
  state.expanded = false
}

export type InstallAppHook = {
  el: HTMLElement
  observer?: MutationObserver
  onClick?: () => void
  mounted: () => void
  updated: () => void
  reconnected: () => void
  destroyed: () => void
}

const part = (hook: InstallAppHook, id: string) => hook.el.querySelector<HTMLElement>(`#${id}`)

function apply(hook: InstallAppHook): void {
  const mode = modeOf()
  const button = part(hook, "account-install-button")
  const panel = part(hook, "account-install-help")

  hook.el.hidden = mode === "hidden"

  if (mode === "manual") button?.setAttribute("aria-expanded", String(state.expanded))
  else button?.removeAttribute("aria-expanded")

  if (panel) panel.hidden = !(mode === "manual" && state.expanded)
}

const applyAll = () => hooks.forEach(apply)

async function choose(): Promise<void> {
  const mode = modeOf()

  if (mode === "manual") {
    state.expanded = !state.expanded
    applyAll()
    return
  }
  if (mode !== "prompt" || !state.deferred) return

  // An offer can be used once: drop it before asking.
  const offer = state.deferred
  state.deferred = null
  try {
    await offer.prompt()
    const {outcome} = await offer.userChoice
    if (outcome === "accepted") state.installedThisLoad = true
  } catch {
    // The dialog could not be shown: the entry falls back to the explanation.
  }
  applyAll()
}

const collapse = () => {
  if (!state.expanded) return
  state.expanded = false
  applyAll()
}

if (typeof window !== "undefined") {
  window.addEventListener("beforeinstallprompt", event => {
    event.preventDefault()
    state.deferred = event as InstallOffer
    applyAll()
  })
  window.addEventListener("appinstalled", () => {
    state.installedThisLoad = true
    state.deferred = null
    applyAll()
  })
}

export const InstallApp = {
  mounted(this: InstallAppHook) {
    const hook = this
    hooks.add(hook)

    hook.onClick = () => void choose()
    part(hook, "account-install-button")?.addEventListener("click", hook.onClick)

    // The menu closes through `Phoenix.LiveView.JS` (trigger, click-away, Escape): watch its panel.
    const menu = hook.el.closest<HTMLElement>("#account-menu-panel")
    if (menu) {
      hook.observer = new MutationObserver(() => {
        if (menu.hidden) collapse()
      })
      hook.observer.observe(menu, {attributes: true, attributeFilter: ["hidden"]})
    }

    apply(hook)
  },

  updated(this: InstallAppHook) {
    apply(this)
  },

  reconnected(this: InstallAppHook) {
    apply(this)
  },

  destroyed(this: InstallAppHook) {
    hooks.delete(this)
    this.observer?.disconnect()
    if (this.onClick) part(this, "account-install-button")?.removeEventListener("click", this.onClick)
  },
}
