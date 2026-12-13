# Contract: screens, routes, DOM ids and events (038)

All routes require a signed-in user (`:require_authenticated`); signed-out visitors are sent to
sign-in. DOM ids below are the test contract (ExUnit `element/2`, Playwright locators).

## 1. Routes

| Route | LiveView / action | Live session | Registry (06-screens.md §2) |
|---|---|---|---|
| `/plan/:id` | `PlanLive` `:show` | `:plan` | existing "Plan" row; new states recorded |
| `/plans` | `PlansLive` `:index` | `:plan` | existing "My plans" row; tags built, row actions deviation |
| `/plan/:id/publish` | `PublishPlanLive` `:new` | `:plan` | existing "Publish plan" row; republish prefill state |
| `/plan/:id/publish/update` | `PublishPlanLive` `:update` | `:plan` | **new route** added to the "Publish plan" row |
| `/gallery/publications/:id[...]` | `GalleryPlanLive` | `:frame` | unchanged; withdrawn → existing unavailable state |

`/plan/:id/publish/update` is added to `e2e/support/conformance.ts` (route map, opened on a
published plan) and to the registry list the audit enforces; `/plan/:id` is audited in the
published state with the withdraw confirmation open.

## 2. Plan screen (`/plan/:id`, picture `plan.png`; 03 §1–4; 02 §1.1, §6.5, §8, §11)

`plan_header/1` aside, by `@publish.status`:

| State | Elements (ids) |
|---|---|
| `nil` or `:withdrawn_by_author`, blocks > 0 | `#plan-publish` secondary link "Publish to gallery" → `/plan/:id/publish` |
| `nil` or `:withdrawn_by_author`, no blocks | `#plan-publish` disabled + `#plan-publish-hint` (037) |
| `:published` | `#plan-published` outline tag "Published in the gallery"; `#plan-unpublished-changes` outline tag "Unpublished changes" (only when `changed?`); `#plan-published-link` text link "View in the gallery"; `#plan-update-publication` secondary link "Update publication" → `/plan/:id/publish/update`; `#plan-withdraw` outline button "Withdraw from gallery" |
| `:withdrawn_by_team` | none of the publication elements |

Withdraw confirmation (shown below the header when `@withdraw_confirm?`):

| Element | Id | Notes |
|---|---|---|
| notice region | `#plan-withdraw-panel` | informational notice (02 §8), `role="region"`, `aria-labelledby="plan-withdraw-heading"`, receives focus on open |
| heading | `#plan-withdraw-heading` | "Withdraw “<title>” from the gallery?" (title as plain text) |
| statement | `#plan-withdraw-body` | "It leaves the gallery immediately. Copies other people already made are not affected." |
| cancel | `#plan-withdraw-cancel` | outline button; closes, focus back to `#plan-withdraw` |
| confirm | `#plan-withdraw-confirm` | "Withdraw from gallery", danger-on-confirmation variant (02 §1.1), `phx-disable-with` |

Result messages in the existing `#plan-action-status` (`role="status"`): "Your plan was
withdrawn from the gallery." / "This publication was already withdrawn." /
"Your publication is updated." / "Nothing had changed; the publication is up to date." Failures
in `role="alert"`.

### Events (`PlanLive`)

| Event | Params | Effect |
|---|---|---|
| `withdraw` | — | `withdraw_confirm?: true`, new `withdraw_request_id` |
| `withdraw_cancel` | — | closes the panel; nothing written |
| `withdraw_confirm` | — | `Publications.withdraw/3`; reload `publish_state`; status message |
| `change` (existing) | — | after `"ok"`, `publish_state` reloaded → `changed?` updates |

## 3. Update page (`/plan/:id/publish/update`)

Same components and ids as the publish page (037 contracts/ui.md § 3) with these differences:

- Mount: plan owned and `status == :published`; otherwise `:withdrawn_*` → redirect
  `/plan/:id`; foreign/missing → `/plan` + "plan not found".
- `h1`: "Update the publication of “<plan name>”" (03 §24 heading variant). Back link and cancel
  → `/plan/:id`.
- Form prefilled with the publication's title, description, level and topics.
- Preview: `#publish-not-published` keeps its statement; `#publish-update-note` adds "The
  gallery keeps showing the current version until you confirm."
- Confirm: `#publish-confirm` reads "Update publication"; calls
  `Publications.update_publication/4` with the mount-time `request_id` and the preview `digest`.
- Results: `{:ok, _}` → `redirect` to `/plan/:id` with `publish_status` flash (updated /
  unchanged text); `{:changed, preview}` → refreshed preview + `#publish-changed`;
  `{:not_published, _}` → `#publish-error` "This plan is no longer published. Nothing was
  changed." with a link back to the plan; `no_blocks`, `invalid_media` → the 037 messages in
  `#publish-error`; `:failed`/`:gone` → the 037 failure message.

Republish (`/plan/:id/publish`, `:new`) when the status is `:withdrawn_by_author`: same page as
037, form prefilled from the withdrawn publication; `withdrawn_by_team` → redirect `/plan/:id`.

## 4. List of plans (`/plans`, picture `my-plans.png`, 03 §23)

Per row with a publication in `:published`:

| Element | Id |
|---|---|
| outline tag "Published in the gallery" | `#plans-published-<plan_id>` |
| outline tag "Unpublished changes" (when `changed?`) | `#plans-unpublished-<plan_id>` |

Delete (existing two-press button `#plans-delete-<id>`): for a published row, `data-hint` and
`data-confirm-label` append "Its publication will be withdrawn from the gallery as well."
(`plans.delete.withdraws_publication`). Rows without a `:published` publication keep the usual
texts.

## 5. Gallery and publication detail

No new elements. A withdrawn publication is absent from `/gallery` (list, search, level, topic,
source filters, count) and `/gallery/publications/:id` renders the existing unavailable state.
A user already on the detail who presses `#gallery-copy` after the withdrawal gets
`outcome: "refused"` and the unavailable state in place; nothing is created.

## 6. New catalog keys (PT and EN)

`plan.unpublished_changes`, `plan.update_publication`, `plan.withdraw`,
`plan.withdraw.heading`, `plan.withdraw.body`, `plan.withdraw.cancel`, `plan.withdraw.confirm`,
`plan.withdraw.done`, `plan.withdraw.already`, `plan.withdraw.failed`,
`publish.update.heading`, `publish.update.note`, `publish.update.confirm`,
`publish.status.updated`, `publish.status.updated_unchanged`, `publish.error.not_published`,
`publish.error.withdrawn_by_team`, `plans.delete.withdraws_publication`, `page_title.publish_update`.
The 037 key `plan.published` ("Published in the gallery") is reused on `/plans`.
