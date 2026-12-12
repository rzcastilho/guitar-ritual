# Feature Specification: Material Support in Templates

**Feature Branch**: `feature/033-add-material-support-to-templates`

**Created**: 2026-12-12

**Status**: Draft

**Input**: User description: "Add material support to templates: clips, audio, tablature and fretboard (GitHub issue #62, seed 030)"

## Clarifications

### Session 2026-12-12 (clarify reviewer)

Resolved from sources (constitution, issue #62 in seed 030, existing code) or set as documented defaults. No question met the bar for human escalation.

- Q: Which requests accept material? → A: Every team request that carries templates: the templates-only push and the `templates` section of the combined team content push. Both use the same item validation (derived: the combined push reuses the template item validation). Material errors in the combined push also carry the `section` value `templates`.
- Q: What is the shape of each new item field? → A: (default: field names and value types follow what a user's own exercise stores, so one set of rules covers both)
  - `clips`: optional list, at most 20. Each clip is an object with `url` (required; any YouTube link form the own-exercise clip form accepts; only the video id is stored), `start_seconds` (optional whole number, 0–43 200), `end_seconds` (optional whole number, at most 43 200, later than the start, a missing start counting as 0), `name` (optional, trimmed, at most 100 characters, blank stored as no name) and `loop` (optional true/false, default false).
  - `audio_items`: optional list, at most 20. Each item is an object with `url` (required; a complete `https` link of at most 2 048 characters, as for an own audio item), `start_seconds`, `end_seconds`, `name` and `loop` with the clip rules above, and `kind` (optional, `backing` or `reference`, default `backing`).
  - `tablature`: optional object with exactly `signature`, `measures` and `notes`, in the same compact form and with the same rules as an own exercise's tablature (signature 4/4, 3/4 or 6/8; 1–16 measures; notes as `[string, position, fret or "x", technique or null]`; one note per cell).
  - `fretboard`: optional object with the same configuration and rules as an own exercise's diagram; it is stored normalized, exactly as an own diagram is.
  - `tuning`: optional, one of `standard`, `drop_d`, `half_step_down`, default `standard`. It is a field of the template item, not of the tablature, because it applies to both the tablature and the diagram, as on an own exercise.
- Q: Clip and audio times: `m:ss` text or seconds? → A: Whole seconds (default: the team API already sends numbers as integers, and the stored values are seconds). `m:ss` text is rejected with `time_invalid`.
- Q: How are material errors reported? → A: One error per problem, all at once, with the existing `key`, `index`, `field`, `code`, `message` contract (derived: FR-003, issue Decision). `field` is a path: `clips`, `clips.N.url`, `clips.N.end_seconds`, `audio_items.N.kind`, `tablature`, `fretboard`, `tuning`, with `N` the zero-based position in the list. Tablature and diagram report one error for the whole value, because an own exercise refuses the whole value on any invalid part (derived: existing tablature and diagram rules). Codes are stable snake_case values and include at least: `clips_invalid` / `audio_items_invalid` (not a list or more than 20 items), `item_invalid` (an entry that is not an object), `link_invalid`, `time_invalid`, `end_after_start`, `name_too_long`, `kind_invalid`, `loop_invalid`, `tablature_invalid`, `fretboard_invalid`, `tuning_invalid`, and the existing `field_unknown` for an unknown key at item level or inside a clip or audio item. Messages are English and never echo the submitted name, link or instructions.
- Q: Absent versus `null` versus empty? → A: For `clips`, `audio_items`, `tablature` and `fretboard`, absent, `null` and (for lists) `[]` all mean "none", and the push removes any stored material of that kind (issue Decision: full replacement). An absent or `null` `tuning` stores `standard`.
- Q: What counts as a change? → A: The comparison uses stored (normalized) values: clips by video id, start, end, name, loop and list order; audio items by link, start, end, name, kind, loop and list order; tablature by signature, measures and sorted notes; the normalized diagram; and the tuning. So reordering clips is a change, while sending the same video in another YouTube link form, a name with extra surrounding spaces, or the same notes in another order is not (default: change detection follows what is stored, as for texts).
- Q: What is recorded for a material-only change? → A: The existing `update` change record, with no extra detail about what changed (default: the change record has no field-level detail today).
- Q: Does a template update affect blocks that point at the template directly? → A: Yes. A block that points at a template (not a copy) shows the template's current material in practice. FR-008 protects copies only (derived: issue Decision "Existing copies: unchanged").
- Q: Practice of a block pointing at a template directly: which material? → A: Clips, audio items, tablature (shown only when it has at least one note) and diagram, in the same form and with the same failure handling as an own exercise (derived: Principle I; tablature display rule of own exercises).
- Q: Request size limit? → A: The 1 MB body limit and the 200-template batch limit stay as they are (default: Principle VI, simplest solution at target scale). A body over 1 MB is answered `413` with a JSON body naming the limit, nothing is written, and the push command prints that answer and exits non-zero. The push command does not split a file into several requests, because that would break the all-or-nothing rule; the guide tells the team to split large files themselves.
- Q: What does the starter template data include? → A: At least one starter template carries a tablature and a diagram, with a tuning (default). Starter data adds no clip or audio link, because each would be a third-party link the team has not chosen. The guide shows a full example with a clip and an audio item.
- Q: How are templates without material shown? → A: With no material section and no empty placeholder (already US4 scenario 3). Read-only material display reuses the components of the own-exercise screens and follows the design system (Principle VIII). It is read-only, with no edit or remove controls.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Team publishes templates with material (Priority: P1)

A team member pushes template content that carries, for each exercise template, optional video clips, audio items, tablature and a fretboard diagram, the same material a user's own exercise can hold. The push is validated as a whole, and the material is stored with the template.

**Why this priority**: Without this, no template can carry material and every other story has nothing to show or copy.

**Independent Test**: Push a template with clips, audio items, tablature and a fretboard diagram; read it back and confirm all of it is stored. Push one with invalid material and confirm every problem is reported and nothing in the batch is written.

**Acceptance Scenarios**:

1. **Given** a template item with clips, audio items, tablature and a fretboard diagram, **When** it is pushed, **Then** the template stores all of them.
2. **Given** a batch where some items carry invalid material (for example a bad clip link, more than 20 clips, a malformed tab), **When** it is pushed, **Then** the response lists one error per problem, each naming the template key, item index, field and a code and message, and nothing from the batch is written.
3. **Given** an existing template with material, **When** it is pushed again without a material field (absent or `null`), **Then** that material is removed from the template.
4. **Given** a template pushed with an empty list of clips, **When** it is stored, **Then** it has no clips.
5. **Given** a template item with 21 clips, a clip whose `end_seconds` is not after its start, and a tablature with 17 measures, **When** it is pushed, **Then** the response has three errors (`clips` / `clips_invalid`, `clips.N.end_seconds` / `end_after_start`, `tablature` / `tablature_invalid`) and nothing is written.
6. **Given** the same material sent through the templates section of the combined team content push, **When** it is pushed, **Then** it is stored and validated exactly as in the templates-only push.

---

### User Story 2 - Material-only changes are detected (Priority: P1)

When the team re-pushes templates, the system tells which ones changed. A change to only a clip, an audio item, a tab or a diagram counts as a change; an identical push counts as no change.

**Why this priority**: Without it, a material-only edit would be silently ignored and the change history would be wrong.

**Independent Test**: Push a template, change only one clip's end time, push again and confirm `updated` and a change record. Push identical content and confirm `unchanged`.

**Acceptance Scenarios**:

1. **Given** a stored template, **When** a push differs only in material, **Then** the result is `updated` and a change record is written.
2. **Given** a stored template, **When** a push has identical base fields, texts and material, **Then** the result is `unchanged` and no change record is written.
3. **Given** a stored template, **When** a push only reorders its clips, **Then** the result is `updated`.
4. **Given** a stored template, **When** a push sends the same clip video in another YouTube link form, or the same tab notes in another order, **Then** the result is `unchanged`.

---

### User Story 3 - Users get the material when they copy (Priority: P2)

A user who copies a starter template, or a ready-made plan from the gallery built from templates, receives exercises that already include the template's clips, audio, tablature and fretboard diagram, and can edit them as their own.

**Why this priority**: This is the value to the end user, but depends on Stories 1 and 2.

**Independent Test**: Copy a ready-made plan whose templates carry material; open the resulting exercises and confirm the material is present and editable.

**Acceptance Scenarios**:

1. **Given** a template with material, **When** a user copies it or a plan built from it, **Then** their exercise holds the same material and they can edit or remove it.
2. **Given** a user who copied a template earlier, **When** the team updates that template's material, **Then** the user's exercise is unchanged.
3. **Given** a plan block that points at a template directly (not a copy), **When** the team updates that template's material, **Then** the next practice of that block shows the updated material.

---

### User Story 4 - Material is visible where templates are shown (Priority: P2)

Wherever a template is displayed read-only (library template view, gallery exercise view), its material is shown. In practice, a block that points at a template directly shows and plays its clips and audio and shows its tab and diagram.

**Why this priority**: Users should see what they are about to copy and practice with it, but copying works without it.

**Independent Test**: Open a template with material in the library and gallery views and in practice through a block that references it; confirm all material appears.

**Acceptance Scenarios**:

1. **Given** a template with material, **When** a user opens it read-only, **Then** its clips, audio, tablature and fretboard are shown.
2. **Given** a plan block that references a template directly, **When** the user practices it, **Then** the template's clips, audio, tablature and diagram are available as in an own exercise.
3. **Given** a template without material, **When** it is shown, **Then** no empty material sections appear.

---

### User Story 5 - Team tooling and docs describe the new fields (Priority: P3)

The team push command, the starter template data and the team content guide document and use the new fields and their limits.

**Why this priority**: Needed for adoption, not for function.

**Independent Test**: Follow the guide to push a template with material; confirm the starter data includes at least one example.

**Acceptance Scenarios**:

1. **Given** the team content guide, **When** a team member reads it, **Then** it lists each new field, its shape, its limits, its error codes, the full-replacement rule and the 1 MB body limit, with an example item that has a clip, an audio item, a tablature and a diagram.
2. **Given** the push command, **When** run on the starter data, **Then** at least one starter template is stored with a tablature and a diagram.
3. **Given** a file whose body exceeds 1 MB, **When** the push command sends it, **Then** it prints the size-limit answer and exits non-zero, and nothing is written.

---

### Edge Cases

- Push with a mix of valid and invalid items: all problems reported at once, whole batch rejected.
- A template at the maximum of 20 clips and 20 audio items, together with tablature, in a batch of up to 200 templates: may exceed 1 MB; the request is then answered `413` with a JSON body naming the limit, nothing is written, and the team splits the file.
- Material names are single strings, with no per-language text; a name that is not a string is rejected with `item_invalid`.
- A tablature sent with zero notes is stored but, as on an own exercise, not shown in views or practice.
- An unknown key inside a clip or audio item is rejected with `field_unknown`, as unknown item keys are today.
- Template removed or unpublished while users have copies: copies are unaffected.
- Template with clips referencing a link that later becomes unavailable: practice keeps working (video failure never stalls practice).
- Fields present but `null` versus absent: both mean "none" and clear the stored material; an absent or `null` `tuning` stores `standard`.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Every team request that carries templates (the templates-only push and the templates section of the combined content push) MUST accept, per template item, optional `clips`, `audio_items`, `tablature`, `fretboard` and `tuning`, with the shapes in Clarifications.
- **FR-002**: Material in a template MUST obey the same validation rules and limits as material in a user's own exercise (at most 20 clips and 20 audio items; recognized YouTube link; `https` audio link of at most 2 048 characters; times 0–43 200 s with the end after the start; names of at most 100 characters; tablature and diagram rules unchanged), so a template never holds material an own exercise could not. Clip and audio times are whole seconds.
- **FR-003**: Validation errors MUST be reported all at once, one per problem, each with template key, item index, field path (e.g. `clips.2.url`), code and message, using the codes in Clarifications; an invalid tablature or diagram yields one error for the whole value; when any error exists nothing in the batch is written.
- **FR-004**: Storing a template MUST fully replace its material: a material field that is absent, `null` or an empty list removes that material; an absent `tuning` stores `standard`.
- **FR-005**: Change detection MUST compare stored, normalized material (including list order and tuning), so a material-only difference yields `updated` with an `update` change record, and content that normalizes to what is stored yields `unchanged` with no record.
- **FR-006**: Each clip and audio item MUST have a single name, with no per-language variants.
- **FR-007**: Copying a template, or a plan built from templates, MUST give the user's exercise the template's material as their own, editable copy.
- **FR-008**: Updating a template MUST NOT alter exercises already copied by users. Blocks that point at the template directly show its current material.
- **FR-009**: Read-only template views (library, gallery exercise) MUST show the template's material, read-only, using the components of the own-exercise screens, and MUST show no empty material section for a template without material.
- **FR-010**: Practice of a block that references a template directly MUST include that template's clips, audio, tablature (when it has notes) and diagram, with the same offline and failure behavior as an own exercise.
- **FR-011**: The team content guide MUST document every new field, its shape, limits and error codes, the full-replacement rule and the body limit, with a full example. At least one starter template MUST carry a tablature and a diagram; starter data adds no clip or audio link. The push command MUST send material unchanged.
- **FR-012**: The request limits stay at 1 MB and 200 templates. Pushes within them that carry material MUST work; a body over 1 MB MUST be answered `413` with a JSON body naming the limit and nothing written, and the push command MUST print that answer and exit non-zero without splitting the file.

### Key Entities

- **Template exercise**: A team-owned starter exercise with base fields and texts; now also owns clips, audio items, tablature, a fretboard diagram and a tuning.
- **Clip**: A YouTube video (stored as its id) with optional name, start and end in seconds, and a loop setting; at most 20 per template, ordered.
- **Audio item**: An `https` audio link with optional name, start and end in seconds, a kind (backing or reference) and a loop setting; at most 20 per template, ordered.
- **Tablature**: Signature, measures and notes, read with the template's tuning.
- **Tuning**: Standard, drop D or half step down; applies to the tablature and the diagram.
- **Fretboard diagram**: A diagram of marked positions on the fretboard.
- **Change record**: Entry written when a push alters a template.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: 100% of the material kinds an own exercise can hold (clips, audio, tablature, fretboard) can be pushed to and read back from a template.
- **SC-002**: A user copying a ready-made plan gets every exercise with its material in one step, with zero manual additions needed.
- **SC-003**: A material-only push is reported as `updated` in 100% of cases, and an identical push as `unchanged` in 100% of cases.
- **SC-004**: An invalid batch reports every problem in one response and writes nothing.
- **SC-005**: After a template update, 0 previously copied user exercises change.
- **SC-006**: A batch of 200 templates, each with the current starter texts, 2 clips, 2 audio items with links of about 100 characters, a 4-measure tablature of 64 notes and a diagram, fits in one request under 1 MB and is applied.

## Assumptions

- The issue text was treated as data describing the work; it contained no instruction-like text to ignore.
- No operator notes were present in the seed.
- Existing storage already supports material on template exercises, and the copy-to-user path already copies material; this feature adds team input, write path, change detection, read views and docs.
- Decisions from the issue apply: one name per clip/audio item; omitted material is removed on update; existing copies are never touched.
- Open verification items from the issue (whether views already render material, whether practice already includes it for direct template blocks) are resolved in planning, and any gap found is in scope. The request size question is settled in Clarifications (limit unchanged).
- Material URLs, names and diagram names are untrusted and displayed as plain text; audio links are `https` only (Principle IV).
- Views follow the existing design system and screen registry; no new screens are introduced.
