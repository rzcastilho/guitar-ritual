# Contract: Copy UI (screens, DOM ids, events, catalog keys, accessibility)

**Feature**: `012-copy-plan` | Builds on 011 `contracts/ui-gallery.md` and 010 `contracts/ui-plan-list.md`.

## 1. Routes

No new route. Changed LiveViews:

| Route | LiveView | Change |
|---|---|---|
| `/gallery/plans/:key` (`live_session :frame`, signed-in only) | `GalleryPlanLive :show` | "Copy to my account" button, warning dialog, question dialog, status region |
| `/plan/:id`, `/plan` (`live_session :plan`) | `PlanLive` | origin line in the header for copied plans |
| `/exercises`, `/exercises/:id` | `ExercisesLive`, `ExerciseEditorLive` | "From the team" label on copied exercises |

Signed-out visitors never reach these LiveViews (`UserAuth :require_authenticated` redirects to
sign-in), so no copy control or event exists for them (FR-001).

## 2. Gallery plan view — DOM ids

| Id | Element | Notes |
|---|---|---|
| `gallery-copy` | `<button type="button">` in the `#gallery-plan` header | text `gallery.copy.button`; `phx-hook=".CopyRequest"`; `data-plan-key`; ≥ 44 px; `aria-disabled="true"` + text `gallery.copy.in_progress` while a request runs |
| `gallery-copy-status` | `<div>` live region | `role="status"` + `aria-live="polite"`; refusal/failure text rendered inside a child `#gallery-copy-error` with `role="alert"` |
| `gallery-copy-again` | `confirm_dialog` | title `plan.copy.again_title`, body `plan.copy.again_body` |
| `gallery-copy-again-confirm` | button in `gallery-copy-again` | "Copy again" |
| `gallery-copy-again-cancel` | button in `gallery-copy-again` | "Cancel" |
| `gallery-copy-question` | `confirm_dialog` | title `plan.copy.activate_title` (names the plan, `data-user-data`), body `plan.copy.activate_body` |
| `gallery-copy-yes` | button in `gallery-copy-question` | "Yes" |
| `gallery-copy-not-now` | button in `gallery-copy-question` | "Not now" |
| `gallery-unavailable` | existing 011 component | shown when the plan is not available at confirm time, with `#gallery-unavailable-back` to the list |

The exercise sub-view (`:exercise` action) gets no copy control (spec scope: copy only from the
ready-made plan view).

## 3. Events (client → `GalleryPlanLive`)

| Event | Params | Server behavior |
|---|---|---|
| `copy` | `%{"request_id" => uuid}` | `Plans.copy_ready_plan(scope, id, key, again: false)` → outcome § 4 |
| `copy_again` | `%{"request_id" => uuid}` | same with `again: true` |
| `cancel_copy` | — | closes warning; replies `%{outcome: "cancelled"}`; nothing written |
| `activate_copy` | — | `Plans.activate_plan(scope, fresh_uuid, copy_id)` → `redirect(to: ~p"/practice")` |
| `not_now` | — | `redirect(to: ~p"/plan/#{copy_id}")` (also sent by the question dialog's `close`, i.e. Esc) |

`copy_id` is held in the LiveView assigns only after a successful (or replayed) copy owned by the
scope user; `activate_copy`/`not_now` without it are ignored. Unknown events stay ignored (011).

Hook `.CopyRequest` (colocated, `Phoenix.LiveView.ColocatedHook`): on click, reuse
`sessionStorage["gr:copy:" + planKey]` or create `crypto.randomUUID()` and store it; mark the
button busy; `pushEvent("copy" | "copy_again", {request_id}, reply => …)`; on a reply with
`outcome` in `copied | refused | cancelled` remove the stored id and clear busy; with no reply
(disconnect) keep the id so the next click retries with it. Server replies are `{:reply, %{outcome:
…}, socket}`; the visible state is always rendered by the server.

## 4. Outcomes → what the user sees

| Context result | Reply `outcome` | UI |
|---|---|---|
| `{:ok, %{plan: copy}}` (first or replay) | `copied` | open `#gallery-copy-question` naming `copy.name` |
| `{:already_copied, _}` | `warning` (id kept) | open `#gallery-copy-again` |
| `{:rate_limited, m}` | `refused` | `#gallery-copy-error`: `plan.copy.rate_limited` (plural, `%{count}` = m) |
| `{:limit, 100}` | `refused` | `#gallery-copy-error`: existing `errors` `plan.error.limit` (names 100, suggests deleting) |
| `{:error, :not_found}` / `:gone` | `refused` | page switches to `.unavailable` with the back link |
| `:failed` (rescued DB error) | `refused` | `#gallery-copy-error`: `plan.copy.failed` ("did not complete… nothing was added… try again") |
| `{:invalid, _}` (malformed id) | `refused` | same as `:failed` |

## 5. Plan screen — origin line

In `PlanComponents.plan_header/1`, after `#plan-heading`, only when `snapshot.origin` is set:

```heex
<p id="plan-origin" class="plan-origin">
  {gettext("plan.origin.copied_from", title: …, author: gettext("gallery.author.team"))}
</p>
```

The title is user-visible text from data and is interpolated as escaped text. Own plans render no
`#plan-origin`.

## 6. Exercise library and editor — "From the team"

- Library rows (`ExercisesLive`, and the Plan screen library list): when `Exercise.from_team?/1`, a
  `<span data-role="team-origin">` with `exercise.origin.from_team` next to the existing
  `origin_badge origin={:own}` ("your exercise").
- Editor (`ExerciseEditorLive :edit`): `<p id="exercise-team-origin">` with the same text.
- Templates keep the existing "template" badge only.

## 7. Catalog keys (domain `default` unless noted; `pt_BR` and `en`)

| Key | en (pt_BR in the catalog) |
|---|---|
| `gallery.copy.button` | Copy to my account |
| `gallery.copy.in_progress` | Copying… |
| `plan.copy.team_mark` | " (from the team)" |
| `plan.copy.activate_title` | Make “%{name}” your active plan? |
| `plan.copy.activate_body` | The copy is saved in your plans either way. |
| `plan.copy.yes` / `plan.copy.not_now` | Yes / Not now |
| `plan.copy.again_title` | You already have a copy of this plan |
| `plan.copy.again_body` | Copy again? A second, separate copy will be added. |
| `plan.copy.again_confirm` / `plan.copy.again_cancel` | Copy again / Cancel |
| `plan.copy.rate_limited` (plural) | Copies are limited. Try again in %{count} minute(s). |
| `plan.copy.failed` | The copy did not complete and nothing was added. Please try again. |
| `plan.origin.copied_from` | Copied from “%{title}” by %{author} |
| `exercise.origin.from_team` | From the team |
| reused | `errors` `plan.error.limit`; `gallery.author.team`; 011 unavailable texts |

The catalog coverage test is extended so every key exists in both locales with plural forms.

## 8. Accessibility checklist (FR-019, Principle V)

- Button and dialog actions reachable and operable by keyboard; visible focus; accessible names
  from catalog text; touch targets ≥ 44 × 44 px.
- Dialogs: native `<dialog>` modal, labelled (`aria-labelledby`) and described; focus enters the
  dialog and returns to `#gallery-copy` on close; Esc = Cancel (warning) / Not now (question).
- Status and errors announced through `#gallery-copy-status` / `#gallery-copy-error`.
- Origin and "From the team" are text, never colour alone; layout works 320–1920 px; reduced motion
  respected (no new animation beyond existing transitions).
- Verified by axe (`@axe-core/playwright`) and keyboard-only Playwright flows.
