# 011-practice-habit / 001 — Practice streak

**Source:** [§ What the code says about monetization](../../feature-map-and-pro-split.md#what-the-code-says-about-monetization), [§ Pro candidates not built yet](../../feature-map-and-pro-split.md#pro-candidates-not-built-yet), [§ Order of work before charging](../../feature-map-and-pro-split.md#order-of-work-before-charging)

**Prerequisites:** 004-progress/001-progress-screen, 004-progress/002-previous-weeks.

## Prompt

> Guitarists improve by coming back, and a streak makes coming back visible. The Progress screen, and the summary at the end of a session, now show how many weeks in a row the user has practiced, along with their longest streak and which days of the current week have a completed session. A week runs from Monday to Sunday in the user's time zone and counts when it has at least one completed session. Counting weeks rather than days respects weekly plans with rest days and people who only play on weekends. The current week never breaks a streak while it is still running. Streaks are computed from the sessions already recorded, so existing users start with the streak they have earned. The feature is free for everyone and keeps an encouraging tone: a broken streak is stated plainly, never as a loss or a reproach.
>
> Scenarios: when a user has completed sessions in the last four weeks and practices today, the summary shows a five-week streak. When it is Wednesday and the user has not practiced yet this week, the streak from previous weeks still shows, with a note that one session this week keeps it. When a full week passes with no session, the current streak goes to zero and the longest streak stays. When a session finished offline on Sunday is sent on Monday, it counts for the week in which it was practiced. When a user has never completed a session, no zero is displayed; a sentence invites them to finish their first one.

## Scope boundary

Does not include points, badges, rankings, comparison with other users or streak repair.

## Open questions

- Q-16 asked about consecutive days. Weeks are proposed here because plans have rest days; confirm.
