# Feature Specification: Install Fretmonk on the device

**Feature Branch**: `feature/064-installable-app`

**Created**: 2026-12-30

**Status**: Draft

**Input**: User description: "Implement the feature specified in specs/autonomous/breakdown/011-practice-habit/003-installable-app.md (id 003, installable-app)."

## Clarifications

### Session 2026-12-30

Sources: the breakdown brief `011-practice-habit/003-installable-app.md`, product specification `specs/autonomous/guitar-ritual/` (`00-overview.md` § out of scope, `11-pro-tier.md` PR-1), constitution 1.9.0 (Principles I practice never stalls, IV privacy, V accessible and bilingual, VI agnostic specs, VIII design system, IX free practice) and the delivered specs 002 (sign-in and return destination), 005 and 006 (weekly plan, "today", daily session), 034 (English interface), 057 (account tiers) and 063 (account menu entries). The session is non-interactive, so no question was put to a person; every item below is **derived** from a source or an **assumed default**.

- Q: Which devices and browsers count as "where the device supports it"? → A (derived from the brief): any phone, tablet or computer whose browser offers its own installation step for web products. The product does not keep a list of browsers. It reacts to what the browser offers at that moment: when the browser offers installation, the entry starts it; when it does not, the entry falls back to a short explanation (next item).
- Q: What does the "Install app" entry do on a browser where installation is manual (for example, a phone browser that offers it only through its share or main menu)? → A (derived from the brief, "explains it in a few words"): the entry is still shown in the account menu; choosing it opens a short explanation (at most three short steps) of where to find the browser's own "add to home screen" or "install" command. The explanation is plain text, in the account's language, with no picture required. It never claims the app was installed, because the product cannot tell whether the person followed the steps.
- Q: When is the entry hidden? → A (derived from the brief): when the product is already open as an installed app (opened from its icon, in its own window), and for a person who is not signed in, because the account menu exists only for signed-in people. It is also hidden after the browser reports that the installation was completed, until the page is opened again. It is not hidden merely because the person once dismissed the browser's installation prompt: the entry stays available so they can change their mind.
- Q: Does the product detect that the app is installed when the person is using a normal browser tab? → A (assumed default): not reliably, and not required. The product only hides the entry when it is open as an app, or right after a completed installation. A person who already installed it and opens a normal tab may still see the entry; choosing it follows the browser's own behavior.
- Q: What exactly opens when the installed app is started from its icon? → A (derived from the brief and spec 002): the product's start address for installed use leads to today's practice. A signed-in person lands on today's practice; a person who is not signed in sees the sign-in screen and, after signing in, today's practice, using the existing return-destination behavior. No new "home" screen is introduced.
- Q: What are the app's name and icon? → A (derived from the brief and the brand): the name is "Fretmonk" in both languages, with a short form under the icon on devices that need one. The icon is the product's existing symbol, provided in the sizes the devices need, including a version that fits the shapes some phones crop icons into (a "maskable" version with the symbol inside a safe central area). No new artwork or colors are designed by this feature; the icon's background uses the existing brand color.
- Q: What does the app window look like? → A (derived from the brief, "without the browser's bars"): it opens standalone, without the browser's address and tab bars. The window's title bar and system status area use the product's theme colors (see the clarify-review item on themes: dark before any page loads, then the theme in effect). Orientation is not locked: guitarists put tablets on stands in either orientation.
- Q: Does the installed app have its own account, language or theme? → A (derived from the brief, "the same product"): no. It is the same product at the same address, so it shares the browser's sign-in on that device, the account's language and theme, and the same data. Nothing is duplicated or migrated. Sign-in methods that open a pop-up window keep working inside the installed app, with the existing fallback when a pop-up cannot be used.
- Q: How does the installed app "stay up to date by itself"? → A (derived from the brief): there is no store and no update step for the person. Each time the app is opened with a connection, it gets the current version of the product, as a browser tab does. A new version that finishes loading while a session is running never replaces the running page or interrupts the session; it takes over the next time the app is opened. This also applies to a normal browser tab.
- Q: What if a new version was released and the person never closes the app? → A (assumed default): nothing happens until the next time it is opened; no banner, no forced reload. A person who closes the app from the device's switcher and opens it again gets the new version.
- Q: What does "the screen stays on" cover? → A (derived from the brief): from the moment a practice session starts running until it is finished or left, the product asks the device not to dim or lock the screen. It applies to the installed app and to a normal browser tab alike, since the need is the same. It is released as soon as the session is finished, abandoned or the person leaves the practice screen. A person who is only viewing today's plan, or browsing other screens, does not get it.
- Q: Does the screen stay on while the session is paused? → A (assumed default): yes while the session is open and not finished, because a person who pauses to play a passage by ear still has the music stand in front of them; it ends when the session is finished or left. This is the simplest rule that matches the brief: "while a practice session is running" means "while the practice screen has a session in progress".
- Q: What if the device or browser does not allow the screen to be kept on, refuses the request, or the battery saver is on? → A (derived from the brief and Principle I): practice works as before, with no error message, no banner and no blocked button. The request is simply not honored. When the person returns to the practice screen after leaving the page in the background (for example by switching apps), the request is made again if the session is still in progress, because devices release it when the page is hidden.
- Q: Does keeping the screen on affect the timer, metronome or any other timing? → A (derived from Principle III): no. Keeping the screen on is an independent request and does not change when clicks, timers or video happen; it neither delays nor depends on them.
- Q: Does this feature add offline use? → A (derived from the scope boundary): no. Opening the product without a connection stays as it is today (the existing offline notice, and a session already open survives losing the connection). Making today's practice open without a connection is feature 004. The installed app with no connection therefore shows the same offline notice as a browser tab.
- Q: Notifications and app stores? → A (derived from the scope boundary): out of scope. No push messages, no store listing, no badges on the icon.
- Q: Does the tier matter? → A (derived from the brief, "free for everyone", PR-1 and Principle IX): no. Free and Pro get the same installation and the same screen-on behavior. No limit, price or upgrade prompt appears anywhere in this feature.
- Q: Where is the entry and what does it look like? → A (derived from the delivered account menu): "Install app" is a menu item in the account menu, after "Reminders" and before "Export my data", styled like those links. When the browser offers installation it is a button that starts it; when installation is manual it opens the explanation described above, which is shown in place inside the menu as a disclosure under the entry, not as a new page. The component is documented in the design system with its states, as the constitution requires for a new component.
- Q: Is a new screen added? → A (derived from the above): no. The feature adds a menu entry and an explanation panel; no new route needs a row in the screen registry, and the explanation MUST NOT get its own page.
- Q: Does the feature collect any data? → A (derived from Principle IV): none stored. Whether the app is installed is not recorded on the server, and installation is not usage measurement in this feature. The screen-on request involves no data.
- Q: What if the browser later removes the installed app? → A (assumed default): nothing in the product depends on it. The product behaves as a normal web page; the entry shows again when the browser offers installation.

### Session 2026-12-30 (clarify review)

Sources added: the router and sign-in code (`/practice` is the practice screen; `/sign-in?return_to=` carries the return destination; sign-out leads to `/sign-in`), the account menu component (spec 063 order), the theme control (System / Dark / Light), and the existing offline service worker (spec 001 R-13, extended in spec 013). Every item is **derived** or an **assumed default**; nothing needed a person.

- Q: What is the exact start address of the installed app? → A (derived from the router and spec 002): the start address is `/practice` (today's practice), and the app's scope is the whole product (`/`). A signed-out person opening it is sent by the existing guard to `/sign-in?return_to=/practice` and lands on `/practice` after signing in. The default after-sign-in destination (`/plan`) for people who did not come from the app is unchanged. Testable: the installation information declares start `/practice`, scope `/`, display standalone; a signed-out launch ends on `/practice` after signing in.
- Q: Which pages carry the installation information? → A (assumed default): every page of the product, including the landing and sign-in pages, so the browser's own install command works from anywhere. Only the account-menu entry is limited to signed-in people. A person who installs from the landing page and opens the app follows the signed-out path (sign-in, then today's practice).
- Q: Name, short name, icon sizes and language of the installation information? → A (assumed default): name and short name are both "Fretmonk" (eight characters, short enough for every home screen). Icons: 192 and 512 px square images of the existing symbol, a 512 px maskable version with the symbol inside the central safe area (80% circle) on the brand background, and a 180 px home-screen icon for iPhone and iPad. The installation information contains no translatable text other than the invariant name, so one version serves Portuguese and English. Testable: the information lists those icons, each reachable and of the declared size.
- Q: The product has three themes (System, Dark, Light); which color does the app window use? → A (assumed default, realigning the window item above): the installation information declares the dark theme's background color as window and splash color (the brand color, used before any page loads). Once a page is shown, the window's title bar and status area follow the theme in effect on that page (dark or light, System resolved by the device), and change when the person switches theme. Testable: with the Light theme, the page declares the light background as its theme color; with Dark, the dark one.
- Q: Links that leave the product (Google sign-in, YouTube videos, external links) inside the installed app? → A (assumed default): addresses outside the product's scope open as the browser decides for installed apps (an in-app browser bar or a normal browser window); the product adds nothing. The sign-in round trip returns to the product's address and therefore to the app window, as in spec 002.
- Q: Where is the manual explanation shown? → A (assumed default, settling the "in place or small panel" choice above): in place inside the account menu, as a disclosure under the "Install app" entry (the entry gets `aria-expanded`), closed by choosing the entry again, by Escape (which also closes the menu, as today) or by closing the menu. No new page and no new route.
- Q: What does the manual explanation say, given the product keeps no browser list? → A (assumed default): one generic text of at most three steps, valid for any browser: (1) open the browser's menu, or on iPhone and iPad the Share button; (2) choose "Install app" or "Add to Home Screen"; (3) open Fretmonk from the new icon. It ends with one sentence saying that if the browser has no such command, another browser on the device may offer it. No browser is detected or named beyond "iPhone and iPad", which is the one common case with a different button.
- Q: Exactly when does "a practice session is in progress" start and end for the screen-on request? → A (assumed default, realigning FR-009): it starts when the person starts a block's timer on the practice screen (`/practice`) for today's session, and it holds while that screen stays open with the session not finished, including while a timer is paused and between blocks. It ends when the session is finished (the summary is shown), when the person leaves the practice screen, or when the page is closed. Opening `/practice` without having started any block today, or a day with no planned blocks, does not request it. Reopening `/practice` the same day on a session already started (some time elapsed, not finished) requests it again without needing a new timer start.
- Q: Does "a new version released" include a server release that makes the live connection reconnect? → A (derived from the brief and spec 006): yes. A release replaces the server and may also bring a new installed-app worker; in both cases the running practice page keeps its loaded code and its session state (timer, metronome, recorder, queued facts) across the reconnect, with no full-page reload, no prompt and no banner. The page loads the new version the next time it is opened (navigating to another screen of the product or relaunching the app counts as opening). Testable: with a session running, a simulated release (new worker installed, live connection dropped and restored) leaves the page and its timer untouched and the page is not reloaded.
- Q: What exactly counts as "the browser reports the installation completed" and "opened again"? → A (assumed default): the browser's own "app installed" signal hides the entry in the current page; "opened again" means a full page load. Navigating between screens without a full load keeps it hidden.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Open practice from an icon in its own window (Priority: P1)

A guitarist installs Fretmonk from the browser on a phone, tablet or computer. From then on they tap the Fretmonk icon and today's practice opens in its own window, with the Fretmonk name and icon, without the browser's bars.

**Why this priority**: this is the whole point of the feature: removing the browser tab from the music stand. Without it the other stories have nothing to apply to.

**Independent Test**: install the product on a supported browser, start it from the icon while signed in, and verify that a window opens without browser bars, shows today's practice, and has the product's name and icon. Fully testable without the other stories.

**Acceptance Scenarios**:

1. **Given** a signed-in user who installed Fretmonk, **When** they tap its icon, **Then** today's practice opens in its own window with the Fretmonk name and icon and no browser address or tab bars.
2. **Given** a signed-out person who installed Fretmonk, **When** they open the installed app, **Then** they see the sign-in screen and, after signing in, today's practice.
3. **Given** the installed app is open, **When** the user changes language or theme in the account menu, **Then** the same choice is in effect in a normal browser tab of the same account, and the other way round.
4. **Given** a device that offers installation, **When** the product is checked for the information the device needs (name, icon in the required sizes including the cropped-shape version, start destination, standalone display, theme color), **Then** all of it is present and valid.

---

### User Story 2 - Find and start the installation from the account menu (Priority: P1)

A signed-in user who has not installed Fretmonk opens the account menu and sees "Install app". Where the browser can install the product, choosing the entry starts the browser's own installation step. Where installation is a manual step, choosing it shows a few words on how to do it in that browser.

**Why this priority**: without a visible, in-product way in, most people never find the browser's hidden install command, so the installed app would not exist for them.

**Independent Test**: open the account menu in (a) a browser that offers installation, and (b) one that does not; check that (a) shows the entry and choosing it triggers the browser's installation prompt, and (b) shows the entry and choosing it shows the explanation. Testable without Story 1's icon behavior.

**Acceptance Scenarios**:

1. **Given** a signed-in user in a browser that offers installation, **When** they open the account menu, **Then** an "Install app" entry is shown, after "Reminders" and before "Export my data".
2. **Given** that entry, **When** the user chooses it, **Then** the browser's own installation step starts, and the entry is hidden once the browser reports the installation completed.
3. **Given** a browser where installation is manual, **When** the user chooses "Install app", **Then** a short explanation of at most three steps is shown in the language of the account, and no installation is claimed.
4. **Given** the user dismisses the browser's installation prompt, **When** they open the account menu again, **Then** the entry is still available.
5. **Given** the product is open as an installed app, **When** the user opens the account menu, **Then** there is no "Install app" entry.
6. **Given** a keyboard-only user, **When** they reach the entry and its explanation, **Then** both are fully operable with the keyboard, with a visible focus and an accessible name, and the explanation can be closed with the keyboard.

---

### User Story 3 - Keep the screen on during practice (Priority: P2)

While a practice session is running, the device does not dim or lock the screen, so the tablature, the timer and the metronome stay visible on the music stand without touching the device. If the device does not allow it, practice works exactly as before.

**Why this priority**: it removes the second irritation of practicing from a screen (it going dark mid-piece), but practice is fully possible without it, and it benefits browser-tab users too.

**Independent Test**: start a session on a device that allows keeping the screen on and verify the request is active while the session is in progress and released when it ends; then repeat on a device or browser that refuses it and verify practice behaves as before with no error.

**Acceptance Scenarios**:

1. **Given** a device that allows it, **When** a practice session starts, **Then** the screen is kept on for as long as the session is in progress.
2. **Given** a session in progress, **When** the session is finished, abandoned or the user leaves the practice screen, **Then** the device is free to dim and lock the screen again.
3. **Given** a session in progress and the page sent to the background and brought back, **When** the user returns to the practice screen, **Then** the screen is kept on again.
4. **Given** a device or browser that does not allow keeping the screen on, **When** a session runs, **Then** practice works as before and no error, banner or blocked control appears.
5. **Given** the user is only viewing today's plan or other screens with no session in progress, **When** time passes, **Then** the screen is not kept on.

---

### User Story 4 - Stay up to date without interruption (Priority: P2)

The installed app gets new versions of the product by itself, with no store or update step. A new version released during a practice session never interrupts it; it takes over the next time the app is opened.

**Why this priority**: updates are a promise of "the same product" and must not cost anyone a session (Principle I), but they matter only after people have installed it.

**Independent Test**: open a session, release a new version, verify the session continues untouched; close and reopen the app and verify the new version is in use.

**Acceptance Scenarios**:

1. **Given** a practice session is running, **When** a new version of the product is released and becomes ready on the device, **Then** the session continues without a reload, without a prompt and without losing any timer, metronome or recorded state.
2. **Given** a new version became ready during a session, **When** the app is closed and opened again, **Then** the new version is in use.
3. **Given** the device has no connection, **When** the app is opened, **Then** it behaves as the product does today without a connection (existing offline notice); nothing about installation changes that.

---

### Edge Cases

- A browser that offers installation only after the person has used the product for a while: the entry first shows the manual explanation; when the browser starts offering installation, the entry starts it.
- The person installs from the browser's own menu, not from the product's entry: the entry hides when the product is next opened as an app; in a tab it may still show (see clarifications).
- The installed app is opened while signed out and the sign-in uses a pop-up: it works as in a tab, with the existing fallback if the pop-up cannot open.
- The sign-in session expires while the app is installed: the person sees the sign-in screen and returns to the page they were on, as in a tab.
- A new version is released and the user changes language in the same session: the choice is saved as today; the new version loads on next open.
- The device refuses to keep the screen on only some of the time (battery saver, low power): practice continues; the request is retried when the person returns to the practice screen.
- The page goes to the background in the middle of a session: the timer shows the correct time when it returns (Principle III) and the screen-on request is made again.
- Two windows of the product are open on the same device (for example an installed app and a tab): each handles its own session; the screen-on request follows each window's own state.
- The user signs out in the installed app: they see the sign-in screen; the next opening of the app shows the sign-in screen until they sign in again.
- A signed-out visitor on the landing page: no "Install app" entry is offered there; installation is offered from the account menu only.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The product MUST be installable from the browser on a phone, tablet or computer whose browser supports installation of web products. Every page MUST carry the installation information. An installed copy MUST show the name and short name "Fretmonk" and the product's existing symbol as icon: 192 px and 512 px square, a 512 px maskable version (symbol inside the central safe area on the brand background) and a 180 px home-screen icon for iPhone and iPad.
- **FR-002**: Starting the installed app MUST open the product in its own standalone window, without the browser's address and tab bars, at `/practice` (today's practice) for a signed-in user; the app's scope MUST be the whole product (`/`) and orientation MUST NOT be locked. The window and splash color MUST be the dark theme's background; once a page is shown, the window color MUST follow the theme in effect on that page (dark or light).
- **FR-003**: A signed-out person who opens the installed app MUST see the sign-in screen and, after signing in, today's practice, using the existing return-destination behavior (`/sign-in?return_to=/practice`). The default after-sign-in destination for other sign-ins MUST stay unchanged.
- **FR-004**: The installed app MUST be the same product as in the browser: the same account, data, language and theme, with nothing duplicated, migrated or reset by installing.
- **FR-005**: The account menu MUST contain an "Install app" entry, after "Reminders" and before "Export my data", for a signed-in user whenever the product is not open as an installed app.
- **FR-006**: When the browser offers its own installation step, choosing "Install app" MUST start that step. After the browser reports the installation as completed the entry MUST be hidden until the next full page load.
- **FR-007**: When the browser does not offer its own installation step, choosing "Install app" MUST expand, in place inside the account menu, one generic explanation of at most three short steps in the account's language (browser menu, or Share on iPhone and iPad → "Install app" or "Add to Home Screen" → open Fretmonk from the new icon), followed by one sentence saying another browser may offer it. It MUST NOT name or detect specific browsers beyond iPhone and iPad, MUST NOT open a new page, and MUST NOT claim that the app was installed.
- **FR-008**: The "Install app" entry MUST NOT be shown when the product is open as an installed app, and MUST NOT be hidden merely because the person dismissed the browser's installation prompt.
- **FR-009**: The product MUST ask the device to keep the screen on from the moment the user starts a block's timer on the practice screen for today's session, and while that screen stays open with the session started and not finished (including paused timers and time between blocks, and on reopening the practice screen the same day on a started, unfinished session). It MUST release the request when the session is finished, the user leaves the practice screen or the page closes. It MUST NOT request it on any other screen, before any block was started that day, or on a day with no planned blocks.
- **FR-010**: When the page returns from the background while a session is still in progress, the product MUST renew the request to keep the screen on.
- **FR-011**: When the device or browser does not support or refuses to keep the screen on, practice MUST work as before, with no error message, banner or disabled control.
- **FR-012**: Keeping the screen on MUST NOT change when timer, metronome, tuner, recorder, video or any other timed element act, and MUST NOT depend on a server round trip.
- **FR-013**: The product MUST stay up to date by itself: each time the app is opened with a connection it MUST use the current version of the product, with no store, no manual update and no prompt.
- **FR-014**: A new version released while a session is running (a new server release that makes the live connection reconnect, a new installed-app worker, or both) MUST NOT reload, replace or interrupt the running page, MUST NOT lose timer, metronome, recorder or queued state, and MUST NOT show a prompt or banner. The new version MUST take over at the next full page load (relaunching the app or opening the product again).
- **FR-015**: Installation and screen-on behavior MUST be the same for Free and Pro accounts, with no limit, price or upgrade prompt.
- **FR-016**: Opening the installed app, or the product in a tab, with no connection MUST behave exactly as before this feature; this feature MUST NOT add offline start of practice, notifications pushed to the device or app-store distribution.
- **FR-017**: The "Install app" entry and its explanation MUST meet Principle V: fully keyboard-operable with visible focus, an accessible name, state announced, 44-point touch targets, working from 320 to 1920 points wide, and all text taken from the text catalog in Portuguese and English with no hard-coded strings.
- **FR-018**: The entry, its states (available, manual explanation, hidden) and any new component MUST be documented in the design system in the same change, as Principle VIII requires.
- **FR-019**: The feature MUST NOT store whether the app is installed, record installation as usage measurement, or send any new data to the server.

### Key Entities

- **Installed app**: the same Fretmonk product opened from a device icon in its own window. It has no data of its own: its identity is the account's existing one, and nothing about it is stored on the server.
- **Install entry**: the account menu item with three states: starts the browser's installation step, shows the manual explanation, or hidden. Its state follows what the browser offers and how the product was opened; it is never saved.
- **Screen-on request**: a temporary request to the device while a session is in progress; it holds no data and is renewed on return from the background.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A signed-in user on a device that offers installation can go from the account menu to an installed app in at most three actions, and from then on reaches today's practice with one tap on the icon.
- **SC-002**: 100% of launches of the installed app by a signed-in user show today's practice with no browser bars, and 100% of launches by a signed-out person show the sign-in screen followed, after signing in, by today's practice.
- **SC-003**: In a browser that cannot start installation itself, 100% of users who choose "Install app" see an explanation of at most three steps in their account's language.
- **SC-004**: The "Install app" entry never appears while the product is open as an installed app, in every test run.
- **SC-005**: On a device that allows it, the screen stays on for 100% of a session's duration, for sessions of 60 minutes or longer, and is released within 5 seconds of the session ending or being left.
- **SC-006**: On a device or browser that refuses to keep the screen on, 0 error messages, banners or blocked controls appear during a session, and every practice feature works as before.
- **SC-007**: A new version released during a session causes 0 interruptions: no reload, no prompt, no lost timer or recorded state; the new version is in use at the next opening of the app in 100% of tests.
- **SC-008**: Metronome click intervals remain within 5 ms of the set tempo and the timer stays correct in the same tests with and without the screen kept on, so the constitution's timing limits (Principle III) are unchanged.
- **SC-009**: The entry and its explanation pass the automated accessibility checks of the product at 320 and 1440 points wide in both languages and both themes.

## Assumptions

- Users have a browser that can install web products on at least some of their devices; where none can, the manual explanation is shown and nothing breaks.
- The product's start destination for installed use is the existing "today's practice" destination; the existing sign-in return behavior carries signed-out people there after signing in.
- The existing brand symbol and colors are reused for the icon and the window; no new artwork is designed here.
- The product already survives losing its connection during a session and shows an offline notice when opened without one; this feature keeps that behavior and 004 extends it.
- The existing offline-notice mechanism already updates itself eagerly when a new version is released; this feature changes it only so that a running session is never taken over (the plan decides how).
- Installation is not stored or measured; whether a given person has the app installed is not known to the product beyond the current page.
- Dependencies: 008-design-system/001-foundations-and-shell (shell, account menu and tokens); delivered account menu with the "Reminders" entry (spec 063); delivered daily session (spec 006); sign-in return destination (spec 002).
