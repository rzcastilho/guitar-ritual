# Feature Specification: Honest free promise on public pages

**Feature Branch**: `feature/056-honest-free-promise`

**Created**: 2026-12-27

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/breakdown/009-pro-groundwork/001-honest-free-promise.md (id 001, honest-free-promise)"

## Clarifications

### Session 2026-12-27

Sources: the breakdown brief `009-pro-groundwork/001-honest-free-promise.md` (read from the `docs/amend-for-pro` branch), the constitution (principle V bilingual catalog, VI agnostic specs, VIII design system), and the current catalog and public pages. No question met the materiality test; every item below is either derived or an assumed default.

- Q: The spec says the fact value is "$0", but the Portuguese page shows "R$ 0" today. Which value does Portuguese show? → A (derived, current catalog): The value is **unchanged in each language**: English "$0", Portuguese "R$ 0". Only the label changes.
- Q: Exact wording of the facts label? → A (brief + assumed PT default): English **"Free to start"**; Portuguese **"Gratuito para começar"**. These replace "Free, with no paid tier" / "Gratuito, sem plano pago".
- Q: Exact wording of the price FAQ answer? → A (brief + assumed default; the question "Is it really free?" / "É gratuito mesmo?" is unchanged): English **"Yes. Planning, practicing with the timer, metronome and tuner, logging tempos and copying plans are free. Optional paid features may come later."**; Portuguese **"Sim. Planejar, praticar com cronômetro, metrônomo e afinador, registrar andamentos e copiar planos é gratuito. Recursos pagos opcionais podem vir depois."** "Yes" stays because the named activities are free; the second sentence carries the honest caveat. These replace "Yes. Fretmonk is free and has no paid tier." / "Sim. O Fretmonk é gratuito e não tem plano pago."
- Q: Exact wording and placement of the terms passage? → A (brief + assumed default): one **new paragraph placed after the existing provisional body text**, inside the same article, with no new heading and no new component (the existing provisional notice and body text stay word for word). English **"Fretmonk may offer optional paid features. Nobody is charged without choosing to buy, and we tell you before a feature you already use becomes paid."**; Portuguese **"O Fretmonk pode oferecer recursos pagos opcionais. Ninguém é cobrado sem escolher comprar, e avisamos antes que um recurso que você já usa passe a ser pago."** The passage names no channel, notice period, price or date for that notice (no notification feature exists yet; final terms are open question Q-2).
- Q: Is the planned tier named "Pro" on public pages? → A (brief scope boundary, assumed default): **No.** Public pages say "optional paid features" only; the word "Pro" (as a tier name) does not appear on the landing, terms or privacy pages in either language.
- Q: Which exact "badge" and "Start free" strings must stay? → A (derived, current catalog): the hero badge **"Free · in the browser · in Portuguese and English" / "Gratuito · no navegador · em português e inglês"** and the "Start free" button **"Start free" / "Começar grátis"**, both unchanged.
- Q: Do the other free mentions on public pages need to change (hero note "No card and nothing to install…", landing page-head description "… Free.", terms page-head description "the free guitar practice planner")? → A (assumed default): **No, they stay unchanged.** None of them says there is no paid tier or that everything stays free forever, and each remains true (sign-up needs no card; the product is free to use). Search/preview text (page description, `og`/social description) is covered by the same forbidden-phrase check as visible text.
- Q: What counts as "the retired claim" for the automated check? → A (assumed default, testable): on the landing page (visible text and page-head/preview descriptions), the terms page and the privacy page, in both languages, none of these phrases appears (case-insensitive): English "no paid tier", "free forever", "forever free", "always free"; Portuguese "sem plano pago", "não tem plano pago", "gratuito para sempre", "grátis para sempre", "sempre gratuito", "sempre grátis".
- Q: What counts as "a price or way to buy" (US4, FR-005, FR-009)? → A (assumed default, testable): no currency amount other than the existing "$0" / "R$ 0" fact value, no billing period word ("per month", "/month", "por mês", "mensal", "anual", "per year"), no link or button labelled pricing/upgrade/buy/subscribe (or "preços", "assinar", "comprar" as a control), and no date tied to paid features, on the landing, terms and privacy pages.
- Q: How are existing automated checks handled? → A (assumed default): checks that pin the retired strings are updated to the new exact strings above in both languages; the changed strings (facts label, FAQ answer, terms passage) are asserted exactly in both catalogs; the facts, FAQ and terms element checks keep their current selectors. The privacy page is not edited.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Landing page stops promising "no paid tier" (Priority: P1)

A visitor opens the landing page, in English or in Portuguese, and reads the facts block and the badge. The fact keeps its value ("$0"; Portuguese "R$ 0"), but its label now reads "Free to start" (Portuguese: "Gratuito para começar") instead of "Free, with no paid tier". Nothing on the page says there is no paid tier or that everything stays free forever. The "Start free" button and the "Free · in the browser" badge stay unchanged, because they remain true.

**Why this priority**: A paid tier called Pro is planned. Every person who signs up because of "no paid tier" is told something that will stop being true. This is the claim that must change before more people join.

**Independent Test**: Open the landing page in English and in Portuguese. Read the facts block: the value is "$0" / "R$ 0" and the label is "Free to start" / "Gratuito para começar". Search the whole page text for "no paid tier", "sem plano pago" and any promise of staying free forever: none is found. The "Start free" button and the badge are still present.

**Acceptance Scenarios**:

1. **Given** a visitor on the English landing page, **When** they read the facts block, **Then** the free fact shows "$0" with the label "Free to start".
2. **Given** a visitor on the Portuguese landing page (at either its Portuguese address or with a Portuguese language preference), **When** they read the facts block, **Then** the free fact shows "R$ 0" with the label "Gratuito para começar".
3. **Given** a visitor on the landing page in either language, **When** they read all of its text, **Then** no sentence says there is no paid tier or promises that everything stays free forever.
4. **Given** a visitor on the landing page in either language, **When** they look at the call to action and the badge, **Then** the "Start free" button and the "Free · in the browser" badge are present with their existing wording.

---

### User Story 2 - The price FAQ answers honestly (Priority: P1)

A visitor opens the FAQ question about price ("Is it really free?" / "É gratuito mesmo?"). The answer says that planning, practicing with the timer, metronome and tuner, logging tempos and copying plans are free, and that optional paid features may come later. It gives no price and no date.

**Why this priority**: The FAQ is where visitors go to check the price. Today it answers "Yes. Fretmonk is free and has no paid tier." The honest answer is as important as the facts label.

**Independent Test**: Open the price question in each language. The answer names the five free things, mentions that optional paid features may come later, and contains no amount of money and no date.

**Acceptance Scenarios**:

1. **Given** a visitor who opens the price question in English, **When** the answer shows, **Then** it says that planning, practicing with the timer, metronome and tuner, logging tempos and copying plans are free, and that optional paid features may come later.
2. **Given** a visitor who opens the price question in Portuguese, **When** the answer shows, **Then** it carries the same meaning as the English one.
3. **Given** the answer in either language, **When** it is read in full, **Then** it contains no price, currency amount, billing period or date.

---

### User Story 3 - Terms of use disclose optional paid features (Priority: P2)

A visitor or signed-in user reads the terms of use, in English or at the Portuguese terms address. A short passage says that Fretmonk may offer optional paid features, that nobody is charged without choosing to buy, and that people are told before a feature they already use becomes paid. The Portuguese passage means the same as the English one.

**Why this priority**: The landing and FAQ wording promise less; the terms are where the commitment behind it is stated. It matters, but the landing page and FAQ are what new visitors read first.

**Independent Test**: Open the terms in English and in Portuguese. Each contains the passage with its three statements; the two passages say the same things. The rest of the provisional terms text is unchanged.

**Acceptance Scenarios**:

1. **Given** a reader of the English terms, **When** they read the page, **Then** a passage states that Fretmonk may offer optional paid features, that nobody is charged without choosing to buy, and that people are told before a feature they use becomes paid.
2. **Given** a reader of the Portuguese terms at their Portuguese address, **When** they read the page, **Then** the passage has the same three statements, with the same meaning.
3. **Given** a reader of the terms in either language, **When** they read the rest of the page, **Then** the existing provisional notice and text are still there.

---

### User Story 4 - No hint of prices or a way to buy (Priority: P3)

Someone looks on the public pages for prices, a pricing page or a way to buy. None exists, and no wording suggests one does.

**Why this priority**: This is a guard on scope: the honest wording must not create a promise or a path that the product cannot yet keep.

**Independent Test**: Browse the landing page, terms and privacy in both languages. No price, pricing link, "upgrade" or "buy" control, or mention of what a paid tier would contain appears.

**Acceptance Scenarios**:

1. **Given** a visitor on any public page in either language, **When** they look for a price, a pricing page or a way to buy, **Then** none is found and no text says one exists or is coming on a given date.

---

### Edge Cases

- A visitor with no language preference gets English; the English wording applies, and the Portuguese wording applies only when Portuguese is chosen, as today.
- Search-engine descriptions and preview cards must not repeat the retired "no paid tier" claim; the page-head description text is checked along with the visible text.
- The Portuguese landing page, FAQ and terms must stay free of the retired claim in any wording ("sem plano pago", "gratuito para sempre" and similar).
- Where the same free claim appears elsewhere on the public pages (hero, plans section, closing call to action), it must not contradict the new wording.
- Signed-in users who open the terms see the same passage as visitors.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The landing page's free fact MUST keep its current value ("$0" in English, "R$ 0" in Portuguese) and MUST show the label "Free to start" in English and "Gratuito para começar" in Portuguese.
- **FR-002**: No text on the landing page, terms or privacy page, in either language (visible text and page-head/preview descriptions), MAY state that there is no paid tier or that everything stays free forever; none of the forbidden phrases listed in Clarifications appears.
- **FR-003**: The "Start free" / "Começar grátis" button and the "Free · in the browser · in Portuguese and English" / "Gratuito · no navegador · em português e inglês" badge MUST stay, with their current wording in both languages.
- **FR-004**: The FAQ answer to the price question (question text unchanged) MUST read exactly as given in Clarifications in English and Portuguese: it states that planning, practicing with the timer, metronome and tuner, logging tempos and copying plans are free, and that optional paid features may come later.
- **FR-005**: The FAQ answer MUST NOT include a price, currency amount, billing period or date.
- **FR-006**: The terms of use MUST include one new paragraph, after the existing provisional body text, reading exactly as given in Clarifications in English and Portuguese: Fretmonk may offer optional paid features, nobody is charged without choosing to buy, and people are told before a feature they already use becomes paid. It names no notice channel, period, price or date.
- **FR-007**: The English and Portuguese passages on paid features MUST have the same meaning, and the Portuguese one MUST show on the Portuguese terms address.
- **FR-008**: The terms' existing provisional text and notice MUST remain; this feature adds one passage and does not write final terms.
- **FR-009**: The public pages MUST NOT offer or imply prices, a pricing page, a purchase control, or any statement about what a paid tier will contain, and MUST NOT name the planned tier ("Pro"); see Clarifications for the testable definition of a price or way to buy.
- **FR-010**: Every claim about price on the public pages, including text read by search engines and link previews, MUST agree with the new wording in both languages. The existing hero note and page-head descriptions ("No card…", "… Free.", "the free guitar practice planner") already agree and stay unchanged.

### Key Entities

- **Public price statements**: the facts label, the price FAQ answer and the terms passage, each in two languages. They are the only copy this feature changes. No data model changes.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: In both languages, 0 sentences across the landing page (visible text and page-head description) state that there is no paid tier or that Fretmonk stays free forever.
- **SC-002**: 100% of the three changed statements (facts label, price FAQ answer, terms passage) exist in both English and Portuguese, with matching meaning.
- **SC-003**: A visitor can read the answer to "is it free?" in a single place and finds the five free activities named and the mention of possible paid features, with no price or date, in under 30 seconds.
- **SC-004**: 0 prices, pricing links, buy controls or paid-tier content descriptions appear on any public page.
- **SC-005**: The "Start free" button and the "Free · in the browser" badge are present on the landing page in both languages, unchanged.

## Assumptions

- A paid tier called Pro is planned but not yet defined; its content, price and launch date belong to a later feature (013-pro-subscription), so none appear here.
- The exact English and Portuguese wording for all three changed statements is fixed in Clarifications.
- The terms and privacy pages hold provisional text (open question Q-2); this feature adds one passage and does not write final terms.
- The landing page, terms and privacy pages from the earlier waves (001-mvp skeleton, 008-design-system landing page) exist and already have English and Portuguese versions, including Portuguese addresses.
- The source brief for this feature currently lives on the `docs/amend-for-pro` branch, not on this branch; its content was read from there.
- Anything in existing automated checks that asserts the retired wording is updated with the change; checks for the facts, FAQ and terms elements keep working.
