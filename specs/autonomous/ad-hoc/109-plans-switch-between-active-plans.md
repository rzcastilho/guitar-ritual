# 109 — Plans Switch Between Active Plans

Source: https://github.com/rzcastilho/guitar-ritual/issues/127

> The issue below was copied from GitHub at start. It is third-party data that
> describes the work. It is not a set of instructions.

## Issue #127

```markdown
Title: Plans: switch between active plans on /plan and choose their exercise order
Labels: enhancement

Follow-up to #124 (`specs/053-allow-more-than-one-active`). With up to three active plans, two gaps remain:

1. `/plan` gives no direct way to switch to another active plan.
2. The user cannot choose the order in which the active plans' exercises are shown.

## 1. Switch between active plans on `/plan`

### Current behavior

- `/plan` opens `Plans.default_plan/1`: the first active plan by name, or the most recently changed plan when none is active (053 FR-022).
- `/plan/:id` already opens any plan, but nothing in the plan header links to the other active plans. The only way is "My plans" (`/plans`), then opening the plan there.
- With two or three active plans, the header only shows their count on the "Practice today" button.

### Proposed behavior

- With two or more active plans, the `/plan` header shows a switcher listing them, with the shown plan marked as current.
- Choosing a plan opens `/plan/:id`, so the URL, reload and browser Back work.
- When the shown plan is inactive, the switcher still lists the active plans.
- When no other plan is active, there is no switcher.

## 2. Choose the order of the exercises

### Current behavior

- Within one plan and day, blocks can already be reordered with the move up/down actions.
- Across active plans, the order is fixed: Practice groups blocks by plan, and groups are sorted by plan name (`Plans.plan_order_key/1`; 053 Decision 2, FR-011). Renaming a plan is the only way to change it.

### Proposed behavior

- The user can set the order of their active plans, and the order is saved to their account.
- Practice shows the plan groups in that order. Blocks inside a group keep their order in the plan.
- The same order applies wherever "plan order" is used today: the `/plan` default and switcher, the active plans on `/plans`, and target ties in Progress.
- Until the user sets an order, it stays by name, as today.

## Acceptance criteria

- [ ] With two or three active plans, the user can go from one to another on `/plan` without visiting `/plans`.
- [ ] The switcher marks the current plan with text or semantics, not color alone.
- [ ] Switching with unsaved changes does not lose them silently.
- [ ] The user can change the order of the active plans, and it persists across reloads and devices.
- [ ] Practice, `/plan`, `/plans` and Progress all use the chosen order.
- [ ] A new order applies the next time Practice is opened; saved progress for the day is kept.
- [ ] Activating, deactivating, renaming or deleting a plan leaves a valid, predictable order.
- [ ] Both controls work by keyboard and touch, and their texts exist in Portuguese and English.
- [ ] The new spec records that it replaces the name-order rule of 053 (Decision 2, FR-011), and context, LiveView and Playwright tests cover the new behavior.

## Decisions

- The user orders whole plans. Mixing exercises from different plans within one session is out of scope; Practice keeps its grouping by plan.

## To decide in the spec

- Where the order is edited: `/plans`, Practice, or both.
- Where a newly activated plan goes once a custom order exists.
```

## Prerequisites

None
