# Research: Note Reader

Phase 0 of [plan.md](plan.md). Every open point of the Technical Context is resolved here. Each
entry gives the decision, the rationale and the alternatives considered. Numbers cited as
"measured" were produced in this planning session by running the existing detector
(`assets/js/practice/pitch.ts`) under Node 24 on synthetic sine and harmonic-rich signals.

## R-01 Pitch detection: reuse the tuner's McLeod detector with a per-caller ceiling

**Decision.** `detectPitch(samples, sampleRate, maxHz = MAX_HZ)` gains an optional third argument.
The tuner keeps calling it with two arguments, so its ceiling stays at 1,000 Hz (FR-008). Note
Reader passes `NOTE_READER_MAX_HZ = 1400`. The floor (`MIN_HZ = 70`), the window (`WINDOW = 2048`),
the hop (`HOP = 512`), the clarity threshold (0.9) and the silence threshold are shared and
unchanged. The ceiling only changes the `pitched` test; the NSDF search range is bounded by the
floor, so no other line changes.

**Rationale.** The detector already computes frequencies above 1,000 Hz correctly; it only refuses
to mark them pitched. Measured worst-case error over three phases, at 44.1 kHz and 48 kHz:

| Frequency | Note | Worst error |
|---|---|---|
| 73.42 Hz | D2 | 0.001 cents |
| 82.41 Hz | E2 | 0.001 cents |
| 261.63 Hz | C4 | 0.001 cents |
| 440 Hz | A4 | 0.008 cents |
| 1,174.66 Hz | D6 | 0.023 cents |
| 1,318.51 Hz | E6 | 0.017 cents |
| 1,400 Hz | ceiling | 0.028 cents |

Every value is two orders of magnitude inside the 3-cent limit (FR-009, Principle III). 65 Hz and
69 Hz return no pitch (the lag is outside the search range); 1,450 Hz and 2,000 Hz are measured
with clarity 1.0 but fail the new ceiling, so they read as unpitched (spec US1-11). A harmonic-rich
E2 (second harmonic 2.5 times the fundamental) and E4 still read at the fundamental.

**Alternatives considered.**

- *A second detector module for Note Reader.* Rejected: it forks code that already meets the limit.
- *Raising `MAX_HZ` to 1,400 for both tools.* Rejected: FR-008 keeps the tuner's range unchanged,
  and the tuner would start showing readings above its six strings.
- *A larger window for low notes.* Rejected: 2,048 samples already resolve D2 to 0.001 cents and a
  longer window adds latency against the 200 ms limit.

## R-02 Note naming, octave and cents

**Decision.** A pure function `noteReadingFor(frequency, at, spelling)` in the new
`note_reader_model.ts`:

- `midi = nearestMidi(frequency)` (A4 = 69 = 440 Hz, equal temperament, from `music/theory.ts`).
- `pc = mod12(midi)`, `octave = floor(midi / 12) - 1` (scientific pitch notation: C4 = 60, the
  octave changes at C).
- `cents = 1200 * log2(frequency / midiFrequency(midi))`; `rounded = Math.round(cents) + 0`, so
  `-0` becomes `0`. Because the reference is the nearest note, `|cents| <= 50` by construction;
  the value is still clamped to −50…+50 to absorb floating-point edges.
- `spelling` comes from `spellingFor(block.tuning)`: flats in half-step down, sharps in standard,
  drop D and blocks without an exercise (the session already defaults `tuning` to `"standard"`).

Checks against the spec: 82.41 Hz → E2, 0 cents; 440 Hz → A4; 261.63 Hz → C4; 261.0 Hz → C4 at
−4 cents (the B3/C4 midpoint is about 254.2 Hz); 1,174.66 Hz → D6; A3 × 2^(20/1200) → A3, +20.

**Rationale.** It reuses the theory module, as the stack requires ("Music theory: a single
TypeScript module"). The function is DOM-free and testable in Vitest. The issue's proposed shape
(`{midi, pc, octave, cents, frequency}`) is kept.

**Alternatives considered.** A lookup table of note frequencies. Rejected: the formula is exact
and already exists.

## R-03 Stability and the trail on the audio clock

**Decision.** The controller derives an **audio-clock time** for each analyzed window: the count of
samples received since listening started, divided by the sample rate, in milliseconds. Both the
`ReadingTracker` (median of three, 1-second hold) and the new `StableNoteTracker` take this time
as `now`.

`StableNoteTracker.push(reading | null, at)`:

1. `null` (the tracker cleared after 1 s with no pitched frame): the candidate is dropped.
2. A reading whose note key (pitch class and octave, written as the MIDI number) differs from the
   candidate's: the candidate restarts at `at`. Cents movement inside the same note never restarts
   it.
3. The same note as the candidate and `at - since >= 150`: the note is **stable**. It is reported
   once per candidate (a `committed` flag), so a long hold reports once.

`NoteTrail.add(note)` appends only when the note differs from the newest entry, then drops the
oldest entry beyond 8. `A2 B2 A2` is kept in full; `A2 A3` adds both.

**Rationale.** The clarification fixes "held" as the stable reading naming the same note for at
least 150 ms "measured on the audio clock". Sample counting is the audio clock seen by the
controller: it is immune to main-thread jitter and fully deterministic in Vitest (each fake hop of
512 samples at 48 kHz advances 10.67 ms). The median-of-three tracker is the tuner's own, so the
two tools read a note the same way.

**Alternatives considered.**

- *`performance.now()` like the tuner.* Rejected: it measures when the main thread handled the hop,
  not when the sound occurred, and tests would need an injected clock per hop.
- *`AudioContext.currentTime`.* Rejected: the worklet posts samples, not timestamps, and sample
  counting gives the same timeline with no extra message field.
- *Require two or more pitched frames inside the 150 ms.* Rejected as an extra rule the spec does
  not ask for; the median of three and the 0.9 clarity threshold already reject isolated noise.

## R-04 Clearing after silence and the per-frame paint

**Decision.** The reading clears when `ReadingTracker.current(now)` returns `null`, that is, 1,000 ms
of audio time after the last pitched frame (`HOLD_MS`, already 1,000 in the tuner model). The
controller then emits `null`, the display returns to the dash and the "Play a note" hint, and the
trail stays. Readings reach the DOM at most once per animation frame (the tuner's `scheduleReading`
pattern), and the paint writes only the nodes whose text changed.

**Rationale.** Matches FR-011 and US1-9 with the existing constant; one paint per frame keeps the
session's other work (timer, metronome scheduling) unaffected.

**Alternatives considered.** A separate 1-second timer. Rejected: the hops keep arriving during
silence, so the audio clock already measures it.

## R-05 Latency under 200 ms

**Decision.** No new buffering. The first window is analyzed after 2,048 samples (42.7 ms at
48 kHz, 46.4 ms at 44.1 kHz) and every hop after that (10.7 ms). The median of the frames seen so
far is shown from the first pitched frame. The paint waits at most one animation frame (16.7 ms).
A Vitest test (modeled on `tuner_latency.test.ts`) feeds a synthetic pluck through the fake
microphone and asserts the first reading is emitted within 200 ms of audio time; a Playwright test
asserts the note appears after `setMicFrequency` within the test's timeout, and the real-device
pluck measurement is pre-merge manual verification.

**Rationale.** FR-010 and Principle III require automated verification or a documented
measurement. The tuner's pipeline already meets the same 200 ms limit.

## R-06 Microphone arbitration between three tools

**Decision.** The engine stays the single arbiter (spec 044 FR-014, "the most recent start wins"):

| Press | Before it runs |
|---|---|
| Tuner allow, start or retry | `recorder.interrupt()`, `noteReader.stop()` |
| Recorder allow, start or retry | `tuner.stop()`, `noteReader.stop()` (and the existing material pause) |
| Note Reader allow, start or retry | `tuner.stop()`, `recorder.interrupt()` |

`NoteReader.stop()` releases the microphone, clears the reading and the trail, and returns to the
start phase with no error and no notice. `recorder.interrupt()` already stops a recording into the
review, keeping the take as if "Stop recording" had been pressed. Its `Take.endedBy` value
`"tuner"` is renamed `"displaced"`, because it now means "displaced by another microphone tool";
the value is internal to the client (never stored or sent), and only one existing Vitest test names
it.

**Rationale.** The engine already arbitrates the tuner and the recorder this way; each tool stays
unaware of the others.

**Alternatives considered.** A shared microphone singleton handed between tools. Rejected: three
tools with different capture paths (AudioWorklet versus MediaRecorder), for no gain over three
lines in the engine.

## R-07 Shared "explanation seen" flag

**Decision.** The engine's single `ExplainedFlag` instance (`fretmonk:tuner:explained` in
`localStorage`) is passed to `NoteReader` like the tuner and the recorder. `NoteReader` subscribes
to it: when another tool marks it, an `explain` phase moves to `start` at once. The storage key is
not renamed.

**Rationale.** FR-004 and the clarification require the same record. Renaming the key would show
the explanation again to every existing user.

## R-08 Ambient-sound notice

**Decision.** `NoteReader.setAmbient(on)` is fed from the engine's `syncAmbient()` with the same
expression as the tuner: `metronome.on || mediaPlaying` (a clip or session audio playing). The
notice shows only while listening, disappears when the expression turns false, and never stops the
playback.

**Rationale.** FR-014 and the tuner's built behavior (043 R-11).

## R-09 Accidental spelling

**Decision.** `NoteReader.setSpelling(spellingFor(block.tuning))` on every focus change, exactly
where the engine already calls `tuner.setTuning`. The tool never uses the tuning for anything else
(no string targets, FR-021).

## R-10 Names, solfege and formats (Principle VIII rule 3)

**Decision.** Three client-only formatters in `assets/js/i18n/format.ts`:

| Formatter | Output | Catalog keys |
|---|---|---|
| `formatNoteName(midi, spelling)` | `E2`, `E♭2`, `D♯3` (both languages) | `note_reader.note` = `{note}{octave}`; `{note}` from `fretboard.note.*` |
| `formatSolfegeName(midi, spelling)` | `Mi 2`, `Mi♭ 2`, `Ré♯ 3` | `note_reader.solfege.{c,d,e,f,g,a,b}` (Dó, Ré, Mi, Fá, Sol, Lá, Si in pt-BR; C, D, E, F, G, A, B in en-US) and `note_reader.solfege_name` = `{syllable}{accidental} {octave}` |
| `formatCents(rounded)` | `+20 cents`, `−20 cents`, `0 cents` | `note_reader.cents` (plural forms) with the signed number |

The accidental symbols `♯` and `♭` come from a new `accidental(pc, spelling)` helper in
`music/theory.ts` that returns the natural letter key and the symbol, so the solfege line shares
one source of truth with the letter names. The sign is `+` for positive values, U+2212 `−` for
negative values and no sign for 0; it is applied to the absolute value formatted with
`Intl.NumberFormat`, so the hyphen-minus of the locale never appears. The frequency reuses the
existing `formatFrequency` (one decimal, locale separator: `82.4 Hz`, `82,4 Hz`).

The solfege line renders only when the current language is pt-BR. The decision is made by a
catalog flag, `note_reader.show_solfege` = `"1"` in pt-BR and `""` in en-US, not by a language code
check, so a third language decides in its own catalog (Principle V: "adding a third language MUST
require only new texts").

**Rationale.** Rule 3 requires one formatter per data format, and these three formats are new. The
server never renders a reading, so no server twin exists; this repeats the deviation recorded by 043
(`formatFrequency`) and 044 (`formatRecordedAt`) and is recorded in Complexity Tracking.

**Alternatives considered.** Hard-coding `Dó…Si` in TypeScript. Rejected: FR-006 requires the names
to come from the text catalog.

## R-11 Server: one more tool value

**Decision.**

- `Fretmonk.Plans.Tool`: `:note_reader` is appended after `:recorder` to `@values`, `@settable` and
  `@readable`. `readable/1` then keeps it on every read path (plan view, practice payload, data
  export, block duplicate), and `cast_settable/1` accepts `"note_reader"`, so `Plans.set_tool/…`
  and the plan channel need no change.
- A migration `allow_note_reader_tool` (generated with `mix ecto.gen.migration`) drops and recreates
  the check constraint `plan_blocks_tools_valid` with
  `ARRAY['metronome','tuner','fretboard_scales','recorder','note_reader']::text[]`; `down` restores
  the four-value constraint after removing `note_reader` from any row
  (`array_remove(tools, 'note_reader')`), so a rollback cannot fail on data.
- The plan copy (`Plans.copy_plan`, raw SQL around `plans.ex:465`) copies the whole array minus
  `fretboard_scales`; it already keeps `note_reader` and needs **no change** (the issue suggested
  one; reading the query shows it is unnecessary). A test asserts it.
- `TestSupportController` seed allow-list (`test_support_controller.ex:868`) adds `note_reader`, so
  Playwright can seed Note Reader blocks.
- The team gallery (`gallery_plan_blocks_tools_valid`, `metronome` only, and `Gallery.PlanInput`
  `@tools ["metronome"]`) is unchanged.

**Rationale.** It is the path 043 and 044 used; the enum, the constraint and the cast are the only
places a value is listed.

## R-12 Community publications do not carry Note Reader

**Finding.** FR-002 and US6-5 say a publication "does not carry the tool on those blocks, exactly
as it already does not carry the tuner or recorder". The code shows the premise holds only for the
**team** gallery (its constraint allows `metronome` only). **Community** publications built by
`Fretmonk.Publications.Snapshot` keep every readable tool today: `snapshot_test.exs` asserts that
`tuner` and `recorder` survive a build and a read.

**Decision.** Honor the MUST for Note Reader: a new `Tool.publishable/1` returns the readable tools
minus `:note_reader`, and `Snapshot` uses it where it now calls `Tool.readable` (the block builder,
`readable/1` of stored documents and the `detail/1` read model). Tuner and recorder keep their
shipped behavior. A consequence, intended: switching Note Reader on or off does not change a
publication's fingerprint, so it never marks a published plan as "changed since publication".

**Rationale.** The requirement is explicit and testable for Note Reader; changing what tuner and
recorder publications carry is outside this feature's scope and would alter existing publications.

**Alternatives considered.**

- *Carry Note Reader like tuner and recorder (parity with the code).* Rejected: it violates the
  FR-002 MUST and US6-5.
- *Strip tuner and recorder too, to make the spec's premise true.* Rejected: it changes shipped
  behavior of features 037, 043 and 044 without a spec and changes the content of copies taken from
  existing publications. Left for a follow-up decision by the operator.

## R-13 Plan editor toggle

**Decision.** `PLAN_TOOL_CHIPS` in `assets/js/plan/render.ts` becomes
`["metronome", "tuner", "recorder", "note_reader"]`; the chip id is `block-note_reader`
(the existing `block-${tool}` rule); its label is the new catalog key `plan.block.note_reader`
("Note Reader", "Leitor de Notas"). The `set_tool` op union in `assets/js/plan/model.ts` gains
`"note_reader"`. The chips wrap inside the selected-block editor, so a fourth chip needs no layout
change; the plan layout spec checks 320 points.

## R-14 Session wiring

**Decision.** In `assets/js/practice/session.ts`, `ToolKey`, `TOOL_ORDER` and `BUILT_TOOLS` gain
`"note_reader"` after `"recorder"`. Note Reader needs neither an exercise nor an owner (FR-003): no
filter is added in `toolWells` or in the engine's `toolsView`. `render.ts` gains `BuiltTool`
`"note_reader"`, `renderNoteReaderPanel` and `paintNoteReaderReading`; the tools column heading
uses the new `practice.tool.note_reader`. The engine adds click routing for ids starting with
`note-reader-`, a `refreshNoteReader` that redraws while keeping focus (the tuner's pattern),
`noteReader.reset()` on focus change, `noteReader.stop()` on `pagehide`, and `destroy()`.

## R-15 Accessibility

**Decision.**

- One polite live region `#note-reader-announce` (`role="status"`, visually hidden). It is written
  only when a note becomes stable (R-03) and differs from the last announced note: the main line,
  plus ", " and the solfege line in pt-BR. Frequency, cents and clearing are never written to it.
  The visible note `#note-reader-note` is an `<output>` **without** `aria-live`, so per-frame paints
  are silent.
- The trail is `<ol id="note-reader-trail" aria-label="…">`, oldest first, one `<li>` per entry.
- Errors use `role="alert"` and move focus to "Try again"; the disconnection notice uses
  `role="status"`.
- Buttons are native, at least 44 × 44, with visible focus. The cents sign carries the direction in
  text, so nothing depends on color. Under reduced motion no transition plays (the panel has none
  besides the button hover, which is disabled under `prefers-reduced-motion`).

**Rationale.** FR-020, the clarification on announcements, and `04-patterns.md` §4.4.

## R-16 Design system composition

**Decision.** The well is built from documented parts only:

- Tool well (`03-domain-components.md` §27), with the tuner's minimum-height approach
  (`--note-reader-panel-measure`) so the height is stable across phases (FR-022).
- The tuner's explanation, error notices, disconnection notice and ambient notice (§9 "Built
  variants and states"), with Note Reader's own texts.
- The note in `font.size.numeral` (72), display 700 (the tuner's note style); the solfege line and
  the frequency · cents line in `text.secondary` and `text.tertiary` with tabular figures.
- Trail entries as non-interactive marks: `bg.raised`, `border.subtle`, `radius.md`, 13 weight 600,
  tabular figures. This is a new small mark ("Note trail entry"), documented in
  `02-components.md` §11 in the same pull request (rule 4).
- "Start Note Reader" is a **secondary** button, not an accent fill, so a block with the tuner and
  Note Reader keeps `/practice` within its recorded allowance of two accent fills
  (`ACCENT_EXCEPTIONS["/practice"] = 2`). "Stop" is an outline button; "Allow microphone" is the
  tuner's secondary button.

There is no picture for this well. Per the workflow gate, its composition is recorded in
`03-domain-components.md` (a new §30 "Note Reader") and in the `/practice` row of `06-screens.md`;
§27 ("Four tools", order) and §29 (the tools list) are updated.

**Alternatives considered.** An accent-filled Start like the tuner's. Rejected: it would raise the
`/practice` accent allowance to three for one block configuration and add a third recorded
exception.

## R-17 Tests

**Decision.**

- **ExUnit**: `tool_test.exs` (values, settable, readable, cast, `publishable/1`), `plans_test.exs`
  (set_tool on/off for `note_reader`, copy keeps it, duplicate keeps it), `snapshot_test.exs`
  (`note_reader` dropped from build, `readable/1` and `detail/1`; tuner and recorder unchanged),
  `data_export_test.exs` (`note_reader` listed), a migration-level test that inserting
  `note_reader` passes the constraint and an unknown value still fails, and the plan LiveView test
  for the chip id if the LiveView renders it.
- **Vitest**: `note_reader_model.test.ts` (octave math, C4 boundary, cents sign and rounding,
  spelling, stability with vibrato and slides, trail dedupe and cap, SC-003 sequences),
  `tuner_pitch.test.ts` (the `maxHz` ceiling; the default stays 1,000),
  `note_reader_controller.test.ts` (phases, shared flag both directions, errors, disconnection,
  ambient, stop clears, no network or storage besides the flag), `note_reader_latency.test.ts`,
  `format.test.ts` (three new formatters in both languages, all seven syllables and accidentals in
  every octave for SC-008), `practice_session.test.ts` (order, no exercise needed),
  `practice_render.test.ts` (each phase), `practice_engine.test.ts` (three-way arbitration,
  focus change, pagehide, ambient), `recorder_controller.test.ts` (renamed `displaced`),
  `plan_render.test.ts` and `plan_model.test.ts` (fourth chip), `catalog.test.ts` (key parity).
- **Playwright** (fake oscillator microphone from `e2e/support/microphone.ts`):
  `practice-note-reader.spec.ts` (US1–US5 flows, both languages), `practice-note-reader-a11y.spec.ts`
  (axe, live region, keyboard), `practice-note-reader-layout.spec.ts` (320–1920, no overflow,
  44-point targets, stable height), `practice-note-reader-privacy.spec.ts` (no request or socket
  frame carries a reading), plan chip in `plan-block.spec.ts`, offline use in
  `practice-offline.spec.ts`, and the conformance audit seed in `e2e/support/conformance.ts` (`WEEK`)
  adds `note_reader` to the practice blocks' tools, so `gallery-conformance-audit.spec.ts` audits
  `/practice` with the well.
- All targeted runs use `npm --prefix e2e run test:only -- <pattern>`; the full suite runs once, as
  the final `scripts/check.sh` gate.

## R-18 Offline and privacy

**Decision.** Note Reader ships in `app.js`, which the service worker already caches; it needs no
network once the session has loaded. It calls no `pushEvent`, outbox, `fetch` or measurement
event; nothing is written besides the shared flag. Vitest asserts it against a spy outbox and a
spy storage; Playwright inspects requests and socket frames like `practice-recorder-privacy.spec.ts`.
