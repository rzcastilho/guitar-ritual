# Data model: Pro tools and copied material

**No migration.** Every entity below already exists (057, 022–025, 046, 068). This feature adds a
read-only projection of stored values and one derived list; it stores nothing new.

## 1. Account tier (existing, read only)

- `users.tier` (`:free | :pro`), written only by the team/test tooling (`POST /__test__/tier`).
- Read at write time with `Entitlements.for_user_id/1`, at mount with `Entitlements.for_scope/1`.

## 2. Pro capability (existing, in `Fretmonk.Entitlements`)

| Capability | Free | Pro | Gates |
|---|---|---|---|
| `:speed_trainer` | no | yes | Metronome "Speed trainer" mode (device only) |
| `:note_reader` | no | yes | Note Reader well (device) and turning `:note_reader` on in `blocks.tools` (server) |
| `:clip_speed` | no | yes | Clip player speed other than 1× (device only) |
| `:audio_speed` | no | yes | Audio player speed other than 1× (device only) |
| `:add_backing_audio` | no | yes | Adding or changing `exercise_audio_items` rows (server) |
| `:edit_fretboard_regions` | no | yes | `fretboard.region` of kind `frets` or `nps` (server) |
| `:edit_caged` | no | yes | `fretboard.region` of kind `caged` (server) |
| `:edit_drawings` | no | yes | `fretboard.marks` (server) |
| `:view_*` (3) | yes | yes | Not gated (display always on) |

New derived value: **locked tools** = `Entitlements.locked_tools(subject)`, the sorted list of
capability names (strings) in the Pro set and absent from the subject's set. Pro → `[]`; Free →
the eight names above. Delivered to the device (contracts/client-capabilities.md).

## 3. Pro material (projection of stored data, `Fretmonk.Exercises.ProMaterial`)

| Part | Stored in | Projection compared | A Free write may | Refused on Free |
|---|---|---|---|---|
| Audio entries | `exercise_audio_items` (`position`, `url`, `start_seconds`, `end_seconds`, `name`, `kind`, `loop`) | list of `{url, start_seconds, end_seconds, name, kind, loop}` in `position` order | keep all; remove any (new list is an order-preserving subsequence of stored); `position` renumbered | add, edit any field, reorder |
| Region | `exercises.fretboard["region"]` (`kind`, `from`, `to`, `shape`, `position`) | `whole` → `:whole` (settings ignored); `frets` → `{frets, from, to}`; `caged` → `{caged, shape, position}`; `nps` → `{nps, position}` | keep as stored; set to `whole` (removal); clear the diagram | any other non-whole value |
| Marks (drawing) | `exercises.fretboard["marks"]` (`string`, `fret`, `type`) | `MapSet` of `{string, fret, type}` | keep; remove one or all (subset of stored) | add, move, retype |

Not Pro material (free on every tier): the whole-neck region, `mode`, `root`, `scale`, `chord`,
`chord_root`, `extras`, `highlights`, `strings`, `label`, `mirrored`, `name` of the diagram,
`chords`, `clips`, `tablatures`, every other exercise field.

Baseline used by the comparison:

| Write | Baseline |
|---|---|
| `Exercises.update_exercise/4` | the stored exercise (preloaded `audio_items`, `fretboard`) |
| `Exercises.create_exercise/3` without template | empty (no audio, no diagram) |
| `Exercises.create_exercise/3` with a visible `template_id` | the team template's audio items and diagram |

Validation order in `Exercise.changeset/3`: existing casts and validations, then the 068 growth
checks, then `ProMaterial.validate(changeset, baseline, entitlements)` — a no-op for every
capability the entitlements hold. Errors: `{:audio_items, "pro.error.audio_changed"}`,
`{:fretboard, "pro.error.region_changed"}`, `{:fretboard, "pro.error.caged_changed"}`,
`{:fretboard, "pro.error.drawing_changed"}`. One invalid part refuses the whole save
(all-or-nothing, FR-010).

Read-only exercises (068) are refused before the changeset by `refuse_read_only/2`; this feature
adds no exception (FR-019).

## 4. Block tool setting (existing)

- `blocks.tools` (`{:array, Ecto.Enum}`, values in `Fretmonk.Plans.Tool`).
- Transition rules on Free for `:note_reader`: `absent → present` refused
  (`pro.error.note_reader`); `present → absent` allowed; `present` kept by every other op.
- Other tools (`:metronome`, `:tuner`, `:recorder`) unchanged on every tier.

## 5. Device state (existing stores, new field)

- Kept week (065, IndexedDB): gains optional `locked_tools: string[]`, written from
  `GET /practice/week`; absent means nothing locked.
- Pro explanation: in-memory only (`pro_tools.ts`), at most one open per page; never stored.
- Clip/audio speed and trainer settings: unchanged in-memory state; on Free speed stays 1 and the
  metronome mode stays `fixed`.

## 6. State transitions across tiers

- Pro → Free: nothing written; material displayed; locked list non-empty at next mount.
- Free → Pro: nothing written; locked list `[]` at next mount; every part editable, identical.
- Tier change during a session: the engine keeps the locked list it mounted with (FR-017).
