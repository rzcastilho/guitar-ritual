# Contract — LiveView events and client events (Plan screen)

The 005 sync protocol (`specs/005-weekly-plan/contracts/plan-sync-protocol.md`) is unchanged:
`load` and `change` keep their payloads and replies, and every call is scoped to
`socket.assigns.current_scope` (a user reads and changes only their own plan). This file lists
only what this feature adds or changes.

## 1. Server events (`GuitarRitualWeb.PlanLive`)

| Event | Payload | Effect | Reply | Status |
|---|---|---|---|---|
| `load` | `{}` | read the snapshot | `ok`/`no_plan`/`retry` | unchanged |
| `change` | 005 change | apply, idempotent | `ok`/`invalid`/`full`/`unavailable`/`gone`/`retry` | unchanged |
| `create_plan` | `{}` | idempotent create, reload library | none | unchanged |
| `library_filter` | `%{"q" => string}` (search form) | `q` = first 200 chars; **category is no longer read from this form** (it keeps the current `category` assign) | none | changed |
| `library_category` | `%{"category" => "" \| category}` | `category` = `Category.parse/1` (unknown or `""` → nil), keep `q`, reset stream | none | **new** |
| `clear_filters` | `{}` | `q = ""`, `category = nil`, reset stream | none | unchanged |

`library_category` with a value outside `Category.all()` is treated as "All" (never
`String.to_atom/1`). Neither event logs its payload.

## 2. Client DOM events (unchanged names)

| Event | Dispatched on | Detail | Listener |
|---|---|---|---|
| `plan:add` | `#plan-board` | `AddRequest` (`exerciseId`, `name`, `category`, `origin`, `duration`, `startBpm`, `targetBpm`) | `Board.add` |
| `plan:day-selected` | `document` | `{day: 1..7}` after every render | `PlanLibrary`: relabels items **and** re-renders `#library-add-to` |

## 3. Client-only interactions (no server round trip per event)

| Control | Handler | Result |
|---|---|---|
| `#day-N-select` | `Board.onClick` | `selectDay` → redraw → focus header |
| `#block-{id}-select` | `Board.onClick` | `selectBlock` → redraw → focus block |
| `[data-stepper-step]` in `#block-panel` | `Board.onStep` (new) | `stepValue` → commit field → `change` `update` queued → `syncSteppers` |
| `#block-duration` / `#block-start-bpm` / `#block-target-bpm` `change` | `Board.onChange` | validate → commit or field error |
| `#block-notes` `input`/`focusout` | `Board.onInput`/`onFocusOut` | debounced `update notes` (005) |
| `#block-metronome` | `Board.toggleMetronome` | `set_tool` queued, `aria-pressed` flips |
| `#block-actions [data-action]` | `Board.runAction` | move/duplicate/remove (005 rules) |
| `#plan-save-retry` | `SaveIndicator` | `sync.retryNow()` |
