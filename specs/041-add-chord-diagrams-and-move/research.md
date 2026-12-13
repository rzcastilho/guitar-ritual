# Research: Chord Diagrams and Material/Tools Split

**Feature**: 041-add-chord-diagrams-and-move | **Date**: 2026-12-13 | **Spec**: [spec.md](spec.md)

Every Technical Context item of [plan.md](plan.md) is resolved below. Each entry gives the
decision, why it was chosen and what was rejected. Code references are to the current tree
(`main` at `c4f7ef2` plus the 041 spec commits).

---

## R-01 Where chords are stored

**Decision**: one new column `exercises.chords`, `jsonb NOT NULL DEFAULT '[]'`, mapped in
`Fretmonk.Exercises.Exercise` as `field :chords, {:array, :map}, default: []`. A database check
keeps it an array of at most 12 elements:
`jsonb_typeof(chords) = 'array' AND jsonb_array_length(chords) <= 12`. The migration is generated
with `mix ecto.gen.migration add_chords_to_exercises`.

**Rationale**:
- A chord has no identity outside its exercise. It is never addressed alone, never linked and
  always saved as part of the exercise's all-or-nothing Save (C-9). The list is replaced whole.
  The same reasoning made the fretboard diagram a jsonb column
  (`20261210193602_add_fretboard_to_exercises.exs`).
- The `DEFAULT '[]'` gives every existing exercise an empty list in the same statement, with no
  backfill (FR-004).
- Copy paths that use `insert_all` or raw SQL (`Plans.insert_copy/3`, `copy_blocks`) copy a jsonb
  value by value, so every copy is independent of its source (C-16).
- Account deletion already cascades exercise rows, and the chords go with the row.

**Alternatives considered**:
- *A `exercise_chords` table, like `video_clips` and `audio_items`*. Rejected: it would need
  position bookkeeping, `cast_assoc` and `on_replace: :delete`, plus one extra copy step in each of
  the roughly ten copy paths (`copy_clips` and `copy_audio` show the cost). Nothing queries chords
  across exercises.
- *`embeds_many :chords`*. Rejected: the six-string structure with conditional fields (row and
  finger only when fretted) is awkward to express as nested embedded changesets. The shared
  client/server validation is simpler as pure functions on plain maps, which is the
  `Fretmonk.Exercises.Fretboard` pattern the codebase already uses.

## R-02 Stored shape of one chord

**Decision**: a map with string keys, in this exact key set (see data-model.md § 1.2):

```json
{
  "name": "Am",
  "starting_fret": 1,
  "strings": [
    {"state": "muted"},
    {"state": "open"},
    {"state": "fretted", "row": 2, "finger": 2},
    {"state": "fretted", "row": 2, "finger": 3},
    {"state": "fretted", "row": 1, "finger": 1},
    {"state": "open"}
  ],
  "barre": null
}
```

- `strings` always has six entries, ordered from the 6th string to the 1st.
- `row` is relative to `starting_fret` (1–5). The real fret is `starting_fret + row − 1` (C-1).
- `finger` is present only on a fretted string. It is 1–4 or absent (C-3).
- `barre` is `null` or `{"row": 1..5, "from": 6..2}`. `from` is the real string number where the
  barre starts, and the barre always runs to the 1st string.

**Rationale**:
- The export must show "six string states 6th → 1st with optional finger, optional barre" (C-16).
  Self-describing objects make the stored value, the client payload and the export one shape, so no
  translation layer is needed.
- Real string numbers in `barre.from` read naturally in the export. The client converts them to
  its 0-based index internally.

**Alternatives considered**:
- *The editor source's packed arrays* (`s: [-1,0,2,2,1,0]`, `fg: [...]`, `barre: {row, from: index}`).
  Rejected: magic numbers (−1 for muted) would leak into the export and the snapshot, and two
  parallel arrays can disagree.
- *A `"base"` key name*. Rejected in favour of `starting_fret`, the spec's term.

## R-03 Server validation and error model

**Decision**: a pure module `Fretmonk.Exercises.Chords` (`lib/fretmonk/exercises/chords.ex`)
mirrors `Fretmonk.Exercises.Fretboard`:

- `decode/1` accepts a JSON string or a list of maps and returns `{:ok, [chord]}` or `:error`.
- `normalize/1` trims the name and drops absent keys.
- `valid_chord?/1` applies every rule of FR-002, in this order:
  - the exact key set;
  - name trimmed, 1–30 codepoints (`String.length/1`);
  - `starting_fret` an integer in 1–15;
  - six strings, each one of the three states;
  - rows in 1–5;
  - finger in 1–4, and only on a fretted string;
  - barre `nil` or row 1–5 and from 2–6;
  - at least one fretted string or a barre.
- `put_change/2` writes the normalized list, or adds one changeset error.
- `count/1` returns the list length.

`Exercise.changeset/2` gains `put_chords/1` after `put_fretboard/1`. A missing `"chords"` key
leaves the stored list untouched, the same convention as fretboard and tablature. Errors go to the
`errors` gettext domain:
- `chords.error.invalid` for any malformed chord;
- `chords.error.limit` for more than 12 chords.

The client prevents both, so they reach a user only through a tampered or stale client. The
editor shows them in the existing form error slot.

**Rationale**:
- The rules are small and deterministic.
- One module serves every server entry point: the exercise Save, the team template input
  (`Templates.MaterialInput`), the gallery and team copies (already-valid data) and the
  test-support seeding.
- The names `editor.chords.error.name` and `editor.chords.error.empty` stay client-only, because
  only the editor can report "which" problem in time (C-7).

**Alternatives considered**: a per-chord, per-field server error. Rejected: the client validates
before a chord can join the list, so a server error means a broken client, and one message is
enough (the fretboard uses `fretboard.error.invalid` the same way).

## R-04 Client module layout and the editor hook

**Decision**: a new folder `assets/js/chords/`:

| File | Responsibility |
|---|---|
| `model.ts` | Types (`Chord`, `StringState`, `Barre`, `Draft`). `blank()`, `validateDraft()` (returns `"name" \| "empty" \| null`, in that order), `toStored()`/`fromStored()`, the C-2 transitions (`pressCell`, `pressMarker`, `setFinger`, `setStartingFret`, `toggleBarre`, `setBarreRow`, `setBarreFrom`), list operations (`add`, `replace`, `move`, `remove`), `MAX_CHORDS = 12`, `MAX_NAME = 30`, `sameChords()`. |
| `presets.ts` | The seven preset shapes of C-11, transcribed from `Exercicio.dc.html` lines 1110–1118 into the R-02 shape. |
| `alt.ts` | `chordAlt(chord)`, which builds the C-13 text from `chord.alt*` keys and `format.ordinal` (`assets/js/i18n/format.ts`). |
| `view.ts` | `renderChordBox(chord, size)` for the `small`, `session` and `editor` sizes. It returns a `figure` with `role="img"` and `aria-label=chordAlt(chord)`, and an SVG with `aria-hidden="true"`. `renderChordRow(chords, size)` builds the wrapping row. |
| `editor.ts` | The `ChordEditor` hook: drawing well, interactive box, list and error region. |

The hook follows the `FretboardEditor` contract (`assets/js/fretboard/editor.ts`):
- It is mounted on `#chord-editor` with `phx-update="ignore"`, and its initial list comes from
  `data-initial`.
- It writes the list (only the list, never the draft) as compact JSON into the hidden input
  `#exercise_chords` (`name="exercise[chords]"`).
- On every change it dispatches a bubbling `fm:chords-change` event whose `detail` is
  `{draftTouched: boolean}`.
- It listens for the server's `chords:stored` event. On that event it adopts the stored list,
  resets the draft to blank, leaves edit mode and clears `draftTouched`.

**Rationale**:
- The pattern is proven by the tablature and fretboard editors: the editor never waits on the
  server (constitution stack row "Tablature and fretboard editors") and saves through the
  exercise's explicit Save (C-9).
- Keeping the draft out of the hidden input guarantees "a draft never added is discarded on Save
  and on reload" (C-9).

**Alternatives considered**:
- *LiveView-rendered editor with `phx-click` per cell*. Rejected: 30 cells plus 6 markers would
  each cost a server round trip, against the constitution's immediate-response rule for these
  editors.
- *Putting presets in `assets/js/music/`*. Rejected: presets are fixed fingerings copied from the
  design, not theory computation. The single music-theory module (scales, chords as intervals) is
  not involved, because chord boxes carry no pitch logic (standard tuning only, no sound, spec
  Assumptions).

## R-05 "Unsaved" for draft-only changes

**Decision**: `ExerciseEditor` (`assets/js/exercise_editor.ts`) computes dirtiness as follows:
- The baseline comparison gains `chordsDirty`: the hidden input against the baseline's `"chords"`,
  using `sameChords`.
- A `chordDraftTouched` flag, set from the `fm:chords-change` detail, also makes the editor dirty.

`baseline_json/1` in `ExerciseEditorLive` adds `"chords"`. Both the leave guard and the sticky
"unsaved" state therefore see preset, name, fret, cell, finger and barre edits as unsaved (C-9),
even before the chord is added. After Save, `chords:stored` clears the flag, and the draft is
discarded as C-9 requires.

**Rationale**: the editor source sets "unsaved" in `put` for every draft change. A baseline-only
comparison would miss draft edits because the stored list did not change.

**Alternatives considered**: serializing the draft into the form. Rejected: Save would then have to
strip it, and the stale-tab "recover" path would resurrect it.

## R-06 The chord box renderer and design tokens

**Decision**:
- **One SVG renderer, three sizes** (FR-010). Size is a class (`chord-box--small`, `--session`,
  `--editor`). Geometry comes from CSS custom properties bound to `--fm-*` tokens:

  | Size | Width | Row height | Note diameter | Finger type |
  |---|---|---|---|---|
  | small | 150 | 30 | 22 | 12 |
  | session | 190 | 38 | 26 | 14 |
  | editor | up to 300 | 44 | 28 | 14 |

  Fixed proportions: line 2, nut 5, barre 62 % of the note height, name 17, caption 12.
- **Token check.** Implementation first checks `docs/system-design/tokens.json` for existing
  values. Any size with no token (for example `chord.width.small`, `chord.row.session`,
  `chord.note.editor`, `chord.nut`) is added to `tokens.json` under a `chord` group and
  regenerated into `tokens.css` (Principle VIII). Colours use only
  `--fm-color-border-neutral-emphasis`, `--fm-color-text-primary`,
  `--fm-color-text-secondary`/`-tertiary`, `--fm-color-bg-page` and, in the editor ring only,
  `--fm-color-accent-default`. No data colour.
- **Interactive box in the editor.** The SVG draws the grid. Over it, a CSS grid of native
  `<button type="button">` elements sits in DOM order: 6 markers, then 5 rows × 6 strings, from
  the 6th to the 1st (C-12).
  - Each button is at least 44 × 44.
  - At 320 wide the columns shrink (`minmax(0, 1fr)`) while the row height stays 44 (C-14), so
    no horizontal scroll appears.
  - Each button exposes `aria-pressed` and gets its accessible name from `editor.chords.cell` /
    `editor.chords.cell.marked` / `editor.chords.string.*`.
- **Read-only boxes.** These are a `figure[role=img]` with the C-13 label. The name is visible
  text inside `aria-hidden` (the label already contains it), so it is not read twice.

**Rationale**: one component with variants is what FR-010 and Principle VIII rule 4 ask for. The
SVG gives exact geometry at every size, and native buttons over it give keyboard and touch
behaviour for free (C-12, no arrow-key grid required).

**Alternatives considered**:
- *Canvas*. Rejected: no DOM for buttons or focus, and it is harder to test in happy-dom.
- *Pure CSS boxes*. Rejected: the barre pill under the notes and the shortened fret lines are
  fiddly in CSS, and the SVG matches the design source, which draws SVG.

## R-07 Tools: storable, settable and readable values

**Decision**: `Fretmonk.Plans.Tool` changes as follows:
- `@values [:metronome, :tuner, :fretboard_scales, :recorder]` is unchanged. The values stay
  storable: the Ecto.Enum keeps loading old rows, and the database check
  `plan_blocks_tools_valid` (`20261208011352_create_plans.exs:68`) is untouched (C-17: rows are not
  rewritten).
- `@settable [:metronome, :tuner, :recorder]`. This is the model's settable set (C-19), so
  `run_op("set_tool")` refuses `fretboard_scales` with the existing `plan.error.tool_unavailable`.
- A new `@readable [:metronome, :tuner, :recorder]`, with:
  - `readable/0`;
  - `readable(tools)`, which keeps the readable values in `@readable` order from a list of atoms
    or strings and drops everything else, including unknown strings.

`readable/1` is applied on **every read path** (C-17 list):

| Read path | Location | Change |
|---|---|---|
| Practice payload | `Plans.day_blocks/2` (`plans.ex:208`) | `tools: Tool.readable(b.tools)` after the query |
| Plan block editor payload | `Plans.block_view` (`plans.ex:1318`) | same |
| Plan duplicate | `copy_blocks/2` raw SQL (`plans.ex:459`) | `array_remove(tools, 'fretboard_scales')` |
| Block duplicate | `plans.ex:1084` | `Tool.readable/1` |
| Copy of a ready (team) plan or a publication | `Plans.insert_copy/3` (`plans.ex:693`) | `Tool.readable/1` |
| Gallery locked blocks | `Gallery.locked_blocks` (`gallery.ex:495-500`) | `Tool.readable/1` replaces `String.to_existing_atom` mapping |
| New snapshots | `Snapshot.block/2` (`snapshot.ex:213`) | `Tool.readable/1` |
| Existing snapshots read | `Snapshot.tools/1` (`snapshot.ex:195`) | filter by `Tool.readable()`, no longer `Tool.values()` |
| Snapshot "has changes" comparison | `publications.ex:291,487` | compare against `Snapshot.readable(publication.content)` |
| Data export | `DataExport.block/2` (`data_export.ex:260`) | `Tool.readable/1` |
| Test-support seeding | `test_support_controller.ex:846` | still accepts `fretboard_scales`, so e2e can seed legacy rows |

`Snapshot.readable/1` drops legacy tool strings from a stored document. It exists so that an
untouched plan published before this feature, with a block holding `fretboard_scales`, keeps
comparing equal to its fresh build. A fresh build no longer emits that value, and without the
helper the comparison would wrongly report "Unpublished changes".

**Rationale**: one function owns "what may be read". Every path calls it, and one unit test per
path pins C-17. Nothing is rewritten, as 03 §29 states: "need no migration beyond ignoring it".

**Alternatives considered**:
- *A data migration removing `fretboard_scales` from `plan_blocks.tools` and snapshots*. Rejected
  by C-17: it is destructive and it changes publication content, which 038/040 treat as frozen.
- *Removing `:fretboard_scales` from the Ecto.Enum*. Rejected: loading an old row would raise.

## R-08 Plan block editor chips (client)

**Decision**: in `assets/js/plan/`:
- Remove `fretboardButton` and `#block-fretboard` (`render.ts:130,247`).
- Remove `fretboard_scales` from `model.ts:67` and `board.ts:301,334,720`.
- Add a `PLAN_TOOL_CHIPS: ToolKey[] = ["metronome"]` constant, the built tools offered as chips.

The block editor renders chips from that constant, so wave 007 adds `"tuner"` and `"recorder"` by
editing one line (C-19). A block whose stored tools contain a non-offered value never shows it,
because the server already filters it (R-07). The client model also ignores unknown values
defensively. The catalog key `plan.block.fretboard` is removed from gettext
(`FretmonkWeb.FretboardCatalog`) and from the client locales once unused (FR-019).

**Rationale**: C-19 asks to "offer only built tools" with no placeholder. A single constant keeps
the wave-007 change trivial.

**Alternatives considered**: rendering tuner and recorder chips disabled. Rejected by C-19.

## R-09 Session tools card: wells, no tabs

**Decision**: rewrite `renderToolsColumn` (`assets/js/practice/render.ts:228`) to render all
switched-on built tools at once (FR-014, FR-020, 03 §27):
- Card `#practice-tools` with:
  - header h2 `practice.tools.heading`;
  - note `practice.tools.note`;
  - a wrapping row `#practice-tool-wells`. Each well is `#practice-tool-{tool}` (`bg.page`,
    `border.subtle`, `radius.lg`, padding 20) with an h3 tool name. Layout: `display:flex;
    flex-wrap:wrap; gap:16`, each well `flex: 1 1 300px; max-width: 520px`, equal height through
    `align-items: stretch`. These are token-bound values (spacing and size tokens; any missing
    token is added under the `tool` group per Principle VIII).
- With no tools, the header stays, followed by one sentence:
  `practice.tools.none` / `practice.tools.none_with_video`, kept as today.
- `ToolKey` becomes `"metronome" | "tuner" | "recorder"`.
- `TOOL_ORDER` and `BUILT_TOOLS` (`session.ts:257-262`) become `["metronome","tuner","recorder"]`
  and `["metronome"]`.
- `toolTabs` is renamed `blockTools`.
- The engine drops `selectedTool`, the tab code, `fretboardView` and the `BuiltTool` union member
  `fretboard_scales`.
- `fromPayload` in `session.ts:121` ignores tool strings outside `ToolKey`.

The `06-screens.md` §8 "Practice" sentence about tabs is replaced with the 03 §27 reading (C-18).

**Rationale**: 03 §27 is explicit. With at most three tools, wells at a 300 base fit one row at
1440 and stack on a phone.

**Alternatives considered**: keeping tabs from two tools on. Rejected by C-18 and FR-020.

## R-10 Session material card: fixed order, fretboard as material

**Decision**: `Material` (`assets/js/practice/material.ts`) gains two blocks in a fixed DOM order.
The order is tablature, chords, fretboard, clips, audio (FR-013):

| Block | Heading id | Host id | Content |
|---|---|---|---|
| tablature | `#practice-material-tablature-heading` | `#practice-tablature-host` | existing |
| chords | `#practice-material-chords-heading` | `#practice-chords` | well with `renderChordRow(chords, "session")`, gaps 20 × 32 |
| fretboard | `#practice-material-fretboard-heading` | `#practice-fretboard-host` | `renderSession(config, tuning)` from `assets/js/fretboard/view.ts`, unchanged ids inside |
| clips | existing | existing | existing |
| audio | existing | existing | existing |

Rules for the card:
- It shows when the block has any of the five kinds.
- The single-kind or multi-kind heading logic (`material.ts:177-186`) gains `chords` and
  `fretboard`.
- A block whose exercise has no diagram shows **no** fretboard block. There is no empty notice and
  no generic scale (FR-013, spec US2 scenario 3).
- `fretboard.empty` and `fretboard.edit_link` are removed from the client catalog if no other
  caller remains.

Each render is wrapped in `try/catch`, so a drawing error never reaches the timer (Principle I).
`PracticeBlock` gains `chords: Chord[]`. The server adds `chords: e.chords` to the `day_blocks`
select (`plans.ex:219`).

There is no generic fallback scale in the current code. The empty notice is the only fallback and
it goes away. The spec's "generic fallback scale is removed" is satisfied because no fallback is
shown at all.

**Rationale**: these are the design's material order and rules. Everything is already in memory
at session load, so it works offline (Principle I).

## R-11 Copy and serialization paths

**Decision**: chords are added beside `fretboard` in every path the Phase-0 survey found:

| Path | Location | Change |
|---|---|---|
| Customize a template (prefill) | `ExerciseEditorLive.template_values/1` (`:124`) | `chords: template.chords` |
| Editor initial and recovery | `chords_initial/2`, `recovered_chords/1`, `baseline_json/1` | new, like the fretboard ones |
| Save result | `attempt_save/3` | `push_event("chords:stored", %{value: ...})` next to `fretboard:stored` |
| Validate | `without_hook_fields/1` | also drops `"chords"` |
| Read-only template or gallery views | `Exercises.material_payloads/1` (`exercises.ex:152`), `material_view/1` (`exercise_components.ex:407`) | `chords` payload and a `#template-material-chords` part drawn by the `MaterialView` hook |
| Gallery plan copy | `Plans.insert_copy/3` exercise rows (`plans.ex:660`) | `chords:` |
| Gallery or team sources | `Gallery.locked_templates/2` (`gallery.ex:520`), `Snapshot.template/1` (`:136`) | `chords` (snapshot: `exercise["chords"] \|\| []`) |
| Publication build | `Snapshot.exercise/2` (`:218`) | `"chords"` key **only when non-empty** (R-12) |
| Snapshot detail | `Snapshot.detail_exercise/1` (`:178`) | `material.chords` count |
| Data export | `DataExport.exercise/2` (`data_export.ex:122`) | `{"chords", e.chords}`, always present (R-13) |
| Account deletion | FK cascade | nothing to change; test asserts the rows are gone |
| Team content | `Templates.Input` (`@item_fields`, field), `Templates.MaterialInput.validate/1` (`chords/1` like `fretboard/1`, problem code `chords_invalid`), `Templates.Material.from_exercise/from_input/build`, `Templates.display_attrs/2`, `test_support_controller.ex:450,517` | chords stored on the template exercise row, never in `exercise_template_texts` (C-16) |
| Exercise list | `Exercises` list query (`exercises.ex:60,98`) | virtual `chord_count` = `jsonb_array_length(chords)` |

**Rationale**: no copy path is generic, and each one copies fields explicitly. Missing one would
silently lose chords (US4). Each row gets a regression test (R-16).

## R-12 Publication snapshot compatibility

**Decision**: `Snapshot.exercise/2` emits `"chords"` only when the list is non-empty. Readers use
`exercise["chords"] || []`. The snapshot version `"v"` is unchanged.

**Rationale**: publications compare `Snapshot.normalize(fresh_build)` with the stored content to
detect "Unpublished changes" (`publications.ex:291,487`) and to gate republishing (040).
Always adding `"chords": []` would make every existing publication appear changed the day this
ships. Omitting the empty list keeps old content byte-equal to a fresh build of an unchanged plan.
Together with the `Snapshot.readable/1` comparison of R-07, an untouched plan stays "no changes".

**Alternatives considered**:
- *Bumping `"v"` and migrating stored content*. Rejected: it is a destructive rewrite of frozen
  publication content.
- *Always emitting `"chords"`*. Rejected: it causes false "changed" states.

## R-13 Data export

**Decision**: every exercise object gains `"chords"`, an array that may be empty, in the R-02
shape. `@format_version 1` is unchanged, because the field is additive (C-16). Block `"tools"`
passes through `Tool.readable/1`, so `fretboard_scales` is never exported (FR-016).

**Rationale**: an additive key does not break a reader of version 1. Always present is clearer
for the user than conditionally present. The export has no stored digest to keep stable.

## R-14 Material summary (list and published plan)

**Decision**:
- **Server.** `ExerciseComponents.material_text/1` gains a chords part from `material.chords`, an
  integer. Its key is `exercise.material.part.chords.one/other` (`ngettext`, "1 chord" /
  "3 chords", localized), placed **after tablature and before fretboard**. The full order becomes videos,
  audio, tablature, chords, fretboard, so the three material kinds keep the session's relative
  order.
- **Server callers.** `exercise_row` passes `chords: exercise.chord_count`.
  `Gallery.plan_exercises` (`gallery.ex:596`), `Gallery.fetch_plan_template` (`:659`) and
  `Snapshot.detail_exercise/1` pass the count.
- **Client.** The client mirror `materialParts` (`assets/js/exercise_editor.ts:81`), the editor's
  live summary line, gains the same part.

**Rationale**: the app already maps the design's `exercises.material.*` keys to its own
`exercise.material.part.*` scheme (`default.pot:2279-2297`). The design key
`exercises.material.chords` maps to `exercise.material.part.chords` (see contracts/ui.md § 7 for
the mapping table). C-15 asks for one shared function, so the published plan matches the list.

## R-15 Strings

**Decision**:
- **New keys.** The 46 new design keys, plus `editor.chords.limit` (C-8), plus the server error
  keys `chords.error.invalid` and `chords.error.limit`, are added where they render:
  - Client-only keys go to `assets/js/i18n/locales/{pt-BR,en-US}.json`: the editor and boxes are
    client-rendered, so this covers `editor.chords.*`, `chord.alt*` and the session material
    headings.
  - Server keys go to gettext (`priv/gettext/default.pot` plus both `.po` files): the summary card
    labels, the section title and intro rendered by the LiveView, the material part and the
    errors.
- **Key names.** The design's key names are kept verbatim where the app has no equivalent
  namespace. Where it has one, the app name is used: `session.material.*` → `practice.material.*`,
  `exercises.material.chords` → `exercise.material.part.chords`. The mapping is listed in
  contracts/ui.md § 7.
- **Reworded keys.**
  - The design's `editor.fretboard.intro` is the app's `fretboard.hint`. Its text becomes
    "The diagram that appears in the exercise material during practice." in en-US, with the
    Portuguese copy taken from `docs/system-design/strings.pt-BR.json`.
  - `editor.summary.note` gains chords and fretboard.
- **Removed keys.** `practice.tool.fretboard_scales` and `plan.block.fretboard` are removed from
  both client locales and gettext once unused, together with `fretboard.empty` and
  `fretboard.edit_link` if no caller remains. The design's `tool.fretboard` has no app key to
  remove.
- **Landing.** The `landing.*` keys are unchanged (C-19).
- **Tests.** The existing parity tests (`assets/test/catalog.test.ts`,
  `test/fretmonk_web/catalog_parity_test.exs`, `catalog_coverage_test.exs`) keep both languages
  aligned. `mix precommit`'s `gettext.extract --check-up-to-date` keeps the `.pot` current.
- **Ordinal strings.** `{string}` placeholders take the ordinal from `format.ordinal`
  (`assets/js/i18n/format.ts:67`): "6ª" / "6th".

**Rationale**: this follows the conventions already used by 021/022 for tablature and fretboard
strings.

## R-16 Testing strategy

- **ExUnit**
  - `test/fretmonk/exercises/chords_test.exs` covers:
    - every FR-002 rule and edge case: 30 vs 31 codepoints, whitespace-only name, finger on
      open/muted, barre from 1, starting fret 0 and 16, a barre-only chord, 12 vs 13 chords;
    - `decode` of malformed JSON.
  - `exercises_test.exs`: create and update with chords, order preserved, missing key keeps the
    stored list, the stale check is unchanged, existing exercises read `[]`.
  - `plans_test.exs`: `Tool.readable/1` on each read path of R-07; `set_tool` refuses
    `fretboard_scales` and accepts metronome; duplicate plan and duplicate block drop the legacy
    value; `day_blocks` returns chords.
  - `gallery_test.exs` and `publications_test.exs`:
    - copy carries chords in order;
    - a snapshot with chords round-trips;
    - an untouched pre-feature publication, including one with `fretboard_scales`, still compares
      "unchanged";
    - `detail` drops the legacy tool.
  - `data_export_test.exs`: `chords` present, `format_version` still 1, no `fretboard_scales`.
  - `templates_test.exs` and `team_content_test.exs`: input validation, chords stored on the
    template row, localization does not touch chords.
  - `accounts_test.exs`: deletion removes exercises with chords.
  - LiveView tests:
    - `exercise_editor_live_test.exs`: the `#exercise-chords` section is present, Save with
      `exercise[chords]` persists, `chords:stored` is pushed, the summary row is present;
    - `exercises_live_test.exs`: the material column shows the chord count;
    - `exercise_components_test.exs`: `material_text/1` order and plural;
    - `plan_live_test.exs`: the `set_tool` op with `fretboard_scales` is refused.
- **Vitest (`assets/test/`)**
  - `chords_model.test.ts`: C-1 – C-11 transitions, validation order, limit, presets match the
    design data, `sameChords`.
  - `chords_alt.test.ts`: C-13 text in both languages.
  - `chords_view.test.ts`: three sizes, nut vs caption, barre, `aria-hidden` SVG and
    `role=img` label.
  - `chords_editor.test.ts`:
    - the hidden input holds the list only;
    - `fm:chords-change` detail;
    - `chords:stored` resets the draft;
    - edit mode ends on reorder or remove (C-10);
    - limit disables Add (C-8);
    - the error region is `aria-live="assertive"`.
  - Existing tests updated:
    - `practice_material.test.ts` (order, chords, fretboard, nothing without a diagram);
    - `practice_render.test.ts` (wells, no tabs);
    - `practice_session.test.ts` and `practice_engine.test.ts` (legacy tool ignored);
    - `plan_render.test.ts` and `plan_board.test.ts` (metronome chip only);
    - `exercise_editor.test.ts` (dirty on draft touch, summary row);
    - `material_view.test.ts` (chords part);
    - `catalog.test.ts`.
- **Playwright (`e2e/tests/`)**
  - New specs:
    - `chords-editor.spec.ts`: preset → save → reload, barre and fret 5 chord, errors, reorder,
      limit;
    - `chords-practice.spec.ts`: material order, no chords block when none;
    - `chords-a11y.spec.ts`: keyboard-only authoring, labels, `aria-pressed`;
    - `chords-layout.spec.ts`: no horizontal overflow at 320, 44-point targets;
    - `chords-copy.spec.ts`: template customize and gallery copy carry chords.
  - Existing specs rewritten from "fretboard tool" to "fretboard material":
    - `fretboard-practice.spec.ts`: the fretboard shows with no tool on; legacy seeded
      `fretboard_scales` runs with no error;
    - `fretboard-layout.spec.ts`, `fretboard-a11y.spec.ts`, `audit-052-layout.spec.ts`;
    - `practice-tools.spec.ts`: wells, no tabs, one tool;
    - `plan-block.spec.ts`: no fretboard chip, exactly one chip.
  - The registry routes `/exercises/new`, `/exercises/:id`, `/practice`, `/plan/:id` and
    `/exercises` gain the chord states in the conformance audit visits (`e2e/support/conformance.ts`).

## R-17 Accessibility details

- **Controls.** Every chord control is a native `<button type="button">` with visible focus
  (existing focus ring token).
  - Cells and markers expose `aria-pressed` (C-12).
  - Finger chips and the barre toggle are pressed buttons.
  - The "At fret" and "From string" segmented controls are groups of pressed buttons
    (02-components line 111: a segmented control that only picks a value is pressed buttons, not
    tabs).
- **Disabled controls.** The finger chips are disabled with the visible hint
  `editor.chords.finger.hint`, linked by `aria-describedby`. Disabled move buttons use the
  `disabled` attribute at 40 % opacity (03 §28.5).
- **Error region.** `#chord-error` has `role="alert"` (`aria-live="assertive"`) and holds one
  message, which clears on the next draft change (C-7).
- **Name field.** It uses `maxlength="30"`, a visible label `editor.chords.name` and the
  placeholder `editor.chords.namePlaceholder`.
- **Read-only boxes.** One `role="img"` with the C-13 label. The SVG and the visible name are
  `aria-hidden`.
- **Motion.** No animation beyond the existing hover transitions, which respect
  `prefers-reduced-motion`.

## R-18 Documentation updates (same PR)

- `docs/system-design/06-screens.md`:
  - §2: add `03 §27–29` to the Exercise editor, Practice session, Plan and Exercise list rows.
  - §3: the Exercise editor states gain the chord section states (empty list, editing, limit,
    errors, barre on, starting fret above 1).
  - §8 "Practice": replace the tabs sentence with "Every switched-on tool shows at once as a
    well; there are no tabs (03 §27)" (C-18).
- `docs/system-design/03-domain-components.md` §28: record the 12-chord limit, the
  `editor.chords.limit` hint and the 30-character name (the design sets no maximum).
- `docs/system-design/strings.*.json`: add `editor.chords.limit`.
- The pull request body states that legacy `fretboard_scales` values are left in stored data and
  ignored on read (C-17).

## R-19 Out of scope (confirmed)

The following are out of scope:
- tuner and recorder implementation and chips (wave 007);
- landing copy changes (C-19);
- alternate tunings, left-handed mirror and wider shapes for chords;
- chord sound;
- arrow-key grid navigation (C-12);
- rewriting legacy rows (C-17).
