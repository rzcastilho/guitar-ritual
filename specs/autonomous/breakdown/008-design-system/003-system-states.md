# 008-design-system / 003 — Loading, saving and offline states

**Source:** [04 § 3.1 Loading and saving](../../../../docs/system-design/04-patterns.md#31-loading-and-saving), [04 § 3.2 Offline](../../../../docs/system-design/04-patterns.md#32-offline), [02 § 8 Notices](../../../../docs/system-design/02-components.md#8-notices), [04 § 4 Accessibility](../../../../docs/system-design/04-patterns.md#4-accessibility), [06 § 2 Screens](../../../../docs/system-design/06-screens.md#2-screens)

**Prerequisites:** 008-design-system/001-foundations-and-shell.

## Prompt

> A guitarist should always know whether their work is safe and what still works, without a blank screen or a silent failure. Every screen built so far gets the same set of system states, as drawn on the "States" board.
>
> While a list or card loads (exercise list, plan, practice session), its place is held by a skeleton with the real content's outer shape: rows with the same padding, border and radius, a small circle and two bars. The skeleton only appears after 300 ms so fast loads do not flash, has no shimmer, is marked busy with a name such as "Loading exercises", and is hidden from assistive technology. When loading fails, the area shows a short sentence naming what failed, what to do, and a "Try again" button — never an empty area.
>
> Wherever the product saves in the background (the plan's automatic saving, the exercise editor, the tempo log), a one-line indicator next to the saved thing shows "Saving…" with a small spinner, then "Saved" with a check for 3 seconds, or "Not saved. Your changes are still on screen." with "Try again", which stays until a save succeeds and is announced immediately. Nothing typed is ever discarded on a failed save.
>
> When the connection drops, a neutral banner appears right below the top bar: "You're offline." plus what keeps working (in the session: timer and metronome) and what comes back later (videos). A tag on the right counts entries waiting to sync and disappears at zero; the banner leaves on its own when the connection returns. Anything changed offline keeps its shape with a dashed border and "not saved yet" in its metadata. A video that cannot play keeps its 16:9 area with "This video can't be played here.", the likely reason and "Open on YouTube".
>
> Scenarios: when a clean tempo is logged offline, its token shows a dashed border and "not saved yet", the banner reads "1 entry waiting to sync", and both clear when the connection returns. When the plan's save fails, the edited block stays as typed and the indicator offers "Try again".

## Scope boundary

Replaces the visual form of the existing offline indicator and save feedback; it does not change what works offline, which stays as decided in wave 001-mvp.

## Open questions

- The 300 ms skeleton delay is a proposal, not a tested value.
