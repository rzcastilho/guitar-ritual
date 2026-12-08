# 008-design-system / 004 — Sign-in screen

**Source:** [03 § 19 Sign-in screen](../../../../docs/system-design/03-domain-components.md#19-sign-in-screen), [02 § 8 Notices](../../../../docs/system-design/02-components.md#8-notices), [02 § 1 Button](../../../../docs/system-design/02-components.md#1-button), [05 § 1 Wordmark](../../../../docs/system-design/05-brand.md#1-wordmark), [04 § 5 Copy](../../../../docs/system-design/04-patterns.md#5-copy), [06 § 3 What each source shows beyond the picture](../../../../docs/system-design/06-screens.md#3-what-each-source-shows-beyond-the-picture)

**Prerequisites:** 008-design-system/001-foundations-and-shell.

## Prompt

> The sign-in screen is the first thing a guitarist sees, and it should say in a few seconds what the product does and that signing in is safe. It is rebuilt to the design: a top bar with the brand only, and vertically centered content up to the narrow container width in two columns that stack on small screens. The introduction column has the large headline, a supporting paragraph, and a list of three items, each with an accent icon, a title and one sentence. The sign-in card (up to 440 wide) has the heading "Sign in", a short explanation, the light Google button that follows Google's brand guidelines, a privacy note, and, below a divider, the links to the terms of use and privacy policy.
>
> The card carries one optional notice for each state the screen already supports: an informational notice when the user arrived from a restricted address ("sign in to continue"), a neutral notice with a circled-info icon when sign-in was cancelled, and an error notice with a warning triangle when sign-in failed. Each notice starts with a short bold phrase naming the situation, then what to do; the error is announced immediately, the others politely. The terms, privacy, offline and error pages adopt the same foundations so no page keeps the old look.
>
> Copy follows the design catalog in Portuguese, written in the product voice — direct, one musician to another, no exclamation marks: "We couldn't sign you in. Check your connection and try again in a moment." The matching English strings are kept in step in the catalog so the English interface (wave 005) only needs to switch language.
>
> Scenarios: when a signed-out user opens the practice address, the sign-in screen shows the restricted-area notice and, after signing in, returns them to the practice screen. When the user cancels at Google, the neutral notice appears and the Google button still works. When the window is 360 wide, the columns stack with the card second and the headline uses the phone size.

## Scope boundary

Does not add the public landing page in front of sign-in; that is 008-design-system/008-landing-page.
