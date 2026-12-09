# Feature Specification: Public Landing Page

**Feature Branch**: `feature/017-landing-page`

**Created**: 2026-12-09

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/breakdown/008-design-system/008-landing-page.md (id 008, landing-page)."

## Clarifications

### Session 2026-12-09

Sources: Constitution (C), breakdown prompt 008-design-system/008-landing-page (BP), DS-03 § 25 Landing page (DS-03), design source `screens/source/Landing.dc.html` (DSRC), copy catalog `docs/system-design/strings.pt-BR.json` / `strings.en-US.json` (CAT), specs 002-google-sign-in, 011-theme-preference, 013-sign-in-screen, 016-practice-screen, and the current router and auth code.

- Q: What is the sign-in screen's own address, and what moves with it? → A: **Default** (BP "the sign-in screen moves to its own address"; matches the existing `/sign-out` naming). The sign-in screen lives at `/sign-in`. Everything that pointed at the sign-in screen through `/` moves to `/sign-in`: the restricted-area redirect (with its notice and `return_to` destination, unchanged in behavior, e.g. `/sign-in?return_to=%2Fpractice`), the session-expiry redirect, and every landing-page call to action. A signed-in user opening `/sign-in` goes to `/plan` (002 FR-008, unchanged). `/sign-in` is added to the addresses that are never accepted as a post-sign-in destination, alongside `/` (002 FR-008).
- Q: Where does sign-out land now? → A: **Derived** (002 US3-4: "taken to the sign-in screen without the restricted-area notice"). Sign-out redirects to `/sign-in`, not to `/`, with no restricted notice.
- Q: What happens to old links of the form `/?return_to=…` (from before this change)? → A: **Default** (preserve in-flight redirects; costless). A signed-out request to `/` carrying a `return_to` parameter is redirected to `/sign-in` with the same `return_to`; without it, `/` renders the landing page. Signed-in requests to `/` always go to `/plan`.
- Q: Where do the "back to start" links on terms, privacy, not-found and server-error pages go? → A: **Default** (their label is "back to start"; root is the start). They keep pointing at `/`, which shows the landing page signed out (sign-in one click away) and the plan signed in. 013 US1-4 ("can return to sign-in") is satisfied through the landing page's "Sign in".
- Q: How is "never two primary buttons in the same view" reconciled with a sticky top bar whose "Start free" is primary while the hero's "Start with Google" is also on the first screen (DSRC shows both)? → A: **Default** (DS-03 § 25.1 states the rule explicitly; the conventional pattern is a sticky call to action that appears once the in-page one leaves the screen). The top bar's "Start free" is hidden (not rendered visibly and not focusable) whenever the hero's "Start with Google" or the closing call's primary button is at least partly inside the viewport, and shown otherwise. On first load at the top of the page it is hidden. If scripting is unavailable it stays hidden; "Sign in" (outline) is always visible in the top bar. "See how it works", "Sign in" and "Pause demo" are outline/secondary buttons, never primary.
- Q: Which sections exist now, and what are the anchor links? → A: **Derived** (BP: ready-made plans "added as their waves ship"). Sections, in order: top bar, hero, demo, facts strip, features (`#features`), how it works (`#how`), questions (`#faq`), closing call, footer. There is no ready-made plans section and no "Planos prontos" anchor link. The top-bar anchor links are exactly: Features, How it works, Questions, in a navigation landmark labeled "On this page" (CAT `landing.nav.label`).
- Q: What exactly do the demo panels show? → A: **Derived** (BP "demo panels appear only for features already shipped"; 016 says the only built tool is the metronome). The demo frame shows a reduced practice screen with three parts: the session block list (fixed sample day of 3 to 4 blocks with category colors and names), the current block's timer card, and the metronome panel (4 beat circles, tempo "104"). It has no fretboard box, tablature, tuner or recorder. All content is fixed sample data, never the visitor's.
- Q: How does the demo animation behave? → A: **Default** (DS-03 § 25.4; simplest faithful behavior). The timer counts down one second per second from a fixed starting value (e.g. 07:42); on reaching 00:00 it restarts from the starting value. The beat indicator advances through 4 beats at 104 bpm (one beat every ~577 ms), with the glow on the current beat. There is no sound and no audio context is created. The demo is purely visual and is not the metronome, so Principle III timing limits do not apply to it; it MUST NOT use the product's metronome or audio engine. While the page is hidden (background tab) the demo does not advance; on return it continues from where it stopped. Pause stops both on the current value; resume continues from there. The button reads "Pause demo" while running and "Resume demo" while paused (CAT `landing.demo.pause`/`resume`), and exposes its state as a toggle (pressed while paused). The reduced-motion preference is read on page load: if reduce is requested the demo starts paused showing the starting timer value and the first beat. Anchor-link scrolling is smooth by default and instant when reduce is requested.
- Q: How is the demo exposed to assistive technology? → A: **Derived** (DS-03 § 25.4). The frame is one element with the image role and an accessible description listing only the shipped parts (block list, block timer, metronome); its contents are hidden from assistive technology, nothing inside it is focusable, and pointer input inside it does nothing. The timer value is never announced. The "Pause demo" button sits outside the frame.
- Q: Which feature cards exist? → A: **Derived** (BP shipped list; DS-03 § 25.1 card structure). Exactly three cards: "Weekly plan" (wide, faint diagonal gradient, illustration: a week of day columns with category-colored blocks), "Metronome and clean tempo" (narrow, illustration: beat circles, tempo figure and a clean-tempo entry token; text mentions the metronome starting from the last clean tempo, never a tuner), and "Video clips" (narrow, illustration: clip position bar with start/end marks; text mentions YouTube links, start/end and looping, never audio links). Illustrations are static, built from the product's real components with fixed sample data, hidden from assistive technology and not focusable. No fretboard, tablature, progress, tuner or recorder card.
- Q: What are the four facts? → A: **Default** (DS-03 § 25.1 "price, tools, installs, languages"; values limited to what is true today). (1) "R$ 0" — free, no paid plan; (2) "3" — tools on the practice screen: timer, metronome and video clips (the label names them); (3) "0" — installs, runs in the browser; (4) "1" — language: Portuguese. No usage numbers. The facts strip is a list labeled "What you get" (CAT `landing.facts.label`).
- Q: What is the interim copy, given the catalog mentions unshipped features and English? → A: **Default** (BP copy rules and open question; DS-03 § 25.5). Catalog strings are reused where they are already true; any string that names an unshipped capability is rewritten to drop it. Concretely: the status tag says free · in the browser · in Portuguese (no English); the hero paragraph names only the weekly plan, timer, metronome, video clips and logging the clean tempo (no tuner, tablature, fretboard or progress chart); how-it-works step 1 drops "or copy a ready-made plan"; the facts languages label says Portuguese only; the demo description names only the shipped parts. The headline, gradient word, hero note, how-it-works steps 2 and 3 and the closing call keep the catalog copy. The words English/"inglês", tuner/"afinador", tablature/"tablatura", fretboard/"braço", recorder/"gravador"/"gravações", progress chart and gallery/"galeria" MUST NOT appear in the rendered page.
- Q: Which questions appear? → A: **Derived** (DS-03 § 25.5: answers restate product decisions; BP shipped-only claims). Four questions, in order: "Is it really free?", "Do I need to install anything?", "Why sign in with a Google account?" (catalog answers, unchanged), and "Can I upload my audio and video files?" with the answer reduced to: no file uploads; videos come in by YouTube link (no mention of audio links). The recordings and beginners questions are omitted until the recorder and gallery ship. Each is a native disclosure element, closed by default, in a section 880 wide.
- Q: Theme on the landing page? → A: **Derived** (011 Clarifications: pages rendered without a signed-in user follow the system theme, "the landing page when it exists"). The landing page follows the system light/dark preference. The two non-token colors (band `#181922`, surface tint `#1f2030`) are added as tokens `color.bg.band` and `color.bg.surface-tint` (DS-03 § 25.2) with light-theme values; all text keeps ≥4.5:1 contrast in both themes. Because the landing page is only ever rendered signed out, it never applies an account preference.
- Q: What does the 360 px (and 320 px) layout look like? → A: **Default** (DS-03 § 25.6 "not designed"; Constitution V requires 320–1920). Every section stacks into a single column; feature cards go full width; facts go two per row or one per row; demo frame panels stack (block list, timer, metronome) and scale down; hero headline uses its fluid minimum (40). In the top bar the anchor links are hidden below the width where they fit on one line; lockup and "Sign in" stay, and "Start free" follows the visibility rule above. No horizontal page scroll from 320 to 1920 px, verified by automated checks at 320, 360, 768, 1280 and 1920.
- Q: Are landing strings hard-coded Portuguese? → A: **Derived** (Constitution V; 005 English interface out of scope). All landing text comes from the text catalog, with entries in Portuguese and English (English entries mirror the interim rules above); the page is served in Portuguese today. The language switch in the footer is not rendered until wave 005.
- Q: How is "landing-only effects never appear inside the product" made testable? → A: **Default**. The landing effects (hero glows and fret lines, gradient word, glow shadows, card gradient, outlined numerals, radii 20 and 28, the landing type sizes) are defined only for the landing page, and an automated check verifies that no screen other than the landing page (sign-in, plan, exercises, practice, terms, privacy, error pages) renders any element carrying them. The outlined step numerals are hidden from assistive technology; the steps are an ordered list.
- Q: What does a stale or expired session see at `/`? → A: **Derived** (002 session rules). A session that no longer validates is treated as signed out: `/` renders the landing page, without a restricted-area notice.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - A new visitor understands the product before signing in (Priority: P1)

A signed-out visitor who has never heard of Guitar Ritual opens the root address and sees a public landing page that explains what the product does: a top bar, a hero with headline and calls to action, a demo of the practice screen, product facts, feature cards, a three-step "how it works", questions and answers, a closing call and a footer.

**Why this priority**: Without it, a stranger lands on a sign-in wall with no idea what they are signing in to. This is the core value of the feature.

**Independent Test**: Open the root address signed out and verify every section appears in order, with only shipped features described and exactly one primary button in each view.

**Acceptance Scenarios**:

1. **Given** a signed-out visitor, **When** they open the root address, **Then** the landing page is shown with its sections in this order: top bar, hero, demo, product facts, feature cards, how it works, questions, closing call, footer.
2. **Given** the landing page, **When** the visitor scrolls, **Then** the top bar stays visible, translucent, with the lockup, the anchor links Features, How it works and Questions, and "Sign in"; "Start free" appears in it only while neither the hero's nor the closing call's primary button is in view.
3. **Given** the landing page, **When** the visitor reads the feature cards, facts and demo panels, **Then** they cover only shipped features (weekly plan, video clips, metronome, clean tempo) and contain no testimonials, user counts or ratings.
4. **Given** any scroll position, **When** the visitor looks at the page, **Then** no more than one primary button is visible in the viewport (on first load only the hero's "Start with Google" is primary and visible).
5. **Given** the hero, **When** it is read, **Then** the word "ritual" in the headline carries the accent-to-success gradient, and the gradient appears nowhere else on the page.
6. **Given** the questions section, **When** a visitor activates a question, **Then** its answer expands and collapses, usable by keyboard.

---

### User Story 2 - Signed-in users go straight to their plan; every call to action leads to sign-in (Priority: P1)

A signed-in user opening the root address lands on their plan, not the landing page. The sign-in screen has its own address, and every call to action ("Sign in", "Start free", "Start with Google", closing call) and the restricted-area redirect lead to it.

**Why this priority**: It changes routing for existing users and the sign-in flow; getting it wrong breaks access.

**Independent Test**: Visit the root address signed in and signed out; activate each call to action; open a restricted address signed out.

**Acceptance Scenarios**:

1. **Given** a signed-in user, **When** they open the root address, **Then** their plan opens.
2. **Given** a signed-out visitor, **When** they activate any call to action on the landing page, **Then** they reach the sign-in screen at `/sign-in`.
3. **Given** a signed-out visitor, **When** they open a restricted area, **Then** they are redirected to `/sign-in` with the restricted-area notice, and after signing in return to the address they tried to open.
4. **Given** the "See how it works" button or anchor links, **When** activated, **Then** the page scrolls to the matching section without leaving the page ("See how it works" goes to `#how`).
5. **Given** a signed-in user, **When** they sign out, **Then** they land on `/sign-in` without the restricted-area notice.
6. **Given** a signed-out visitor, **When** they open `/?return_to=/practice`, **Then** they are redirected to `/sign-in?return_to=%2Fpractice`.

---

### User Story 3 - The demo shows the practice screen in motion and can be paused (Priority: P2)

A framed, non-interactive demo of the practice screen shows the timer counting down and the metronome beat advancing at 104 bpm, silently. A "Pause demo" button below stops both.

**Why this priority**: It is the most persuasive element, but the page is understandable without it.

**Independent Test**: Load the page, watch timer and beat move, press "Pause demo", verify both stop; reload with reduced motion requested and verify it starts paused.

**Acceptance Scenarios**:

1. **Given** the landing page with default motion settings, **When** it loads, **Then** the demo timer counts down and the beat advances at 104 bpm with no sound.
2. **Given** the running demo, **When** the visitor presses "Pause demo", **Then** timer and beat stop on their current values, and the button reads "Resume demo" and is announced as pressed; resuming continues from those values.
3. **Given** reduced motion is requested, **When** the page loads, **Then** the demo starts paused on the starting timer value and the first beat.
4. **Given** assistive technology, **When** it reaches the demo, **Then** it is exposed as a single image with a description, and its inner controls are not focusable.

---

### User Story 4 - The page works on a phone (Priority: P2)

At 360 px wide every section reflows with no sideways scroll.

**Why this priority**: Many visitors arrive from phones; the phone layout has not been designed, so it must be verified.

**Independent Test**: Render at 360 px and check each section for horizontal overflow.

**Acceptance Scenarios**:

1. **Given** a 360 px window, **When** the page is viewed, **Then** every section reflows and the page does not scroll sideways.
2. **Given** a 360 px window, **When** the top bar is shown, **Then** "Sign in" is visible in it and "Start with Google" in the hero is reachable; "Start free" follows the single-primary visibility rule.
3. **Given** widths 320, 768, 1280 and 1920 px, **When** the page is viewed, **Then** no section causes horizontal page scroll.

---

### Edge Cases

- Signed-in user opens the root address with a stale or expired session: treated as signed out and shown the landing page.
- Visitor with reduced motion pauses, then resumes the demo: the demo runs until paused again.
- Tab is in the background: the demo does not advance; on return it continues from the values it stopped at. Pause and resume continue from the current values; at 00:00 the timer restarts from its starting value.
- Visitor bookmarked the old root sign-in: the root now shows the landing page, and sign-in is one click away. Old `/?return_to=…` links are forwarded to `/sign-in` with the same destination.
- Scripting unavailable: the page renders fully, the demo shows its paused state, questions still open and close, and the top-bar "Start free" stays hidden.
- Text zoom to 200% or long translations: no clipped text or sideways scroll.
- Page is read by a screen reader: headings form a logical outline and decorative illustrations are hidden from it.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The root address `/` MUST show the landing page to signed-out visitors (including those with a stale or expired session) and redirect signed-in users to `/plan`. A signed-out request to `/` with a `return_to` parameter MUST be redirected to `/sign-in` with the same `return_to`.
- **FR-002**: The sign-in screen MUST be served at `/sign-in`. Every landing-page call to action ("Sign in", "Start free", "Start with Google", closing call), the restricted-area and session-expiry redirects, and sign-out MUST lead to `/sign-in`. `/sign-in` MUST NOT be accepted as a post-sign-in destination. Back links on terms, privacy and error pages keep pointing at `/`.
- **FR-003**: The page MUST present, in order: sticky translucent top bar (lockup, anchor links Features / How it works / Questions, "Sign in", "Start free"); centered hero (status tag, headline, paragraph, "Start with Google", "See how it works", one-line note); framed demo with "Pause demo" button; strip of four product facts; three feature cards; three numbered "how it works" steps; four questions; closing call with the full pick symbol; footer (lockup, terms, privacy; no language switch). There is no ready-made plans section.
- **FR-004**: The word "ritual" in the headline MUST be filled with the accent-to-success gradient, used once on the page.
- **FR-005**: The page MUST NOT show two primary buttons in the same view. The top bar's "Start free" MUST be hidden and unfocusable while the hero's or the closing call's primary button is at least partly in the viewport, and MUST be hidden when scripting is unavailable.
- **FR-006**: The demo MUST be non-interactive and show only shipped parts (block list, block timer, metronome panel) with fixed sample data. Its timer MUST count down one second per second and restart from its starting value at 00:00; its beat indicator MUST advance through 4 beats at 104 bpm with a glow on the current beat. It MUST produce no sound, create no audio context, and not use the product's metronome engine. It MUST NOT advance while the page is hidden.
- **FR-007**: "Pause demo" (an outline toggle button outside the frame) MUST stop timer and beat on their current values and switch to "Resume demo", announced as pressed; resuming continues from those values. When reduced motion is requested at page load the demo MUST start paused; anchor scrolling MUST then be instant rather than smooth.
- **FR-008**: The demo MUST be exposed to assistive technology as one image with a description naming only the shipped parts; nothing inside it is focusable or announced.
- **FR-009**: There MUST be exactly three feature cards — Weekly plan (wide), Metronome and clean tempo (narrow), Video clips (narrow) — each with a title, two sentences and a small static illustration built from the product's real components, hidden from assistive technology and not focusable.
- **FR-010**: The four questions (free, install, Google sign-in, file uploads with a video-only answer) MUST be native disclosure elements, closed by default, keyboard operable.
- **FR-011**: Claims, facts, cards and demo panels MUST be limited to shipped features: weekly plan, video clips, metronome and clean tempo. Fretboard, tablature, progress, tuner, recorder, audio links, gallery and ready-made plans MUST NOT appear until shipped. The four facts are: R$ 0 (free, no paid plan); 3 (tools on the practice screen: timer, metronome, video clips); 0 (installs, runs in the browser); 1 (language: Portuguese).
- **FR-012**: The page MUST NOT contain testimonials, user counts or ratings.
- **FR-013**: Landing-only effects (hero glows and fret lines, gradient word, glow shadows, card gradient, outlined numerals, radii 20 and 28, landing type sizes) MUST NOT appear on any other screen (sign-in, plan, exercises, practice, terms, privacy, error pages), verified automatically. Outlined step numerals are hidden from assistive technology and the steps form an ordered list.
- **FR-014**: From 320 to 1920 px wide every section MUST reflow with no sideways scroll; at narrow widths sections stack into one column and the top-bar anchor links are hidden while the lockup and "Sign in" stay.
- **FR-015**: The page MUST meet WCAG 2.x AA: keyboard operation with visible focus, accessible names, 4.5:1 contrast, 44-point touch targets, reduced-motion respected (Constitution V).
- **FR-016**: All landing text MUST come from the text catalog (Portuguese and English entries); the page is served in Portuguese and MUST claim Portuguese only (no "Portuguese and English") until English ships. Catalog strings that name unshipped capabilities MUST be rewritten to drop them (status tag, hero paragraph, how-it-works step 1, languages fact, demo description, upload answer).
- **FR-018**: The landing page MUST follow the system light/dark preference; the band and surface-tint colors MUST be tokens with values for both themes, keeping 4.5:1 text contrast.
- **FR-017**: The language switch, link preview image, search description and the English version of the page are out of scope.

### Key Entities

- **Visitor session state**: signed in or signed out, determining which page the root address shows.
- **Demo state**: running or paused, with current timer value and beat position (1–4); purely presentational, never stored or sent to the server.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: 100% of signed-out opens of the root address show the landing page, and 100% of signed-in opens show the plan.
- **SC-002**: Every call to action on the page reaches `/sign-in` in one step.
- **SC-003**: A first-time visitor can state what the product does after reading the first screen, without scrolling or signing in.
- **SC-004**: Pressing "Pause demo" stops timer and beat within 1 second (no further change observed over the next 2 seconds), and with reduced motion requested 100% of loads begin paused.
- **SC-005**: At 320, 360, 768, 1280 and 1920 px wide no section produces sideways scrolling.
- **SC-006**: The page passes an automated accessibility check with no AA violations, and all interactive elements are reachable by keyboard.
- **SC-007**: Zero mentions of unshipped features (including English, tuner, tablature, fretboard, recorder, progress chart, gallery), testimonials, user counts or ratings in the rendered page.

## Assumptions

- Interim copy says "in Portuguese" only, resolving the open question until English ships.
- The 320–360 px layout is designed during implementation by reflowing the desktop design to a single column (see Clarifications); a designer's visual review is a pre-merge manual check, not a task.
- "Start free" and "Start with Google" both lead to `/sign-in`, which is where Google sign-in starts; they do not open the Google window directly.
- Depends on the shipped foundations/shell and sign-in screen design system work; terms (`/terms`) and privacy (`/privacy`) pages already exist for the footer.
- The demo uses fixed sample content, not the visitor's data.
