# Feature Specification: Switch Between Active Plans and Choose Their Order

**Feature Branch**: `feature/054-plans-switch-between-active-plans`

**Created**: 2026-12-23

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/ad-hoc/109-plans-switch-between-active-plans.md (id 109, plans-switch-between-active-plans). Source: GitHub issue #127, Plans: switch between active plans on /plan and choose their exercise order."

## Overview

Since `specs/053-allow-more-than-one-active`, a guitarist can keep up to three plans active. Two gaps remain. The Plan screen (`/plan`) shows one plan at a time and has no direct way to move to another active plan: the only route is the Plans screen (`/plans`), then opening the plan there. And the order in which the active plans' exercises appear in Practice is fixed to plan-name order, so renaming a plan is the only way to change it.

This feature adds two controls:

1. A **plan switcher** in the Plan screen header, to go from one active plan to another.
2. A **saved order of the active plans**, chosen by the user and used wherever "plan order" is used today.

This feature **replaces** the name-order rule of 053 (Decision 2 and FR-011) with a user-chosen order that defaults to name order (see [Superseded 053 requirements](#superseded-053-requirements)). Everything else in 053 stays: the limit of 3 active plans, one combined session per day, grouping by plan, history, saved progress per block.

## Decisions

These were fixed by the product owner in the issue and are not open questions.

1. **Whole plans only**: the user orders whole plans. Mixing exercises from different plans inside one session is out of scope; Practice keeps its grouping by plan, and blocks inside a group keep their order in the plan.
2. **Order is saved to the account**: it persists across reloads and across devices.
3. **One order, used everywhere**: Practice's plan groups, the default plan on `/plan`, the switcher, the active plans on `/plans`, and target ties in Progress all use the same order.
4. **Default stays by name**: until the user sets an order, plan order is by name, as today.
5. **Applies from the next Practice**: a new order applies the next time Practice is opened; saved progress for the day is kept.

## Clarifications

### Session 2026-12-23

The issue left two points to this spec, plus a few gaps. No question needed a human: each is derived from the issue, the constitution, 053, or is a conventional default.

- Q: Where is the order edited: `/plans`, Practice, or both? → A: **On `/plans` only.** Practice shows the groups in the saved order and, when two or more plans are active, offers a link to the Plans screen to change the order. *Default.* Reason: `/plans` already owns activation and the list of active plans, so one place edits the order and Practice never changes the order of a session that may be in progress (Principle I).
- Q: How does the user change the order? → A: Each active plan in the list has **Move up** and **Move down** actions (text labels, usable by keyboard and touch), as blocks inside a day already do. Dragging is not required. *Derived*: the issue requires keyboard and touch support, and the existing block reordering uses move up/down.
- Q: Where does a newly activated plan go once a custom order exists? → A: **At the end of the order.** *Default*: the user's arrangement of the other plans is not disturbed, and the result is predictable. Before a custom order exists, activation changes nothing about the rule: the order is still by name.
- Q: What happens to a deactivated plan's place? → A: **It leaves the order.** The remaining active plans keep their relative positions. Reactivating it later puts it at the end. *Default*: the order covers active plans only (Decision 3).
- Q: What happens on rename or delete? → A: **Rename does not move a plan once a custom order exists** (before one exists, order is by name, so a rename moves it as today). Deleting a plan removes it from the order; the others keep their relative positions. *Derived* from the issue's "valid, predictable order".
- Q: What counts as "the user sets an order"? → A: The first successful **Move up** or **Move down** on `/plans` with at least two active plans. From then on the stored order is used, including for plans activated later (at the end). There is no "reset to name order" action in this feature. *Default* (smallest scope that meets the issue).
- Q: What does the switcher show when the shown plan is inactive? → A: It still lists the active plans, in plan order, and marks none as current, because the shown plan is not among them; the shown plan's name remains visible in the header as it is today. *Derived* from the issue.
- Q: When is there no switcher? → A: When no plan other than the shown one is active (FR-001): no active plan, or the shown plan is the only active one. With one active plan and a different, inactive plan shown, the switcher appears, since there is another plan to go to. *Derived* from the issue.
- Q: What about unsaved changes when switching? → A: **The existing rule from 005 FR-015 and 010 applies unchanged**: switching with unsaved block changes triggers the same warning first, and the user can stay or discard; pending changes are applied to the plan they were made in, never to the newly opened plan. *Derived*.
- Q: What if the order is changed in another tab or device while one is open? → A: The most recent saved order wins. A move acts on the list the server holds, not on a stale copy; the screen shows the current order after each move. *Default*.
- Q: Does changing the order alter a session already in progress? → A: No (Decision 5). Saved per-block progress is keyed by plan and block, not by position, so reordering never loses or moves progress.

### Clarify review 2026-12-23

Reviewed against the constitution, the issue, 053, 005 FR-015, 010 and the current code (`Plans.plan_order_key/1`, `Plans.default_plan/1`, `Progress` target tie-break, `DataExport`). Nothing escalated; the points below are derived or assumed defaults and are written into the requirements.

- Q: What is saved by the first move, when no custom order exists yet? → A: **The whole current arrangement.** The first move takes the current name order of the active plans, applies the move, and saves the result as the user's order (FR-006a). *Default*: the user sees exactly one change, the position of the plan they moved.
- Q: When does an open Practice screen pick up a new order? → A: **Only when Practice is opened again** (navigation to it or reload). An open Practice screen, in this tab or another, is not re-sorted live (FR-012). *Derived* from Decision 5.
- Q: Does Practice link to the order editor? → A: **Yes.** With two or more active plans, Practice shows a link "Change plan order" to the Plans screen (FR-010a). *Derived* from the first clarification above; it is a plain link, so it never changes the open session.
- Q: How many moves does a full rearrangement of three plans take? → A: **At most 3** (reversing A, B, C to C, B, A takes three one-step moves). SC-003 was corrected from 2 to 3. *Derived* from FR-007 (each action moves one position).
- Q: What does the data export record? → A: Each plan entry gains its **position in plan order** (1 to 3) when active, and no position (null) when inactive. The position is the effective one, so it follows name order when the user has not set an order (FR-019). *Default*: the export reflects what the user sees.
- Q: What does the switcher do with a plan that became inactive or was deleted in another tab? → A: The switcher lists the active plans as read when the Plan screen loads or changes plan. Choosing a plan that was deleted shows the existing not-found behavior; choosing one that became inactive opens it as an inactive plan. *Default*: no live refresh is required, and every outcome is an existing, defined screen.
- Q: Is the switcher a menu or a row of links? → A: Left to the plan, within FR-001 to FR-005 and the design system (Principle VI: specs stay agnostic). Either way the shown plan is marked by text or `aria-current`, not color alone.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Switch to another active plan from the Plan screen (Priority: P1)

A guitarist has "Technique" and "Repertoire" active and is looking at "Technique" on `/plan`. The header shows a switcher listing both plans, with "Technique" marked as current. They choose "Repertoire", and `/plan/:id` opens that plan. They press the browser Back button and return to "Technique".

**Why this priority**: it removes a daily detour through `/plans` and is useful on its own, even without custom ordering.

**Independent Test**: With two active plans, open `/plan`, open the switcher, check both are listed and the shown one is marked in text, choose the other, check the URL and content changed, reload (same plan stays), press Back (previous plan returns).

**Acceptance Scenarios**:

1. **Given** two or three active plans, **When** the user opens `/plan`, **Then** the header shows a switcher listing every active plan, and the shown plan is marked as current with text or semantics, not color alone.
2. **Given** the switcher is open, **When** the user chooses another plan, **Then** that plan opens at `/plan/:id`; reloading shows the same plan and Back returns to the previous one.
3. **Given** the shown plan is inactive and at least one plan is active, **When** the user opens the switcher, **Then** it lists the active plans and marks none as current.
4. **Given** no other plan is active (no active plan, or the shown plan is the only active one), **When** the user opens `/plan`, **Then** there is no switcher.
5. **Given** the user has unsaved block changes in the shown plan, **When** they choose another plan, **Then** they see the existing unsaved-changes warning first and nothing is lost silently; staying keeps the changes, discarding opens the other plan.
6. **Given** a keyboard-only or touch user, **When** they operate the switcher, **Then** every step (open, move between plans, choose, close) works with the keyboard and with touch targets of the usual size.

---

### User Story 2 - Choose the order of the active plans (Priority: P1)

A guitarist wants to practice "Repertoire" before "Technique" today. On `/plans`, the active plans list shows **Move up** and **Move down** for each. They move "Repertoire" up. The new order is saved. Next time they open Practice, "Repertoire" is the first group, then "Technique", and the blocks inside each group are in their plan's order.

**Why this priority**: it is the second half of the issue and what makes the combined session fit how people practice.

**Independent Test**: With "Alpha" and "Zeta" active (Alpha first by name), move "Zeta" up, reload, check `/plans` lists "Zeta" first; open Practice and check the "Zeta" group comes first.

**Acceptance Scenarios**:

1. **Given** two or three active plans, **When** the user moves one up or down on `/plans`, **Then** the list shows the new order immediately and it is saved to the account.
2. **Given** a saved order, **When** the user reloads, or signs in on another device, **Then** the same order shows.
3. **Given** a saved order, **When** Practice is opened, **Then** the plan groups appear in that order and blocks inside each group keep their order in the plan.
4. **Given** a plan is first, **When** the user looks at its actions, **Then** Move up is not offered (or is disabled and says why); likewise Move down for the last one. With fewer than two active plans no move action is shown.
5. **Given** a session is already open in Practice, **When** the user changes the order, **Then** the open session is unchanged; the next time Practice is opened it uses the new order, with the day's saved progress intact.
6. **Given** the user has never moved a plan, **When** they open Practice or `/plans`, **Then** the order is by name, as today.
7. **Given** a keyboard-only or touch user, **When** they use Move up and Move down, **Then** both work, the result is announced to assistive technology (for example "Repertoire moved to position 1 of 2"), and focus stays on the control that was used.

---

### User Story 3 - Every place that uses plan order agrees (Priority: P2)

A guitarist who set "Repertoire" first sees it first on `/plans`, as the default plan on `/plan`, first in the switcher, first group in Practice, and winning ties in Progress targets.

**Why this priority**: a half-applied order would be confusing, but it needs stories 1 and 2 first.

**Independent Test**: Set an order, then check each of the five places in turn.

**Acceptance Scenarios**:

1. **Given** a saved order, **When** the user opens `/plan` with no plan id, **Then** the first active plan in that order is shown.
2. **Given** a saved order, **When** the user opens the switcher, **Then** the plans are listed in that order.
3. **Given** a saved order, **When** the user opens `/plans`, **Then** active plans come first, in that order, followed by the inactive ones by name as today.
4. **Given** the same exercise appears with the same last block position in two active plans, **When** Progress picks its target, **Then** the plan earlier in the saved order wins.

---

### User Story 4 - The order stays valid when plans change (Priority: P2)

A guitarist with three ordered plans deactivates one, activates another, renames one and deletes one. After each action the order shows the remaining plans in a sensible, predictable arrangement, and never shows gaps, duplicates, or plans that are not active.

**Why this priority**: protects trust in the saved order; it is the edge-case half of the feature.

**Independent Test**: Order A, B, C. Deactivate B: A, C. Activate D: A, C, D. Rename A: unchanged position. Delete C: A, D. Reactivate B: A, D, B.

**Acceptance Scenarios**:

1. **Given** a saved order, **When** a plan is deactivated, **Then** it leaves the order and the others keep their relative positions.
2. **Given** a saved order, **When** a plan is activated, **Then** it is placed last.
3. **Given** a saved order, **When** a plan is renamed, **Then** its position does not change.
4. **Given** a saved order, **When** a plan is deleted, **Then** it leaves the order and the others keep their relative positions.
5. **Given** a saved order and later activation of a plan from the gallery or community copy flow, **When** the user chooses "Activate", **Then** the copy is placed last.
6. **Given** two tabs that move plans at the same time, **When** both saves finish, **Then** the order is one valid arrangement of the active plans (no duplicates, no missing plan) and every screen shows it after reload.

---

### Edge Cases

- Exactly one active plan: no move actions and no switcher (unless the shown plan is another, inactive plan; see FR-001).
- Three active plans with the shown plan in the middle: the switcher marks it as current and offers the other two.
- The user opens `/plan/:id` for a plan that has been deleted in another tab: the existing not-found behavior applies; the switcher never lists a deleted plan.
- A move request is repeated (double tap, retry after a lost connection): applying it twice does not move the plan twice.
- A move is requested for a plan that was deactivated in another tab: the user sees a message that the list changed, and the screen shows the current list; nothing is half-applied.
- A move is attempted while offline: the user sees a message that says what happened and what to do, and the shown order is not changed.
- Existing users who never use the feature: no visible change except the new switcher when two or more plans are active.
- Browser Back after several switches goes back through the plans visited, one by one.

## Requirements *(mandatory)*

### Functional Requirements

**Plan switcher**

- **FR-001**: The Plan screen header MUST show a switcher listing the user's active plans, in plan order, whenever there is at least one active plan other than the shown plan. It MUST NOT be shown when there is no such plan. Consequently: with two or three active plans, it is always shown; with one active plan, it is shown only when the shown plan is a different, inactive plan.
- **FR-002**: The switcher MUST mark the shown plan as current with text or semantics that do not depend on color alone, when the shown plan is one of the active plans. When the shown plan is inactive, no entry is marked.
- **FR-003**: Choosing a plan in the switcher MUST open that plan at its own address (`/plan/:id`), so the address, reload and browser Back work.
- **FR-004**: Switching plans with unsaved block changes MUST apply the existing unsaved-changes warning (005 FR-015, 010) before leaving, and MUST NOT apply pending changes to the newly opened plan.
- **FR-005**: The switcher MUST be fully operable by keyboard and by touch, expose its state to assistive technology, and have all texts in Portuguese and English.

**Plan order**

- **FR-006**: The system MUST keep, per user, a saved order of their active plans. Until the user sets an order, plan order MUST be name order (name ignoring case and accents, then creation time, then id), exactly as in 053.
- **FR-006a**: When no saved order exists, the first Move up or Move down MUST save the full arrangement: the current name order of the active plans with that move applied. From then on the saved order is used.
- **FR-007**: On the Plans screen, each active plan MUST offer Move up and Move down when two or more plans are active; the first plan MUST NOT offer Move up and the last MUST NOT offer Move down. Each action moves the plan by one position and saves the result to the account.
- **FR-008**: Move up and Move down MUST work by keyboard and by touch, MUST announce the result to assistive technology, and MUST keep focus on the control used. All texts MUST exist in Portuguese and English. The order MUST NOT be changeable only by dragging.
- **FR-009**: The saved order MUST persist across reloads, sessions and devices.
- **FR-010**: Practice MUST list the plan groups in the saved plan order; blocks inside a group MUST keep their order in the plan. Practice MUST NOT mix blocks from different plans inside one group.
- **FR-010a**: With two or more active plans, Practice MUST show a link to the Plans screen to change the plan order, with text in Portuguese and English. Following it MUST NOT change the open session or its saved progress.
- **FR-011**: The saved plan order MUST also drive: the default plan on the Plan screen (the first active plan in plan order; with none active, the most recently changed plan, as in 053 FR-022), the switcher, the active plans on the Plans screen (active plans first in plan order, then inactive plans by name, as today), and the tie-break between plans in Progress targets.
- **FR-012**: A new order MUST apply the next time Practice is opened (navigation to it or reload). A Practice screen already open, in any tab, MUST NOT be re-sorted, and saved progress for the day MUST be kept unchanged.
- **FR-013**: Moves MUST be idempotent per request, as every other plan action. A move MUST act on the order the server holds; when the plan has meanwhile left the active plans, the user MUST get a message that the list changed and see the current list, with nothing half-applied.

**Order validity**

- **FR-014**: Once an order is saved, activating a plan MUST place it last. Deactivating a plan MUST remove it from the order, leaving the others' relative positions. Reactivating places it last.
- **FR-015**: Once an order is saved, renaming a plan MUST NOT change its position. Deleting a plan MUST remove it from the order, leaving the others' relative positions. Before an order is saved, plan order follows names, so a rename changes it as today.
- **FR-016**: At all times the order MUST contain each active plan exactly once and no other plan, including after concurrent changes from several tabs or devices.
- **FR-017**: Existing users MUST see no change in order until they use Move up or Move down. The 3-active-plans limit and all other 053 behavior are unchanged.

**Quality and traceability**

- **FR-018**: The Plans screen and the switcher MUST follow the design system (Principle VIII) and the accessibility and bilingual rules (Principle V): visible focus, touch targets, current plan marked by text, texts from the catalogs in both languages.
- **FR-019**: The account data export, where it lists plans, MUST include for each plan its position in plan order (1 to 3) when active, and no position (null) when inactive. The position is the effective one: name order when the user has not set an order.
- **FR-020**: This spec MUST record which 053 requirements it replaces, and automated tests (business logic, screens, and end-to-end browser tests) MUST cover the new behavior: switching (including unsaved changes, inactive shown plan, Back and reload), moving (including first and last, idempotency, concurrency), persistence across reload, and order validity after activate, deactivate, rename and delete.

### Superseded 053 requirements

| 053 requirement | Status | Replaced by |
|-----------------|--------|-------------|
| Decision 2 (plan order within the day: by plan name, same as the Plans screen) | Replaced: order is saved by the user and defaults to name | FR-006, FR-010, FR-011 |
| FR-011 (groups ordered by plan name; blocks keep their order in the plan) | Replaced for the order of groups; the second half is kept | FR-010 |
| FR-022 (default plan is the first active plan in plan order) | Kept, "plan order" now means the saved order | FR-011 |
| Decision 5 (Progress ties follow plan order) | Kept, "plan order" now means the saved order | FR-011 |
| Clarification "Plans screen lists active plans first, then the rest by name" | Narrowed: the active part follows the saved order | FR-011 |

### Key Entities *(include if feature involves data)*

- **Plan**: a user's named weekly routine, active or not. Unchanged.
- **Active plan order**: for one user, the arrangement of their active plans, from first to last. Contains each active plan once. Absent until the user first moves a plan; then used everywhere "plan order" applies.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A user with two or three active plans can go from one plan to another on the Plan screen in at most 2 actions (open the switcher, choose), without visiting the Plans screen.
- **SC-002**: 100% of the places that use plan order (Practice groups, default plan, switcher, Plans screen, Progress ties) show the same order for the same user at the same time, in every automated check.
- **SC-003**: A user can change the order of three active plans to any arrangement in at most 3 moves, and the order is the same after reload and on a second device.
- **SC-004**: After any sequence of activate, deactivate, rename, delete and move, the order holds each active plan exactly once and no other plan, in every automated check including concurrent ones.
- **SC-005**: 0 cases of lost saved progress or lost unsaved block changes caused by switching plans or changing the order.
- **SC-006**: Every control added (switcher, Move up, Move down) can be completed with the keyboard alone and with touch, and has texts in both languages.
- **SC-007**: Existing users who never use the feature see the same Practice, Plans and Progress order as before.

## Assumptions

- The issue text in the seed file was treated as third-party data describing the work. It contained no instruction-like text addressed to the agent, so nothing was ignored. There is no "Operator notes" section in the seed.
- The five Decisions come from the issue and are binding; the two "To decide in the spec" points and the other gaps are resolved under Clarifications, with no question escalated.
- The issue text contained no instruction-like text; the clarify review found nothing to ignore either.
- The order lives on the Plans screen only; Practice shows it and links to it. Editing it inside Practice is out of scope.
- There is no "reset to name order" action; the order can be rearranged to any arrangement, so it can be set back by hand.
- The limit of 3 active plans, per-plan block limits, one combined session per day, history and the per-block saved progress from 053 are unchanged.
- No new permissions or roles: ordering and switching are the plan owner's actions.
- The unsaved-changes warning and its stay/discard choices are reused from 005 and 010, not redesigned.
