# Data model: Clip recorder (044)

The feature adds **no server data**: no migration, no schema field, no new key in the `load` reply.
Everything below lives in the browser. Decisions are in [research.md](research.md).

## 1. Recorder tool setting (existing, unchanged)

- `plan_blocks.tools` holds `recorder` (`lib/fretmonk/plans/tool.ex`: settable and readable).
- The client reads it as `PracticeBlock.tools`. The well shows only when all of these hold:
  `block.tools` includes `"recorder"`, `"recorder"` is in `BUILT_TOOLS`, `block.exerciseId !== null`,
  and an owner id is known. Order: metronome, tuner, recorder (`TOOL_ORDER`).
- Copy, publication and export carry the setting, never recordings (US7-3).

## 2. Recording (IndexedDB, kept)

Database `fretmonk-recordings` v1 → object store `recordings`, `keyPath: "id"`, index
`by_owner_exercise` on `["owner_id", "exercise_id"]`.

| Field | Type | Rule |
|---|---|---|
| `id` | string | `crypto.randomUUID()`; unique on the device |
| `owner_id` | string | signed-in account id when kept; required (FR-014c) |
| `exercise_id` | string | the block's exercise UUID; required (FR-005, FR-016) |
| `recorded_at` | number | epoch ms when the recording **started**; sort key, newest first |
| `duration_ms` | number | measured (R-03); `0 ≤ duration_ms ≤ MAX_TAKE_MS` (120,000) |
| `mime_type` | string | the actual `MediaRecorder.mimeType` (may be `""` → played as-is) |
| `audio` | Blob | the encoded audio; size > 0 |

- **Read**: `list(owner, exercise)` → index range `[owner, exercise]`, sorted by `recorded_at` desc.
  Records whose `owner_id` or `exercise_id` no longer matches a live pair are never read again.
  They are not erased (clarification: account or exercise deletion leaves them on the device).
- **Write**: `add(record)` happens only on an explicit Keep (FR-004). Failures:
  `QuotaExceededError` → `no_space`, anything else → `save_failed` (R-11).
- **Delete**: `remove(id)` happens only on the second press of the armed delete button (FR-014b).
  Success clears `no_space`.
- **Display** (view model `RecordingRow`): `label = formatRecordedAt(recorded_at)`, which is the
  localized medium date, a spaced middle dot, then the localized short time, through a single client
  formatter in `i18n/format.ts` (FR-014d). `duration = formatClipTime(floor(duration_ms / 1000))`.
  `playing: boolean` and `unplayable: boolean` are in-memory flags only.

## 3. Take (memory, undecided)

| Field | Type | Rule |
|---|---|---|
| `blockId` | string | block focused when the recording started |
| `exerciseId` | string | that block's exercise |
| `startedAt` | number | epoch ms (becomes `recorded_at` on Keep) |
| `durationMs` | number | measured, capped at the limit |
| `mimeType` | string | from the recorder |
| `audio` | Blob | chunks joined after stop (R-05) |
| `endedBy` | `"user" \| "limit" \| "disconnected" \| "block" \| "tuner"` | picks the notice |

- At most **one take per block** (`Map<blockId, Take>`). A new recording in the same block replaces
  only a decided take. A held take blocks "Start recording" until Keep or Discard, because the take
  is shown in review.
- Released on Keep (it becomes a Recording), on Discard, or on engine `destroy`/`pagehide`. It is
  never persisted otherwise (FR-013).

## 4. Explanation seen (localStorage, shared with the tuner)

| Key | Values | Scope |
|---|---|---|
| `fretmonk:tuner:explained` | `"1"` or absent | device-wide, not per owner |

It is held in memory by one `ExplainedFlag` shared by `Tuner` and `Recorder` (R-08). It is written on
"Allow microphone" in either tool, **before** `getUserMedia`.

## 5. Recorder view state (controller → render)

```text
RecorderViewState {
  phase: "explain" | "ready" | "starting" | "recording" | "review" | "error"
  error: "denied" | "missing" | "in_use" | "unsupported" | null      // phase "error"
  notice: "limit" | "disconnected" | null                            // shown in review / ready
  storageError: "no_space" | "save_failed" | null                    // shown in review; disables Start
  metronome: boolean                                                 // click notice while recording
  elapsedMs: number                                                  // phase "recording"
  limitMs: number                                                    // MAX_TAKE_MS unless injected
  take: {durationMs, positionMs, playing} | null                     // phase "review"
  recordings: RecordingRow[]                                         // newest first
  armedId: string | null                                             // two-step delete
  keeping: boolean                                                   // Keep in flight
}
```

The design states map to phases like this:

| Design state (§10) | Phase and flags |
|---|---|
| Ready | `ready`, `recordings = []`, with the empty text and the device notice |
| Recording | `recording` |
| Listen and decide | `review` |
| With saved takes | `ready`, `recordings.length > 0` |
| Time limit reached | `review`, `notice = "limit"` |
| No space on the device | `review`, `storageError = "no_space"` |

The built extras are:

| Built extra | Phase and flags |
|---|---|
| Explanation before first use | `explain` |
| Microphone errors | `error` with `error` set |
| Disconnection notice | `review`, `notice = "disconnected"` |
| Ambient notice | `recording`, `metronome = true` |
| Save failure | `review`, `storageError = "save_failed"` |

## 6. State machine

```text
explain ──Allow──▶ starting            (flag written first; tuner stopped by engine)
ready   ──Start──▶ starting            (disabled while storageError = no_space)
error   ──Try again──▶ starting
starting ──mic ok, recorder "start"──▶ recording     (material paused by engine)
starting ──mic rejected──▶ error(denied|missing|in_use|unsupported)
recording ──Stop / limit / tuner start / focus change / summary──▶ review (take held)
recording ──track ended──▶ review(notice = disconnected)       (captured chunks kept)
recording ──pagehide / destroy──▶ (take dropped, mic released, nothing written)
review ──Keep ok──▶ ready (row prepended, focus → Start recording, announced)
review ──Keep fails──▶ review(storageError)                   (Keep / Discard stay)
review ──Discard──▶ ready (take dropped, focus → Start recording, announced)
ready|review ──delete armed + second press──▶ same phase, row gone, no_space cleared
any ──focusBlock(other)──▶ that block's review if it holds a take, else ready
```

These invariants hold:

- The microphone is open only in `starting` and `recording` (FR-002, FR-013, US2-5).
- `recording` and the tuner's `listening` never coexist (FR-014).
- No transition sends anything to the server (FR-007).
