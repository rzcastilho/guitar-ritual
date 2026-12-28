# Feature Specification: Public plan pages for visitors

**Feature Branch**: `feature/059-public-plan-pages`

**Created**: 2026-12-27

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/breakdown/010-public-gallery/001-public-plan-pages.md (id 001, public-plan-pages)"

## Clarifications

### Session 2026-12-27

Sources: the breakdown brief `010-public-gallery/001-public-plan-pages.md`, `feature-map-and-pro-split.md`, the product specification (`specs/autonomous/guitar-ritual/`: FR-1.4, FR-15.3, FR-15.4, FR-15.7, FR-15.9, NFR-3.7, NFR-4.8, A-1, A-26, Q-1), `11-pro-tier.md` § 3, specs 011 (ready-made plans gallery), 037 (publish plan), 038 (manage publication), 039 (report publication), 057 (account tiers), and constitution 1.9.0 (principles I, II, IV, V, VI, VIII, IX). The session is non-interactive, so no question was put to a person; none met the materiality test. Each item below is **derived** from a source or an **assumed default**.

- Q: Which plans can a visitor read? → A (derived from the brief, A-26 and constitution IV): (1) every team plan that is available, and (2) every community publication that is available **and** whose author agreed to make it public. Nothing else: not the gallery list (feature 002), not any other user's data, not plans withdrawn by author or team.
- Q: What does "agreed" mean, and how does a publication become public? → A (derived from the brief): every publication carries one of two reach levels: "public" (anyone on the internet) and "signed-in users only". A plan published from this feature on is public from the moment the author confirms, after the screen states that anyone can read it. A publication that exists before this feature starts as "signed-in users only" and becomes public in exactly two ways: its author chooses **"Make public"** on the plan, or its author **updates the publication** after reading the new notice. Nothing else changes a reach level: not time, not views, not the team. There is no way back to "signed-in users only"; the author who wants less reach withdraws the publication (spec 038).
- Q: How are existing authors asked to agree? → A (assumed default; the brief calls it a proposal and says the source does not address it): no message is sent. The author sees, on the plan that has an existing publication still "signed-in users only", the current reach in words and the "Make public" action. Updating the publication shows the same notice and the same consent. Nothing is made public on the author's behalf.
- Q: What exactly does a visitor see? → A (derived from the brief and FR-15.7): the same read-only content as a signed-in user sees today: title, description, level, topics, the week with its blocks, and each exercise (instructions, video clips, audio links, tablature, fretboard and chord diagrams). For community plans, also the author's display name. For team plans, no author. Never: email, block notes, tempo history, recordings, the account identifier, or whether the visitor or anyone else has copied or reported the plan.
- Q: What does a visitor see that a signed-in user does not, and the reverse? → A (assumed default): the page body is identical. The surrounding navigation differs: a visitor sees the product name and a "Sign in" action instead of the account areas; a signed-in user keeps today's navigation. A visitor never sees controls that act on an account (copy to a plan slot, activation question) before signing in.
- Q: What does "Copy to my account" do for a visitor? → A (derived from the brief): it takes the visitor to sign in; after signing in (or creating the account) they return to the **same plan page**, with the copy action available, and finish the copy by choosing it again. The copy is not done automatically on return, because a copy creates data in the account and needs a deliberate action (FR-15.9, FR-15.11). The return goes only to that plan page of this product, never to an address carried by the request that points elsewhere.
- Q: What does "Report" do for a visitor? → A (derived from the brief): choosing "Report" asks the visitor to sign in first, then returns them to the same plan page, where they choose "Report" again. A visitor can never report anonymously, so the existing rules (one report per user per publication, reporter identity never shown to the author, NFR-4.7) keep working unchanged. Team plans have no report action, as today.
- Q: What does a visitor see for a publication that exists but is "signed-in users only"? → A (derived from the brief): a page that asks them to sign in, with **no title, description, author name, topics or any other content of the plan**. After signing in they return to the plan and see it as a signed-in user does today. If the plan is no longer available by then, they see "plan not available".
- Q: What does "plan not available" mean, and does it distinguish causes? → A (derived from the brief): one page, one message, for every address that does not lead to a readable plan: withdrawn by the author, withdrawn by the team, deleted account, never existed, or a malformed address. It is the same for visitors and signed-in users, and says nothing about which cause applies, and no content. The one exception is the "sign in" page of the previous item, shown only to visitors and only for a publication that exists, is available and is "signed-in users only".
- Q: How fast does a withdrawal take effect? → A (derived from the brief, "immediately"): on the next request after the withdrawal is confirmed, to every person and every device, with no waiting period and no stale copy kept anywhere that can still show the plan, including copies kept on the visitor's device by the product. When the team restores a publication it returns to the reach level it had before the withdrawal; a restore never widens it.
- Q: What happens when the author updates a public publication? → A (derived from spec 038): visitors see the updated snapshot from the next request, as signed-in users do.
- Q: Does the exercise address inside a plan follow the same rule? → A (assumed default): yes. Every address inside a plan page (a single exercise within the plan, for team plans and for publications) is readable by a visitor under the same conditions as the plan, and shows "plan not available" under the same conditions.
- Q: What is "an abusive rate" and what happens? → A (assumed default, NFR-3.7 covers only signed-in actions): more than 60 requests in one minute from one network address to the public plan pages. Above that, further requests from that address receive a clear "too many requests, try again in a moment" answer and work again within one minute after the address calms down. Requests from other addresses are not affected. A signed-in user is not exempt: the limit is by address. Testable: 61 requests in a minute from address A are refused from the 61st; at the same time address B reads normally.
- Q: What do the publish and update screens say? → A (derived from the brief and constitution IV): before confirming, the screen states in plain words that **anyone on the internet can read the plan and the author's display name**, without signing in, in addition to what already becomes public (FR-15.3) and what never does. The confirmation after publishing says the same. The wording is in Portuguese and English from the catalog.
- Q: Is anything recorded about visitors? → A (derived from constitution IV, and feature 058, whose events exist only for signed-in accounts): no. No account, no identifier of the visitor, no feature-use event. The only thing kept about requests is what the abuse limit needs, for no longer than that needs.
- Q: What language does a visitor read? → A (assumed default, constitution V): the product's interface text follows the language the visitor's browser prefers, between Portuguese and English, with the same switch that exists on other pages that do not require sign-in. The content written by the author (title, description, instructions) is shown as written, never translated.
- Q: Does this feature make plans appear in search engines or in link previews? → A (derived from the brief's scope boundary): no. That is feature 003. This feature does not add either and does not promise either.
- Q: What about the response time to reports (Q-1)? → A (derived from the brief, "settle it before this goes live"): it is a launch condition, not a behavior of the product. This spec records that the team must define it before the first author makes a plan public, and states no number here. It is not a blocker for planning or building.
- Q: What does the privacy page say? → A (derived from constitution IV): it gains plain-words text, in Portuguese and English, saying that a plan published as public can be read by anyone on the internet without signing in, together with the author's display name, and that withdrawing it removes it from view at once. The other sentences stay and are not contradicted.

#### Review pass (clarify reviewer, 2026-12-27)

Additional sources: the router and gallery code (`/gallery/plans/:key`, `/gallery/publications/:id` and their exercise addresses; team plans readable only while listed; team-plan text chosen by content language with Portuguese fallback, research R-09 of spec 011; sign-in return already limited to this product's paths), constitution 1.9.0 Development Workflow gate for wave 010, and the brief of feature 003. No item met the materiality test; none is escalated.

- Q: Which address does a visitor open? → A (derived from the brief, "someone who receives a link"): the **same** addresses signed-in users already use and share today — the team plan address, the publication address, and the exercise addresses under each. No new or second address is created, so a link shared before this feature works for a visitor as soon as the plan is readable to them. Testable: an address copied from a signed-in session opens the plan in a session with no sign-in.
- Q: When is a team plan "available", and how does the team withdraw one? → A (derived from the code and spec 011): a team plan is available while the team keeps it listed in the gallery. A team plan the team unlists, or whose key is unknown, is "plan not available" from the next request, for visitors and signed-in users alike (FR-018, FR-019). Team plans have no reach choice and no moderation record.
- Q: In which language does a visitor read a team plan, which exists in Portuguese and English? → A (derived from spec 011 R-09, adapted to a person with no account): the team plan's title and description are taken from the text in the visitor's interface language (FR-006); when the plan has no text in that language, all its text comes from the Portuguese text, never mixed. A community plan is shown in the words its author wrote. Testable: an English-preferring visitor sees the English title of a team plan that has one, and the Portuguese title of one that does not.
- Q: Where is "Make public" offered? → A (derived from spec 038): on the author's own plan screen, in the same place where the author already sees and manages the publication's status (withdraw, update). It is offered only for an available publication whose reach is "signed-in users only"; it is not offered for a public, withdrawn or team-withdrawn publication. Choosing it opens a confirmation with the notice of FR-016; cancelling changes nothing.
- Q: Can the author update a "signed-in users only" publication and keep it signed-in only? → A (derived from the brief, "until their author ... updates the publication"): no. For such a publication the update screen states, before confirming, that confirming the update also makes the plan public; confirming does both, cancelling does neither. An author who does not want that reach can withdraw the publication instead. A new publication made after an earlier one was withdrawn (spec 038) is a publication made after this feature, so it is public on confirmation.
- Q: Is the author's agreement kept anywhere? → A (assumed default, constitution IV "MAY store only what a feature needs"): the publication keeps its reach and the moment the author agreed (blank for "signed-in users only"); nothing else (no copy of the notice text, no device data). The author's data export includes each publication's reach. Testable: after "Make public", the publication shows reach "public" with an agreement time; an untouched older publication has none.
- Q: What does a refused ("too many requests") answer look like, and what is counted? → A (assumed default, conventional HTTP practice): every opening of a public plan page or of an exercise inside it counts as one request, whether by a full page load or by moving between pages inside the product; nothing else counts (not the gallery list, not sign-in, not copy or report actions, not the media of the page). The count is per network address over the last 60 seconds. A refused request gets a short page in the visitor's language, with the conventional "too many requests" status and a hint of when to retry, and no plan content. The network address is the requester's address as established by the product's hosting, never a value a client can set by itself in its request. Testable: 30 openings in one minute from one address are all served (FR-023); the 61st within 60 seconds is refused.
- Q: How do search engines treat these pages before feature 003? → A (assumed default, derived from the brief's scope boundary and the 003 brief): this feature adds no plan address to the site map and no title, description or preview data for search engines or link previews. The "plan not available" answer carries the conventional "not found" status and tells search engines not to keep it; the "sign in to read this plan" answer for a "signed-in users only" publication also tells search engines not to keep it. Readable plan pages are neither listed nor marked; feature 003 decides their indexing.
- Q: Are there launch conditions beyond the response time to reports? → A (derived from constitution 1.9.0, Development Workflow): yes. The wave this feature belongs to MUST NOT go live before (1) the team's response time to reports is recorded and (2) the rights of team content named after commercial methods are checked. Both are operator gates recorded outside the product; neither blocks planning or building, and the product shows no number or text for either.
- Q: Does a visitor-facing page reuse the signed-in plan page or get its own? → A (constitution VI): not decided here; it is a plan-phase choice. The spec only requires that the plan content be identical (FR-007) and that a signed-in user's experience be unchanged.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - A visitor reads a shared plan without an account (Priority: P1)

Someone receives a link to a team plan or to a community plan whose author made it public. They open it and read everything a signed-in user would read, with no sign-in screen in between.

**Why this priority**: This is the point of the feature. Until now a shared plan was a closed door; every other story depends on the page being readable.

**Independent Test**: In a browser with no session, open the address of an available team plan and of a public community plan. Verify the whole plan, week, blocks and every exercise is readable, nothing asks for sign-in, and no email, block note, tempo history or recording appears.

**Acceptance Scenarios**:

1. **Given** an available team plan, **When** a visitor opens its address, **Then** the title, description, level, topics, the week with its blocks and each exercise (instructions, video clips, audio links, tablature, fretboard and chord diagrams) are readable and no sign-in is demanded.
2. **Given** an available public community plan, **When** a visitor opens its address, **Then** they see the same, plus the author's display name.
3. **Given** the visitor on a plan page, **When** they open one exercise of the plan, **Then** the exercise is readable and a way back to the plan is offered.
4. **Given** any public plan page, **When** it is inspected, **Then** it holds no email, account identifier, block note, tempo history entry or recording, and no data about copies or reports.
5. **Given** a signed-in user and a visitor open the same plan, **When** the two pages are compared, **Then** the plan content is identical; only the surrounding navigation and the account actions differ.
6. **Given** a visitor with a Portuguese-preferring browser, **When** they open a plan, **Then** the interface text is in Portuguese and the author's text is unchanged.

---

### User Story 2 - A visitor copies a plan by signing in and returning to it (Priority: P1)

A visitor who likes a plan chooses "Copy to my account", signs in (or creates the account), comes back to the same plan and finishes the copy.

**Why this priority**: Sharing is worth little if the person cannot act on it; this is how a read becomes a new user with a plan to practice.

**Independent Test**: As a visitor on a public plan, choose "Copy to my account", sign in, and verify the browser lands on the same plan with the copy action available; finish the copy and verify the plan and its exercises are in the account.

**Acceptance Scenarios**:

1. **Given** a visitor on a plan page, **When** they choose "Copy to my account", **Then** they are taken to sign in.
2. **Given** a visitor who signed in after choosing to copy, **When** the sign-in completes, **Then** they are on the same plan page with "Copy to my account" available, and nothing was copied yet.
3. **Given** that same person, **When** they choose "Copy to my account" and finish the flow, **Then** the plan and its exercises exist in their account exactly as for any signed-in copy.
4. **Given** a visitor who creates a new account to copy, **When** the sign-in completes, **Then** the same return happens.
5. **Given** a visitor who leaves the sign-in without finishing, **When** they go back to the plan address, **Then** it is still readable.
6. **Given** a sign-in address that asks to return to a place outside the product, **When** the sign-in completes, **Then** the person is not sent there.

---

### User Story 3 - An author makes a plan public knowingly (Priority: P1)

An author who publishes a plan is told plainly that anyone on the internet can read it and the author's display name. An author with an older publication, visible to signed-in users only, keeps it that way until they choose to make it public or update it.

**Why this priority**: Publishing becomes a public act; an author who is surprised by it is a privacy failure (constitution IV), so the consent is as important as the pages.

**Independent Test**: Open the publish screen and the update screen and verify the notice is there before confirming. With a publication created before this feature, verify a visitor is asked to sign in without seeing its title, then choose "Make public" as the author and verify the visitor now reads it.

**Acceptance Scenarios**:

1. **Given** an author on the publish screen, **When** they review what will be published, **Then** the screen states that anyone on the internet can read the plan and their display name, and the confirmation repeats it.
2. **Given** an author updating a publication, **When** they review the update, **Then** the same notice is shown.
3. **Given** a publication that existed before this feature, **When** the author opens their plan, **Then** they see that it is readable by signed-in users only, and a "Make public" action.
4. **Given** that author, **When** they choose "Make public" and confirm after reading the notice, **Then** a visitor can read the plan from the next request.
5. **Given** that same publication, **When** the author updates it after reading the notice and confirming, **Then** it is public.
6. **Given** a publication the author has not made public, **When** time passes, the team acts, or visitors request it, **Then** it stays "signed-in users only".
7. **Given** a public publication, **When** the author looks for a way to make it signed-in only again, **Then** the only option is to withdraw it.

---

### User Story 4 - A plan that is not public does not leak, and a withdrawn plan disappears at once (Priority: P1)

A visitor opening an older community plan whose author has not agreed is asked to sign in and learns nothing about it. When an author or the team withdraws a plan, its address shows "plan not available" to everyone immediately.

**Why this priority**: These are the guarantees that make the feature safe to turn on; a leak or a lingering withdrawn plan is worse than the closed door the feature replaces.

**Independent Test**: As a visitor, open a "signed-in users only" publication and verify a sign-in request with none of its content. Withdraw a public plan as its author and as the team, and verify the next request from a visitor and a signed-in user shows "plan not available".

**Acceptance Scenarios**:

1. **Given** an available "signed-in users only" publication, **When** a visitor opens its address, **Then** they are asked to sign in and see no title, description, author or any content of the plan.
2. **Given** that visitor signs in, **When** the sign-in completes, **Then** they return to the plan and read it as a signed-in user does today.
3. **Given** a public publication withdrawn by its author, **When** anyone opens its address, **Then** they see "plan not available".
4. **Given** a public publication or team plan withdrawn by the team, **When** anyone opens its address, **Then** they see "plan not available", with no content and no reason.
5. **Given** a page already open on a visitor's screen before the withdrawal, **When** they open another exercise, reload, or return to it, **Then** it shows "plan not available".
6. **Given** a team withdrawal later restored, **When** the plan returns, **Then** it has the reach it had before; a plan that was "signed-in users only" is not public.
7. **Given** an address that never existed or is malformed, **When** anyone opens it, **Then** they see the same "plan not available" page.

---

### User Story 5 - A visitor who wants to report a plan signs in first (Priority: P2)

A visitor who finds a plan inappropriate chooses "Report", is asked to sign in, returns to the plan and files the report as any user does.

**Why this priority**: Public pages reach more people, so the way to flag a problem matters more, but the existing report flow already works for signed-in users.

**Independent Test**: As a visitor on a public community plan, choose "Report", sign in, and verify the return to the same plan with the report action available and the normal report flow working.

**Acceptance Scenarios**:

1. **Given** a visitor on a community plan page, **When** they choose "Report", **Then** they are taken to sign in.
2. **Given** that person has signed in, **When** the sign-in completes, **Then** they are back on the same plan page and can report it as any signed-in user, once per plan.
3. **Given** a report filed this way, **When** the author looks, **Then** the reporter is not identified.
4. **Given** a team plan page, **When** a visitor looks for a report action, **Then** none is offered, as for signed-in users.

---

### User Story 6 - One abusive address is slowed without affecting others (Priority: P2)

When one network address requests plan pages at an abusive rate, it is slowed, and everyone else keeps reading normally.

**Why this priority**: Public pages invite scraping and overload; the product runs on one node with a small scale target, so protection is needed before opening them.

**Independent Test**: From one address send more than 60 requests in a minute to public plan pages and verify the rest are refused with the clear message, while a second address reads normally at the same moment; verify the first address works again within a minute after it stops.

**Acceptance Scenarios**:

1. **Given** one address that sends more than 60 requests in one minute to public plan pages, **When** it sends the next one, **Then** it receives a "too many requests, try again in a moment" answer.
2. **Given** that situation, **When** a different address opens a plan, **Then** it reads normally.
3. **Given** the slowed address stops, **When** a minute has passed, **Then** it reads normally again.
4. **Given** a normal reader who opens a plan and its exercises one after another, **When** they read, **Then** they are never slowed.

---

### Edge Cases

- A visitor opens a plan page in two tabs, or after a long idle time: each request is judged on its own against the current state of the plan.
- The author deletes their account: their publications are erased and every address shows "plan not available"; copies other users made are unaffected (DR-6).
- The author is the person who opens the page: they see their plan as today; being signed in, they are not a visitor.
- The visitor is blocked by the abuse limit and is also signed in: the limit is by address, so they are slowed too; the message tells them to try again shortly.
- A plan has a video or audio address that is no longer available from its provider: the visitor sees the same unavailable-media state signed-in users see; the page does not fail.
- A visitor arrives at a team plan whose exercises use Pro tools: all content is readable; nothing is hidden by the tier (constitution IX).
- A visitor on a slow or lost connection: the page shows what it has and says what happened and what to do, without codes; no practice is involved, so principle I is not at stake.
- A visitor copies a plan, signs in, and the plan was withdrawn in the meantime: they see "plan not available".
- The publication is public and the team restores a withdrawal made by mistake: it returns with the same reach, readable by visitors again.
- A visitor shares the address on: anyone with it reads under the same rules; nothing in the address identifies the visitor.
- Author text that looks like markup or a link: shown as plain text, as everywhere (constitution IV).

## Requirements *(mandatory)*

### Functional Requirements

**Reading**

- **FR-001**: A visitor (a person with no signed-in session) MUST be able to read every available team plan and every available community publication whose reach is "public", with no sign-in demanded.
- **FR-002**: The page a visitor reads MUST show the same read-only content a signed-in user sees: title, description, level, topics, the week with its blocks, and each exercise with instructions, video clips, audio links, tablature, fretboard and chord diagrams; for a community plan, also the author's display name.
- **FR-003**: Every address inside a plan page (each exercise of the plan) MUST follow the same rules as the plan itself, for visitors and for signed-in users.
- **FR-004**: A visitor's page MUST NOT contain email, account identifier, block notes, tempo history, recordings, or any information about copies and reports of the plan.
- **FR-005**: The page MUST NOT offer a visitor any action that acts on an account (copy to a plan slot, choosing the active plan) before sign-in; it MUST offer "Sign in" in the navigation and the actions of FR-008 to FR-010.
- **FR-001a**: A visitor MUST reach a plan at the same address a signed-in user uses for it (team plan, publication, and each exercise inside them); the feature MUST NOT create a second address for a plan.
- **FR-006**: The interface text of the page MUST follow the visitor's browser language between Portuguese and English, MUST come from the catalog, and MUST leave author-written text untouched and displayed as plain text. A team plan's title and description MUST come from its text in the visitor's interface language, or entirely from its Portuguese text when it has none in that language.
- **FR-007**: A signed-in user MUST keep reading plans exactly as before this feature; the page content MUST NOT differ between visitor and signed-in user.

**Acting from a page**

- **FR-008**: "Copy to my account" on a visitor's page MUST lead to sign-in and, once signed in or after creating the account, MUST return the person to the same plan page with the copy action available, without copying anything by itself.
- **FR-009**: "Report" on a community plan, for a visitor, MUST lead to sign-in and, once signed in, MUST return the person to the same plan page, where the existing report flow applies unchanged (one report per user per publication; the reporter's identity never shown to the author).
- **FR-010**: Every return after sign-in in this feature MUST go only to a page of this product and MUST NOT go to an address outside it, whatever the request asks.
- **FR-011**: A visitor who leaves sign-in without finishing MUST find the plan page still readable.

**Reach and consent**

- **FR-012**: Every community publication MUST have exactly one reach: "public" or "signed-in users only". A publication made after this feature starts MUST be "public" once its author confirms. A publication made before it MUST start as "signed-in users only".
- **FR-013**: A publication's reach MUST change from "signed-in users only" to "public" only when its author chooses "Make public" on the plan or updates the publication, after being shown the notice of FR-016 and confirming. No other action, time or user MUST be able to widen it, including the team and any restore after a team withdrawal.
- **FR-014**: There MUST be no action that narrows a public publication to "signed-in users only"; withdrawing it MUST remain the author's way to end its reach.
- **FR-015**: An author with an older publication MUST see on that plan its current reach in plain words and the "Make public" action, with no message sent and nothing made public on their behalf. "Make public" MUST be offered only on the author's own plan screen, only for an available "signed-in users only" publication, and MUST open a confirmation with the notice of FR-016; cancelling MUST change nothing.
- **FR-015a**: For a "signed-in users only" publication, the update screen MUST state before confirming that confirming the update also makes the plan public; confirming MUST apply both, cancelling MUST apply neither. There MUST be no update that keeps such a publication "signed-in users only".
- **FR-015b**: Each publication MUST keep its reach and, when public by the author's agreement, the moment of that agreement, and nothing more about it; the author's data export MUST include each publication's reach.
- **FR-016**: The publish screen, the update screen, the "Make public" confirmation and the confirmation shown after publishing MUST state that anyone on the internet can read the plan and the author's display name without signing in, in addition to what already becomes public and what never does, in Portuguese and English.
- **FR-017**: A visitor who opens an available "signed-in users only" publication MUST be asked to sign in and MUST NOT receive its title, description, author name, topics or any other content, not on the page, not in its address, not in any message of the product; after signing in, the person MUST return to the plan.

**Withdrawal and availability**

- **FR-018**: An address that does not lead to a readable plan for the person asking (withdrawn by the author, withdrawn by the team, team plan no longer listed, account deleted, never existed, or malformed) MUST show one "plan not available" page with no content and no cause, the same for visitors and signed-in users; the only exception is FR-017.
- **FR-019**: A withdrawal by the author or by the team MUST take effect on the next request, for everyone, with no stale copy of the plan shown by the product afterwards, including copies kept on a device by the product.
- **FR-020**: When the team restores a publication it MUST return with the reach it had before it was withdrawn.
- **FR-021**: An update to a public publication MUST be visible to visitors from the next request.

**Protection**

- **FR-022**: The product MUST limit requests to public plan pages to 60 per minute from one network address; further requests from that address MUST receive a clear "try again in a moment" answer, MUST work again within one minute after the address stops, and MUST NOT affect any other address. One request is one opening of a plan page or of an exercise inside it, by full page load or by moving inside the product; the gallery list, sign-in, copy and report actions and page media MUST NOT count. The count MUST cover the last 60 seconds per address. The refused answer MUST carry the conventional "too many requests" status with a retry hint, be in the visitor's language, and contain no plan content. The network address MUST be the one established by the product's hosting, never a value the client sets in its own request.
- **FR-023**: A reader who opens a plan and its exercises one after another at human pace MUST NOT reach the limit; 30 openings in one minute from one address MUST all be served.
- **FR-023a**: Until feature 003, the product MUST NOT add plan addresses to the site map or add search or link-preview descriptions to plan pages. The "plan not available" answer MUST carry the conventional "not found" status and tell search engines not to keep it; the sign-in answer of FR-017 MUST also tell search engines not to keep it.

**Privacy and records**

- **FR-024**: The product MUST NOT record any account, identifier or feature-use event for a visitor; it MAY keep only what FR-022 needs, for no longer than that needs.
- **FR-025**: The privacy page, in Portuguese and English, MUST state that a plan published as public can be read by anyone on the internet without signing in, with the author's display name, and that withdrawing it removes it from view at once.

**Conformance**

- **FR-026**: The visitor page MUST meet the accessibility and bilingual rules of the product (keyboard operation, accessible names, contrast, 320 to 1920 points wide), MUST follow the design system and be recorded in the screen registry, and MUST be added to the same measurement of layout the other pages have.

### Key Entities

- **Visitor**: a person with no signed-in session. Has no identity in the product, no data kept, and sees only readable plans.
- **Team plan**: a ready-made plan published by the team. No author. Readable by visitors while available.
- **Community publication**: a frozen snapshot of an author's plan, with title, description, level, topics, week, blocks, exercises and the author's display name. Has a status (available, withdrawn by the author, withdrawn by the team) and, new here, a **reach** (public, or signed-in users only). A restore returns it to its earlier status and reach.
- **Reach**: the audience a publication allows. Moves from "signed-in users only" to "public" only by the author's confirmed choice; never back.
- **Author agreement**: the author's confirmed choice to widen reach, given by "Make public" or by updating the publication after the notice. Recorded with the publication.
- **Plan not available page**: the single answer for every address that does not lead to a readable plan.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A visitor with no account opens the address of an available team plan or public community plan and reads the whole plan, week and every exercise, with zero sign-in screens on the way, in 100% of the checked plans.
- **SC-002**: A visitor who chooses to copy or report reaches the sign-in in one step, and lands back on the same plan page in 100% of the checked sign-ins; copying from there takes no more steps than it takes a signed-in user.
- **SC-003**: Across the checked pages, 0 contain an email, block note, tempo history entry, recording or account identifier, and 0 "signed-in users only" publications show any of their content to a visitor.
- **SC-004**: After a withdrawal by author or team, 100% of requests from the next one on, from visitors and signed-in users, get "plan not available", measured with no waiting.
- **SC-005**: Every publication made before the feature stays "signed-in users only" until its author acts; after the feature starts, 0 are made public by anyone else.
- **SC-006**: The notice that anyone on the internet can read the plan and the author's name is on 100% of the screens where an author can make a plan public (publish, update, "Make public").
- **SC-007**: One address sending 61 requests in one minute is refused from the 61st while another address reads without any delay at the same time; the first address reads again within one minute after stopping.
- **SC-008**: The visitor page has no accessibility failure at level AA in the product's checks, and has no horizontal overflow from 320 to 1920 points wide.

## Assumptions

- Feature 002 (the gallery list for visitors) and feature 003 (search-engine and sharing previews) are not part of this feature; visitors reach a plan only by its address, and nothing here adds or blocks indexing.
- Team plans are always readable by visitors while available; they have no author and no reach choice.
- Publications that withdraw, restore and report keep the behavior of specs 038, 039 and the team moderation feature; this feature changes only who can read, and the reach choice.
- The "Make public" choice applies to one publication at a time; there is no bulk action.
- The visitor's language comes from the browser preference with the product's existing language switch; no new language setting is created.
- The response time to reports (Q-1) is defined by the team before the first author makes a plan public; it is a launch condition, not a behavior of this feature. A second launch condition (constitution 1.9.0, Development Workflow) applies to the same wave: the rights of team content named after commercial methods are checked before it goes live. Both are operator gates and block neither planning nor building.
- A team plan is "available" while the team keeps it listed; unlisting it is the team's withdrawal of a team plan.
- The limit of 60 requests per minute per address is a starting value, in one place, that the team can change without changing behavior; address means the network address the product sees for the request.
- Every account is on Pro today (spec 057); nothing in this feature depends on the tier. Reading, copying and reporting stay free (constitution IX).
- Existing screens for signed-in users, the publish flow and the report flow are reused and only gain the notices and return rules described here.
