# Data model: Note Reader

Phase 1 of [plan.md](plan.md). One server value changes; everything else is transient client state
that never leaves the device. Decisions are justified in [research.md](research.md).

## 1. Block tool value `note_reader` (server, durable)

| Item | Before | After |
|---|---|---|
| `Fretmonk.Plans.Tool` `@values` (Ecto.Enum of `plan_blocks.tools`) | `metronome, tuner, fretboard_scales, recorder` | `metronome, tuner, fretboard_scales, recorder, note_reader` |
| `@settable` (plan screen may set) | `metronome, tuner, recorder` | `metronome, tuner, recorder, note_reader` |
| `@readable` (read paths, display order) | `metronome, tuner, recorder` | `metronome, tuner, recorder, note_reader` |
| `Tool.publishable/1` (new) | n/a | `readable/1` minus `note_reader` |
| Constraint `plan_blocks_tools_valid` | `tools <@ ARRAY['metronome','tuner','fretboard_scales','recorder']::text[]` | `tools <@ ARRAY['metronome','tuner','fretboard_scales','recorder','note_reader']::text[]` |
| Constraint `gallery_plan_blocks_tools_valid` (team gallery) | `metronome` only | unchanged |

**Validation.** `Tool.cast_settable("note_reader")` returns `{:ok, :note_reader}`; any other unknown
string stays `:error`. Setting a tool twice keeps one copy (`Enum.uniq`, unchanged).

**Where the value flows.**

| Path | Behavior | Change |
|---|---|---|
| Plan block toggle (`Plans.set_tool`) | stores or removes `note_reader` | none (via `Tool`) |
| Plan view and practice payload (`load` reply `tools`) | lists `note_reader` after `recorder` | none (via `Tool.readable/1`) |
| Block duplicate | keeps it | none (via `Tool.readable/1`) |
| Plan copy (raw SQL) | keeps it (only `fretboard_scales` is removed) | none; test added |
| Data export | lists `"note_reader"` among the block's tools | none (via `Tool.readable/1`); test added |
| Community publication snapshot (build, stored read, detail) | drops it | `Tool.readable` → `Tool.publishable` |
| Team gallery seeding | rejects it (`metronome` only) | none |
| Test support seed allow-list | accepts it | add `note_reader` |

**Migration** `allow_note_reader_tool`: `up` drops and recreates the constraint with five values;
`down` runs `UPDATE plan_blocks SET tools = array_remove(tools, 'note_reader')` and recreates the
four-value constraint. Existing rows are untouched by `up` (FR-002: plans before this feature stay
valid and unchanged).

## 2. Note reading (client, transient)

Produced by `noteReadingFor(frequency, at, spelling)`; never stored or sent.

| Field | Type | Rule |
|---|---|---|
| `frequency` | number (Hz) | the median-of-three frequency, 70 ≤ f ≤ 1,400 |
| `midi` | integer | `nearestMidi(frequency)` (A4 = 69 = 440 Hz) |
| `pc` | 0–11 | `midi mod 12` |
| `octave` | integer | `floor(midi / 12) − 1` (C4 = 60) |
| `cents` | number | `1200 · log2(frequency / midiFrequency(midi))` |
| `rounded` | integer, −50…+50 | `round(cents)`, `-0` → `0`, clamped |
| `spelling` | `"sharp"` \| `"flat"` | `spellingFor(block.tuning)` |
| `at` | number (ms, audio clock) | time of the newest pitched frame |

Its **note key** is `midi`: two readings name "the same note" when their `midi` is equal (same pitch
class and octave).

## 3. Stable note candidate (client, transient)

`StableNoteTracker`:

| Field | Meaning |
|---|---|
| `candidate` | `midi` of the note currently being timed, or `null` |
| `since` | audio time when the candidate started |
| `committed` | whether the candidate was already reported stable |

```text
push(null)                         → candidate = null
push(r) with r.midi ≠ candidate    → candidate = r.midi, since = r.at, committed = false
push(r) with r.midi = candidate,
  not committed, r.at − since ≥ 150 → committed = true, report stable(r.midi)
push(r) otherwise                  → nothing
reset()                            → candidate = null
```

`STABLE_MS = 150`.

## 4. Note trail (client, transient)

`NoteTrail`: an array of `midi` numbers, oldest first, `TRAIL_SIZE = 8`.

| Operation | Rule |
|---|---|
| `add(midi)` | ignored when equal to the newest entry; otherwise appended, then the oldest is dropped while length > 8 |
| `clear()` | empties it |
| `entries` | read-only copy, oldest first |

The trail stores note numbers, not text: entries are rendered with the current spelling and
language, so a language switch re-renders them correctly. Cleared on stop, focus change, page hide,
destroy and displacement by another microphone tool (FR-012, US2-7). Not cleared when the reading
clears after silence (US2-8).

## 5. Explanation seen (client, device record, shared)

Unchanged: `localStorage["fretmonk:tuner:explained"] = "1"`, held in memory by the engine's single
`ExplainedFlag` and now shared by tuner, recorder and Note Reader. It is the only thing Note Reader
writes (FR-018).

## 6. Note Reader view state and state machine (client)

```ts
type NoteReaderPhase = "explain" | "start" | "starting" | "listening" | "error"

type NoteReaderViewState = {
  phase: NoteReaderPhase
  error: MicError | null                 // "denied" | "missing" | "in_use" | "unsupported"
  notice: "disconnected" | null
  ambient: boolean                       // metronome on or media playing
  spelling: Spelling
  reading: NoteReading | null            // per-frame, painted in place
  trail: readonly number[]               // midi numbers, oldest first
  announced: number | null               // midi of the last announced stable note
}
```

```text
            Allow (flag marked)                 open ok
explain ───────────────────────▶ starting ───────────────▶ listening
   │  flag marked elsewhere          ▲   │ open fails            │ Stop / focus change /
   ▼                                 │   ▼                       │ pagehide / displaced
 start ───────── Start ──────────────┘  error ── Try again ──▶ starting
   ▲                                                             │
   └──────────── track ended (notice = "disconnected") ◀─────────┘
```

- `idlePhase()` is `explain` until the flag is seen, `start` afterwards; a flag marked by the tuner
  or the recorder moves `explain` to `start` at once.
- Leaving `listening` by any path releases the microphone, clears `reading`, the trackers, the trail
  and `announced`.
- `error` and `notice` are cleared on the next start and on focus change.
- The microphone is never opened from `explain` and never without a press.

## 7. Relationships

```text
Plan ─1:n─▶ Block ─tools[]─▶ {metronome, tuner, recorder, note_reader}
                                                     │ (session, focused block)
                                                     ▼
                       NoteReader ──uses──▶ Microphone (exclusive with Tuner and Recorder)
                          │  ├── ReadingTracker (median of 3, 1 s hold)
                          │  ├── StableNoteTracker (150 ms)
                          │  └── NoteTrail (8)
                          └── ExplainedFlag (shared with Tuner and Recorder)
```
