# 014-tunings-and-instruments / 002 — Seven and eight-string guitars

**Source:** [§ Pro candidates not built yet](../../feature-map-and-pro-split.md#pro-candidates-not-built-yet)

**Prerequisites:** 014-tunings-and-instruments/001-custom-tunings.

## Prompt

> Players of extended-range guitars can now use Fretmonk with the instrument they own. When creating or editing an exercise, a Pro user chooses 6, 7 or 8 strings; 6 stays the default. Seven strings adds a low B and eight adds a low B and a low F sharp in standard tuning, and custom tunings work on every string. The tablature editor, keyboard navigation, read-only staff, fretboard diagrams with scales and note regions, manual drawing, and the tuner all show the right number of strings. The tuner and Note Reader, which today hear from 70 Hz, must reach the low F sharp at about 46 Hz with the same error of under 3 cents. CAGED shapes and chord diagrams remain for 6 strings and say so. A Free account can view and practice such exercises when copied, or made while on Pro, but cannot create them or change their strings.
>
> Scenarios: when a user creates a 7-string exercise, the staff has seven lines and the screen reader announces "string 7" for the lowest. When a 7-string exercise with notes on string 7 is changed to 6 strings, the user is told how many notes would be lost and can cancel. When a guitarist plays the open low B, the tuner shows B and how far off it is. When an 8-string tablature is opened on a phone 320 points wide, it stays readable and the page itself does not scroll sideways. When an existing 6-string exercise is opened, nothing about it has changed.

## Scope boundary

Does not include bass (003), chord diagrams for 7 or 8 strings, or instruments with other string counts.

## Open questions

- The tuner reacts within 200 ms today. Very low notes may need longer; if measurement shows so, the accuracy rule in the constitution needs an agreed exception.
