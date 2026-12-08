# 001-mvp / 002 — Google sign-in

**Source:** [§ FR-1 Access and account](../../guitar-ritual/03-functional-requirements.md#fr-1-access-and-account), [§ J-1 First access and sign-in](../../guitar-ritual/02-user-journeys.md#j-1-first-access-and-sign-in), [§ J-11 Sign out and close the account](../../guitar-ritual/02-user-journeys.md#j-11-sign-out-and-close-the-account), [§ INT-1 Identity provider](../../guitar-ritual/05-integrations.md#int-1-identity-provider), [§ DM-1 User](../../guitar-ritual/04-data-model.md#dm-1-user), [§ 1 Access](../../guitar-ritual/08-edge-cases-and-error-handling.md#1-access), [§ NFR-3 Security](../../guitar-ritual/06-non-functional-requirements.md#nfr-3-security), [§ NFR-4 Privacy](../../guitar-ritual/06-non-functional-requirements.md#nfr-4-privacy)

**Prerequisites:** 001-mvp/001-skeleton.

## Prompt

> The guitarist signs in to Guitar Ritual with their Google account, with no registration and no password, and the rest of the product becomes available only to signed-in users. The sign-in screen offers a single "Sign in with Google" button, explains that access uses a social account (Google only, for now) and that the product uses only name, email and photo. The button opens Google in a separate window, while the sign-in screen stays open behind it and reacts to the result without the person having to reload. On the first confirmed sign-in, the system creates the account with those three values; afterwards it recognizes the account by the pair provider + provider identifier (never by email) and refreshes name and photo. After signing in, the person lands on the screen they tried to open or, with no destination, on the Plan. The email is never shown to other users.
>
> Every internal screen shows the account menu at the top with photo and name; when open, it shows photo, name, email, the provider and the "Sign out" action, and closes on a second click, on a click outside, or with Esc. "Sign out" ends the sign-in session on this device. The sign-in session expires after inactivity. The team is alerted when sign-in failures exceed a threshold.
>
> Scenarios: when a signed-out visitor opens the Plan address, they go to the sign-in screen with the restricted-area notice and, after signing in, land on the Plan. When the user closes the Google window before finishing, the screen shows "Sign-in canceled", says nothing was changed, and the button becomes "Try again with Google". When Google refuses or is down, the screen shows "Couldn't sign in" and suggests checking the connection. When the browser blocks the provider window, the screen explains how to allow it. When the session expires during use, the user returns to sign-in and, after signing in, to the screen they were on, with pending changes sent.
>
> Verification: no real Google account or credentials are available while the feature is built and accepted. Every scenario above, successful sign-in included, is verified automatically against a simulated Google. The simulation cannot be used to sign in on the published product. Trying real Google sign-in is not part of acceptance.

## Scope boundary

Does not include deleting the account, exporting data or switching language in the account menu — those are in wave 005-account-and-languages.

Does not include creating the Google credentials: that is a manual item outside the autonomous backlog
([README](../README.md#manual-items-outside-the-autonomous-backlog)).

## Open questions

- How to merge accounts once other providers exist, and what to do for someone who loses their Google account (Q-3).
- Minimum age of use (Q-12).
