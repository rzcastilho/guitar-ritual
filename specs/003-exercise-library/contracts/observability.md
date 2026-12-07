# Contract: logs and data exposure

Principle IV / FR-020: exercise names, instructions and search queries never appear in logs,
operational events, error reports or usage measurement.

- `config :phoenix, :filter_parameters` adds `"name"`, `"instructions"`, `"q"` and `"exercise"` to the
  existing list, so controller and LiveView parameter logs show `[FILTERED]` (R-14).
- The editor's rescue path (R-06) logs at `:error` with metadata `event: "exercise.save_failed"`,
  `exception: <module name>`, `correlation_id` and `user_id` only — never the changeset, params or
  exception message (Postgrex messages can echo values).
- No usage-measurement events are emitted by this feature.
- Verification: a CaptureLog test drives create, update, refused save, failed save, stale save,
  search and delete with a sentinel string (e.g. `"SENTINEL-<random>"`) in the name, instructions
  and query, at `:debug` level, and asserts the sentinel is absent from all captured output.

Display: name and instructions are rendered only through HEEx escaping; an XSS-shaped name such as
`<img src=x onerror=alert(1)>` renders literally in the list, editor, summary and delete dialog
(LiveViewTest + Playwright).
