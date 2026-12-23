# Feature Specification: Allow More Than One Active Plan

**Feature Branch**: `feature/053-allow-more-than-one-active`

**Created**: 2026-12-23

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/ad-hoc/108-allow-more-than-one-active.md (id 108, allow-more-than-one-active). Source: GitHub issue #124, Allow more than one active plan at the same time."

> **Note**: Decision 2 (plan order within the day) and FR-011 (groups ordered by plan name) are replaced by [`specs/054-plans-switch-between-active-plans/spec.md`](../054-plans-switch-between-active-plans/spec.md): the order is the name order until the user saves an order, then that saved order.

## Overview

Today a guitarist can have only one active plan. Activating a plan deactivates the other, so practicing from a technique routine and a repertoire plan means switching back and forth on the Plans screen. This feature lets each plan be activated and deactivated on its own, up to three at once, and makes Practice open one combined session for the day with the blocks of every active plan grouped under the plan's name.

This feature **replaces** the "at most one active plan" rule of `specs/010-multiple-plans` (see [Superseded 010 requirements](#superseded-010-requirements)). Everything else in 010 (plan list, selection, create, rename, duplicate, delete, ownership, request-id idempotency) stays.

## Decisions

These were fixed by the product owner in the issue and are not open questions.

1. **Session shape**: one combined session per day, with blocks grouped under their plan's name. There is no per-plan session and no picker.
2. **Plan order within the day**: by plan name, the same order as the Plans screen.
3. **Limit**: at most **3** active plans. Activating a fourth is refused with a message that names the limit and says to deactivate one. Because a day can hold 30 blocks per plan, three plans can put 90 blocks in one day, so these limits are raised: a completed session from 30 to **90** blocks, a day's saved state from 60 to **90** blocks, and a session's minutes from 3,600 to **10,800**. The raised limits hold everywhere they are enforced, including the stored-data checks.
4. **History**: one history entry per completed session. It is linked to a plan when all its blocks come from one plan, and has no plan link when they come from several. Progress counts entries as sessions, so one entry per plan would inflate the count.
5. **Progress target**: the current rule extended to all active plans: an exercise's target comes from its last block in week order; ties between plans follow the plan order.
6. **Default plan on the Plan screen**: the first active plan in plan order. With none active, the most recently changed plan, as today.
7. **New plans**: become active only when no plan is active, as today.
8. **Changes midway through the day**: activating or deactivating a plan applies the next time Practice is opened. Saved progress is kept per block, so reactivating a plan the same day restores it, and saving the session never erases the progress of a deactivated plan.

## Clarifications

### Session 2026-12-23

Clarify review. No question needed a human: each gap below is derived from a source or is a conventional default. Sources: the issue's Decisions (seed `specs/autonomous/ad-hoc/108-allow-more-than-one-active.md`), the constitution, and today's behavior of the code.

- Q: Does the Plans screen keep listing active plans first, or switch to pure name order? → A: **Kept as today: active plans first, then the rest, each part by name** (name ignoring case and accents, then creation time). *Derived*: Decision 2 asks for the "same order as /plans"; among active plans the current list is already in name order, so Practice groups by name and the Plans screen agree without changing the list, and existing users see no change (FR-009, SC-007). Testable: with active "Zeta" and inactive "Alpha", the Plans screen shows "Zeta" first; with active "Zeta" and "Alpha", both are listed before inactive plans, "Alpha" first, and Practice shows the "Alpha" group first.
- Q: Which new plans can become active automatically? → A: **Only a plan created from scratch, and only when no plan is active**, as today. Duplicates, gallery copies and community copies are always created inactive, as today. *Derived*: Decision 7 ("as today") and the current behavior (create activates only with no active plan; duplicate and copies never activate).
- Q: What does the gallery/community copy dialog offer now? → A: After a copy, the dialog keeps asking whether to activate the copy, worded so it does not imply a single active plan (e.g. "Activate “%{name}”?" / "Ativar “%{name}”?"), with "Activate" and "Not now". Activating adds the copy to the active plans and leaves the others unchanged. With 3 active plans the activation is refused with the limit message (FR-003); the copy is kept, inactive. *Default*: smallest change to today's dialog consistent with FR-001 and FR-003.
- Q: What does the delete confirmation say for an active plan? → A: When the plan is the user's only active plan: "This is your only active plan. No other plan will become active." When other plans are active: "This plan is active. Your other active plans stay active." An inactive plan shows no active note, as today. *Default*.
- Q: What does the plan header's "Practice today" action say? → A: With 0 active plans: unchanged ("Practice today: choose an active plan"). With 1: unchanged ("Practice today: %{name}"), so existing users see no change. With 2 or 3: "Practice today: %{count} active plans" (plural-aware in both languages). The action opens the combined session. *Default* consistent with FR-009/SC-007 and Principle V.
- Q: How do the 90-block day-state limit and the retained progress of deactivated plans fit together? → A: The **90-block limit applies to one day state sent by the device** (the blocks of the session it opened). The server **merges** each save into the stored day state per block: blocks in the save are replaced, blocks not in the save (for example of a plan deactivated since) are kept. The stored day state therefore may hold more than 90 blocks, bounded by the blocks the user's own plans had on that weekday that day. A save that omits a block never deletes that block's progress; restarting a block is the only way to clear it. *Default*: the only reading that satisfies Decision 8 and the 90 limit at once.
- Q: Is activating an already active plan refused when 3 plans are active? → A: No. It is an idempotent no-op success; only activating an **inactive** plan while 3 are active is refused. Deactivating an inactive plan is also a no-op success. *Default* (FR-005).
- Q: Is a refused (limit) activation remembered for its request id? → A: No. A refused request changes nothing and is not recorded, so the same request may be retried after the user deactivates a plan. Successful requests stay idempotent per request id, as for every other plan action in 010. *Default*.
- Q: How is the limit message shown? → A: As the screen's existing error notice, from the catalogs, naming the number 3 and telling the user to deactivate a plan first (e.g. "You can have up to 3 active plans. Deactivate one to activate this plan." / "Você pode ter até 3 planos ativos. Desative um para ativar este plano."). *Default* from Decision 3.
- Q: Does Progress use inactive plans for targets? → A: No. Targets come only from active plans (Decision 5); with no active plan, Progress shows no plan target, as today.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Keep several plans active and practice them as one session (Priority: P1)

A guitarist has a "Technique" plan and a "Repertoire" plan. On the Plans screen they mark both as active. When they open Practice, today's session contains the day's blocks from both plans, grouped under each plan's name, in plan-name order. They practice, reload the page midway, and come back to the same state; at the end they complete the session once.

**Why this priority**: this is the whole point of the feature; without it nothing else has value.

**Independent Test**: With two plans active and blocks on today's weekday in both, open Practice and check that both plans' blocks appear under their own names; complete a block, reload, check it is still complete; complete the session and check that one session is recorded.

**Acceptance Scenarios**:

1. **Given** "Technique" is active and "Repertoire" is inactive, **When** the user activates "Repertoire", **Then** both plans are active, "Technique" is unchanged, and the Plans screen marks each active plan with text, not by color alone.
2. **Given** two active plans with blocks today, **When** the user opens Practice, **Then** the session lists the blocks grouped by plan, each group headed by the plan name, groups in plan-name order, and blocks inside a group in their plan's order.
3. **Given** the same exercise is a block in both active plans, **When** Practice opens, **Then** it appears as two independent blocks, one under each plan; completing one does not complete the other.
4. **Given** a combined session with some blocks done, **When** the user reloads or reopens Practice the same day, **Then** each block's saved progress is restored under its plan.
5. **Given** a combined session of blocks from two plans, **When** the user completes it, **Then** exactly one session is added to the history, with no plan link, and Progress counts it as one session.
6. **Given** a session whose blocks all come from one plan (the other active plan has a rest day), **When** it is completed, **Then** the history entry is linked to that plan.
7. **Given** three active plans with 30 blocks each on the same day, **When** the user practices and completes the session, **Then** all 90 blocks save, resume after reload and complete without hitting a block, minutes or size limit.

---

### User Story 2 - Activate and deactivate each plan independently (Priority: P1)

On the Plans screen every plan has its own control to turn it active or inactive. Activating one never changes another. A user can deactivate a plan without activating another and without deleting it. The screen refuses a fourth active plan clearly.

**Why this priority**: Practice cannot use several plans until the user can have several active; deactivation is needed to ever stay under the limit.

**Independent Test**: On the Plans screen activate three plans, try the fourth and see the refusal, deactivate one, then activate the fourth.

**Acceptance Scenarios**:

1. **Given** a user with no active plan, **When** they activate one plan, **Then** that plan is active and the others are unchanged.
2. **Given** two active plans, **When** the user deactivates one, **Then** it is inactive, the other stays active, and no plan is deleted or otherwise changed.
3. **Given** the user deactivates their only active plan, **When** they open Practice, **Then** Practice shows the "choose a plan" state, as with no active plan today.
4. **Given** three active plans, **When** the user activates a fourth, **Then** it is refused with a message that names the limit of 3 and says to deactivate one, and no plan changes state.
5. **Given** two tabs showing the same user's plans with two active, **When** each tab activates a different inactive plan at the same moment, **Then** at most three plans are active afterwards, one request is refused with the limit message, and no state is lost.
6. **Given** the same activation request is sent twice (repeat click, retry, second tab), **When** both arrive, **Then** the second changes nothing and the plan stays active; the same holds for deactivation.
7. **Given** another user's or a missing plan, **When** activation or deactivation is requested, **Then** it is refused with the same not-found outcome as before and nothing changes.

---

### User Story 3 - Rest days, day counts and the day picker cover every active plan (Priority: P2)

The day picker and rest-day detection consider all active plans. A day is a rest day only when no active plan has blocks for it. The block count shown for a day is the total across active plans.

**Why this priority**: without it a day could look empty, or show the wrong count, while an active plan has work scheduled.

**Independent Test**: With plan A empty on Wednesday and plan B with 3 blocks on Wednesday, both active, check Wednesday is not a rest day and shows 3; deactivate B and check it becomes a rest day.

**Acceptance Scenarios**:

1. **Given** two active plans where only one has blocks on a weekday, **When** Practice opens that day, **Then** the session shows only that plan's group and the day is not a rest day.
2. **Given** two active plans neither of which has blocks on a weekday, **When** Practice opens that day, **Then** it shows the rest-day state.
3. **Given** active plans with 3 and 4 blocks on a weekday, **When** the day picker is shown, **Then** that day's count is 7.
4. **Given** no active plan, **When** Practice opens, **Then** it shows the existing "choose a plan" state.

---

### User Story 4 - Progress, history and saved state stay correct when plans change (Priority: P2)

Changing which plans are active, or deleting a plan, never loses practice facts. Progress targets use all active plans. Midday changes take effect on the next opening of Practice and keep per-block saved progress.

**Why this priority**: protects the user's history and today's work from the new freedom to switch plans at any time.

**Independent Test**: Practice blocks of plan A, deactivate A, open Practice and practice a block of plan B, save, reactivate A, reopen Practice, and check A's earlier progress is back.

**Acceptance Scenarios**:

1. **Given** progress saved on plan A's blocks today, **When** the user deactivates A, practices plan B's blocks and the session state is saved, **Then** A's saved progress is still stored.
2. **Given** the previous scenario, **When** the user reactivates A the same day and reopens Practice, **Then** A's blocks show their saved progress, even though other blocks were practiced in between.
3. **Given** an open Practice screen, **When** the user activates or deactivates a plan in another tab, **Then** the open screen is not rebuilt in place; the change applies the next time Practice is opened.
4. **Given** an exercise is the last block (in week order) in plan A and also in plan B, **When** Progress computes its target, **Then** the later block in week order wins, and on a tie the plan first in plan order wins.
5. **Given** three active plans, **When** one is deleted or deactivated, **Then** the other active plans stay active and unchanged, and the practice history is untouched (sessions of a deleted plan keep their data with the plan link cleared, as in 010).
6. **Given** an existing user with one active plan, **When** this feature ships, **Then** that plan stays active and nothing looks different until they activate another plan.

---

### User Story 5 - Screen text and data export are correct with zero, one and several active plans (Priority: P3)

Every text that assumed a single active plan reads correctly with none, one or several, in Portuguese and English: the Practice screen, the plan header, the delete confirmation and the gallery copy dialog. The data export reports every active plan.

**Why this priority**: correctness of wording and completeness of the export; no new capability.

**Independent Test**: Render each affected text with 0, 1 and 2+ active plans in both languages; export the data of a user with two active plans and check both are reported.

**Acceptance Scenarios**:

1. **Given** a selected plan that is active, **When** the plan header is shown, **Then** it says the plan is active and offers to deactivate it; when it is inactive it says so and offers to activate it. Neither uses wording that implies it is the only active plan.
2. **Given** the header's "Practice today" action, **When** the user has one or several active plans, **Then** it opens the combined session of all active plans, and its wording does not name one plan as the only one; with none active it leads to the "choose a plan" state.
3. **Given** the user deletes an active plan, **When** the confirmation shows, **Then** it names the plan and states that it is active, and does not say that no plan will be active unless that is true.
4. **Given** the user copies a gallery or community plan, **When** the copy dialog shows, **Then** the copy is saved inactive and the dialog asks whether to activate it without implying it would be the only active plan; choosing to activate adds it to the active plans, or, with 3 already active, shows the limit message and keeps the copy inactive.
5. **Given** a user with two active plans, **When** their data is exported, **Then** the export marks each of those plans as active and no other plan.
6. **Given** counts of 0, 1 and 2 or more active plans, **When** any of these texts is shown in Portuguese or English, **Then** plural forms and wording are correct.

---

### Edge Cases

- Activating the same plan twice, or deactivating an already inactive plan: succeeds without change (idempotent), no error.
- A fourth activation racing with another activation: at most three active plans exist afterwards; the losing request gets the limit message and changes nothing.
- All active plans' blocks for the day are the same exercise: the session shows one block per plan, never merged.
- An active plan is renamed so plan order changes: the next opening of Practice orders by the new name; a screen already open keeps its order.
- Two active plans have the same name: allowed; they are kept distinguishable and ordered stably (creation time breaks ties).
- A plan is deleted while its blocks are in an open Practice session: the session keeps working with the blocks it loaded and its facts are recorded as in 010 (empty plan link when the plan is gone).
- A combined session's facts are saved offline: queued and resent on reconnect without duplicates, as for single-plan sessions.
- Completing a session built from blocks of several plans where one of the plans was deactivated before completion: the entry is linked to a plan only if every one of its blocks came from that plan.
- A block count above the per-plan maximum of 30 in a single plan stays refused as today; only the combined day limit grows.
- "Create plan" when other plans are active: the new plan stays inactive; with none active it becomes active. Duplicates and gallery or community copies are always created inactive, as today.
- Activating an already active plan while 3 are active: no-op success, not refused.
- Deactivate C (of A, B, C active, 30 blocks each), activate D (30 blocks) the same day: the session sent by the device holds A, B and D (90 blocks, within the limit); C's saved progress stays stored and returns when C is reactivated.

## Requirements *(mandatory)*

### Functional Requirements

**Activation**

- **FR-001**: A user MUST be able to activate and deactivate each of their own plans independently from the Plans screen; activating or deactivating one plan MUST NOT change any other plan's active state.
- **FR-002**: A user MUST be able to deactivate a plan without activating another and without deleting it.
- **FR-003**: A user MUST NOT have more than 3 active plans at any moment, including under concurrent requests from several tabs or devices. Activating a plan when 3 are already active MUST be refused with a message that names the limit and tells the user to deactivate one, and MUST change nothing.
- **FR-004**: Activation and deactivation MUST be owner-scoped: a plan that is missing or not the user's own gets the same not-found outcome as elsewhere, and nothing changes.
- **FR-005**: Activation and deactivation MUST be idempotent per request: repeating a request, or sending it from two tabs, MUST leave the same end state without an error.
- **FR-006**: The Plans screen MUST mark every active plan with text (not by color alone), with an accessible name and announced state on each activation control.
- **FR-007**: A plan created from scratch MUST become active only when the user has no active plan; otherwise it MUST be inactive. Duplicated plans and gallery or community copies MUST be created inactive, as today. Creating, duplicating or copying a plan MUST NOT change any other plan's active state.
- **FR-008**: Deleting a plan MUST leave the user's other active plans active and unchanged and MUST leave the practice history untouched, except that sessions of the deleted plan lose their plan link, as in 010.
- **FR-009**: Existing users' active plan MUST stay active with no change until they activate another plan.

**Practice session**

- **FR-010**: Practice MUST build one combined session for the day from the day's blocks of every active plan, grouped by plan, each group headed by the plan's name.
- **FR-011**: Groups MUST be ordered by plan name, the same order as the Plans screen; blocks inside a group MUST keep their order in the plan.
- **FR-012**: The same exercise in two active plans MUST appear as two independent blocks, each with its own progress.
- **FR-013**: The day MUST be a rest day only when no active plan has blocks for it; with no active plan Practice MUST keep the "choose a plan" state.
- **FR-014**: The day picker's block count for a day MUST be the total of blocks across all active plans.
- **FR-015**: A combined session MUST save per-block progress, resume after a reload, and complete with up to 90 blocks (3 plans × 30) and 10,800 minutes without hitting a limit. These limits (90 blocks per day state sent by the device, 90 blocks and 10,800 minutes per completed session) MUST be enforced consistently at every layer that checks them.
- **FR-016**: Activating or deactivating a plan MUST take effect the next time Practice is opened; an already open Practice screen MUST NOT be rebuilt in place.
- **FR-017**: Saved progress MUST be kept per block. Each save MUST be merged into the stored day state per block: blocks in the save replace their stored progress, blocks absent from the save keep theirs. Saving a session MUST NOT erase saved progress of blocks that belong to a plan that is no longer active, and reactivating that plan on the same day MUST restore its progress, even if other blocks were practiced in between. The stored day state MAY exceed 90 blocks this way.

**History and Progress**

- **FR-018**: Completing a session MUST create exactly one history entry. The entry MUST be linked to a plan when all its blocks come from that plan, and MUST have no plan link when its blocks come from several plans.
- **FR-019**: Progress MUST count a combined session as one session.
- **FR-020**: Progress MUST take an exercise's target from its last block in week order across all active plans; ties between plans MUST follow plan order.
- **FR-021**: Practice facts MUST still be recorded against the plan their block came from while that plan is one of the user's own plans, active or not, and otherwise with an empty plan link; a fact MUST NOT be rejected because the set of active plans changed.

**Plan screen, text and export**

- **FR-022**: The default selected plan on the Plan screen MUST be the first active plan in plan order; with none active, the most recently changed plan.
- **FR-023**: The plan header MUST state whether the shown plan is active, as text, and MUST offer the matching action (activate or deactivate). Its "Practice today" action MUST read "choose an active plan" with 0 active plans, name the plan with 1 (unchanged from today), and give the count of active plans with 2 or 3; it MUST open the combined session.
- **FR-024**: The delete confirmation and the gallery/community copy dialog MUST be correct with zero, one and several active plans: the delete note says "only active plan" only when it is the only one, and otherwise says the other active plans stay active; the copy dialog asks to activate the copy without implying a single active plan and shows the limit message when 3 are active.
- **FR-024a**: A refused activation (limit) MUST show a catalog message naming the limit of 3 and telling the user to deactivate a plan; it MUST NOT be recorded against its request id, so it can be retried. Activating an already active plan, or deactivating an inactive one, MUST succeed with no change even when 3 plans are active.
- **FR-025**: All new and changed text MUST come from the Portuguese and English catalogs with correct plurals and interpolation, and all new controls MUST meet the accessibility rules (keyboard operation with visible focus, accessible names, announced state, 44-point touch targets, 320–1920 points wide).
- **FR-026**: The data export MUST report every active plan as active and no inactive plan as active.

**Traceability**

- **FR-027**: This spec MUST record which 010 requirements it replaces, and automated tests (business logic, screens, and end-to-end browser tests) MUST cover the new behavior, including the limit under concurrency, deactivate-then-reactivate restoring progress, and a 3 × 30-block session.

### Superseded 010 requirements

| 010 requirement | Status | Replaced by |
|-----------------|--------|-------------|
| FR-002 (at most one active plan; Practice builds from the active plan) | Replaced | FR-001, FR-003, FR-010 |
| FR-004 (Plan screen indicates the active one and lets the user switch it) | Replaced | FR-001, FR-002, FR-006 |
| FR-010 (deleting the active plan leaves no active plan, none auto-activated) | Narrowed: applies only when the deleted plan was the last active one | FR-008, FR-013 |
| FR-011 (Practice with no active plan shows "choose a plan") | Kept, now when *no* plan is active | FR-013 |
| FR-012a (after the active plan changes, next Practice uses only the new active plan) | Replaced | FR-016, FR-017 |
| FR-012b (facts recorded against the plan the session was built from) | Kept, now per block's plan | FR-021 |
| FR-012c (non-active selected plan: say so, "Make active"; "Practice today" opens the active plan) | Replaced | FR-023 |
| FR-012d (default selection: active plan, else most recently changed) | Narrowed: "the first active plan in plan order" | FR-022 |
| Concurrency clause "at most one plan is active; last activation wins" | Replaced | FR-003, FR-005 |
| 010 SC-006 (no request can leave more than one active plan) | Replaced | SC-004 |

The selected-vs-active distinction, plan limits (100 plans), plan name rules, duplicate, rename, ownership and the list's name ordering are unchanged.

### Key Entities *(include if feature involves data)*

- **Plan**: a user's named weekly routine. Has an active state that is now independent per plan; a user may have up to 3 active plans.
- **Active set**: the user's active plans (0 to 3), ordered by plan name; the source of the day's combined session.
- **Combined session**: the day's session built from every active plan's blocks, grouped by plan. Its blocks keep the plan they came from.
- **Block progress**: saved per block (identified by its plan and position), restorable after a plan is deactivated and reactivated the same day.
- **History entry (completed session)**: one per completed session; linked to a plan only when all its blocks come from one plan.
- **Exercise target**: the tempo goal Progress shows for an exercise, taken from its last block in week order across the active plans.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A user can turn a plan on or off in one action from the Plans screen, and the next opening of Practice reflects it in 100% of attempts.
- **SC-002**: With three active plans of 30 blocks each on one day, a user can practice, reload and complete the combined session with 100% of block progress preserved and exactly one history entry created.
- **SC-003**: Every day with at least one block in any active plan is never shown as a rest day, and every day with none is, in 100% of tested combinations of 0 to 3 active plans.
- **SC-004**: No sequence of requests, including concurrent ones from several tabs, leaves a user with more than 3 active plans, or an active plan that belongs to another user.
- **SC-005**: Deactivating and reactivating a plan on the same day restores 100% of that plan's saved block progress, whatever other blocks were practiced in between.
- **SC-006**: A combined session of several plans adds exactly 1 to the user's Progress session count, never one per plan.
- **SC-007**: Existing users with a single active plan see no change in Plans, Practice or Progress until they activate a second plan.
- **SC-008**: Every affected text is correct in both languages with 0, 1 and several active plans (checked in all six combinations), and the Plans and Practice screens pass the existing accessibility and layout audits.
- **SC-009**: A data export of a user with N active plans (N from 0 to 3) reports exactly N active plans.

## Assumptions

- The issue text in the seed file was treated as third-party data describing the work. It contained no instruction-like text addressed to the agent, so nothing was ignored. There is no "Operator notes" section in the seed.
- The eight Decisions come from the issue and are binding; the clarify review resolved the remaining gaps as recorded under Clarifications, with no question escalated.
- "Plan order" for Practice groups, the default plan and Progress ties is name order (ignoring case and accents, ties by creation time, then id). The Plans screen keeps 010's active-first list, whose active part is already in this order, so the two agree (see Clarifications).
- A block's identity for saved progress includes its plan, so the same exercise in two plans never shares progress. Progress saved before this feature, which has a single plan, is read as belonging to that plan.
- The per-plan limits (30 blocks per day per plan, 100 plans per user) are unchanged; only combined-session limits grow.
- Facts queued on the device for several plans MUST NOT collide with each other; queued state from the single-plan version is ignored rather than migrated, since the day's saved state lives on the server.
- Seeing which plan a history entry came from is out of scope; the entry's plan link is only recorded.
- A plan that gets deactivated while a session is open is still credited with the blocks already practiced in that session (FR-021).
- No new permissions or roles: activation is the plan owner's action.
