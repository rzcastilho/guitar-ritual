# 004-progress / 003 — Usage metrics for the team

**Source:** [§ 5 Success metrics](../../guitar-ritual/00-overview.md#5-success-metrics), [§ INT-8 Usage measurement](../../guitar-ritual/05-integrations.md#int-8-usage-measurement), [§ NFR-7 Observability](../../guitar-ritual/06-non-functional-requirements.md#nfr-7-observability), [§ NFR-4 Privacy](../../guitar-ritual/06-non-functional-requirements.md#nfr-4-privacy), [§ 4 Central part components](../../guitar-ritual/07-architecture-overview.md#4-central-part-components)

**Prerequisites:** 001-mvp/002-google-sign-in, 001-mvp/006-daily-session, 001-mvp/008-metronome-and-clean-tempo, 002-ready-made-plans/003-copy-plan.

## Prompt

> The product team needs to know whether Guitar Ritual works for people who study, without querying raw data. The product records usage events — account created, session completed, tempo logged and plan copied (plan published and report sent are added when those actions exist) — with only user identifier, event type and date, never the content of exercises, notes or plans. Measurement is asynchronous and never delays a user action. From these events, the team follows four signals: consistency (completed sessions per active user per week), tempo progress (change between first and last clean tempo per exercise, relative to the target), retention (share of users who complete at least one session between day 30 and day 37 after sign-up) and growth (new accounts per month). Consent follows the privacy policy.
>
> Scenarios: when a user completes a session, a "session completed" event is recorded with the identifier and date, and the week's consistency is updated. When measurement is down, the user completes the session normally, with no wait and no error. When the team checks retention, they see the share per sign-up cohort without names, emails or content. When a user deletes their account, their events no longer identify them.

## Scope boundary

Does not include numeric targets for the metrics (Q-14) or metric screens for users.

## Open questions

- Numeric targets for M-1 to M-4 (Q-14).
