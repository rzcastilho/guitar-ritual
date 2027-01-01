# Research: Pro tools and copied material

Feature 069 (wave 013, item 002, pro-only-tools). Every decision below was taken from the spec, the
constitution (1.9.0), the code delivered by 057 (`Fretmonk.Entitlements`) and 068 (growth-only
lists, read-only items, `POST /__test__/tier`), and the current exercise, plan and practice code.
No item stayed NEEDS CLARIFICATION.

## R-01 One source: capabilities already in `Fretmonk.Entitlements`

- **Decision**: Read every gate from `Entitlements.capability?/2`, which already holds the eight
  Pro-only capabilities (`:clip_speed`, `:audio_speed`, `:add_backing_audio`, `:speed_trainer`,
  `:note_reader`, `:edit_fretboard_regions`, `:edit_caged`, `:edit_drawings`) and the three view
  capabilities Free keeps. Add one function, `Entitlements.locked_tools/1`, returning the sorted
  list of capability names the subject's tier lacks among the Pro ones (`[]` on Pro). This list is
  the only thing sent to the device.
- **Rationale**: FR-001, SC-010, constitution IX (one server module). 057 built the table with "no
  caller outside tests"; this feature is that caller. Sending the *locked* list (not the granted
  one) makes an absent value mean "nothing locked", which is exactly FR-018 (a device that never
  received a tier behaves as Pro).
- **Alternatives considered**: send the granted set (absence would lock everything, against
  FR-018); send the tier name and let the device map it (a second copy of the table on the device,
  against FR-001/FR-012).

## R-02 Server rule for stored Pro material: compare with what is stored

- **Decision**: A pure module `Fretmonk.Exercises.ProMaterial` projects the Pro parts of an
  exercise and checks a write against the stored projection. `Exercise.changeset/3` calls it after
  the lists and the diagram are cast, once per capability the entitlements lack:
  - audio entries (`:add_backing_audio`): each entry projected to `{url, start_seconds,
    end_seconds, name, kind, loop}`; the new list MUST be an order-preserving subsequence of the
    stored list (removal allowed, renumbering of `position` ignored; addition, edit or reorder
    refused);
  - region (`:edit_fretboard_regions` for `frets`/`nps`, `:edit_caged` for `caged`): the new
    region MUST be `whole` (any settings) or equal to the stored region by `kind` and its settings
    (`from`/`to` for `frets`, `shape`/`position` for `caged`, `position` for `nps`);
  - marks (`:edit_drawings`): the new marks, as a set of `{string, fret, type}`, MUST be a subset
    of the stored set (order never matters; `Fretboard.normalize/1` already sorts them).
  A failing check adds one changeset error on `:audio_items` or `:fretboard` with a key of the new
  `pro` Gettext domain naming the part; nothing is written because the changeset is invalid.
- **Rationale**: FR-008, FR-009, FR-010, FR-012 and the reviewer-pass comparison rules. Judging
  only the stored value means a save that re-sends Pro parts as stored is accepted whatever the
  client's format or order, and that the scale/chord part of a diagram stays free (root, scale,
  chord changes keep the region and marks as stored). The changeset path is the only write path of
  an own exercise (`create_exercise/3`, `update_exercise/4`), so the rule holds for every route
  (LiveView event, hand-made request, stale form).
- **Alternatives considered**: strip Pro fields from Free params and re-apply the stored ones
  (silently drops a stale change instead of refusing, against FR-010's "say which part"); a DB
  trigger (cannot read the tier and duplicates the rule in SQL); field-level "locked" flags on the
  rows (a migration and a second source of truth).

## R-03 Baseline of a new exercise: empty, or the team template it customizes

- **Decision**: `create_exercise/3` compares against an empty baseline, so any audio entry, a
  non-whole region or a mark is refused on Free; when `template_id:` names a visible team template
  (the customize path of `ExerciseEditorLive.load_new/2`), the baseline is that template's Pro
  material, so a customized template arrives complete.
- **Rationale**: FR-006 (template customization keeps material), FR-012 (no creation on Free).
- **Alternatives considered**: exempt every create with a `template_id` (a hand-made request could
  add audio by naming any template).

## R-04 Copies and duplicates need no gate

- **Decision**: Plan duplicate (`Plans.duplicate_plan/3`), ready-plan copy
  (`Plans.copy_ready_plan/4`), publication copy (`Plans.copy_publication/4`) and template import
  (`Templates`, `Entitlements.team_content/0`) copy rows with SQL or team input, never through
  `Exercise.changeset/3` with the user's entitlements, so they already carry every Pro part and
  every block tool unchanged (FR-006, FR-013). A test pins this. There is no "duplicate exercise"
  action in the product today; this feature does not add one (FR-022), and FR-013's exercise
  duplicate is satisfied vacuously; if one is added later it MUST copy at the row level like the
  plan copies.
- **Rationale**: FR-013 all-or-nothing copy; nothing stripped by tier.
- **Alternatives considered**: add an exercise duplicate action (new scope, not in the brief).

## R-05 Note Reader on a block

- **Decision**: In `Plans.run_op("set_tool", ...)`, turning `:note_reader` **on** for a user whose
  stored tier (`Entitlements.for_user_id/1`, read inside the op) lacks `:note_reader` returns
  `{:invalid, %{tool: "pro.error.note_reader"}}` and writes nothing; turning it off is always
  allowed; every other op leaves `block.tools` untouched, so saves for any other reason keep it.
- **Rationale**: FR-011, US2-7/8, US4-3/5. `set_tool` is the only write of `tools` from a user.
- **Alternatives considered**: refuse plans holding Note Reader on Free (breaks FR-011's "keep it").

## R-06 The device: locked list delivered with the screen, read once per mount

- **Decision**: `data-locked-tools` (JSON array) on the practice engine root (`PracticeLive`), on
  the plan board root (`PlanLive`) and on the exercise editor hooks (fretboard editor, clip and
  audio previews, audio list), and `locked_tools` in the `GET /practice/week` body (stored in the
  065 kept week, only when non-empty). The client parses it once at mount (like `maxKeptTakes`,
  068 R-08): a tier change mid-session applies at the next mount (FR-017). A missing or invalid
  value parses to the empty set (Pro, FR-018). A new client module `assets/js/pro_tools.ts` owns
  parsing and the explanation; it holds no list of capabilities per tier, only the mapping from a
  control to the capability name it asks about.
- **Rationale**: FR-012 (device takes capability from delivered entitlements), FR-017, FR-018,
  constitution I and II (no server round trip per event).
- **Alternatives considered**: a LiveView push per toggle (a round trip in practice, against II);
  reading the tier from local storage written by the client (a value kept on the device naming a
  tier, against FR-012).

## R-07 The Pro mark and the explanation (UI)

- **Decision**:
  - **Mark**: the existing Tag (02 §8, outline pill, 13 `text.secondary`) with the text "Pro" in
    both locales, placed next to the control's label; the control stays enabled and focusable (not
    `disabled`, not `aria-disabled`), with `aria-describedby` pointing at the tag.
  - **Explanation**: an Informational notice (02 §8, `accent.default` border, polite) rendered
    **inline, in the flow of the tool's own well or editor section**, right after the control. It
    is not a dialog and not an overlay, so it can never cover the timer and never traps focus. Lead
    phrase "Part of Pro" (weight 600), one sentence on what the tool does, a close button ("Close",
    icon-only with accessible name). `role="status"`; focus stays on the control that opened it.
    Escape, the close button, or activating any other control closes it; opening another closes the
    previous (one per page, held by `pro_tools.ts`); a block change or session end closes it. No
    price, no purchase, no trial link (FR-004).
  - Choosing the control calls only `pro_tools.ts`; it never calls the metronome, timer, players,
    recorder or `feature_use.ts` (FR-002, FR-003, FR-023).
- **Rationale**: FR-002, FR-003, FR-020, SC-002, SC-003; constitution V (text mark, no colour
  alone, polite announcement) and VIII (built from documented components; the two uses are
  recorded as variants in 02 §8 and per screen in 06-screens.md).
- **Alternatives considered**: a modal dialog (02 §12; traps focus and covers the timer, against
  FR-003); a toast (not a documented component, disappears on its own); a greyed control (spec
  forbids "greyed out into silence").

## R-08 Per-control behaviour on Free

- **Decision**:
  - Metronome mode (`practice/render.ts`): the "Speed trainer" radio keeps its place with the Pro
    tag; a click or Space/arrow selection is prevented (`preventDefault` before change) and opens
    the explanation; the mode stays Fixed, no engine call.
  - Clip and audio speed (`clip_player/view.ts`, `audio_player/view.ts`): the speed segmented
    control stays, labelled with the Pro tag; 1× stays selected; any other option opens the
    explanation and leaves the rate at 1. Play, pause, restart, seek and loop unchanged (FR-023).
  - Note Reader well (`practice/render.ts`, `note_reader.ts`): shown with the Pro tag; "Start Note
    Reader" opens the explanation instead of requesting the microphone. The other wells of the
    block are untouched.
  - Plan board chip `#block-note_reader` (`plan/render.ts`): when off, shown with the Pro tag and
    opens the explanation (no `set_tool` sent); when on, it can be turned off.
  - Exercise editor: audio "Add" opens the explanation instead of the inline form; existing rows
    keep play and remove, and their type toggle and loop chip are marked Pro. Fretboard region
    options Fret range, CAGED shape and Notes per string are marked Pro (Whole neck free, choosing it
    removes the region); the stored region's steppers/shape/position controls are marked Pro. Manual
    mode: the mark-type palette and "Start from current scale/chord" are marked Pro; clicking an
    existing mark removes it, Clear stays available; selecting Manual on a diagram with no marks is
    marked Pro.
- **Rationale**: US1–US5 acceptance scenarios; FR-008 (removal allowed).
- **Alternatives considered**: hide Pro controls (spec forbids).

## R-09 Refusal message keeps what was typed

- **Decision**: The editor's existing invalid-changeset path re-renders the form from the submitted
  params; the `pro` error is shown with the existing Neutral "Limit" notice pattern of 068
  (`role="alert"`, focus moved to it) with lead phrase naming the Pro part and the sentence "Remove
  it, or keep it as it was." Plan board refusals use the board's existing error line.
- **Rationale**: FR-010, constitution V (announced), consistent with 068.
- **Alternatives considered**: a new notice type (an undocumented variant).

## R-10 Concurrency

- **Decision**: No new lock. `update_exercise/4` already uses the optimistic `lock_version`: of two
  saves from the same version one wins and the other gets `{:error, :stale, latest}`. `set_tool`
  updates one row; two toggles serialize on the row.
- **Rationale**: FR-021, one of two consistent outcomes.

## R-11 Pro accounts unchanged and tier only from storage

- **Decision**: All checks short-circuit when the capability is present, and `locked_tools` is `[]`
  on Pro, so no mark, explanation or refusal is rendered (FR-015, SC-011). The tier comes from
  `Entitlements.for_user_id/1` at write time and from the mount scope for the screen; params,
  cookies and device storage are never read for it (FR-012).

## R-12 Tests

- **Decision**: ExUnit for `ProMaterial` (each comparison rule, property style over removal and
  reorder), `Exercise.changeset/3` and `Exercises` create/update on Free and Pro, `Plans` `set_tool`,
  copies carrying material, `Entitlements.locked_tools/1`, the controller body and LiveView
  renders. Vitest for `pro_tools.ts` and the metronome/player/Note Reader views on a locked list
  (no engine call, rate stays 1, mode stays fixed). Playwright, new specs named so they land in
  existing groups: `practice-metronome-pro.spec.ts` (practice-tools), `practice-pro-tools.spec.ts`
  (practice), `exercises-pro-material.spec.ts` (exercises), `fretboard-pro-material.spec.ts`
  (diagrams), `plan-pro-note-reader.spec.ts` (plans); plus extending
  `design-conformance-free-limits.spec.ts`. Accounts are placed on Free with `POST /__test__/tier`.
- **Rationale**: constitution workflow; group sizes stay within the limit (a few tests each).
