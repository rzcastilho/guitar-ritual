# 001-mvp / 001 — Navigable skeleton

**Source:** [§ 6 Constraints](../../guitar-ritual/00-overview.md#6-constraints), [§ NFR-1 Performance](../../guitar-ritual/06-non-functional-requirements.md#nfr-1-performance), [§ NFR-2 Scale and availability](../../guitar-ritual/06-non-functional-requirements.md#nfr-2-scale-and-availability), [§ NFR-3 Security](../../guitar-ritual/06-non-functional-requirements.md#nfr-3-security), [§ NFR-5 Accessibility](../../guitar-ritual/06-non-functional-requirements.md#nfr-5-accessibility), [§ NFR-7 Observability](../../guitar-ritual/06-non-functional-requirements.md#nfr-7-observability), [§ NFR-8 Compliance](../../guitar-ritual/06-non-functional-requirements.md#nfr-8-compliance), [§ 5 Connection](../../guitar-ritual/08-edge-cases-and-error-handling.md#5-connection)

**Prerequisites:** None — first slice of the MVP.

## Prompt

> I want the Guitar Ritual skeleton ready to be published on the internet: a free web product that works in desktop, tablet and phone browsers, from 320 to 1920 points wide. Opening the address shows the sign-in screen with a short introduction to the product ("the place where guitarists organize what to study, practice with everything they need on one screen, and see whether they are improving") and working links to the terms of use and the privacy policy, which must be reachable before first sign-in. Behind it sits the frame of the internal screens: a main menu with the destinations Plan, Practice and Exercises (Gallery and Progress arrive in later waves), each leading to a placeholder screen, with the current destination highlighted.
>
> This is the technical starting point: all communication is encrypted, there is a health check the team can query, user data can be backed up daily and restoring a backup is tested, and errors that block a user action are logged with enough context to reproduce them and no personal data beyond the user identifier. Every interface string comes from a text catalog (Portuguese only for now), so adding another language later means only supplying texts. The accessibility baseline already applies: visible focus, keyboard navigation, minimum 4.5:1 contrast, 44-point touch targets, and respect for the reduced-motion preference.
>
> Scenarios: when someone opens the product with no connection, it says it cannot open without internet (offline use is out of scope). When the sign-in screen is opened on a 320-point phone, nothing is cut off or overlapping. When the team queries the health check, it answers that the product is up. When a user navigates with the keyboard only, they reach the terms and privacy links.

## Scope boundary

Does not include Google sign-in or any user data — that is 001-mvp/002-google-sign-in.

Does not include publishing to a public address, nor enabling the daily backup schedule in production. The feature
delivers what is needed to do both (a deployable build, documented configuration and a go-live runbook); doing it is
a manual item outside the autonomous backlog ([README](../README.md#manual-items-outside-the-autonomous-backlog)).

## Open questions

- The terms of use and privacy policy texts do not exist yet (Q-2); the skeleton may publish placeholder versions.
- Performance and availability targets (2 s, 99.5%) are unconfirmed proposals (Q-15).
