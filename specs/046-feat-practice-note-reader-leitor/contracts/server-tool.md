# Contract: server tool value `note_reader`

Server-side surface of the feature. Data rules: [data-model.md](../data-model.md) § 1. Decisions:
[research.md](../research.md) R-11, R-12.

## 1. `Fretmonk.Plans.Tool`

```elixir
@values   [:metronome, :tuner, :fretboard_scales, :recorder, :note_reader]
@settable [:metronome, :tuner, :recorder, :note_reader]
@readable [:metronome, :tuner, :recorder, :note_reader]

@doc "Readable tools that a community publication carries: every readable tool except `note_reader`."
@spec publishable(list()) :: [atom()]
def publishable(tools)
```

| Call | Result |
|---|---|
| `Tool.cast_settable("note_reader")` | `{:ok, :note_reader}` |
| `Tool.readable(["note_reader", "metronome", "x"])` | `[:metronome, :note_reader]` |
| `Tool.publishable(["note_reader", "tuner", "metronome"])` | `[:metronome, :tuner]` |

## 2. Database

Migration `priv/repo/migrations/<timestamp>_allow_note_reader_tool.exs` (generated with
`mix ecto.gen.migration allow_note_reader_tool`):

- `up`: drop `plan_blocks_tools_valid`; create it with
  `tools <@ ARRAY['metronome','tuner','fretboard_scales','recorder','note_reader']::text[]`.
- `down`: `UPDATE plan_blocks SET tools = array_remove(tools, 'note_reader') WHERE 'note_reader' = ANY(tools)`;
  drop and recreate the four-value constraint.

## 3. Existing interfaces carrying the value

| Interface | Shape | Change |
|---|---|---|
| Plan channel/LiveView `set_tool` op | `{"op": "set_tool", "block_id": …, "tool": "note_reader", "on": true}` | accepted via `cast_settable/1` |
| Practice `load` reply, block | `"tools": ["metronome", …, "note_reader"]` | value now present |
| Data export JSON, block | `"tools": [..., "note_reader"]` | value now present |
| Community publication document, block | `"tools"` never contains `"note_reader"` | `Snapshot` uses `publishable/1` |
| Test support seed (`TestSupportController`, test env only) | `tools` allow-list accepts `"note_reader"` | allow-list extended |

No new route, endpoint, table, column or Oban job.
