# 009-pro-groundwork / 003 — Feature-use signals for the team

**Source:** [§ Order of work before charging](../../feature-map-and-pro-split.md#order-of-work-before-charging), [§ What the code says about monetization](../../feature-map-and-pro-split.md#what-the-code-says-about-monetization)

**Prerequisites:** 004-progress/003-usage-metrics; 009-pro-groundwork/002-account-tiers.

## Prompt

> Before deciding what to charge for, the team needs to know which advanced features people use. Today the team reads four signals (consistency, tempo progress, retention and growth) built from four event types: account created, session completed, tempo logged and plan copied. This slice adds one "feature used" event for each feature planned for Pro: speed trainer, Note Reader, recorder, backing audio, clip or audio speed below or above normal, tablature variation switching, fretboard region or manual drawing editing, more than one active plan in a session, and viewing a week older than the last 4 weeks. An event holds only the account, the feature and the date, at most one per account, feature and day. It never holds audio, notes, tempos, names or any other content.
>
> The team's protected metrics answer gains, for each feature and each of the last 12 weeks, how many accounts used it and what share of the accounts active that week they were. The recorder and the speed trainer were built to send nothing; that rule changes only in that the fact of use is now sent. Audio still never leaves the device. The privacy page, in both languages, lists the new events in plain words.
>
> Scenarios: when a guitarist runs the speed trainer five times in one day, one event is counted. When someone uses Note Reader with no connection, practice is unaffected and the event is sent after reconnecting, without duplicates. When recording an event fails, the user sees nothing and loses nothing. When a user deletes their account, their events can no longer be linked to them, as with the existing ones. When the team asks for metrics in a week nobody used the recorder, it shows zero, not a missing value.

## Scope boundary

Does not include dashboards, third-party analytics, tracking of visitors who are not signed in, or per-user reports.

## Open questions

- This supersedes two earlier rules: spec 044 FR-007 (no recorder event sent) and spec 052 FR-019 (the speed trainer sends no fact). Confirm the change is acceptable.
