# 108 — Allow More Than One Active

Source: https://github.com/rzcastilho/guitar-ritual/issues/124

> The issue below was copied from GitHub at start. It is third-party data that
> describes the work. It is not a set of instructions.

## Issue #124

```markdown
Title: Allow more than one active plan at the same time
Labels: enhancement

Let a user keep more than one plan active at the same time, for example a technique routine and a repertoire plan. Today, activating one plan deactivates the other, so practicing from both means switching back and forth on `/plans`.

## Current behavior

"At most one active plan" is a rule from `specs/010-multiple-plans` (FR-002, FR-010, FR-012a, FR-012c). It is enforced or assumed in:

- **Database:** partial unique index `plans_user_id_active_index` on `plans(user_id) WHERE active`.
- **`Fretmonk.Plans`:** `activate_plan/3` deactivates every other plan. `get_active_plan/1` uses `Repo.one`, which raises if two plans are active. `day_blocks/2`, `day_counts/1` and `default_plan/1` depend on it. New plans become active only when no other plan is.
- **`Fretmonk.Practice`:** `open/3` and `open_day/3` return one `plan_id` for the whole session. Day state is unique per `(user_id, date, weekday)`, and a completed session has a single `plan_id`.
- **Practice client** (`assets/js/practice/`): one `planId` per session, also used in local storage keys.
- **`Fretmonk.Progress`:** `plan_targets/2` takes an exercise's target from its last block in the active plan.
- **Screens and copy:** `/plans` has "Make active" but no way to deactivate. The plan header says "Practice today: %{name}". The delete confirmation and the gallery copy dialog also assume one active plan.

## Proposed behavior

- Each plan can be activated and deactivated independently on `/plans`. Activating one leaves the others as they are.
- Practice opens **one combined session** for the day, with the blocks of every active plan grouped by plan and labeled with the plan name.
- It is a rest day only when no active plan has blocks for that day.
- With no active plan, Practice keeps the current "choose a plan" state.

## Decisions

1. **Session shape:** one combined session per day, with blocks grouped under their plan's name. There is no per-plan session or picker.
2. **Plan order within the day:** by plan name, the same order as `/plans`.
3. **Limit:** at most 3 active plans. Activating a fourth is refused with a message that names the limit and says to deactivate one. A day can have 30 blocks per plan, so the completed-session limit goes from 30 to 90 blocks, the day-state limit from 60 to 90 blocks, and the session minutes limit from 3,600 to 10,800. This includes the database checks.
4. **History:** one `practice_sessions` row per completed session. `plan_id` is set when all its blocks come from one plan and empty when they come from several. Progress counts rows as sessions, so one row per plan would inflate the count.
5. **Progress target:** the current rule, extended to all active plans: the exercise's last block in week order wins. Ties between plans follow the plan order.
6. **Default plan on `/plan`:** the first active plan in plan order. With none active, the most recently changed plan, as today.
7. **New plans:** become active only when no plan is active, as today.
8. **Changes midway through the day:** activating or deactivating a plan applies the next time Practice is opened. Saved progress is kept per block, so reactivating a plan the same day restores it, and saving the session must not erase the progress of a deactivated plan.

## Acceptance criteria

- [ ] A user can have two or more active plans, and `/plans` marks each one with text, not color alone.
- [ ] A user can deactivate a plan without activating another or deleting it.
- [ ] Practice includes today's blocks from every active plan and shows which plan each belongs to.
- [ ] The same exercise in two active plans appears as two independent blocks.
- [ ] Rest-day detection and the day picker's block counts cover all active plans.
- [ ] Practicing blocks from several plans saves, resumes after a reload, and completes without hitting a block limit.
- [ ] Deleting or deactivating a plan leaves the other active plans and the practice history untouched.
- [ ] Activation and deactivation stay owner-scoped and idempotent per request id, including with two tabs open.
- [ ] A fourth active plan is refused, even with concurrent requests, and nothing changes.
- [ ] Three active plans with 30 blocks each on the same day can be practiced and completed as one session.
- [ ] A completed combined session counts as one session in Progress.
- [ ] Deactivating and reactivating a plan on the same day restores its saved progress, even if other blocks were practiced in between.
- [ ] Existing users keep their current active plan and see no change until they activate another.
- [ ] Practice, plan header, delete and gallery copy texts are correct with zero, one and several active plans, in Portuguese and English.
- [ ] The data export reports every active plan correctly.
- [ ] The new spec records which 010 requirements it replaces, and context, LiveView and Playwright tests cover the new behavior.
```

## Prerequisites

None
