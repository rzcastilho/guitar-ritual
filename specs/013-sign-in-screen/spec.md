# Feature Specification: Sign-in Screen

**Feature Branch**: `feature/013-sign-in-screen`

**Created**: 2026-12-09

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/breakdown/008-design-system/004-sign-in-screen.md (id 004, sign-in-screen)."

## Clarifications

### Session 2026-12-09

Sources: breakdown prompt (B), design system `03-domain-components.md` §19 (D), `02-components.md` §8 Notices and §1 Button (N), `05-brand.md` §1 (W), `04-patterns.md` §5 (C), catalog `strings.*.json` (S), existing product behavior (E), constitution (K). Items marked *default* were not settled by a source.

- Q: What does the screen contain? → A: A top bar with the brand only (no navigation, no account or theme controls). Below it, vertically centered content up to the narrow container width in two columns: the introduction column and the sign-in card. *(B, D)*
- Q: What is in the introduction column? → A: The large headline, a supporting paragraph, and a list of exactly three items, each with an accent-colored icon, a bold title and one sentence. Copy comes from the catalog ("login.tagline", "login.intro", "login.feature.*"). *(B, D, S)*
- Q: What is in the sign-in card? → A: Up to 440 wide, 32 padding: optional notice, heading "Sign in", a short explanation, the light Google button, a privacy note, and, below a divider, the links to the terms of use and the privacy policy. *(B, D)*
- Q: Which notices exist, and when? → A: Three, at most one at a time, at the top of the card. Informational: the user arrived from a restricted address ("login.restricted"). Neutral with a circled-info icon: sign-in was cancelled. Error with a warning triangle: sign-in failed. Cancelled and failed each begin with a short bold phrase naming the situation, then what to do. *(B, N, S)*
- Q: How are notices announced? → A: The error notice immediately (assertive); informational and neutral notices politely. *(B)*
- Q: What happens to the existing "blocked" notice (pop-up blocked, shown by the sign-in script)? → A: It is kept and uses the informational notice style with the same announce rule (polite). It is not a new state. *(E; default)*
- Q: How does the Google button behave? → A: It follows Google's brand guidelines (light theme button, Google "G" mark, not recolored or reworded beyond the catalog's approved strings). After a cancelled or failed attempt it stays usable; after a failure its label may read "Try again with Google". The visual treatment of the button is the same in the dark and light themes. *(B, D, S, E; default for theme)*
- Q: Which pages adopt the foundations? → A: The terms, privacy, offline and error pages use the same shell, tokens and type as the rest of the product, so no page keeps the old look. Their content is unchanged. *(B)*
- Q: Which language? → A: Portuguese is the interface language in this wave, from the design catalog. English strings are kept in step in the catalog under the same keys so wave 005 only switches language. No exclamation marks anywhere. *(B, C)*
- Q: Return after sign-in? → A: Unchanged behavior: a signed-out user opening a restricted address sees the restricted notice, and after signing in returns to that address. *(B, E)*
- Q: Narrow windows? → A: Below the columns' breakpoint they stack with the introduction first and the card second; at 360 wide the headline uses the phone size. No horizontal scrolling. *(B, D)*
- Q: Public landing page? → A: Out of scope; belongs to 008-design-system/008-landing-page. *(B)*
- Q: Is the wordmark the same on every public page? → A: Yes, the brand in the top bar uses the same wordmark as in the product shell. *(W)*

### Session 2026-12-09 (clarify review)

Additional sources: `04-patterns.md` §1.2 and §1.4 (P), `01-foundations.md` §2.2 (F), `06-screens.md` §3 (X), current sign-in templates and script (E).

- Q: When exactly do the two columns stack? → A: There is no fixed breakpoint *(P §1.2)*. The introduction column has a base width of 380 and the card a base width of 360 (growing to at most 440), separated by a 24 gap; both grow. They sit side by side while 380 + 24 + 360 fits inside the content area and wrap to one column, introduction first, when it does not. At 360 and 320 wide they are always stacked; at 1440 wide they are always side by side. *(P, D)*
- Q: What sizes does the screen use? → A: Headline `font.size.hero` (44, display 700, line height 1.1); paragraph 17 in secondary text; list icons 22 in the accent color, item title weight 600, item sentence in secondary text; card heading 26 (`font.size.title`); privacy note 13; card padding 32; content no wider than `size.container-narrow` (1120). *(D, F)*
- Q: What is the headline's "phone size"? → A: *Default.* 28 (display 700, line height 1.1) when the window is narrower than 640; 44 otherwise. 28 is the size the brand guide proposes for the sign-in wordmark on a phone *(W §1.1)*, so the headline and brand scale together; 640 is the conventional small-screen threshold. Testable: at 360 wide the headline's computed size is 28; at 1440 it is 44.
- Q: The catalog has no titles for the "plan" and "progress" list items. What do they say? → A: *Default.* They reuse the navigation labels: "Plano"/"Plan" and "Progresso"/"Progress", alongside the catalog's "Prática"/"Practice". They are added to the catalog in both languages as `login.feature.plan.title` and `login.feature.progress.title`. *(S: `nav.plan`, `nav.progress`)*
- Q: Which copy does each element use? → A: The design catalog keys, in Portuguese on screen: headline `login.tagline`, paragraph `login.intro`, items `login.feature.{plan,practice,progress}.{title,text}`, heading `login.title` ("Entrar"), explanation `login.explain`, button `login.withGoogle` ("Entrar com Google") and, after a cancelled or failed attempt, `login.retryWithGoogle`, privacy note `login.dataUse`, footer line `login.agreement` with `login.terms` and `login.privacy` as the two links, notices `login.restricted`, `login.cancelled.{title,text}`, `login.failed.{title,text}`. Existing interface strings for these elements are replaced by the catalog text; the English versions are stored alongside. *(S)*
- Q: The restricted notice has a single catalog string, but every notice starts with a bold phrase. How? → A: *Default.* The first sentence of `login.restricted` is the bold phrase ("Esta área é só para quem está conectado." / "This area is for signed-in users only.") and the second sentence follows in regular weight. The copy is unchanged; it is split into a title key and a text key in both languages. The blocked notice likewise uses its existing title and body strings. So all four notices start with a weight-600 phrase. *(N §8, S)*
- Q: What exactly does the failed notice say? → A: Title "Não foi possível entrar." / "We couldn't sign you in.", followed by "O Google não confirmou o seu acesso desta vez. Verifique a conexão e tente de novo em instantes." / "Google didn't confirm your access this time. Check your connection and try again in a moment." *(S; the breakdown's quote is a shortened form of this)*
- Q: How is "announced immediately/politely" made verifiable? → A: The error notice is in an assertive live region (alert role); the informational, neutral and blocked notices are in a polite live region (status role). The two regions are separate, so showing the error never goes through the polite region. *(B, N §8)*
- Q: What does each notice look like? → A: Strip at the top of the card, padding 12 × 14, medium radius, page background, text 14. Informational (restricted, blocked): accent border, no icon. Neutral (cancelled): emphasized neutral border, circled-info icon in secondary text. Error (failed): danger border, warning-triangle icon in danger text. Icons are decorative (hidden from assistive technology); the notice type is also carried by the bold phrase, so it does not depend on color alone. *(N §8, K Principle V)*
- Q: What happens to a notice when a new attempt starts? → A: Pressing the Google button clears whatever notice is shown (restricted, cancelled, failed or blocked) while the Google window is open. The attempt's outcome then shows its own notice. The restricted notice does not come back after a cancelled or failed attempt; the return address is still kept. *(E)*
- Q: Which state does the blocked notice use? → A: Shown when the Google window cannot be opened. Informational style, polite, with its existing title and body strings, which must exist in both languages and contain no exclamation marks. The button label stays "Entrar com Google". *(E; default for style)*
- Q: Which pages count as "the terms, privacy, offline and error pages"? → A: The terms page, the privacy page, the offline page, the not-found (404) and server-error (500) pages, and the short page shown inside the Google sign-in window while the outcome is reported. Together with the sign-in screen, that makes the "five pages" in the success criteria plus the sign-in window page. Their content and routes are unchanged. *(B, E; default for including the sign-in window page, since "no page keeps the old look")*
- Q: Which theme does the signed-out screen use? → A: The same theme resolution the public pages already use (the system theme when there is no signed-in account). The top bar has no theme control. *(B: brand only; E)*
- Q: How is the Google button styled in both themes? → A: Light variant: white surface, a 1 neutral-gray border, the multicolor Google "G" at 20, label in the catalog text. It looks the same in dark and light themes, is full width in the card, at least 44 tall, and has a visible focus ring. *(B, D, K Principle V)*
- Q: How are the human-judgment success criteria verified? → A: SC-001 is a post-release product outcome, not a merge gate. SC-005's visual comparison happens at PR review. Neither becomes a task (constitution, Development Workflow). The automated equivalents are SC-004, SC-006, SC-007 and SC-008.
- Q: Any material decision left for a human? → A: None. Every open point is presentation or copy that the design system settles or that has a conventional default; the data model and sign-in contract are unchanged.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Understand the product and sign in (Priority: P1)

A guitarist who has never seen the product opens the sign-in address. In a few seconds they read what it does from the headline, paragraph and three items, see that signing in is safe from the privacy note and the links to terms and privacy, and press the Google button to sign in.

**Why this priority**: it is the front door; every other feature is unreachable without it, and first impressions decide whether a guitarist continues.

**Independent Test**: open the sign-in address signed out; verify the brand-only top bar, the two columns, the three list items, the card contents in order, and that completing Google sign-in leads to the product.

**Acceptance Scenarios**:

1. **Given** a signed-out user, **When** they open the sign-in screen, **Then** they see a top bar with only the brand, an introduction column (headline, paragraph, three items each with icon, title and sentence) and a card (heading "Sign in", explanation, Google button, privacy note, divider, terms and privacy links).
2. **Given** the screen is displayed, **Then** no notice is shown unless one of the three states applies.
3. **Given** the user presses the Google button and completes sign-in, **Then** they are signed in and taken to the product as before.
4. **Given** the user follows the terms or privacy link, **Then** the matching page opens in the same foundations and the user can return to sign-in.
5. **Given** a signed-in user opens the sign-in address, **Then** existing behavior is kept (they are taken to the product).

---

### User Story 2 - Return to where I was after signing in (Priority: P1)

A signed-out guitarist opens the practice address (for example from a bookmark). The sign-in screen shows an informational notice that sign-in is needed to continue; after signing in they land on the practice screen, not on a generic start.

**Why this priority**: it preserves the guitarist's intent; losing the destination makes people abandon the session they came to practice.

**Independent Test**: signed out, open the practice address; verify the restricted notice; sign in; verify arrival at the practice screen.

**Acceptance Scenarios**:

1. **Given** a signed-out user opens the practice address, **When** the sign-in screen appears, **Then** the informational restricted notice is shown at the top of the card and announced politely.
2. **Given** the restricted notice is shown, **When** the user signs in, **Then** they arrive at the practice screen.
3. **Given** the user opens the sign-in address directly, **Then** the restricted notice is not shown.

---

### User Story 3 - Recover from a cancelled or failed sign-in (Priority: P2)

When the guitarist closes the Google window, a neutral notice with a circled-info icon says sign-in was cancelled and that they can try again. When sign-in fails, an error notice with a warning triangle says "We couldn't sign you in." followed by "Google didn't confirm your access this time. Check your connection and try again in a moment." (shown in Portuguese from the catalog). In both cases the Google button still works.

**Why this priority**: every sign-in problem must say what happened and what to do, without codes; but it applies only to the minority of attempts.

**Independent Test**: cancel at Google and verify the neutral notice and a working button; force a failure and verify the error notice, its immediate announcement and a working button.

**Acceptance Scenarios**:

1. **Given** the user cancels at Google, **When** the screen updates, **Then** a neutral notice with a circled-info icon is shown, starting with a short bold phrase, and is announced politely; the Google button still starts a new attempt.
2. **Given** sign-in fails, **When** the screen updates, **Then** an error notice with a warning triangle is shown, starting with a short bold phrase, followed by what to do, and is announced immediately; the Google button still starts a new attempt.
3. **Given** a notice is shown, **When** the user presses the Google button and the Google window opens, **Then** the notice is cleared; the attempt's outcome then shows its own notice; two notices are never shown together.
4. **Given** the Google window cannot be opened (blocked), **When** the user presses the button, **Then** the blocked notice is shown in the informational style, announced politely.
5. **Given** any notice, **Then** its text contains no exclamation marks and no error codes.
6. **Given** a cancelled or failed attempt, **Then** the button label reads "Tentar de novo com Google".

---

### User Story 4 - Use the screen on a phone (Priority: P2)

On a window 360 wide, the columns stack with the introduction first and the card second, the headline uses the phone size, and nothing needs horizontal scrolling.

**Why this priority**: many guitarists open practice links on a phone propped on a stand.

**Independent Test**: load the screen at 360 wide; verify stacking order, headline size and absence of horizontal overflow.

**Acceptance Scenarios**:

1. **Given** a 360-wide window, **Then** the two columns stack with the card second.
2. **Given** a 360-wide window, **Then** the headline is 28 and the Google button spans the card's width and is at least 44 tall.
3. **Given** a 1440-wide window, **Then** the headline is 44, the two columns are side by side, and the content stays centered and no wider than 1120.
4. **Given** a 320-wide window, **Then** there is no horizontal page scrolling.

---

### User Story 5 - No page keeps the old look (Priority: P3)

The terms, privacy, offline, not-found and server-error pages, and the page inside the Google sign-in window, show the same top bar, tokens, type and surfaces as the rest of the product, in both themes.

**Why this priority**: consistency polish; it carries no new behavior but removes the last pages from the previous look.

**Independent Test**: open each of the four pages in dark and light themes and compare surface, text and link styling with the sign-in screen.

**Acceptance Scenarios**:

1. **Given** any of the terms, privacy, offline, not-found, server-error or sign-in window pages, **Then** it uses the design foundations (tokens, fonts, spacing) with no leftover old-look styles.
2. **Given** the user's theme preference or the system theme, **Then** these pages follow it as the rest of the product does.

### Edge Cases

- The Google script is blocked or unavailable: the screen still renders fully; pressing the button shows the existing "blocked" message in the informational style, and no half-initialized button is shown.
- The user arrives from a restricted address and also has a cancelled/failed outcome: only the outcome notice is shown, since it is the more recent event.
- A very long return address: it is never displayed; only the notice is.
- Windows between 360 and the width where the columns fit side by side (380 + 24 + 360 plus page margins), and very wide windows up to 1920: layout stays centered with no overflow.
- A notice was rendered when the page loaded (for example `?outcome=failed` after the Google window opened as a tab): it is shown in its live region with the right style; immediate announcement on load is not guaranteed by assistive technology and is not required.
- Reduced motion, keyboard-only use and screen readers: all controls reachable by keyboard with a visible focus ring; notices announced as specified; icons decorative.
- Text zoom to 200%: card and columns reflow without clipped text.
- Offline when opening the screen: the offline banner and page behave as in the system-states feature; the screen does not break.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The sign-in screen MUST show a top bar containing only the brand wordmark.
- **FR-002**: The content MUST be vertically centered and no wider than the narrow container (1120), arranged in two columns (introduction with base width 380, card with base width 360 up to 440, gap 24, both growing). The columns MUST sit side by side when they fit and wrap to one column, introduction first and card second, when they do not, with no fixed breakpoint.
- **FR-003**: The introduction column MUST contain the headline (44, display 700), a supporting paragraph (17, secondary text) and exactly three items (plan, practice, progress), each with a decorative 22 icon in the accent color, a weight-600 title and one sentence in secondary text.
- **FR-004**: The sign-in card MUST be at most 440 wide with padding 32 and contain, in order: optional notice, heading "Entrar" (26), short explanation, the Google button, a privacy note (13), a divider, and the agreement line with links to the terms of use and the privacy policy.
- **FR-005**: The Google button MUST be the light variant following Google's brand guidelines (white surface, neutral border, multicolor "G"), identical in both themes, full card width, at least 44 tall, and MUST remain usable after a cancelled or failed attempt, when its label MUST read "Tentar de novo com Google".
- **FR-006**: The card MUST show at most one notice at a time: informational (accent border, no icon) when the user arrived from a restricted address or the Google window was blocked; neutral with a circled-info icon when sign-in was cancelled; error with a warning triangle when sign-in failed. Pressing the Google button MUST clear any shown notice while the Google window is open.
- **FR-007**: Every notice (restricted, blocked, cancelled, failed) MUST start with a short weight-600 phrase naming the situation, followed by what to do, with no codes; the restricted notice's phrase is the first sentence of the catalog's `login.restricted`.
- **FR-008**: The error notice MUST be in an assertive live region (alert role); informational, blocked and neutral notices MUST be in a separate polite live region (status role).
- **FR-009**: A signed-out user opening a restricted address MUST see the restricted notice and, after signing in, MUST return to that address (practice screen in the reference scenario).
- **FR-010**: Cancelling at Google MUST show the neutral notice and leave the Google button working.
- **FR-011**: At 360 wide the columns MUST stack with the card second; below 640 wide the headline MUST be 28 (44 otherwise); from 320 to 1920 wide there MUST be no horizontal page scrolling.
- **FR-012**: The terms, privacy, offline, not-found, server-error and sign-in window pages MUST adopt the same foundations (shell, tokens, type, themes) as the rest of the product, with their content and addresses unchanged.
- **FR-013**: All visible text MUST come from the design catalog keys listed in Clarifications, shown in Portuguese, in the product voice (direct, one musician to another), with no exclamation marks; matching English strings MUST exist under the same keys so switching language requires no new copy.
- **FR-014**: The screen MUST be fully usable by keyboard with visible focus, text and icons MUST meet contrast requirements in both themes, and decorative icons MUST be hidden from assistive technology.
- **FR-015**: The screen MUST NOT include the public landing page content, and MUST keep existing sign-in, session and return-address behavior unchanged.

### Key Entities

- **Sign-in outcome**: the result of the latest attempt as seen by the screen: none, waiting, cancelled, failed or blocked; determines which notice is shown and the button label.
- **Return address**: the restricted address the user originally asked for; determines whether the restricted notice shows and where they land after sign-in.
- **Catalog string**: a keyed copy entry with Portuguese and English versions kept in step.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A first-time visitor can state what the product does and find the Google button within 10 seconds of the screen appearing, in usability checks with at least 5 guitarists (post-release product outcome; not a merge gate or task).
- **SC-002**: A signed-out user following a practice link reaches the practice screen after signing in in 100% of attempts.
- **SC-003**: After a cancelled or failed attempt, 100% of users see exactly one notice naming the situation and can start a new attempt without reloading.
- **SC-004**: At 320, 360 and 1440 wide there is no horizontal scrolling and all content and the button remain reachable, verified automatically on the sign-in, terms, privacy, offline, not-found and server-error pages.
- **SC-005**: Zero pages in the product retain the old look: the pages in FR-012 and the sign-in screen pass a side-by-side visual review against the design in both themes at PR review (human check; not a task).
- **SC-006**: 100% of strings on the screen exist in both Portuguese and English in the catalog, and none contain exclamation marks.
- **SC-007**: Automated accessibility checks report no critical violations on the sign-in, terms, privacy, offline, not-found and server-error pages in both themes.
- **SC-008**: Automated checks confirm: three intro items; card children in the FR-004 order; exactly one notice per state (none, restricted, cancelled, failed, blocked) with the alert role only for the failed notice; headline size 28 at 360 and 44 at 1440; and no legacy old-look style classes on any page in FR-012.

## Assumptions

- The foundations, shell, themes and system states from waves 001–003 of the design system are already in place and are reused.
- Sign-in with Google, session handling and return-address handling already work and are not changed; this feature changes presentation, copy and announcements.
- Google is the only provider for now; the card's explanation says so.
- The Google "G" symbol shown in the design is a placeholder; the real brand-guideline mark is used.
- Portuguese is the only interface language shown in this wave; English strings are catalog-only.
- The public landing page is delivered by 008-design-system/008-landing-page and is out of scope.
