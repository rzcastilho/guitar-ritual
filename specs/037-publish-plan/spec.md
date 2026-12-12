# Feature Specification: Publish a Plan to the Gallery

**Feature Branch**: `feature/037-publish-plan`

**Created**: 2026-12-12

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/breakdown/006-community-gallery/001-publish-plan.md (id 001, publish-plan)."

## Clarifications

### Session 2026-12-12

Derived from a source:

- Q: Which topic list does the form offer? → A: The existing fixed gallery topic list already used by team plans: technique, scales, chords, rhythm, improvisation, music theory, ear training, repertoire, shown in that order with translated names. The author picks at least one and at most all eight, with no duplicates. Any other value is rejected. (Source: existing gallery topic list from 011-ready-made-plans-gallery; A-20. This settles Q-5 for this feature.)
- Q: Can one plan have several live publications? → A: No. A plan has at most one live publication. After publishing, the Plan screen shows that the plan is published, with a link to its gallery entry, and no longer offers "Publish to gallery" for that plan. Updating or withdrawing is 006/002. (Source: DM-12, with "Source plan" and "State"; 002-manage-publication covers "Update publication", "the plan no longer shows as published" and "can publish again later".) This replaces the earlier edge case "Same plan published more than once: allowed".
- Q: Which author name does a publication show after the author changes their Google name? → A: The current name. A publication always shows the author's current display name, which is updated at their next sign-in. A copy keeps the author name recorded when it was made. (Source: EC-1.6, EC-8.7; the existing copy records `source_author`.) This replaces the earlier assumption that the name is captured when publishing.
- Q: What does search cover? → A: The title and the description of both publications and team plans. Search is case- and accent-insensitive, matches word prefixes and runs as the user types, the same as the current gallery search. (Source: FR-15.5, NFR-1.4.)
- Q: How do publications sit with team plans in the list? → A: In one list, newest first by publication date (A-14, FR-15.8), with the existing level and topic filters (FR-15.6). A new source filter has three options: "All" (the default), "Team" and "Community". Its value is kept in the page address like the other filters. Team cards keep the team author label, and publication cards show the author's display name.
- Q: What does the "4 days · 180 min a week" summary count? → A: Study days are the days of the week with at least one block. Weekly minutes are the sum of the planned minutes of all blocks. Both are frozen in the snapshot. This is the same definition team plans use.
- Q: What is in the snapshot? → A: The plan's week, meaning each day's blocks in order with their planned minutes, target tempo and other non-private block settings but without notes. It also holds a frozen copy of every exercise used, as the author sees it: name, instructions, video clips, audio links, tablature and fretboard, including the author's customizations of team exercises. It never holds block notes, tempo log entries, sessions, recordings or email (DR-7, Principle IV). The snapshot does not depend on the author's live exercises: later edits to the plan or its exercises, or deleting them, change nothing in it (DR-4).
- Q: How is a publication opened and copied? → A: A publication card opens the existing read-only plan detail view of the gallery. It shows the week, the exercises with videos, audio, tablature and fretboard, and the author's display name (FR-15.7). "Copy to my account" runs the existing copy flow with its existing rules: copy rate limit, plan limit, all-or-nothing copy, the "already copied" warning (EC-8.5), a mark on duplicate exercise names (FR-15.10), the offer to make the copy active (FR-15.11) and the recorded origin with publication title and author name (FR-15.15).
- Q: What happens to publications when the author deletes their account? → A: They are erased in the same all-or-nothing transaction as the account (DR-6). From then on they are absent from the list, search, filters and their detail address, which shows the existing "plan not available" state. Plans other users already copied keep all their content and the author name recorded at copy time (EC-8.7). (Source: DR-6; the account-deletion hook in the existing code.)
- Q: What does the form say about terms of use? → A: The form shows one line stating that the author is responsible for the content and links they publish, with a link to the existing terms page. There is no acceptance checkbox. (Source: NFR-8.3; Q-2 stays outside this feature.)
- Q: Does this feature hide the gallery until moderation exists? → A: No. This feature adds no feature flag. Under the constitution, wave 006 is deployed publicly only once reporting (006/003) and team moderation (006/004) are merged. That is a release gate, not behavior in this feature.

Assumed defaults (conventional, adjustable without data-model change):

- Title: required, trimmed, 1–100 characters (same as team plan titles and plan names). Description: required, trimmed, 1–2,000 characters (same as block notes, the existing user-written free-text limit). Leading and trailing whitespace is removed. Values that are blank after trimming are treated as missing.
- Rate limit (Q-4 default): at most 5 successful publications per user in any rolling 24-hour window. A 6th attempt is refused before anything is written. The message states the limit and how long until the next publication is allowed, rounded up to whole minutes, or to whole hours when it is 60 minutes or more, with correct plurals. Refused attempts do not count. The value is a single server-side constant.
- Preview and confirm consistency: confirmation carries a fingerprint of the previewed content. If the plan or any of its exercises changed since the preview, confirmation is refused. The author is told the plan changed and is shown the refreshed preview to confirm again, so what is published always equals what was last previewed. If the plan has no blocks at confirmation time, the publish is refused with the same explanation as FR-002.
- Idempotency: each opening of the publish flow gets a request identifier. Repeated or concurrent confirmations with the same identifier create one publication and all return the same result. A second confirmation with a new identifier for an already published plan is refused because the plan is already published.
- Addresses: when the snapshot is taken, every video and audio address is re-checked with the same rules as on exercise entry. Video must be a recognized YouTube video. Audio must be a well-formed `https` address. If any address fails, publishing is refused, and the message names the exercise to fix. Published addresses are shown as plain text or as links only to their validated `https` target. They are never rendered as markup.
- Ownership mark: the author's own publications show a "Yours" badge on the card and in the detail view, with text, not color alone. Copying one's own publication stays available.
- Language: publication text is shown exactly as the author typed it, in every interface language. Only team plans are localized.
- Deleting the source plan in this feature: the publication stays listed, because it is a self-contained snapshot, and loses its link to the source plan. The 006/002 feature adds the "publication will be withdrawn" confirmation (EC-3.7).
- Authorization: only the owner of the plan can open the publish flow or confirm it. A request for another user's plan behaves as "not found", and nothing is written. Signed-out visitors are sent to sign-in, as for every other gallery and plan route.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Publish my plan with a clear preview of what becomes public (Priority: P1)

A guitarist has a plan that works for them and wants to share it. On the Plan screen they choose "Publish to gallery", fill in a title, description, level (beginner, intermediate, advanced) and one or more topics from a product-defined list. Before confirming, they see exactly what will become public: the week with its blocks, the complete exercises (instructions, video and audio links, tablature, fretboard) and their display name. Block notes, tempo history, recordings and email are never part of it. On confirming, the publication is created as a snapshot of the plan at that moment.

**Why this priority**: This is the whole feature; without it nothing reaches the gallery.

**Independent Test**: Open a plan with blocks, fill in the form, review the preview, confirm, and verify a publication exists containing only the previewed content.

**Acceptance Scenarios**:

1. **Given** a plan with at least one block, **When** the author opens "Publish to gallery", **Then** a form asks for title, description, level and topics (from the product list).
2. **Given** a filled and valid form, **When** the author proceeds, **Then** a preview shows the week, its blocks, the complete exercises and the author's display name, and states that notes, tempo history, recordings and email are not published.
3. **Given** the preview, **When** the author confirms, **Then** the publication is created and the author is told it is live.
4. **Given** a published plan, **When** the author later edits the original plan, **Then** the publication does not change (snapshot).
5. **Given** the author has published a plan, **When** they check their own account data, **Then** private data (notes, tempo history, recordings, email) is absent from the publication.

---

### User Story 2 - Other users find the publication in the gallery (Priority: P1)

Any signed-in user opens the gallery, where the new publication appears next to the team's plans. A filter separates team plans from user plans. Searching by title finds the plan, and its card shows the summary (for example "4 days · 180 min a week") and the author's display name, never the email. The user's own publications are marked as theirs. Copying a published plan uses the existing copy flow.

**Why this priority**: Publishing has no value unless others can discover it.

**Independent Test**: As a second user, search for the published title and see the card with summary and author name; use the filter to switch between team and user plans.

**Acceptance Scenarios**:

1. **Given** a confirmed publication, **When** another signed-in user searches its title, **Then** it is found and shows "4 days · 180 min a week" (matching the plan) and the author's display name, without email.
2. **Given** the gallery has team and user plans, **When** the user applies the filter, **Then** only team plans or only user plans are listed accordingly.
3. **Given** the author views the gallery, **When** their publication is listed, **Then** it is marked as theirs.
4. **Given** a published plan, **When** another user copies it, **Then** the existing copy flow runs and produces a private plan for them.

---

### User Story 3 - Published content is safe and abuse is limited (Priority: P2)

All published text and addresses (title, description, instructions, links, display name) are untrusted and always displayed as plain text. Publications per user are rate-limited.

**Why this priority**: Protects all users from script injection and spam; required before the gallery goes public.

**Independent Test**: Publish a plan whose description contains markup/script and verify it shows literally; exceed the limit and verify refusal with a clear message.

**Acceptance Scenarios**:

1. **Given** a description containing markup or script, **When** it is shown in the gallery or detail view, **Then** it appears as literal text and nothing executes.
2. **Given** links in exercises, **When** shown, **Then** they are not turned into executable content; only well-formed web addresses are accepted as links.
3. **Given** a user who reached the publication limit, **When** they try to publish again, **Then** it is refused with a message explaining the limit and when they can try again.

---

### User Story 4 - Plans without blocks cannot be published; account deletion removes publications (Priority: P2)

A plan with no blocks cannot be published: "Publish" is unavailable and says why. When an author deletes their account, their publications leave the gallery, while copies others already made remain.

**Why this priority**: Prevents empty publications and honors privacy/deletion obligations.

**Independent Test**: Open an empty plan and see the disabled action with explanation; delete an account with a publication and verify it disappears from the gallery while a prior copy remains.

**Acceptance Scenarios**:

1. **Given** a plan with no blocks, **When** the author views the Plan screen, **Then** "Publish" is unavailable with an explanation.
2. **Given** an author with publications, **When** they delete their account, **Then** the publications no longer appear in the gallery or search.
3. **Given** another user copied the publication earlier, **When** the author deletes their account, **Then** the copy remains intact.

---

### Edge Cases

- Required fields missing, title or description over the length limits, or no topic selected: the form shows field-level messages and does not advance.
- Level or topics outside the allowed values (tampered request): rejected.
- Double submit of the confirmation: only one publication is created.
- Plan or one of its exercises edited between preview and confirmation: confirmation is refused, the author is told the plan changed and sees the refreshed preview to confirm again; what is published always equals the last preview.
- Plan becomes empty between opening the form and confirming: publication refused with the "no blocks" explanation.
- Author's display name changes later: publications show the current name after the author's next sign-in (EC-1.6); copies keep the name recorded at copy time.
- Signed-out visitors cannot see the gallery or publish; they are sent to sign-in.
- Plan already published: "Publish to gallery" is not offered; the plan shows it is published with a link to its gallery entry. A confirmation for an already published plan is refused.
- A video or audio address in the plan's exercises fails re-validation at snapshot time: publishing is refused and the message names the exercise.
- Author deletes the source plan after publishing: the publication stays listed (self-contained snapshot).
- Gallery search for a term in the description finds the publication.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Signed-in users MUST be able to start publishing from the Plan screen via "Publish to gallery".
- **FR-002**: "Publish" MUST be unavailable, with an explanation, when the plan has no blocks; a confirmation for a plan that has no blocks at confirmation time MUST be refused.
- **FR-003**: The form MUST collect a title (required, trimmed, 1–100 characters), a description (required, trimmed, 1–2,000 characters), a level (beginner, intermediate, advanced) and one or more distinct topics from the existing fixed gallery topic list (technique, scales, chords, rhythm, improvisation, music theory, ear training, repertoire), with field-level messages; values outside these sets MUST be rejected. The form MUST show a line stating the author is responsible for the published content and links, linking to the terms page.
- **FR-004**: Before confirmation the system MUST show exactly what becomes public: the week with its blocks, complete exercises (instructions, video and audio links, tablature, fretboard) and the author's display name.
- **FR-005**: The publication MUST NOT include block notes, tempo history, recordings or the author's email, and the preview MUST say so.
- **FR-006**: Confirming MUST create a publication that is a self-contained snapshot of the plan and frozen copies of its exercises as previewed; later edits to, or deletion of, the original plan or its exercises MUST NOT alter it. If the plan or its exercises changed since the preview, confirmation MUST be refused and the refreshed preview shown.
- **FR-007**: Publications MUST appear in the gallery for all signed-in users in one list with the team's plans, newest first, combinable with the existing level and topic filters and a source filter "All" (default) / "Team" / "Community" kept in the page address.
- **FR-008**: Users MUST be able to find publications by searching words of the title or description (case- and accent-insensitive, prefix match, as the user types), as with team plans.
- **FR-009**: Each gallery entry MUST show title, level, topics, a summary of study days (days with at least one block) and total weekly block minutes (e.g. "4 days · 180 min a week") and the author's current display name, and MUST NOT expose the email anywhere in the gallery.
- **FR-010**: A user's own publications MUST be marked "Yours" (text, not color alone) on the card and in the detail view.
- **FR-011**: All published text and addresses MUST be treated as untrusted and rendered as plain text; markup and script MUST appear literally and never execute.
- **FR-012**: At snapshot time every video address MUST be re-validated as a recognized YouTube video and every audio address as a well-formed `https` address; on any failure publishing MUST be refused with a message naming the exercise.
- **FR-013**: The system MUST allow at most 5 successful publications per user in any rolling 24-hour window; a further attempt MUST be refused without writing anything, with a message stating the limit and the time until the next publication is allowed.
- **FR-014**: Confirmation MUST be idempotent per publish request (repeated or concurrent submits create one publication), and a plan MUST have at most one live publication; once published, the Plan screen MUST show the plan as published with a link to its gallery entry instead of offering "Publish to gallery".
- **FR-015**: Opening a publication MUST show the existing read-only gallery detail view (week, exercises with video, audio, tablature, fretboard, author name); copying MUST use the existing copy flow and its rules (rate limit, plan limit, all-or-nothing, already-copied warning, duplicate-name mark, activate offer, recorded origin with publication title and author name).
- **FR-016**: When an author deletes their account, their publications MUST be erased in the same all-or-nothing deletion, disappearing from list, search, filters and detail address (which shows "plan not available"); copies already made by others MUST remain intact with the author name recorded at copy time.
- **FR-017**: Publishing MUST be limited to the plan's owner; a request for another user's plan MUST behave as not found and write nothing.
- **FR-019**: Published text MUST be displayed exactly as entered in every interface language (not localized).
- **FR-018**: All new interface text MUST be available in every supported interface language.

### Key Entities *(include if feature involves data)*

- **Publication**: A public snapshot of a plan: title, description, level, topics, publication date, owning author (whose current display name is shown), reference to the source plan (cleared if that plan is deleted), and the frozen content (week, blocks without notes, frozen copies of the exercises with all material, study days and weekly minutes). At most one live publication per plan.
- **Topic**: An entry from the existing fixed gallery topic list shared with team plans.
- **Level**: One of beginner, intermediate, advanced.
- **Plan / Block / Exercise**: Existing entities; the source of the snapshot. Private parts (notes, tempo history, recordings) are excluded.
- **Author**: The user who publishes; only their display name is public.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: An author can publish a plan in under 2 minutes from opening the Plan screen to seeing it confirmed.
- **SC-002**: 100% of publications contain none of: block notes, tempo history, recordings, author email.
- **SC-003**: Within 5 seconds of confirmation, another signed-in user can find the publication by its title.
- **SC-004**: 100% of published text containing markup or script is displayed as literal text without executing.
- **SC-005**: 100% of publications from a deleted account are absent from the gallery, and 100% of copies made earlier remain.
- **SC-006**: Edits to an original plan after publishing change the publication in 0% of cases.
- **SC-007**: A user exceeding the publication limit is always refused with an understandable explanation.

## Assumptions

- Withdrawing or updating a publication (006/002) and reporting (006/003) are out of scope; team moderation (006/004) is expected before the gallery goes public as a whole.
- The topic list is the existing fixed gallery list (see Clarifications); the product may change it later (Q-5) without changing this feature's behavior.
- The per-user publication limit is 5 per rolling 24 hours (Q-4 default), held in one adjustable server constant.
- Terms of use defining what cannot be published (Q-2) are handled outside this feature; the form links to the existing terms page.
- The author's display name is their Google name, refreshed at each sign-in; publications show the current name.
- The wave is deployed publicly only after 006/003 and 006/004 are merged (constitution); this feature adds no feature flag.
- The gallery and the existing copy flow (002-ready-made-plans/003-copy-plan) already exist, and this feature adds user publications to them.
- Account deletion (005-account-and-languages/003-delete-account) exists and is extended to remove publications.
- Title limit 100 characters (as team plan titles and plan names); description limit 2,000 characters (as block notes).
