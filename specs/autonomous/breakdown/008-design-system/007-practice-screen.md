# 008-design-system / 007 — Practice session screen

**Source:** [03 § 5 Session block list](../../../../docs/system-design/03-domain-components.md#5-session-block-list), [03 § 6 Block timer](../../../../docs/system-design/03-domain-components.md#6-block-timer), [03 § 7 Tempo log](../../../../docs/system-design/03-domain-components.md#7-tempo-log), [03 § 8 Metronome](../../../../docs/system-design/03-domain-components.md#8-metronome), [03 § 14 Video clip player](../../../../docs/system-design/03-domain-components.md#14-video-clip-player), [02 § 2 Selection: the single rule](../../../../docs/system-design/02-components.md#2-selection-the-single-rule), [02 § 5 Card and well](../../../../docs/system-design/02-components.md#5-card-and-well), [02 § 9 Bars](../../../../docs/system-design/02-components.md#9-bars), [04 § 4 Accessibility](../../../../docs/system-design/04-patterns.md#4-accessibility)

**Prerequisites:** 008-design-system/001-foundations-and-shell, 008-design-system/003-system-states.

## Prompt

> Practice comes first: during a session the timer, the material and the tools are visible at the same time, and nothing requires leaving the screen. The session is rebuilt in three columns that stack in this reading order on narrow screens: the block list (260), the current block with its material (the growing column), and the tools (340).
>
> The block list shows one button per block with an order number, name, and "Technique · 15 min · Pending" — the state is always a word; a completed block swaps the number for a check mark on the accent. The focused block has an accent border and lighter background. A session progress bar exposes its value and carries the numbers in text. The timer card shows an uppercase overline (category and duration — the only all-caps text in the product), the block name, instructions, the user's block notes in a well, the time in 96-point display figures in "07:42" format, and the transport: previous block, the large primary "Start"/"Pause", next block. When time runs out an informational notice appears, announced politely; the running time itself is never announced. "Restart timer" and "Complete block" sit below.
>
> The clip player follows the design's player. The tempo log card says where the metronome tempo came from and the target, offers "Log 96 bpm clean" with the value in the button, and lists earlier entries as tokens with date and value. The metronome panel shows one beat circle per beat, filled on the current beat at the exact instant of the click with no transition, the tempo at 72 points, −5/−1/+1/+5, "Start metronome" (primary, two thirds) with "Tap" (one third), and the time-signature pill control. The tools column uses full-width tabs; tools not yet built do not appear. The completed-session summary uses the emphasis card with an accent border.
>
> Scenarios: when a block is completed, its list item reads "Completed" with a check mark and focus moves to the next block. When the metronome is on, the beat indicator and click coincide. When a block has no tools, the tools column says so in one sentence.

## Scope boundary

Does not add the tuner, recorder or fretboard panels; they arrive in waves 003 and 007 following the same design.
