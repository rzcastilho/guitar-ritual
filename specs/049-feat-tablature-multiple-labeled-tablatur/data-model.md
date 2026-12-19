# Data Model: Multiple Labeled Tablatures per Exercise

**Feature**: 049-feat-tablature-multiple-labeled-tablatur. The decisions behind this model are in
[research.md](./research.md) R-01 to R-03, R-09 and R-11.

This model extends `specs/021-tablature/data-model.md`. Every rule of 021 § 2 (note) and § 3
(tablature) that is not restated here still applies to **each** tablature.

## 1. Exercise (table `exercises`, changed)

| Field | Type | Change | Rule |
|---|---|---|---|
| `tuning` | text, enum `standard` / `drop_d` / `half_step_down` | unchanged | One per exercise, shared by every tablature. Changing it warns when **any** tablature has a note, visible or hidden (FR-009). |
| `tab_signature`, `tab_measures`, `tab_notes` | — | **removed** | Moved into `tablatures[0]` by the migration (§ 4). |
| `tablatures` | jsonb `NOT NULL`, array | **new** | An ordered array of 1 to 8 `TabVariation` objects (§ 2). Array order is the display order; index 0 is the tablature that blocks, the editor and the read-only views open on. |
| `has_tablature` | virtual boolean | redefined | True when any element has `notes` with length > 0. SQL: `jsonb_path_exists(tablatures, '$[*].notes[0]')`. |
| `lock_version` | integer | unchanged | Every tablature change goes through the exercise Save and bumps it, so the stale-tab check covers all tablatures. |

**Database constraint** `exercises_tablatures_shape`:

```
jsonb_typeof(tablatures) = 'array'
AND jsonb_array_length(tablatures) BETWEEN 1 AND 8
AND NOT jsonb_path_exists(tablatures, '$[*] ? (@.notes.size() > 1536)')
```

This is a safety net. The application validates every rule in § 3 first. The changeset maps the
constraint to `{:tablatures, "tablature.error.limit"}`.

**Ecto**: `embeds_many :tablatures, Fretmonk.Exercises.TabVariation, on_replace: :delete`.
`template_changeset/2` puts `:tablatures` from validated team input, replacing
`put_template_tab_notes/2`.

## 2. TabVariation (embedded, new: `Fretmonk.Exercises.TabVariation`)

`@primary_key false`. Each element is stored as:

| Key | Type | Rule |
|---|---|---|
| `label` | string or null | Trimmed. 1–40 code points when present. **Required** (non-null, non-empty after trim) when the exercise has 2 or more tablatures. It may be null only when the exercise has exactly one. Unique within the exercise: compare `downcase(trim(label))`. It is plain untrusted text and is always escaped when displayed (Principle IV). |
| `signature` | string | `4/4`, `3/4` or `6/8` (021). |
| `measures` | integer | 1–16 (021). |
| `tempo_hint` | integer or null | A whole number in 40..240 inclusive, or null. A decimal, a string, 39 or 241 is refused; the value is never rounded or clamped (FR-007). |
| `notes` | array of `TabNote` | Unchanged from 021 § 2 (`string` 1–6, `position` ≥ 1, `fret` 0–24 or null with `muted: true`, `technique` `h`/`p`/`/`/`b`/`~` or null). At most `min(1536, measures × per_measure × 6)` notes, one per (string, position), sorted by (position, string). |

A tablature is **blank** when `notes` is empty.

## 3. List rules (server: `Fretmonk.Exercises.Tablature.decode_list/1`)

The server checks the following rules in order. The **first** failure refuses the whole value
(FR-002, SC-006). The changeset carries a single error on `:tablatures`, and nothing is stored,
including the other fields of the same Save.

| # | Rule | Error key (`errors` domain) | Interpolation |
|---|---|---|---|
| L1 | The value is a JSON array (or a list) of objects with exactly the keys `label`, `signature`, `measures`, `tempo_hint`, `notes`. | `tablature.error.invalid` | — |
| L2 | The length is 1 to 8. | `tablature.error.limit` | `count: 8` |
| L3 | Every element passes the 021 per-tablature decode. | `tablature.error.invalid_named` | `name` |
| L4 | `tempo_hint` is null or an integer in 40..240. | `tablature.error.tempo_hint_range` | `name` |
| L5 | A label, after trimming, is at most 40 code points. | `tablature.error.label_too_long` | `name` (first 40 code points + "…") |
| L6 | When the length is ≥ 2, every trimmed label is non-empty. | `tablature.error.label_required` | `name` = "Tablature N" / "Tablatura N" (1-based position) |
| L7 | Trimmed, downcased labels are unique. | `tablature.error.label_duplicate` | `name` = the second occurrence's label |

`name` is the tablature's label, or "Tablature N" when the label is empty. A label made only of
spaces counts as empty. After decoding, labels are stored trimmed, and an empty label becomes
`null`.

**Default label** (client, mirrored by the server for template input when needed): "Variation N"
(pt-BR "Variação N"), where N is the lowest positive integer whose localized default label is not
already used (case-insensitive). When the list goes from one to two tablatures and the first has
no label, the first is labeled "Variation 1" and the new one "Variation 2" (FR-005).

## 4. Migration (`replace_tab_columns_with_tablatures`)

| Step | Effect |
|---|---|
| up 1 | `ADD COLUMN tablatures jsonb` |
| up 2 | `UPDATE exercises SET tablatures = jsonb_build_array(jsonb_build_object('label', NULL, 'signature', tab_signature, 'measures', tab_measures, 'tempo_hint', NULL, 'notes', tab_notes))` |
| up 3 | `SET NOT NULL`, default `'[{"label":null,"signature":"4/4","measures":2,"tempo_hint":null,"notes":[]}]'`, add `exercises_tablatures_shape` |
| up 4 | Drop `exercises_tab_notes_shape`, `exercises_tab_measures_range`, `exercises_tab_signature_valid` and the columns `tab_notes`, `tab_measures`, `tab_signature` |
| down | Re-add the three columns with their 021 defaults, fill them from `tablatures->0`, re-add the 021 constraints, drop `exercises_tablatures_shape` and `tablatures` |

**Invariant after up**: for every row, `tablatures->0` holds the old signature, measures and notes
(the same JSON value), with `label` null and `tempo_hint` null, and `jsonb_array_length = 1`
(FR-015, SC-001).

## 5. Publication document (`publications.document`, frozen jsonb; changed shape, same `v: 1`)

For each exercise of the document:

- **One tablature, `label` null, `tempo_hint` null**: the legacy keys `tab_signature`,
  `tab_measures` and `tab_notes`, exactly as today. Documents stay byte-identical, so the digests
  of unchanged plans do not change.
- **Otherwise**: `"tablatures": [{"label", "signature", "measures", "tempo_hint", "notes": [{"string", "position", "fret", "muted", "technique"}]}]`,
  with no legacy keys.

The reader `Snapshot.tablatures/1` returns the list for both shapes. A document without
`"tablatures"` reads as one unlabeled tablature with no tempo hint, so documents published before
this feature still load. `material.tablature?` is true when any note exists.

## 6. Ready-made template material (`priv/content/templates.json`, team input)

An item may carry either of these keys:

- `tablature`: the legacy single map `{signature, measures, notes}`. It is read as
  `[%{label: nil, tempo_hint: nil, ...}]`.
- `tablatures`: a list of `{label, signature, measures, tempo_hint, notes}`. It is validated with
  the list rules of § 3. A problem names the tablature (`tablature_limit`, `tablature_label`,
  `tablature_label_duplicate`, `tablature_tempo_hint`, `tablature_invalid`).

If both keys are present, the item fails with `tablature_conflict`. Any problem refuses the whole
template load (FR-018). `Templates.Material` compares tablatures as an ordered list of
`{label, signature, measures, tempo_hint, sorted_note_tuples}`.

## 7. Data export (`format_version` 1, additive)

Each exercise object gains `"tablatures"`:
`[{"position": 1.., "label": string|null, "tempo_hint": int|null, "time_signature", "measures", "notes": [...]}]`,
in order. The existing `"tablature"` object stays and holds the **first** tablature in its current
shape (FR-017, research R-11).

## 8. Client state (not persisted on the server)

| Entity | Where | Shape | Lifetime |
|---|---|---|---|
| Variations editor state | `assets/js/tablature/variations.ts` | `{items: [{label: string, tempoHint: number \| null, tab: TabState}], selected: number}` | Editor page. It is serialized into `#exercise_tablatures` on every change. |
| Practice variation memory | `sessionStorage` key `fretmonk:variation:<planId>:<day>:<blockId>` | The normalized label (`trim().toLowerCase()`) of the last selected tablature | Current practice session in this tab. It survives a reload and is cleared when the session summary is reached or the tab closes. It is never sent to the server (FR-011). |
| Metronome opening | `assets/js/practice/tempo_log.ts` `Opening` | `origin: "last" \| "start" \| "variation"` | Per block focus or variation switch (FR-012). |

## 9. State transitions (editor list)

```
[1 tablature, label may be null]
   ── add(blank|copy) ──▶ [2 tablatures; first gets "Variation 1" if null; new = lowest free "Variation N"; new selected]
[n tablatures, 2 ≤ n < 8] ── add ──▶ [n+1, new selected]
[8 tablatures] ── add ──✗ (control disabled, limit message)
[n ≥ 2] ── remove(i) ──▶ [n-1]  (asks for confirmation when tablature i has notes, visible or hidden; selects min(i, n-2))
[1] ── remove ──✗ (control unavailable)
[n] ── move(i, ±1 | drag to j) ──▶ [n, reordered; selection follows the moved tablature; labels unchanged]
any ── select(i) ──▶ same list, staff shows i, the edits of the other tablatures kept
any ── Save ──▶ server decode_list: ok → stored whole, lock_version+1 | error → nothing stored, message names the tablature
```
