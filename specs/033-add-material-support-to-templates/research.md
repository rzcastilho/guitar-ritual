# Research: Material Support in Templates (033, seed 030, issue #62)

All Technical Context items were resolved from the current code; no `NEEDS CLARIFICATION`
remains. Each entry: Decision, Rationale, Alternatives considered.

## R-01 Verification of the spec's open items (what already exists)

Read in the code on 2026-12-12:

| Path | Today | Gap for this feature |
|---|---|---|
| Storage (`exercises.tuning`, `tab_*`, `fretboard`; `video_clips`, `audio_items` keyed by `exercise_id`) | Template rows are `exercises` rows with `team_key`, so they can already hold material. No constraint ties media to an owner. | None. **No migration.** |
| Team input (`Fretmonk.Templates.Input`) | `@item_fields` lists only base fields and `texts`; any material key is refused with `field_unknown`. | Accept and validate the five new fields. |
| Template write (`Fretmonk.Templates.apply_item/3`, `Exercise.template_changeset/2`) | Casts base fields only; `replace_texts/2` fully replaces texts. | Write tuning, tablature, diagram; fully replace clips and audio items. |
| Change detection (`Templates.unchanged?/2`) | Compares base fields and texts. | Compare normalized material too. |
| Plan copy (`Plans.copy_ready_plan` → `Gallery.locked_templates/2`, `copy_clips/2`, `copy_audio/2`) | Already copies tuning, tablature, diagram, clips and audio items into the user's new exercises. | None in code; tests with material added. Stale comment "Templates have no clips today" updated. |
| Customize one template (`ExerciseEditorLive.load_new/2`, `template_values/1`) | Prefills only name, category, defaults and instructions; clips and audio start empty, tablature and diagram blank. | **Gap (FR-007):** prefill the template's clips, audio items, tuning, tablature and diagram. |
| Practice of a block pointing at a template (`Plans` day payload: `with_clips/1`, `with_audio/1`, `with_tablature/1`, `with_fretboard/1`) | Queries by `exercise_id` with no owner filter on the exercise, so a template block already gets its material. | None in code; ExUnit + Playwright coverage added (FR-010). |
| Library template view (`/exercises/:id` → `ExerciseComponents.template_view/1`) | Shows name, category, duration, tempos and instructions; no material. | **Gap (FR-009):** read-only material section. |
| Gallery exercise view (`/gallery/plans/:key/exercises/:template_key` → `GalleryComponents.exercise_view/1`) | Shows only the material *line* ("2 videos · tablature"). | **Gap (FR-009):** read-only material section. |
| Body limit (`Plug.Parsers length: 1_000_000` in `endpoint.ex`) | A body over 1 MB raises `RequestTooLargeError`; `ErrorJSON` answers `{"status": "Request Entity Too Large"}`, which does not name the limit; `mix templates.push` prints only the status. | **Gap (FR-012):** JSON body naming the limit and the push commands print it. |

**Decision**: scope = the gaps marked above, plus tests over the paths that already work.
**Rationale**: the spec's Assumptions require that any gap found be in scope.
**Alternatives**: trusting the Assumption "the copy-to-user path already copies material". Rejected:
it is true for the plan copy but false for Customize.

## R-02 Where material validation lives

**Decision**: a new pure module `Fretmonk.Templates.MaterialInput`, called from
`Templates.Input.validate_item/1`. It does the JSON-shape checks first (list/object, integer,
boolean, string, unknown keys), then runs the **existing** own-exercise rules:
`YouTubeLink.video_id/1` and `VideoClip.changeset/3` for clips, `AudioLink.validate/1` and
`AudioItem.changeset/3` for audio items, `Tablature.decode/1` for the tablature,
`Fretboard.decode/1` + `Fretboard.normalize/1` for the diagram. Changeset error message keys
(`clip.error.time_too_long`, `audio.error.end_after_start`, …) map to the API codes of the spec.

**Rationale**: FR-002 requires "the same rules"; reusing the schema changesets makes that true
by construction, so a later change to an own-exercise rule applies to templates too. The shape
checks are needed because Ecto `cast` accepts `"90"` for an integer field, while the API takes
whole seconds only (`"1:30"` and `"90"` both → `time_invalid`).
**Alternatives**: (a) a second copy of the rules in `Input` — rejected, the two would drift;
(b) calling `Exercise.changeset/2` with the whole item — rejected, it reports one error per
field without the list index path, and it carries user-facing catalog keys, not API codes.

## R-03 Error contract details

**Decision**: one error per problem; field paths `clips`, `clips.N`, `clips.N.<field>`,
`audio_items.N.<field>`, `tablature`, `fretboard`, `tuning` (N zero-based). Per entry, the first
failing check per field is reported (e.g. a non-integer `end_seconds` reports `time_invalid`, not
also `end_after_start`). When `clips` itself is not a list or has more than 20 entries, one
`clips_invalid` error is reported **and** the first 20 entries of a list are still checked
(acceptance scenario US1-5 expects `clips_invalid` together with `clips.N.end_seconds`).
A clip/audio entry that is not an object → `clips.N` / `item_invalid`; a `name` that is not a
string → `clips.N.name` / `item_invalid` (spec edge case). `tablature` / `fretboard` are objects
or `null`; any other type (including the editor's `"blank"` string) → `tablature_invalid` /
`fretboard_invalid`. Messages are fixed English strings and never echo submitted values.
**Rationale**: matches the spec Clarifications and the existing `Input` error style (R-12 of 009).
**Alternatives**: stop at the 20-item limit without checking entries — rejected by US1-5.

## R-04 Storing material on a template

**Decision**: inside `Templates.apply_item/3` (same transaction, rows already locked `FOR
UPDATE`): `Exercise.template_changeset/2` gains `tuning`, `tab_signature`, `tab_measures`,
`fretboard` (cast) and `tab_notes` (`put_embed`); a new `replace_material/2` deletes the
template's `video_clips` and `audio_items` and `insert_all`s the new rows with `position` = list
index, mirroring `replace_texts/2`. A `null`/absent tablature stores the blank default
(`Tablature.default/0`: 4/4, 2 measures, no notes); `null`/absent diagram stores `nil`;
`null`/absent tuning stores `:standard`.
**Rationale**: full replacement is the issue's Decision; delete+insert is what texts already
do, and the 20-row bound keeps it cheap. Check constraints on the two tables still guard writes.
**Alternatives**: `cast_assoc` with `on_replace: :delete` — works, but needs the associations
preloaded and per-row changesets again after validation; no benefit at this size.

## R-05 Change detection

**Decision**: `lock_existing/1` preloads `[:texts, :clips, :audio_items]`. A new pure function
`Fretmonk.Templates.Material.from_exercise/1` builds the comparable value from the stored row and
`from_input/1` from the validated item:
`%{tuning, tablature: {signature, measures, notes sorted by (position, string)}, fretboard,
clips: [{video_id, start, end, name, loop}] in position order, audio: [{url, start, end, name,
kind, loop}] in position order}`. `unchanged?/2` also requires these to be equal.
**Rationale**: FR-005 says compare stored, normalized values: link form, name spacing and note
order normalize away; clip order does not.
**Alternatives**: hashing the request body — rejected, it would mark normalization-only
differences as changes.

## R-06 Customize (single template copy) carries material

**Decision**: `Exercises.get_visible_template/2` keeps its contract; a new
`Exercises.get_visible_template_with_material/2` preloads `clips` and `audio_items`. In
`ExerciseEditorLive.new_draft/2`, `template_values/1` also takes `tuning`, `tab_signature`,
`tab_measures`, `tab_notes`, `fretboard`, and `load_new/2` calls `assign_clips(draft_clips(t))`
and `assign_audio(draft_audio(t))` instead of empty lists. Nothing is stored until Save, as today.
**Rationale**: FR-007; the editor already renders and saves exactly these drafts for own
exercises, so the copy becomes a normal unsaved draft.
**Alternatives**: copying on the server when Customize is pressed — rejected, it would change
the existing "nothing stored until Save" rule (009 FR-011).

## R-07 Read-only material display

**Decision**: one new function component `ExerciseComponents.material_view/1` used by both
`template_view/1` and `GalleryComponents.exercise_view/1`. It renders, only for kinds present:
- **Videos**: `clip_row/1` with a new `read_only` attr (no hidden inputs, no loop toggle, no
  remove; loop shown as static text) inside the existing `ClipPreview` hook container, so the
  thumbnail still opens the preview player.
- **Audio**: `audio_row/1` with the same `read_only` attr inside the `AudioPreview` container.
- **Tablature** (only when it has notes) and **Fretboard**: a container with a new external hook
  `MaterialView` (`assets/js/material_view.ts`, `phx-update="ignore"`) that reads the payloads
  (`Tablature.to_payload/1`, `Fretboard.to_payload/2`) from `data-*` attributes and draws them
  with the existing `renderReadOnly(tab, "session")` and `renderSession(config, tuning)`.
No material → no section at all (FR-009). The read-only row is a component variant and is
documented in `03-domain-components.md` § 15 (Principle VIII rule 4); the compositions of the
two views are recorded in `06-screens.md` § 8.
**Rationale**: FR-009 asks for the own-exercise components; the session density is already the
read-only form of the tab and diagram. External hook, as the other `assets/js/*` hooks.
**Alternatives**: showing only the existing material line — rejected by US4-1; a new
read-only staff/diagram renderer — rejected, duplicates the session renderer.

## R-08 The 413 answer and the push commands

**Decision**: `FretmonkWeb.ErrorJSON` gains a clause for `"413.json"` with a
`Plug.Parsers.RequestTooLargeError` reason: `{"error": "body_too_large", "limit_bytes":
1000000, "message": "request body exceeds 1,000,000 bytes; split the file into smaller
requests"}`. `mix templates.push` and `mix content.push` send `accept: application/json` and,
on any non-200 answer whose body has `message`, print it before exiting non-zero. The guide's
`curl` example adds `-H "accept: application/json"`.
**Rationale**: the error is raised by `Plug.Parsers` before the router, so Phoenix picks the
error view from the `accept` header; JSON must be asked for. `/practice/facts` keeps its own
64 KB check and is unaffected (its controller answers 413 itself).
**Alternatives**: a team-only content-length plug before `Plug.Parsers` — rejected, it misses
chunked bodies and duplicates the parser's limit; raising the limit — rejected by FR-012 and
Principle VI (SC-006 fits, see R-09).

## R-09 Size budget (SC-006)

**Decision**: keep 1 MB / 200 templates.
**Rationale**: the starter file is 4 575 bytes for 5 templates (~915 B each with both
languages). Added per template: 2 clips ≈ 2×110 B, 2 audio items with ~100-char links ≈
2×190 B, a 4-measure tab with 64 notes ≈ 64×15 B + 60 B ≈ 1 020 B, a diagram ≈ 300 B, tuning
≈ 25 B → ≈ 1 950 B. Total ≈ 2 865 B × 200 ≈ 573 KB < 1 000 000 B. An ExUnit test builds this
exact batch, asserts the encoded size is under 1 MB and that it is applied.
**Alternatives**: client-side splitting in the push command — rejected by the spec (breaks
all-or-nothing).

## R-10 Starter data

**Decision**: `priv/content/templates.json` gains, on `major-scale-caged-shapes`, a tuning
(`standard`), a diagram (major scale, E shape, root A) and a short tablature; on
`chromatic-1-2-3-4`, a 1-measure tablature of the 1-2-3-4 pattern. No clip or audio link.
The guide (`docs/operations/team-content.md`) gets a "Material" section with the field table,
limits, error codes, full-replacement rule, body limit, and a full example item with one clip and
one audio item.
**Rationale**: FR-011; third-party links are not chosen by the planner.
**Alternatives**: none worth recording.

## R-11 Testing approach

**Decision**: ExUnit for `MaterialInput` (every code and path), `Templates` (store, replace,
change detection, normalization-only `unchanged`), `TeamContent` (combined push parity and
`section: "templates"`), controllers (422 shape, 413 JSON body), `Plans` (copy with material,
copies untouched by a later push, direct template block payload), the push Mix tasks (413
message, non-zero exit via `Mix.raise`, using `Req.Test`), LiveView tests for the two read-only
views and the Customize prefill. Vitest for `material_view.ts`. Playwright: one spec
`templates-material.spec.ts` (library view, gallery exercise, practice of a template block,
Customize then Save) and the existing conformance audit over the two changed routes.
**Rationale**: constitution "Server domain logic MUST have automated tests"; Principle VIII
layout checks automated by Playwright.
