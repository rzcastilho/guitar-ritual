# Feature Specification: Browse the gallery without an account

**Feature Branch**: `feature/060-public-gallery-list`

**Created**: 2026-12-28

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/breakdown/010-public-gallery/002-public-gallery-list.md (id 002, public-gallery-list)"

## Clarifications

### Session 2026-12-28

Sources: the breakdown brief `010-public-gallery/002-public-gallery-list.md` and its neighbours 001 (built as spec 059) and 003, `feature-map-and-pro-split.md`, the product specification (`specs/autonomous/guitar-ritual/`: FR-15.x, NFR-3.7, A-26, Q-6), specs 011 (ready-made plans gallery), 017 (landing page), 037 to 039 (publish, manage, report), 057 (account tiers), 058 (feature-use signals), 059 (public plan pages), and constitution 1.9.0 (principles I, II, IV, V, VI, VIII, IX). The session is non-interactive, so no question was put to a person; none met the materiality test. Each item below is **derived** from a source or an **assumed default**.

- Q: Which plans does a visitor's list contain? → A (derived from the brief, spec 059 and constitution IV): exactly the plans a visitor may read under spec 059: every available team plan, and every available community publication whose reach is "public". Nothing else. A community publication whose reach is "signed-in users only", or that is withdrawn by its author or by the team, is **absent** from the visitor's list **and** from the visitor's count, in every filter and every search, as if it did not exist.
- Q: What does a signed-in user's list contain? → A (derived from the brief, "signed-in users still see it"): as today: the team's plans and every available community publication, including those whose reach is "signed-in users only". Spec 059 FR-007 applies here too: the signed-in experience does not change.
- Q: Which address does the list live at? → A (derived from the brief, "kept in the address so a filtered list can be shared"): the **same** gallery address signed-in users already use, with the same filter names and values (`q`, `level`, `topic`, `source`). No second address exists. A filtered address copied from a signed-in session opens the same list in a session with no sign-in; the reverse also holds. Before this feature, a visitor who opened that address was sent to sign in; from now on the list opens.
- Q: What are the filters? → A (derived from the brief and spec 011): free-text search; level (beginner, intermediate, advanced); topic, one of eight (technique, scales, chords, rhythm, improvisation, music theory, ear training, repertoire); source (team, community). They combine. A value outside these sets in the address is ignored, as today. Testable: "beginner" + "chords" shows only public plans that are both; reloading or opening the address elsewhere shows the same list.
- Q: What does a card show a visitor? → A (derived from the brief, FR-15.7 and today's card): title, level, topics, study days, weekly minutes, the description when it is not blank, and an origin line: for a community plan "by" the author's display name, for a team plan the team label ("From the team"), never a person's name. Nothing else about the author or the plan beyond what spec 059 lets a visitor read: no email, no account identifier, no information on copies or reports, and no "yours" mark (that is account data).
- Q: Where does a card lead? → A (derived from spec 059): to the existing plan page of that plan (team plan address or publication address), which a visitor can read. No new address. As today, the card address carries the list's filters, so the plan page can lead back to the same filtered list.
- Q: What does the visitor's page say when nothing matches? → A (derived from the brief): when the filters and search match nothing, the page says so and offers one action to clear the filters, which returns to the unfiltered list. When the gallery itself has no public plans at all (not just no match), the page shows the existing empty state of the gallery, without a clear-filters action that would change nothing.
- Q: What is counted, and does the count leak? → A (derived from the brief): the count shown is the number of public plans matching the filters. It never includes a publication the visitor may not read, so the count can not be used to learn that one exists. Testable: the same address as a visitor and as a signed-in user shows the count of public plans for the first and that plus the "signed-in users only" ones for the second.
- Q: How fast do changes reach the list? → A (derived from spec 059, "immediately"): on the next request after an author makes a plan public, withdraws it, updates it, or the team unlists, withdraws or restores it. A list a visitor already has open and then asks to show more of never adds a plan that has since become unreadable to them. The list holds no stale copy kept by the product on the visitor's device.
- Q: Language of the interface and of team plans? → A (derived from the brief and spec 059, constitution V; realigned by the review pass below): the interface follows the visitor's browser language between Portuguese and English, as the plan pages of spec 059 do. No language switch is added to the list. Team plans (title, description) use the text in that language, and when a plan has none, all its text comes from the Portuguese text, never mixed (spec 059). Community text is shown exactly as its author wrote it, never translated. Search over team plans matches the text the visitor is shown.
- Q: What does the landing page change? → A (derived from the brief): the section on ready-made plans keeps its text, now links to the gallery list instead of to sign-in only (sign-in stays reachable from the landing page's "Sign in" and "Start free" actions and its other calls to action), and shows three team plans as cards, each leading to its plan page. The landing page exists in Portuguese and English; each shows team plans in its own language.
- Q: Which three team plans does the landing page show? → A (assumed default; the brief does not say): the three most recently published available team plans, the same order the list uses. If fewer than three are available, it shows those; if none, the section keeps its text and the link to the gallery and shows no empty cards. It is not a selection chosen by hand and has no popularity ranking (Q-6, out of scope).
- Q: How current is the landing page's selection? → A (assumed default): a plan the team unlists stops being shown on the landing page within one minute; it can never be opened from there after that, since its plan page already says "plan not available" (spec 059). The landing page stays readable with no account, no sign-in session and no script required for its content.
- Q: What header does a visitor see on the list? → A (derived from the brief): the public header, with the product name, a "Sign in" action and a "Start free" action, both leading to sign-in or account creation; after finishing, the person returns to the gallery with the same filters (the return goes only to a page of this product, spec 059 FR-010). A signed-in user opening the same address keeps today's navigation, with no "Sign in" or "Start free".
- Q: Does the visitor list offer account actions? → A (derived from spec 059, FR-005): no. Cards are read-only links. Copy and report stay on the plan page.
- Q: Is the list limited against abuse? → A (assumed default; spec 059 counts only plan pages): yes. Openings of the gallery list address count against the same per-address limit and answer as spec 059 does ("too many requests, try again in a moment", with a hint of when to retry, no plan content). Changing a filter or showing more inside the page already open is not an opening and is not counted by this rule. The list is counted apart from plan pages: 60 openings of each kind per minute per address. Testable: 61 openings of the list in one minute from address A are refused from the 61st; address B reads normally at the same time; a human who opens the list, filters and opens a few plans is never refused.
- Q: Is anything recorded about visitors browsing the list? → A (derived from constitution IV and spec 059 FR-024): no. No account, no visitor identifier, no feature-use event, and the search text and filters a visitor types are not recorded anywhere that can be tied to the visitor. Only what the abuse limit needs is kept, for no longer than it needs.
- Q: Search engines and previews? → A (derived from the brief's scope boundary and the brief of feature 003): this feature adds no title, description, preview data, canonical address, language address or site-map entry to the list or the cards, and does not promise indexing. Feature 003 decides. The one thing kept from spec 059 is that the "plan not available" and "sign in" answers tell search engines not to keep them; the list does not change that.
- Q: Sort order, pagination? → A (derived from spec 011 and the scope boundary): unchanged: newest first, a page of cards at a time with a "show more" action that shows the rest. No popularity sort (Q-6), no author profile pages, no collections.
- Q: What happens when the list can not load? → A (derived from spec 011): the page says what happened and offers to try again, with no codes and no partial list that could be taken for the whole.
- Q: Launch conditions? → A (derived from constitution 1.9.0, Development Workflow): the same two operator gates as spec 059 apply to this wave: the response time to reports is recorded, and the rights of team content named after commercial methods are checked, before wave 010 goes live. Neither blocks planning or building; the product shows no number or text for either. This feature adds no new gate.

#### Review pass (clarify reviewer, 2026-12-28)

Additional sources: the router (the gallery list today sits behind sign-in; the plan pages of spec 059 have their own no-sign-in session and abuse gate), the gallery list and card code (20 cards per page, search cut at 200 characters, search over title and description, the "From the team" label and the "Yours" tag on cards), the visitor and landing layouts (the visitor header has only "Sign in"; the only language switch for visitors is the landing page's footer between its Portuguese and English addresses), the landing page's plans section (one call to action, "Sign in to see the gallery"), spec 059 research R-08/R-09, and the brief of feature 003 (language addresses and search-engine data are its scope). No item met the materiality test; none is escalated.

- Q: What exactly is on a card, given today's card? → A (derived from the code and spec 011): today's card content for everyone: title, description when not blank, level, topics, study days and weekly minutes, and an origin line ("by" the author's display name on a community card, the team label on a team card). The one difference for a visitor is that the "Yours" tag never appears (no account). Testable: a visitor's team card shows the team label and no person's name; no visitor card has the "Yours" tag; a signed-in author still sees "Yours" on their own publication.
- Q: What does the search look in? → A (derived from the code, spec 011): the title and the description of each plan (team plans in the text the reader is shown), not the author's name and not the exercises. A search longer than 200 characters is cut to 200 with no error. For a visitor, the search runs only over the plans of FR-002. Testable: a word from the description of a "signed-in users only" publication finds nothing for a visitor and finds it for a signed-in user.
- Q: How many cards per page? → A (derived from the code): 20; "show more" adds the next 20 after the ones shown, in the same order, and disappears when all matching plans are shown.
- Q: Is there a language switch on the visitor's list? → A (assumed default; supersedes the "switch" wording of the first session): no. Visitor pages outside the landing, terms and privacy pages (which have language addresses) follow the browser's language, as the plan pages of spec 059 do, and none offers a switch today. Adding a switch or a Portuguese address for the list would need language addresses, which feature 003 introduces. So the list and the plan pages follow the browser's preferred language; a card or link on the Portuguese landing page leads to the same addresses as the English one. Testable: the same filtered address opened with a Portuguese-preferring and an English-preferring browser shows the same filters and, with no search text, the same cards, with interface and team text in each browser's language.
- Q: Does "Start free" differ from "Sign in"? → A (derived from the landing page, where both lead to sign-in, and spec 002, where sign-in creates the account on first use): no. Both lead to the same sign-in screen with the return to the current gallery address (with its filters). "Start free" is the main action, "Sign in" the secondary one, as on the landing page. The visitor header is one, so the plan pages of spec 059 show "Start free" too, returning to the plan page; nothing else on those pages changes.
- Q: What does the landing page's section link look like? → A (derived from the brief and the landing code): the section's one call to action now opens the unfiltered gallery list, and its label changes from "Sign in to see the gallery" to wording that says it opens the gallery (Portuguese and English, from the catalog). No second sign-in button is added to the section; sign-in stays reachable from the landing page's header and its other calls to action, which are unchanged. Cards lead to the team plan address with no filters.
- Q: What counts as an opening for the list's abuse limit? → A (assumed default, consistent with spec 059): a page load of the gallery list address (typing it, reloading, following a link, or arriving from a page of another part of the product with a full load). Changing a filter, clearing the filters, "show more", and the back and forward buttons between filter states of an already open list are not openings. Signed-in users are counted by address as visitors are (spec 059). Testable: as in the first session; additionally, 100 filter changes inside one open list from one address are never refused.
- Q: What does "try again" do when the list fails to load? → A (derived from the code): it reloads the same filtered address; nothing else changes.
- Q: When is the gallery "empty" for a visitor? → A (derived from FR-002 and FR-009): the empty state (no clear-filters action) is judged on the plans the reader may read. A gallery whose only community publications are "signed-in users only" and that has no available team plan shows the empty state to a visitor and the list to a signed-in user. Testable: the visitor's page then shows neither a count nor a clear-filters action.
- Q: Does the signed-in user's experience change at all? → A (derived from FR-012): no visible change: same cards (including "Yours"), filters, count, header and navigation. Whether moving between the list and other screens of the product is done in place or with a full page load is not visible behavior and is decided in the plan. One deliberate change applies to them too, because one screen serves both readers: after a change of level, topic or source, the browser's back button returns to the previous filters (US1 scenario 8); typing in the search box does not add a back step.
- Q: Is the visitor's list marked for search engines? → A (derived from FR-023 and feature 003): no. It is neither added to the site map nor marked "do not keep"; the crawler files do not change. Feature 003 decides.
- Q: Design system? → A (derived from constitution VIII): the list for a visitor uses the existing gallery screen and card components inside the existing visitor layout; the landing section's cards reuse the gallery card. The landing page picture and the screen registry row of the gallery list are updated in `docs/system-design/` in the same change (visitor header with "Start free"; landing section with three cards), and the runtime conformance audit visits the gallery list as a visitor too, in both themes at 1440 and 320 points.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - A visitor browses and filters the public gallery (Priority: P1)

A guitarist who is only curious about Fretmonk opens the gallery with no account, searches and filters it, and sees cards for plans they could open and read.

**Why this priority**: This is the point of the feature. The plan pages are readable (spec 059) but only to someone who already has a link; without the list a visitor can not discover anything.

**Independent Test**: In a browser with no session, open the gallery address. Verify the list, count and filters appear with no sign-in. Choose level "beginner" and topic "chords" and verify every card is public, beginner and chords, and that the count matches the cards.

**Acceptance Scenarios**:

1. **Given** a visitor with no session, **When** they open the gallery address, **Then** the list opens, with the search, the level filter, the topic filter and the source filter, the count, and cards, and no sign-in is demanded.
2. **Given** public plans of several levels and topics, **When** the visitor chooses "beginner" and "chords", **Then** only public plans that are both beginner and chords appear, and the count matches.
3. **Given** a filtered list, **When** its address is opened in another browser with no session, **Then** the same filters are applied and the same cards and count appear.
4. **Given** the visitor chooses the source "team", **Then** only team plans appear; for "community", only public community plans.
5. **Given** a card, **When** the visitor reads it, **Then** it shows title, level, topics, study days and weekly minutes, the description when there is one, "by" the author's display name on a community plan, and the team label (no person's name) on a team plan, with no "Yours" mark.
6. **Given** a card, **When** the visitor opens it, **Then** the plan page opens, readable with no sign-in, and offers a way back to the same filtered list.
7. **Given** more plans than one page, **When** the visitor asks to show more, **Then** the next cards are added after the ones shown.
8. **Given** the visitor changes the filters, **When** the list updates, **Then** the address changes so the filtered list can be shared, and the browser's back button returns to the previous filters.

---

### User Story 2 - What is not public never shows to a visitor, and the list is honest when empty (Priority: P1)

A visitor never sees, counts or finds a community plan whose author did not make it public. When nothing matches, the page says so and helps.

**Why this priority**: A leak into the list would undo the consent that spec 059 built (constitution IV). A wrong or empty list with no explanation loses the first-time visitor.

**Independent Test**: With a public and a "signed-in users only" community publication of the same title, open the list as a visitor and as a signed-in user and compare lists and counts; then search for a word that matches nothing as a visitor.

**Acceptance Scenarios**:

1. **Given** a community publication whose reach is "signed-in users only", **When** a visitor opens the list with any filter or search, **Then** it is absent from the cards and from the count.
2. **Given** that same publication, **When** a signed-in user opens the same address, **Then** it is in the list and the count.
3. **Given** a publication withdrawn by its author or by the team, **When** anyone opens the list, **Then** it is absent.
4. **Given** the author makes a "signed-in users only" publication public, **When** a visitor opens the list next, **Then** it appears; if the author withdraws it, it is gone from the next request on.
5. **Given** a search that matches no public plan, **When** the visitor looks at the page, **Then** it says nothing was found and offers to clear the filters, and choosing it shows the unfiltered list.
6. **Given** a gallery with no public plan at all, **When** a visitor opens it, **Then** the page shows the empty state of the gallery without a clear-filters action.
7. **Given** a visitor searching for a word of the title or description of a "signed-in users only" publication, **When** the search runs, **Then** it finds nothing of it and the page shows nothing that tells it exists.
8. **Given** the list can not be loaded, **When** the visitor opens it, **Then** the page says so plainly and offers to try again, with no partial list.

---

### User Story 3 - The landing page leads into the gallery (Priority: P1)

A curious visitor reading the landing page sees three real team plans and a link to the whole gallery, instead of a sign-in wall.

**Why this priority**: The landing page is where most first visits begin; showing what the gallery holds is the invitation to browse.

**Independent Test**: As a visitor, open the landing page in Portuguese and in English. Verify three team plan cards in the page's language, each opening its plan page, and a link that opens the gallery list.

**Acceptance Scenarios**:

1. **Given** at least three available team plans, **When** a visitor reads the ready-made plans section of the landing page, **Then** three team plan cards appear, with the card content of FR-005 (title, description when there is one, team label, level, topics, study days and weekly minutes).
2. **Given** the section, **When** the visitor chooses its main link, **Then** the gallery list opens with no sign-in.
3. **Given** a card on the landing page, **When** the visitor opens it, **Then** the team plan page opens, readable with no sign-in.
4. **Given** the Portuguese landing page and the English one, **When** each is read, **Then** the cards and the section text are in that page's language, with the fallback of the team plan text (Portuguese when there is no text in the language).
5. **Given** fewer than three available team plans, **When** the section renders, **Then** it shows those it has; **given** none, the section keeps its text and the link and shows no empty cards.
6. **Given** a team plan the team unlists, **When** the landing page is requested again within one minute, **Then** it is no longer shown.
7. **Given** a signed-in user, **When** they open the landing address, **Then** they are taken where they are today; this feature changes nothing for them.

---

### User Story 4 - The gallery header fits who is reading (Priority: P2)

A visitor sees a public header with "Sign in" and "Start free"; a signed-in user sees the usual menu.

**Why this priority**: The visitor must be able to act on what they like; the signed-in user must not feel any change.

**Independent Test**: Open the same gallery address with and without a session and compare the headers; as a visitor choose "Start free" and verify the return to the same filtered list.

**Acceptance Scenarios**:

1. **Given** a visitor on the list, **When** they look at the header, **Then** they see the product name, "Sign in" and "Start free", and no account areas; both lead to the same sign-in screen, which creates the account on first use.
2. **Given** a signed-in user on the same address, **When** they look at the header, **Then** they see today's navigation and no "Sign in" or "Start free".
3. **Given** a visitor who chooses "Sign in" or "Start free" and finishes, **When** the sign-in completes, **Then** they are on the gallery list with the same filters.
4. **Given** a visitor who leaves sign-in without finishing, **When** they go back to the gallery address, **Then** it is still readable.
5. **Given** a sign-in address that asks to return to a place outside the product, **When** the sign-in completes, **Then** the person is not sent there.

---

### User Story 5 - The list reads in the visitor's language (Priority: P2)

A visitor with a Portuguese-preferring browser reads the interface and the team's plans in Portuguese; community plans appear as their author wrote them.

**Why this priority**: The product is bilingual by construction (constitution V), and the team's plans are the bulk of the first list a visitor sees.

**Independent Test**: Open the list with a Portuguese-preferring browser and an English-preferring one, and compare team cards and interface text; verify a community card is identical in both.

**Acceptance Scenarios**:

1. **Given** a Portuguese-preferring visitor, **When** they open the list, **Then** the interface, filter labels and team plans (title and description) are in Portuguese.
2. **Given** an English-preferring visitor and a team plan with English text, **When** they open the list, **Then** that plan shows its English title; **given** a team plan with no English text, it shows its Portuguese title and description, never mixed.
3. **Given** any visitor, **When** a community card appears, **Then** its title and description are exactly as the author wrote them.
4. **Given** a visitor whose browser prefers Portuguese, **When** they open a filtered list address copied from an English-preferring session, **Then** the same filters apply and the interface and team plans are in Portuguese (with no search text, the same cards appear).

---

### User Story 6 - One abusive address is slowed without affecting others (Priority: P3)

The list is a public page that invites scraping, so one address opening it at an abusive rate is slowed while everyone else reads normally.

**Why this priority**: Opening the list adds the first publicly searchable surface; protection comes with it, as with the plan pages in spec 059.

**Independent Test**: From one address open the list 61 times in a minute and verify the 61st is refused with the clear message, while a second address reads normally and the first reads again after a minute.

**Acceptance Scenarios**:

1. **Given** one address opening the gallery list more than 60 times in one minute, **When** it opens it once more, **Then** it receives a "too many requests, try again in a moment" answer, with no plan content.
2. **Given** that situation, **When** another address opens the list, **Then** it reads normally.
3. **Given** the slowed address stops, **When** a minute has passed, **Then** it reads normally again.
4. **Given** a normal reader who opens the list, filters, shows more and opens plans, **When** they read, **Then** they are never slowed.

---

### Edge Cases

- A visitor and a signed-in user open the same address: the content differs only by what each may read (the signed-in-only publications) and by the surrounding navigation.
- The visitor opens the list in two tabs or after a long idle time: each request is judged on its own against the current state.
- A search with markup, a very long text or special characters: the text is treated as text, shown as typed, never run; an over-long search is cut or ignored without an error page.
- A filter value in the address that does not exist (an unknown level or topic): ignored, the list shows without it.
- The author deletes their account: their publications leave the list at once and nowhere shows their name; copies other users made are unaffected.
- A community plan whose author display name is blank or unusual: the card shows the product's usual fallback name, never the email.
- The visitor is blocked by the abuse limit and is also signed in: the limit is by address; the message tells them to try again shortly.
- A card's plan is withdrawn between the moment the list was loaded and the click: the plan page answers "plan not available" (spec 059); the list never offers it again.
- A visitor on a slow or lost connection: the page shows what it has, says what happened and what to do, with no codes; no practice is involved, so principle I is not at stake.
- A team plan whose exercises use Pro tools: it is listed like any other; nothing is hidden by the tier (constitution IX).
- The landing page is opened with no team plan available: the section degrades as in the third story.

## Requirements *(mandatory)*

### Functional Requirements

**The list for visitors**

- **FR-001**: A visitor (a person with no signed-in session) MUST be able to open the gallery list at the address signed-in users already use, with no sign-in demanded.
- **FR-002**: The visitor's list MUST contain exactly the available team plans and the available community publications whose reach is "public". It MUST NOT contain, count, search, or hint at any other publication, including those "signed-in users only", withdrawn by the author, or withdrawn by the team.
- **FR-003**: The list MUST offer the free-text search (over each plan's title and description, as shown to the reader; cut to 200 characters with no error), the level filter (beginner, intermediate, advanced), the topic filter (technique, scales, chords, rhythm, improvisation, music theory, ear training, repertoire), and the source filter (team, community), and they MUST combine.
- **FR-004**: The search, level, topic and source MUST be kept in the address, so that a filtered list can be shared: opening the same address in another session with no sign-in MUST show the same filters, the same cards and the same count (for the same state of the gallery and the same interface language, FR-016). A filter value outside the allowed sets MUST be ignored.
- **FR-005**: Each card MUST show the title, level, topics, study days and weekly minutes of the plan, the description when it is not blank, and an origin line: "by" the author's display name for a community plan, the team label for a team plan; it MUST NOT show an email, an account identifier, information on copies or reports, or a mark that depends on who is reading.
- **FR-006**: Each card MUST lead to the existing plan page of that plan, readable by a visitor (spec 059), with the list's filters carried so the plan page can lead back to the same list. No new plan address MUST be created.
- **FR-007**: The list MUST show the count of matching public plans, and the count MUST NOT include any publication the reader may not read.
- **FR-008**: The list MUST keep today's order (newest first) and show 20 cards at a time with an action to show the next 20; "show more" MUST NOT add a plan that has become unreadable to the visitor.
- **FR-009**: When the filters and search match no public plan, the page MUST say so and offer an action to clear the filters that returns the unfiltered list. When the gallery has no plan at all that this reader may read, the page MUST show the empty state of the gallery without that action and without a count.
- **FR-010**: When the list can not be loaded, the page MUST say so in plain words and offer to try again, without showing a partial list.
- **FR-011**: The list MUST show no "Yours" mark to a visitor and MUST offer no action that acts on an account (copy to a plan slot, activation, report) to a visitor; the cards are read-only.

**Signed-in users**

- **FR-012**: A signed-in user MUST keep the list exactly as before this feature: the team's plans and every available community publication including those "signed-in users only", their own marks, and today's navigation, with one exception: as for a visitor (US1 scenario 8), after a change of level, topic or source the browser's back button returns to the previous filters, while typing in the search box adds no back step. No sign-in or "Start free" action MUST appear for them.

**Freshness**

- **FR-013**: A change of availability or reach (the author making a plan public, withdrawing or updating it; the team unlisting, withdrawing or restoring) MUST show in the list from the next request, for every reader, with no waiting period and no stale copy kept by the product on the visitor's device.

**Header and sign-in**

- **FR-014**: A visitor on the list MUST see the public header with the product name (leading to the landing page), a "Sign in" action and a "Start free" action, and no account area. Both actions MUST lead to the same sign-in screen (which creates the account on first use), and after it the person MUST return to the gallery list with the same filters. The visitor header is one: the plan pages of spec 059 show the same "Sign in" and "Start free" actions, returning to the plan page.
- **FR-015**: Every return after sign-in in this feature MUST go only to a page of this product and MUST NOT go to an address outside it, whatever the request carries. A visitor who leaves sign-in without finishing MUST find the list still readable.

**Language**

- **FR-016**: The interface text of the list MUST follow the visitor's browser language between Portuguese and English (as the plan pages of spec 059 do) and MUST come from the catalog. This feature adds no language switch and no language-specific address to the list (language addresses are feature 003's); the same address shows the same filters in either language, and, with no search text, the same cards (a search text can match a team plan in one language and not the other, since it matches the text shown).
- **FR-017**: A team plan's title and description MUST be shown in the visitor's language, and, if the plan has no text in it, all its text MUST come from the Portuguese text, never mixed. The search over team plans MUST match the text shown. Community text MUST be shown as its author wrote it, never translated.

**Landing page**

- **FR-018**: The ready-made plans section of the landing page MUST have its call to action lead to the unfiltered gallery list, with a label that says it opens the gallery (no longer "Sign in to see the gallery"), and MUST show up to three team plan cards: the three most recently published available team plans, with the card content of FR-005, each leading to its plan page.
- **FR-019**: Each language of the landing page MUST show the section text and the cards in its language, with the fallback of FR-017. With fewer than three available team plans it MUST show those it has; with none, it MUST show the text and the link and no empty card.
- **FR-020**: A team plan the team unlists MUST stop being shown on the landing page within one minute. The landing page's content MUST be readable with no account and no sign-in session, and a signed-in user's landing behavior MUST NOT change.

**Abuse limit and privacy**

- **FR-021**: The product MUST limit the openings of the gallery list address to 60 per minute from one network address, counted apart from the plan pages. Further openings from that address MUST receive the "too many requests, try again in a moment" answer of spec 059, with a hint of when to retry and no plan content; other addresses MUST NOT be affected; the address MUST work again within one minute after it calms down. An opening is a page load of the list address (typed, reloaded, followed from a link, or a full load from another part of the product); changing or clearing a filter, showing more, and back or forward between filter states of an open list MUST NOT count. Signed-in users are counted by address too.
- **FR-022**: The product MUST NOT record any account, visitor identifier or feature-use event for a visitor using the list, MUST NOT keep the search text or filters a visitor uses in a way that can be tied to them, and MAY keep only what FR-021 needs, for no longer than it needs.
- **FR-023**: The list and the landing section MUST NOT add a title, description, preview data, canonical address, language address or site-map entry for search engines or link previews, and MUST NOT change the "not found" and "do not keep" answers of spec 059.
- **FR-024**: The list, the cards and the landing section MUST meet the accessibility and bilingual rules of the product (keyboard operation, accessible names for filters and cards, contrast, a count and a no-results message announced to assistive technology, 320 to 1920 point widths with no horizontal overflow) and MUST conform to the design system (constitution V and VIII).
- **FR-025**: All author-written text on the list and the cards (title, author display name, search text) MUST be shown as plain text, never as markup or a link (constitution IV).

### Key Entities

- **Visitor**: a person with no signed-in session. Has no identity in the product and no data kept; sees only plans readable under spec 059.
- **Gallery list**: the browsable collection of cards, filtered by search, level, topic and source, with a count. Different readers may see different members of it: a visitor only the public ones.
- **Card**: the summary of one plan in the list: title, description, level, topics, study days, weekly minutes, and an origin line (the author's display name for community plans, the team label for team plans). Leads to the plan page.
- **Team plan**: a ready-made plan published by the team, in Portuguese and English, with no author.
- **Community publication**: a frozen snapshot of an author's plan with a status and a reach ("public" or "signed-in users only", spec 059). Only a "public" and available one is in a visitor's list.
- **Landing selection**: the three most recently published available team plans shown on the landing page.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A visitor with no account opens the gallery address and sees the list, filters and cards with zero sign-in screens, in 100% of the checked loads.
- **SC-002**: A visitor who filters by "beginner" and "chords" sees only plans that match both, and opening the same address in another session with no sign-in shows the same cards and count, in 100% of the checked address pairs.
- **SC-003**: Across the checked visitor lists, in every filter and search, 0 contain, count or find a publication that is "signed-in users only" or withdrawn; the same address read by a signed-in user still includes the signed-in-only ones.
- **SC-004**: After an author makes a publication public or withdraws it, the next visitor request shows or hides it, with no waiting, in 100% of the checked changes.
- **SC-005**: A search that finds nothing shows the no-results message and the clear-filters action in 100% of the checked cases, and the action brings back the unfiltered list in one step.
- **SC-006**: A visitor on the landing page reaches the gallery list in one step and a team plan page in one step, with no sign-in screen, in both languages.
- **SC-007**: In a Portuguese-preferring session, 100% of the interface text and team plan text on the list is in Portuguese; in an English-preferring one, team plans with English text show it, those without show Portuguese text entirely.
- **SC-008**: One address opening the list 61 times in one minute is refused from the 61st while another address reads without delay, and the first reads again within one minute after stopping; a person who browses at human pace is never refused.
- **SC-009**: The checked list pages for a visitor have 0 accessibility failures at level AA in the product's checks and no horizontal overflow from 320 to 1920 points wide; a signed-in user's list is unchanged.
- **SC-010**: 0 records about a visitor's browsing (account, identifier, feature-use event, search text tied to them) exist after a checked visit.

## Assumptions

- Spec 059 (public plan pages) is built: plan addresses are readable by visitors, publications have a reach, the abuse limit and its client-address rules exist, and the visitor layout and sign-in return rules exist. This feature reuses them and does not change them.
- Feature 003 (search-engine and sharing previews) is not part of this feature; nothing here adds or blocks indexing.
- The list's content rules (filters, order, page size, search behavior, localization of team plans) are those of spec 011 and stay the same; this feature changes who may open the list and which publications that person sees.
- Sorting by popularity (Q-6), author profile pages and collections are out of scope.
- The limit of 60 openings per minute per address for the list is a starting value, in one place, that the team can change without changing behavior; address means the network address the product sees for the request, as in spec 059.
- "Three team plans" on the landing page means the three most recently published available ones; a hand-picked selection is out of scope.
- Every account is on Pro today (spec 057); nothing here depends on the tier. Browsing, reading and copying stay free (constitution IX).
- The two launch conditions of wave 010 (response time to reports recorded; rights of team content named after commercial methods checked) are operator gates outside the product, and block neither planning nor building.
- Existing screens for signed-in users are reused, and only the visitor's header, list content rules and landing section are new.
