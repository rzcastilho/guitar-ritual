# Feature Specification: Multiple Plans and the Active Plan

**Feature Branch**: `feature/010-multiple-plans`

**Created**: 2026-12-09

**Status**: Draft

**Superseded in part**: FR-002, FR-004, FR-010, FR-012a, FR-012c, FR-012d and SC-006 are replaced by `specs/053-allow-more-than-one-active/spec.md` (several plans can be active at once, up to 3).

**Input**: User description: "Implement the feature specified in specs/autonomous/breakdown/002-ready-made-plans/001-multiple-plans.md (id 001, multiple-plans)."

## Clarifications

Sources: constitution v1.3.0, breakdown `002-ready-made-plans/001-multiple-plans.md`, product spec (FR-8.1 to FR-8.4, FR-9, DM-1, DM-7, DR-1, EC-3.1, EC-3.6, A-7) and delivered specs 005 and 006. **Derived** = settled by a source; **Default** = conventional choice made while writing this spec. Nothing needed escalation.

- Q: What is the difference between the "active" plan and the "selected" plan? → A: **Derived** (breakdown: "The Plan screen keeps showing and editing the week of the selected plan"; FR-8.1) **+ Default.** The *active* plan is the single plan "Practice" uses. The *selected* plan is the one whose week the Plan screen shows and edits. Selecting a plan never changes which plan is active, and activating a plan does not by itself change which is selected, except that when the user has no selection the active plan is shown. On opening the Plan screen, the selected plan is the active plan when there is one, otherwise the most recently changed plan.
- Q: What happens to users who already have the single plan from wave 001? → A: **Default.** Their existing plan keeps its name and content and becomes their active plan. Nothing is lost or renamed.
- Q: How are new plans named, and what are the name rules? → A: **Default.** The "New plan" action in the plan list asks for a name. A name is required, trimmed, and at most 100 characters after trimming; a blank name is refused with a message and nothing is created. Names may repeat within an account (as for exercises, A-5). Text is shown as plain text. The empty-state "Create empty plan" button (005 FR-001), shown only when the user has no plans, keeps its one-step behavior: it asks for no name and creates a plan named "My plan" (catalog text), which the user can rename afterwards.
- Q: Does creating a plan make it active? → A: **Default.** Only when the user has no active plan (including their very first plan). Otherwise the active plan stays unchanged. The new plan becomes the selected plan either way.
- Q: What does duplicating copy, and what name does the copy get? → A: **Derived** (breakdown: "with all blocks, tools and notes") **+ Default** (name). The copy has every block with its day, order, exercise reference, duration, starting tempo, target tempo, tools and notes. Its origin is "own", it is not active, and it is selected after creation. Its default name is the original name with a catalog prefix ("Copy of …", trimmed to the name limit), editable at once. Afterwards the two plans are fully independent: changing blocks, notes or name in one never changes the other. Completed sessions and tempo-log entries are history, not plan content, and are not copied.
- Q: What does deleting ask for and what does it remove? → A: **Derived** (FR-8.3, EC-3.6) **+ Default.** Deleting always asks for confirmation naming the plan; the confirmation additionally states when the plan is the active one. Cancelling changes nothing. Confirming removes the plan and its blocks for good (no undo, no trash). Completed sessions recorded against it remain in the history and keep their date, weekday, minutes and block count, and tempo-log entries are untouched; only their link to the plan is cleared, because the plan no longer exists. No screen in this feature shows a plan name per session, so no plan-name snapshot is stored (the Progress screen, 004-progress/001, counts sessions without naming their plan).
- Q: What happens after deleting the active plan, and what does "Practice" do with no active plan? → A: **Derived** (EC-3.6, breakdown) **+ Default.** The user is left with no active plan; plans that remain are not activated automatically. The Plan screen offers to pick another plan to make active. "Practice" with no active plan shows a message and a path to choose one among the user's plans (or, with no plans at all, the Plan screen's empty state). When the deleted plan is the selected one, the selection moves to the active plan if any, otherwise the most recently changed remaining plan.
- Q: What if the user deletes the last plan? → A: **Derived** (EC-3.1, 005 FR-001). The user has no plans and no active plan; the Plan screen shows the 005 empty state with "Create empty plan". (Ready-made and gallery paths arrive in later features.)
- Q: What if a session of the deleted plan is in progress? → A: **Default.** A day's session already started is not interrupted: the open Practice screen keeps working with the blocks it loaded and its facts are recorded as completed history. Reopening Practice afterwards follows the active-plan rule (no active plan, so the choice is offered).
- Q: What are the limits? → A: **Derived** (breakdown: at least 50 plans per user) **+ Default.** A user can hold 50 plans without any degradation. The hard limit is 100 plans per user (twice the required minimum, like the existing per-day block cap of 30): at 100 plans, creating or duplicating is refused with a message that names the limit and says what to do (delete a plan), and nothing is created. The limit is checked on the server inside the same transaction as the insert, so concurrent requests cannot exceed it. The plan list shows all of a user's plans, ordered with the active plan first and the rest by name ignoring case and accents, ties by creation time.
- Q: What about unsaved changes when switching the selected plan? → A: **Derived** (005 FR-015) **+ Default.** The 005 rules apply unchanged: switching the selected plan, like any leaving of the week, with unsaved changes triggers the warning first; pending changes are applied to the plan they were made in, never to the newly selected one. Activating, renaming, duplicating and deleting are durable server actions that need a connection; when it fails the user sees a message that says what happened and what to do, and nothing is half-applied.
- Q: Who can see and change plans, and can the active plan point elsewhere? → A: **Derived** (DR-1, Principle II, NFR-3.3). Only the owner. Every read and change checks ownership; another user's or a missing plan gives the same not-found outcome. Activating a plan that is not the signed-in user's is refused, so the active plan always belongs to its user, including on concurrent or hand-built requests.
- Q: Concurrency? → A: **Default.** At most one plan is active at any moment, even with two tabs or double clicks: the last activation wins, and a repeated activation of the same plan leaves it active. Deleting an already deleted plan, or activating one that no longer exists, shows the not-found outcome and refreshes the list.
- Q: Is the published-plan indicator part of this feature? → A: **Derived** (breakdown scope boundary). No. The list shows only name and active state here.

### Session 2026-12-09 (clarify review)

- Q: What does "Practice" show when the active plan changes after today's session was opened or partly done? → A: **Derived** (breakdown scenario "Practice starts building the day's session from that plan's blocks"; FR-9.21) **+ Default.** The next time Practice is opened or reopened, today's session is built only from the new active plan's blocks for the current day (rest-day rule of 006 applies to that plan). Blocks of the previously active plan never appear. The new plan's blocks start pending unless progress for those same blocks was already saved today. Sessions already completed today stay in the history and keep counting. Restoring the previous plan's partial progress when switching back on the same day is not required. A Practice screen that is already open is not rebuilt in place (as for plan edits in FR-9.21).
- Q: Which plan do practice facts (block completed, session completed) get recorded against? → A: **Derived** (FR-003, FR-015) **+ Default.** Against the plan the session was built from, as long as it is still one of the user's own plans, even if it is no longer active. When that plan was deleted or belongs to someone else, the fact is still recorded, with an empty plan link. A fact is never rejected only because the active plan changed.
- Q: When the selected plan is not the active one, what does the Plan screen show and where does "Practice today" go? → A: **Default.** The week header shows that this plan is not active, as text and not by color alone, with a "Make active" action. "Practice today" (FR-8.22) always opens the session of the *active* plan, and its label or the header makes that clear. With no active plan it leads to the no-active-plan choice (FR-011).
- Q: Is the selected plan remembered across reloads? → A: **Default.** The selected plan's identifier is part of the Plan screen's address, so reload, back/forward and a second tab keep the same selection. Nothing is stored on the user. An address with a missing or foreign plan identifier shows the not-found message and falls back to the default selection (active plan, otherwise the most recently changed plan). The plain Plan address keeps working and uses the default selection.
- Q: Where does "choose a plan" lead from Practice with no active plan, and how many steps does it take? → A: **Default.** Practice shows a "no active plan" message with an action that opens the Plan screen's plan list. On the Plan screen with plans but no active plan, a notice above the list asks the user to choose one, and every plan in the list has a "Make active" action. Choosing one takes one action (SC-007).
- Q: What happens to unsaved block changes when their plan is deleted in another tab? → A: **Default.** The resend of a change to a plan that no longer exists returns not-found. The pending change is dropped, the user sees a message that the plan was deleted, and the change is never applied to another plan.
- Q: Are repeated creates and duplicates idempotent now that several plans are allowed? → A: **Derived** (FR-016; 005's request-id pattern for block changes) **+ Default.** Each create, duplicate, rename, delete and activate request carries a client-generated request id. A repeat with the same id (double click, retry after a timeout) returns the first result and creates nothing more. Two deliberate separate "New plan" or "Duplicate" actions create two plans. The empty-state "Create empty plan" request also uses a request id, so a double click while the user has no plans still creates exactly one plan. 005's "only ever one plan" rule is retired.
- Q: Does deleting an exercise still remove its blocks now that several plans exist? → A: **Derived** (DR-3, 003). Yes: deleting an exercise removes the blocks that use it in every plan of the user, and its confirmation counts the blocks across all plans.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - See my plans and switch the active one (Priority: P1)

A guitarist with a technique plan and a repertoire plan opens the Plan screen and sees the list of their plans, with the active one clearly indicated. They mark "Repertoire" as active. From then on "Practice" builds the day's session from the blocks of "Repertoire". Selecting a plan in the list shows and edits that plan's week without changing which one is active.

**Why this priority**: Having several routines and choosing which one drives practice is the core of the feature; everything else supports it.

**Independent Test**: With two plans owned by one user and different blocks today, activate the second plan, open Practice and check that the session contains its blocks; select the first plan and check its week is shown while Practice is unchanged.

**Acceptance Scenarios**:

1. **Given** a user with plans "Technique" (active) and "Repertoire", **When** they open the Plan screen, **Then** the list shows both plans, "Technique" marked active in a way that does not rely on color alone, and the week shown is that of "Technique".
2. **Given** that user, **When** they mark "Repertoire" as active, **Then** exactly one plan, "Repertoire", is active and "Practice" builds today's session from its blocks.
3. **Given** that user, **When** they select "Technique" while "Repertoire" is active, **Then** the screen shows and edits the week of "Technique" and "Practice" still uses "Repertoire".
4. **Given** two tabs open, **When** the user activates different plans in each, **Then** afterwards exactly one plan is active.
5. **Given** an existing user with the single plan from before this feature, **When** they open the Plan screen, **Then** that plan is listed, unchanged, as their active plan.
6. **Given** "Technique" is active and today's session was partly done, **When** the user activates "Repertoire" and reopens "Practice", **Then** the session shows only "Repertoire"'s blocks for today, and sessions completed earlier today remain in the history.
7. **Given** "Repertoire" is active and "Technique" is selected, **When** the screen is shown, **Then** the header says "Technique" is not active and offers "Make active", and "Practice today" opens the "Repertoire" session.
8. **Given** a selected plan, **When** the user reloads the Plan screen, **Then** the same plan is still selected.

---

### User Story 2 - Create and rename plans (Priority: P1)

The guitarist creates a new empty plan, giving it a name such as "Gig in March", and later renames plans so the list stays meaningful.

**Why this priority**: Without creating more than one plan there is nothing to switch between.

**Independent Test**: Create a plan with a name, check it appears in the list with seven rest days and is selected; rename it and check the list shows the new name.

**Acceptance Scenarios**:

1. **Given** a user with one active plan, **When** they create a plan named "Gig in March", **Then** it appears in the list with seven rest days, is selected, and the active plan is unchanged.
2. **Given** a user with no plans, **When** they create their first plan, **Then** it becomes active and selected.
3. **Given** the create or rename form, **When** the name is blank or has only spaces, **Then** a message says a name is required and nothing changes; a name over 100 characters after trimming is refused with a message naming the limit.
4. **Given** an existing plan, **When** the user renames it, **Then** the list and the week header show the new name, and its blocks and active state are unchanged.
5. **Given** a user with 50 plans, **When** they open the Plan screen, create another or switch plans, **Then** every plan is listed and the screen stays responsive.

---

### User Story 3 - Duplicate a plan (Priority: P2)

The guitarist duplicates "Technique" to try a variation, renames the copy and edits it, knowing the original is untouched.

**Why this priority**: Copying is the safe way to experiment and to start from a plan saved for later, but it depends on plans existing first.

**Independent Test**: Duplicate a plan with blocks that have tools and notes, change a block in the copy, and check the original is unchanged and the copy matched the original at creation.

**Acceptance Scenarios**:

1. **Given** a plan with blocks that have tools and notes, **When** the user duplicates it, **Then** a new plan "Copy of …" exists with the same blocks (days, order, exercises, durations, tempos, tools, notes), is selected, and is not active.
2. **Given** the copy, **When** the user renames it and edits, moves or removes blocks or notes, **Then** the original plan is identical to before; and changing the original later does not change the copy.
3. **Given** the original is active, **When** it is duplicated, **Then** the original stays the active plan.
4. **Given** the original has completed sessions, **When** it is duplicated, **Then** the copy has no session history.

---

### User Story 4 - Delete a plan safely (Priority: P2)

The guitarist deletes a plan they no longer need, after a confirmation. If it was their active plan, they are told they have no active plan and are offered to pick another; their practice history stays intact.

**Why this priority**: Needed to keep the list manageable, but least urgent and the riskiest action, so it comes after creating and copying.

**Independent Test**: Delete the active plan and check that no plan is active, the pick-another offer appears, "Practice" leads to the choice, and a session completed earlier on that plan is still in the history.

**Acceptance Scenarios**:

1. **Given** a plan, **When** the user chooses delete, **Then** a confirmation names the plan; cancelling leaves everything unchanged.
2. **Given** the active plan, **When** the user confirms deleting it, **Then** the plan and its blocks are gone, no plan is active, remaining plans are listed, and the screen offers to choose a plan to make active.
3. **Given** no active plan, **When** the user opens "Practice", **Then** a message says there is no active plan and leads to choosing one.
4. **Given** completed sessions recorded on a plan, **When** the plan is deleted, **Then** those sessions remain in the history with their date, weekday, minutes and block count, their plan link is empty, and the tempo-log entries are unchanged.
5. **Given** a non-active plan, **When** it is deleted, **Then** the active plan is unchanged.
6. **Given** the user's last plan, **When** it is deleted, **Then** the Plan screen shows the empty state with "Create empty plan".

---

### Edge Cases

- Deleting or activating a plan already deleted elsewhere (second tab): not-found outcome, list refreshed, nothing else affected.
- Another user's plan identifier in any request: same not-found outcome as a missing plan; the active plan can never point to another user's plan.
- Connection fails during create, rename, duplicate, delete or activate: a message says what happened and what to do; the list shows no half-applied result.
- Unsaved block changes when switching plan: warning first; pending changes belong to the plan they were made in.
- Duplicating a plan with a name already at 100 characters: the copy's name is trimmed to the limit.
- Reaching the limit of 100 plans: creating or duplicating is refused with a message that names the limit and suggests deleting a plan.
- Deleting the active plan while its session is open in Practice: the open session continues and is recorded as history with an empty plan link.
- Activating another plan after today's session was partly done: reopening Practice shows only the new plan's blocks; sessions completed earlier today stay in the history.
- A pending block change whose plan was deleted in another tab: dropped with a message; never applied to another plan.
- Plan screen address with a missing or foreign plan: not-found message, default selection shown.
- Deleting an exercise used in several plans: its blocks are removed from every plan, and the confirmation counts them all.
- Two plans with the same name: allowed; the list keeps them distinguishable by position and active state.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: A user MUST be able to have multiple plans, at least 50, each with a name, its own seven-day week of blocks, and an origin of "own" in this feature.
- **FR-002**: At most one of a user's plans MUST be active at any moment, and "Practice" MUST build the day's session from the active plan's blocks.
- **FR-003**: A user's active plan MUST always be one of their own plans; activating another user's or a missing plan MUST be refused with the same not-found outcome.
- **FR-004**: The Plan screen MUST list the user's plans, indicating the active one without relying on color alone, and MUST let the user switch the active plan at any time.
- **FR-005**: The Plan screen MUST show and edit the week of the selected plan; selecting a plan MUST NOT change the active plan.
- **FR-006**: A user MUST be able to create a new empty plan with a name (required, trimmed, at most 100 characters; blank refused with a message); it has seven rest days and becomes selected. It MUST become active only when the user has no active plan. With no plans, the empty-state "Create empty plan" MUST create, in one step and without asking for a name, a plan named "My plan" (catalog text).
- **FR-006a**: A user MUST NOT hold more than 100 plans; at the limit, create and duplicate MUST be refused with a message that names the limit and suggests deleting a plan, and nothing is created, even under concurrent requests.
- **FR-007**: A user MUST be able to rename a plan using the same name rules without affecting its blocks or active state.
- **FR-008**: A user MUST be able to duplicate a plan; the copy MUST include all blocks with day, order, exercise, duration, tempos, tools and notes, MUST NOT be active, MUST be selected, and MUST be independent of the original in both directions. Sessions and tempo-log entries MUST NOT be copied.
- **FR-009**: A user MUST be able to delete a plan only after a confirmation that names the plan, with the active case stated; cancelling MUST change nothing.
- **FR-010**: Deleting the active plan MUST leave the user with no active plan, and the system MUST offer to pick another plan; remaining plans MUST NOT be activated automatically.
- **FR-011**: "Practice" with no active plan MUST show a message and an action that opens the Plan screen's plan list (or its empty state when no plans exist). There, a notice asks the user to choose a plan and every plan offers "Make active", so one action sets the active plan.
- **FR-012**: Deleting a plan MUST remove the plan and its blocks permanently and MUST NOT remove completed sessions recorded on it or tempo-log entries. The sessions keep their date, weekday, minutes and block count; only their link to the plan is cleared.
- **FR-012a**: After the active plan changes, the next opening of "Practice" MUST build today's session only from the new active plan's blocks; blocks of the previous plan MUST NOT appear, and sessions already completed that day MUST remain in the history.
- **FR-012b**: Practice facts MUST be recorded against the plan the session was built from while it is still one of the user's own plans, active or not; otherwise they are recorded with an empty plan link and never rejected for that reason.
- **FR-012c**: When the selected plan is not the active one, the Plan screen MUST say so (as text, not by color alone) and offer "Make active"; "Practice today" MUST always open the active plan's session.
- **FR-012d**: The selected plan MUST be part of the Plan screen's address so reload, back/forward and other tabs keep it; a missing or foreign plan in the address MUST show the not-found message and fall back to the default selection (active plan, else the most recently changed plan).
- **FR-013**: Existing users' single plan from the previous wave MUST become their active plan, with name and content unchanged.
- **FR-014**: Unsaved block changes MUST follow the existing warning and resend rules when the selected plan changes, and MUST be applied only to the plan they were made in. A pending change whose plan was deleted MUST be dropped with a message saying the plan was deleted.
- **FR-015**: Every read and change of plans MUST check that the plan belongs to the signed-in user; another user's plan MUST be indistinguishable from a missing one.
- **FR-016**: Create, rename, duplicate, delete and activate MUST each carry a client-generated request id and be applied at most once per id (double click, retry). Two separate deliberate actions create two plans. Failures MUST show a message that says what happened and what to do, without error codes and without leaving a partial result.
- **FR-017**: All new screens and controls MUST meet the accessibility rules (keyboard operation with visible focus, accessible names, announced active/selected state, 44-point touch targets, 320–1920 points wide), and all new text MUST come from the Portuguese and English catalogs with correct plurals and interpolation.
- **FR-018**: Plan names MUST be shown as plain text.

### Key Entities *(include if feature involves data)*

- **Plan**: A weekly routine owned by one user, with a name, origin ("own" here), creation and update times, and its blocks. A user has many plans.
- **Active plan (user attribute)**: The one plan, or none, that "Practice" uses; always one of the user's own plans.
- **Selected plan**: The plan whose week the Plan screen shows; carried in the Plan screen's address, not stored on the user.
- **Block**: One practice item of a plan (day, order, exercise, duration, tempos, tools, notes); copied with the plan on duplication and removed with it on deletion.
- **Completed session (history)**: A recorded practice day; independent of the plan's lifetime and kept when its plan is deleted, with its plan link cleared.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A user can switch the active plan in at most 2 actions from the Plan screen, and the next "Practice" session reflects it in 100% of attempts.
- **SC-002**: A user can create a named plan, or duplicate one, in under 30 seconds from opening the Plan screen.
- **SC-003**: After duplicating, 100% of edits made to the copy leave the original unchanged and vice versa.
- **SC-004**: With 50 plans, the list shows all of them and each action (select, activate, create, duplicate, rename, delete) completes with visible feedback in under 2 seconds.
- **SC-005**: 100% of completed sessions recorded on a plan remain in the history after that plan is deleted.
- **SC-006**: No test or hand-built request can leave a user with more than one active plan or an active plan that belongs to someone else.
- **SC-007**: Deleting the active plan leads the user to choose another plan in one step, and "Practice" never shows a blank or broken screen when no plan is active.

## Assumptions

- This feature builds on the weekly plan (005) and the daily session (006); the Plan screen's week editing, unsaved-change warnings and resend rules are reused unchanged.
- "Create empty plan" from the wave-001 empty state keeps working; with no plans it creates the first plan, named "My plan" (catalog text), which becomes active. 005's "only one plan" rule is replaced by request-id idempotency.
- Plans have no other origin than "own" yet; starting from a ready-made plan, copying from the gallery and the published indicator come in later features.
- Plan names may repeat within an account.
- The hard limit is 100 plans per user.
- Completed sessions store no plan-name snapshot; no screen in this feature or in 004-progress/001 shows a plan per session.
- Plan management is online; there is no offline queue for plan management actions (durable data lives on the server).
