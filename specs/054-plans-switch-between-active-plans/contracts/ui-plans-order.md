# Contract: UI of the switcher, Move up / Move down and the Practice link

DOM ids are the test contract (AGENTS.md: tests use element ids). Texts: [ui-text.md](./ui-text.md).

## Plan screen (`/plan`, `/plan/:id`, `FretmonkWeb.PlanLive`)

Rendered inside the existing page header, below the plan name.

| Element | Id / attributes | Rule |
|---|---|---|
| Switcher | `<nav id="plan-switcher" aria-label={plan.switcher.label}>` | present iff some active plan ≠ shown plan (FR-001) |
| List | `<ul id="plan-switcher-list">` | active plans in effective order |
| Entry | `<.link id="plan-switcher-<plan_id>" navigate={~p"/plan/<plan_id>"}>` | shown plan: `aria-current="page"`, visible "Current" mark `#plan-switcher-current`, selected state (02 §2); other entries: no `aria-current` |
| Inactive shown plan | — | no entry has `aria-current` (FR-002) |

Behaviour: following an entry is a LiveView `navigate` (history push; Back and reload work,
FR-003). With unsaved block changes the existing leave guard (`assets/js/leave_guard.ts`,
dialog `#plan-leave-dialog` installed by `assets/js/plan/board.ts`) intercepts the click; Stay
keeps the changes, Leave anyway follows the link (FR-004). Touch targets 44 points; focus ring
from the design system.

## Plans screen (`/plans`, `FretmonkWeb.PlansLive`)

Per active row `plans-<plan_id>`, only when `active_count >= 2`:

| Element | Id / attributes | Rule |
|---|---|---|
| Move up | `<button id="plans-move-up-<plan_id>" phx-click="move_plan" phx-value-plan_id phx-value-direction="up" phx-value-request_id>` | first row: `aria-disabled="true"`, `aria-describedby="plans-move-up-hint-<plan_id>"` ("Already first"); click ignored |
| Move down | `<button id="plans-move-down-<plan_id>" ... phx-value-direction="down">` | last row: `aria-disabled="true"`, hint "Already last" |
| List hook | `#plans-list` gains `phx-hook=".KeepOrderFocus"` (colocated) | after re-stream, re-focuses the pressed button id; `handleEvent("plans:announce")` writes `text` into `#plans-announcer` |
| Announcement | server `push_event("plans:announce", %{text})`, written by `.KeepOrderFocus` into the existing `#plans-announcer` (`role="status"`, `phx-update="ignore"`, so never server-rendered) | "%{name} moved to position %{position} of %{count}" |
| Stale notice | existing `#plans-action-status` | `{:stale, _}` → "The list changed. Here is the current order."; list re-streamed |
| Offline | LiveView disconnected: buttons are `phx-click` only, so nothing changes; the existing connection notice of the app shell tells the user to retry when back online |

Event: `handle_event("move_plan", %{"plan_id", "direction", "request_id"}, socket)` calls
`Plans.move_plan/4` and re-streams the rows in every outcome.

## Practice (`/practice`, `FretmonkWeb.PracticeLive`)

| Element | Id | Rule |
|---|---|---|
| Change order link | `<.link id="practice-plan-order-link" navigate={~p"/plans"}>` | present iff `Plans.active_count/1 >= 2` (FR-010a); text link (02 §6.5) |

Plan groups keep their existing ids and render in effective order.
