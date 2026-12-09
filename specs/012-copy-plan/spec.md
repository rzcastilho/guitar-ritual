# Feature Specification: Copy Plan to My Account

**Feature Branch**: `feature/012-copy-plan`

**Created**: 2026-12-09

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/breakdown/002-ready-made-plans/003-copy-plan.md (id 003, copy-plan)."

## Clarifications

Sources: constitution v1.3.0, breakdown `002-ready-made-plans/003-copy-plan.md`, product spec (FR-15.9 to FR-15.11, FR-15.14, FR-15.15, DR-5, EC-8.3 to EC-8.5, NFR-3.7, J-2, J-8) and delivered specs 009, 010 and 011. **Derived** = settled by a source; **Default** = conventional choice made while writing this spec. Nothing needed escalation. A later clarify-review session (below) supersedes conflicting items.

- Q: What can be copied in this wave? → A: **Derived** (breakdown prerequisite: the team gallery of 011; community publications belong to a later wave). Only ready-made plans from the team gallery. Because those plans use only template exercises, which carry instructions and no clips, tablature or fretboard material (009), "all the material each exercise has" means everything a template exercise has: name, category, default duration, starting and target tempos, and instructions. The rule is stated as "everything the exercise has" so later material is copied without changing this feature.
- Q: What does the copy contain? → A: **Derived** (FR-15.9, DR-5) **+ Default.** A new plan owned by the user, with the ready-made plan's title (Portuguese text, as shown in the gallery) as its name, trimmed to 100 characters, and every block with day, position, duration, starting tempo, target tempo and tools, each pointing to the user's own copy of its exercise. An exercise used by several blocks is copied once and shared by those blocks. No personal notes exist in a ready-made plan, so none are created. Sessions and tempo-log entries are never involved.
- Q: Is the copy independent? → A: **Derived** (FR-15.14, DR-5, FR-16.5). Yes, in both directions. After copying, no later load, update or change of the original plan or its template exercises changes the copy's plan, blocks or exercises, and nothing the user changes in the copy affects the gallery plan or the templates. This differs from 011, where a block shown in the gallery reads the live template text: once copied, the exercise text is the user's own.
- Q: How is a name clash handled? → A: **Derived** (FR-15.10) **+ Default.** A clash means the user already owns an exercise whose name equals the copied exercise's name, ignoring case, accents and surrounding whitespace. Both are kept; the copied one gets the catalog mark " (from the team)" appended, e.g. "Chromatic 1-2-3-4 (from the team)". The mark is trimmed into the 100-character name limit by shortening the original part, never the mark. If the marked name still clashes, a number is appended ("… (from the team) 2", "… 3"). Only a clash triggers the mark; exercises without a clash keep their original names. Names of exercises copied earlier from the same plan count as existing, so a second copy of a plan marks every exercise.
- Q: How is the origin recorded and shown? → A: **Derived** (FR-15.15) **+ Default.** The copied plan stores which ready-made plan (by its team key and its title at the time of copying) and which author it came from; for the team gallery the author is "the team". The Plan screen shows to the plan's owner a text line such as "Copied from "Pentatonic for beginners" by the team", as plain text and not by color alone. Copied exercises record the same origin and show it in the exercise library as "From the team". The origin is kept in the copy's own record, so it stays shown when the original is later changed. Withdrawal does not exist in this wave (011), so a copy never loses its origin line. Own plans show no origin line.
- Q: Does the copy ask to become active, and what happens in each answer? → A: **Derived** (FR-15.11, J-2 steps 5-6, FR-8.4) **+ Default.** After a successful copy the system asks "Make this your active plan?" with two choices. "Yes" makes the copy the active plan (replacing the previous one, per 010 FR-002) and opens "Practice today". "Not now" leaves the copy saved in the list of plans, inactive, selected on the Plan screen, and the active plan unchanged. The question names the copied plan. Dismissing the question without choosing behaves as "Not now". The copy is created before the question, so the copy exists whichever answer is given or if the question is never answered.
- Q: What is the copy rate limit (NFR-3.7)? → A: **Default.** At most 10 successful copies per user in the 60 minutes before the request. Only successful copies count; refused (rate limit, plan limit, unavailable plan, cancelled warning) and failed requests never count, and a repeated request id counts once. Beyond that, the request is refused with a message that says copies are limited and when the user may try again, and nothing is created. The limit is per user, not per plan, and is not shown unless reached.
- Q: What if the user already copied this plan? → A: **Derived** (EC-8.5). The warning appears when the user owns at least one plan whose origin is the same ready-made plan (even if renamed; if that copy was deleted, no warning). The warning says a copy already exists and asks "Copy again?" with "Copy again" and "Cancel". Cancel creates nothing. Confirming makes a second, fully independent copy (new plan, new exercises; names clash with the first copy's, so they are marked as in the name-clash rule). The warning is shown before any copying starts.
- Q: What if the plan is no longer available? → A: **Derived** (EC-8.3) **+ Default.** If the plan cannot be shown any more at the moment the user confirms the copy (for example it is not shown in the gallery), the system says it is no longer available, creates nothing, and offers a way back to the gallery list. Plans are never removed in this wave (011), so this is a guard that also covers a stale or invented address.
- Q: What counts as failure midway? → A: **Derived** (EC-8.4, DR-5). Any error while creating the plan, exercises or blocks leaves the account exactly as before: no plan, no exercises, no blocks, and no use of the hourly copy allowance. The user sees a message saying the copy did not complete, that nothing was added, and that she can try again. Retrying works at once.
- Q: Can a double click or retry create two copies? → A: **Derived** (010 FR-016 pattern) **+ Default.** Each copy action carries a client-generated request id and is applied at most once per id. A repeated request with the same id returns the first outcome and creates nothing more. Two separate deliberate actions are two copies (and the second goes through the "copy already exists" warning).
- Q: What about limits on the user's account? → A: **Derived** (010 FR-006a) **+ Default.** A user holds at most 100 plans (010). At the limit the copy is refused with the same kind of message (names the limit, suggests deleting a plan) and nothing is created. No other account limit applies to exercises in this wave.
- Q: Who can copy? → A: **Derived** (011: signed-in users only). Only signed-in users; anyone else is sent to sign in and nothing is created. The copy is always owned by the requesting user. No identifier in a request can make a copy land in, or read from, another user's account.
- Q: What is out of scope? → A: **Derived** (breakdown scope boundary, Q-7). Notifying people of changes to the original, syncing with it, copying community publications, and any "copy" action outside the ready-made plan view.

### Session 2026-12-09 (clarify review)

Sources as above, plus 003, 006 and 009 specs. All items are derived or defaulted; none met the materiality test for escalation.

- Q: The rate-limit item said "successful or attempted copies" while FR-014 and the Copy request entity say only successes count. Which applies? → A: **Default** (aligns with FR-014, the failure rule and the entity; counting failures would punish users for system errors). Only successful copies count toward the 10 per 60 minutes. A request id replayed under FR-015 counts once. The refusal message says in how many minutes (rounded up, at least 1) the oldest counted copy leaves the window. Test: 10 successes then an 11th is refused; 10 successes plus any number of failed or refused attempts in between still allow nothing more, while 9 successes plus failures allow a 10th.
- Q: Templates store name and instructions per language (009). Which text does the copied exercise get? → A: **Derived** (009 "Customize" fills the editor with the template's Portuguese text; 011 FR-013 shows Portuguese only) **+ Default.** The copied exercise gets the template's Portuguese name and instructions, the same text the user saw. English text is not copied; a user exercise holds one name and one instruction text, as in 003. Later language changes (wave 005) do not re-translate copies.
- Q: Is the ready-made plan's description copied? → A: **Default** (010: a user plan has a name, a week of blocks and an origin; no description field exists). No. The plan's name is its Portuguese title; the description stays in the gallery.
- Q: Do the user-visible template exercises in the library count for name clashes? → A: **Derived** (FR-15.10: "an exercise with the same name in her account"; 003 same-name rule compares only the user's own exercises) **+ Default.** No. Only exercises the user owns count, plus names already assigned to exercises created earlier in the same copy (so two templates whose Portuguese names match ignoring case and accents do not produce identical copied names). Copied exercises and the template they came from are distinguished in the library by the existing "your exercise" and "template" labels.
- Q: In which language is the clash mark stored? → A: **Default.** The mark is catalog text in the interface language at copy time (pt-BR in this wave) and becomes part of the stored name, like any name the user typed. It is never re-translated. The user may rename the exercise freely afterwards.
- Q: Does a copied exercise keep its "From the team" origin after the user edits it? → A: **Default** (origin is a fact about how the record was created, as 010's plan origin). Yes. Editing or renaming a copied exercise or plan keeps its origin and the origin line. Deleting it removes the record and its origin.
- Q: What does "Practice today" show after "Yes" if the copy has no blocks for today? → A: **Derived** (006 Practice behavior). The existing rest-day state for the active plan is shown; this feature adds no new state.
- Q: Do tempo-log entries a user logged against a template (009) move to the copied exercise? → A: **Derived** (FR-017; 008/009 entries are linked to the exercise they were logged on). No. They stay linked to the template; the copy starts with no tempo-log entries.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Copy a ready-made plan and start practicing (Priority: P1)

A signed-in beginner opens a ready-made plan in the gallery and chooses "Copy to my account". The system creates a new plan in her account with every block and a copy of every exercise the plan uses. It then asks whether the copied plan becomes her active plan. She accepts and goes straight to "Practice today".

**Why this priority**: This is the beginner's same-day path from the gallery to practicing (J-2); without it the gallery is only a catalog.

**Independent Test**: Sign in with no plans, open a ready-made plan, copy it, accept the question, and verify the new plan, its exercises, the origin line and that Practice today builds the day's session from it.

**Acceptance Scenarios**:

1. **Given** a signed-in user viewing a ready-made plan with 4 study days, **When** she chooses "Copy to my account", **Then** her account gains one new plan with the same blocks (day, position, duration, starting and target tempo, tools) and one new exercise per distinct exercise used, each block pointing to her own copy.
2. **Given** the copy has just been created, **When** the system asks "Make this your active plan?" and she chooses "Yes", **Then** the copy is her active plan and "Practice today" opens with the day's blocks from it.
3. **Given** the copied plan, **When** she opens it on the Plan screen, **Then** a line shows the plan came from the ready-made plan's title, by the team.
4. **Given** the copy exists, **When** she opens a copied exercise in her library, **Then** it shows the same name (unless marked), category, duration, tempos and instructions as the original, and shows it came from the team.
5. **Given** an exercise used in three blocks of the plan, **When** the plan is copied, **Then** exactly one copy of that exercise exists and all three blocks use it.

---

### User Story 2 - Decline making the copy active (Priority: P1)

After copying, the user is not ready to switch routines. She answers "Not now". The copy is saved in her list of plans, inactive, and her current active plan stays as it was.

**Why this priority**: Switching someone's active plan without consent would change what "Practice today" shows; the choice is part of the core flow (FR-15.11).

**Independent Test**: With an active plan, copy a ready-made plan, answer "Not now", and verify the copy is listed and inactive and the active plan is unchanged.

**Acceptance Scenarios**:

1. **Given** a user with an active plan, **When** she copies a ready-made plan and answers "Not now", **Then** the copy appears in her list of plans marked not active and her previous plan is still active.
2. **Given** the question is displayed, **When** she dismisses it without choosing, **Then** it behaves as "Not now" and the copy remains.
3. **Given** a user with no plans, **When** she copies and answers "Not now", **Then** the copy exists, no plan is active, and "Practice" shows the existing no-active-plan message with the way to choose a plan.

---

### User Story 3 - Keep my exercises when names clash (Priority: P2)

The user already has an exercise named "Chromatic 1-2-3-4" and copies a plan that uses a template with the same name. Both exercises are kept, and the copied one is named so its origin is clear.

**Why this priority**: Overwriting or merging would silently change the user's own material; it must be safe, but it affects fewer users than the main flow.

**Independent Test**: Create an exercise with a template's name, copy the plan, and verify both exist and the copied one carries the mark while others keep plain names.

**Acceptance Scenarios**:

1. **Given** the user owns "Chromatic 1-2-3-4" and the plan uses a template with that name, **When** she copies the plan, **Then** she has her original unchanged and a new exercise "Chromatic 1-2-3-4 (from the team)" used by the copied blocks.
2. **Given** the plan uses other exercises with no clash, **When** it is copied, **Then** those keep their original names.
3. **Given** a name that differs only by case, accents or surrounding spaces, **When** the plan is copied, **Then** it counts as a clash.
4. **Given** the marked name already exists, **When** the plan is copied, **Then** a number is appended so no two copied names are identical.
5. **Given** an original name of 100 characters, **When** the plan is copied, **Then** the copied name keeps the full mark and fits in 100 characters.

---

### User Story 4 - Warn when I copy the same plan again (Priority: P2)

The user has already copied this plan and opens "Copy to my account" again. The system warns that a copy already exists and asks whether she wants another.

**Why this priority**: Prevents accidental duplicate plans and exercise clutter, but the flow works without it.

**Independent Test**: Copy a plan, copy it again, verify the warning; cancel and confirm in separate runs.

**Acceptance Scenarios**:

1. **Given** the user already owns a copy of this ready-made plan, **When** she chooses "Copy to my account", **Then** the system warns that a copy already exists and offers "Copy again" and "Cancel", and creates nothing yet.
2. **Given** the warning is shown, **When** she chooses "Cancel", **Then** nothing is created.
3. **Given** the warning is shown, **When** she chooses "Copy again", **Then** a second independent plan and set of exercises are created, and the exercise names carry the mark because they clash with the first copy.
4. **Given** she renamed the first copy, **When** she copies again, **Then** the warning still appears.
5. **Given** she deleted the only earlier copy, **When** she copies again, **Then** no warning appears.

---

### User Story 5 - Copy is all-or-nothing and safe to retry (Priority: P2)

If something fails while the plan is being copied, the account is left exactly as it was, with a clear message, and the user can retry. A double click never creates two copies.

**Why this priority**: A half-copied plan would be unusable (breakdown); correctness under failure is essential but exercised less often than the main flow.

**Independent Test**: Force a failure after the plan is created but before all blocks exist; verify no plan, exercises or blocks remain and a retry succeeds. Send the same request id twice and verify one copy.

**Acceptance Scenarios**:

1. **Given** a copy that fails midway, **When** the failure occurs, **Then** her account holds no new plan, exercise or block, and the message says nothing was added and she can try again.
2. **Given** the failed attempt, **When** she retries, **Then** the copy succeeds and is complete.
3. **Given** a double click on "Copy to my account", **When** both requests carry the same request id, **Then** exactly one copy is created.
4. **Given** she holds 100 plans, **When** she copies, **Then** it is refused with a message naming the limit and suggesting deleting a plan, and nothing is created.

---

### User Story 6 - Independence and fair use (Priority: P3)

The copy stays the same whatever happens to the original, and copying cannot be abused.

**Why this priority**: It protects the user's content and the product, but is observable only after the main flow exists.

**Independent Test**: Copy a plan, update the original and a template through the team operation, edit the copy, and verify neither side changes the other; exceed the copy limit and verify refusal.

**Acceptance Scenarios**:

1. **Given** a copied plan, **When** the team updates the ready-made plan or one of its template exercises, **Then** the copy's plan, blocks and exercises are unchanged.
2. **Given** a copied plan, **When** the user edits, renames or deletes the copy or its exercises, **Then** the gallery plan and templates are unchanged and still copyable.
3. **Given** the user has made 10 copies in the last hour, **When** she tries an 11th, **Then** it is refused with a message that copies are limited and when to try again, and nothing is created.
4. **Given** a refused copy (limit, plan limit or unavailable plan), **When** the user tries again later within the rules, **Then** earlier refusals have not consumed any of her allowance.

---

### Edge Cases

- The plan is not shown any more when she confirms (for example no Portuguese title): a "no longer available" message, nothing created, a way back to the gallery list.
- Another tab copies the same plan between her warning and her confirmation: the second copy proceeds only on her confirmation, as a deliberate second copy.
- The plan's Portuguese title is 100 characters: used as is; a title never exceeds 100 characters (011), so no trimming of plan names is needed here.
- The connection drops after she confirms: the message says what happened and what to do; on retry with the same request id, if the first request had completed, the existing copy is returned and no second copy is made.
- A plan that uses the same exercise on several days: one exercise copy, many blocks.
- A user with no plans and the account at the exercise-name clash edge: the clash rule works the same.
- Copying while signed out or with an expired session: sent to sign in; nothing created.
- A request that names a plan identifier not belonging to the gallery: same "not available" outcome as a missing plan; no information about other content.
- Exercise instructions of up to 10,000 characters: copied in full, as plain text.
- Two different users copying the same plan at the same moment: each gets their own independent copy; neither sees the other's.
- Rate limit reached while the copy-again warning is shown: the confirmation is refused with the limit message and nothing is created.
- A template with both `pt` and `en` text: the copied exercise has only the Portuguese name and instructions; the plan's description is not copied.
- The user owns no exercise named like a template, but the template itself is listed in her library: no clash; the copied exercise keeps the plain name and is labeled "your exercise" next to the "template" entry.
- Two templates in the same plan whose Portuguese names match ignoring case and accents: the second copied one is marked, so the two copied names differ.
- 10 successful copies plus failed or refused attempts within 60 minutes: the next copy is refused; 9 successful copies plus any number of failed or refused attempts: the next copy succeeds.
- The user edits or renames a copied exercise or plan: its origin ("From the team" / the origin line) stays shown.
- The user had logged tempos against a template before copying: those entries stay with the template; the copied exercise starts with none.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The ready-made plan view MUST offer "Copy to my account" to signed-in users, and MUST NOT offer it, or accept a copy, from anyone not signed in.
- **FR-002**: A copy MUST create, in the requesting user's account, one new plan and one new exercise for each distinct exercise used by the plan's blocks, all owned by that user.
- **FR-003**: Each copied exercise MUST carry everything the original exercise has (name, category, default duration, starting and target tempos, instructions and any material it has), as the original is stored when the copy is made. Name and instructions MUST be the template's Portuguese text (the text users see); other-language text MUST NOT be copied. The ready-made plan's description MUST NOT be copied.
- **FR-004**: Each copied block MUST keep its day, position within the day, duration, starting tempo, target tempo and tools, and MUST point to the user's own copy of its exercise; an exercise used by several blocks MUST be copied once.
- **FR-005**: The copied plan's name MUST be the ready-made plan's Portuguese title, within the 100-character plan name rule, and the copy MUST count toward the user's limit of 100 plans (010 FR-006a), refusing the copy at the limit with a message that names the limit and suggests deleting a plan.
- **FR-006**: The whole copy MUST be one all-or-nothing operation: on any failure, no plan, exercise or block from the attempt MUST remain, and the message MUST say what happened, that nothing was added and that the user can try again, without error codes.
- **FR-007**: The copy MUST be independent in both directions: later changes to, or updates of, the ready-made plan or its template exercises MUST NOT alter the copy, and changes to the copy MUST NOT alter the gallery plan or the templates.
- **FR-008**: The copied plan MUST record which ready-made plan and which author it came from (the team), and MUST show that origin as plain text to the copy's owner on the Plan screen; own plans MUST show no origin line. Copied exercises MUST record and show that they came from the team.
- **FR-009**: When the user already owns an exercise with the same name as a copied one (ignoring case, accents and surrounding whitespace), both MUST be kept and the copied one MUST get the catalog mark " (from the team)" at the end of its name, within 100 characters (shortening the original part), with a number appended if the marked name also clashes. Names given to exercises earlier in the same copy MUST count as existing; template exercises (not owned by the user) MUST NOT count. Exercises with no clash MUST keep their original names, and the user's existing exercises MUST NOT be changed.
- **FR-010**: After a successful copy, the system MUST ask, naming the plan, whether it becomes the active plan. "Yes" MUST make the copy the active plan and open "Practice today". "Not now", or dismissing the question, MUST leave the copy saved in the plan list as inactive and MUST NOT change the active plan.
- **FR-011**: The copy MUST be created before the question is asked and MUST NOT depend on the answer. The copy MUST NOT become active unless the user chooses "Yes".
- **FR-012**: When the user already owns a plan whose origin is the same ready-made plan, "Copy to my account" MUST first warn that a copy already exists and ask whether to copy again; "Cancel" MUST create nothing and "Copy again" MUST create a second independent copy. Renaming the earlier copy MUST NOT hide the warning; deleting it MUST remove the warning.
- **FR-013**: If the plan is no longer available when the user confirms the copy, the system MUST say so, create nothing, and offer a way back to the gallery list.
- **FR-014**: The system MUST limit copies to 10 successful copies per user in the 60 minutes before a request; beyond that it MUST refuse the copy with a message that says copies are limited and in how many minutes (rounded up, at least 1) the user may try again, and create nothing. Only successful copies MUST count; refused, cancelled and failed attempts MUST NOT use any of the allowance, and a repeated request id MUST count once.
- **FR-015**: Each copy action MUST carry a client-generated request id and MUST be applied at most once per id; a repeated request MUST return the first outcome and create nothing more. Two separate deliberate actions MUST each be a copy.
- **FR-016**: Every copy MUST be owned by the signed-in user who requested it, and no request identifier MUST be able to read from or write into another user's account; a plan identifier outside the team gallery MUST give the same "not available" outcome as a missing plan.
- **FR-017**: Copying MUST NOT change any other plan, block, exercise, session or tempo-log entry of the user, and MUST NOT create sessions, tempo-log entries or notes.
- **FR-018**: All plan names, exercise names, instructions and origin text MUST be shown as plain text.
- **FR-019**: All new screens and controls (button, warning, active-plan question, messages) MUST meet the accessibility rules (keyboard operation with visible focus, accessible names, 44-point touch targets, 320–1920 points wide, messages announced to assistive technology, no information by color alone), and all new text MUST come from the catalogs with correct plurals and interpolation.
- **FR-020**: Notifying users of changes to the original plan, and syncing a copy with the original, MUST NOT be provided.

### Key Entities *(include if feature involves data)*

- **Ready-made plan**: A plan published by the team in the gallery (011); the source of a copy, never changed by copying.
- **Copied plan**: A user's own plan created by copying; has the user as owner, is inactive until the user chooses otherwise, and records its origin (the ready-made plan's team key and title at the time of copying, and the author "the team").
- **Copied exercise**: A user's own exercise created by copying a template used by the plan; independent of the template, records that it came from the team (kept after the user edits or renames it), and may carry the origin mark in its name.
- **Copy request**: One user action to copy a plan, identified by a client-generated id so it is applied at most once, counted (once) toward the user's allowance of 10 copies per 60 minutes only when it succeeds.
- **Origin**: The record on a copied plan or exercise of which ready-made plan and author it came from, shown to the owner as text.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A beginner can go from opening a ready-made plan to the start of "Practice today" with the copied plan in no more than 3 actions (copy, confirm "Yes", start), in under 1 minute.
- **SC-002**: In 100% of copies, the copied plan has the same number of blocks, with the same day, position, duration, tempos and tools, as the original, and every block uses an exercise owned by the user.
- **SC-003**: After any copy that fails midway (tested by forcing a failure at each step), 0 plans, exercises or blocks from the attempt remain in the account, and the next attempt succeeds.
- **SC-004**: 0 of the user's existing exercises, plans or sessions change as a result of any copy, including when names clash.
- **SC-005**: After the original plan and its templates are updated, 100% of previously made copies remain identical to what they were; after any edit or deletion of a copy, 100% of gallery plans and templates remain identical.
- **SC-006**: Sending the same copy request twice, or double clicking, creates exactly one copy in 100% of tests.
- **SC-007**: An 11th copy within one hour is refused 100% of the time with a message that says when to retry, and creates nothing.
- **SC-008**: A copy completes and shows the active-plan question in under 3 seconds for a plan with up to 30 blocks per day over 7 days.
- **SC-009**: Every message and control added by this feature is operable by keyboard alone and announced to assistive technology, with no hard-coded text.

## Assumptions

- Only the team's ready-made plans from 011 can be copied; community publications and their author-name rules (EC-8.7) belong to a later wave.
- Ready-made plans use only template exercises with instructions and no clips, tablature or fretboard material, so "all material" is name, category, duration, tempos and instructions now, and extends unchanged when exercises carry more.
- The copied plan's name is the plan's Portuguese title, as 011 shows only Portuguese in this wave.
- The mark " (from the team)" and the allowance of 10 successful copies per 60 minutes are conventional defaults and can be adjusted without changing the behavior.
- The existing limit of 100 plans per user (010) and its "one active plan" rule apply to copied plans.
- The question for the active plan is shown only after a successful copy and is not remembered; no setting to skip it is provided.
- The user is signed in and online when copying; copying is not queued for later, since it is not a fact produced during practice.
- Notifications about changes to the original (Q-7) are out of scope.
