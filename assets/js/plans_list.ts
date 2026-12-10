// The `PlansList` hook of `#plans-region` on "Meus planos" (contracts/ui-contract.md § 5).
//
// The server renders the rows. This hook only binds the two-press delete buttons of the rows
// (two_press_delete.ts): the first press arms, the second pushes `delete_plan`, and the reply
// removes the row. Focus then goes to the next row's "Abrir" link, else the previous one, else
// the page heading.

import {bindTwoPressDelete} from "./two_press_delete"

const ROW_OPEN = ".plans-row-actions a"

/** The first "Abrir" link of the row after `row`, else the one before it, else null. */
function neighborOpen(row: Element | null): HTMLElement | null {
  const open = (el: Element | null) => el?.querySelector<HTMLElement>(ROW_OPEN) ?? null
  return open(row?.nextElementSibling ?? null) ?? open(row?.previousElementSibling ?? null)
}

type HookContext = {
  el: HTMLElement
  pushEvent: (event: string, payload: object, reply?: (reply: Record<string, unknown>) => void) => void
  cleanup?: () => void
}

export const PlansList = {
  mounted(this: HookContext) {
    // The row's neighbors are read when the delete is pressed, before the reply removes the row.
    let focusAfterDelete: HTMLElement | null = null
    this.cleanup = bindTwoPressDelete(this.el, {
      pushEvent: (event, payload, reply) => {
        if (event === "delete_plan") {
          const button = this.el.querySelector(`[data-two-press-delete][data-plan-id="${(payload as {plan_id: string}).plan_id}"]`)
          focusAfterDelete = neighborOpen(button?.closest("li") ?? null)
        }
        this.pushEvent(event, payload, reply)
      },
      announce: (text) => {
        const el = document.getElementById("plans-announcer")
        if (el) el.textContent = text
      },
      failedMessage: this.el.dataset.failedMessage ?? "",
      onDeleted: () => {
        const target = focusAfterDelete?.isConnected ? focusAfterDelete : document.getElementById("plans-heading")
        target?.focus()
        focusAfterDelete = null
      },
    })
  },

  destroyed(this: HookContext) {
    this.cleanup?.()
  },
}
