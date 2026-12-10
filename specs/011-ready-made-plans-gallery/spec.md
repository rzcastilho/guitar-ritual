# Feature Specification: Ready-made Plans Gallery

**Feature Branch**: `feature/011-ready-made-plans-gallery`

**Created**: 2026-12-09

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/breakdown/002-ready-made-plans/002-ready-made-plans-gallery.md (id 002, ready-made-plans-gallery)."

## Clarifications

Sources: constitution v1.3.0, breakdown `002-ready-made-plans/002-ready-made-plans-gallery.md`, product spec (FR-15.5 to FR-15.8, FR-16.2, FR-16.4, FR-16.5, DM-12, EC-8.1, EC-8.2, EC-8.6, EC-8.11, EC-9.2, NFR-1.1, NFR-1.4, NFR-2.3, A-14, Q-5, Q-6, Q-18) and delivered specs 005, 009 and 010. **Derived** = settled by a source; **Default** = conventional choice made while writing this spec. Nothing needed escalation. A later review session (below) supersedes conflicting items.

- Q: What is the gallery topic list (Q-5)? → A: **Default.** A fixed list defined by the product, shown translated: technique, scales, chords, rhythm, improvisation, music theory, ear training, repertoire. A plan has one or more topics from this list. The list may be extended by a later feature without changing how filtering works.
- Q: Does the gallery sort by popularity (Q-6)? → A: **Derived** (FR-15.8, A-14) **+ Default.** No. Order is newest first by publication date; ties are broken by title ignoring case and accents. No copy counts are shown.
- Q: How many ready-made plans at launch and who writes them (Q-18)? → A: **Default.** The repository ships a starter content file with at least 6 plans, at least 2 per level, covering at least 4 distinct topics, each in Portuguese and English, using only template exercises already shipped by 009. It is applied only through the team operation. The team's authorized people write further plans.
- Q: What does the "team operation" for plans mean here? → A: **Derived** (breakdown: "the same restricted and audited operation used for template exercises"; 009 FR-012 to FR-016). Same identities, same refusal rules (user sessions, missing or revoked credentials: refused, no change, no record), same all-or-nothing handling and same permanent audit record (acting label, UTC time, action "load" or "update", the plan's team key), now also accepting ready-made plans. A plan is identified by a stable team key (same key rules as templates). A new key is loaded; an existing key with different data is replaced in full; identical data changes nothing and records nothing.
- Q: What does a ready-made plan contain? → A: **Derived** (DM-12, FR-15.7) **+ Default.** Title and description per language (`pt`, `en`), level, one or more topics, a Monday-to-Sunday week of blocks, each block giving a template exercise (by team key), its day, order, duration, starting tempo, target tempo and optional tools. No personal notes. The operation refuses a plan that references an unknown template key, an invalid level or topic, a block duration outside the plan block limits, more blocks per day than a user's plan allows, a plan with no title in any accepted language, or text over the same length limits as exercises. Refusal changes nothing. (Full rules: see the clarify-review session below.)
- Q: How are study days per week and minutes per week computed? → A: **Default.** Derived from the blocks, never entered: study days = days with at least one block; minutes = sum of block durations. They are shown as "4 days a week · 80 min a week" (catalog text with plurals; "1 day a week", "1 min a week" handled correctly).
- Q: Which language is shown? → A: **Derived** (FR-16.4, 001 FR-010, 009 FR-003). Portuguese in this wave (pt-BR is the only interface language shipped); see the clarify-review session below.
- Q: Which fields does search match and how? → A: **Default.** Title and description in the displayed language, case and accent insensitive, by word prefix (see the clarify-review session below), updating as the user types with no confirm action. Filters are level (single choice, or all) and topic (single choice, or all), combinable with search. "Clear filters" resets search and filters.
- Q: Who can use the gallery? → A: **Derived** (breakdown). Signed-in users only. Anyone not signed in is sent to sign in and sees no gallery content, including on direct links to a plan.
- Q: Do updates change plans users already have? → A: **Derived** (FR-16.5). Updating a ready-made plan changes only the gallery entry. Nothing in any user's account changes (copying itself is a later feature, so this wave only guarantees no user plan, block or exercise is ever altered by a load or update).
- Q: What happens when a plan is opened and then updated or the link is stale? → A: **Default.** The next view shows the current content. A plan address that does not exist or is not shown (plans are never removed in this wave) gives a "no longer available" message with a path back to the list.
- Q: Does the gallery show user plans or a "user plans" area? → A: **Derived** (scope boundary). No. Only a "from the team" area; there is no tab, filter or placeholder for user plans.

### Session 2026-12-09 (clarify review)

Reviewed against constitution v1.3.0, the breakdown, product spec (DM-12, INT-7, FR-15.1) and delivered specs 001, 005, 009 and 010. The items below **supersede** any earlier bullet above that conflicts with them, and the requirement text has been realigned. No item needed escalation.

- Q: Which interface language applies, and which plan language is shown? → A: **Derived** (001 FR-010: only pt-BR ships until wave 005; 009 FR-003) **+ Default.** Interface text comes from the catalog, which ships pt-BR only for now, with plurals and interpolation, so adding English needs only new texts. Plan title and description are stored per language (`pt`, `en`; any other code refused, as in 009). Users see the Portuguese text, whatever the interface language. English is stored but not shown in this wave. This mirrors 009 templates. A plan without a Portuguese title is stored but appears in no list, search, count or address. The "neither supported language → English" and "fall back to the other language" rules are withdrawn for this wave.
- Q: Which language fields are required at load? → A: **Default** (mirrors 009). The plan needs a title in at least one accepted language. A title is required, trimmed and at most 100 characters. A description is optional, stored as written and at most 10,000 characters. These are the exercise name and instruction limits, and they apply to every language sent. The starter content still provides both `pt` and `en` (FR-16.4).
- Q: What does the exercise view inside a plan show, given that templates have no clips in this wave? → A: **Derived** (009 FR-002: templates have no material, and their summary reads "Instructions only") **+ Default.** Blocks can reference only template exercises. Opening a block's exercise shows the 009 read-only template content: name, category (name and color), default duration, starting and target tempos, and instructions as plain text in Portuguese. It shows "Instructions only" and no clip list or player. It offers no "Customize", no "add to plan", no edit, save or delete, and a "Back to plan" action. When exercises in a later feature carry clips, the existing clip list and unavailable indicator apply unchanged. That is a reuse rule, not something this wave tests.
- Q: Does a ready-made plan snapshot its exercises (DM-12) or reference the live templates? → A: **Default.** The plan's own data (title, description, level, topics, blocks with day, position, duration, tempos and tools) is fixed at each load or update, and only the team operation changes it. The referenced template's name, category and instructions are shown as currently stored. This follows 009 (blocks reference templates, and template text updates reach plans). It also fits the purpose of DM-12's snapshot: a publication must not follow its author's unpublished edits, and that cannot happen here because the team authors both the plans and the templates through the same audited operation. Templates are never deleted (009), so a reference never breaks. Testable: after a template update through the operation, the plan view shows the new template name and instructions, while the block's duration and tempos are unchanged and no plan record is written. The snapshot model for user publications belongs to the community gallery wave.
- Q: Which template keys may a block reference? → A: **Default.** Only existing templates that have a Portuguese name, so they are visible under 009 FR-003. The operation refuses any other key. One request may include both templates and plans. Templates are applied first, so a plan may reference a template loaded in the same request. The whole request remains all or nothing.
- Q: What block values are valid? → A: **Derived** (005 FR-007, FR-009, FR-022; FR-15.1 "at least one block") **+ Default.** Each block has a day (Monday to Sunday) and a position unique within its day (shown in ascending order). Its duration is in {5, 10, …, 120}, and its starting and target tempos are whole numbers from 40 to 240, validated independently. Tools is a set that, in this wave, may only contain the metronome (as on the Plan screen). Any other tool is refused. There are at most 30 blocks per day. A plan must have at least one block, and a plan with no blocks is refused. Examples the operation refuses: duration 7, tempo 241, tool "tuner", 31 blocks on Monday, an empty week, and a duplicate position within a day.
- Q: What are the level and topic values the operation accepts? → A: **Default.** Levels: `beginner`, `intermediate`, `advanced`. Topics: `technique`, `scales`, `chords`, `rhythm`, `improvisation`, `music-theory`, `ear-training`, `repertoire`, with one or more per plan and no duplicates. They are shown with catalog labels. Any other value is refused, with a message naming the plan key and the field.
- Q: What is a ready-made plan's "publication date" for ordering? → A: **Default** (DM-12 has published at and updated at). Published at is the time of the plan's first successful load and never changes. Updated at is set on each update. Ordering uses published at, so an update does not move a plan to the top.
- Q: Can the team remove or withdraw a ready-made plan in this wave? → A: **Derived** (breakdown: "loads and updates"; INT-7 withdraw/restore belong to moderation, FR-17.6, wave 006). No. Ready-made plans are only loaded and updated. The "no longer available" message applies to a plan address that does not exist or whose plan is not shown (for example, it has no Portuguese title). That address shows the message with a path back to the list.
- Q: How does search match exactly? → A: **Default** (word-prefix matching is the convention for full-text search as the user types). The text is split into words, and surrounding and repeated whitespace is ignored. A plan matches when every word typed matches the start of some word in its shown title or description, ignoring case and accents, in any order. Examples: "penta" matches "Pentatônica para iniciantes". "pentatonica escala" matches a plan with both words. "tonica" does not match "pentatônica". Results refresh as the user types, with no confirm action, and may wait for a short pause in typing (at most 300 ms).
- Q: How many results are shown at once, and how is the filter state announced? → A: **Default.** The list shows a result count ("N plans", with catalog plurals), which is announced politely to assistive technology whenever search or filters change. It shows the first 20 matching plans in order, and a "Show more" action appends the next 20. The level and topic filters each have an initial "All" value.
- Q: What does "keeps its position" mean when returning from a plan? → A: **Default.** The search text, level and topic are kept in the gallery address. Going back, or reloading, restores them and the matching results. Restoring scroll position is not required.
- Q: How are totals formatted? → A: **Derived** (breakdown example; 005 totals format). On cards, totals are always in minutes: "4 days a week · 80 min a week", with plurals ("1 day a week", "1 min a week"). In the plan view, per-day and weekly totals use the 005 format ("Y min" below 60, "X h Y min" from 60), rest days are labeled as on the Plan screen, and the days-with-study count is shown.
- Q: What does the team operation report and record for plans? → A: **Derived** (009 FR-012 to FR-016). For each plan key, the response says loaded, updated or unchanged. Refusals list each problem by plan key and field. Plan keys are a namespace separate from template keys. The team can read plan records filtered by plan key through the same operation, and records never contain user data.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Browse the team's plans (Priority: P1)

A signed-in beginner opens the new Gallery destination in the main menu. She sees an area labeled "from the team" listing ready-made plans, newest first. Each card shows title, author (the team), level, topics, and study days and minutes per week, e.g. "4 days a week · 80 min a week".

**Why this priority**: It is the beginner's no-setup entry path (J-2, P-1); without it the feature has no value.

**Independent Test**: Load starter plans through the team operation, sign in, open Gallery, and verify the labeled area, card fields and order.

**Acceptance Scenarios**:

1. **Given** a signed-in user and loaded team plans, **When** they open Gallery from the main menu, **Then** they see the "from the team" area with every plan showing title, author "the team", level, topics, study days and minutes per week, newest first.
2. **Given** a plan with 4 study days totaling 80 minutes, **When** it is listed, **Then** it shows "4 days a week · 80 min a week".
3. **Given** a user who is not signed in, **When** they request the gallery or a plan link, **Then** they are sent to sign in and no plan content is shown.
4. **Given** no team plans are loaded, **When** a user opens Gallery, **Then** they see a message that there are no plans yet, not an error.

---

### User Story 2 - Search and filter (Priority: P1)

The beginner types in the search box and the list narrows as she types, matching title and description. She filters by level and topic. When nothing matches, the gallery says so and suggests clearing filters.

**Why this priority**: Finding the right level quickly is the point of the gallery.

**Independent Test**: With plans of several levels and topics, filter by "beginner", search "pentatonic", combine them, and verify results, counts and the empty-result message.

**Acceptance Scenarios**:

1. **Given** plans at all levels, **When** the user filters by "beginner", **Then** only beginner plans are listed, each still showing e.g. "4 days a week · 80 min a week".
2. **Given** the list, **When** the user types in the search box, **Then** results update on each keystroke with no confirm action, matching title or description ignoring case and accents.
3. **Given** a search with no matches (e.g. "pentatonic"), **When** results are empty, **Then** a message says nothing was found and suggests clearing filters, with a "Clear filters" action that restores the full list.
4. **Given** a topic filter plus a level filter plus search text, **When** applied together, **Then** only plans matching all three are listed.
5. **Given** 5,000 plans, **When** the user searches or filters, **Then** results appear within 2 seconds.

---

### User Story 3 - Read a plan in full, read-only (Priority: P1)

The beginner opens a plan and sees title, description, level, topics and the full week, block by block, Monday to Sunday with rest days marked. Each block opens to the exercise, read-only, with its instructions (templates carry no clips in this wave, so the view reads "Instructions only"). Nothing can be edited.

**Why this priority**: Seeing the whole routine is what lets her decide to adopt it.

**Independent Test**: Open a plan, check every day and block appear in order with totals, open an exercise and see its read-only instructions ("Instructions only"), and verify no edit or save control exists.

**Acceptance Scenarios**:

1. **Given** a plan, **When** opened, **Then** the week shows each day with its blocks in order (exercise name, duration, tempos, tools), rest days labeled, per-day and weekly totals.
2. **Given** a block, **When** the user opens its exercise, **Then** they see the template's name, category, default duration, tempos and instructions read-only, in Portuguese, with "Instructions only", no clip player, no "Customize" and a "Back to plan" action.
3. **Given** any plan view, **When** the user looks for edit controls or sends a change request, **Then** none are offered and the server refuses the change.
4. **Given** a plan opened from the list, **When** the user goes back, **Then** the list keeps its search text, level and topic filters, and matching results (also after a reload).

---

### User Story 4 - First visit to an empty Plan screen leads here (Priority: P2)

A user with no plan opens the Plan screen and sees two paths: pick a ready-made plan from the gallery, or create an empty plan. The first leads straight to the team area of the gallery.

**Why this priority**: It connects the entry path to the gallery, but the gallery is useful without it.

**Independent Test**: Sign in with no plans, open Plan, verify both paths, follow the first and land on the gallery's team area.

**Acceptance Scenarios**:

1. **Given** a user with no plans, **When** they open Plan, **Then** they see "Pick a ready-made plan" and "Create empty plan".
2. **Given** that screen, **When** they choose the first, **Then** the gallery opens on the "from the team" area.
3. **Given** that screen, **When** they choose the second, **Then** the existing empty-plan behavior is unchanged.
4. **Given** a user who already has a plan, **When** they open Plan, **Then** the two-path state is not shown.

---

### User Story 5 - The team loads and updates plans outside the screens (Priority: P2)

An authorized team member loads new plans or updates existing ones with their own identity, using the same operation used for template exercises. Every successful change leaves a permanent record. Users' own plans and exercises are never touched.

**Why this priority**: It supplies the content, but needs no user-facing screen.

**Independent Test**: Run the operation with valid, invalid, revoked and missing identities; verify gallery, records and untouched user data.

**Acceptance Scenarios**:

1. **Given** a valid team identity and a valid plan with a new key, **When** it is loaded, **Then** it appears in the gallery on users' next view and one permanent record names who, when, "load" and the key.
2. **Given** an existing key sent with different data, **When** updated, **Then** the gallery shows the new content (full replacement), one "update" record is written, and no user plan, block or exercise changes.
3. **Given** an existing key sent with identical data, **When** processed, **Then** nothing changes and no record is written.
4. **Given** a request with several plans where one is invalid, **When** processed, **Then** nothing is applied and the refusal says which plan and why.
5. **Given** a user session, missing credentials, or a revoked identity, **When** a request is made, **Then** it is refused with no change and no record, and other identities are unaffected.

---

### Edge Cases

- A plan loaded with only `en` text: stored but absent from every list, search, count and address (mirrors 009); a plan with `pt` text is shown in Portuguese.
- A plan references a template that is later updated: the gallery shows the template's current name, category and instructions; block durations and tempos are unchanged; no plan record is written; no copies exist yet to affect.
- Plan text contains markup or unsafe addresses: displayed as plain text (EC-8.11).
- A plan is updated while a user is viewing it: they see the new content on next load. A plan address that does not exist shows "no longer available" with a path back to the list.
- A request references a template key that does not exist or has no Portuguese name: the whole request is refused, naming the plan key and the block.
- A search of "tonica" against "Pentatônica": no match (word-prefix rule); "penta" matches.
- Search with only spaces: treated as empty search.
- Very long titles or descriptions: wrapped or truncated visibly without breaking layout; full text in the plan view.
- Offline or failed load: message saying what happened and what to do, with retry; nothing blank without explanation.
- More than 20 matching plans: the first 20 are listed with "Show more"; the count shows the full number of matches.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The main menu MUST include a Gallery destination available only to signed-in users; every gallery screen and request MUST refuse users who are not signed in, without revealing plan content.
- **FR-002**: The gallery MUST show only the team's ready-made plans, in an area labeled "from the team" (catalog text). It MUST NOT show user plans or a placeholder for them.
- **FR-003**: Each listed plan MUST show title, author (the team), level (beginner, intermediate, advanced), topics, study days per week and minutes per week, in the form "4 days a week · 80 min a week" (always minutes on cards) with correct catalog plurals. Level and topics MUST be shown with catalog labels; level MUST be conveyed by text, not color alone.
- **FR-004**: Study days and minutes per week MUST be computed from the plan's blocks: days with at least one block, and the sum of block durations.
- **FR-005**: The list MUST be ordered newest first by published at (time of the plan's first successful load, never changed by updates), ties by title ignoring case and accents. No popularity ordering or copy counts.
- **FR-006**: Users MUST be able to search the shown title and description as they type, with no confirm action (results may wait for a typing pause of at most 300 ms). A plan matches when every typed word matches the start of some word in its title or description, ignoring case and accents, in any order ("penta" matches "Pentatônica"; "tonica" does not). A blank or whitespace-only search MUST equal no search.
- **FR-007**: Users MUST be able to filter by one level (`beginner`, `intermediate`, `advanced`) and by one topic, each with an initial "All" value, combinable with each other and with search. Topics come from the fixed list: technique, scales, chords, rhythm, improvisation, music theory, ear training, repertoire (keys `technique`, `scales`, `chords`, `rhythm`, `improvisation`, `music-theory`, `ear-training`, `repertoire`); a plan matches a topic filter when it has that topic.
- **FR-007a**: The list MUST show the number of matching plans ("N plans", catalog plurals), announced politely to assistive technology on every search or filter change, and MUST list the first 20 matches with a "Show more" action that appends the next 20.
- **FR-008**: When no plan matches, the gallery MUST say so and suggest clearing filters, with a "Clear filters" action that resets search and filters. When there are no plans at all, it MUST show a distinct no-plans-yet message.
- **FR-009**: Opening a plan MUST show title, description, level, topics, totals and the full week Monday to Sunday, block by block in position order (exercise name, category, duration, starting and target tempos, tools), with rest days labeled, per-day totals and weekly total in the 005 format ("Y min" / "X h Y min") and the days-with-study count.
- **FR-010**: Each block's exercise MUST be viewable read-only with the 009 template content: name, category, default duration, starting and target tempos and instructions as plain text in Portuguese, the "Instructions only" summary, and no clip list or player (templates have no material in this wave). It MUST offer "Back to plan" and MUST NOT offer "Customize", add-to-plan, edit, save or delete. Name, category and instructions MUST reflect the template's current stored text.
- **FR-011**: The plan view MUST offer no edit, save, delete or copy, and the server MUST refuse every attempt to change a gallery plan by a regular user, by any path.
- **FR-012**: Search text, level and topic MUST be kept in the gallery address, so returning from a plan, or reloading, restores them and the matching results. Scroll restoration is not required.
- **FR-013**: Interface text MUST come from the catalog, which ships pt-BR only in this wave (001 FR-010), with plurals and interpolation, so adding English requires only texts. Plan title and description MUST be stored per language (`pt`, `en`) and users MUST see the Portuguese text whatever the interface language; a plan without a Portuguese title MUST NOT appear in any list, search, count or address.
- **FR-014**: When a user with no plan opens the Plan screen, it MUST offer two paths: "Pick a ready-made plan", which opens the gallery's "from the team" area, and "Create empty plan", which keeps its current behavior. Users with a plan MUST NOT see this state.
- **FR-015**: The team MUST be able to load new ready-made plans and update existing ones through the same operation, identities, refusal rules, all-or-nothing handling and permanent audit record used for template exercises, extended to plans. No screen MUST allow it.
- **FR-016**: A ready-made plan MUST have a stable team key (same key rules as templates, in a namespace separate from template keys), a title (required, trimmed, at most 100 characters) and optional description (at most 10,000 characters) per accepted language (`pt`, `en`; at least one title), a level, one or more distinct topics, and a week of at least one block. Each block references a template exercise by team key and has a day (Monday to Sunday), a position unique within its day, a duration, a starting tempo, a target tempo and a tool set; it has no notes.
- **FR-017**: The operation MUST validate each plan and refuse it, naming the plan key and field, applying nothing in the request, when: a referenced template does not exist or has no Portuguese name; level or topic is not an accepted value, or a topic repeats; a language code is not `pt` or `en`; no title is given, or a title or description exceeds its limit; duration is outside {5, 10, …, 120}; a tempo is not a whole number from 40 to 240 (tempos validated independently); a tool other than metronome is given; a day has more than 30 blocks; positions repeat within a day; or the plan has no blocks. One request MAY contain templates and plans; templates are applied first so plans can reference them.
- **FR-018**: A new key MUST be loaded; an existing key with different data MUST be fully replaced (languages not sent are removed); identical data MUST change nothing and write no record. The response MUST state, for each plan key, loaded, updated or unchanged. Every load or update MUST write one permanent record with the acting label, UTC time, action and the plan's key, readable by the team filtered by plan key, never containing user data. Plans are never removed or withdrawn in this wave.
- **FR-019**: Loading or updating a ready-made plan MUST NOT change any user's plans, blocks, exercises, history or active plan, and MUST be visible to all users on their next gallery view.
- **FR-020**: All plan and exercise text MUST be treated as untrusted and shown as plain text. Logs and usage measurement MUST NOT contain plan or exercise text.
- **FR-021**: The gallery list and search MUST become usable within 2 seconds and respond to search and filter changes within 2 seconds with at least 5,000 plans.
- **FR-022**: The repository MUST include a starter content file in the team operation's input format with at least 6 plans (at least 2 per level, at least 4 distinct topics), each in Portuguese and English, using only shipped template exercises that have a Portuguese name, valid under FR-017, applied only through the team operation (never automatically per user).
- **FR-023**: A plan address that does not exist or is not shown, or a failed load, MUST show a message saying what happened and what to do, with a path back to the list.
- **FR-024**: All new gallery elements MUST be keyboard operable with visible focus, have accessible names, announce filter state, meet 4.5:1 contrast and 44-point touch targets, respect reduced motion, and work from 320 to 1920 points wide.

### Key Entities *(include if feature involves data)*

- **Ready-made plan**: A team-authored plan in the gallery. Stable team key, per-language title and description, level, topics, published at (first load) and updated at, and a week of blocks. Author is always the team. Read-only to users. Its own data changes only through the team operation; referenced template text is shown as currently stored.
- **Ready-made block**: One entry in a ready-made plan: day, position within the day, template exercise reference (by team key), duration, starting tempo, target tempo, tool set (metronome only in this wave).
- **Level**: Beginner, intermediate or advanced.
- **Topic**: One of the product's fixed gallery topics.
- **Team operation record**: Permanent audit entry, extended to cover plans: acting label, UTC time, action (load or update), the plan's team key.
- **Template exercise**: Existing team exercise (009) referenced by plan blocks.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A signed-in beginner can go from the main menu to a plan's full week in under 30 seconds and 3 interactions or fewer.
- **SC-002**: With 5,000 plans, 100% of searches and filter changes show updated results within 2 seconds.
- **SC-003**: 100% of attempts by signed-out visitors to reach gallery content are refused.
- **SC-004**: In 100% of attempts, editing or deleting a gallery plan through any path leaves it unchanged.
- **SC-005**: 100% of callers without a valid team identity are refused with no plan or record changed; 100% of successful loads and updates have one permanent record.
- **SC-006**: After a team update, 100% of users see the new content on their next gallery view and 0 user plans, blocks or exercises change.
- **SC-007**: 100% of users with no plan who open the Plan screen see both paths, and the gallery path reaches the team area in one interaction.
- **SC-008**: Every search with no match shows the clear-filters suggestion, and one action restores the full list.
- **SC-009**: The starter content has at least 6 plans covering all three levels, all available in both languages.

## Assumptions

- Users are signed in with the existing sign-in; the gallery has no public access.
- Template exercises (009) and multiple plans (010) are delivered; blocks reference only template exercises, so every user already sees them.
- Copying a plan into an account, "copy" actions, and activation after copying are the next feature (003) and are not offered here.
- Plans published by users, the "user plans" area, reports, and the published-plan indicator belong to the community gallery wave.
- Author is always the team, displayed as a catalog label rather than a person.
- One node and up to one thousand users is the target scale; 5,000 plans is a performance bound, not an expected launch volume.
- Topic list and starter content count are defaults (see Clarifications) and can be revised by later amendment.
- Only pt-BR interface text ships until wave 005 (English interface); plan English text is stored now so that wave needs only to show it.
- Templates carry no clips, audio, tablature or fretboard in this wave (009), so the plan's exercise view shows instructions only; FR-15.7's media display applies once exercises with material can appear in the gallery.
- Withdrawing or restoring publications (INT-7, FR-17.6) and the DM-12 content snapshot for user publications belong to the community gallery wave.
