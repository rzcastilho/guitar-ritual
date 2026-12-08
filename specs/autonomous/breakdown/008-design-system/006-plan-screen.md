# 008-design-system / 006 — Plan screen

**Source:** [03 § 1 Plan week](../../../../docs/system-design/03-domain-components.md#1-plan-week), [03 § 2 Plan block](../../../../docs/system-design/03-domain-components.md#2-plan-block), [03 § 3 Side library item](../../../../docs/system-design/03-domain-components.md#3-side-library-item), [03 § 4 Selected block editor](../../../../docs/system-design/03-domain-components.md#4-selected-block-editor), [02 § 4 Stepper](../../../../docs/system-design/02-components.md#4-stepper), [02 § 10 Stat](../../../../docs/system-design/02-components.md#10-stat), [04 § 1 Layout](../../../../docs/system-design/04-patterns.md#1-layout), [06 § 5 Defects found while capturing, and fixed](../../../../docs/system-design/06-screens.md#5-defects-found-while-capturing-and-fixed)

**Prerequisites:** 008-design-system/001-foundations-and-shell, 008-design-system/003-system-states.

## Prompt

> The plan is the guitarist's week at a glance, and the screen should make it easy to see what each day holds and to change it. The page header shows the plan title, inline stats for the week's total time and practice days, and the page action "Practice today". Below, two columns: the exercise library on the side and, as the growing column, the week and the selected block editor.
>
> The week is seven equal day columns, Monday to Sunday, inside a card; below 920 wide it scrolls sideways inside its card, never the page. Each day header shows the day name and the day total; the current day adds "· today". The selected day has an accent border and a slightly lighter background — selection is a frame, today is a word. An empty day says "Rest". Each block is a compact button with three lines: category dot and category name, exercise name, and "15 min · 96→120 bpm"; the selected block gets an accent border, reserved in advance so nothing shifts.
>
> Library items show category dot, name, category and duration, and a plus icon; the library header says where a tap goes: "Tap to add to Friday". The selected block editor card shows category and day, the block name, the tempo rule explained in one sentence, three steppers (duration, starting tempo, target tempo) that stop and disable at their limits, tool chips and a block notes field; its actions — move up, move down, previous day, next day, duplicate — are secondary buttons and "Remove block" is outline, last. With no block selected, the card asks the user to select one.
>
> Scenarios: when the user taps a library item with Friday selected, the block appears at the end of Friday and the saving indicator confirms it. When starting tempo reaches its maximum, the "+" button disables and the value stops. When a long exercise name would wrap to three lines in a day column at 1440, it is clamped to two lines with the full name available to assistive technology.

## Scope boundary

Does not add multiple plans or the "My plans" screen; those arrive with 002-ready-made-plans/001-multiple-plans, built on this design.

## Open questions

- The long-name wrap in day columns is a known, unfixed design defect; the two-line clamp above is this file's proposal.
