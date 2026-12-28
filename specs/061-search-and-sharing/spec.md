# Feature Specification: Plans found in search and shared with a preview

**Feature Branch**: `feature/061-search-and-sharing`

**Created**: 2026-12-28

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/breakdown/010-public-gallery/003-search-and-sharing.md (id 003, search-and-sharing)"

## Clarifications

### Session 2026-12-28

Sources: the breakdown brief `010-public-gallery/003-search-and-sharing.md` and its neighbours 001 (built as spec 059) and 002 (built as spec 060), `feature-map-and-pro-split.md`, specs 055 (the site made indexable: site map, language addresses, social image), 059 (public plan pages), 060 (gallery list for visitors), 011 (ready-made plans gallery), 057 and 058 (tiers, feature-use signals), and constitution 1.9.0 (principles I, II, IV, V, VI, VIII, IX). The session is non-interactive, so no question was put to a person; none met the materiality test. Each item below is **derived** from a source or an **assumed default**.

- Q: Which plans are findable and previewable? → A (derived from spec 059 and constitution IV): exactly the plans a visitor may read: every available team plan and every available community publication whose reach is "public". A publication whose reach is "signed-in users only", a withdrawn publication, an unlisted team plan and an unknown address are never findable, never listed, and never give a description or a preview.
- Q: What does "describe themselves to search engines" mean? → A (derived from the brief): each findable page carries a title, a short description taken from the plan, and one preferred address, so a search result can show them and variants of an address do not compete. The same three things are used, in the same words, for the preview of FR-013.
- Q: What is the short description? → A (assumed default): the plan's own description, as plain text, shortened to at most 160 characters at a word boundary with an ellipsis when cut. When the plan has no description (or only blank text), a sentence made from its level, study days and weekly minutes in the language shown. It never contains topics, exercise text or the author's name.
- Q: What is the title? → A (derived from the existing pages): the plan's title followed by the product name, as other titled pages of the product do ("[title] · Fretmonk"); the title is the plan's text as written, as plain text.
- Q: Which addresses does a team plan have? → A (derived from the brief and spec 055's convention for the landing, terms and privacy pages): two. The existing address (no prefix) and the same address under the Portuguese prefix the landing, terms and privacy pages already use (for example the plan at `/gallery/plans/x` is also at `/pt-BR/gallery/plans/x`). The Portuguese-prefix address always shows Portuguese. The existing address keeps following the visitor's browser language (spec 059 FR-006), so a link shared before this feature works as before, and a crawler, which states no preference, sees English.
- Q: Which address is "preferred" when a team plan can be opened in two? → A (derived from the brief): the address of the language the page is shown in. Both language versions also name each other as the version for the other language, and the English address as the default for readers whose language is neither. Testable: the Portuguese address names itself as preferred and the English address as the other-language version, and the other way round; the existing address opened by a browser that prefers Portuguese names the Portuguese address as preferred.
- Q: What if a team plan has text in only one language? → A (derived from spec 059 FR-006, "all its text from the Portuguese text, never mixed"): such a plan is shown in Portuguese on both addresses. Its only preferred address is the Portuguese one, only that address is in the site map, and no other-language version is declared, so the same text is never offered twice as if it were two pages.
- Q: Which language is a community plan in? → A (assumed default; this is the brief's open question): none is declared. The product does not ask the author, since the publish flow does not change here, and does not guess the language from the text. A community plan has one address, no other-language version, and no declared content language; the words of the page around the author's text follow the reader's language (spec 059) and the author's words are never translated. Asking the author for a language is left to a later feature and is not needed to meet this one.
- Q: Does the site map list the plans? → A (derived from the brief): yes. The site map the product already offers (spec 055) lists, besides the six existing addresses, one address per available community publication that is public, both addresses of each available team plan that has text in both languages, one address of each available team plan that has text in one, and the unfiltered gallery list. Each entry is the preferred address, written with the product's public address, never with the address the request came on.
- Q: How soon does the site map follow a change? → A (derived from spec 059, "immediately"): on the next request after the team loads, updates, unlists or restores a team plan, or after an author makes a publication public, updates it or withdraws it. The site map is not a copy kept by the product that can go stale.
- Q: What happens to a plan that leaves? → A (derived from the brief): it leaves the site map and its page tells search engines not to keep it, with the "not found" answer spec 059 already gives; the answer carries no title, no description and no preview data of the plan.
- Q: Does the gallery list get its own title and description? → A (derived from the brief): yes: a fixed title and description for the gallery (from the catalog, in the language shown) and one preferred address, the unfiltered list. The list has no language address (spec 060: it follows the browser's language); the site map lists it once.
- Q: What do filtered or searched list addresses do? → A (derived from the brief): they are still readable and usable, and name the unfiltered list as their preferred address, so variations do not compete. They are not added to the site map and are not blocked from reading. The same holds for any address that only adds options (filters, search, "show more", the way back to a list) to a plan or list address.
- Q: What does a preview show? → A (derived from the brief): the title, the level, the study days, the weekly minutes and the Fretmonk image already used for the site (spec 055). Not the author's name, not topics, not the description of a plan (the title and the plan facts are the preview; the search description is a separate use of the description). Facts are given in the language the page is shown in.
- Q: Does a preview exist for a plan nobody may read? → A (derived from constitution IV): no. An unavailable, withdrawn, "signed-in users only" or refused ("too many requests") answer carries no plan title, level, days, minutes or description, and the generic Fretmonk preview of spec 055 is used at most.
- Q: What does "Share" copy or open? → A (derived from the brief): the plan's preferred address, without the filters or the way back to a list that the address the reader came on may carry, and without anything that identifies the reader. A reader of the Portuguese-prefix address shares that address; a reader of the plain address shares the preferred address of what they read.
- Q: Who sees "Share"? → A (derived from spec 059 FR-007): everyone who can read the plan page: visitors and signed-in users, with the same behavior. It is not an account action (spec 059 FR-005), so visitors do not need to sign in. It is not shown on a page that is not available.
- Q: What happens if the device has a share menu and the person closes it? → A (derived from convention): nothing: no message, no error, no copy. If the device has one and it fails for any reason other than the person closing it, the address is copied instead. If the address cannot be copied either (permission refused), the page says it could not copy and shows the address so it can be selected and copied by hand.
- Q: Is a share counted or recorded? → A (derived from constitution IV and spec 059 FR-024): no. Neither the act of sharing nor the address shared is recorded about the reader, for visitors or for signed-in users; no feature-use signal (spec 058) is added for it. Only what the abuse limit already keeps is kept.
- Q: Does a chat or crawler fetching a page count against the abuse limit? → A (assumed default, consistent with spec 059 FR-022): yes: each fetch of a plan page counts as one opening, per address, as today. A chat service that fetches a page to build a preview is not given an exception. The limit's "try again in a moment" answer tells search engines not to keep it and builds no preview.
- Q: Are exercise pages inside a plan part of this? → A (assumed default; the brief names the plan page and the list): no. The exercise addresses under a plan (spec 059 FR-003) keep their behavior; they are not added to the site map and not described for search. The brief's previews and descriptions are for the plan page and the gallery list.
- Q: Does this change what a signed-in user sees on the plan page? → A (derived from spec 059 FR-007): only by the addition of the "Share" action. Titles and descriptions for search engines and previews are the same whoever opens the page, and contain nothing about the reader.
- Q: Does the crawler file change? → A (derived from spec 055): the crawler's rules file keeps allowing everything and keeps naming the site map; only the site map's content changes.
- Q: Design system? → A (derived from constitution VIII): "Share" is a secondary action built from the documented button; its confirmation message is the existing flash or status pattern. The plan page's registry row and picture in `docs/system-design/` are updated in the same change, and the runtime conformance audit still visits the plan page in both themes at 1440 and 320 points.
- Q: Launch conditions? → A (derived from constitution 1.9.0, Development Workflow): the two operator gates of wave 010 (response time to reports recorded; rights of team content named after commercial methods checked) apply before wave 010 goes live. Neither blocks planning or building. This feature adds no new gate, and the site map is the point at which team and community plans first become searchable, so the gates matter from here on.

### Session 2026-12-28 (clarify review)

Reviewed against the existing public pages, the rules a team plan's text follows, the gallery cards, the plan page's access rules, the existing addresses and spec 055 (the code references are in research.md). No item met the materiality test; each is **derived** or an **assumed default**, and the requirement text below has been realigned to match.

- Q: Which language does "text in only one language" mean for a team plan? → A (derived from the rules a team plan's text follows: Portuguese text is required, English is optional): it always means Portuguese only. A team plan never has English text without Portuguese, so the one-language case of FR-008 is "Portuguese only".
- Q: Which tags carry the search description and which carry the preview? → A (derived from spec 055's tag set; assumed default for the split): the same tag set spec 055 gives the six public pages, with the same names and the same `og:type` = `website`, `og:image` (1200x630) and `twitter:card` = `summary_large_image`. On a plan page: `<title>`, `og:title` and `twitter:title` = the title of FR-002; `<meta name="description">` = the short description of FR-003; `og:description` and `twitter:description` = the plan's facts line of FR-013 ("[level] · [load]"); the canonical link and `og:url` = the preferred address. On the gallery list, `og:description` and `twitter:description` are the list's short description (FR-014).
- Q: How are the level, study days and weekly minutes written in the preview and in the no-description sentence? → A (derived from the plan page and card of spec 059/060): with the level name and the existing load text the gallery cards already use (e.g. "5 days · 2h 30 a week"), in the language shown, joined to the level by " · ". No new number format is introduced; scenario 3.2 below quotes the format, not new copy.
- Q: Does "the same title, description and address whoever opens it" (FR-001) contradict the language-dependent preferred address? → A (assumed default): "whoever" means whatever the reader's identity, session or tier. For one address shown in one language the head is byte-for-byte the same for a visitor, a free user and a Pro user. The language shown on the existing address still follows the browser for visitors and the account language for signed-in users (spec 059), and the preferred address follows that language (FR-008).
- Q: What does a signed-in user see on a Portuguese-prefix plan address? → A (derived from spec 055: `/pt-BR/terms` and `/pt-BR/privacy` show Portuguese to everyone and leave the session and account language untouched): Portuguese, whatever the account language; the account language is not changed. Unlike the `/pt-BR` landing, a signed-in user is not redirected away from a Portuguese-prefix plan address.
- Q: Do the exercise addresses under a team plan get the Portuguese prefix too? → A (assumed default, for navigation consistency): yes. `/pt-BR/gallery/plans/:key/exercises/:template_key` exists, always shows Portuguese, follows the same rules as the existing exercise address (spec 059), and keeps the existing exercise address's head (no description, canonical, alternates or preview tags, per spec 055 FR-005). It is not in the site map. Every link on a Portuguese-prefix plan page (an exercise, the way back from an exercise, the sign-in return) stays under the prefix. Community publication exercise addresses get no prefix.
- Q: Which language tags does a community plan page carry? → A (assumed default, from FR-009 "no declared content language"): no `hreflang` alternates, no `og:locale` and no `og:locale:alternate`. The document's `lang` attribute stays as today (the language of the page around the author's text, spec 059).
- Q: The landing page of spec 055 keeps its canonical on its own address whatever the browser language. Why does a plan page opened on the existing address by a Portuguese browser name the Portuguese address? → A (derived from the brief, "one preferred address" per page shown): the canonical names the address of the content actually shown, so a Portuguese page is never indexed under the English address. Spec 055's six pages are not changed by this feature.
- Q: What does "Share" pass to the device's share menu? → A (assumed default, Web Share convention): `title` = the plan's title as written (without " · Fretmonk"), `url` = the preferred address of FR-024; no `text` field. The device's share menu is used only when the browser reports it can share that data; otherwise the copy path runs.
- Q: What does "Share" say? → A (assumed default): button label "Share" / "Compartilhar" with a share icon; confirmation "Link copied" / "Link copiado"; failure "Couldn't copy the link" / "Não foi possível copiar o link", followed by the address in a read-only, selectable field. All from the catalog. The confirmation replaces a previous one rather than stacking, and stays until dismissed or for at least 4 seconds.
- Q: How does the refused ("too many requests") answer tell search engines not to keep it? → A (derived from spec 059's gate): the same `x-robots-tag: noindex` header the gate already sends for "not found" and "sign in required"; the refused page carries no plan tags (FR-015). The site map itself is not subject to the per-address plan limit.
- Q: Does the site map entry for a plan carry `lastmod`, `changefreq` or `priority`, or language annotations? → A (derived from spec 055 FR-009): no. Each entry is a bare `<url><loc>`, as for the six existing addresses; language alternates live only in the page head. Order: the six spec 055 addresses, then the gallery list, then team plans by key (English address before Portuguese), then community publications by id. Entries are XML-escaped.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - A public plan is found in a search engine, in the right language (Priority: P1)

A guitarist searches the web for a practice routine. A Fretmonk plan page shows up with its own title, a short description taken from the plan, and one address. The site map lists the plan so search engines find it without anyone sharing a link.

**Why this priority**: This is the point of the feature: search traffic is the way new guitarists reach public plans. Every other story builds on the same pages carrying their own description and address.

**Independent Test**: Load a team plan with Portuguese and English text and publish a community plan as public. Request the site map and verify the three addresses (two for the team plan, one for the community plan) are listed. Open each address and verify its title, short description and preferred address as the stories below require.

**Acceptance Scenarios**:

1. **Given** an available team plan with Portuguese and English text, **When** the team loads it, **Then** its two addresses (the existing one and the Portuguese-prefix one) both appear in the site map on the next request.
2. **Given** that team plan, **When** the Portuguese-prefix address is opened, **Then** the page is in Portuguese, its title is the plan's Portuguese title followed by the product name, its short description comes from the plan's Portuguese description, its preferred address is itself, and it names the English address as the other-language version.
3. **Given** that team plan, **When** the existing address is opened by a browser with no language preference, **Then** the page is in English, its preferred address is itself, and it names the Portuguese-prefix address as the other-language version.
4. **Given** that team plan, **When** the existing address is opened by a browser that prefers Portuguese, **Then** the page is in Portuguese and its preferred address is the Portuguese-prefix address.
5. **Given** an available community publication whose reach is "public", **When** its address is opened, **Then** its title is the plan's title followed by the product name, its short description comes from the plan's description, its preferred address is its one address, no other-language version and no content language are declared, and the address is in the site map.
6. **Given** a plan with no description, **When** its page is opened, **Then** the short description is a sentence with its level, study days and weekly minutes, in the language shown.
7. **Given** a description longer than 160 characters, **When** the page is opened, **Then** the short description is at most 160 characters, cut at a word, ending with an ellipsis.
8. **Given** a team plan with text in only one language, **When** the site map is requested, **Then** only its Portuguese address is listed, and its page declares no other-language version.

---

### User Story 2 - A plan that is withdrawn or not public leaves search (Priority: P1)

An author withdraws a publication, or a plan never was public. It stops being listed in the site map, and its page asks search engines not to keep it, so no one is sent to a plan that is gone.

**Why this priority**: Constitution IV: only what the author agreed to make public is public. A site map that listed a withdrawn or "signed-in users only" plan would betray that, so this is as important as being found.

**Independent Test**: Publish a community plan as public, confirm it is in the site map, withdraw it, and verify it is gone from the site map and its address tells search engines not to keep it and shows no plan data. Repeat with a "signed-in users only" publication, which is never in the site map.

**Acceptance Scenarios**:

1. **Given** a public publication in the site map, **When** its author withdraws it, **Then** on the next request the site map no longer lists it.
2. **Given** a withdrawn publication, **When** its address is opened, **Then** the answer is "plan not available" with the "not found" status, tells search engines not to keep it, and carries no title, description, level, days, minutes or author name of the plan.
3. **Given** a publication whose reach is "signed-in users only", **When** the site map is requested, **Then** it is not listed; **and when** its address is opened with no session, **Then** the answer asks for sign-in, tells search engines not to keep it and carries nothing of the plan.
4. **Given** a team plan in the site map, **When** the team unlists it, **Then** both its addresses leave the site map on the next request and its pages say "plan not available" and ask search engines not to keep them.
5. **Given** a team plan the team unlists and later restores, **When** the site map is requested after the restore, **Then** its addresses are listed again.
6. **Given** a "signed-in users only" publication made public by its author, **When** the site map is requested next, **Then** it is listed.

---

### User Story 3 - A plan shared in a chat shows a preview (Priority: P1)

A guitarist sends a plan's address to a friend in a chat or a social network. The message shows a preview card: the plan's title, its level, its study days, its weekly minutes and the Fretmonk image. The friend knows what they are getting before opening it.

**Why this priority**: Sharing by message is the second way, besides search, that a public plan brings new guitarists. A bare address gets few clicks.

**Independent Test**: Open the address of a public plan and read the preview data a chat service reads: it has the plan's title, level, study days, weekly minutes, the address and the image, as plain text, in the language shown.

**Acceptance Scenarios**:

1. **Given** a public plan, **When** a chat service fetches its page, **Then** the preview data has the plan's title, level, study days and weekly minutes, the page's preferred address and the Fretmonk image with a text alternative.
2. **Given** the Portuguese-prefix address of a team plan, **When** it is fetched, **Then** the preview facts are written in Portuguese, as the level name followed by the cards' existing load text (e.g. "Intermediário · " plus the Portuguese load text the cards already show for 5 days and 150 minutes); and the existing address fetched with no language preference gives them in English.
3. **Given** a plan whose title or description contains markup, **When** the page or the preview is read, **Then** the markup is shown as plain text, never as formatting and never run.
4. **Given** a plan the reader may not read (withdrawn, unlisted, "signed-in users only", or a refused request), **When** its address is fetched by a chat service, **Then** there is no plan title, level, days, minutes or description in the answer.
5. **Given** a preview, **When** it is read, **Then** it carries no author name, no email and nothing that identifies the person who shared.

---

### User Story 4 - "Share" on the plan page copies or opens the share menu (Priority: P2)

A reader of a plan page presses "Share". On a phone with a share menu, the menu opens with the plan's address. Elsewhere the address is copied and a short message says so.

**Why this priority**: It makes the preview of story 3 easy to use for the person who has just found a plan they like. The feature already works by pasting the address, so this is a convenience.

**Independent Test**: On a plan page, press "Share" where the device has no share menu and verify the address is in the clipboard and a short confirmation shows; repeat where the device has a share menu and verify the menu opens with the address.

**Acceptance Scenarios**:

1. **Given** a plan page with no share menu on the device, **When** the reader presses "Share", **Then** the plan's preferred address is copied and a short message confirms it, announced to assistive technology.
2. **Given** a device with a share menu, **When** the reader presses "Share", **Then** the menu opens with the plan's title and preferred address.
3. **Given** the share menu is open, **When** the person closes it without choosing, **Then** no message is shown and nothing is copied.
4. **Given** the page was opened from a filtered gallery list or with a way back, **When** the reader presses "Share", **Then** the address shared has no filters and no way back.
5. **Given** a visitor with no session, **When** they press "Share", **Then** it works without sign-in; and for a signed-in user it works the same way.
6. **Given** the address cannot be copied (permission refused), **When** the reader presses "Share", **Then** the page says it could not copy and shows the address to select and copy by hand.
7. **Given** a page that is not available, **When** it is opened, **Then** no "Share" is offered.

---

### User Story 5 - The gallery list is described, and variations do not compete (Priority: P2)

A visitor or a search engine reaches the gallery list. It has its own title and description and one preferred address, the unfiltered list. A filtered or searched version points to the unfiltered one.

**Why this priority**: The list is where a searcher who wants "plans for beginners" lands, and where plans are discovered; but search will work first through the plan pages, so the list comes after them.

**Independent Test**: Open the list with no filters and with a level and a search, and verify the title and description are the same, the unfiltered list is the preferred address in both, and only the unfiltered address is in the site map.

**Acceptance Scenarios**:

1. **Given** the unfiltered gallery list, **When** it is opened, **Then** it has its own title, a short description, and itself as the preferred address, and it is listed in the site map once.
2. **Given** the list opened with a level filter, a topic, a source or a search text, **When** its page is read, **Then** the preferred address is the unfiltered list address, the page still works with the filters, and it is not in the site map.
3. **Given** the list opened with "show more" or with an address that only adds options, **When** its page is read, **Then** the preferred address is still the unfiltered list.
4. **Given** the gallery list's preview, **When** it is fetched, **Then** it has the gallery's title, description and the Fretmonk image, never a plan from the list.
5. **Given** a plan page reached from a filtered list, **When** its page is read, **Then** the preferred address is the plan's own, with no filters.

---

### Edge Cases

- A title or description with markup (`<b>`, `<script>`, quotes, `&`, a closing `>` inside a quoted value) shows as plain text on the page, in the preview, in the search description and in the site map, in each of which it MUST NOT alter the structure or run.
- A title or description with a line break or with only blank space: the description falls back to the sentence of story 1, scenario 6; the title falls back to the product name alone.
- An author edits the title or description of a public publication: the page, search description and preview show the new text on the next request; the site map is unchanged (same address).
- The team plan has Portuguese and English text but its English description is blank: the English page uses the sentence of level, days and minutes in English, not the Portuguese description, so the language is not mixed.
- A request to the Portuguese-prefix address for a plan or key that does not exist, or that is unlisted: "plan not available", same as the existing address.
- A request to a Portuguese-prefix address of a **community** publication, which has none: not found.
- The site map has no plans at all (no team plan loaded, no public publication): it lists the six existing addresses and the gallery list, and is still valid.
- A very large gallery: the site map lists every public plan; the plan does not need to split it until the gallery nears the protocol's limit of 50,000 addresses, which is far beyond the product's target scale (constitution VI).
- A chat service that fetches many addresses from one network address: past the limit of 60 openings per minute, further fetches get "try again in a moment" with no plan data and no preview; other addresses are not affected.
- A device where the share menu exists but is unavailable in this context (such as an embedded view): it is treated as absent; the address is copied.
- The reader presses "Share" twice quickly: the address is copied each time; the confirmation does not stack or hide the page content.
- A reader whose browser blocks copying and has no share menu: story 4, scenario 6.
- A plan is made public, shared, and then withdrawn: the shared link answers "plan not available" and the preview a chat service rebuilds from it has no plan data; a preview the chat service kept earlier is outside the product's control.

## Requirements *(mandatory)*

### Functional Requirements

**Searchable pages**

- **FR-001**: Every plan page a visitor may read (an available team plan, or an available community publication whose reach is "public") MUST carry a title, a short description and one preferred address, and for one address shown in one language the same title, description and address MUST be given whatever the reader's identity, session or tier. The tags are spec 055's set: `<title>`/`og:title`/`twitter:title` = FR-002 title; `<meta name="description">` = FR-003 description; canonical link and `og:url` = the preferred address; `og:description`/`twitter:description` = the FR-013 facts line.
- **FR-002**: The title MUST be the plan's title as written, followed by the product name; when the title is blank it MUST be the product name alone.
- **FR-003**: The short description MUST be the plan's description as plain text, at most 160 characters, cut at a word boundary with an ellipsis when it is longer. When the plan has no description it MUST be a sentence made from the plan's level, study days and weekly minutes, in the language the page is shown in.
- **FR-004**: The title and description MUST contain nothing about the reader and nothing the plan page does not show: no topic list, no exercise text, no author name, no email.
- **FR-005**: Every address written for search engines or previews (preferred address, other-language version, site map entry, preview address) MUST be made from the product's public address plus the page's path, MUST NOT depend on the address the request came on, and MUST NOT include filters, search text, a way back or any other option.
- **FR-006**: A title or description with markup MUST be shown everywhere in FR-001 and FR-013, and in the site map, as plain text, and MUST NOT alter the page's structure or run.

**Language addresses**

- **FR-007**: A team plan with text in Portuguese and in English MUST have two addresses: the existing address and the same address under the Portuguese prefix the landing page, terms and privacy already use. The Portuguese-prefix address MUST always show Portuguese, to visitors and signed-in users alike, without changing the account language and without redirecting a signed-in user; the existing address MUST keep following the visitor's browser language (spec 059 FR-006) and a link shared before this feature MUST keep working.
- **FR-008**: The preferred address of a team plan page MUST be the address of the language the page is shown in. Each language version MUST name the other as the version for that language, and the English address as the default for readers whose language is neither. A team plan with text in only one language MUST be shown in Portuguese on both addresses, MUST have only the Portuguese address as preferred, and MUST NOT declare another-language version.
- **FR-009**: A community publication MUST have one address, MUST NOT have a Portuguese-prefix address (it answers not found), MUST NOT declare another-language version, and MUST NOT declare a content language (no `hreflang` alternates, no `og:locale`, no `og:locale:alternate`). The product MUST NOT ask the author for a language and MUST NOT infer one from the text.
- **FR-010**: The Portuguese-prefix address of a team plan MUST follow every rule the plan page has today: readable with no sign-in, "plan not available" when unlisted or unknown, the per-address limit of spec 059 FR-022, and return after sign-in to the same address (spec 059 FR-010). The exercise addresses under a team plan MUST also exist under the Portuguese prefix (always Portuguese, same rules as spec 059, no search or preview tags, not in the site map), and every link on a Portuguese-prefix page (exercise, way back, sign-in return) MUST stay under the prefix.

**Site map**

- **FR-011**: The site map MUST list, besides the six addresses of spec 055: the preferred address of the unfiltered gallery list; both addresses of each available team plan that has text in both languages and the Portuguese address of each that has one; the one address of each available community publication whose reach is "public". It MUST list nothing else and nothing twice. Entries are bare `<url><loc>` (no `lastmod`, `changefreq`, `priority` or language annotations), in the order: spec 055's six, the gallery list, team plans by key (English address before Portuguese), community publications by id.
- **FR-012**: The site map MUST reflect a change on the next request after it: the team loads, updates, unlists or restores a team plan, or an author makes a publication public, updates it or withdraws it. It MUST NOT list a plan that has become unreadable to a visitor, and it MUST never list a "signed-in users only" publication. Every entry MUST be written so that it cannot break the site map's structure whatever the plan's key or id.

**Previews**

- **FR-013**: Every page of FR-001 MUST carry preview data with: the plan's title, its level, study days and weekly minutes (in the language the page is shown in, as one facts line: the level name, " · ", then the cards' existing load text), the preferred address, and the Fretmonk image of spec 055 with its text alternative. It MUST NOT carry the author's name, topics, exercise text or anything that identifies a reader.
- **FR-014**: The gallery list MUST carry preview data with the gallery's title and short description, its preferred address and the same image. It MUST NOT carry any plan of the list.
- **FR-015**: A page that is not a plan a visitor may read (unavailable, withdrawn, unlisted, unknown, "signed-in users only", or refused as "too many requests") MUST carry no title, level, days, minutes or description of the plan, MUST tell search engines not to keep it (the `x-robots-tag: noindex` header the plan gate already sends, also on the refused answer), and MAY carry the generic preview of spec 055.

**Leaving search**

- **FR-016**: A plan that stops being readable by a visitor MUST leave the site map (FR-012), and its page MUST tell search engines not to keep it with the answers spec 059 already gives ("not found" for an unavailable plan), on the next request.
- **FR-017**: The "sign in to read this plan" answer MUST tell search engines not to keep it and MUST carry nothing of the plan (spec 059 FR-017).

**Gallery list**

- **FR-018**: The unfiltered gallery list MUST have its own title and short description, taken from the catalog in the language shown, and MUST have itself as the preferred address.
- **FR-019**: Any gallery list address with a level, topic, source, search text or any other option MUST remain readable and usable, MUST name the unfiltered list as its preferred address, and MUST NOT be listed in the site map.

**Share action**

- **FR-020**: The plan page MUST offer "Share" to everyone who can read it, visitor or signed-in user, with identical behavior. It MUST NOT be offered on a page that is not available. It MUST NOT require an account (spec 059 FR-005).
- **FR-021**: Where the device has a share menu, "Share" MUST open it with the plan's title as written (no product name) and preferred address, and no other text; the menu counts as present only when the browser reports it can share that data. Where it has none, or the menu fails for a reason other than the person closing it, "Share" MUST copy the preferred address and show a short message that says it was copied.
- **FR-022**: Closing the share menu without choosing MUST NOT show a message, MUST NOT copy anything and MUST NOT be shown as an error.
- **FR-023**: When the address cannot be copied, the page MUST say so and MUST show the address so the reader can select and copy it by hand.
- **FR-024**: The address shared MUST be the plan's preferred address, with no filter, no way back and nothing that identifies the reader.
- **FR-025**: "Share" MUST be operable by keyboard with a visible focus, have an accessible name, have a target of at least 44 points, and its confirmation or failure message MUST be announced to assistive technology; a new confirmation replaces the previous one and stays at least 4 seconds or until dismissed. All its text MUST come from the catalog in Portuguese and English, and MUST NOT depend on color alone.
- **FR-026**: Pressing "Share" MUST NOT record anything about the reader or the address shared, and MUST NOT create a feature-use signal. The practice session, timers and anything outside the plan page MUST NOT be affected.

**Existing behavior kept**

- **FR-027**: Nothing a signed-in user reads on the plan page or the gallery list MUST change, except the addition of "Share" and the title, description, preferred address and preview data that FR-001 to FR-003, FR-013 and FR-014 give every reader (so a signed-in user's browser tab shows the FR-002 title too). The content a visitor reads MUST NOT change. Titles, descriptions and preview data MUST be the same whoever opens the page.
- **FR-028**: The per-address limit of spec 059 FR-022 (60 openings per minute) and the list's limit of spec 060 MUST keep applying, including to a fetch made to build a preview or by a crawler. No exception is made for any service; the refused answer follows FR-015.
- **FR-029**: The crawler's rules file MUST keep allowing everything and keep naming the site map. The exercise addresses under a plan MUST keep their behavior of spec 059 (plus the Portuguese-prefix twin of FR-010 for team plans) and MUST NOT be added to the site map.
- **FR-030**: The plan page's registry row and picture in `docs/system-design/` MUST be updated in the same change to show "Share", and the runtime conformance audit MUST still visit the plan page in both themes at 1440 and 320 points (constitution VIII).

### Key Entities

- **Findable plan**: A team plan listed by the team, or a community publication whose reach is "public", viewed as a page that search engines and chat services may read. It has a title, a short description, level, study days, weekly minutes, a preferred address, and, for a team plan only, a Portuguese and an English address.
- **Preferred address**: The one address of a page that search engines should keep and that "Share" gives out. For a team plan it is the address of the language shown; for a community plan its only address; for a list the unfiltered one.
- **Site map entry**: One preferred address of a findable plan or of the gallery list. It exists exactly while the plan is readable by a visitor.
- **Preview**: What a chat or social network shows for an address: title, level, study days, weekly minutes, address and the Fretmonk image. It exists only for a findable plan or the gallery list.
- **Language version**: For a team plan, its page in one language with its own address; the two name each other. A community plan has none.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: On the next request after the team loads or an author makes a plan public, 100% of the plans readable by a visitor are in the site map, with one address per community plan and two per bilingual team plan, with no address missing or repeated.
- **SC-002**: On the next request after a withdrawal, an unlisting or a plan never made public, 0 such plans appear in the site map, and 100% of their pages give no title, description, level, days or minutes and tell search engines not to keep them.
- **SC-003**: For 100% of findable plans, the page carries a title, a description of at most 160 characters and a preferred address, and the preferred address of a team plan is the address of the language shown in every combination of address and browser language tested.
- **SC-004**: Sharing the address of a public plan in a chat shows its title, level, study days, weekly minutes and the Fretmonk image in 100% of the checked previews, in the language of the address shared, with no author name.
- **SC-005**: A reader can share a plan in one action from the plan page: the address reaches the clipboard or the share menu in under 1 second, with a message that is read out by assistive technology, on 100% of tested devices with and without a share menu.
- **SC-006**: A plan whose title or description holds markup (including the characters `<`, `>`, `&` and quotes) shows as plain text in the page, preview, search description and site map, with 0 changes to their structure across the test set.
- **SC-007**: 100% of gallery list addresses carrying any option point to the unfiltered list as their preferred address, and 0 of them are in the site map.
- **SC-008**: A signed-in user's plan page and gallery list are identical to the ones before this feature in everything except the "Share" action and the title, description, preferred address and preview data that FR-001 to FR-003, FR-013 and FR-014 give every reader, and no sharing action is recorded about any reader.

## Assumptions

- The site map, the language addresses with the Portuguese prefix, the Fretmonk image and the way search description and preview data are written for the landing, terms and privacy pages come from spec 055 (issue #129) and are reused; this feature extends them to plan pages and the gallery list.
- Plan pages (spec 059) and the visitor gallery list (spec 060) exist and are built; this feature does not change who may read what.
- The gallery stays well under the site map's limit of 50,000 addresses (constitution VI: target of one thousand users); no splitting is needed.
- A community plan's language is not recorded and is not asked (FR-009). A later feature may add it; until then no language is declared for those pages.
- A team plan with text in both languages always has a title in both; the fallback in FR-003 and the edge cases handles a blank one.
- Previews and search results are built by services outside the product; the product guarantees what it sends, not how a service shows it or how long a service keeps what it already fetched.
- The existing address of a team plan keeps following the visitor's browser language, so a crawler, which states no language, sees English on it; the Portuguese is reached by its own address and by the other-language version each page names.
- The device's own share menu is used wherever it exists; the product does not offer its own list of networks and does not add share buttons for named services.
- Out of scope (the brief's boundary): a custom image drawn for each plan, embedding plans in other sites, and advertising. Also out of scope: asking authors for a language, popularity ranking, author profile pages, search-result counts and any report of how often a plan is found or shared.
- Operator gates of wave 010 (constitution 1.9.0): the response time to reports recorded and the rights of team content named after commercial methods checked. Neither blocks planning or building here; neither is shown in the product.
