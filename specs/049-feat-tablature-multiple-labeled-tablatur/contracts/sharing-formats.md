# Contract: Publication document, team template material and data export

These are the external formats that carry tablatures outside the editor. Field rules are in
[data-model.md](../data-model.md) § 5–7.

## 1. Publication document (`Fretmonk.Publications.Snapshot`, `v: 1`)

**Write** (`exercise/2`):

| Exercise | Keys emitted |
|---|---|
| Exactly one tablature, `label` nil, `tempo_hint` nil | `tab_signature`, `tab_measures`, `tab_notes`, byte-identical to today |
| Anything else | `tablatures`: `[{"label", "signature", "measures", "tempo_hint", "notes": [{"string", "position", "fret", "muted", "technique"}]}]`. The legacy keys are left out. |

**Read** (`template/1`, `detail_exercise/1`): `tablatures(doc)` returns the list for either shape,
and a legacy document reads as one unlabeled tablature. `template/1` returns `tablatures:` as a
list of `%TabVariation{}` for the copy and the read-only view. `material.tablature?` is true when
any tablature has a note.

**Guarantees**:
- A plan whose exercises all have one unlabeled tablature with no hint produces the same document
  and digest as before this feature.
- A publication stays as it was published, even if the author edits the exercise later.

## 2. Team template item (`priv/content/templates.json`, `Fretmonk.Templates.MaterialInput`)

```json
{"key": "pentatonic-box-1", "tuning": "standard",
 "tablatures": [
   {"label": "Ascending", "signature": "4/4", "measures": 2, "tempo_hint": 80, "notes": [[6, 1, 5, null]]},
   {"label": "Descending", "signature": "4/4", "measures": 2, "tempo_hint": null, "notes": [[1, 1, 8, null]]}
 ]}
```

The legacy item `{"tablature": {"signature", "measures", "notes"}}` is still accepted and read as
one unlabeled tablature.

| Problem | Code | Effect |
|---|---|---|
| Both `tablature` and `tablatures` | `tablature_conflict` | The whole template load is refused |
| More than 8 elements, or 0 | `tablature_limit` | refused |
| Missing label with ≥ 2 elements, label over 40 code points | `tablature_label` | refused; the message names the item key and the position |
| Duplicate label (case-insensitive, trimmed) | `tablature_label_duplicate` | refused |
| Tempo hint not an integer in 40..240 | `tablature_tempo_hint` | refused |
| Invalid 021 tablature | `tablature_invalid` | refused |

## 3. Data export (`Fretmonk.DataExport`, `format_version` 1, additive)

```json
"tablature": {"time_signature": "4/4", "measures": 2, "notes": [...]},
"tablatures": [
  {"position": 1, "label": null, "tempo_hint": null, "time_signature": "4/4", "measures": 2, "notes": [...]},
  {"position": 2, "label": "Legato", "tempo_hint": 96, "time_signature": "3/4", "measures": 1, "notes": []}
]
```

`"tablature"` is the first tablature, kept so that existing readers keep working. `"tablatures"`
is the complete ordered list. `specs/035-export-data/contracts/export-file.md` gains this field in
the same pull request.

## 4. Copies

Plan copy, template customization and gallery copy write the source's `tablatures` list whole
(labels, order, tempo hints, notes) into the new exercise. Embeds are values, so editing the copy
never changes the source (FR-016, US4-AS1).
