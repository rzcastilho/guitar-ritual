# 008-design-system / 008 — Public landing page

**Source:** [03 § 25 Landing page](../../../../docs/system-design/03-domain-components.md#25-landing-page), [05 § 2 Symbol](../../../../docs/system-design/05-brand.md#2-symbol), [06 § 2 Screens](../../../../docs/system-design/06-screens.md#2-screens), [04 § 4 Accessibility](../../../../docs/system-design/04-patterns.md#4-accessibility)

**Prerequisites:** 008-design-system/001-foundations-and-shell, 008-design-system/004-sign-in-screen.

## Prompt

> A visitor who has never heard of Guitar Ritual should understand what it does before being asked to sign in. The root address now shows a public landing page to signed-out visitors; signed-in users who open it go straight to their plan, and the sign-in screen moves to its own address, which every call to action leads to (including the restricted-area redirect).
>
> The page has, in order: a sticky translucent top bar with the lockup, anchor links, "Sign in" and "Start free"; a centered hero with a status tag, the headline (the word "ritual" filled with the accent-to-success gradient, once on the page), a paragraph, the primary "Start with Google" and "See how it works"; a framed, non-interactive demo of the practice screen in which the timer counts down and the metronome beat advances at 104 bpm with no sound, with a "Pause demo" button below (the demo starts paused when reduced motion is requested, and is exposed as one image with a description); a strip of product facts; feature cards with small static illustrations made from the real components; three numbered "how it works" steps; questions as native disclosure elements; a closing call with the full pick symbol; and a footer with lockup, terms and privacy. Never two primary buttons in the same view. The effects reserved for this page (glows, the gradient word, larger radii, outlined numerals) never appear inside the product.
>
> Claims are limited to what the product does today. Feature cards, facts and demo panels appear only for features already shipped (weekly plan, video clips, metronome and clean tempo at this point); fretboard, tablature, progress, tuner, recorder and the ready-made plans section are added as their waves ship. No testimonials, user counts or ratings.
>
> Scenarios: when a signed-out visitor opens the root address, the landing page shows; when a signed-in user does, the plan opens. When the visitor presses "Pause demo", timer and beat stop. When the window is 360 wide, every section reflows with no sideways scroll.

## Scope boundary

Does not include the language switch's behavior, the link preview image or search description; the English landing page waits for 005-account-and-languages/001-english-interface.

## Open questions

- The designed status tag and facts claim "in Portuguese and English"; until wave 005 ships, the page must say Portuguese only. Confirm the interim copy.
- The phone-width layout of the landing page has not been designed or looked at.
