# Contract: client tablature model (`assets/js/tablature/model.ts`)

These are pure functions over an immutable `TabState`, with the shape given in
[../data-model.md](../data-model.md) § 5. The tables below are the Vitest acceptance cases,
`assets/test/tablature_model.test.ts`. `S(p)` means "staff position p", and "sel" means the
selection.

## Digits (FR-006, clarification "two-digit frets")

| Start | Input | Result fret | Sequence after |
|---|---|---|---|
| empty | "1","2" | 12 | ended |
| empty | "2","4" | 24 | ended |
| empty | "2","5" | 5 | started at 5 |
| empty | "3","4" | 4 | started at 4 |
| empty | "1","2","3" | 3 | started at 3 |
| empty | "0" | 0 | started at 0 |
| "1", then Right, then back with Left | "2" | 2 | started (moving ended the sequence) |
| muted | "7" | 7, mute cleared | started |
| fret 5 with "h" | "9" | 9, keeps "h" | started |
| no sel | "5" | no change; status says to select a position | none |

## Moves (FR-007)

| sel | Key | Result |
|---|---|---|
| (3, S1) | Left | (3, S1) |
| (3, S16), 4/4 | Right | (3, S17), which is measure 2, position 1 |
| (1, S5) | Up | (1, S5) |
| (6, S5) | Down | (6, S5) |
| (2, last) | Right | (2, last) |

## Techniques and mute (FR-008)

| Note | Action | Result |
|---|---|---|
| fret 7 | Hammer-on | 7 h |
| 7 h | Hammer-on | 7 |
| 7 h | Slide | 7 / |
| empty | Bend | no change; the control is disabled (`techniquesEnabled` is false) |
| muted | Vibrato | no change; disabled |
| empty | Muted | x |
| 7 h | Muted | x (fret and technique dropped) |
| x | Muted | empty |

## Measures, Clear and signature (FR-009, FR-011)

| Start | Action | Result |
|---|---|---|
| 2 × 4/4 | addMeasure | 3 |
| 16 measures | addMeasure | 16; `canAddMeasure` is false |
| 1 measure | removeMeasure | 1; `canRemoveMeasure` is false |
| 2 × 4/4, notes at S20 and S5 | removeMeasure | 1 measure; the S20 note is deleted and S5 kept |
| 2 × 4/4, notes at S14 and S25–S32 (8 notes) | hiddenAfter("3/4") | 8 |
| the same | setSignature("3/4") | S14 shows at measure 2, position 2; 8 hidden; `serialize()` leaves them out |
| then | setSignature("4/4") | 0 hidden; all of them back in `serialize()` |
| 2 × 3/4, hidden notes at S25–S32 | addMeasure | capacity 36; all reappear |
| 2 × 3/4 | hiddenAfter("6/8") or hiddenAfter("4/4") | 0 |
| sel (4, S30), 2 × 4/4 | setSignature("3/4") | sel (4, S24) |
| visible and hidden notes | clear | no notes; measures, signature and tuning unchanged |
| no notes | `needsClearConfirm` | false |

## Tuning (FR-012)

| Start | Action | Result |
|---|---|---|
| notes present (visible or hidden) | `needsTuningConfirm` | true |
| no notes | `needsTuningConfirm` | false |
| standard, fret 3 on string 6 | setTuning("drop_d") | fret 3 unchanged; string 6 name "D" |

## Description (FR-005, FR-015)

`describe(state)` returns the catalog-formatted line, for example:

- EN: "String e · measure 1 · position 6 · fret 17 · hammer-on"
- PT: "Corda e · compasso 1 · posição 6 · casa 17 · ligado ascendente"

It gives "empty" or "muted" instead of the fret where that applies.

## Serialization

`serialize(fromPayload(p))` is equal **by value** (`sameTablature(a, b)`) to the server's
`to_payload` for the same stored value. Both sides sort notes by `(position, string)` and use the
same compact note form, so a freshly loaded editor is never dirty. The order of keys in the JSON
object is not significant.
