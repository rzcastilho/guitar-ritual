# 008-design-system / 001 — Visual foundations and app shell

**Source:** [README § Principles](../../../../docs/system-design/README.md#principles), [README § Using the tokens](../../../../docs/system-design/README.md#using-the-tokens), [01 § 1 Color](../../../../docs/system-design/01-foundations.md#1-color), [01 § 2 Typography](../../../../docs/system-design/01-foundations.md#2-typography), [01 § 3 Spacing](../../../../docs/system-design/01-foundations.md#3-spacing), [01 § 4 Radii](../../../../docs/system-design/01-foundations.md#4-radii), [01 § 5 Borders and elevation](../../../../docs/system-design/01-foundations.md#5-borders-and-elevation), [01 § 6 Icons](../../../../docs/system-design/01-foundations.md#6-icons), [01 § 7 Motion](../../../../docs/system-design/01-foundations.md#7-motion), [02 § 1 Button](../../../../docs/system-design/02-components.md#1-button), [02 § 2 Selection: the single rule](../../../../docs/system-design/02-components.md#2-selection-the-single-rule), [02 § 3 Text field](../../../../docs/system-design/02-components.md#3-text-field), [02 § 6 Navigation](../../../../docs/system-design/02-components.md#6-navigation), [02 § 7 Page header](../../../../docs/system-design/02-components.md#7-page-header), [04 § 1 Layout](../../../../docs/system-design/04-patterns.md#1-layout), [04 § 2 Action hierarchy](../../../../docs/system-design/04-patterns.md#2-action-hierarchy), [04 § 3 Interaction states](../../../../docs/system-design/04-patterns.md#3-interaction-states), [04 § 4 Accessibility](../../../../docs/system-design/04-patterns.md#4-accessibility), [05 § 1 Wordmark](../../../../docs/system-design/05-brand.md#1-wordmark), [05 § 2 Symbol](../../../../docs/system-design/05-brand.md#2-symbol)

**Prerequisites:** All of wave 001-mvp (every screen it built is restyled here). First slice of this wave; run this wave before 002-ready-made-plans.

## Prompt

> Guitar Ritual gets its own look. Today every screen uses a generic light style; after this change, every signed-in screen (plan, practice, exercise list and editor) and the sign-in screen share one visual language: a dark theme of very dark blue-gray surfaces in three steps (page, card, raised), light slightly cool text, and a single lilac accent used only for the page's primary action, for what is selected and for progress. Headings, brand and musician's numbers (tempo, time, adjustment values) use a geometric display face with tabular figures; body text uses a neutral sans; tablature-like and note text uses a monospace face. All three families are openly licensed, self-hosted and cover Portuguese diacritics.
>
> The shell is rebuilt to the design: a top bar with the brand lockup (the pick symbol to the left of the "Guitar Ritual" wordmark, which links to the plan when signed in), the main navigation with the current page marked by background and for assistive technology, and the account menu as an outline pill with avatar, name and chevron that opens a floating panel. The browser tab shows the reduced pick symbol. Pages share one structure: content limited to 1360 wide, a page header with title on the left and the page action on the right, and columns that stack on their own from 1920 down to 320 without sideways page scroll.
>
> Every operable control (field, outline and secondary button, unselected chip, key) has a border with at least 3:1 contrast; every text pair at least 4.5:1. Selection always looks the same: one surface step lighter plus an accent border. Hover moves a surface one step; keyboard focus shows a 2-point accent ring with 2-point offset only during keyboard navigation; disabled controls fade to 45% and keep their place. Color transitions take 120 ms and turn off when reduced motion is requested. All values come from the published token set; a value with no token is a defect.
>
> Scenarios: when a user signs in, the plan opens in the dark theme with the lockup in the top bar and "Plan" marked as current. When a keyboard user tabs through the top bar, each control shows the focus ring and the account menu reports whether it is open. When the window is 320 wide, nothing scrolls sideways and every standalone control is still at least 44 points.

## Scope boundary

Does not restyle each screen's specific components (files 004–007), the light theme and its picker (002), or loading, saving and offline states (003).

## Open questions

- The reduced pick symbol at 16 has not been tested on real screens; check before shipping the tab icon (brand § 2.3).
