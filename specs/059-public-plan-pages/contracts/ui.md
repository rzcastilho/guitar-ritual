# Contract: screens, states and DOM ids (059)

All text comes from Gettext (PT and EN); author text is HEEx-escaped plain text.

## Published plan / Gallery exercise — visitor (no session)

Picture: `docs/system-design/screens/published-plan.png` (plan); none for the exercise
(composition in `06-screens.md` § 8). Builds from `03-domain-components.md` §21–22, §28.7,
§13.7; `02-components.md` §2 (buttons), §2.4; `04-patterns.md` notice region and states.

| Element | Id | Visitor | Signed in |
|---|---|---|---|
| Top bar | `#top-bar` | `public_chrome`: brand lockup → `/`, language control, `#visitor-sign-in` outline link "Sign in" | `Layouts.frame` (unchanged) |
| Plan body | `#gallery-plan` (existing) | identical | identical |
| Copy action | `#visitor-copy` | outline link "Copy to my account" → `/sign-in?return_to=…` | existing copy button and dialog |
| Report action (community only) | `#visitor-report` | text link "Report" → `/sign-in?return_to=…` | existing report flow |
| "Yours" tag, copy dialog, activation question, report form | — | never rendered | unchanged |
| Back link | existing | → `/gallery` list (signs in via the gate, feature 002 decides more) | unchanged |

Exactly one accent fill per viewport: for the visitor the primary action is "Copy to my
account" (accent); "Sign in" in the top bar is outline.

## Sign-in required (visitor, `signed_in` reach)

New state of the Published plan screen, id `#plan-sign-in-required`: level 1 heading "Sign in
to read this plan", one sentence "Its author shares it with signed-in users only.", accent link
"Sign in" (`#plan-sign-in-required-action`) → `/sign-in?return_to=<this path>`. No title,
description, author, topics, level, blocks or exercises; the `<title>` is the generic
`page_title.gallery_plan`. Composition recorded in `06-screens.md` § 8.

## Plan not available

Existing `unavailable/1` component (`#gallery-plan-unavailable`), unchanged text, for every
not-readable cause and every reader; inside visitor chrome for a visitor.

## Too many requests

Dead render: `PublicPlanHTML.rate_limited` page in `Layouts.public` chrome, id
`#plan-rate-limited`, heading "Too many requests", sentence "Try again in a moment.". Live
navigation: same component inside the LiveView. Composition recorded in `06-screens.md` § 8.

## Publish plan (`/plan/:id/publish`, `/plan/:id/publish/update`)

Existing screen (no picture; `06-screens.md` § 8). Adds:

- `#publish-public-notice` (notice region, neutral): "Anyone on the internet can read this
  plan and your display name, without signing in." above the confirm button, on preview of
  both `:new` and `:update`.
- `#publish-update-makes-public` (update of a `signed_in` publication only): "Confirming this
  update also makes the plan public."
- The success notice after publishing repeats the public sentence (`#publish-success-public`).

## Plan (`/plan/:id`) — publication area

Existing area (03 §24). Adds:

- `#publication-reach` text: "Public: anyone with the link can read it" or "Visible to
  signed-in users only".
- `#publication-make-public` secondary button, only for own `published` + `signed_in`.
- Confirmation notice region `#publication-make-public-confirmation` with the FR-016 text,
  `#publication-make-public-cancel` (outline) and `#publication-make-public-confirm`
  (accent; it is the region's primary action). Cancel changes nothing.

## Privacy page (`/privacy`, `/pt-BR/privacy`)

One new paragraph `#privacy-public-plans` (FR-025).

## Accessibility (Principle V)

Links and buttons ≥ 44 points, visible focus, accessible names from their text, one `h1`,
the notice regions use `role="status"` as the existing ones; no horizontal overflow 320–1920.
