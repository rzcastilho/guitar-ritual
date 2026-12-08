# 008-design-system / 002 — Light theme and theme preference

**Source:** [01 § 8 Themes](../../../../docs/system-design/01-foundations.md#8-themes), [01 § 8.1 How a theme is applied](../../../../docs/system-design/01-foundations.md#81-how-a-theme-is-applied), [02 § 6.3 Account menu](../../../../docs/system-design/02-components.md#63-account-menu), [README § What is still open](../../../../docs/system-design/README.md#what-is-still-open)

**Prerequisites:** 008-design-system/001-foundations-and-shell.

## Prompt

> Some guitarists practice in bright rooms or simply read better on light backgrounds. The product now offers a light theme next to the dark default, and each user chooses between three options: follow the system, dark, or light. The choice is a preference of the account, so it follows the user to any device they sign in on. It lives in the account menu panel as a small labeled choice of three, following the single selection rule.
>
> Only color changes between themes; type, spacing, radii and sizes stay identical, and no screen is laid out differently. The light theme uses the published light values under the same token names: white cards on a near-white page, dark text, an indigo accent, darker data colors for the six categories, and control borders that are mandatory (in the light theme the subtle borders are decorative only, so anything that must be seen to be operated uses the control border). The video area stays dark in both themes. In the light theme, tertiary text, success text and accent-as-text never sit on the "selected on raised" surface, where they fall below 4.5:1.
>
> Signed-out pages (sign-in, terms, privacy, and the landing page when it exists) have no account to read, so they follow the system setting. The right theme is applied before the first paint: a user who chose light never sees a dark flash while the page loads, and vice versa.
>
> Scenarios: when a user whose system asks for light opens the product with the preference "follow the system", every screen renders light; switching the system to dark switches the product without a reload. When the user picks "Dark" in the account menu, the change applies at once, is announced politely, and is still dark after signing in on another browser. When the choice cannot be saved, the screen keeps the chosen theme for the visit and shows the "Not saved" indicator with "Try again".

## Scope boundary

Does not move the language choice into the same place; language selection belongs to 005-account-and-languages/001-english-interface.

## Open questions

- The design does not say where the theme control lives; this file places it in the account menu panel. Confirm before building.
- The light theme is a proposal with no screen drawn in it; the first review of real light screens should happen during this file.
