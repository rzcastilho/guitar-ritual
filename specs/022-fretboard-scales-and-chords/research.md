# Research: Fretboard scales, chords and degrees

Phase 0 of [plan.md](./plan.md). Each entry records a decision, why it was chosen and what was
rejected. The spec has no open `NEEDS CLARIFICATION`; the entries below settle the technical
unknowns that the spec leaves to the plan. Every decision builds on the 021-tablature precedent
(`specs/021-tablature/research.md`) so the exercise save, recovery, stale-tab and leave-guard paths
stay the same.

## R-01 Storage: one nullable `fretboard` `jsonb` column on `exercises`

- **Decision**: Add a single column `exercises.fretboard jsonb NULL`. `NULL` means Blank (no
  diagram, FR-001/FR-017); a non-null value is the whole normalized configuration object
  ([data-model.md](./data-model.md) § 1). A `CHECK` keeps it `NULL` or a JSON object.
- **Rationale**: At most one diagram per exercise, always read and written whole with the exercise
  row, so the existing `lock_version` (stale-tab warning, EC-2.9) and the all-or-nothing Save
  (EC-2.10) cover it with no new code. Later slices (003 fret regions, 004 manual drawing) add
  keys to the same object without another migration. `NULL` default gives every existing exercise
  and team template "Blank" with no data migration.
- **Alternatives rejected**: (a) A `fretboard_diagrams` table with a foreign key: an extra query on
  the editor, the practice `load` and the plan copy, and a second row to keep in the same
  transaction, for a strictly 1:0..1 value. (b) Ten scalar columns: every later slice would add
  columns and `CHECK`s; the configuration is only ever used whole. (c) `embeds_one` with an Ecto
  embedded schema: the normalization (R-04) needs the interval formulas anyway, and a plain map
  validated by a pure module mirrors `Tablature` exactly, with byte-equal stored values.

## R-02 Configuration shape and identifiers

- **Decision**: The stored object always carries every key, whatever the mode:
  `mode`, `root`, `scale`, `chord`, `chord_root`, `extras`, `highlights`, `strings`, `label`,
  `mirrored`. Roots and intervals are integers 0–11 (pitch class from C, semitones from the
  (chord) root). Scale, chord, mode and label are lowercase snake_case ids taken from the
  design-system catalog keys (`docs/system-design/strings.en-US.json`): modes `scale`, `chord`,
  `both` (catalog `editor.fretboard.mode.both`, the spec's "layers"); scales `major`, `dorian`,
  `phrygian`, `lydian`, `mixolydian`, `minor`, `locrian`, `harmonic_minor`, `melodic_minor`,
  `minor_pentatonic`, `major_pentatonic`, `blues`; chords `major`, `minor`, `diminished`,
  `augmented`, `sus2`, `sus4`, `maj7`, `dom7`, `min7`, `half_dim`, `dim7`, `min_maj7`, `maj6`,
  `min6`, `add9`, `dom9`; labels `interval`, `note`. `strings` is a list of six booleans, string 1
  (highest) first. `extras` and `highlights` are stored sorted and unique.
- **Rationale**: The spec requires that fields that do not apply to the current mode be "stored
  as given so that switching back restores them"; sending all keys always is the simplest way to
  meet it and lets validation be a fixed key set (exactly like `Tablature.decode/1`). Integers
  make validation and transposition trivial and keep the value independent of locale and spelling
  (note names are a display concern, always sharps per the clarification).
- **Alternatives rejected**: Note-name strings ("C#") for roots: spelling is a display concern
  and would invite flat/sharp aliases the server must also reject. Optional keys per mode: makes
  "stored as given" ambiguous and validation conditional.

## R-03 One formula table shared by the TypeScript theory module and the server

- **Decision**: The scale and chord formulas (interval sets plus spelling overrides) live in one
  data file, `assets/js/music/formulas.json`. `assets/js/music/theory.ts` imports it (esbuild and
  Vitest load JSON; `resolveJsonModule` is already on) and is the only place that computes notes,
  labels, families, positions, counts and crops. The server module `Fretmonk.Exercises.Fretboard`
  reads the same file at compile time (`@external_resource`), and uses only the id lists and the
  interval *sets*, for validation and normalization.
- **Rationale**: The stack requires one shared music-theory TypeScript module used by editor and
  session; the server still has to refuse unknown ids and normalize extras/highlights against the
  base (spec clarification "What does the server accept?"). Reading the same file means the two
  sides cannot drift. The release `Dockerfile` copies `assets` before `mix compile`, so the file is
  present when the server compiles.
- **Alternatives rejected**: (a) Duplicate formula tables in Elixir with a parity test: two
  sources of truth that a later edit can split. (b) Server accepts the client value unnormalized:
  violates the spec's server-is-source-of-truth rule (Principle II). (c) Server calls Node: a
  runtime dependency for a few dozen integers.

## R-04 Validation and normalization on Save

- **Decision**: `Fretboard.put_change/2` decodes the hidden form value (JSON string, or map in
  context calls), validates every key ([data-model.md](./data-model.md) § 3), refuses the whole
  save with `{:fretboard, "fretboard.error.invalid"}` on any violation, and otherwise stores the
  normalized form: extras minus base; highlights ∩ (base ∪ extras); root (0) added to highlights.
  `"blank"` (or an absent diagram) stores `NULL`. Unknown keys — including `region`, `frets`,
  `caged`, `manual`, `notes_per_string` — are refused. A `label` other than `"interval"` or
  `"note"` is refused (constitution V overrides FR-7.18).
- **Rationale**: Mirrors `Tablature.put_changes/2`: one generic message, since only a tampered
  client can reach it. Normalization is idempotent, so a client that already normalizes (it does,
  R-06) sends exactly what is stored and the dirty check stays byte-stable.
- **Alternatives rejected**: Silently dropping unknown keys: would accept a future-slice payload
  from an old server without storing it, losing data without warning.

## R-05 Editor: a client hook inside the exercise form, explicit Save

- **Decision**: A new `FretboardEditor` hook (`assets/js/fretboard/editor.ts`) owns
  `#fretboard-editor` with `phx-update="ignore"` inside `#exercise-form`. It renders the "What to
  show" segmented control, roots, scale/chord pickers, the degree grid, shortcuts, string chips,
  note-text control, mirror toggle, the fretboard, legend and status line, all client side. It
  writes the serialized configuration into a hidden input `exercise[fretboard]` (`"blank"` when
  Blank) and dispatches `fm:fretboard-change` on the form so `ExerciseEditor` re-runs its
  dirty check — the same pattern as `fm:tablature-change`. The LiveView drops `fretboard` from
  `validate` params (like `tablature`), recovers it on remount, and pushes `fretboard:stored` after
  a save or Overwrite so the hook adopts the normalized value.
- **Rationale**: SC-003 (≤ 0.2 s) and the stack row "client components with immediate response"
  rule out a server round trip per click; the hidden input reuses Save, Save-as-new, Overwrite,
  failure retry, form recovery and the leave guard unchanged (021 R-03/R-04).
- **Alternatives rejected**: LiveView-rendered fretboard (`phx-click` per degree): a round trip per
  change, and 108 positions re-diffed on every click. `pushEvent` at Save time: a second write path.

## R-06 Client model: pure configuration transitions

- **Decision**: `assets/js/fretboard/model.ts` holds `FretboardConfig` plus pure transitions
  (`setMode`, `setRoot`, `setScale`, `setChord`, `setChordRoot`, `toggleExtra`, `toggleHighlight`,
  `highlightFamily`, `highlightAll`, `clearExtras`, `addSeventh`, `toggleString`, `setLabel`,
  `toggleMirror`) that all end in `normalize()` — the same rules as the server (R-04). The model
  also keeps the last non-blank configuration so Blank → other mode restores unsaved choices; the
  first non-blank pick uses the default configuration (C major scale, root highlighted, six
  strings on, interval text, not mirrored; layers chord defaults to major on the scale root).
- **Rationale**: Every spec rule about shortcuts and carry-over becomes a Vitest table row
  (Principle VII, workflow gate on client tests); the view only renders.
- **Alternatives rejected**: Mutating DOM state directly: untestable without a browser.

## R-07 Theory computations (in `music/theory.ts`)

- **Decision**: Add to the existing module:
  - `OPEN_PITCH[tuning]`: pitch classes of strings 1→6 — Standard `[4,11,7,2,9,4]`, Drop D
    `[4,11,7,2,9,2]`, Half-step down `[3,10,6,1,8,3]`.
  - `noteName(pc)`: sharps only via catalog keys `note.c` … `note.b`.
  - `intervalLabel(semitones, spelling)`: default labels `1 ♭2 2 ♭3 3 4 ♭5 5 ♭6 6 ♭7 7`, with the
    formula's overrides (Lydian 6→♯4, augmented 8→♯5, dim7 9→♭♭7, add9/9 2→9). In layers the
    chord's overrides apply; columns that only the scale holds use the default labels (the scale's
    own spelling is relative to the scale root, not the chord root).
  - `family(label)`: root for 1; third for ♭3, 3; fifth for ♭5, 5, ♯5; seventh for ♭♭7, ♭7, 7;
    other for everything else.
  - `positions(config, tuning)`: for frets 0–17 on enabled strings, every position whose interval
    from the (chord) root is shown, tagged `chord | scale | extra`, with its label, family,
    highlighted flag and note name. Chord wins over scale on the same position.
  - `count(positions)` = number of positions; `crop(positions)` = the widening rule
    (hi − lo + 1 < 5 ⇒ hi = lo + 4; hi > 17 ⇒ 13–17); `diagramName(config)` for the status line.
- **Rationale**: SC-001 is a pure table (12 × 12 + 12 × 16 × 3 tunings) checked exhaustively in
  Vitest against independently written pitch sets.
- **Alternatives rejected**: A third-party theory library (tonal.js): a new dependency whose
  spelling rules differ from the clarification table and still need the overrides.

## R-08 Fretboard rendering: DOM grid following design 03 § 11

- **Decision**: `assets/js/fretboard/view.ts` renders the neck as a CSS grid of 6 × 18 cells
  (strings × frets 0–17) inside a well, using `el()` like `tablature/staff.ts`, with the anatomy of
  `docs/system-design/03-domain-components.md` § 11: string 1 at the top, 1 pt string lines in
  `color.instrument.string`, fret dividers in `color.instrument.fret`, the nut in
  `color.instrument.nut`, fret numbers 3, 5, 7, 9, 12, 15, 17 (every fret when ≤ 9 are shown) in
  `font.size.diagram`, string names in a 28 pt column (editor). Notes are 2 pt-bordered circles:
  highlighted = filled with `color.degree.{root,third,fifth,seventh,other}` and `text.on-accent`
  text; plain = `degree.note-fill` + `degree.note-border`; layer = `degree.note-fill` +
  `degree.layer-border` + `degree.layer-text`, smaller. Editor density: fret height 36, note 24,
  layer note 18, text 10, min width 780 with horizontal scroll in its own box; session density:
  fret height 26, note 20, text 9, panel width. Off strings get `opacity.string-off`. Mirroring
  reverses the fret order (numbers follow) with CSS `order`, so text stays upright. The legend below
  lists only the mark types present. The same renderer has an editor mode and a read-only session
  mode (crop + `role="img"`).
- **Rationale**: Cells are text-bearing DOM nodes, so legibility, contrast and accessible names
  come for free, and the same code serves editor and session (identical colors/text/orientation,
  FR-018).
- **Alternatives rejected**: Canvas: no accessible text, no tokens. SVG: workable, but the
  tablature precedent and token-driven CSS are simpler with DOM cells.

## R-09 Keyboard and assistive technology

- **Decision**: Editor fretboard = one tab stop: a focusable container (`tabindex="0"`,
  `role="group"`, named by the section heading) whose `aria-activedescendant` points at the
  focused position; each position is an element with an id and an `aria-label` such as "String B,
  fret 13, C, third" or "String B, fret 13, empty" (string names from the tuning, family names from
  the catalog). Arrow keys move a visible inset focus (Up toward string 1, Down toward string 6,
  Left/Right by fret, swapped when mirrored). Activation does nothing in this slice. Design 03
  § 11 describes "each fret is a button"; the spec's keyboard clarification (one tab stop, no
  action in this slice) wins and § 11 is updated in the same PR (R-15). Every other control is a `<button>` with `aria-pressed`
  for toggles; unavailable grid buttons are `disabled` with a reason in the name (catalog). A
  polite status line announces the status text. The session fretboard is one `role="img"` with
  `aria-label` from catalog `fretboard.diagram` (name, frets, count).
- **Rationale**: Matches the spec's keyboard clarification and design 04 grid pattern; one tab
  stop keeps 108 positions from flooding the tab order.
- **Alternatives rejected**: One button per position (108 tab stops) and `role="grid"` with
  per-cell focus: heavier, and positions have no action yet.

## R-10 Tuning: shared by the tablature control, owned by the form

- **Decision**: The tuning control stays in the Tablature section (021). Its confirmation now runs
  when the tablature has notes **or** the fretboard mode is not Blank. The tablature editor asks
  the form: `#exercise_fretboard` value ≠ `"blank"`. The dialog text key is chosen from three
  catalog keys (tablature only / fretboard only / both). After a confirmed (or unneeded) change
  the tablature editor dispatches `fm:tuning-change` with the new tuning; the fretboard hook
  recomputes immediately. Cancel changes nothing, so the diagram stays.
- **Rationale**: One tuning per exercise (spec Key Entities); keeping one control avoids two
  sources of the same field. A DOM event keeps the two hooks decoupled.
- **Alternatives rejected**: Moving tuning to a new "Instrument" section: a layout change not in
  the design system pictures. Fretboard hook polling the hidden input: misses the warning flow.

## R-11 Practice: payload, tool tab and offline

- **Decision**: `Plans.day_blocks/…` adds `fretboard: nil | %{…config, tuning}` to each block (the
  stored map plus the exercise tuning; `nil` when the column is `NULL`). `session.ts` gains
  `PracticeBlock.fretboard`, `BUILT_TOOLS` adds `"fretboard_scales"`, and `toolTabs` offers it
  whenever the block has the tool on (with or without a diagram — the panel shows the notice when
  there is no diagram or zero notes, FR-019, linking to `/exercises/:id/edit`). The engine's
  `toolsView` builds the fretboard panel with the read-only view. Nothing is fetched per block, so
  the diagram stays offline once the `load` reply is in memory (Principle I).
- **Rationale**: Same channel as the tablature (021 R-09); zero new requests.
- **Alternatives rejected**: Sending precomputed positions from the server: duplicates theory on
  the server and grows the payload ~10×.

## R-12 Plan screen tool toggle

- **Decision**: `Fretmonk.Plans.Tool` `@settable` becomes `[:metronome, :fretboard_scales]`. The
  Plan screen block editor renders a second `chip tool-toggle` button `#block-fretboard`
  ("Fretboard & scales") next to `#block-metronome`; `board.ts` generalizes `toggleMetronome` to
  `toggleTool(tool)` that enqueues the existing `set_tool` op. No server protocol change.
- **Rationale**: The `set_tool` op and `Block.tools` already store the value (spec clarification).
- **Alternatives rejected**: A new op: unnecessary.

## R-13 Library, summary and copy

- **Decision**: List queries add `has_fretboard: not is_nil(e.fretboard)`;
  `material_text/3` composes "videos · tablature · fretboard" through catalog keys. The plan copy
  (`Plans.insert_copy/2`) and `Gallery.locked_templates` select and write `fretboard` with the
  other tablature fields; `jsonb` is copied by value, so copies are independent. Team templates
  stay `NULL` (`template_changeset/2` does not cast it).
- **Rationale**: 021 R-10/R-11 precedent; FR-020/FR-024.

## R-14 Catalog and Gettext

- **Decision**: The app catalog (`assets/js/i18n/locales/{en,pt-BR}.json`) uses snake_case
  namespaces, unlike the camelCase design catalog, so the design keys are carried over under a
  `fretboard.*` namespace with the design catalog's English text: `fretboard.mode.*`,
  `fretboard.scale.*`, `fretboard.chord.*`, `fretboard.note.*` (sharps), `fretboard.quick.*`,
  `fretboard.degrees.*`, `fretboard.legend.*` (adding `third`, `fifth`, `seventh`, which the design
  catalog lacks but FR-009 lists), `fretboard.label.*`, `fretboard.family.*` (for position names),
  `fretboard.preview` / `fretboard.preview_empty` with `one`/`other` plurals for the count,
  `fretboard.name.*` templates, `fretboard.diagram`, `fretboard.frets`, `fretboard.empty` (session
  notice + edit link) and `tablature.warning.tuning_{fretboard,both}`. The existing
  `practice.tool.fretboard_scales` text becomes "Fretboard & scales" (spec wording). Interval
  symbols (1, ♭3, ♯5, ♭♭7, 9 …) are language-neutral notation kept in `formulas.json`, the same way
  021 kept string names in `theory.ts`. Server strings (section heading, hint, error, summary row,
  library material text `exercise.material.*fretboard*`, Plan screen chip `plan.block.fretboard`)
  go in Gettext with pt-BR `.po`. `catalog_coverage_test.exs` and `catalog.test.ts` cover both
  locales.
- **Rationale**: Principle V.

## R-15 Design system and tokens

- **Decision**: Use the existing tokens: `--fm-color-degree-{root,third,fifth,seventh,other,
  note-fill,note-border,layer-border,layer-text}`, `--fm-color-instrument-{string,fret,nut}`,
  `--fm-font-size-diagram`, `--fm-font-size-diagram-small`, `--fm-opacity-string-off`,
  `border-width.emphasis` and `size.target-compact`. The fretboard has no size tokens yet, so add
  `size.fretboard-fret-height` (36), `size.fretboard-fret-height-session` (26),
  `size.fretboard-note` (24), `size.fretboard-note-session` (20), `size.fretboard-layer-note` (18),
  `size.fretboard-min-width` (780), `size.fretboard-string-label` (28), `size.degree-grid-label`
  (84), `size.degree-grid-min-width` (720) and `size.degree-swatch` (16) to
  `docs/system-design/tokens.json`. There is no generator (019 research), so the same
  `--fm-size-*` lines are written by hand into `docs/system-design/tokens.css` and
  `assets/css/tokens.css`; `design_tokens_test.exs` keeps the two byte-identical. The degree grid
  follows § 12 (Show row states "scale"/"chord"/"extra"/"+", Highlight row with a 16 pt swatch,
  44 pt buttons per Principle V; the 40 pt exception in 04 § 4.2 does not apply to grid buttons and is
  removed there in this PR). Selection is `bg.selected` with an `accent.default` border.
  § 11–12 (one tab stop, no no-text mode, legend third/fifth/seventh) and `06-screens.md` (editor
  and session states built in this slice; manual and regions marked as later slices) are updated
  in the same PR.
- **Rationale**: Principle VIII.

## R-16 Logging and privacy

- **Decision**: Add `"fretboard"` to `:filter_parameters`; extend the log sentinel test. The
  configuration contains no free text.
- **Rationale**: Principle IV; 021 precedent.

## R-17 Testing strategy

- **Decision**: ExUnit for `Fretboard` (decode/validate/normalize table, formula file parity),
  context save/stale/ownership, migration, copy independence, `day_blocks` payload, list
  `has_fretboard`, plan `set_tool` for `fretboard_scales`; LiveViewTest for the section, forged
  values and recovery. Vitest for `music/theory` (exhaustive SC-001 table), `fretboard/model`
  (every shortcut and carry-over rule), `fretboard/view` (labels, legend, crop, mirror, aria),
  `fretboard/editor`, `practice/session` `toolTabs`, and the tuning-confirm rule. Playwright specs
  for editor, save/reopen, practice (incl. offline), plan toggle, accessibility/keyboard and
  320/1440 layout.
- **Rationale**: Constitution quality gates; every spec scenario maps to an automated check.
