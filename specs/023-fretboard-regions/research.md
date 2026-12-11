# Research: Fretboard regions

Phase 0 of [plan.md](./plan.md). The Technical Context had no `NEEDS CLARIFICATION` left after
reading the spec, the constitution (v1.4.2) and the 022 code this slice extends
(`lib/fretmonk/exercises/fretboard.ex`, `assets/js/music/theory.ts`,
`assets/js/fretboard/{model,view,editor}.ts`, `assets/js/practice/engine.ts`). Each item below is a
design decision with the alternatives that were rejected. Numbering continues to be local to this
feature (R-01 …).

## R-01 Where the region is stored

- **Decision.** One new key `region` inside the existing `exercises.fretboard` jsonb object:
  `{"kind", "from", "to", "shape", "position"}`, all five sub-keys always present. `kind` is
  `"whole" | "frets" | "caged" | "nps"`.
- **Rationale.** 022 stores the whole configuration in one jsonb column precisely so later slices
  add keys without a schema change (022 R-01). A nested object keeps the five region values together,
  mirrors the spec's "region kind with the values it needs", and keeps the ten 022 keys untouched.
  All sub-keys always present matches the spec rule "fields that do not apply are stored as given so
  that switching back restores them" (022 R-02 precedent).
- **Alternatives.** Five flat top-level keys (`region`, `fret_from`, …): workable, but scatters one
  concept across the top level and makes "unknown keys refused" lists longer. A separate table:
  1:1 with the diagram, always read/written whole; rejected as in 022 R-01.

## R-02 Diagrams saved before this slice

- **Decision.** One migration (`mix ecto.gen.migration add_region_to_exercise_fretboards`) that
  backfills `region = {"kind":"whole","from":0,"to":17,"shape":"E","position":1}` into every
  non-NULL `fretboard` lacking it (`fretboard || jsonb_build_object('region', …)`); `down` removes
  the key (`fretboard - 'region'`). In addition, the server decoder and the client `fromPayload`
  treat an absent `region` as that default.
- **Rationale.** FR-011: old diagrams open as Whole neck with the same notes. The backfill keeps the
  stored form uniform (every key always present, 022 R-02), so `Plans.insert_copy`, the gallery and
  the practice payload, which copy the jsonb verbatim, never see two shapes. The decoder tolerance
  covers an editor tab opened before deploy whose form still posts ten keys; the client tolerance
  covers a practice page loaded before deploy and reconnecting. The tolerance accepts only *all
  five absent* (key `region` missing); a present but partial `region` object is refused.
- **Alternatives.** Tolerance only, no backfill: works, but leaves mixed stored shapes forever and
  every reader must remember the default. Backfill only: an open pre-deploy tab would fail to save
  with "invalid", a confusing error for a user who touched nothing region-related.
- **Default values chosen.** `from` 0 / `to` 17 (spec: Fret range starts at 0 and 17), `shape`
  `"E"` (the most common first CAGED shape; spec sets no default shape; any of the five is valid),
  `position` 1 (spec: position 1 is the default).

## R-03 Server validation

- **Decision.** `Fretmonk.Exercises.Fretboard.valid?/1` gains `region?/2`: `region` is a map with
  exactly the five sub-keys; `kind ∈ ["whole","frets","caged","nps"]`; `from`, `to` integers 0–17
  with `from ≤ to`; `shape ∈ ["C","A","G","E","D"]`; `position` integer 1–7. Only when
  `kind == "nps"`: `mode == "scale"`, `scale != "blues"`, and `position ≤ length(scale intervals)`
  (5 for the pentatonics, 7 otherwise). Any failure refuses the whole diagram with the existing
  single error `fretboard.error.invalid`. Normalization (`normalize/1`) leaves `region` untouched.
- **Rationale.** Exactly the clarified rule (spec "How do the stored values … interact with
  validation?", FR-010): every received value is checked whether or not it applies; the two
  scale-dependent checks apply only to Notes per string. All-or-nothing matches 022.
- **Alternatives.** Clamp or coerce bad values on the server: contradicts "the server refuses"
  and hides client bugs. Validate the region against computed notes (for example that a range holds
  notes): the spec explicitly allows empty regions ("no notes marked").

## R-04 One computing module for regions

- **Decision.** All region geometry lives in `assets/js/music/theory.ts` (the constitution's single
  music-theory module "scales, chords, degrees, CAGED, notes per string, tunings"):
  `cagedShift`, `npsAvailable`, `npsPositionCount`, `npsPattern`, `regionFrets`, `inRegion`, and
  `positions()` filters by the region. The server computes no geometry; it only validates ids and
  bounds (R-03).
- **Rationale.** Constitution stack row "Music theory": one TypeScript module shared by editor and
  session. Since the server never draws, it needs the bounds, not the shapes. The session crop
  (`crop`) already works from the marked positions, so filtering `positions()` gives FR-012 for
  free: the crop of region-filtered notes is "lowest to highest marked fret, widened to five".
- **Alternatives.** Duplicating CAGED/notes-per-string in Elixir to validate "position exists":
  only the count (5 or 7) is needed, which comes from `formulas.json` interval lengths already read
  at compile time.

## R-05 CAGED geometry

- **Decision.** `shapePitch = {C:0, A:9, G:7, E:4, D:2}`; `offset = 1` for `half_step_down`, else
  0; `shift = mod12(referenceRoot − shapePitch + offset)`; region frets `shift … shift + 4`. The
  reference root is the 022 `referenceRoot` (root in scale/chord, chord root in layers).
- **Rationale.** Spec FR-004 and the clarify-review entry verbatim. Checked: G/E → 3–7, A/A → 0–4,
  D/C → 2–6, B/A → 2–6, G/E Half-step down → 4–8, Drop D → 3–7. Maximum end fret 15, so the region
  never leaves 0–17 (edge case).
- **Alternatives.** The design picture's script (`Exercicio.dc.html`) derives each shape's window
  from the root fret on string 6/5/4 (e.g. E → r6−1…r6+2, four frets). It contradicts the spec's
  derived rule and its examples (G/E would be 2–5, not 3–7), so the spec wins; the design doc's
  § 11 is updated to the spec rule in the same PR (Principle VIII: deviation documented).

## R-06 Notes-per-string geometry

- **Decision.** Absolute pitches with MIDI-style numbers per tuning, string 6 → 1: Standard
  `40 45 50 55 59 64`, Drop D `38 45 50 55 59 64`, Half-step down `39 44 49 54 58 63` (new
  constant `OPEN_MIDI` beside `OPEN_PITCH`). For scale intervals `I` (length 7 or 5) and position
  `n`: per-string count `k` = 3 or 2; start pitch class `(root + I[n−1]) mod 12`; `f` = its lowest
  fret on string 6 (0–11). Walk upward through the scale's pitches: string 6 takes `k` consecutive
  scale pitches from `open6 + f`; each next string takes the `k` scale pitches following the last
  one of the string below; fret = pitch − that string's open pitch. If any fret falls outside
  0–17, recompute with start `f + 12`. The pattern is computed on all six strings regardless of the
  strings toggle; enabled-string filtering happens afterwards in `positions()`.
- **Verification done during planning.** An exhaustive script over 11 scales × 12 roots × every
  position × 3 tunings (2,628 patterns) found that every pattern fits at `f` or `f + 12`, never
  neither, and the widest pattern spans 7 frets. F melodic minor, position 7, Standard → start at
  fret 12, frets 11–17, three notes per string, matching US3-7. The Vitest sweep re-proves this
  (SC-001).
- **Rationale.** The spec's derived and clarify-review rules, implemented with absolute pitch so
  "rising in pitch" and the Drop D / B-string irregularities come out naturally.
- **Alternatives.** The design picture's script indexes degrees across strings by count, which is
  equivalent, but drops out-of-range notes instead of moving the whole pattern up; the spec forbids
  dropping a note.

## R-07 What Notes per string marks

- **Decision.** The NPS region is the set of (string, fret) pairs of the pattern; a marked
  position appears only if its pair is in the set. Extras (intervals added outside the scale) are
  therefore not shown under Notes per string. Highlights still apply to pattern notes. The stated
  frets are the min–max fret of the full six-string pattern (spec: strings off do not change them).
- **Rationale.** FR-005/SC-001 require every enabled string to show *exactly* 2 or 3 notes; showing
  extras inside the span would break that count. The pattern is a scale fingering; chromatic
  extras have no place in it.
- **Alternatives.** Treat NPS as a per-string fret span and show extras inside it (what the design
  picture does via `s.fAdd`): breaks the exact count. Disallow Notes per string when extras exist:
  an enabled control that changes availability for a reason the spec never lists.

## R-08 Availability and fallback as pure transitions

- **Decision.** In `assets/js/fretboard/model.ts`: `FretboardState` gains `notice:
  RegionNotice | null` (`"blues" | "chord" | "both"`), not stored. `setRegionKind`, `setFretFrom`,
  `setFretTo`, `setShape`, `stepPosition`/`setPosition` are new transitions. A shared
  `reconcileRegion(prev, next)` runs after `setMode` and `setScale`: if `kind == "nps"` and
  `npsAvailable(next)` is false → `kind = "whole"` and `notice` = the reason; if still available
  and `position > npsPositionCount` → `position = 1`. Selecting Notes per string with a stored
  position beyond the count also resets it to 1. Any region transition clears `notice`; the hook
  drops it on unmount. Fret setters keep `from ≤ to` by moving the other bound (FR-003).
- **Rationale.** 022 keeps every rule as a pure, table-tested transition (Vitest) and the hook only
  renders. Because the fallback changes the serialized config, the existing dirty-by-value check
  counts it as an unsaved change automatically (spec clarify-review).
- **Alternatives.** Rendering-time fallback (draw Whole neck but keep `nps` stored): the server
  would then refuse the save (R-03), and the user would not learn why.

## R-09 Fret range input

- **Decision.** Two steppers as in the design picture (`−` and `+` buttons, 44 pt), with the value
  as an `<input type="number" inputmode="numeric" min="0" max="17" step="1">` between them so it can
  also be typed. On `change`: empty or non-integer text → reverted to the current value; integers
  are clamped to 0–17; then the `from ≤ to` rule applies. Arrow keys on the input step by one (native
  behavior); the `−`/`+` buttons are disabled at the bounds with the reason in their name.
- **Rationale.** Spec US1-5 and clarify-review ("typed values are kept within 0 to 17 …
  non-integer input is not accepted … the keyboard step is one fret"); the picture shows steppers.
  Combining both satisfies the spec and keeps the picture's layout.
- **Alternatives.** Stepper with a static value (the picture verbatim): no typing, contradicts
  US1-5. A `<select>` of 18 frets: heavier on a phone and not in the picture.

## R-10 Editor rendering of the region

- **Decision.** The editor board still draws frets 0–17. Cells outside the region (fret range,
  CAGED frets, or for Notes per string the pattern's min–max frets) get `data-outside="true"`, take a
  new token `opacity.fret-outside` (0.35) and carry no notes; their accessible name becomes
  "String B, fret 13, outside the region". A region hint line `#fretboard-region-hint` under the
  region controls states "Frets {from}–{to}" (or "Frets 0 to 17" text for Whole neck, as in the
  picture's `regionHint`) and is `aria-live="polite"`; the fallback notice `#fretboard-region-notice`
  is `role="status"`. The status line gains the " · Frets {from}–{to}" suffix (FR-009).
- **Rationale.** Spec: "frets outside the region are visibly de-emphasized and carry no notes, and
  the region's frets are stated"; de-emphasis by opacity plus text, so nothing depends on color
  (Principle V). A dedicated token, not a reuse of `opacity.string-off`, keeps the meaning separate
  (Principle VIII: new value goes to `tokens.json` first, then into both `tokens.css` copies, as in
  022's recorded departure — no token generator exists).
- **Alternatives.** Crop the editor too: the spec explicitly keeps the whole neck in the editor.

## R-11 Practice, copies, gallery, library

- **Decision.** No server change beyond R-02/R-03: `Fretboard.to_payload/2` already sends the whole
  stored map plus the tuning; `Plans.insert_copy/2` and `Gallery` copy the jsonb verbatim; the
  library text stays "fretboard". The session uses region-filtered `positions()` and the unchanged
  `crop()`, so it shows the cropped window and "Frets {from}–{to}", and the no-diagram notice when
  nothing is marked (FR-012, FR-013).
- **Rationale.** Smallest change; the session stays offline-capable because everything is computed
  from the `load` reply already in memory (Principle I).
- **Alternatives.** Send precomputed positions from the server: duplicates theory and adds payload.

## R-12 Catalog and language

- **Decision.** New client catalog keys under `fretboard.region.*` (labels, kinds, shapes, position
  stepper names, fallback notices for blues/chord/layers, unavailable reasons, hint texts, outside
  name) and `fretboard.preview_frets` / `fretboard.preview_empty_frets` with plurals, in `en.json`
  and `pt-BR.json`. "CAGED" stays in English in both languages (design 04-patterns § musical terms).
  Shape letters C A G E D are notation, not catalog text.
- **Rationale.** Principle V: no hard-coded text, PT and EN with plurals; the `catalog.test.ts`
  parity test catches missing keys.
- **Alternatives.** Server Gettext for these strings: the controls are rendered client side by the
  hook, as in 022.

## R-13 Tests

- **Decision.** Vitest: exhaustive CAGED sweep (12 × 5 × 3) and NPS sweep (11 scales × 12 roots ×
  positions × 3 tunings: every enabled string shows exactly k notes within 0–17); transition tables
  for every fallback and position-reset rule; view tests for `data-outside`, hint, notice, status
  suffix. ExUnit: region validation table (each refusal in FR-010, the absent-region default, the
  partial-region refusal), migration backfill/rollback, save/reopen and copy. Playwright: a new
  `fretboard-region.spec.ts` for the user stories, plus additions to the a11y (keyboard walk, axe,
  announcements), layout (320 pt scroll boxes, 44-pt targets), save (reopen, leave guard) and
  practice (crop) specs.
- **Rationale.** Constitution: server domain logic and the music-theory module need automated tests
  including the acceptance scenarios.
