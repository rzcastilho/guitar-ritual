# Feature Specification: Free limits that never delete anything

**Feature Branch**: `feature/068-free-tier-limits`

**Created**: 2026-12-31

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/breakdown/013-pro-subscription/001-free-tier-limits.md (id 001, free-tier-limits)"

## Clarifications

### Session 2026-12-31

Sources: the breakdown brief `013-pro-subscription/001-free-tier-limits.md`, `11-pro-tier.md` (rules PR-1 to PR-7 and the tier table), the constitution (principle I practice never stalls, IV privacy, V bilingual, VI agnostic specs, IX free practice and fair Pro), and the delivered feature 057-account-tiers (every account stores a tier, the Free values are recorded, nothing applies them). Every item below is derived or an assumed default, except one material fork (how plans beyond the first stop being active on Free, and whether they come back on return to Pro), which the operator answered in round 1 (option B).

- Q: Which limits does this feature put into effect for a Free account? → A (brief): 30 own exercises; 3 plans with 1 active; 3 video clips and 1 tablature per exercise; 1 kept take per exercise on the device; the last 4 weeks in Progress, counting the current one. All come from the single source of limits built in 057; this feature adds no number of its own.
- Q: Which exercises count towards the 30? → A (brief proposal, assumed): an exercise counts when the user made it: created from scratch, duplicated, or customized from a team template. An exercise that arrives with a copied gallery plan (team plan or community plan) never counts, and stays outside the count after it arrives, whatever the user later does with it. Team templates themselves never count.
- Q: May copied exercises exceed the clip and tablature limits? → A (brief): yes, at the moment of the copy. A copied plan is always complete: every clip, tablature, scale, chord, region, shape and drawing arrives. After arrival, the limits apply to additions only: an exercise at or above its limit cannot receive another clip or tablature, and its extras can be played, practiced and removed.
- Q: Which items stay editable after a move from Pro to Free? → A (brief proposal, assumed): the 3 plans and the 30 own exercises changed most recently, where "changed" means the user edited the content or created it. Activating or deactivating a plan, practicing, logging a tempo, recording or opening an item is not a change and never moves an item into or out of the editable set. Ties are broken the same way every time.
- Q: What does read-only allow? → A (brief): open, practice and delete. Everything else that changes the content is refused with the limit explained. Practice facts (tempo log, completed blocks, sessions) are never refused, because they are the daily loop and are free (constitution IX).
- Q: What happens to active plans on the move to Free? → A (brief): the first active plan, in the order the user chose for practicing, stays active; the others are not active on Free. They are not deleted and not edited otherwise. A read-only plan can be activated and practiced; activating does not make it editable. How the others stop being active is settled by the operator answer below (see FR-013).
- Q: What happens when a user at 1 kept take starts a recording on an exercise? → A (assumed default): the limit is shown before recording starts, with the choice to delete the kept take first. A recording that has been made is never discarded because of a limit.
- Q: What about the clips and tablatures that are above the limit on an exercise? → A (assumed default, revised by the clarify review for simplicity): the limit stops additions only. On an editable exercise every existing clip and tablature stays editable, extras included; on a read-only exercise none is editable. All are kept, shown, played, practiced and removable. No "first tablature" ordering rule is needed, and Pro's value (a higher count) is unchanged.
- Q: Which screens show a limit message? → A (derived from the brief): every place where a limit stops something: creating or duplicating an exercise, creating, duplicating or copying a plan, activating a plan, adding a clip or tablature, recording a take, editing a read-only item, opening an older week of Progress. Each message says what the limit is, what the user can do now, and that Pro raises it. It names no price and offers no purchase (the purchase belongs to feature 003 of this wave).
- Q: Does anything change for accounts on Pro? → A (derived): no. Every account is on Pro until sales open (constitution IX), so nothing a person sees changes today; behavior for Free is verified with accounts the team or the test tooling placed on Free.
- Q: Are tools that Free lacks altogether in scope? → A (brief scope boundary): no. Speed control, backing audio, speed trainer, Note Reader, and editing regions, CAGED shapes and drawings belong to 002. Export and account deletion never depend on the tier.

- Q: Can an exercise that arrived with a copied plan become read-only? → A (derived from FR-007 and the brief): no. Read-only applies only to plans and own exercises outside the editable set; a copied exercise is outside the count, so it is never read-only on Free. Its additions still follow the per-exercise limits (FR-014).
- Q: What is a "week" for the 4-week history limit? → A (derived from the existing Progress screen, feature 028): a Monday-to-Sunday week in the zone Progress already resolves from the device. Free can open the current week and the 3 weeks before it; the Monday of the oldest visible week is the current week's Monday minus 21 days. The week streak, reminders and this week's totals use all history as today (constitution IX, PR-1) and are not limited.
- Q: What is the stable rule for equal change times? → A (assumed default): items are ordered by last content change, newest first; ties by creation time, newest first; remaining ties by the item's permanent identifier, highest first. The same data always gives the same editable set.
- Q: What does duplicating an exercise that is above the clip or tablature limit do on Free? → A (assumed default): the duplicate is an own exercise and counts towards the 30 (refused at 30), and it carries all of its content, extras included, as an all-or-nothing copy. Duplicating is not adding a clip or tablature; the per-exercise limits then apply to further additions on the duplicate.
- Q: When an account holds more plans or own exercises than the limit (after a move), can it create one? → A (derived from FR-001): no. A creation is refused while the count is at or above the limit, so a user with 12 plans on Free must delete until under 3 before creating; the message says how many to delete.
- Q: Is adding or removing a read-only exercise as a block in an editable plan an edit of the exercise? → A (assumed default): no. It edits the plan only, so it follows the plan's status. The read-only exercise is unchanged.
- Q: When an account moves to Free, how do the plans beyond the first stop being active, and are they active again on return to Pro? → A (operator, round 1: option B): read through the tier. The move writes nothing: stored activation is left as is, and no tier-change operation or hook is defined, so the rule holds the same for any way the tier changes (team action, trial ending, renewal lapsing by time). On Free, only the first stored-active plan in the order the user chose for practicing is shown and treated as active; the other stored-active plans are shown and treated as inactive (not offered for practice, not counted as active). On return to Pro, the stored activation applies again, so the plans active before the move are active again. The first activation or deactivation the user makes on Free stores the activation exactly as it is then seen (the one effective active plan, with the change applied), so the plans hidden by the limit do not reappear on Free; from then on, the stored activation is what applies on return to Pro. Options A (write inactive at the move) and C (write and remember, then restore) were rejected: they need a tier-change hook that 003, 004 and 005 would all be bound to call.
- Q: How is the per-exercise take count on the device determined? → A (derived from PR-4 and feature 044): the takes kept on this device for that exercise and this account; takes on other devices are not counted and never deleted.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - A limit explains itself and loses nothing (Priority: P1)

A Free user reaches a limit: creating a 31st exercise of their own, a 4th plan, a 4th clip, a 2nd tablature, a 2nd kept take, or an older week in Progress. The action is refused, and a message says what the limit is, what the user can do now (for example delete one, or finish with what they have) and that Pro raises it. Whatever the user typed in the form is still there.

**Why this priority**: The limits are the first thing a Free user can run into, and they decide whether Free feels generous or hostile. "Never a dead end" is the promise of this feature.

**Independent Test**: With an account on Free holding 30 own exercises, open the new exercise form, type a name and notes, and submit: the limit message appears, the typed text is still in the form, and after deleting one exercise the same submission succeeds without retyping.

**Acceptance Scenarios**:

1. **Given** a Free user with 30 own exercises, **When** they try to create another by any route (new, duplicate, customize a team template), **Then** it is refused, the message states 30, says what they can do now and that Pro raises it, and the typed content is kept.
2. **Given** a Free user with 3 plans, **When** they try to create, duplicate or copy from the gallery a fourth, **Then** it is refused with the limit explained and nothing is created.
3. **Given** a Free user with 1 active plan, **When** they try to activate a second, **Then** it is refused with the limit explained, including that deactivating the active one makes room.
4. **Given** a Free user with 3 clips on an exercise, **When** they try to add a fourth, **Then** it is refused with the limit explained; **Given** 1 tablature, **When** they try to add a second, **Then** the same.
5. **Given** a Free user with 29 own exercises, 2 plans, 2 clips on an exercise, **When** they create one more of each, **Then** every one succeeds.
6. **Given** a limit message is shown, **When** the user reads it, **Then** it appears in the account's language and states no price and offers no purchase.

---

### User Story 2 - A copied plan is always complete (Priority: P1)

A Free user copies a gallery plan (a team plan or a community plan). Its exercises arrive with every clip, tablature and diagram they had, even above the Free limits. They do not count towards the user's 30 exercises. The user can practice all of it.

**Why this priority**: The gallery is the acquisition channel and the way a beginner starts the same day. A copy that arrives cut down by limits would break the promise that Free can practice everything it copies (constitution IX).

**Independent Test**: On a Free account with 30 own exercises and 2 plans, copy a gallery plan that has an exercise with 5 clips and 2 tablatures: the plan and every exercise arrive whole, the count of own exercises is still 30, and all clips and tablatures play and display.

**Acceptance Scenarios**:

1. **Given** a Free user with 30 own exercises and fewer than 3 plans, **When** they copy a gallery plan with 12 exercises, **Then** all 12 arrive and the user still has 30 own exercises.
2. **Given** a copied exercise with 5 clips and 2 tablatures, **When** the user opens and practices it, **Then** all 5 clips and both tablatures are present and usable.
3. **Given** that copied exercise, **When** the user tries to add a clip or a tablature, **Then** it is refused, as the exercise is above the limit; removing one is allowed.
4. **Given** a Free user already at 3 plans, **When** they copy a gallery plan, **Then** the copy is refused for the plan limit with the limit explained and nothing is partly copied.
5. **Given** an exercise that arrived with a copied plan, **When** the count of own exercises is evaluated, **Then** it is not counted, before and after the user edits it.

---

### User Story 3 - Moving from Pro to Free deletes nothing (Priority: P1)

An account moves from Pro to Free. Every plan, exercise, clip, tablature, take and week of history is still there. The 3 plans and the 30 own exercises changed most recently stay editable; the rest are marked read-only and can still be opened, practiced and deleted. The first active plan stays active; the others become inactive. Extra clips, tablatures and takes are kept.

**Why this priority**: Without it, a limit becomes data loss, and a user who loses work does not come back (constitution IX). It is the main risk of putting limits in force.

**Independent Test**: Take a Pro account with 12 plans and 40 own exercises, 3 of them active, one exercise with 6 clips; move it to Free. Count: 3 plans and 30 exercises editable, 9 plans and 10 exercises read-only, one plan active and two inactive, all 6 clips present. Nothing was deleted and nothing was changed other than the active plans.

**Acceptance Scenarios**:

1. **Given** a Pro account with 12 plans, **When** it moves to Free, **Then** the 3 plans changed most recently are editable and the other 9 are read-only, and all 12 remain.
2. **Given** a read-only plan, **When** the user opens it, activates it or practices it, **Then** each works; **When** they try to rename it or change its blocks, **Then** it is refused with the limit explained.
3. **Given** a read-only plan or exercise, **When** the user deletes it, **Then** it is deleted like any other.
4. **Given** a user with 12 plans on Free who deletes plans until 3 remain, **When** only 3 plans remain, **Then** every remaining plan is editable.
5. **Given** a user with 3 active plans on Pro, **When** the account moves to Free, **Then** the first active plan in the practice order stays active and the other two are inactive, still present and unedited.
6. **Given** a user with 40 own exercises on Free, **When** they delete one editable exercise, **Then** the most recently changed read-only one becomes editable, so 30 stay editable until fewer than 30 remain.
7. **Given** a read-only exercise, **When** the user logs a clean tempo or practices it in a session, **Then** it is recorded as for any exercise; practice is never refused.
8. **Given** a data export is requested by a Free account with read-only items, **When** it is produced, **Then** it contains everything, exactly as on Pro.

---

### User Story 4 - Extras are kept, playable and removable but not growable (Priority: P2)

On Free, an exercise that has more than 3 clips (from Pro or from a copied plan) keeps all of them. All play and can be removed, but none can be added until the count is under 3. The same holds for tablatures above 1 and takes above 1: all kept, shown and playable, removable, none added.

**Why this priority**: It completes the "nothing is deleted" promise for the per-exercise limits. It ranks after the plan and exercise limits because it affects fewer people.

**Independent Test**: Move an account with an exercise that has 6 clips, 3 tablatures and 4 kept takes to Free: open it, play all 6 clips, view all tablatures, play all takes; remove one clip and try to add one back (refused while at 5); remove down to 2 and add one (accepted).

**Acceptance Scenarios**:

1. **Given** a Free account and an exercise with 6 clips, **When** the user plays each, **Then** all 6 play; **When** they try to add a seventh, **Then** it is refused; **When** they remove one, **Then** it is removed.
2. **Given** an exercise with 3 tablatures on Free, **When** the user opens it, **Then** all 3 are present and can be viewed in practice; all 3 can be edited and removed, and a fourth cannot be added; on a read-only exercise none can be edited.
3. **Given** an exercise with 4 takes on the device on Free, **When** the user opens it, **Then** all 4 can be played and deleted; **When** they start a recording, **Then** the limit is shown before recording and nothing is recorded until a take is deleted.
4. **Given** an exercise with 1 kept take on Free, **When** the user starts a recording, **Then** the limit is explained and the user can delete the kept take to record a new one.
5. **Given** a recording that was started while the account was on Pro, **When** the tier changes before it ends, **Then** the recording finishes and is kept.

---

### User Story 5 - Progress looks back 4 weeks, tempo stays all-time (Priority: P2)

On Free, Progress lets the user look back over the last 4 weeks, counting the current one. An older week is not shown, and says why, how to see it and that Pro raises it. The all-time tempo progress per exercise stays visible. The older weeks are kept and return in full with Pro.

**Why this priority**: History is one of the three things Pro is meant to deepen, and it is visible every week. It ranks below the limits that can lose work.

**Independent Test**: With a Free account that has 10 weeks of history, open Progress: the current week and the 3 before it can be opened; the fifth-oldest week shows the limit message; the per-exercise tempo progress shows first, latest and target tempo from all time.

**Acceptance Scenarios**:

1. **Given** a Free user with 10 weeks of history, **When** they browse previous weeks, **Then** the current week and the 3 before it are available and the rest are not.
2. **Given** a link to an older week (a bookmark or an address typed), **When** a Free user opens it, **Then** the limit is explained and no data of that week is shown.
3. **Given** the per-exercise tempo progress, **When** a Free user opens it, **Then** it shows the first, latest and target tempo from all time, including tempo logged before the 4 weeks.
4. **Given** a Free user whose history is under 4 weeks, **When** they open Progress, **Then** nothing is hidden and no limit message appears.
5. **Given** the account returns to Pro, **When** it opens Progress, **Then** every week is available again with the data as before.

---

### User Story 6 - Returning to Pro, or changing tier mid-session, is seamless (Priority: P2)

When a user returns to Pro, everything is as before: every plan and exercise is editable, every clip, tablature and take is available. When the tier changes while a practice session is in progress, the session finishes unaffected; the new tier applies from the next screen or session.

**Why this priority**: It closes the loop on "nothing is lost", and a mid-session change must never cost a practice (constitution I).

**Independent Test**: Move an account to Free and back; compare everything the user holds before and after: identical, including which plans are active, when activation was not changed on Free. Change the tier of an account during an open session: the session's timer, blocks, metronome and recorder keep working until it ends.

**Acceptance Scenarios**:

1. **Given** an account that moved from Pro to Free and back, **When** the user opens their plans and exercises, **Then** all are editable and nothing is missing or altered.
2. **Given** plans that became inactive at the move, **When** the account returns to Pro, **Then** they are active again, as before the move, unless the user changed activation while on Free, in which case the activation stored by that change applies.
3. **Given** a practice session in progress, **When** the account's tier changes, **Then** the session continues with the plans, exercises, tools and takes it started with, and completes and records its facts.
4. **Given** the session has ended, **When** the user opens the next screen, **Then** the new tier applies.
5. **Given** a device that is offline, **When** it applies limits to takes and tools it holds, **Then** it follows the tier the server last gave it, and corrects at the next contact.

---

### Edge Cases

- A Free user has exactly 30 own exercises (or 3 plans, 3 clips, 1 tablature): at the limit, all are editable; only additions are refused.
- A Free user has fewer than the limit and does a bulk action that would pass it (duplicating a plan at 2 plans is fine, a copy of a plan at 3 is not): the action is all or nothing; nothing is half created.
- Two requests at the same moment would take an account over a limit (two tabs creating the 30th exercise): at most one succeeds, as on Pro.
- Several items were changed at the same moment (equal change time): the editable ones are chosen by a stable rule, so the same items are editable every time the account is looked at.
- A plan uses a read-only exercise: the plan stays practicable; the exercise stays practicable; neither is deleted.
- A read-only plan refers to exercises that are editable (or the reverse): each follows its own status.
- A plan and its exercises in a copied plan: the exercises are not counted, the plan is counted as a plan.
- Deleting an exercise that is used in a plan: the existing behavior of deleting stays as it is.
- Publishing or withdrawing a plan from a Free account with read-only plans is not editing; it behaves as on Pro (gallery publishing is free).
- A tier that cannot be read at that moment: practice features keep working using the last tier known; a limit is never invented from a failed read, and a refusal is never silent.
- A Free user opens an older week while offline: the same rule applies using the last tier known, and the data is not shown from the device either.
- The user is on Pro with more than 4 weeks of history and moves to Free, then back: no history was lost or moved.
- Bilingual: every message, in both languages, is complete; the quantity is stated as a number, with singular and plural correct.
- Accessibility: a refused action announces the message to assistive technology and moves focus to it; a limit is never conveyed by color alone.
- A user at the limit tries to restore the typed content after the message: after the user makes room, resubmitting works and nothing else is needed.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: For an account on Free, the product MUST refuse creating an own exercise beyond 30, by every route (new, duplicate, customize a team template), and MUST refuse creating a plan beyond 3, by every route (new, duplicate, copy from the gallery).
- **FR-002**: For an account on Free, the product MUST refuse activating a plan when 1 is already active, and MUST refuse adding a video clip beyond 3 per exercise, a tablature beyond 1 per exercise, and starting a recording on an exercise that already has 1 kept take.
- **FR-003**: For an account on Free, Progress MUST offer the current Monday-to-Sunday week and the 3 before it (oldest visible Monday = current Monday minus 21 days); older weeks MUST NOT be shown by any route, including a direct address, and the per-exercise tempo progress, the week streak and this week's totals MUST stay computed from all time.
- **FR-004**: Every Free value in FR-001 to FR-003 MUST be read from the single source of tier limits built in feature 057; this feature MUST NOT introduce a copy of any tier value in any module, template, script or device code, and the server MUST enforce each limit on every write, whatever the client shows.
- **FR-005**: Every refusal for a limit MUST show, in the account's language: what the limit is (with its number), what the user can do now, and that Pro raises it. It MUST NOT name a price or offer a purchase. It MUST be announced to assistive technology and MUST NOT rely on color alone.
- **FR-006**: A form refused for a limit MUST keep everything the user typed, so that after making room the same submission succeeds without retyping.
- **FR-007**: Exercises that arrive with a copied gallery plan MUST NOT count towards the 30 own exercises, MUST arrive complete (all clips, tablatures and fretboard material, even above the Free limits), and MUST stay outside the count afterwards. Team templates MUST NOT count.
- **FR-008**: Duplicating an own or copied exercise MUST create an own exercise (counted, refused at the limit) carrying all of its content, extras included. A copy of a gallery plan MUST be all or nothing: a plan copy refused for the plan limit MUST create nothing, and an accepted copy MUST create the whole plan with every exercise.
- **FR-009**: When an account moves from Pro to Free, the product MUST delete nothing and MUST NOT alter any content. The 3 plans and the 30 own exercises changed most recently MUST stay editable; every other plan and own exercise MUST be read-only. "Changed" means the user created or edited its content; activating, deactivating, practicing, logging a tempo, recording and opening MUST NOT count as a change. Ties MUST resolve the same way every time: last content change newest first, then creation time newest first, then permanent identifier highest first. Exercises that arrived with a copied plan are outside this set and never read-only.
- **FR-010**: A read-only plan or exercise MUST still be able to be opened, practiced (including logging tempo and completing blocks) and deleted. A read-only plan MUST still be able to be activated, within the active-plan limit. Every other change to its content MUST be refused with the explanation of FR-005.
- **FR-011**: A read-only item MUST be marked as read-only wherever it is listed or opened, with the reason and what to do (FR-005), so that no change is attempted blindly.
- **FR-012**: The set of editable plans and exercises MUST follow the items that exist: when an editable item is deleted and others remain, the next most recently changed read-only item MUST become editable; when the number of items is at or under the limit, every item MUST be editable.
- **FR-013**: On Free, only the first active plan in the order the user chose for practicing MUST be active; every other plan that was active on Pro MUST be inactive on Free, without any other change. The stored activation is not rewritten by the move; it is read through the tier, so on return to Pro the plans that were active before are active again (as long as the user did not change activation on Free). The first activation or deactivation the user makes on Free MUST store the activation as it is then seen, so plans hidden by the limit do not reappear on Free. No operation runs at the change of tier and none is defined for other features to call: the rule MUST hold identically however the tier changes (team action, trial ending, renewal lapsing by time).
- **FR-014**: When an exercise has more clips, tablatures or kept takes than Free allows (from Pro or from a copied plan), all MUST be kept, shown, played and removable by the user; none MUST be addable until the count is under the limit. On an editable exercise every existing clip and tablature MUST stay editable; on a read-only exercise none MUST be editable. Exercises that arrived with a copied plan MUST never be read-only.
- **FR-015**: A recording MUST NOT start when it could not be kept; the limit MUST be shown before it starts, with the option to delete a kept take. A recording that has started MUST NOT be discarded because of a limit or a tier change.
- **FR-016**: When an account returns to Pro, every plan, exercise, clip, tablature, take and week of history MUST be available and editable as before, with no data changed by the stay on Free.
- **FR-017**: A change of tier while a practice session is in progress MUST NOT interrupt, shorten or alter that session or the facts it records. The new tier MUST apply from the next screen or session. Tools and takes that exist only on the device MUST follow the tier the server last gave it, and MUST work offline using it.
- **FR-018**: Data export and account deletion MUST NOT depend on the tier: the export MUST include every item, read-only or not, and deletion MUST remove them all.
- **FR-019**: The behavior for accounts on Pro MUST be unchanged: no new refusal, no read-only marking, no hidden week, no message.
- **FR-020**: Every message and label added by this feature MUST exist in both languages of the product, with the right singular and plural for the number stated.
- **FR-021**: A limit MUST hold under concurrent requests: two requests at the same moment that would take an account over a limit MUST end within it.
- **FR-022**: The tier an action uses MUST be the stored one at the time of the action; no request, form value, address, cookie or value kept on the device may name a tier or a limit and take effect.
- **FR-023**: This feature MUST NOT move an account between tiers, take payment, describe prices, or lock a tool that Free lacks altogether; those belong to other features of this wave.

### Key Entities

- **Account tier**: Free or Pro, stored with the account since feature 057; read, never written, by this feature.
- **Tier limits**: the numbers per tier in the one source (own exercises, plans, active plans, clips and tablatures per exercise, kept takes per exercise, weeks of history); each a number or "unlimited".
- **Own exercise**: an exercise the user made (created, duplicated or customized from a team template); the only kind that counts towards the exercise limit.
- **Copied exercise**: an exercise that arrived with a copied gallery plan; outside the count; may exceed the clip and tablature limits.
- **Editable set**: the plans and own exercises, up to the limit, changed most recently; every other item is read-only. Derived from the items and the tier, never stored as a separate list.
- **Read-only item**: a plan or own exercise outside the editable set; open, practice and delete only.
- **Limit message**: the explanation shown whenever a limit stops an action: the limit, what to do now, that Pro raises it.
- **Kept take**: a recording kept on the device for an exercise; counted per exercise on the device.
- **Week of history**: a week in Progress; the current week and 3 before it are visible on Free.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A Free account is refused at exactly the 31st own exercise, the 4th plan, the 2nd active plan, the 4th clip per exercise, the 2nd tablature per exercise and the 2nd kept take per exercise, and at no earlier count, in every route that can add one.
- **SC-002**: 100% of limit refusals state the limit, what to do now and that Pro raises it, in both languages, and 0 refusals state a price or offer a purchase.
- **SC-003**: 100% of forms refused for a limit still hold what the user typed, and the same submission succeeds after the user makes room, without retyping.
- **SC-004**: After any move from Pro to Free, the number of plans, exercises, clips, tablatures, takes and weeks of history held is identical to before (0 items deleted), and no content is changed; on Free exactly one plan (the first active in practice order) is active.
- **SC-005**: For an account of 12 plans and 40 own exercises moved to Free, exactly 3 plans and 30 exercises are editable, the rest are read-only and each of them can still be opened, practiced and deleted.
- **SC-006**: After a move back to Pro, 100% of items are editable and 0 items differ from before the stay on Free (the plans active before the move are active again unless the user changed activation on Free).
- **SC-007**: Copying a gallery plan to a Free account yields a plan with 100% of its exercises, clips, tablatures and fretboard material, while the user's count of own exercises stays the same.
- **SC-008**: A practice session in progress at the moment of a tier change completes with 0 interruptions and all its facts recorded.
- **SC-009**: A Free user sees the current week and the 3 before it in Progress and 0 older weeks by any route; the per-exercise tempo progress shows the full history in 100% of cases.
- **SC-010**: 0 tier values for these limits exist outside the single source of limits, and 0 requests that name a tier or a limit change the result.
- **SC-011**: A person on Pro sees no difference in any screen, message or count after this feature.

## Assumptions

- No account is on Free for the public until feature 005 of this wave opens sales; this feature is verified with accounts the team or the test tooling places on Free, and no screen or request available to a person moves an account between tiers.
- The Free values (30, 3, 1, 3, 1, 1, 4 weeks) are recorded in feature 057 and are starting points; this feature reads them and holds no copy, so changing one number changes both the limit and its message in one place.
- "Not counting copied exercises" and "most recently changed stay editable" are proposals of the brief; the Clarifications record the interpretation used. Both can be changed without altering data, because the editable set is derived, not stored.
- Free's audio-link count and the other tools that Free lacks altogether belong to feature 002 of this wave; this feature does not enforce them.
- Existing safety limits (30 blocks a day, 16 measures per tablature, 2 minutes per take, 5 publications in 24 hours) are the same in both tiers and stay as they are.
- A moderate number of items is expected per account (tens, not thousands), so deriving the editable set at the time it is needed gives a response that feels immediate.
- Plans that are inactive on Free only because of the limit are active again on return to Pro (operator answer, option B); no tier-change operation exists or is needed.
- A device that has never had the tier from the server treats the account as Pro, as in feature 057, so a limit is never invented from a failed read.
- Wording of the messages is written in this feature in both languages; the names of the tiers and the words "Pro raises it" are the only mention of Pro, with no price and no purchase action.
