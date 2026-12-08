# Contract: logs and data exposure (004 additions)

Extends `specs/003-exercise-library/contracts/observability.md`.

- `config :phoenix, :filter_parameters` adds `clip`, `clips`, `url` (the 003 `exercise` filter
  already covers the hidden clip inputs inside `exercise[...]`).
- Repo calls that touch `video_clips` use `log: false` like the rest of the context (bound
  parameters hold names and video ids).
- `GuitarRitual.YouTube` logs at `:debug` with `event: "youtube.lookup"` and an `outcome` atom only.
- The existing save-failure log line (`event: "exercise.save_failed"`) is unchanged: exception
  module name, correlation id, user id — never params.
- No measurement/telemetry event carries clip names, links, video ids or titles (FR-019).
- Sentinel test: an exercise saved with clip name `SENTINEL-CLIP-NAME` and video id
  `SENTINELx01` through add, toggle, remove, save, stale overwrite, a failed save and a lookup
  timeout produces no log line containing either string (`CaptureLog`, all levels).
