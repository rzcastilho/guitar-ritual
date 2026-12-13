# Feature Specification: Team Moderation of the Gallery

**Feature Branch**: `feature/040-team-moderation`

**Created**: 2026-12-12

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/breakdown/006-community-gallery/004-team-moderation.md (id 004, team-moderation)."

## Clarifications

### Session 2026-12-12

Derived from a source:

- Q: How does the team moderate, given there are no screens? → A: Through the same restricted team operation used to load template content (009): its own team identity per person with a label, explicit authorization, separate from user accounts, never able to sign in to screens. No admin screen and no in-product moderator role are built. (Source: INT-7, P-5, 009 FR-013, scope boundary.)
- Q: What can the team do? → A: Three things on a publication: **check its reports** (read), **withdraw it** from the gallery, and **restore** one withdrawn by mistake. (Source: prompt, FR-17.)
- Q: What does withdrawal do? → A: It takes effect immediately: the publication moves to "withdrawn by team" and disappears at once for everyone from the gallery list, search, filters, detail address and copying. The detail address shows the existing "plan not available" state. (Source: DM-12, EC-8.3, prompt.)
- Q: What does restoring do? → A: A publication "withdrawn by team" returns to "published" exactly as it was: same title, description, level, topics, content snapshot, publication date and identifier. (Source: prompt scenario.)
- Q: What does the author see and what can they do? → A: On the plan, a visible notice "Publication withdrawn by the team". Publishing stays unavailable until the author changes the plan (at least one block). Once changed, the normal publish flow is offered again, with the earlier title, description, level and topics prefilled. (Source: prompt, DM-12 lifecycle, 038 deferral.)
- Q: What counts as "changing the plan" to lift the republish block? → A: Any change to the week or its blocks (add, remove, reorder, change minutes, tempo or other publication-visible block settings) or to an exercise the plan uses, measured against the content the team withdrew — the same kind of change that makes a published plan show "unpublished changes" (038). Changes to private data (notes, tempo log, sessions, recordings, plan name, active-plan choice) do not count. (Source: prompt "until they change some block", 038 FR-003.)
- Q: What happens to copies other users already made? → A: Nothing. Withdrawal, restoration and the author's notice never alter, remove or mark copies. (Source: prompt, FR-15.)
- Q: What is recorded? → A: Every team operation creates one permanent record: acting team identity label, time (UTC), action, and the publication. Records are never changed or removed by any operation or screen, survive revocation of the identity, and hold no user content. The team can read them through the operation. (Source: NFR-7, NFR-8, 009 FR-015.)
- Q: What happens on an unauthorized attempt? → A: It is refused with no change to any publication, and the attempt is recorded (time, which kind of failure, target publication when given) without any credential value. (Source: NFR-3, NFR-7, prompt scenario.)
- Q: Do takedown requests from rights holders get a separate path? → A: No. They arrive through a procedure outside the product and are executed with the same withdraw operation. The operation record may carry a short free-text reason (e.g., "copyright, request received 2026-12-01") so the origin is traceable. (Source: prompt, NFR-8.)
- Q: Who sees the reports? → A: Only the team, through the operation. Author and other users never see reports, their number or reporters. (Source: NFR-4.7, 039.)

Assumed defaults (conventional, adjustable without changing user-visible behavior):

- Operation shape: the same restricted operation family as 009 — requests with the personal team credential, responses structured, retry-safe. Withdrawing an already-withdrawn-by-team publication, or restoring one that is not withdrawn by team, changes nothing, creates no duplicate effect and answers with its current state. Each such no-op still creates a record flagged as "no change" so repeated attempts are traceable.
- Targeting: a publication is identified by its stable public identifier (as in the gallery detail address and in the forwarded report). An unknown identifier is refused as "publication not found" and recorded as an attempt.
- Withdrawing a publication that is "withdrawn by author": allowed and moves it to "withdrawn by team" (the team's decision overrides), so the author cannot republish by themselves. Restoring it returns it to "published" only if it was published when the team withdrew it; if the author had withdrawn it first, restoration returns it to "withdrawn by author" (the author's own choice is respected). The record notes the prior state.
- Reading reports: by publication, the operation returns the publication's current state, title, author display name and account identifier, and each report's identifier, reason (code and English label), comment as plain text, reporter display name and account identifier (or "deleted account"), submission date and forwarded flag. Email addresses are never returned. Reading is also recorded (action "read reports"), since it exposes reporter identity (NFR-7).
- Reason text: optional, plain text, up to 500 characters after trimming. Stored on the record, never shown to the author or other users.
- Concurrency: if the author updates or withdraws the plan while the team acts, the last effective transition wins and each action is recorded in order; the author's update never silently undoes a team withdrawal (a publication withdrawn by team cannot be updated or republished by the author until the plan is changed, and even then only through the normal publish flow).
- Republish after team withdrawal: once the author has changed the plan, publishing follows the normal publish rules (including the publication limit) and returns the same publication to "published" with a new snapshot; the "withdrawn by the team" notice disappears. The team may still withdraw it again.
- Notice wording: "Publication withdrawn by the team" with a short explanation that the plan must be changed before it can be published again, in both interface languages, conveyed by text and not by color alone. No reason, report or reporter is disclosed to the author.
- Account deletion (036): when the author's account is deleted, the publication and the reports about it are erased as before; operation records keep only the publication identifier, the action, the outcome, the prior state, the identity label and the time. The free-text reason is cleared on those records, since the team may have written something about the author in it.

### Session 2026-12-12 (clarify review)

Derived from a source:

- Q: What happens when the author deletes a plan whose publication is "withdrawn by team"? → A: The plan is deleted with the usual confirmation and the publication stays "withdrawn by team", unchanged, without a source plan and invisible to everyone; it is erased only with the author's account. This replaces the earlier edge case that said the publication is erased with the plan. (Source: 038 FR-014 and its edge case "deleting a plan whose publication is already withdrawn … leaves that withdrawn publication as it is".)
- Q: Can the team restore a publication whose source plan has since been deleted? → A: It cannot go back to "published", because no "published" publication may exist without a source plan (038 FR-019). Restoring it moves it to "withdrawn by author" instead, keeping its content, and the record shows outcome "changed", prior state "withdrawn by team" and the new state. This matches what deleting a published plan does (038 FR-014). (Source: 038 FR-014, FR-019.)
- Q: Do ready-made team plans count as publications for these operations? → A: No. Ready-made plans are team content, not user publications (039 FR-001); they are managed by the team content operation (011). An identifier of a ready-made plan given to a moderation operation is refused as "publication not found" and recorded. (Source: 039, DM-12 "Author empty for Team publications" handled by 011.)
- Q: Does recording refused attempts change the 009 template operation? → A: No. Recording refused attempts applies only to the moderation operations of this feature, as the prompt requires. The 009 template load/update operation keeps its contract ("a 401 changes nothing and records nothing"). The response to every refused caller stays the same and does not reveal why it was refused (009 contract); only the stored record keeps the kind of refusal. (Source: prompt scenario, 009 contracts/team-api.md.)

Assumed defaults (conventional, adjustable without changing the data model or other features):

- Kinds of refusal stored on an attempt record: `missing_credential` (no or malformed credential, including a request that carries only a user's sign-in session, since the team operation never reads sessions), `invalid_credential` (unknown or expired), `revoked_credential`, and `publication_not_found` (authorized identity, unknown or erased or ready-made identifier). `reason_too_long` and other invalid input from an authorized identity are also recorded as refused with kind `invalid_input`. Exception: a request whose body is not well-formed JSON is rejected (`400`) before it reaches the moderation operation and before any credential is checked; it changes nothing and is not recorded. Attempt records with no valid identity carry no identity label; none ever store the submitted credential, request body or any user's data.
- Which content the republish block compares against: the publication's stored snapshot (the content the team took out of the gallery), using the same comparison as 038 "unpublished changes" (snapshot built now as publishing would build it, title/description/level/topics excluded). Publishing is offered when they differ, and the server also refuses a republish whose content equals the withdrawn snapshot (for example after the author reverted their change), with no change. Consequence, accepted as conventional: if the plan already had unpublished changes when the team withdrew it, the author may republish at once, since the content differs from what was taken down.
- The notice after the plan has changed: the notice "Publication withdrawn by the team" stays on the plan for as long as the publication is "withdrawn by team". Before a counted change its explanation says the plan must be changed before it can be published again, and no publish action is shown. After a counted change the explanation says the plan can be published again, and "Publish to gallery" is offered. The notice disappears when the publication is republished or restored.
- Where the notice is shown: the full notice on the Plan screen; in the list of plans, the plan shows a short text status "Withdrawn by the team" in the place where 038 shows "Published". Neither shows "Published" or "unpublished changes" for that plan. All text comes from the catalog in both languages.
- Restoration and the publication limit: restoration undoes a team mistake and returns the publication to its exact earlier state, so it is not subject to the author's publication limit and does not count as an author publish (no "plan published" usage event).
- Restoration when the author had changed the plan meanwhile: the publication returns with its earlier snapshot unchanged; the plan then shows "Published" and, if its content differs from the snapshot, "unpublished changes" (038 FR-003).
- Users who already have the publication's detail open when the team withdraws it: no live push is required. Their next open or copy attempt is refused with "plan no longer available" and creates nothing (038 FR-012). New list, search and detail requests no longer include it from the moment the operation answers.
- Reading reports works for a publication in any state ("published", "withdrawn by author", "withdrawn by team"). Reports are returned oldest first. A publication with no reports returns an empty list.
- Reading the operation records: newest first; optionally filtered by publication identifier; at most 100 records per response, with a cursor for the next page. Each record returns its time (UTC, ISO 8601), action (`withdraw`, `restore`, `read_reports`, or the operation attempted for a refusal), outcome (`changed`, `no_change`, `refused`), kind of refusal when refused, identity label when known, publication identifier when given, prior state and resulting state when a publication was found, and reason when present. Reading the records is not itself recorded (it exposes no user data).
- No notification is sent to the author, reporters or people who copied; the author learns through the notice (see Assumptions).

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Withdraw a publication at once (Priority: P1)

The team learns of a publication that breaks the rules (for example reported for copyright). A team member uses the restricted operation to withdraw it. It leaves the gallery immediately for everyone, and a permanent record shows who withdrew it, when, and which publication.

**Why this priority**: this is the core promise of moderation — quick takedown without screens.

**Independent Test**: Publish a plan, withdraw it through the team operation with a valid team identity, and verify the gallery list, search, detail address and copy are no longer available to any user, and that one record with identity label, time and publication exists.

**Acceptance Scenarios**:

1. **Given** a "published" publication reported for copyright, **When** a team member withdraws it, **Then** it is no longer in the gallery list, search or filters, its address shows "plan not available", and it cannot be copied.
2. **Given** the withdrawal, **When** the team reads the operation records, **Then** a record shows the team member's label, the UTC time, the action "withdraw" and the publication.
3. **Given** another user has an earlier copy of the plan, **When** the publication is withdrawn, **Then** the copy is unchanged and fully usable.
4. **Given** the publication is already withdrawn by the team, **When** the withdrawal is repeated, **Then** nothing changes and the current state is returned.
5. **Given** a takedown request from a rights holder, **When** the team withdraws with a short reason, **Then** the record carries the reason and the author never sees it.

---

### User Story 2 - The author sees the withdrawal and must change the plan (Priority: P1)

The author opens their plan and sees "Publication withdrawn by the team". Publishing is unavailable until they change the plan; then they can publish again through the normal flow.

**Why this priority**: without this, an author could re-post removed content at once, defeating the takedown.

**Independent Test**: Withdraw a user's publication as the team; as the author, open the plan, verify the notice and no publish action; change a block; verify the publish flow is offered and succeeds.

**Acceptance Scenarios**:

1. **Given** the team withdrew the publication, **When** the author opens the plan, **Then** the notice is shown next to the plan and the plan is not marked "Published".
2. **Given** the notice is shown, **When** the author tries to publish, update or withdraw (including by a direct request), **Then** it is refused and nothing changes.
3. **Given** the author changes a block (or an exercise the plan uses), **When** they reopen the plan, **Then** "Publish to gallery" is offered again with the earlier title, description, level and topics prefilled.
4. **Given** the author only edited a note, the plan name or logged practice, **When** they reopen the plan, **Then** publishing is still unavailable.
5. **Given** the author republishes after changing the plan, **When** confirmed, **Then** the same publication returns to the gallery with a new snapshot, and the notice disappears.
6. **Given** another user, **When** they view the plan owner's gallery content, **Then** they see no notice and no trace of the withdrawal.
7. **Given** the author changed a block and then undid the change so the plan equals the withdrawn snapshot, **When** they reopen the plan or send a direct publish request, **Then** publishing is unavailable and the request is refused with no change.
8. **Given** the team withdrew the publication, **When** the author opens the list of plans, **Then** the plan shows the text status "Withdrawn by the team" and not "Published".

---

### User Story 3 - Check reports and restore by mistake (Priority: P2)

The team reads the reports on a publication to decide. If a publication was withdrawn by mistake, the team restores it and it returns to the gallery as it was.

**Why this priority**: the team needs the information to decide and a safe way to undo; the takedown works without them.

**Independent Test**: Report a publication as users, read reports through the operation, withdraw, then restore, and verify content, identifier and date are unchanged and records exist for each step.

**Acceptance Scenarios**:

1. **Given** a publication with reports, **When** the team reads its reports, **Then** it receives each report's reason, comment, reporter and date, and a "read reports" record is created.
2. **Given** a publication withdrawn by the team, **When** the team restores it, **Then** it returns to "published" with the same content, title, description, level, topics, identifier and publication date, and appears in the gallery again.
3. **Given** the publication was restored, **When** the author opens the plan, **Then** the notice is gone and the plan shows as published again.
4. **Given** a publication that is not withdrawn by the team, **When** a restoration is requested, **Then** nothing changes and the current state is returned.
5. **Given** the author had withdrawn the publication before the team did, **When** the team restores, **Then** it returns to "withdrawn by author", not to the gallery.
6. **Given** the author deleted the plan while its publication was "withdrawn by team", **When** the team restores, **Then** the publication becomes "withdrawn by author", stays out of the gallery, and the record shows the prior and resulting states.

---

### User Story 4 - Unauthorized attempts are refused and recorded (Priority: P1)

Anyone without valid team authorization — a signed-in user, a missing credential, an invalid or revoked identity — is refused any moderation operation, no publication changes, and the attempt is recorded.

**Why this priority**: the operation can remove other people's content; its protection is a security requirement.

**Independent Test**: Call each operation with a user session, no credential, an invalid credential and a revoked identity; verify refusal, no change, and one attempt record each without any credential value.

**Acceptance Scenarios**:

1. **Given** a signed-in regular user, **When** they call a team operation, **Then** it is refused and the publication is unchanged.
2. **Given** no, invalid or revoked credentials, **When** an operation is called, **Then** it is refused and no change is made.
3. **Given** any refused attempt, **When** the team reads the records, **Then** the attempt appears with time, kind of refusal and target (if given) and no credential value.
4. **Given** a revoked identity, **When** the team reads past records, **Then** the revoked identity's earlier records remain.
5. **Given** a team identity, **When** it is used on the sign-in screen or any user screen, **Then** it gives no access.

---

### Edge Cases

- Publication not found or erased (author's account deleted): refused as "not found", recorded as an attempt; earlier records keep only identifier, action, label and time.
- The author withdraws or updates at the same moment as the team: the sequence is serialized; a team withdrawal is never undone by an author update.
- The team withdraws a publication the author has since changed: it still becomes "withdrawn by team"; the republish block compares against the content at withdrawal.
- The team withdraws then restores: the republish block lapses with the restoration; the author sees the plan as published again.
- Plan deleted by the author while "withdrawn by team": the plan is deleted with the usual confirmation; the publication stays "withdrawn by team", without a source plan and invisible, until the author's account is deleted. A later team restoration moves it to "withdrawn by author", not to the gallery.
- Author reverts their change so the plan equals the withdrawn snapshot again: "Publish to gallery" is no longer offered, and a direct publish request is refused with no change.
- Restoration after the author changed the plan: the earlier snapshot returns to the gallery; the plan shows "Published" and "unpublished changes".
- A ready-made team plan identifier given to a moderation operation: refused as "publication not found" and recorded.
- A user already viewing the detail when the team withdraws: their next open or copy attempt says the plan is no longer available and creates nothing.
- Retried request after a network failure: no double effect, the response reports the current state.
- Very long or markup-bearing reason text: stored and returned as plain text, never interpreted; over the limit is refused with no change.
- Request body that is not well-formed JSON: rejected before the operation runs, nothing changes, and no record is written (FR-004 exception).
- A report arrives after a team withdrawal: reports on non-published publications are still refused to users (039); existing reports are kept and readable by the team.
- Copies made before withdrawal: unaffected, including after restoration or republishing, and copying again after republish keeps the existing "already copied" warning.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: System MUST provide the team three operations on a publication, through the restricted team operation of 009 and no screen: read its reports, withdraw it, and restore it. It MUST NOT add an admin screen or an in-product moderator role.
- **FR-002**: System MUST restrict these operations to authorized team identities: each person has their own identity with a label, separate from user accounts; an identity MUST NOT sign in to any screen; granting and revoking happen outside the screens; revoking one identity MUST NOT affect other identities, user accounts or existing records.
- **FR-003**: System MUST refuse, without changing anything, any request from a user session or with missing, invalid or revoked team credentials.
- **FR-004**: System MUST record every refused attempt on a moderation operation (time, operation attempted, kind of refusal — `missing_credential`, `invalid_credential`, `revoked_credential`, `publication_not_found` or `invalid_input` — identity label when the identity was valid, and target publication when given) and MUST NOT store any credential value, request body or user data in it. The response to a caller without valid credentials MUST be the same for every kind and MUST NOT reveal which one applied. The 009 template operation's behavior is unchanged. Exception: a request whose body is not well-formed JSON is rejected before it reaches the moderation operation or any credential check; it MUST change nothing and is not recorded.
- **FR-005**: System MUST, on withdrawal, move the publication to "withdrawn by team" immediately and make it disappear at once for everyone from the gallery list, search, filters, detail address ("plan not available") and copying.
- **FR-006**: System MUST, on restoration of a publication "withdrawn by team", return it to "published" with the same title, description, level, topics, content snapshot, identifier and publication date; if it was "withdrawn by author" when the team withdrew it, or its source plan has since been deleted, MUST return it to "withdrawn by author" instead, keeping its content. Restoration MUST NOT be subject to the author's publication limit.
- **FR-007**: System MUST make withdrawal and restoration idempotent: repeating one, or applying it to a publication not in the applicable state, changes nothing and reports the current state.
- **FR-008**: System MUST create one permanent record for every operation (withdraw, restore, read reports, including no-op repeats) holding the acting identity label, the UTC time, the action, the publication, whether it changed anything, the prior and resulting state, and the optional reason. Records MUST NOT be changeable or removable by any operation or screen, MUST survive revocation of their identity, and MUST NOT contain user content or email addresses.
- **FR-009**: System MUST let the team read the operation records (including refused attempts) without screens, newest first, optionally filtered by publication identifier, at most 100 per response with a cursor for the next page, each showing time, action, outcome, kind of refusal, identity label, publication identifier, prior and resulting state and reason when present.
- **FR-010**: System MUST return, when reading reports on a publication in any state (reports oldest first, an empty list when none), the publication's current state, title, author display name and account identifier, and for each report its identifier, reason, comment as plain text, reporter display name and account identifier (or "deleted account"), date and forwarded flag, and MUST NOT return email addresses.
- **FR-011**: System MUST accept an optional reason on withdraw and restore (plain text, up to 500 characters after trimming), store it on the record, never show it to authors or other users, and refuse longer text with no change.
- **FR-012**: System MUST show the author, on the Plan screen, the notice "Publication withdrawn by the team" for as long as the publication is "withdrawn by team", with an explanation that says the plan must be changed before publishing again (before a counted change) or that it can be published again (after one); and in the list of plans a short text status "Withdrawn by the team". All texts MUST come from the catalog in both interface languages and not rely on color alone; the plan MUST NOT show as "Published" or "unpublished changes". The notice MUST disappear when the publication is republished or restored.
- **FR-013**: System MUST, while a publication is "withdrawn by team", refuse the author's publish, update and withdraw actions, whether requested from a screen or directly, and change nothing.
- **FR-014**: System MUST lift that block only while the plan's content, built as publishing would build it now, differs from the withdrawn publication's stored snapshot in its week, blocks or an exercise it uses (the same comparison as 038 "unpublished changes", excluding title, description, level and topics), and MUST NOT lift it for changes to notes, tempo log, sessions, recordings, plan name or active-plan choice. If the plan returns to content equal to the snapshot, the block MUST apply again, and a publish request whose content equals the snapshot MUST be refused with no change.
- **FR-015**: System MUST, once the block is lifted, offer the normal publish flow with the earlier title, description, level and topics prefilled; confirming MUST follow the publishing rules (including the publication limit) and return the same publication, with the same identifier, to "published" with a new snapshot and a publication date set to the republish time.
- **FR-016**: System MUST NOT alter, remove or mark any copy made by another user because of a team withdrawal, restoration or republication.
- **FR-017**: System MUST NOT reveal to the author or other users the reports, their number, the reporters, the team identity or the reason, on any screen or content they can reach.
- **FR-018**: System MUST serialize a team action and a concurrent author action on the same publication so a team withdrawal is never silently undone and every action is recorded in order.
- **FR-019**: System MUST refuse an unknown or erased publication identifier, or the identifier of a ready-made team plan, as "not found", with no change, and record the attempt.
- **FR-020**: System MUST handle takedown requests from rights holders with the same withdraw operation, with no separate in-product path.
- **FR-021**: System MUST, when an author's account is deleted, erase the publication and its reports as before, keeping in the operation records only the publication identifier, action, outcome, prior and resulting state, identity label and time, and clearing their reason text.
- **FR-022**: System MUST, when the author deletes a plan whose publication is "withdrawn by team", keep that publication "withdrawn by team" and unchanged, without a source plan (038 FR-014).
- **FR-023**: System MUST make a team withdrawal visible at once: from the moment the operation answers, no list, search, filter, detail or copy request returns or acts on the publication, and a user already viewing it is told on their next open or copy attempt that it is no longer available, with nothing created.

### Key Entities *(include if feature involves data)*

- **Team identity**: existing 009 credential for one authorized person, with a label, separate from user accounts and revocable individually.
- **Publication**: the existing gallery publication; gains the team-driven transitions "published" to "withdrawn by team" and back, remembers the state it had before a team withdrawal and the plan content at withdrawal.
- **Moderation record**: a permanent entry for each operation or refused attempt: identity label (none when no valid identity), UTC time, action, publication identifier when given, outcome (changed, no change, refused with kind), prior and resulting state, optional reason (cleared if the author's account is deleted).
- **Report**: the existing 039 report, read by the team through the operation; not changed by this feature.
- **Team withdrawal notice**: the state shown to the author on the plan (and as a short status in the list of plans) for as long as the publication is "withdrawn by team"; its explanation depends on whether the plan's content differs from the withdrawn snapshot.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: In 100% of tested withdrawals, the publication is absent from the gallery list, search, detail and copy for every user at the moment the operation answers.
- **SC-002**: A team member can check reports and withdraw a publication in under 2 minutes using only the operation.
- **SC-003**: In 100% of tested team operations and refused attempts, exactly one permanent record exists showing who, when, what and on which publication (requests with a body that is not well-formed JSON are excluded, see FR-004).
- **SC-004**: In 100% of tests with a user session, or missing, invalid or revoked credentials, the operation is refused, no publication changes and the attempt is recorded.
- **SC-005**: 100% of restored publications return with content, identifier and publication date identical to before withdrawal.
- **SC-006**: In 100% of tests, the author sees the withdrawal notice and cannot publish until the plan has a counted change, and always can after one.
- **SC-007**: 100% of copies made before a withdrawal remain unchanged after withdrawal, restoration and republication.
- **SC-008**: In 100% of tested screens and contents reachable by authors and other users, no report, reporter, reason or team identity is shown.

## Assumptions

- The gallery (006/001), publication management (006/002) and reporting (006/003) exist, as do the team operation and team identities (001/009); this feature extends them.
- The team operation is the only moderation channel; admin screens and an in-product moderator role are out of scope for this version.
- Who holds team identities, tooling, owners and response time (Q-1) are operational decisions recorded under `docs/operations/` and are not product behavior; takedown requests from rights holders reach the team through an outside procedure.
- Notifying the author by email or other channel, or notifying people who copied, is out of scope; the author finds out by the notice on the plan.
- Automatic hiding after several reports remains out of scope (Q-13).
- Users are signed in to use the gallery and plans, as in the rest of the product.
