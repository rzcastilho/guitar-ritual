// The `ExerciseList` hook of `#exercises-region` (contracts/live-events.md § 1).
//
// The server renders the rows; this hook only adds the loading presentation: a filter change or a
// reconnect starts a `LoadState` (skeleton after 300 ms), `exercises:loaded` ends it, and a reply
// that never comes within 10 s shows the failure block whose "Try again" asks for the list again.
// It also binds the two-press delete buttons of the rows (two_press_delete.ts).

import {t} from "./i18n/catalog"
import {bindTwoPressDelete} from "./two_press_delete"
import {LoadState} from "./states/load_state"
import {listSkeleton, loadFailed} from "./states/skeleton"

const FILTER_FORM = "exercise-filter-form"
// The origin options, the category chips and the "Clear filters" button change the filter by click.
const FILTER_BUTTONS = "#exercise-origin-filter button, #exercise-category-chips button, #clear-filters"
// The search field's `phx-debounce`: the request leaves this long after the last keystroke, so the
// 300 ms skeleton delay is counted from then, not from the keystroke.
const SEARCH_DEBOUNCE_MS = 200
const ROW_ACTION = ".exercise-row-col-actions a"

/** The first action of the row after `row`, else the one before it, else null. */
function neighborAction(row: Element | null): HTMLElement | null {
  const action = (el: Element | null) => el?.querySelector<HTMLElement>(ROW_ACTION) ?? null
  return action(row?.nextElementSibling ?? null) ?? action(row?.previousElementSibling ?? null)
}

type HookContext = {
  el: HTMLElement
  pushEvent: (event: string, payload: object, reply?: (reply: Record<string, unknown>) => void) => void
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
    // A chip or Clear press asks the server at once. The search field's own `change` is ignored: it
    // fires on blur (for instance when the failure block takes focus) and carries nothing new.
    const onClick = (event: Event) => {
      if (!(event.target instanceof Element) || !event.target.closest(FILTER_BUTTONS)) return
      clearTimeout(typing)
      load.start()
    }
    // The row's neighbors are read when the delete is pressed, before the reply removes the row.
    let focusAfterDelete: HTMLElement | null = null
    const announcer = () => document.getElementById("exercises-announcer")
    const unbindDelete = bindTwoPressDelete(this.el, {
      pushEvent: (event, payload, reply) => {
        if (event === "delete_exercise") {
          const button = this.el.querySelector(`[data-two-press-delete][data-exercise-id="${(payload as {id: string}).id}"]`)
          focusAfterDelete = neighborAction(button?.closest("li") ?? null)
        }
        this.pushEvent(event, payload, reply)
      },
      announce: (text) => {
        const el = announcer()
        if (el) el.textContent = text
      },
      failedMessage: this.el.dataset.failedMessage ?? "",
      onDeleted: () => {
        const target = focusAfterDelete?.isConnected ? focusAfterDelete : document.getElementById("exercises-heading")
        target?.focus()
        focusAfterDelete = null
      },
    })
    document.addEventListener("input", onInput)
    document.addEventListener("click", onClick)
    this.handleEvent("exercises:loaded", () => load.succeed())

    this.cleanup = () => {
      unbindDelete()
      clearTimeout(typing)
      document.removeEventListener("input", onInput)
      document.removeEventListener("click", onClick)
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
