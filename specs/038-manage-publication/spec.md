# Feature Specification: Update and Withdraw a Publication

**Feature Branch**: `feature/038-manage-publication`

**Created**: 2026-12-12

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/breakdown/006-community-gallery/002-manage-publication.md (id 002, manage-publication)."

## Clarifications

### Session 2026-12-12

Derived from a source:

- Q: What states does a publication have? → A: Three: "published", "withdrawn by author" and "withdrawn by team". Only "published" publications appear in the gallery list, search, filters and open for copying. This feature moves a publication between "published" and "withdrawn by author" in both directions. "Withdrawn by team" is defined here as a state but is entered only by the team withdrawal feature (006/004), which is out of scope. (Source: DM-12 and its lifecycle; FR-15.12, FR-15.13.)
- Q: How does the plan list mark published plans? → A: Each plan in the list of plans shows a "Published" mark, with text and not color alone, when its publication is in the "published" state. A plan whose publication is withdrawn is not marked. (Source: FR-8.4.)
- Q: When does a plan show "unpublished changes"? → A: When the published plan differs from the snapshot in anything the snapshot contains: the week and its blocks (added, removed, reordered, changed minutes, tempo or other non-private block settings) or any exercise used by the plan (name, instructions, video clips, audio links, tablature, fretboard). Changes to block notes, tempo log entries, sessions, recordings, the plan's own name or the active-plan choice are private or not part of the snapshot and do not count. The indication disappears once the publication is updated or if the plan returns to the same content as the snapshot. It is shown on the Plan screen and in the list of plans. (Source: EC-8.8, FR-15.12.)
- Q: What does "Update publication" do? → A: It opens the same preview used when publishing, built from the plan's current state, with the exact content that will become public and the same statement of what is never published. On confirmation the publication's snapshot is replaced by that content, and the publication keeps its place in the gallery list ordering by its original publication date. Title, description, level and topics are shown in the same form, prefilled with the current values, and the author may edit them in the same step. Until confirmation the gallery keeps showing the old snapshot. (Source: FR-15.12; A-19; prompt: "showing again what becomes public before confirming".)
- Q: Does an update count toward the publication limit? → A: No. The limit of 5 per rolling 24 hours counts new publications only, including publishing again after a withdrawal. Updating does not count and is not refused by the limit. (Source: Q-4 default in 006/001; an update creates no new gallery entry.)
- Q: What happens to a publication after "Withdraw from gallery"? → A: It leaves the gallery list, search, filters and its detail address immediately, with no waiting. The detail address then shows the existing "plan not available" state. The plan stops showing as published and offers "Publish to gallery" again. The withdrawn publication's content is kept so it is not lost, but it is not visible to anyone except through the author's own republishing flow. (Source: FR-15.13, EC-8.3, DM-12.)
- Q: What happens when the author publishes again after withdrawing? → A: The author goes through the normal publish flow, with a form and preview built from the plan's current state. The previous title, description, level and topics are prefilled. Confirming makes the same publication "published" again with a new snapshot, sets its publication date to the republish time and counts toward the publication limit. A plan still has at most one publication record. (Source: DM-12 lifecycle "author publishes again"; 006/001 Q about one live publication.)
- Q: What does another user see when they are viewing a publication that gets withdrawn? → A: Their view is not interrupted. When they try to copy it, the copy is refused, nothing is created in their account and they are told the plan is no longer available. The same happens when they open its address afterwards. A copy already completed is unaffected. (Source: EC-8.3, FR-15.14.)
- Q: What happens to copies other users already made? → A: They remain fully intact and independent when the author updates or withdraws, including the recorded origin with the publication title and author name as recorded at copy time. No one who copied is notified (Q-7 and A-25 are outside this feature). (Source: FR-15.14, A-25.)
- Q: What does the delete-plan confirmation say for a published plan? → A: The confirmation says the publication will be withdrawn as well. Confirming deletes the plan and withdraws its publication in one all-or-nothing step. Copies are unaffected. A plan that is not published, including one with a withdrawn publication, shows the usual confirmation without this statement. This replaces the 006/001 behavior in which a publication stayed listed after its source plan was deleted. (Source: EC-3.7; prompt scenarios.)
- Q: Who can update or withdraw? → A: Only the owner of the plan. A request for another user's publication behaves as "not found" and changes nothing. Signed-out visitors are sent to sign-in. (Source: NFR-3.3; Constitution Principle II.)

Assumed defaults (conventional, adjustable without data-model change):

- Update confirmation keeps the same consistency rules as publishing: it carries a fingerprint of the previewed content; if the plan or any of its exercises changed since the preview, confirmation is refused, the author is told the plan changed and sees the refreshed preview to confirm again. Each opening of the update flow has a request identifier, and repeated or concurrent confirmations with the same identifier produce one update.
- Update re-checks video and audio addresses with the same rules as publishing, and refuses with a message naming the exercise to fix. It also refuses when the plan has no blocks, with the same explanation as publishing, and the old snapshot stays in the gallery.
- Withdrawing asks for a single confirmation that states the plan leaves the gallery immediately and that copies already made are not affected. Withdrawing an already withdrawn publication is harmless and reports that it is already withdrawn.
- A publication "withdrawn by team" is not touched by this feature: the plan shows neither the "Update publication" nor "Withdraw from gallery" action for it and is not marked as published. How the author sees and resolves it belongs to 006/004.
- Title and description rules, level, topics, the terms-of-use line and the plan-owner rule are the same as in publishing (006/001).
- The author's name shown is still the current display name; updating does not change the copy-time name kept by existing copies.
- "Unpublished changes" is a derived indication, not a state; it never changes what the gallery shows.

### Session 2026-12-12 (clarify review)

Derived from a source:

- Q: Is publishing again after a withdrawal the same publication or a new one? → A: The same publication. A plan has at most one publication record in any state; "author publishes again" moves that same publication from "withdrawn by author" back to "published" (DM-12 lifecycle), keeping its identifier. Its title, description, level, topics and snapshot are replaced with the confirmed values. Copies made before the withdrawal therefore still match it for the "already copied" warning (EC-8.5). (Source: DM-12 lifecycle `WithdrawnByAuthor --> Published`; 037 data model "at most one publication per plan".)
- Q: Can the author publish again a plan whose publication was withdrawn by the team? → A: Not through this feature. While the publication is "withdrawn by team", the Plan screen offers none of "Publish to gallery", "Update publication" or "Withdraw from gallery", and the plan is not marked "Published" and shows no "unpublished changes". The condition for republishing (the author must first change the plan) and the "withdrawn by the team" notice belong to 006/004. (Source: DM-12 lifecycle `WithdrawnByTeam --> Published: author changes the plan and publishes again`; 004-team-moderation prompt.)

Assumed defaults (conventional, adjustable without data-model change):

- Dates: confirming an update keeps "published at" and sets "updated at" to the confirmation time; the gallery position stays by "published at". Publishing again after a withdrawal counts as a new publication (FR-009), so it sets "published at" to the republish time and the publication appears as the newest in the gallery list. The gallery detail and card show no extra "updated" date in this feature.
- "Unpublished changes" is computed by building the snapshot exactly as publishing would at this moment (same content, same rules, as the author currently sees it) and comparing it with the stored snapshot. Title, description, level and topics are not part of the comparison. Because the snapshot holds exercises "as the author sees them", a change to a team exercise the plan uses, or a change of the author's content language that alters how a team exercise is shown, also shows "unpublished changes". The indication is shown only while the publication is "published", never for a withdrawn one.
- "Update publication" is offered on every "published" plan, with or without unpublished changes, so the author can also change only the title, description, level or topics.
- The update and withdraw actions live on the Plan screen only. The gallery detail of the author's own publication keeps the "Yours" badge from 006/001 and gains no management actions.
- Deleting a plan whose publication is already withdrawn (by the author or the team) shows the usual confirmation and leaves that withdrawn publication as it is, without a source plan and invisible to everyone; it is erased with the author's account. Only a "published" publication is withdrawn by plan deletion.
- Publications left "published" without a source plan by the 006/001 behavior (source plan deleted before this feature) are moved to "withdrawn by author" when this feature is installed, so after it no "published" publication exists without a source plan. Their content is kept and erased with the author's account.
- After a withdrawal, a user who already has the publication's detail open and tries to copy it sees the "plan no longer available" message in place; their screen is not otherwise refreshed.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - See which plans are published and whether they have unpublished changes (Priority: P1)

An author with several plans opens the list of plans. Plans whose publication is in the gallery are marked "Published". When they edit a published plan, for example by adding a block, the gallery keeps showing the version that was published, and the plan, on its screen and in the list, says it has unpublished changes.

**Why this priority**: The author needs to know what the gallery shows compared with what they have now before deciding to update; it is the base of the other stories.

**Independent Test**: With a published plan, add a block and verify that the plan shows "Published" and "unpublished changes" while the gallery detail still shows the original week.

**Acceptance Scenarios**:

1. **Given** an author with one published and one unpublished plan, **When** they open the list of plans, **Then** only the published plan carries the "Published" mark.
2. **Given** a published plan with no edits since publishing, **When** the author views it, **Then** it does not show "unpublished changes".
3. **Given** a published plan, **When** the author adds a block, **Then** the plan shows "unpublished changes" and the gallery still shows the previous version.
4. **Given** a published plan, **When** the author edits only a block note, **Then** it does not show "unpublished changes".
5. **Given** a published plan with unpublished changes, **When** the author undoes the change so the plan equals the snapshot again, **Then** the indication disappears.

---

### User Story 2 - Update the publication with the plan's current state (Priority: P1)

An author with a published plan that has unpublished changes chooses "Update publication". They see the same preview used to publish, with the plan's current content, what is never published and their display name, and may adjust title, description, level and topics. On confirming, the gallery shows the new content.

**Why this priority**: It is how improvements reach the gallery without losing the entry.

**Independent Test**: Publish a plan, add a block, update, and verify the gallery detail shows the new block and the plan no longer shows "unpublished changes".

**Acceptance Scenarios**:

1. **Given** a published plan with a new block, **When** the author chooses "Update publication", **Then** a preview of the current state is shown with what is never published, before anything changes.
2. **Given** the preview, **When** the author confirms, **Then** the gallery shows the new block, the "unpublished changes" indication disappears and the author is told the update is live.
3. **Given** the preview, **When** the author leaves without confirming, **Then** the gallery still shows the old snapshot.
4. **Given** another user copied the plan before the update, **When** the author updates, **Then** that copy is unchanged.
5. **Given** the plan changed between preview and confirmation, **When** the author confirms, **Then** the update is refused, the author is told the plan changed and sees the refreshed preview.
6. **Given** an author who has reached the publication limit, **When** they update a publication, **Then** the update proceeds.
7. **Given** a double submit of the confirmation, **When** it is processed, **Then** one update happens.

---

### User Story 3 - Withdraw the publication and publish again later (Priority: P1)

An author chooses "Withdraw from gallery" on a published plan and confirms. The publication leaves the gallery at once and the plan no longer shows as published. Later the author can publish the plan again. A user who was viewing the publication and tries to copy it is told the plan is no longer available.

**Why this priority**: The author must always be able to take their content down; it protects their ownership and privacy.

**Independent Test**: Withdraw a publication, verify that it is absent from the gallery and search and its address shows "plan not available", then publish again and verify it is back.

**Acceptance Scenarios**:

1. **Given** a published plan, **When** the author withdraws it and confirms, **Then** it leaves the gallery list, search and filters immediately and the plan no longer shows as published.
2. **Given** another user viewing the publication, **When** the author withdraws it and the user tries to copy it, **Then** nothing is copied and they are told the plan is no longer available.
3. **Given** a withdrawn publication, **When** the author opens the Plan screen, **Then** "Publish to gallery" is offered again with the previous title, description, level and topics prefilled.
4. **Given** a withdrawn publication, **When** the author publishes again and confirms, **Then** the plan is published with a snapshot of its current state.
5. **Given** another user copied the plan earlier, **When** the author withdraws it, **Then** the copy remains intact with its recorded origin.
6. **Given** the author opens the withdraw action and cancels, **Then** nothing changes.

---

### User Story 4 - Deleting a published plan withdraws its publication (Priority: P2)

When the author deletes a published plan, the confirmation tells them the publication will be withdrawn as well, and confirming does both.

**Why this priority**: Prevents an orphan publication in the gallery that the author can no longer manage.

**Independent Test**: Delete a published plan, check the confirmation text and that the publication is gone from the gallery afterwards.

**Acceptance Scenarios**:

1. **Given** a published plan, **When** the author starts deleting it, **Then** the confirmation states that its publication will be withdrawn too.
2. **Given** that confirmation, **When** the author confirms, **Then** the plan is deleted and the publication leaves the gallery.
3. **Given** an unpublished plan, **When** the author starts deleting it, **Then** the usual confirmation is shown without that statement.
4. **Given** copies by other users, **When** the author deletes the published plan, **Then** the copies remain intact.

---

### Edge Cases

- The plan has no blocks when the author confirms an update: refused with the same explanation as publishing; the old snapshot stays public.
- An address in an exercise fails re-validation at update time: update refused naming the exercise; the old snapshot stays public.
- Another user opens the withdrawn publication's address or tries to copy it: "plan not available"; nothing is created.
- The author withdraws from two tabs or double-submits: one withdrawal; the other reports it is already withdrawn.
- The author updates in one tab and withdraws in another: the update confirmation is refused because the publication is no longer published and the author is told so.
- Publication withdrawn by the team: no "Publish to gallery", "Update publication" or "Withdraw from gallery" action, no "Published" mark and no "unpublished changes" indication.
- A team exercise used by a published plan changes, or the author's content language changes how it is shown: "unpublished changes" is shown, because the snapshot holds exercises as the author sees them.
- Deleting a plan whose publication is already withdrawn: usual confirmation; the withdrawn publication stays withdrawn.
- Publications left "published" without a source plan by 006/001: moved to "withdrawn by author" when this feature is installed.
- A user who copied before a withdrawal copies again after republishing: the "already copied" warning still applies, because it is the same publication.
- Update or withdraw requested by someone who is not the plan's owner: behaves as not found; nothing changes.
- Update when the plan has no unpublished changes: allowed, produces an identical snapshot, and the author is told nothing had changed.
- Edits to title, description, level or topics only during an update: the new values are published with the current content.
- Deleting the account: all the author's publications, in any state, are erased with the account as in 006/001; copies stay.
- Publishing again after a withdrawal when the author is at the limit of new publications: refused with the limit message of 006/001.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: A publication MUST be in exactly one of the states "published", "withdrawn by author" or "withdrawn by team". Only "published" publications MUST appear in the gallery list, search and filters or be openable and copyable; this feature MUST allow the moves "published" to "withdrawn by author" and back to "published" by publishing the same publication again, and MUST NOT enter or leave "withdrawn by team". A plan MUST have at most one publication record in any state.
- **FR-002**: The list of plans MUST mark each plan whose publication is "published" with a "Published" mark conveyed by text, not color alone.
- **FR-003**: A published plan MUST show "unpublished changes", on its screen and in the list of plans, whenever its week, blocks (excluding notes) or any exercise it uses differs from the published snapshot, and MUST NOT show it for changes to block notes, tempo log entries, sessions, recordings, the plan's name or the active-plan choice. The comparison MUST use the snapshot as publishing would build it now (exercises as the author currently sees them) and MUST exclude title, description, level and topics. The indication MUST disappear after an update or when the plan equals the snapshot again, and MUST NOT be shown for a publication that is not "published".
- **FR-004**: While a published plan has unpublished changes, the gallery MUST continue to show the published snapshot unchanged.
- **FR-005**: A published plan MUST offer "Update publication" (whether or not it has unpublished changes) and "Withdraw from gallery" to its owner on the Plan screen. A plan whose publication is "withdrawn by team" MUST offer none of "Publish to gallery", "Update publication" or "Withdraw from gallery" in this feature.
- **FR-006**: "Update publication" MUST show a preview of exactly what becomes public from the plan's current state, including the author's display name and the statement that notes, tempo history, recordings and email are never published, before any change is made. The form with title, description, level and topics MUST be prefilled with the current values and MUST apply the validation rules of publishing.
- **FR-007**: Confirming an update MUST replace the snapshot with the previewed content, set the publication's "updated at" to the confirmation time and keep its original publication date and gallery position. If the plan or its exercises changed since the preview, the update MUST be refused and the refreshed preview shown. Repeated or concurrent confirmations of the same update request MUST produce one update.
- **FR-008**: An update MUST be refused, leaving the previous snapshot public, when the plan has no blocks, when any video or audio address fails the validation of publishing (naming the exercise), or when the publication is no longer "published".
- **FR-009**: An update MUST NOT count toward the publication limit; only new publications, including republishing after a withdrawal, count.
- **FR-010**: "Withdraw from gallery" MUST ask for one confirmation stating that the plan leaves the gallery immediately and that copies already made are not affected. On confirmation the publication MUST become "withdrawn by author" and leave the gallery list, search, filters and detail address immediately.
- **FR-011**: After a withdrawal the plan MUST stop showing as published and MUST offer "Publish to gallery" again, with the previous title, description, level and topics prefilled; publishing again MUST follow the publishing rules of 006/001 (including the publication limit) and MUST return the same publication, with the same identifier, to "published" with a new snapshot, the confirmed title, description, level and topics, and its publication date set to the republish time.
- **FR-012**: When a withdrawn publication is opened or a copy of it is attempted, including by a user who was already viewing it, the system MUST create nothing and MUST tell the user the plan is no longer available.
- **FR-013**: Updating or withdrawing MUST NOT change, remove or notify anyone about copies other users already made, including their recorded origin.
- **FR-014**: When the owner deletes a published plan, the confirmation MUST state that its publication will be withdrawn as well, and confirming MUST delete the plan and withdraw the publication together (all or nothing). The statement MUST NOT appear for a plan that is not published; deleting a plan whose publication is already withdrawn MUST leave that publication withdrawn and unchanged.
- **FR-019**: When this feature is installed, every "published" publication that no longer has a source plan MUST be moved to "withdrawn by author", keeping its content; afterwards no "published" publication may exist without a source plan.
- **FR-015**: Only the plan's owner MUST be able to update, withdraw or republish; any other request MUST behave as not found and change nothing.
- **FR-016**: All new interface text, including confirmations, marks and messages, MUST be available in every supported interface language, with correct plurals.
- **FR-017**: Published text and addresses shown by the new preview, marks and messages MUST remain treated as untrusted plain text.
- **FR-018**: New or changed screens and states MUST meet the accessibility rules of the product: keyboard operation, accessible names, announced state of marks and results of actions.

### Key Entities *(include if feature involves data)*

- **Publication**: The public snapshot of a plan with its title, description, level, topics, publication date ("published at", reset on republish), "updated at" (set on update), owner, frozen content and a state of "published", "withdrawn by author" or "withdrawn by team". A plan has at most one publication in any state; republishing reuses it.
- **Unpublished changes**: A derived indication comparing the plan's current content with its published snapshot; not stored as a state.
- **Plan**: Existing entity; gains the visible marks "Published" and "unpublished changes", and its deletion now withdraws its publication.
- **Copy**: Existing entity made by another user; independent of later updates and withdrawals.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: An author can update a publication, from the plan screen to seeing the confirmation, in under 1 minute.
- **SC-002**: After a withdrawal is confirmed, the publication is absent from the gallery list and search for any user on their next request (0 seconds of delay), and 100% of copy attempts afterwards are refused with the "no longer available" message.
- **SC-003**: Until an update is confirmed, the gallery shows the published snapshot in 100% of views, whatever edits the author made to the plan.
- **SC-004**: 100% of private changes (notes, tempo history, sessions, recordings) leave the plan without the "unpublished changes" indication, and 100% of changes to the week, blocks or used exercises show it.
- **SC-005**: Updates and withdrawals change 0 existing copies made by other users.
- **SC-006**: 100% of confirmations to delete a published plan state that the publication will be withdrawn, and 100% of such deletions leave no publication from that plan in the gallery.
- **SC-007**: An author can withdraw and then publish again the same plan in under 3 minutes, with the previous title, description, level and topics offered ready.

## Assumptions

- Publishing a plan (006/001) exists and provides the form, preview, snapshot, rate limit, gallery list, detail view and copy flow that this feature builds on.
- Withdrawal by the team (006/004) and reporting (006/003) are out of scope, as is notifying people who copied (Q-7).
- The state "withdrawn by team" is recognised by this feature only as a state in which no gallery visibility and no author actions apply; the republish condition and the author notice belong to 006/004.
- The limit on new publications stays 5 per rolling 24 hours, held in one adjustable server constant.
- A publication withdrawn by the author keeps its content so that it can be prefilled when republishing; it is erased only when the author's account is deleted.
- The wave is deployed publicly only after 006/003 and 006/004 are merged (constitution); this feature adds no feature flag.
