# Feature Specification: Light Theme and Theme Preference

**Feature Branch**: `feature/011-theme-preference`

**Created**: 2026-12-08

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/breakdown/008-design-system/002-theme-preference.md (id 002, theme-preference)."

## Clarifications

### Session 2026-12-08 (clarify reviewer)

Derived from sources:

- Q: Which light values, and how is a theme applied? → A: The light values are the ones in `docs/system-design/01-foundations.md` § 8.2 (also `tokens.light.json`), under the same token names as dark. Dark is the base. Light applies when the root element is explicitly marked light, or when the system asks for light and the root carries no explicit theme. Components never branch on the theme; they read tokens. (Source: 01 § 8.1.)
- Q: What counts as "the single-selection rule" for this control? → A: Selected = `bg.selected` background + `accent.default` border; not selected = transparent background + `border.control` border. In light, "one step" from the container is darker. (Source: 02 § 2, 01 § 8.4.)
- Q: What exactly is the "Not saved" indicator? → A: The product save indicator (04 § 3.1). It has three states. "Saving…" shows a spinner in `text.secondary`. "Saved" shows a check in `text.success` and stays 3 s. "Not saved. Your changes are still on screen." shows a warning in `text.danger` with an outline danger "Try again" button; it is announced immediately and stays until a save succeeds. "Saving" and "Saved" are announced politely. The indicator sits as a line of 14 directly below the theme control, inside the account menu panel. (Source: 04 § 3.1; catalog key `state.notSaved`.)
- Q: Which contrast limits apply in light? → A: These come from 01 § 8.3. Text must reach 4.5:1. `border.control` must reach 3:1 against its adjacent surface; it is 3.0 on `bg.selected` and higher elsewhere. `text.tertiary`, `text.success` and accent-as-text are forbidden on `bg.selected-on-raised`; use `text.primary` or `text.secondary` there instead. `status.recording` used as text is likewise forbidden on `bg.selected` (4.1:1) and `bg.selected-on-raised`.
- Q: Which category colors? → A: The light values in 01 § 8.2: warm-up `#b35c00`, technique `#4f52c9`, theory `#008573`, repertoire `#c2255c`, improvisation `#006fa3`, ear training `#6f6800`. A data color always comes with its text name (01 § 1.7 rule).
- Q: Is placement in the account menu confirmed? → A: Yes. The breakdown prompt places the control in the account menu panel, and the design leaves placement open (01 § 8.1, README "What is still open"). This spec adopts that placement as decided. The PR review is the confirmation point (constitution: merge is the acceptance gate). The first review of real light screens also happens at that PR review.

Assumed defaults (conventional, constitution-consistent):

- Q: What does the control look like? → A: It is a rectangular segmented control (02 § 2.3): track on `bg.page`, items at least 44 high. The selected item follows the single-selection rule. It sits under a visible label "Theme" (catalog key `account.theme.label`, with its Portuguese equivalent in the catalog) placed above it, inside the account menu panel, before the actions. The visible item labels are "System", "Dark", "Light" (Portuguese equivalents from the catalog). The short "System" label is used because "Follow the system" does not fit three items in the 280-point panel at 320-point screen width. The whole control must fit the panel width without wrapping or truncating in both languages. It picks a value and does not switch a panel, so the control is a labeled group and each item is a button reporting pressed / not pressed. Exactly one item is pressed. Tab reaches each item, and Enter or Space selects it.
- Q: What is announced when the theme changes? → A: A polite announcement of the new theme: "Theme: dark", "Theme: light", or "Theme: follows the system" (PT equivalents from the catalog). The save indicator states are announced separately, as described above.
- Q: When is the theme stored and when is it applied? → A: The new theme is applied on the device immediately on selection, before and independent of the server save. The save is then sent. If the user changes again while a save is pending, the last selection wins: it is what is shown and what ends up stored.
- Q: What does "for the visit" mean when a save fails? → A: The unsaved choice stays applied across in-app navigation for as long as the page is not fully reloaded. A full reload or a new sign-in renders the last successfully stored preference. "Try again" re-sends the currently selected value. "Not saved" also shows when the device is offline or the connection to the server is lost at the time of choosing.
- Q: Is the theme switch animated? → A: No. Switching theme is instant for everyone, with no color transition on any element. This also satisfies reduced motion and avoids frames that mix both themes.
- Q: Which pages follow the system, and which use the account preference? → A: Any page rendered for a signed-in user applies that user's stored preference. This includes terms and privacy when the user is signed in. Pages rendered without a signed-in user follow the system: sign-in, terms, privacy, the landing page when it exists, and the "not found" and "server error" pages. The offline fallback page is cached on the device with no account available, so it always follows the system.
- Q: What is the storage shape? → A: One account-level value with exactly three allowed values (system, dark, light), defaulting to system for existing and new accounts. No history is kept.
- Q: How does another open browser learn of a change? → A: On its next full page load or sign-in. There is no live push to other open sessions.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Follow the system theme (Priority: P1)

A guitarist whose device is set to light opens the product with the preference "Follow the system" (the default). Every screen renders in the light theme. If the system switches to dark while the product is open, the product switches too, without a reload.

**Why this priority**: Delivers the light theme itself and the default behavior for everyone; without it the other stories have nothing to choose between.

**Independent Test**: Set the system appearance to light, open any screen, confirm it is light; switch the system to dark and confirm the screen turns dark with no reload.

**Acceptance Scenarios**:

1. **Given** a signed-in user with preference "Follow the system" and a system asking for light, **When** they open any screen, **Then** the screen renders in the light theme.
2. **Given** the same user with the product open, **When** the system switches to dark, **Then** the product switches to dark without a reload, and back again when the system returns to light.
3. **Given** a user who has never chosen a theme, **When** they sign in, **Then** their preference is "Follow the system".

---

### User Story 2 - Choose a theme in the account menu (Priority: P1)

A signed-in user opens the account menu panel and picks one of three options: "Follow the system", "Dark" or "Light". The choice applies at once, is announced politely to assistive technology, and is stored on the account so it is the same on any device or browser they sign in on.

**Why this priority**: This is the user-facing control and the account-level persistence.

**Independent Test**: Pick "Dark" while the system is light, confirm the change is immediate and announced, then sign in from another browser and confirm it is dark.

**Acceptance Scenarios**:

1. **Given** the account menu panel is open, **When** the user looks at it, **Then** a segmented control labeled "Theme" with three items ("System", "Dark", "Light") is shown. Exactly one item is pressed, following the product's single-selection rule. The control is fully operable by keyboard and fits the panel without wrapping in both languages.
2. **Given** the user picks "Dark", **When** the selection is made, **Then** the whole product turns dark immediately and the change is announced politely.
3. **Given** the user picked "Dark", **When** they sign in on another browser or device, **Then** that session is dark regardless of that device's system setting.
4. **Given** the user picks "Light" while the system is dark, **Then** the product stays light and ignores later system changes until they choose "System" (follow the system) again.

---

### User Story 3 - No flash and signed-out pages (Priority: P2)

The correct theme is in place before the first paint. A user who chose light never sees a dark flash while a page loads, and vice versa. Signed-out pages (sign-in, terms, privacy, and the landing page when it exists) have no account to read and follow the system setting.

**Why this priority**: Polish and correctness of the experience; the feature works without it but looks broken.

**Independent Test**: With a stored preference opposite to the system setting, load pages repeatedly (including throttled) and confirm no frame in the wrong theme; load sign-in with the system on dark and light and confirm it follows.

**Acceptance Scenarios**:

1. **Given** a user who chose "Light" and a system set to dark, **When** any page loads or navigates, **Then** no frame is ever rendered in the dark theme (and the reverse for "Dark").
2. **Given** a signed-out visitor, **When** they open sign-in, terms, privacy, "not found" or "server error", **Then** the page follows the system setting.
3. **Given** a signed-in user who chose "Light" and a system set to dark, **When** they open terms or privacy, **Then** the page is light.
4. **Given** any visitor, **When** the offline fallback page is shown, **Then** it follows the system setting.

---

### User Story 4 - Choice cannot be saved (Priority: P2)

If the choice cannot be saved, the screen keeps the chosen theme for the current visit and shows the "Not saved" indicator with "Try again".

**Why this priority**: Required failure behavior, consistent with the product's save-failure pattern.

**Independent Test**: Make saving fail, pick a theme, confirm the theme applies, "Not saved" and "Try again" appear, and "Try again" saves once saving works.

**Acceptance Scenarios**:

1. **Given** saving fails, **When** the user picks "Light", **Then** the screen turns light for the visit and the "Not saved" indicator with "Try again" is shown.
2. **Given** that indicator, **When** the user activates "Try again" and saving succeeds, **Then** the indicator changes to "Saved" for 3 seconds and the choice persists on the account.
3. **Given** an unsaved "Light" choice, **When** the user navigates within the app, **Then** the theme stays light. **When** they fully reload, **Then** the last successfully stored preference is applied.

---

### User Story 5 - Light theme is readable and consistent (Priority: P1)

In the light theme the product uses white cards on a near-white page, dark text, an indigo accent and darker data colors for the six categories. Anything that must be seen to be operated uses a visible control border (subtle borders are decorative only). The video area stays dark in both themes. Only color changes between themes; type, spacing, radii and sizes are identical and no screen is laid out differently.

**Why this priority**: The light theme must be usable and accessible, not just present.

**Independent Test**: Review every existing screen in both themes; compare layout measurements; run a contrast check on all text/control pairs.

**Acceptance Scenarios**:

1. **Given** the light theme, **When** any operable control (input, button, toggle, selectable item) is shown, **Then** its boundary uses the control border and is distinguishable from its surroundings.
2. **Given** the light theme, **When** text of any kind is shown, **Then** it meets 4.5:1 contrast against its background; tertiary text, success text and accent-as-text are never placed on the "selected on raised" surface.
3. **Given** a screen with video, **When** shown in either theme, **Then** the video area is dark.
4. **Given** any screen, **When** switching theme, **Then** no element changes size, position, spacing, type or radius.
5. **Given** the six data categories, **When** shown in light, **Then** they use darker values that remain distinguishable and do not rely on color alone.

### Edge Cases

- The stored preference is missing or unrecognized: treated as "Follow the system".
- The system setting changes while the preference is "Dark" or "Light": no change.
- The user changes the choice in one browser while signed in on another: the other picks it up on its next full page load or sign-in (no live push).
- The user changes the choice rapidly: the last choice wins, is the one shown and is the one saved.
- The system provides no appearance signal: dark (the default) is used.
- The theme switch has no animated transition for anyone, including reduced-motion users; colors change in a single frame.
- Offline at the time of the choice: the theme applies for the visit and the unsaved state is shown as above.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The product MUST offer a light theme alongside the dark default, using the published light values under the same color token names as the dark theme.
- **FR-002**: Each user MUST be able to choose among "Follow the system", "Dark" and "Light"; the default is "Follow the system".
- **FR-003**: The choice MUST be stored on the user's account and apply on every device and browser they sign in on.
- **FR-004**: The control MUST live in the account menu panel, above the actions. It MUST be a rectangular segmented control under a visible "Theme" label, with items "System", "Dark" and "Light" (catalog strings). It MUST follow the single-selection rule. It MUST be exposed as a labeled group of buttons, each reporting pressed or not pressed, with exactly one pressed. It MUST be operable by keyboard (Tab, Enter, Space). Items MUST be at least 44 high, and the control MUST fit the panel without wrapping or truncation in both languages down to 320 wide.
- **FR-005**: Choosing a theme MUST apply on the device immediately, without reload and independent of the save outcome. It MUST be announced politely as "Theme: dark", "Theme: light" or "Theme: follows the system". The switch MUST NOT animate any color.
- **FR-006**: With "Follow the system", the product MUST follow the system setting and react to system changes without a reload.
- **FR-007**: With "Dark" or "Light", the product MUST ignore system changes.
- **FR-008**: Any page rendered for a signed-in user MUST apply that user's preference. Pages rendered without a signed-in user MUST follow the system setting: sign-in, terms, privacy, the landing page when it exists, and the "not found" and "server error" pages. The offline fallback page MUST always follow the system setting.
- **FR-009**: The correct theme MUST be applied before first paint on every page load and navigation, with no flash of the other theme.
- **FR-010**: Switching theme MUST change only color; type, spacing, radii, sizes and layout MUST be identical in both themes.
- **FR-011**: In the light theme, every element that must be seen to be operated MUST use the control border; subtle borders are decorative only.
- **FR-012**: In the light theme, tertiary text, success text, accent-as-text and recording-status-as-text MUST NOT be placed on the "selected on raised" surface. Recording-status-as-text MUST also not be placed on the "selected" surface. On those surfaces, use primary or secondary text.
- **FR-013**: All text MUST meet 4.5:1 contrast in both themes. Control boundaries and other meaningful non-text elements MUST meet 3:1 against their adjacent color. No information may depend on color alone; each data color is accompanied by its text name.
- **FR-014**: The video area MUST remain dark in both themes.
- **FR-015**: Saving MUST use the product save indicator, shown directly below the control: "Saving…", then "Saved" for 3 s, or "Not saved. Your changes are still on screen." with a "Try again" button. "Not saved" MUST be announced immediately and stay until a save succeeds. It MUST also appear when the device is offline or disconnected at the time of the choice. On failure, the chosen theme MUST stay applied across in-app navigation until a full reload, which renders the last stored preference. "Try again" MUST re-send the currently selected value. With rapid changes, the last selection MUST be the one stored.
- **FR-016**: A user MUST only be able to read and change their own preference.
- **FR-017**: All new interface text ("Theme" label, option labels, announcements, save indicator texts, "Try again") MUST come from the text catalog in Portuguese and English, with no hard-coded strings.
- **FR-018**: A missing or unrecognized stored preference MUST be treated as "Follow the system".
- **FR-019**: Language selection is out of scope and MUST NOT be added to this control.

### Key Entities

- **Theme preference**: An account-level setting with three values (follow the system, dark, light), defaulting to follow the system; belongs to exactly one user.
- **Applied theme**: The theme actually shown (dark or light), derived from the preference and, when following the system, the current system setting; for signed-out pages derived from the system setting alone.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: 100% of existing screens render in both themes. For each screen at the same width, every element's position and size are identical between the two themes.
- **SC-002**: In both themes, 100% of text pairs meet 4.5:1 contrast and 100% of operable-control boundaries and other meaningful non-text elements meet 3:1 against their adjacent color (FR-013), and 100% of operable controls are visibly bounded in the light theme.
- **SC-003**: Changing the theme takes effect in under 1 second with no page reload.
- **SC-004**: Across repeated loads and navigations, zero frames are shown in a theme different from the one that applies.
- **SC-005**: A choice made on one device is in effect on the user's next sign-in on any other device in 100% of successful saves.
- **SC-006**: When saving fails, 100% of attempts keep the chosen theme for the visit and show the "Not saved" indicator with "Try again".
- **SC-007**: A user can find and change the theme in the account menu within 2 interactions, using only the keyboard if desired.

## Assumptions

- The foundations and shell wave (010-foundations-and-shell: dark design tokens, fonts, app shell, account menu panel) is delivered and is the base this builds on.
- The light theme values are those published in the system design foundations (§ 8 Themes); no light screen has been drawn yet, so the first review of real light screens happens within this feature.
- The theme control is placed in the account menu panel (per the breakdown). The placement is decided for this feature, and the PR review is its confirmation point.
- The system setting is read from the user's device/browser appearance setting; when unavailable, dark is used.
- The "Not saved" indicator and "Try again" follow the existing save-failure pattern of the design system.
- A landing page does not exist yet; its theme behavior is covered by the signed-out rule when it is added.
- Language selection belongs to 005-account-and-languages/001-english-interface.
