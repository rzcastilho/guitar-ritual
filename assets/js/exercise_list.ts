// The `ExerciseList` hook of `#exercises-region` (contracts/live-events.md § 1).
//
// The server renders the rows; this hook only adds the loading presentation: a filter change or a
// reconnect starts a `LoadState` (skeleton after 300 ms), `exercises:loaded` ends it, and a reply
// that never comes within 10 s shows the failure block whose "Try again" asks for the list again.

import {t} from "./i18n/catalog"
import {LoadState} from "./states/load_state"
import {listSkeleton, loadFailed} from "./states/skeleton"

const FILTER_FORM = "exercise-filter-form"
// The search field's `phx-debounce`: the request leaves this long after the last keystroke, so the
// 300 ms skeleton delay is counted from then, not from the keystroke.
const SEARCH_DEBOUNCE_MS = 200

type HookContext = {
  el: HTMLElement
  pushEvent: (event: string, payload: object) => void
  handleEvent: (event: string, callback: (payload: {status: string}) => void) => void
  load?: LoadState
  cleanup?: () => void
}

export const ExerciseList = {
  mounted(this: HookContext) {
    const load = new LoadState({
      region: this.el,
      label: t("state.loading.exercises"),
      skeleton: () => listSkeleton(6),
      failure: () => loadFailed("exercises", "exercises", () => {
        load.start()
        this.pushEvent("retry_load", {})
      }),
    })
    this.load = load

    let typing: ReturnType<typeof setTimeout> | undefined
    const inForm = (event: Event) => event.target instanceof Element && !!event.target.closest(`#${FILTER_FORM}`)
    const onInput = (event: Event) => {
      if (!inForm(event)) return
      clearTimeout(typing)
      typing = setTimeout(() => load.start(), SEARCH_DEBOUNCE_MS)
    }
    // Only the category select: the search field's own `change` fires on blur (for instance when the
    // failure block takes focus) and carries nothing new after its `input` events.
    const onChange = (event: Event) => {
      if (!inForm(event) || !(event.target instanceof HTMLSelectElement)) return
      clearTimeout(typing)
      load.start()
    }
    document.addEventListener("input", onInput)
    document.addEventListener("change", onChange)
    this.handleEvent("exercises:loaded", () => load.succeed())

    this.cleanup = () => {
      clearTimeout(typing)
      document.removeEventListener("input", onInput)
      document.removeEventListener("change", onChange)
      load.destroy()
    }
  },

  reconnected(this: HookContext) {
    this.load?.start()
  },

  destroyed(this: HookContext) {
    this.cleanup?.()
  },
}
