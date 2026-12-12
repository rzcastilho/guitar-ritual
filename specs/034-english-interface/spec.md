# Feature Specification: English Interface

**Feature Branch**: `feature/034-english-interface`

**Created**: 2026-12-12

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/breakdown/005-account-and-languages/001-english-interface.md (id 001, english-interface)."

## Clarifications

### Session 2026-12-12

Resolved by the clarify reviewer. "Derived" cites the source; "Default" is an assumed conventional choice.

- Q: Which languages and regional variants exist? → A (derived: `00-overview.md` § Languages, `docs/system-design/04-patterns.md` § 6): Brazilian Portuguese and US English. Exactly these two are offered at launch.
- Q: How is the browser preference read when it lists several languages or regional variants? → A (default): the browser's languages are taken in its preference order (highest weight first); the first whose primary language is Portuguese (any variant, e.g. `pt-PT` → Brazilian Portuguese) or English (any variant, e.g. `en-GB` → US English) is used. Wildcards and unsupported languages are skipped. If no supported language is listed, or no preference is sent, English is used.
- Q: Can a signed-out visitor change the language? → A (default; source: FR-18.3 places the switch only in the account menu, and the landing footer language link is a recorded scope cut in `06-screens.md`): no. Signed-out screens (landing, sign-in, terms/privacy chrome) always follow the browser preference rule. A signed-out language switch, including the landing footer link and the languages stat, stays out of scope.
- Q: What language does a new account start with? → A (default; `04-data-model.md` DM-1 makes Language a required value of the account): the language in effect on the device at first sign-in (the browser-derived language). From then on the account language is used and the browser preference is ignored while signed in.
- Q: What about accounts that already exist? → A (default): they keep their stored language, Portuguese, which is what they have been using. No migration to the browser language.
- Q: When does a language saved on one device reach another device that is already open? → A (default): on that device's next full page load or sign-in. Open pages are not pushed a change.
- Q: What does the switch look like and how does it behave? → A (default, mirroring the theme preference control of feature 011): a single-choice control in the account menu listing each supported language by its own name ("Português", "English"), current one selected. Choosing a language changes the interface immediately (one interaction once the menu is open, so at most 2 from any screen) and saves to the account in the background. If saving fails, the interface returns to the previously active language and a notice (in that language) says the change was not saved and to try again.
- Q: What exactly is preserved when the language changes? → A (default; derived from EC-9.3): no full reload that drops state. Unsaved values in any open form (exercise editor name, instructions, clips, audio, tablature and fretboard edits; plan edits) stay as typed and stay unsaved; the unsaved-changes guard still applies. A running practice session is not interrupted, reset or paused, and pending offline facts stay queued.
- Q: What happens if an interface string is missing in a language? → A (derived: `04-patterns.md` § 6.3 "a key missing in one language is a build error"): an automated check fails when any key exists in one language catalog and not in another (server and client). At runtime, as a safety net, a missing string falls back to the Portuguese text; a raw key or blank is never shown.
- Q: Which date, time and number conventions apply? → A (derived: `04-patterns.md` § 5.3 and § 6.3): US English uses month-before-day dates, a 12-hour clock with AM/PM ("Today, 2:32 PM") and a decimal point ("81.5 Hz", "0.75×"); Brazilian Portuguese uses day-before-month dates, a 24-hour clock ("Hoje, 14:32") and a decimal comma ("81,5 Hz", "0,75×"). Ordinals follow the language ("3rd" / "3ª"). Durations, tempos, media times and timers are identical in both (§ 5.3). The first day of the week does not change with the language.
- Q: Note names differ between the prompt ("C, D, E… the same in both") and `04-patterns.md` § 6.1 ("Dó, Ré, Mi in Portuguese")? → A (derived: the breakdown prompt and FR-18.5 rank above the design document; § 5.3 of the same document also shows letter names in both): note names use letter notation (C, F♯, B♭) in both languages, and interval notation (1, ♭3, ♯5) is identical. The § 6.1 bullet is corrected in `docs/system-design/04-patterns.md` by this feature.
- Q: How does the team-content fallback work? → A (derived: EC-9.2, DM-2 "template exercises have a name and instructions in each supported language"): per item. A template exercise shows its name and instructions, and a ready-made plan its title and description, in the interface language when that item has a text in it; otherwise the whole item is shown in Portuguese. Fields of one item are never mixed across languages.
- Q: In which language is team content copied into a user's account (copy of a ready-made plan, which creates the user's own exercises)? → A (default, "what you see is what you get"): in the copier's interface language at the moment of copying, with the same per-item Portuguese fallback. After the copy it is user-created content and is never re-translated.
- Q: Which text does gallery search match? → A (default): the text shown to the user, i.e. the interface-language text of each ready-made plan or its Portuguese fallback.
- Q: How is the 40% rule verified, and does it cover user content? → A (derived: NFR-6.5, `04-patterns.md` § 6.3): it covers interface strings, not user-created text (whose existing truncation rules are unchanged). An automated layout check renders every registry route with a test-only pseudo-language in which every interface string is 40% longer, at 320 and 1440 points wide, and fails on horizontal overflow, clipped interface text or overlapping elements. Buttons grow, chips wrap, segmented controls wrap to two rows.
- Q: What counts as "only new texts" for a third language? → A (default): supplying the server and client catalogs for the language plus adding its code to the single supported-languages list. An automated test adds a stub third language this way and confirms it is detected from the browser, offered in the account menu, saved to the account and used for formats, with no other code change. The stub is test-only and never shipped.
- Q: Which surfaces count as "interface strings"? → A (default; Principle V, WCAG 3.1.1): everything the product writes, including page titles, accessible names and announcements, validation and error messages, flash notices, offline/pending states, empty states and client-side messages. The document language attribute matches the active language.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Use Fretmonk in English (Priority: P1)

An English-speaking guitarist opens Fretmonk and sees every screen, message and notice in English. On a first visit the language follows the browser preference (Portuguese or English); if the browser prefers neither, English is shown. Once signed in, the language chosen for the account is used on every device.

**Why this priority**: The launch constraint requires both Portuguese and English. Without English the product cannot launch to its intended audience.

**Independent Test**: Open the product with a browser set to English, then Portuguese, then Spanish, and confirm the interface language is English, Portuguese and English respectively, with no untranslated strings on any screen.

**Acceptance Scenarios**:

1. **Given** a first-time visitor whose browser prefers Portuguese, **When** they open the product, **Then** the interface is in Portuguese.
2. **Given** a first-time visitor whose browser prefers English, **When** they open the product, **Then** the interface is in English.
3. **Given** a first-time visitor whose browser is set to Spanish, **When** they open the product, **Then** the interface is in English.
4. **Given** a signed-in user whose account language is English, **When** they sign in on a new device whose browser prefers Portuguese, **Then** the interface is in English.

---

### User Story 2 - Switch language from the account menu (Priority: P1)

A signed-in user opens the account menu, picks a language, and the interface changes immediately. The choice is saved to the account. Work in progress is not lost.

**Why this priority**: Browser detection will sometimes be wrong; users need explicit control, and it must persist across devices.

**Independent Test**: Switch from Portuguese to English in the account menu, reload, and sign in from a second device; the interface is English in both.

**Acceptance Scenarios**:

1. **Given** a user viewing the interface in Portuguese, **When** they choose English in the account menu, **Then** the interface switches to English and the choice is saved to the account.
2. **Given** the exercise editor is open with text already typed, **When** the user switches language, **Then** the typed content is preserved.
3. **Given** a saved language choice, **When** the user later opens the product on any device, **Then** the saved language is used regardless of the browser preference.

---

### User Story 3 - Localized formats, names and content (Priority: P2)

Text with plurals and inserted values reads naturally in each language ("3 of 11 exercises" / "3 exercícios de 11"). Dates, times and numbers follow the chosen language's conventions. Names of scales, chords, categories and weekdays are translated; note names (C, D, E…) and intervals (1, ♭3, 5…) are identical in both languages. Team content (template exercises and ready-made plans) appears in the interface language, while user-created content appears exactly as written.

**Why this priority**: Correct language is only credible if the details (plurals, formats, music terms, content) are also right.

**Independent Test**: In each language, review a screen with counts, dates and a team template, and confirm formats, translated names, and unchanged note names and intervals.

**Acceptance Scenarios**:

1. **Given** the interface in English or Portuguese, **When** a count is shown (including 0, 1 and many), **Then** the wording and plural form are correct for that language.
2. **Given** the interface in either language, **When** a date, time or number is shown, **Then** it follows that language's format.
3. **Given** a template exercise with no English translation, **When** an English-interface user views it, **Then** it appears in Portuguese rather than empty.
4. **Given** an English-interface user opens an exercise they wrote in Portuguese, **When** it is displayed, **Then** the text stays in Portuguese.
5. **Given** a scale or chord is shown, **When** the language changes, **Then** its name is translated while note names and interval notation stay the same.

---

### User Story 4 - Layout tolerates longer text and new languages (Priority: P3)

The interface fits text up to 40% longer than the original without truncation or overlap. A third language can be added by supplying texts only, with no behavior change.

**Why this priority**: Protects layout quality and keeps future expansion cheap.

**Independent Test**: Render every screen with strings lengthened by 40% and confirm no truncation or overlap; add a sample third language of texts only and confirm it can be selected.

**Acceptance Scenarios**:

1. **Given** any screen with all text lengthened by 40%, **When** it is displayed, **Then** no text is cut off or overlaps other elements.
2. **Given** a new language's texts are supplied, **When** it is enabled, **Then** it works with no behavior change.

---

### Edge Cases

- Browser sends several language preferences (e.g. Spanish then Portuguese): taken in preference order, the first Portuguese or English variant is used (`pt-PT` → Portuguese, `en-GB` → English); if none, or no preference is sent, English.
- Switching language while a form is open or a session is running: unsaved input stays as typed and unsaved, and a running session is not interrupted, reset or paused.
- A string missing in one language: an automated check fails the build; at runtime it falls back to the Portuguese text, never a blank or a raw key.
- Account language saved on one device while another device is open: the other device picks it up on its next full page load or sign-in.
- Saving the language fails (e.g. offline): the interface returns to the previous language and a notice says the change was not saved and to try again.
- Error messages and notices raised outside normal screens (validation, offline, failures) are translated.
- Visitor not signed in: there is no language switch; the browser preference rule applies on every signed-out screen. At first sign-in the account starts with that language.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The system MUST offer the interface in Brazilian Portuguese and US English, and only these at launch.
- **FR-002**: For signed-out visitors, the system MUST select the language from the browser preference: languages in preference order, first Portuguese or English variant wins (any `pt-*` → Portuguese, any `en-*` → English), English when none is supported or no preference is sent. Signed-out screens have no language switch.
- **FR-003**: Signed-in users MUST be able to change language from a single-choice control in the account menu that names each language in its own language ("Português", "English"); the change takes effect immediately, without a full reload, and is saved in the background. If saving fails, the interface returns to the previous language and shows a notice to try again.
- **FR-004**: The account MUST always hold a language. A new account starts with the language in effect at first sign-in; existing accounts keep Portuguese. While signed in, the account language is used on every device, overriding the browser preference; another open device picks up a change on its next full page load or sign-in.
- **FR-005**: Every interface string, including page titles, accessible names, errors, validation, notices, offline/pending and empty states, and strings with plurals and inserted values, MUST exist in both languages. An automated check MUST fail when a key exists in one language catalog but not another (server and client). At runtime a missing string falls back to Portuguese, never a blank or raw key. The document language attribute matches the active language.
- **FR-006**: Dates, times and numbers MUST follow the active language: US English uses month-before-day dates, 12-hour clock with AM/PM and decimal point ("Today, 2:32 PM", "0.75×"); Brazilian Portuguese uses day-before-month dates, 24-hour clock and decimal comma ("Hoje, 14:32", "0,75×"). Ordinals follow the language. Durations, tempos, media times and timers are identical in both. The first day of the week does not change with the language.
- **FR-007**: Names of scales, chords, categories, levels and weekdays MUST be translated; note names (letter notation: C, F♯, B♭) and interval notation (1, ♭3, ♯5) MUST be identical in both languages. `docs/system-design/04-patterns.md` § 6.1 is corrected to match.
- **FR-008**: Team content (template exercise name and instructions; ready-made plan title and description) MUST appear in the interface language when that item has a text in it; otherwise the whole item appears in Portuguese. Fields of one item are never mixed across languages. Gallery search matches the text shown to the user.
- **FR-009**: User-created content MUST be displayed exactly as written, never translated. Team content copied into a user's account (copying a ready-made plan) is copied in the copier's interface language at copy time, with the FR-008 fallback, and is user-created content from then on.
- **FR-010**: Switching language MUST NOT discard or save unsaved input (exercise editor fields, clips, audio, tablature and fretboard edits, plan edits), MUST keep the unsaved-changes guard active, and MUST NOT interrupt, reset or pause a running practice session or drop pending offline facts.
- **FR-011**: Every registry route MUST accommodate interface strings 40% longer than the source text without horizontal overflow, clipped text or overlap, at 320 and 1440 points wide, verified by an automated layout check using a test-only pseudo-language. User-created text keeps its existing truncation rules.
- **FR-012**: Adding a further language MUST require only its server and client catalogs plus its code in the single supported-languages list; detection, the account menu control, saving and formatting pick it up with no other change. An automated test proves this with a test-only stub language.

### Key Entities

- **Account language preference**: the user's interface language, stored with the account; always set (Portuguese or English), initialized at first sign-in.
- **Interface text**: each user-visible string with a version per supported language, including plural variants.
- **Team content translation**: language-specific names and descriptions of template exercises and ready-made plans, with Portuguese as the fallback.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: 100% of interface strings on every screen have both Portuguese and English versions; an audit finds zero untranslated or blank strings.
- **SC-002**: A user can switch language in at most 2 interactions from any screen, and the interface updates without losing typed content in 100% of tested cases.
- **SC-003**: For first visits, the language chosen matches the specified rule (Portuguese, English, else English) in 100% of tested browser preference cases.
- **SC-004**: With interface text lengthened by 40% (pseudo-language), zero registry routes show horizontal overflow, clipped interface text or overlap at 320 and 1440 points wide.
- **SC-005**: A saved language choice is applied on a second device in 100% of tested sign-ins.
- **SC-006**: A sample third language can be enabled by adding texts only, with zero behavior changes.

## Assumptions

- Portuguese is the existing source language and the fallback for untranslated team content.
- User-created content translation is out of scope.
- Public launch gating (constraint C-6) is a release decision outside this feature; this feature delivers the English interface it depends on.
- The text catalog from the skeleton feature and the ready-made plans gallery already exist and are extended here.
- Signed-out visitors have no language switch; they always follow the browser preference rule (FR-002). The landing footer language link stays a recorded scope cut.
- Only Portuguese (Brazil) and English (US) are supported at launch.
