# Feature Specification: Team Template Exercises

**Feature Branch**: `feature/009-template-exercises`

**Created**: 2026-12-08

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/breakdown/001-mvp/009-template-exercises.md (id 009, template-exercises)."

## Clarifications

### Session 2026-12-08 (clarify reviewer)

Sources: constitution v1.2.0, breakdown `001-mvp/009-template-exercises.md`, product spec (FR-2, FR-16, INT-7, NFR-3.3, NFR-3.6, NFR-7.4, DM-2, DR-2, EC-2.1, glossary), and the delivered specs 001–008. **Derived** = settled by a source; **Default** = conventional choice made by the reviewer. Nothing was escalated: Q-1 (form and owner of the team tool) is a technical choice that belongs in `plan.md` (Principle VI), and Q-18 (launch content) is data the team can change at any time through the operation.

- Q: What data does a template carry, and does it have material (clips, audio, tablature, fretboard)? → A: **Derived** (DM-2, breakdown) **+ Default** (no material). A template has a stable team key, a category, a default duration, a default starting tempo, a default target tempo, and a name and instructions per language. It has no owner. In this wave templates have no material: no video clips, no audio, no tablature, no fretboard. In the list, every template's material summary reads "Instructions only". The template's read-only view has no clip list and no clip player. Customize therefore copies no material.
- Q: Which value rules apply to templates? → A: **Derived** (003 clarifications, FR-2.3, DM-2). These are the same rules as user exercises. The name is required, trimmed, and at most 100 characters after trimming. Instructions are optional, stored as written (line breaks kept), and at most 10,000 characters. Duration is in {5, 10, …, 120}. Each tempo is a whole number from 40 to 240. The category is one of Warm-up, Technique, Theory, Repertoire, Improvisation or Ear training. These limits apply to the text in every language. Examples the team operation refuses: duration 7, tempo 241, category "Jazz", and a Portuguese name made only of spaces.
- Q: Which languages can be stored, and which are shown? → A: **Derived** (FR-16.4, DM-2, breakdown "only Portuguese is shown", 001 clarification "only pt-BR ships") **+ Default** (accepted codes). The operation accepts text for exactly two languages, `pt` and `en`. Any other language code is refused with a message naming it. A load must include a name in at least one accepted language. A template is shown to users only when it has a Portuguese name. Users always see the Portuguese name and instructions, whatever the interface language. English text is stored but never shown in this wave. Adding a language later means adding text to existing templates, with no change to their other data. Testable: a template loaded only with `en` text is stored but absent from every user's list, search, count and plan picker.
- Q: How are templates ordered, counted and searched together with own exercises? → A: **Derived** (003 FR-001/FR-004/FR-006, FR-2.4) **+ Default** (mixing). Exercises and visible templates form a single list with the 003 order: alphabetical by the shown name, ignoring case and accents, with ties broken by creation time, oldest first. Templates are not grouped apart. Search (substring of the shown name, ignoring case and accents) and the single-category filter apply to templates exactly as to own exercises. The count "N of M exercises" uses M = own exercises + visible templates and N = the items shown. Example: 2 own exercises and 6 templates, unfiltered, gives "8 of 8 exercises". There is no separate "own" count and no filter by origin in this feature.
- Q: When is the invitation shown, and when is the empty-library state shown? → A: **Derived** (EC-2.1, 003 FR-006, breakdown). With no own exercises and at least one visible template, the list shows the templates plus an invitation. The invitation offers two actions: "New exercise" and a hint to use "Customize" on a template. With own exercises, no invitation is shown. With no own exercises and no visible templates, the 003 empty-library state is shown unchanged. When search or filter matches nothing, the 003 "0 of M exercises" message with "Clear filters" and "New exercise" applies. The same rules apply to the library next to the week on the Plan screen (005 FR-006).
- Q: What does opening a template show, and what happens at a template's editing address? → A: **Default.** Selecting a template opens a read-only view. It shows the "template" label, name, category (name and color), default duration, starting and target tempos, and instructions as plain text, with "Customize" and "Back to list". It has no editable fields, no "Save", no "Edit" and no "Delete". Opening the editor address of a template, or any address that would edit it, shows this same read-only view instead of an editor. Every attempt to change or delete a template is refused by the server. This includes hand-built requests and resent offline changes. The template stays unchanged, and when the screen is involved the user sees the catalog message "Templates can't be changed. Use Customize to make your own copy." An address for a template that is not visible (no Portuguese text, or nonexistent) shows the library's existing "not found" handling.
- Q: How does Customize behave in detail? → A: **Derived** (FR-2.7, 003 editor clarifications) **+ Default.** "Customize" opens the New exercise editor filled with the template's current Portuguese name, category, duration, tempos and instructions. These values count as the editor's initial values. Leaving without changing anything asks nothing. Leaving after a change triggers the 003 unsaved-changes confirmation. "Delete" is not offered before the first save. Saving creates one new exercise owned by the user, with origin "own" and no stored reference to the template. After the save, the editor switches to that stored exercise, as in 003, so saving again updates the copy instead of creating another. The same-name warning compares only with the user's own exercises, so the first customization of a template never triggers it, and a second one does. If the team updates the template while the editor is open, the editor keeps the values it opened with.
- Q: What does a plan block that uses a template follow when the team updates it? → A: **Derived** (DR-2, 005 clarification "category and name always come from the referenced exercise; duration, tempos, notes and tools belong to the block") **+ Default.** A block references the template; it does not copy it. The block shows the template's current name, category and instructions. When the block is created, its duration and tempos start equal to the template's defaults. After that they belong to the block and do not change when the team updates the template's defaults. A session already loaded shows the values it loaded with, and later updates appear when the session is reopened (006 rule).
- Q: Can a user log a clean tempo on a template, and who owns that entry? → A: **Derived** (NFR-3.3, 008 entity "clean tempo entry") **+ Default.** Yes. A tempo logged in a block that uses a template is stored as the user's own entry, linked to the template. It is shown under the template's current Portuguese name, and only that user can see or delete it. 008 accepts a log only for exercises the user owns. Here, a visible template also counts as an acceptable target. Templates are never deleted in this feature, so the link is never cleared. Tempo entries do not move to a customized copy, which starts with no history.
- Q: What is a team identity, and how is it granted and revoked? → A: **Derived** (NFR-3.6, NFR-7.4, INT-7, breakdown "who did it") **+ Default.** Each authorized person has their own team identity, with a label naming the person. Identities are never shared, so the record can say who acted. A team identity is not a user account. It cannot sign in to the product's screens, and a user's sign-in session never works as a team identity. Granting and revoking identities happens outside the product's screens. Revoking one identity stops it immediately. It does not affect other identities or any user account, and the change records it made stay intact. The concrete tool and credential mechanism are decided in the plan (Q-1).
- Q: How do loads and updates work: one template per call or batches, and what about retries? → A: **Default.** The operation takes one or more templates, each identified by its team key, with full data. A key that does not exist is a **load**. An existing key whose submitted data differs from the stored data is an **update**, which replaces all of that template's data, including the text of each language sent. Languages not sent are removed. An existing key whose submitted data is identical is **unchanged**. A request is all or nothing. If any template in it is invalid, nothing is applied and nothing is recorded, and the response lists each problem by team key and field. A successful response reports, for each key, whether it was loaded, updated or unchanged. Repeating a request therefore never creates a duplicate and never records anything for unchanged templates.
- Q: What is the format of the team key? → A: **Default.** 1 to 64 characters: lowercase letters a–z, digits and hyphens, starting with a letter or digit (e.g. `chromatic-1-2-3-4`). Keys are compared exactly, can never change, and are never shown to users. Any other key is refused with a message.
- Q: What does a change record contain, and where is it kept? → A: **Derived** (NFR-7.4, INT-7) **+ Default.** One record is created for each template loaded or updated. It holds the acting team identity's label, the time in UTC, the action ("load" or "update"), and the template's team key. Records are kept on the server, are never changed or removed by the team operation or any product screen, and stay available after their identity is revoked. The team can read them through the same operation (or a read-only companion of it), filtered by template key. Records never contain user data, and application logs never contain template text.
- Q: Does the feature ship launch content (Q-18)? → A: **Default.** The repository ships a starter content file in the operation's own input format. It has at least three templates, all with Portuguese text: "Cromático 1-2-3-4" (Warm-up, key `chromatic-1-2-3-4`), one scale exercise (Technique or Theory) and one technique exercise. Each has instructions saying what it develops. The file is applied with the team operation, never by the screens and never automatically for each user. The team may replace or update its content at any time through the operation. Tests and development use the same file. The final launch count and authorship remain the team's decision (Q-18) and do not block this feature.
- Q: Who can see templates? → A: **Derived** (FR-16.1, glossary). Every signed-in user sees every visible template, including users created before the template was loaded. Templates do not count toward any per-user limit, and none exists (003). Signed-out visitors see nothing, as with the rest of the library.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - New user sees a ready-to-use library (Priority: P1)

A person who has just signed in and opens Exercises does not find an empty library. They see the team's template exercises (for example chromatic warm-ups, scales and technique exercises), each labeled "template", each with instructions on what it develops. Their own exercises, when they exist, appear in the same list labeled "your exercise". An invitation tells them they can create an exercise or customize a template.

**Why this priority**: This is the reason for the feature: a beginner's entry path (J-2) must not start from nothing. Without visible templates nothing else in the feature has value.

**Independent Test**: Load templates through the team operation, sign in as a brand-new user with no exercises, open Exercises, and check that the templates are listed with the "template" label and the invitation is shown.

**Acceptance Scenarios**:

1. **Given** the team has loaded templates and a user has no exercises of their own, **When** the user opens Exercises, **Then** the list shows every template labeled "template" together with an invitation to create an exercise or customize a template, and not the empty-library state.
2. **Given** a user has two exercises of their own and the team has loaded templates, **When** the user opens Exercises, **Then** their exercises are labeled "your exercise" and the templates are labeled "template", all in the same list.
3. **Given** a template is shown, **When** the user opens it, **Then** they see its name, category, default duration, tempos and instructions, read-only, in Portuguese.
4. **Given** the team loads a new template after a user already exists, **When** that user next opens Exercises, **Then** the new template appears without any action from the user.
5. **Given** the user searches or filters the list, **When** the query or category matches templates, **Then** templates are found and counted like the user's own exercises.

---

### User Story 2 - Templates are protected, but can be practiced and planned (Priority: P1)

A user can place a template directly into a weekly plan block and practice it in a session, exactly like their own exercises. They cannot edit or delete a template: the actions are not offered for it.

**Why this priority**: Templates are only useful if they can be used right away, and the team's content must stay intact for everyone.

**Independent Test**: Add a template to a plan block, start the session for that day and practice the block; then open the template and confirm no edit or delete action exists, including by opening its editing address directly.

**Acceptance Scenarios**:

1. **Given** the plan editor's exercise picker, **When** the user picks from their library, **Then** templates are offered alongside the user's own exercises and can be placed in a block.
2. **Given** a plan block that uses a template, **When** the user practices that day, **Then** the block runs with the template's name, instructions, duration and tempos like any other exercise.
3. **Given** a template in the list or its detail view, **When** the user looks for actions, **Then** "Delete" and "Edit" are not offered and "Customize" is offered.
4. **Given** a user tries to save a change to, or delete, a template by any means other than the screens (for example a hand-built request), **When** the request reaches the server, **Then** it is refused and the template is unchanged.
5. **Given** a template is used in a user's plan block, **When** the team updates that template's name, instructions and default duration, **Then** the block shows the updated name and instructions from then on, while the block's own duration, tempos, notes and tools stay as they were.
6. **Given** a block that uses a template, **When** the user logs a clean tempo in the session, **Then** the entry is stored as theirs, linked to the template and shown under the template's name.

---

### User Story 3 - Customize a template into the user's own exercise (Priority: P1)

On a template, "Customize" opens the exercise editor filled with the template's data. When the user saves, the system creates a new exercise owned by the user. The template stays exactly as it was.

**Why this priority**: It is the only way to adapt a template, and it is the contract that templates are never edited in place.

**Independent Test**: Customize "Chromatic 1-2-3-4", change the duration to 10 minutes, save; check the user's library has their own exercise with 10 minutes and the template still has its original duration.

**Acceptance Scenarios**:

1. **Given** the template "Chromatic 1-2-3-4", **When** the user chooses "Customize", **Then** the editor opens with the template's name, category, duration, tempos and instructions, as a new unsaved exercise.
2. **Given** the editor opened from a template, **When** the user changes the duration to 10 minutes and saves, **Then** a new exercise labeled "your exercise" exists with 10 minutes, and the template still has its original duration.
3. **Given** the editor opened from a template, **When** the user leaves without saving, **Then** no exercise is created (the unsaved-changes confirmation applies if values were changed).
4. **Given** the user customized a template twice, **When** they open the list, **Then** they have two separate exercises of their own, and the same-name warning of the library applies.
5. **Given** a customized exercise, **When** the user edits or deletes it, **Then** it behaves like any exercise of their own and never affects the template or other users' copies.

---

### User Story 4 - The team loads and updates templates outside the product (Priority: P2)

Authorized team members load new templates and update existing ones through an operation that has no screens in the product. The operation requires its own identity, separate from regular user accounts, and refuses everyone else. Each template stores a name and instructions per language; in this wave only Portuguese is shown. Every load or update is permanently recorded with who did it, when, and on what.

**Why this priority**: Without this operation no template can exist, but it can be verified independently of the user screens, and users' needs are served first by the content being present.

**Independent Test**: Call the operation with a valid team identity to load a template, then update its instructions, then call it with a regular user's session and with no credentials; verify results and the permanent record.

**Acceptance Scenarios**:

1. **Given** a caller with a valid team identity, **When** they load a template with a name and instructions in Portuguese, plus category, duration and tempos, **Then** the template exists and appears in every user's library.
2. **Given** an existing template, **When** the team updates its instructions, **Then** every user sees the new text on the template.
3. **Given** a caller with no credentials, with a regular user's session, or with a wrong or expired team identity, **When** they attempt to load or update a template, **Then** the operation is refused, nothing changes and nothing is recorded as a team change.
4. **Given** any successful load or update, **When** the team inspects the record, **Then** there is an entry saying which team identity acted, when, on which template, and whether it was a load or an update, and entries cannot be changed or removed through the operation.
5. **Given** a load or update with invalid data (missing name, duration or tempo outside the library's ranges, unknown category), **When** it is submitted, **Then** it is refused with a message naming the problem and the template is unchanged.
6. **Given** a template with name and instructions in both `pt` and `en`, **When** a user opens the library, **Then** the Portuguese text is shown. **Given** a template loaded only with `en` text, **Then** it is stored but appears in no user's list, search, count or plan picker. **Given** a language code other than `pt` or `en`, **Then** the load is refused.
7. **Given** a request that loads three templates and one of them is invalid, **When** it is submitted, **Then** none is applied, nothing is recorded, and the response names the invalid template's key and field.
8. **Given** a request already applied, **When** it is sent again unchanged, **Then** every template is reported as unchanged, no template is duplicated and no record is added.

---

### User Story 5 - Updating a template never rewrites users' copies (Priority: P2)

When the team updates a template, exercises users already created by customizing it do not change.

**Why this priority**: Protects user work; verifiable once stories 3 and 4 exist.

**Independent Test**: Customize a template and save; update the template's instructions through the team operation; the user's exercise keeps the old text while the template shows the new text.

**Acceptance Scenarios**:

1. **Given** a user customized a template and saved, **When** the team updates the template's instructions, **Then** the user's exercise keeps its own instructions and the template shows the new text.
2. **Given** a user customized a template, **When** the team updates the template's duration, **Then** the user's exercise duration is unchanged.
3. **Given** the user's customized exercise, **When** it is shown, **Then** it is an ordinary "your exercise" with no live link to the template.

---

### Edge Cases

- A user opens a template's editing address: the read-only view is shown instead of an editor. A user saves or deletes a template through a hand-built request: the server refuses it, the template is unchanged, and the screen (when involved) shows "Templates can't be changed. Use Customize to make your own copy."
- The team updates a template while a user has "Customize" open: the editor keeps the values it was opened with; saving creates the user's exercise from those values. The template is not touched.
- The team updates a template while a user has it open for viewing: the new values appear the next time the view loads; nothing breaks if the old view is still on screen.
- A template is used in a user's plan block and the team updates it: the block shows the template's new name, category and instructions, because it references the template rather than copying it. The block's own duration, tempos, notes and tools do not change.
- A template is never labeled "your exercise". The "N of M exercises" count includes templates: M = own exercises + visible templates (e.g. 2 own + 6 templates → "8 of 8 exercises").
- Library search and filter combine with templates exactly as with own exercises; searching ignores case and accents.
- Two templates with the same name: both are listed; the same-name warning applies only to a user's own exercises.
- The team identity is lost or leaked: access can be revoked without affecting regular accounts and without losing the permanent record.
- The team operation is retried after a network failure: the same request reports the templates as unchanged, creates no duplicate, and the record shows each effective change once.
- A team identity is revoked: its later calls are refused, and its earlier records stay intact and readable.
- A pending offline tempo log for a template reaches the server: it is accepted like a log for an own exercise. A pending change that targets a template (save or delete) is refused and dropped from the queue.
- Template text and any user text are displayed as plain text; no markup or links are rendered.
- The product has no templates loaded yet: the library behaves as the empty library of the Exercise Library feature.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The system MUST show template exercises in every user's library, including users created before the template was loaded, with a visible text label "template" (never color alone). Exercises owned by the user MUST carry the label "your exercise".
- **FR-002**: A template MUST have a stable team key, a category from the library's six categories, a default duration in {5, 10, …, 120} minutes, a default starting tempo and a default target tempo (whole numbers 40–240), and a name (required, trimmed, at most 100 characters) and instructions (at most 10,000 characters) per language. It MUST have no owner and, in this wave, no material (clips, audio, tablature, fretboard). Its material summary MUST read "Instructions only".
- **FR-003**: Template name and instructions MUST be stored per language. The accepted language codes are exactly `pt` and `en`, and any other code MUST be refused. Every user MUST see the Portuguese text, whatever the interface language. A template without a Portuguese name MUST NOT appear in any user's list, search, count, plan picker or address. Adding a language MUST require only adding text to templates.
- **FR-004**: The library list (on Exercises and next to the week on the Plan screen), search, category filter and count MUST include visible templates exactly as they include the user's own exercises. Both kinds MUST appear in a single list with the 003 order: alphabetical by shown name ignoring case and accents, ties by creation time. The count MUST be "N of M exercises" with M = own exercises + visible templates. The empty-library state MUST NOT be shown while any template is visible.
- **FR-005**: When a user has no exercises of their own and at least one template is visible, the library MUST show the templates plus an invitation with "New exercise" and a hint to use "Customize". When the user has own exercises, the invitation MUST NOT be shown. When the user has no own exercises and no template is visible, the 003 empty-library state MUST be shown.
- **FR-006**: Users MUST be able to open a template in a read-only view. The view shows the "template" label, name, category, duration, tempos and instructions, with "Customize" and "Back to list". Opening a template's editing address MUST show this read-only view instead of an editor.
- **FR-007**: The system MUST NOT offer edit, save or delete for a template. The server MUST refuse every attempt by a regular user to change or delete a template, whatever the path (screens, hand-built requests, resent offline changes). The template MUST stay unchanged, and when a screen is involved it MUST show the catalog message that templates can't be changed and pointing to Customize.
- **FR-008**: Templates MUST be selectable in plan blocks and MUST be practiced in the daily session like the user's own exercises. A new block's duration and tempos MUST start equal to the template's defaults. A block MUST reference the template, so it always shows the template's current name, category and instructions. The block's own duration, tempos, notes and tools MUST NOT change when the team updates the template.
- **FR-009**: "Customize" on a template MUST open the exercise editor pre-filled with the template's name, category, duration, tempos and instructions, as an unsaved new exercise.
- **FR-010**: Saving from a customize flow MUST create one new exercise owned by the user, with origin "own" and no stored reference to the template, and MUST leave the template unchanged. After that save, the editor MUST edit the stored copy, so saving again updates it instead of creating another. The new exercise MUST NOT change when the template later changes. The same-name warning MUST compare only with the user's own exercises.
- **FR-011**: The system MUST NOT create the user's exercise until the user saves.
- **FR-012**: The team MUST be able to load new templates and update existing ones through an operation outside the product's screens. No screen in the product MUST allow it.
- **FR-013**: The team operation MUST be restricted to authorized people. Each person MUST have their own team identity, with a label naming them, separate from user accounts. A team identity MUST NOT be able to sign in to the product's screens. Granting and revoking identities MUST happen outside the screens. A user's session, missing credentials and invalid or revoked team credentials MUST be refused, with no change and no record. Revoking one identity MUST NOT affect other identities, user accounts or existing records.
- **FR-014**: The team operation MUST validate every load and update with the rules of FR-002, FR-003 and FR-018. It MUST accept one or more templates per request and apply a request all or nothing: if any template is invalid, nothing is applied or recorded, and the response lists each problem by team key and field.
- **FR-015**: Every template loaded or updated MUST create one permanent record holding the acting team identity's label, the time (UTC), the action ("load" or "update") and the template's team key. The team MUST be able to read records, filtered by template key, without screens in the product. Records MUST NOT be changeable or removable through the team operation or any screen, MUST survive revocation of their identity, and MUST NOT contain user data.
- **FR-016**: A submitted key that does not exist MUST be loaded. An existing key with different data MUST be updated by full replacement (languages not sent are removed). An existing key with identical data MUST be reported as unchanged and MUST NOT be recorded. The response MUST state, for each key, loaded, updated or unchanged. Repeating a request MUST NOT create duplicates.
- **FR-017**: A template update MUST be visible to all users on their next view of the library and MUST NOT alter exercises users already created by customizing it.
- **FR-018**: A template MUST be identified by a stable key chosen by the team, so an update targets the same template whatever its name or text. Keys are 1–64 characters of lowercase a–z, digits and hyphens, starting with a letter or digit. They are compared exactly, never change and are never shown to users. Any other key MUST be refused.
- **FR-019**: All template text MUST be treated as untrusted and shown as plain text. Logs and usage measurement MUST NOT contain template or exercise text.
- **FR-020**: The new library elements ("template" and "your exercise" labels, read-only view, "Customize", invitation, refusal messages) MUST be keyboard operable, have accessible names, meet 4.5:1 contrast, 44-point touch targets, work from 320 to 1920 points wide, and take all interface text from the text catalog, with no hard-coded strings.
- **FR-021**: The repository MUST include a starter content file in the team operation's input format, applied only through that operation (never by screens and never per user). It MUST contain at least three templates with Portuguese text and instructions: "Cromático 1-2-3-4" (Warm-up, key `chromatic-1-2-3-4`), one scale exercise and one technique exercise. The team can replace or update this content through the operation.
- **FR-022**: A clean tempo logged in a block that uses a visible template MUST be accepted and stored as the user's own entry, linked to the template and shown under the template's current Portuguese name. Only that user can see or delete it. A customized copy MUST NOT inherit the template's entries.

### Key Entities *(include if feature involves data)*

- **Template exercise**: Team-owned library item with no owner, a stable team key, category, default duration, default tempos, and per-language (`pt`, `en`) name and instructions, with no material in this wave. Visible to every signed-in user when it has Portuguese text. Read-only to everyone except the team operation.
- **User exercise**: The user's own exercise (existing). May be created by customizing a template; keeps no live link to it.
- **Team identity**: A personal credential for one authorized team member, with a label naming them, separate from user accounts, revocable on its own, and used only for the team operation.
- **Team change record**: A permanent, append-only entry holding the acting team identity's label, the time (UTC), the action (load or update) and the template's team key.
- **Clean tempo entry** (existing, 008): may now reference a visible template as well as an own exercise. It always belongs to the user who logged it.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: 100% of new users who open Exercises with no exercises of their own see at least one template and the invitation, with no setup step.
- **SC-002**: A user can go from the library list to their own customized copy of a template (customize, change a value, save) in under 1 minute.
- **SC-003**: In 100% of attempts, editing or deleting a template through any path leaves the template unchanged.
- **SC-004**: In 100% of automated tests of the team operation, callers without a valid team identity are refused and no template or record changes.
- **SC-005**: 100% of successful loads and updates have a permanent record that states who, when and on what.
- **SC-006**: After a template update, 100% of exercises that users previously customized from it keep their own values, and 100% of users see the new template text on their next library view.
- **SC-007**: The library with templates stays usable (list shown, search results updating) within the same limits as the library without templates, for at least 500 own exercises plus 100 templates.
- **SC-008**: A template placed in a plan block can be practiced in a session with no extra step compared with a user's own exercise.

## Assumptions

- The Exercise Library (003), Weekly Plan (005), Daily Session (006) features exist and are extended, not replaced. Library value ranges, category list, text limits and search rules are reused unchanged.
- The concrete form of the team tool and who owns it (open question Q-1) are decided at planning. This specification only requires an operation outside the product's screens, restricted to authorized people, with its own identity. The team's authorized people are named outside the product.
- The final size and authorship of the launch content (Q-18) are the team's decision. This feature ships only the starter content file of FR-021, and the team can change it through the operation at any time.
- Only Portuguese is displayed in this wave. English text may be stored but is never shown.
- Templates are available to every signed-in user and are not counted against any per-user exercise cap.
- Deleting a template is not part of the team operation in this feature; templates are loaded and updated only. Withdrawal of content is out of scope.
- Team-ready plans, the gallery and withdrawal of publications (002-ready-made-plans, wave 006) are out of scope.
- The plan block keeps referencing the template; it is not copied, so name, category and instruction updates reach plans, while block-owned values (duration, tempos, notes, tools) do not change. If the team later removes a template, the handling is decided with that capability.
