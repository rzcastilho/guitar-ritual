// Theme application (contracts/theme-application.md § 3). Colors come from tokens.css; this module
// only sets the `data-theme` / `data-theme-preference` attributes and keeps color transitions off
// while a switch happens.

import {onLanguageChanged, t} from "./i18n/catalog"
import {renderIndicator, SAVED_VISIBLE_MS} from "./states/save_indicator"

export type ThemePreference = "system" | "dark" | "light"

const root = () => document.documentElement

// Sets `data-theme-switching` for two animation frames so no color animates across the switch.
// A system switch applies through the `prefers-color-scheme` rules before its change event runs, so
// a style read in between can already have started color transitions: reading layout here applies
// the styles with transitions off, which cancels any that started.
function withoutTransitions(change: () => void): void {
  const el = root()
  el.setAttribute("data-theme-switching", "")
  change()
  void el.offsetWidth
  requestAnimationFrame(() => requestAnimationFrame(() => el.removeAttribute("data-theme-switching")))
}

function setAttributes(pref: ThemePreference): void {
  const el = root()
  if (pref === "system") el.removeAttribute("data-theme")
  else el.setAttribute("data-theme", pref)
  el.setAttribute("data-theme-preference", pref)
}

// Window color (spec 064, contracts/app-manifest.md): dark / light -> one `theme-color` tag, system ->
// two media-scoped tags. The values are read from the first tag's `data-theme-color-*` attributes
// (written by the server from the design tokens), never from literals here.
function setThemeColor(pref: ThemePreference): void {
  const first = document.head.querySelector<HTMLMetaElement>('meta[name="theme-color"]')
  const dark = first?.dataset.themeColorDark
  const light = first?.dataset.themeColorLight
  if (!first || !dark || !light) return

  const make = (content: string, media?: string): HTMLMetaElement => {
    const meta = document.createElement("meta")
    meta.setAttribute("name", "theme-color")
    meta.setAttribute("content", content)
    if (media) meta.setAttribute("media", media)
    return meta
  }

  const tags =
    pref === "system"
      ? [make(dark, "(prefers-color-scheme: dark)"), make(light, "(prefers-color-scheme: light)")]
      : [make(pref === "dark" ? dark : light)]
  tags[0].dataset.themeColorDark = dark
  tags[0].dataset.themeColorLight = light

  const old = Array.from(document.head.querySelectorAll('meta[name="theme-color"]'))
  old.forEach(meta => meta.remove())
  document.head.append(...tags)
}

export function applyPreference(pref: ThemePreference): void {
  withoutTransitions(() => setAttributes(pref))
  setThemeColor(pref)
}

export function initTheme(): void {
  const query = window.matchMedia("(prefers-color-scheme: light)")
  // The browser switches the system theme itself; the window only silences transitions.
  query.addEventListener("change", () => withoutTransitions(() => {}))
}

// --- Account menu control (contracts/ui-theme-control.md, live-events.md) ---

const SAVING_DELAY_MS = 300
const REPLY_TIMEOUT_MS = 5000
const VISIT_COOKIE = "_fm_theme_visit"
const VISIT_MAX_AGE_S = 10

const isPreference = (value: unknown): value is ThemePreference =>
  value === "system" || value === "dark" || value === "light"

type Reply = {ok: boolean; theme?: string; seq?: number}

export type ThemeControlHook = {
  el: HTMLElement
  pushEvent: (event: string, payload: object, onReply?: (reply: Reply) => void) => unknown
  unsaved?: boolean
  timeoutTimer?: ReturnType<typeof setTimeout>
  seq?: number
  selected?: ThemePreference
  savingTimer?: ReturnType<typeof setTimeout>
  savedTimer?: ReturnType<typeof setTimeout>
  cleanup?: () => void
  announced?: boolean
  mounted: () => void
  destroyed: () => void
}

function currentPreference(): ThemePreference {
  const value = root().dataset.themePreference
  return isPreference(value) ? value : "system"
}

// The visit override (data-model.md § 3): carries an unsaved choice across a full-document navigation.
function writeVisitCookie(pref: ThemePreference): void {
  const userId = document.body.dataset.userId
  if (!userId) return
  const secure = location.protocol === "https:" ? "; Secure" : ""
  document.cookie = `${VISIT_COOKIE}=${userId}.${pref}; Path=/; Max-Age=${VISIT_MAX_AGE_S}; SameSite=Lax${secure}`
}

function clearVisitCookie(): void {
  document.cookie = `${VISIT_COOKIE}=; Path=/; Max-Age=0; Expires=Thu, 01 Jan 1970 00:00:00 GMT; SameSite=Lax`
}

// LiveView supplies `el` and `pushEvent` on the hook instance; declaring them here would overwrite its own.
export const ThemeControl = {
  mounted(this: ThemeControlHook) {
    const hook = this
    const items = Array.from(hook.el.querySelectorAll<HTMLButtonElement>("[data-theme-value]"))
    const status = hook.el.querySelector<HTMLElement>("#theme-save-status")
    const announcement = hook.el.querySelector<HTMLElement>("#theme-announcement")
    hook.seq = 0
    hook.selected = currentPreference()

    const press = (pref: ThemePreference) => {
      for (const item of items) item.setAttribute("aria-pressed", String(item.dataset.themeValue === pref))
    }

    const show = (node: HTMLElement | null) => {
      if (!status) return
      status.replaceChildren(...(node ? [node] : []))
    }

    const clearTimers = () => {
      clearTimeout(hook.savingTimer)
      clearTimeout(hook.savedTimer)
      clearTimeout(hook.timeoutTimer)
    }

    // `html[data-theme-unsaved]` outlives this hook, so a remount after a live navigation resumes it.
    const setUnsaved = (unsaved: boolean) => {
      hook.unsaved = unsaved
      if (unsaved) root().setAttribute("data-theme-unsaved", "")
      else {
        root().removeAttribute("data-theme-unsaved")
        clearVisitCookie()
      }
    }

    // Which indicator is on screen, so a language change can draw it again.
    let shown: "saving" | "saved" | "not_saved" | null = null
    const showState = (state: "saving" | "saved" | "not_saved" | null) => {
      shown = state
      show(state ? renderIndicator(state, "theme-save-retry") : null)
    }

    const showNotSaved = () => {
      setUnsaved(true)
      showState("not_saved")
    }

    const fail = (seq: number) => {
      if (hook.seq !== seq) return
      clearTimers()
      showNotSaved()
    }

    const save = (pref: ThemePreference) => {
      const seq = (hook.seq = (hook.seq ?? 0) + 1)
      clearTimers()
      hook.savingTimer = setTimeout(() => {
        if (hook.seq === seq) showState("saving")
      }, SAVING_DELAY_MS)

      hook.timeoutTimer = setTimeout(() => fail(seq), REPLY_TIMEOUT_MS)

      const onReply = (reply: Reply) => {
        // Only the reply of the latest request may change the indicator.
        if (reply.seq !== hook.seq) return
        clearTimers()
        if (!reply.ok) return showNotSaved()
        setUnsaved(false)
        showState("saved")
        hook.savedTimer = setTimeout(() => showState(null), SAVED_VISIBLE_MS)
      }

      // A LiveView that is not connected throws or rejects instead of replying.
      try {
        const result = hook.pushEvent("theme:set", {theme: pref, seq}, onReply)
        if (result instanceof Promise) result.catch(() => fail(seq))
      } catch {
        fail(seq)
      }
    }

    const onClick = (event: Event) => {
      const retry = (event.target as Element).closest("#theme-save-retry")
      if (retry && hook.selected) return save(hook.selected)
      const item = (event.target as Element).closest<HTMLElement>("[data-theme-value]")
      const value = item?.dataset.themeValue
      if (!isPreference(value) || value === hook.selected) return
      hook.selected = value
      applyPreference(value)
      press(value)
      hook.announced = true
      if (announcement) announcement.textContent = t(`theme.announce.${value}`)
      save(value)
    }

    // While unsaved, a same-origin link click may become a full load: keep the choice for it.
    const onLinkClick = (event: Event) => {
      if (!hook.unsaved || !hook.selected) return
      const link = (event.target as Element).closest<HTMLAnchorElement>('a[href^="/"]')
      if (link) writeVisitCookie(hook.selected)
    }

    const onLoadingStop = () => {
      if (hook.unsaved) clearVisitCookie()
    }

    press(hook.selected)
    if (root().hasAttribute("data-theme-unsaved")) showNotSaved()
    hook.el.addEventListener("click", onClick)
    document.addEventListener("click", onLinkClick, true)
    window.addEventListener("phx:page-loading-stop", onLoadingStop)
    const offLanguage = onLanguageChanged(() => {
      if (shown) showState(shown)
      if (hook.announced && announcement && hook.selected) announcement.textContent = t(`theme.announce.${hook.selected}`)
    })
    hook.cleanup = () => {
      offLanguage()
      hook.el.removeEventListener("click", onClick)
      document.removeEventListener("click", onLinkClick, true)
      window.removeEventListener("phx:page-loading-stop", onLoadingStop)
      clearTimers()
    }
  },

  destroyed(this: ThemeControlHook) {
    this.cleanup?.()
  },
} as unknown as ThemeControlHook
