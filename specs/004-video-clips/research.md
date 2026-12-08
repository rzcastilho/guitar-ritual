# Research: Video Clips in the Exercise (004-video-clips)

Phase 0 decisions. Every open technical question of the Technical Context is resolved here; the plan
was written headless, so each choice records the rejected alternative. Builds on the 003 editor
(`specs/003-exercise-library/research.md`, R-01 … R-18).

## R-01 Module layout (Principle VI, stack "Backend")

**Decision**: Clips belong to the exercise-library component, so they live in the existing
`GuitarRitual.Exercises` context: schema `GuitarRitual.Exercises.VideoClip`, the add-form
validator `GuitarRitual.Exercises.ClipInput` (schemaless changeset), pure helpers
`GuitarRitual.Exercises.ClipTime` (parse/format `m:ss`) and `GuitarRitual.Exercises.YouTubeLink`
(link → 11-character identifier). The external platform lookup is a separate integration
component, `GuitarRitual.YouTube` (behaviour-free module calling Req), because the player (007) and
the gallery will reuse it and it has nothing to do with exercise ownership.

**Rationale**: Clips are stored, saved and deleted with their exercise (FR-010); a second context
would need to share the optimistic lock and transaction of `update_exercise/4`.

**Alternatives considered**: A `GuitarRitual.VideoClips` context — rejected, it would split one
all-or-nothing save across two contexts. Putting the HTTP lookup inside `Exercises` — rejected,
it mixes an untrusted external call into the owner-checked data context.

## R-02 Storage shape (FR-006, FR-010, FR-011, Key Entities)

**Decision**: New table `video_clips` (`exercise_id` FK `ON DELETE CASCADE`, `position`,
`video_id`, `start_seconds`, `end_seconds`, `name`, `loop`, timestamps) with `CHECK` constraints
mirroring every changeset rule, and `UNIQUE (exercise_id, position) DEFERRABLE INITIALLY DEFERRED`
plus `CHECK (position BETWEEN 0 AND 19)`; together they make "at most 20 clips per exercise" a
database guarantee (FR-020) without a trigger. Times are whole seconds (`integer`), 0–43 200
(720:00). `Exercise has_many :clips, preload_order: [asc: :position], on_replace: :delete`.
No `user_id` column: ownership is the parent exercise's (R-07).

**Rationale**: Same "every rule enforced twice" convention as 003 (R-02/R-03 there); a table is
queryable by later features (007 player, 006 gallery copy, library count) and keeps
`ON DELETE CASCADE` for "deleting an exercise deletes its clips". The deferred unique avoids a
transient conflict while Ecto replaces rows inside the save transaction.

**Alternatives considered**: `embeds_many` in a `jsonb` column on `exercises` — one statement per
save and trivially atomic, but per-element `CHECK`s need jsonpath expressions, and counting /
later per-clip queries are awkward; rejected for consistency with 003's constraint style.
Storing the typed link — forbidden by FR-011. Milliseconds — input grammar is whole seconds only.

## R-03 Save semantics: replace-all inside the exercise save (FR-010, SC-006)

**Decision**: `Exercise.changeset/2` gains
`cast_assoc(:clips, with: &VideoClip.changeset/3, sort_param: nil)` where the 3-arity `with`
receives the list index and writes it to `position`; it is applied only when the attrs carry a
`"clips"`/`:clips` key (absent key = stored list untouched, for non-editor callers). The editor
always sends the full list (R-05), normalising "no clip inputs" to `"clips" => %{}`. Params carry
no clip ids, so every save deletes the previous rows and inserts the current list (`on_replace:
:delete`), all inside the transaction `Repo.update/insert` opens for association changes; the
existing `optimistic_lock(:lock_version)` bumps the exercise version on every save, so a
clips-only change makes another tab stale and "Overwrite" replaces the stored list (spec
clarification on save). `validate_length(:clips, max: 20, message: "clip.error.limit")` refuses a
21st clip before the database does.

**Rationale**: ≤ 20 rows per exercise makes replace-all cheap (≤ 41 statements in one transaction)
and removes any id-matching logic, including the risk of a client sending another exercise's clip
id. Ecto's transaction keeps FR-010's all-or-nothing.

**Alternatives considered**: Diffing by clip id — more code, and ids in hidden inputs are
tamperable. `Ecto.Multi` with `delete_all` + `insert_all` — fewer statements but loses changeset
error mapping for the nested rows; not needed at this scale.

## R-04 YouTube link recognition (FR-002, SC-002, FR-018)

**Decision**: `YouTubeLink.video_id(input) :: {:ok, id} | {:error, :required | :not_recognized}`.
Steps: trim; empty → `:required`; if the input has no `scheme://`, prefix `https://`; `URI.parse`;
require scheme `http`/`https`, no userinfo, port `nil`/80/443, host (downcased) in the exact
allow-list of the spec; then match the path: `"/watch"` with the `v` query parameter
(`URI.decode_query`, any position), `youtu.be` → first path segment, `"/embed/"`, `"/shorts/"`,
`"/live/"` → next segment (a trailing `/` is tolerated). The id must match
`~r/\A[A-Za-z0-9_-]{11}\z/`. Fragments and other parameters are ignored (`t`, `si`, `list`).
Everything else, including a bare 11-character id, is `:not_recognized`.

**Rationale**: Exact host comparison after `URI.parse` defeats look-alikes
(`youtube.com.evil.example`) and userinfo tricks (`https://youtube.com@evil.example/…`, whose
host is `evil.example`). Only the identifier is kept, and every outbound address
(`https://www.youtube.com/watch?v=ID`, thumbnail) is rebuilt from it (FR-011, FR-018).

**Alternatives considered**: A single regular expression over the raw string — hard to read and
easy to fool with userinfo/host suffixes. Accepting bare ids — explicitly excluded by the spec.

## R-05 Editor integration: clip rows are inputs of the exercise form (FR-010, Principle I)

**Decision**: The clip list is rendered *inside* `#exercise-form` as one row per clip with hidden
inputs `exercise[clips][i][key|video_id|start_seconds|end_seconds|name]` and the visible
"Loop clip" checkbox `exercise[clips][i][loop]` (with the usual hidden `false` companion). The
LiveView keeps the draft list in a `@clips` assign (each item: `key`, stored fields, and the
non-persisted `status`/`title`) and renders the rows from it. Consequences:

- Toggling "Loop clip" is an ordinary `phx-change="validate"` of the exercise form; the handler
  only syncs `loop` flags by `key` (never adds or drops clips, so an in-flight change cannot undo
  an add that raced it).
- Save, Overwrite and Save as new submit the clip list with the other fields, so one changeset
  persists everything (R-03).
- Reconnection: the exercise form gets `phx-auto-recover="recover"`; the `"recover"` handler
  rebuilds fields *and* `@clips` from the recovered DOM params (keys survive because they are
  random, `"c-" <> Ecto.UUID.generate()`), then restarts availability lookups.
- Dirty tracking (003 R-09) extends naturally: `baseline_json` adds `"clips"` (stored list as
  `[video_id, start, end, name, loop]` tuples) and the hook's `formValues` serialises the same
  tuple list from the row inputs, so add/remove/toggle make the editor dirty and undoing them
  (e.g. toggling back) makes it clean again.
- Add and Remove are separate events: `"add_clip"` (from the clip form, R-06) and
  `"remove_clip"` (`phx-click`, `phx-value-key`). Both work on `@clips`, which the server owns.

**Rationale**: Keeps the server the source of truth (Principle II) while making the draft survive
reconnects through LiveView's form recovery, and reuses 003's save, stale and dirty mechanisms
instead of adding a parallel channel.

**Alternatives considered**: Client-owned clip list in the hook with JSON in a hidden field —
duplicates validation and default naming in TypeScript. Server-only list without hidden inputs —
the draft would be lost on reconnect (remount reloads from the database). Phoenix's
`clips_drop[]` + `JS.dispatch("change")` removal — workable, but focus/announcement after remove
(FR-021) needs a server reply anyway, so an explicit event is simpler.

## R-06 The add-clip form: separate form, nested position via the `form` attribute (FR-001, FR-004, FR-010)

**Decision**: An empty `<form id="clip-form" phx-change="validate_clip" phx-submit="add_clip">`
sits *after* `#exercise-form` (forms cannot nest). The add-clip fieldset is placed visually inside
the exercise form's "Videos" section, and its four inputs and the "Add clip" submit button carry
`form="clip-form"`. HTML form ownership then gives: clip inputs are not part of the exercise form
(Save ignores them, the hook's dirty check never sees them — FR-010), `Enter` in a clip field adds
the clip instead of saving the exercise, and LiveView serialises them with `#clip-form`
(`FormData` includes form-associated elements; LiveView resolves `input.form`). Errors appear
only after an add attempt (`@clip_attempted?`), mirroring 003. On success the form is reset
(`to_form(%{}, as: :clip)` with a new `id` suffix so the inputs re-render empty) and the server
pushes `clip:focus` to `clip_url`. A verification test is mandatory (quickstart § 3): a
LiveViewTest `render_submit` on `#clip-form` and a Playwright test pressing `Enter` in the link
field, both asserting the exercise is not saved.

**Rationale**: Keeps the existing Save button, alert and status regions in place (no regression
to 003 selectors) and gives correct implicit-submission semantics with plain HTML.

**Alternatives considered**: Moving the clip section below the exercise form and the Save button
out with `form="exercise-form"` — more invasive to 003 layout and its tests. A non-form group of
inputs posted by `phx-click` — `phx-click` does not send input values, and `Enter` would submit
the exercise.

## R-07 Ownership (FR-015, SC-009, Principle II)

**Decision**: Clips are reachable only through `Exercises.get_exercise/2` (scope-filtered, now
preloading `:clips`) and written only through `create_exercise/2` / `update_exercise/4`. No
function takes a clip id. The library count uses a subquery joined to the already owner-filtered
exercise query.

**Rationale**: Inherits 003's single owner filter; there is no new surface to authorise.

**Alternatives considered**: A `user_id` column on clips — redundant with the FK and would need
its own consistency rule.

## R-08 Time grammar and display (FR-003, FR-007)

**Decision**: `ClipTime.parse(input) :: {:ok, seconds} | {:error, :format | :too_long}` with
`~r/\A(\d+):([0-5]\d)\z/` on the trimmed input; seconds = m·60 + s; > 43 200 → `:too_long`
(720:00 accepted). Huge digit strings are rejected as `:too_long` without converting more than 7
minute digits. `ClipTime.format(seconds)` → `"#{div(s, 60)}:#{pad2(rem(s, 60))}"`; interval is
`format(start) <> "–" <> format(end)` (U+2013), duration `format(end - start)`; identical in both
languages, so no catalog entry is needed for the digits (the en dash is punctuation, not text).

**Rationale**: Exact clarified grammar; one function used for validation and display.

**Alternatives considered**: `Time`/`Duration` parsing — accepts hours and decimals the spec
forbids.

## R-09 Add-form validation and default name (FR-004, FR-005, FR-020, FR-021)

**Decision**: `ClipInput.changeset(params)` (schemaless, types all `:string`) validates each field
independently and collects every error at once: link (`clip.error.link_required` /
`clip.error.link_not_recognized`), start (empty → 0; `clip.error.time_format` /
`clip.error.time_too_long`), end (`clip.error.end_required`, format, too long), name (> 100
codepoints after trim → `clip.error.name_too_long`), then — only if both times are valid —
end > start or `clip.error.end_after_start` on `:end`. `ClipInput.apply(changeset)` returns
`%{video_id, start_seconds, end_seconds, name | nil}`. The default name is computed by the
LiveView with `Exercises.next_default_clip_name(names, namer)`, where `namer = &gettext(
"clip.default_name", n: &1)` in the current locale: the smallest `n ≥ 1` whose `namer.(n)` is not
exactly a current name. At 20 clips `add_clip` is refused server-side (button also `disabled`
with the visible `clip.limit_reached` message). Focus on refusal: push `clip:focus_invalid`; the
hook focuses the first `[aria-invalid="true"]` inside the clip fieldset.

**Rationale**: Matches every clarified message, order and focus rule; the catalog decides the
default-name form in each language (FR-016).

**Alternatives considered**: Validating on every keystroke — the 003 convention is "errors after
an attempt", and it would announce errors while typing.

## R-10 Availability, title and thumbnail lookup (FR-012, FR-013, SC-004, SC-005)

**Decision**: `GuitarRitual.YouTube.video_info(video_id) :: {:available, %{title: String.t()}} |
:unavailable | :unknown` via YouTube's public oEmbed endpoint
(`GET https://www.youtube.com/oembed?format=json&url=https://www.youtube.com/watch?v=ID`, no key),
using Req with `retry: false`, `receive_timeout` and `connect_options: [timeout: …]` from config,
the whole call wrapped in `Task.async/yield(timeout)` + `Task.shutdown` with a hard
3 000 ms ceiling (configurable `:youtube_lookup_timeout`). Mapping: `200` with a binary `title` →
available; `400`, `401`, `403`, `404` → unavailable (oEmbed answers 401/403 for private and
embedding-disabled videos, 404/400 for removed or nonexistent ones); anything else, a timeout, a
transport error or a malformed body → unknown. The LiveView starts one `start_async({:lookup,
video_id}, …)` per *distinct* video id (on mount for stored clips, on add, on recover) and
`handle_async` updates every clip with that id; a clip's status is `:pending` until then and is
rendered exactly like unknown. Nothing is stored (FR-012) and nothing is cached across editor
openings (the spec asks for a lookup each time the editor opens). The thumbnail is
`https://i.ytimg.com/vi/ID/mqdefault.jpg` built from the id (base configurable), shown only for
available clips, with `alt=""`, `loading="lazy"`, `referrerpolicy="no-referrer"`, fixed 16:9 box
so late answers cause no layout shift; otherwise a CSS placeholder (no request). The title from
oEmbed is untrusted and rendered as escaped text only (FR-018).

**Rationale**: oEmbed needs no API key or quota (no credentials exist in the pipeline), returns
title and availability in one call, and its status codes distinguish unavailable from unknown.
`start_async` never blocks add or save (FR-013) and is cancelled automatically when the LiveView
exits.

**Alternatives considered**: YouTube Data API v3 — needs a key and quota, rejected. Client-side
lookup from the browser — CORS on oEmbed is not guaranteed and it would put the 3 s rule in the
client. Oban job — lookups are interactive, not durable facts (Principle II); Oban stays unused.
Caching results in ETS — contradicts "looked up again each time the editor opens" and adds
invalidation for no measured need.

## R-11 Test doubles for the platform (Principle VII)

**Decision**: `config :guitar_ritual, :youtube` holds `oembed_url`, `thumbnail_base`,
`lookup_timeout` and `req_options`. ExUnit uses `req_options: [plug: {Req.Test,
GuitarRitual.YouTube}]` (same pattern as the 002 Google adapter) and `lookup_timeout: 200` so the
timeout path runs fast. The e2e build points `oembed_url` and `thumbnail_base` to test-only routes
`GET /__test__/youtube/oembed` and `GET /__test__/youtube/thumb/:id` whose answer depends on the
id: `unavail0001`→401, `missing0001`→404, `slowvid0001`→sleeps past the timeout, `brokenx0001`→500,
any other id→200 `{"title": "Test video <id>"}`; the thumbnail route returns a tiny PNG. Both are
compiled only with `:test_routes` and asserted absent in `production_build_test.exs`.

**Rationale**: The pipeline has no guaranteed internet access; deterministic ids drive every
availability state in ExUnit and Playwright.

**Alternatives considered**: Mox with a behaviour — new dependency (R-15). Hitting real YouTube in
tests — flaky and network-dependent.

## R-12 Summary and library count (FR-014, SC-007)

**Decision**: Library: `list_exercises/2` adds `clip_count` (virtual field on `Exercise`) via a
`select_merge` of a correlated `count(*)` subquery on `video_clips(exercise_id)` (covered by the
unique index); the list renders `ngettext("exercise.material.videos.one",
"exercise.material.videos.other", n)` when `n > 0`, else "Instructions only". Editor: the summary
panel stays `phx-update="ignore"` (003), so the server passes `data-material-counts` — a JSON map
`"0".."20"` → the already-pluralised catalog string (0 → "Instructions only") — and the
`ExerciseEditor` hook writes `#summary-material` from the number of `.clip-row` elements in the
form on every `updated()`. Unavailable and unknown clips count.

**Rationale**: Gettext's plural rules stay the single source (pt-BR plural `n > 1`), no plural
logic in TypeScript, and the count follows add/remove immediately after the patch.

**Alternatives considered**: Removing `phx-update="ignore"` from the material line — the whole
panel is one ignored container in 003. A client plural function — duplicates the catalog's rules.

## R-13 Accessibility and announcements (FR-017, FR-021, SC-008, Principle V)

**Decision**: The clip list is an `<ol id="clip-list" aria-labelledby="clips-heading">` (order is
meaningful); each `<li id="clip-row-KEY" class="clip-row">` shows thumbnail (decorative),
`<p class="clip-name">` name, `<p class="clip-title">` title, interval and duration as text with
visually-hidden labels ("Interval", "Duration"), the text mark "Unavailable" (badge with icon +
text, never color alone), "Open on YouTube" (`<a target="_blank" rel="noopener noreferrer">`,
accessible name includes the clip name, "opens in a new tab" hint), the "Loop clip" checkbox
(native checkbox styled as a switch, `aria-describedby` naming the clip, so screen readers
announce checked/not checked) and "Remove" (`aria-label` "Remove clip NAME"). A polite
`#clip-status` (`role="status"`) region renders "Clip added" / "Clip removed: NAME"; the server
pushes `clip:focus` with the target id (link field after add; next remove button, else previous,
else link field after remove). Clip fields use the same `aria-invalid` + `aria-describedby`
error wiring as 003's `text_field`. All controls ≥ 44 × 44 px, visible focus ring, layout stacks
the row below 480 px, no motion beyond the existing reduced-motion-aware transitions.

**Rationale**: Native controls give the state and name semantics FR-017 asks for with the least
ARIA; focus moves are server-decided because only the server knows the resulting list.

**Alternatives considered**: `role="switch"` buttons — needs custom keyboard/state code for what a
checkbox already announces. Announcing through the 003 `#exercise-status` — it is reserved for
save outcomes and would be overwritten.

## R-14 Untrusted text, logs and measurement (FR-018, FR-019, Principle IV)

**Decision**: Names, typed links and oEmbed titles are rendered only through HEEx escaping; the
link is never echoed outside its own input and never stored. `filter_parameters` gains `clip`,
`clips`, `url` (exercise params are already filtered). `GuitarRitual.YouTube` logs lookup
failures at `:debug` with only the outcome category (`timeout`, `transport`, `status`), never the
video id or title. No telemetry/measurement event carries clip data (none exists yet). The
"Open on YouTube" `href` is built from the stored id by `YouTubeLink.watch_url/1`.

**Rationale**: Same sentinel-tested rule as 003 R-14; video ids reveal exercise content.

**Alternatives considered**: Logging the video id for support — conflicts with "no exercise
content in logs".

## R-15 Dependencies and versions

**Decision**: No new Hex or npm packages. Uses Req 0.7.5 (already locked), Phoenix 1.8.17,
LiveView 1.2.15 (`start_async`, `phx-auto-recover`, `form` attribute ownership), Ecto SQL 3.15
(`cast_assoc` with 3-arity `with`, `preload_order`), Oban 2.24.2 unchanged and unused here.
Playwright `@playwright/test` stays pinned at 1.65.2. Toolchains from `mise.toml` unchanged;
PostgreSQL 18 compose service `db` unchanged.

**Rationale**: Constitution: versions pinned in lockfiles; nothing missing for this feature.

**Alternatives considered**: An HTTP mocking library — `Req.Test` covers it.

## R-16 Offline add (Principle I, edge "save failure")

**Decision**: While the socket is disconnected (or `navigator.onLine` is false) the `ExerciseEditor`
hook intercepts submission of `#clip-form` the same way it intercepts `#exercise-form` (003 R-06)
and shows a server-rendered `<template id="clip-offline-message">` text ("Clip not added: no
connection. Your typing is kept; try again when you're back online.") in the clip alert region;
typed values stay in place.

**Rationale**: Adding needs the server (validation, default name), and a silent no-op would
violate "failure messages say what happened and what to do".

**Alternatives considered**: Validating and queueing clips offline in TypeScript — duplicates the
server rules; clips are not practice facts and need no offline queue.
