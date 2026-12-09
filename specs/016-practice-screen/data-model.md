# Data Model — Practice Session Screen (016)

This feature stores no new data. It has no migration and no schema change, and it does not change
the server reply payloads. This document records two things: the stored and transported entities
the screen reads (unchanged), and the **client view state** the rebuilt screen derives from them.

## 1. Stored and transported entities (unchanged)

| Entity | Source of truth | Reaches the client as | Notes |
|---|---|---|---|
| Plan block of the day | `GuitarRitual.Plans` (`day_blocks/2`) | `blocks[]` in the `load` / `load_day` reply | Each block has `id`, `position`, `exercise_name`, `category`, `duration_minutes`, `instructions`, `notes`, `tools[]`, `start_bpm`, `target_bpm` and `clips[]`. |
| Day's session state | `GuitarRitual.Practice.DayState` | `state` in the reply, plus the IndexedDB store (`practice/store.ts`) | Per-block remaining time, completed flags and the focus block. |
| Tempo log entry | `GuitarRitual.Practice.TempoEntry` | `tempo_entries[]`, plus the outbox | `id`, `exercise_id`, `bpm`, `logged_on`, pending flag on the client. |
| Completed session | `GuitarRitual.Practice.CompletedSession` | The `session_completed` fact through `/practice/facts` | Blocks and minutes for the day. |
| Practice fact | `GuitarRitual.Practice.Fact` | Outbox (IndexedDB) → `POST /practice/facts`, idempotent | Block completed, tempo logged, session completed, day state. |

The ownership checks (`current_scope`) and the offline queue semantics are unchanged.

## 2. Client view state (derived, not persisted beyond what exists)

All of it lives in `PracticeEngine` (`assets/js/practice/engine.ts`). Pure derivations live in
`session.ts` and `render.ts`.

| Field | Type | Derived from | Rule |
|---|---|---|---|
| `focusId` | block id \| null | existing | The block in focus. It is null when the summary shows. |
| `blockStatus(block)` | `"completed" \| "in_progress" \| "pending"` | existing `session.ts` | A completed entry is `completed`. Otherwise, the focus block is `in_progress` and every other block is `pending`. At most one block is `in_progress`. |
| `adjacent(direction)` | block id \| null | **new** `adjacentBlock(state, focusId, "prev" \| "next")` | The neighbor in plan order, with no wrapping. The result is `null` at the ends, and the transport button is then `aria-disabled`. |
| `toolTabs(block)` | `ToolKey[]` | **new** | `ORDER = [metronome, tuner, recorder, fretboard_scales]` filtered by `BUILT_TOOLS = {metronome}`. The metronome is included only if `hasMetronome(block)`, meaning the tool is present and both `start_bpm` and `target_bpm` are set. |
| `selectedTool` | `ToolKey \| null` | **new** | `toolTabs(block)[0]` whenever a block takes focus. It changes on a tab click or tab key. It is null when there are no tabs. |
| `zeroAnnounced` | boolean | **new** | False on focus, restart and complete. It becomes true after the first render of the zero notice for the current block-zero event (research R-07). |
| `progress` | `{done, total}` minutes | existing | `done` is the sum of completed blocks' minutes and `total` is the sum of all blocks' minutes. It drives `<progress>` and "{done} de {total} min". |
| `metroBpm`, `metroBeats`, `metroBeat` | numbers | existing | Unchanged. The log button text is built from `metroBpm`. |

### Block state transitions (unchanged semantics, new triggers marked)

```text
pending ──(takes focus: list click | prev/next [new] | auto-advance after complete)──▶ in_progress
in_progress ──(another block takes focus)──▶ pending   (timer paused, remaining time kept)
in_progress ──(Complete block | notice "Complete block")──▶ completed
completed ──(Restart timer)──▶ pending/in_progress     (full duration, completed flag cleared)
```

### Timer states (unchanged)

`idle (full) → running → paused → running … → finished (00:00)`. When the timer reaches
`finished`, the engine:

- shows the notice,
- plays the chime once, and
- keeps the block not completed.

`Restart timer` returns the timer to `idle (full)`.

## 3. Formats

| Value | Format | Examples |
|---|---|---|
| Remaining time (timer, list, status) | `formatClock(ms)`: minutes zero-padded to at least 2 digits, `:`, seconds 2 digits. Seconds are rounded up. | `15:00`, `07:42`, `00:09`, `120:00`, `00:00` only at true zero |
| Overline | `practice.focus.overline` "{category} · {minutes} min". Uppercased by CSS only. | `TÉCNICA · 15 MIN` (rendered) |
| List meta | `practice.block.meta` "{category} · {minutes} min · {state}" | `Técnica · 15 min · Pendente` |
| Progress text | `practice.header.progress` "{done} de {total} min" | `25 de 60 min` |
| Tempo token | Localized short date (`Intl.DateTimeFormat`, current locale) plus "{bpm} bpm" | `9 de dez.` `96 bpm` |
| Log button | `practice.tempo_log.add` "Registrar {bpm} bpm limpo" / "Log {bpm} bpm clean" | `Registrar 101 bpm limpo` |

## 4. Validation rules (unchanged, restated for the tests)

- Tempo bounds: `MIN_BPM`…`MAX_BPM` from 008. The step buttons get `aria-disabled` at the limits.
- Block duration 5–120 min (005), so the timer shows at most `120:00`.
- The `LogGuard` 1,000 ms double-log window is unchanged.
- User text (exercise name, instructions, notes, clip names) is always set through `textContent`. There is no `innerHTML` on user data. The only `innerHTML` is the static failure SVG in `clip_player/view.ts`, and it is unchanged.
