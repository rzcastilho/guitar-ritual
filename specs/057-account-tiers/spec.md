# Feature Specification: Account tiers and one source for limits

**Feature Branch**: `feature/057-account-tiers`

**Created**: 2026-12-27

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/breakdown/009-pro-groundwork/002-account-tiers.md (id 002, account-tiers)"

## Clarifications

### Session 2026-12-27

Sources: the breakdown brief `009-pro-groundwork/002-account-tiers.md` (read from the `docs/pro-wave-breakdown` branch; it is not on this branch), `docs/feature-map-and-pro-split.md`, the constitution (principles I data safety of practice, IV privacy, V bilingual, VI agnostic specs, VII self-sufficient prompts) and the current code behavior (limits are the same for every account; the data export has an account section; the active-plan limit has an error message that states the number). The session is non-interactive, so no question was put to a person; none met the materiality test, and every item below is derived or an assumed default.

- Q: Which limits depend on the tier, and which do not? → A (brief): **Tier-dependent**: own exercises, plans, active plans, video clips per exercise, audio links per exercise, tablature variations per exercise, kept takes per exercise, weeks of history. **Same in both tiers (safety limits)**: 30 blocks a day, 16 measures per tablature, 2 minutes per take, 5 publications in 24 hours.
- Q: What are the Pro values? → A (brief, equal to today): 100 plans, 3 active plans, 20 video clips per exercise, 20 audio links per exercise, 8 tablature variations per exercise; **no limit** on exercises, on kept takes (they stay on the device) and on history.
- Q: What are the Free values, and do they apply to anyone? → A (brief): 30 own exercises, 3 plans, 1 active plan, 3 video clips per exercise, 1 tablature per exercise, 1 kept take per exercise, the last 4 weeks of history. They are **recorded but apply to nobody**. Free's audio-link count is not given: it is recorded as **0**, because backing audio is "not included" in Free.
- Q: What does "not included" mean for Free? → A (brief): a capability flag, recorded as off for Free and on for Pro, for: clip and audio speed control, adding backing audio, the speed trainer, Note Reader, and creating or editing fretboard regions, CAGED shapes and manual drawings. Viewing regions, CAGED shapes and drawings stays included in both tiers (feature map: "View only"). No screen reads these flags to lock anything yet.
- Q: Which tier does an account get? → A (brief): every existing account and every new account is on **Pro**. The tier is stored with the account; nothing in a request can change it or raise a limit.
- Q: Does any screen change? → A (brief, "nobody loses or notices anything"): **No visible change** other than the data export's account section gaining the tier. Messages that state a limit keep their wording; the number in them comes from the account's tier (3 for every account today).
- Q: Does the export format version change? → A (assumed default): the account section gains one field, `tier`, with value `"pro"` today. The document's other fields are unchanged; adding one field is backward compatible, so the export's format version is **unchanged**. The value is the stable tier name in English, in both languages' exports, like the other enumerated account fields (`theme`, `sign_in_provider`).
- Q: What happens to a limit that is "no limit"? → A (assumed default): it is recorded as an explicit "unlimited" value, never as a very large number, so a check can never refuse and a later Free value replaces it in one place.
- Q: Where is the single place, and must everything use it? → A (brief): one place answers "what may this account do?" and records every tier's values. **Every** existing check of a tier-dependent limit (create and duplicate plan, copy from the gallery, activate plan, clip and audio-link adding and truncation, tablature variations, the test-support seeding that reaches those limits) reads it; no tier-dependent number remains written anywhere else. Safety limits are also kept there but have a single value that does not vary by tier.
- Q: Limit changes after the fact, e.g. an account is above a Free value? → A (assumed default, out of scope here): not reachable, because nobody is on Free. What happens to over-limit data when someone moves to Free (data is kept, extra items become read-only) belongs to 013-pro-subscription.
- Q: How does an account's tier change in this feature? → A (brief scope boundary): **it does not.** No screen, request, team tool or setting moves an account between tiers. Tier changes by the team are operations outside this feature.

### Session 2026-12-27 (clarify review)

Reviewer pass against the brief (`docs/pro-wave-breakdown` branch, content matches the Clarifications above), the constitution 1.8.0 and the current code. No item met the materiality test (nobody is on Free, so every open choice below is invisible today and changed in one place later); all are derived or assumed defaults.

- Q: Some limits are also enforced inside the device, e.g. the tablature editor refuses a ninth variation on its own. Does that copy count as "written elsewhere"? → A (derived from FR-003 and the brief's "used by every screen and every check"): yes. Any limit the device enforces or displays MUST receive its value from the account's entitlements as delivered by the server with the screen; the device MUST NOT carry its own copy of a tier-dependent number. Safety limits enforced on the device (16 measures, 2-minute takes) are not tier-dependent and may keep a device-side value that matches the one place. Testable: changing the Pro variation value in the one place changes the editor's add-variation cut-off with no device-side edit.
- Q: Team content (exercise templates and team gallery plans pushed by the team) has no account tier of its own. Which values validate it? → A (assumed default): the **Pro** values, the widest tier, read from the same place (e.g. a template may carry up to 8 tablature variations, as today). What a later Free account receives when it copies team content above a Free value belongs to 013-pro-subscription. Testable: a team template with 8 variations is accepted; one with 9 is refused, as today.
- Q: Where is the tier decided for a check: once at sign-in, or at each check? → A (assumed default, conventional server-side authorization): from the account as stored when the request or screen is handled, never from a value carried by the client or kept from a previous sign-in. Testable: the tier a check uses equals the stored value at the time of that check.
- Q: May a tier value outside Free and Pro be stored? → A (assumed default): no. Storage accepts only the two stable names `free` and `pro`, and an account can never be without a tier after the change (existing accounts are given `pro` when the change is delivered, new accounts start with `pro`). The "unknown value → Pro" edge case is a read-side safety net only.
- Q: Team members' and moderators' accounts? → A (derived from FR-002): they are accounts like any other and are on Pro; team or moderator roles grant no tier and no limit beyond their tier.
- Q: The product has no data import. Does User Story 4 require one? → A (derived from current code): no. The paths that must not change the tier are sign-in (new and returning), profile and preference updates, and every tier-affecting action listed in User Story 4; "data import" is removed from scenario 2.
- Q: Does the refusal for clips, audio links and variations change? → A (derived from FR-010, FR-015): no. Each keeps its current wording in both languages and the moment it appears (e.g. the audio-link alert stating 20); only the source of the number moves to the one place.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Every account has a tier and keeps today's limits (Priority: P1)

Every person who uses Fretmonk, now or after they sign up, has an account tier. All accounts are on Pro, and Pro equals today's behavior: a person can have up to 100 plans, 3 active plans, 20 video clips and 20 audio links per exercise, 8 tablature variations per exercise, any number of exercises, kept takes on the device without a cap, and full history. Nothing they do is refused sooner than before, and nothing looks different.

**Why this priority**: Without a tier on the account there is nothing for the later Free tier, locks and billing to build on. Doing it with every account on Pro makes the change safe: if it works, nobody can tell it shipped.

**Independent Test**: Sign in with an account that existed before the change and one created after it. Both are on Pro. Exercise each limit (create plans up to 100, activate 3 plans, add 20 clips and 20 audio links, 8 variations): each is allowed up to its limit and refused beyond it, with the same messages as before.

**Acceptance Scenarios**:

1. **Given** an account that existed before this feature, **When** the product decides what it may do, **Then** it is on Pro.
2. **Given** a new person who signs up, **When** their account is created, **Then** it is on Pro.
3. **Given** a Pro account with 99 plans, **When** they create a plan, **Then** it succeeds; **Given** 100 plans, **When** they create another, **Then** it is refused as before.
4. **Given** a Pro account with 20 video clips on an exercise, **When** they add another, **Then** it is refused as before; the same holds for 20 audio links and for 8 tablature variations.
5. **Given** a Pro account with more than 30 exercises, **When** they create another, **Then** it succeeds, because Pro has no limit on exercises.

---

### User Story 2 - The active-plan limit message follows the account's tier (Priority: P1)

A user with 3 active plans tries to activate a fourth. It is refused with the same message as before. The number in the message (3) comes from the account's tier, not from text written into the screen, so when a tier with a different value exists the message states that tier's number.

**Why this priority**: This is the one limit whose number is shown to the person. It proves that checks and messages read the same source, which is the point of the feature.

**Independent Test**: With a Pro account holding 3 active plans, try to activate a fourth from the plan list, the plan page and a gallery plan: each refuses with the existing message stating 3. Change only the recorded active-plan value for the tier under test and the check and the message follow it together.

**Acceptance Scenarios**:

1. **Given** a Pro account with 3 active plans, **When** it tries to activate a fourth from any screen that can do so, **Then** the activation is refused and the message is the same as before, stating 3.
2. **Given** the active-plan value recorded for a tier is changed in the one place, **When** an account on that tier is refused, **Then** both the refusal threshold and the number in the message reflect the new value with no other change.

---

### User Story 3 - The data export states the account's tier (Priority: P2)

A user exports their data. The account section of the document says which tier the account is on: `"pro"`. Everything else in the export is as before.

**Why this priority**: Data-protection rights are never gated, and the tier is part of what the product holds about the account. It is a small, visible proof that the stored tier exists.

**Independent Test**: Export data from any account and read the account section: a tier field with the value `"pro"` is present, and every other field of the export is as before.

**Acceptance Scenarios**:

1. **Given** a signed-in user, **When** they export their data, **Then** the account section includes the tier "pro".
2. **Given** an export made before and one after this feature for the same account, **When** compared, **Then** the only difference outside timestamps is the added tier field.

---

### User Story 4 - A request cannot claim another tier or limit (Priority: P1)

Someone alters a request, for example in their browser, to claim another tier or a higher limit. It has no effect: the product decides from the account's stored tier only.

**Why this priority**: Limits are only worth having if they cannot be talked around. Settling that now, while every account is on Pro and the effect is invisible, means a later Free tier cannot be bypassed by editing a request.

**Independent Test**: Send each tier-affecting action (create plan, activate plan, add clip, add audio link, add variation, export) with extra fields or values naming a tier or a limit, and with a tampered tier value. The result is exactly the result without the extra data, and the stored tier is unchanged.

**Acceptance Scenarios**:

1. **Given** a request to a tier-affecting action that includes a tier name or a limit value, **When** the product handles it, **Then** it decides from the stored account tier and ignores the claim.
2. **Given** a request that tries to set the account's tier (profile or preference updates, sign-in as a new or returning person), **When** it is handled, **Then** the stored tier is unchanged.

---

### User Story 5 - Free values are recorded and ready, applying to nobody (Priority: P2)

The Free tier's values and its list of not-included capabilities are recorded in the same place as Pro's, so the team can read the whole split in one place and change a number in one edit. No account is on Free, so no one sees any effect.

**Why this priority**: It is the groundwork for 013-pro-subscription, but it has no user-facing effect, so it ranks after the behavior people can observe.

**Independent Test**: Read the single place: it lists Free's 30 exercises, 3 plans, 1 active plan, 3 clips, 1 tablature, 1 kept take, 4 weeks of history, and the five not-included capability groups, beside Pro's values. Change one Free number there and an automated check that evaluates Free reads the new number; no other file changes.

**Acceptance Scenarios**:

1. **Given** the recorded values, **When** a check asks what a Free account may do, **Then** it answers with the Free values listed in Clarifications.
2. **Given** the same single place, **When** a check asks what a Pro account may do, **Then** it answers with today's limits and all capabilities included.
3. **Given** any account, **When** the product evaluates a safety limit (30 blocks a day, 16 measures, 2 minutes per take, 5 publications in 24 hours), **Then** the value is the same whichever tier the account is on.
4. **Given** every real account is on Pro, **When** anyone uses the product, **Then** no Free value or not-included capability changes what they can do.

---

### Edge Cases

- An account with no tier recorded (data from before the change): it MUST be treated as Pro and then carry Pro stored explicitly, never as "no limits" or as Free.
- A tier value the product does not recognize, if one ever reached an account: the account is treated as Pro, because Free applies to nobody in this feature. An unknown value is a defect to report, never a way to lock or unlock features.
- A "no limit" Pro value (exercises, takes, history) never refuses and never appears in a message as a number.
- Practice never stalls (constitution I): resolving the tier or a limit never blocks, delays or fails a practice session or its offline queue; practice-time features keep working if the tier cannot be read, using Pro.
- An existing over-the-limit state can't arise: every limit's Pro value equals today's, so no existing data is above its limit.
- Limits applied while data is loaded or shown, such as the 20 clips or 20 audio links read for an exercise, use the account's tier values, the same as the checks that add them.
- A team template or a copied gallery plan is subject to the copying account's limits, as today (a copy refused at 100 plans stays refused).
- Two requests at once that would take an account over a limit (for example two activations at the same moment) still end within the limit, as today.
- Deleting the account removes the stored tier with it; it adds nothing to the data kept about people who copied plans.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Every account MUST have exactly one tier, either Free or Pro, stored with the account.
- **FR-002**: Every existing account MUST be on Pro after this feature is delivered, and every account created afterwards, by any sign-in, MUST start on Pro.
- **FR-003**: The product MUST have one place that answers "what may this account do?" for the account's tier: its numeric limits and its capabilities. Every check and every screen that depends on a tier-dependent limit or capability MUST read it; no tier-dependent number or capability list may be written anywhere else.
- **FR-004**: For Pro, the tier-dependent limits MUST equal today's behavior: 100 plans, 3 active plans, 20 video clips per exercise, 20 audio links per exercise, 8 tablature variations per exercise, and no limit on exercises, kept takes or history. All capabilities MUST be included.
- **FR-005**: For Free, the same place MUST record 30 own exercises, 3 plans, 1 active plan, 3 video clips per exercise, 0 audio links per exercise, 1 tablature per exercise, 1 kept take per exercise and 4 weeks of history; and MUST mark as not included: clip and audio speed control, adding backing audio, the speed trainer, Note Reader, and creating or editing fretboard regions, CAGED shapes and manual drawings. Viewing regions, CAGED shapes and drawings MUST stay included.
- **FR-006**: The Free values MUST apply to nobody in this feature: no account is on Free, and no screen reads a not-included capability to lock, hide or change anything.
- **FR-007**: Safety limits (30 blocks a day, 16 measures per tablature, 2 minutes per take, 5 publications in 24 hours) MUST be the same in both tiers and MUST NOT vary with the account.
- **FR-008**: Changing a tier-dependent value, such as a Free number or the Pro active-plan limit, MUST require a change in exactly one place.
- **FR-009**: When an account tries to activate more plans than its tier allows, the refusal MUST use the same message as before, and the number it states MUST come from the account's tier. This holds on every screen that can activate a plan.
- **FR-010**: Every other existing limit message MUST keep its current wording in both languages, with any number in it coming from the account's tier.
- **FR-011**: The account section of the user's data export MUST state the account's tier by its stable name (`"pro"` for every account today), without otherwise changing the export.
- **FR-012**: The tier and the limits MUST be decided only from the stored account. A request, form value, header, cookie, query or local-device value that names a tier or a limit MUST have no effect, and no request path available to a user may change an account's tier.
- **FR-013**: No screen, request or tool delivered by this feature MUST move an account between tiers, show a lock or an upgrade message, take payment, or describe Pro or Free to a person.
- **FR-014**: Resolving an account's limits MUST NOT block or slow a practice session, the timer, the metronome, the tuner or the offline queue; if the tier is unavailable at that moment, the product MUST fall back to Pro rather than refuse an action that is allowed today.
- **FR-015**: Existing behavior MUST be unchanged for every account: no refusal that did not exist before, no hidden or disabled control, no change in any number a person sees other than the tier in the export.
- **FR-016**: Any tier-dependent limit that the device enforces or displays (such as the tablature editor's variation cut-off) MUST take its value from the account's entitlements delivered by the server with the screen; the device MUST NOT hold its own copy of a tier-dependent number.
- **FR-017**: Team content (exercise templates and team gallery plans) MUST be validated against the Pro values read from the one place, so what the team can publish is unchanged.
- **FR-018**: The stored tier MUST be one of the stable names `free` or `pro`; no account may be left without a tier, and the tier a check uses MUST be the stored value at the time of that check. Team and moderator roles MUST NOT change an account's tier or limits.

### Key Entities

- **Account tier**: the tier an account is on, Free or Pro, stored by its stable name (`free`, `pro`). One per account, never empty, stored with the account, set to Pro for all accounts at this point, changed only by later features.
- **Tier entitlements**: for each tier, the numeric limits (plans, active plans, own exercises, video clips, audio links and tablature variations per exercise, kept takes per exercise, weeks of history, each a number or "unlimited") and the capabilities that are included or not. Recorded in one place; read by checks and screens.
- **Safety limits**: limits that protect the product and are the same in both tiers (blocks a day, measures per tablature, take length, publications in 24 hours).

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: 100% of existing accounts and 100% of accounts created afterwards are on Pro; 0 accounts are on Free.
- **SC-002**: Every limit refuses at exactly the same count as before (100 plans, 3 active plans, 20 clips, 20 audio links, 8 variations), and none appears on Pro for exercises, kept takes or history; 0 new refusals for any user.
- **SC-003**: The active-plan refusal message is word for word what it was, in both languages, on every screen where it can appear, with its number following the tier's value.
- **SC-004**: Changing any single tier-dependent number takes a change in exactly 1 place, and 0 tier-dependent numbers remain written elsewhere in the product.
- **SC-005**: 100% of exports from any account state the tier "pro" in the account section, and the rest of the export is identical to before.
- **SC-006**: 0 attempts to claim another tier or a higher limit through a request change any result or the stored tier, across every tier-affecting action.
- **SC-007**: The Free values and not-included capabilities listed in this spec are all readable from the one place, so the Free/Pro split can be reviewed on a single screen of text.
- **SC-008**: A person using Fretmonk before and after the change sees no difference in any screen, message or number, other than the tier in their data export.

## Assumptions

- The Free values are starting points to test, and 009-pro-groundwork/003 supplies the evidence; changing one must need a change in one place only (open question carried from the brief).
- Free's audio-link count is 0, derived from "adding backing audio" being not included in Free; the brief gives no other number.
- The tier names are Free and Pro; their stable, language-neutral names appear in the export as "free" and "pro".
- The user-facing wording for tiers, locks and upgrades does not exist yet and is written in 013-pro-subscription; nothing here adds text for people to read.
- "Takes kept on the device" and "history" are limits the product records for the later tiers; their enforcement for Free does not exist and is not built here. Pro's "no limit" matches today.
- 009-pro-groundwork/001 (honest free promise) is delivered; the public pages say optional paid features may come later and this feature does not change them.
- The breakdown brief for this feature lives on the `docs/pro-wave-breakdown` branch, not on this branch; its content was read from there.
- Moving accounts between tiers, locks, upgrade prompts, downgrade handling, prices and billing belong to 013-pro-subscription; measuring feature use belongs to 009-pro-groundwork/003.
