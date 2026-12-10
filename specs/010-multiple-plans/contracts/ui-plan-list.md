# Contract: Plan screen (plan list, selected plan, management actions) and Practice no-active state

Extends `specs/005-weekly-plan/contracts/ui-plan-screen.md` and
`specs/006-daily-session/contracts/ui-practice-screen.md`. DOM ids are the test contract
(LiveViewTest `element/2`, Playwright locators). All text comes from Gettext (`default` domain
for UI, `errors` domain for validation keys) in `pt_BR` and `en`; user names are escaped plain
text marked `data-user-data`.

## 1. Routes

| Route | Live action | Behaviour |
|---|---|---|
| `GET /plan` | `PlanLive :index` | default selection (active plan, else most recently changed, else empty state) |
| `GET /plan/:id` | `PlanLive :show` | selected plan `:id`; malformed/missing/foreign → flash `plan.not_found` + `push_patch` to `/plan` (`replace: true`) |

Both stay in the existing `live_session :plan` (authenticated, `current_scope`).

## 2. Layout

```text
#plan-heading (h1 = selected plan name, or page title in empty state)
#plan-header
  #plan-active-state      "Active plan" | "Not active"  (text, not colour)
  #plan-make-active       (only when selected ≠ active)
  #plan-rename  #plan-duplicate  #plan-delete
  #practice-today         link /practice (label per § 5)
  #plan-rename-form       (inline, shown after #plan-rename; also after duplicate)
#plan-list  (section, aria-labelledby="plan-list-heading")
  #plan-new               button → #plan-new-form (inline name form)
  #plan-no-active-notice  (role="status"; only when plans exist and none is active)
  ul#plan-items phx-update="stream"
    li#plans-<id>
      a#plan-select-<id>  patch /plan/<id>; aria-current="page" when selected
      span#plan-active-badge-<id> "Active"  (only on the active plan)
      button#plan-activate-<id> "Make active" (every non-active plan; aria-label includes name)
#plan-board-<id>  (005 board, now per plan) + library panel (unchanged)
#plan-delete-dialog (confirm_dialog)
#plan-empty + #create-plan (005 empty state, unchanged look; only with no plans)
```

Responsive: `#plan-list` is a side column at ≥ 1024 px and stacked above the week below that,
with an internal scroll (`max-height`) so 100 plans never push the week out of reach; works at
320–1920 px. Every interactive element ≥ 44 × 44 px with visible focus; reduced-motion respected
for any transition.

## 3. Events (LiveView, all server-rendered)

Each control carries its own `request_id` (UUID minted at render; re-minted after every completed
action — R-03).

| Event | Params | From | Success | Refusal |
|---|---|---|---|---|
| `create_plan` | `request_id` | `#create-plan` (empty state) | patch `/plan/<new>`; becomes active (no active plan) | flash `plan.error.limit` / `plan.error.action_failed` |
| `new_plan` | — | `#plan-new` | shows `#plan-new-form`, focus on name | — |
| `save_new_plan` | `plan[name]`, `request_id` | `#plan-new-form` | patch `/plan/<new>`; status `plan.status.created` | inline error `plan.error.name_required` / `name_too_long`; flash `plan.error.limit` |
| `validate_plan_name` | `plan[name]` | both name forms (`phx-change`) | inline errors | — |
| `rename_plan` / `save_rename` | `plan[name]`, `request_id` | `#plan-rename` / `#plan-rename-form` | heading, list and header show new name; status `plan.status.renamed` | inline errors; `:gone` → not-found flow |
| `duplicate_plan` | `request_id` | `#plan-duplicate` | patch `/plan/<copy>`, `#plan-rename-form` open with the copy name selected; status `plan.status.duplicated` | flash `plan.error.limit`; `:gone` |
| `ask_delete` | — | `#plan-delete` | opens `#plan-delete-dialog` naming the plan; adds `plan.delete.active_note` when active | — |
| `confirm_delete` | `request_id` | `#plan-delete-confirm` | patch `/plan` (or stay if another plan was selected); status `plan.status.deleted`; when it was active the notice appears | `:gone` → not-found flow |
| (cancel) | — | `#plan-delete-cancel` | dialog closes; nothing changes | — |
| `activate_plan` | `plan_id`, `request_id` | `#plan-activate-<id>`, `#plan-make-active` | list re-streamed (active first), badge moves; status `plan.status.activated` | `:gone` → not-found flow |
| `refresh_plans` | — | board after `plan_gone` | list reloaded; fallback selection | — |

**Not-found flow**: flash `plan.not_found`, list re-streamed, selection falls back to the default
when the selected plan is gone. **Failure flow**: flash `plan.error.action_failed`, nothing changed.

## 4. Practice screen delta (`PracticeLive`)

| State (`Plans.practice_status/1`) | Rendered |
|---|---|
| `:no_plans` | existing `#practice-no-plan` (006) with `#practice-no-plan-link` → `/plan` (empty state) |
| `:no_active` | **new** `#practice-no-active-plan`: `practice.no_active_plan` message and link `#practice-choose-plan` → `/plan#plan-list` |
| `:active` | existing `#practice-engine` hook; builds from the active plan |

## 5. "Practice today" label (`#practice-today`)

| Situation | Label key |
|---|---|
| selected plan is active | `plan.practice_today` (unchanged) |
| another plan is active | `plan.practice_today_active` — "Practice today: %{name}" (active plan's name) |
| no active plan | `plan.practice_today_choose` — "Practice today: choose an active plan" |

## 6. New catalog keys (PT and EN)

`plan.list.title`, `plan.list.new`, `plan.list.no_active_notice`, `plan.active_badge`,
`plan.state.active`, `plan.state.inactive`, `plan.make_active`, `plan.make_active_named`
(`%{name}`), `plan.rename`, `plan.rename.save`, `plan.rename.cancel`, `plan.duplicate`,
`plan.delete`, `plan.delete.title`, `plan.delete.body` (`%{name}`), `plan.delete.active_note`,
`plan.delete.confirm`, `plan.delete.cancel`, `plan.name.label`, `plan.new.save`,
`plan.new.cancel`, `plan.copy_name` (`%{name}`), `plan.practice_today_active` (`%{name}`),
`plan.practice_today_choose`, `plan.status.created`, `plan.status.renamed`,
`plan.status.duplicated`, `plan.status.deleted`, `plan.status.activated`,
`plan.status.plan_deleted`, `plan.not_found`, `plan.error.action_failed`,
`practice.no_active_plan`, `practice.choose_plan`; `errors` domain: `plan.error.name_required`,
`plan.error.name_too_long` (`%{limit}`), `plan.error.limit` (`%{limit}`, plural-aware via
`ngettext`). Client catalog (`assets/js/i18n/locales/*.json`): `plan.status.plan_deleted`.

## 7. Accessibility checklist (reviewer and Playwright/axe)

- Active state: text badge + `#plan-active-state` text; never colour only.
- Selected plan: `aria-current="page"` on its link.
- "Make active" buttons: accessible name includes the plan name.
- Status messages announced via the existing `#plan-status` (`role="status"`); errors via flash /
  `#plan-alert` (`role="alert"`).
- Delete dialog: focus moves to the dialog, returns to `#plan-delete` on cancel (dialog.ts).
- Keyboard: every action reachable with Tab/Enter/Space; Escape closes dialog and inline forms.
