# Research: Backing Audio by Link

**Feature**: `025-backing-audio` (backlog `003-exercise-material/005-backing-audio`) | **Date**: 2026-12-10

Phase 0 of [plan.md](./plan.md). The Technical Context had no open `NEEDS CLARIFICATION`
item after reading the spec, the constitution (v1.4.2) and the existing code of features
004 (video clips), 007 (clip player), 008 (metronome and mute), 012 (plan copy), 021 (tablature)
and 022 (fretboard). Each decision below settles a design question the spec leaves to the plan.
Format: Decision / Rationale / Alternatives considered.

---

## R-01 Storage: a child table `audio_items`, mirroring `video_clips`

**Decision**: A new table `audio_items` (one row per item, `exercise_id` FK with
`ON DELETE CASCADE`, `position` 0–19 under a deferrable unique `(exercise_id, position)`
constraint, nullable `start_seconds`/`end_seconds`/`name`, `kind` text checked against
`backing`/`reference`, `url` text with `CHECK` on scheme and length). Ecto schema
`Fretmonk.Exercises.AudioItem`, association `has_many :audio_items` on `Exercise` with
`on_replace: :delete` and `preload_order: [asc: :position]`, written through
`cast_assoc` exactly like `:clips`.

**Rationale**: The spec's entity is an ordered list of 0..20 rows owned by an exercise, saved
whole with the exercise and counted in lists — the same shape as video clips, whose table
already solves cascade delete (FR-017 "deleting an exercise deletes its audio"), replace-in-one
transaction (deferrable position constraint), list counts via a correlated subquery (R-05) and
copy via `insert_all` (R-09). Reusing the shape means reusing tested code paths
(`attempt_save`, optimistic lock, stale check).

**Alternatives considered**:
- `jsonb` column on `exercises` (021/022 precedent): one less table, but the count in list
  queries needs `jsonb_array_length`, per-item `CHECK`s become a validation function, and the
  clip-shaped editor code (keys, `cast_assoc`, recovery) could not be reused. Rejected: two
  storage styles for two identical list features.
- Generalize `video_clips` into a `media_items` table with a type column: changes 004's stored
  data and its `CHECK`s (video id format, end required) for no user-visible gain. Rejected.

## R-02 The "complete, secure link" grammar: `Fretmonk.Exercises.AudioLink`

**Decision**: One server module, used by the add form and by the Save changeset:

1. `nil`/`""`/whitespace-only after `String.trim/1` → `{:error, :required}` ("link is required").
2. More than 2,048 codepoints after trimming → `{:error, :too_long}`.
3. Any whitespace inside (`~r/\s/u`) → `{:error, :invalid}`.
4. Non-ASCII characters are allowed in path/query/fragment only: validation runs
   `URI.new/1` on a copy where every non-ASCII codepoint is percent-encoded; the stored value
   is the trimmed text as typed.
5. `URI.new/1` must succeed with `scheme` equal to `"https"` case-insensitively, `host` a
   non-empty ASCII string (`~r/\A[A-Za-z0-9.-]+\z/`, so `xn--` forms are accepted and Unicode
   hosts are refused), `userinfo == nil`. Otherwise `{:error, :invalid}` ("enter a complete,
   secure link").

`AudioLink.domain/1` returns the display source: host downcased, port dropped (URI parsing
already separates it), a single leading `www.` removed. It is computed when rendering the
editor row and when building the practice payload; it is never stored.

**Rationale**: Every example in the clarification is decided by these rules
(`www.site.com/…`, `site.com/…`, `http:`, `ftp:`, `javascript:`, `data:`, `https://`,
`https:///a.mp3`, `//site.com/…`, `https://user:pass@…`). `URI.new/1` is strict RFC 3986 and is
already in the standard library. The add form is a LiveView event, so the "client-side" check
and the Save check are the same Elixir function (FR-002); a forged hidden input is refused by
the changeset and by the database `CHECK`.

**Alternatives considered**:
- Accept Unicode hosts and convert to `xn--` with an IDNA library (`:idna`): adds a dependency
  for a rare case; refusing a Unicode host is the safer reading of "look-alike characters cannot
  disguise the source" and the `xn--` form typed or pasted is accepted. Recorded as a headless
  assumption in plan.md Complexity Tracking.
- A TypeScript validator in the browser as well: a second implementation of the same grammar
  that can drift; not needed because the form round-trips through LiveView like the clip form.
- `URI.parse/1`: lenient (accepts spaces and malformed input), so it cannot implement "complete".

## R-03 Times: reuse `ClipTime`, new schemaless `AudioInput`

**Decision**: `Fretmonk.Exercises.AudioInput` mirrors `ClipInput` (fields `url`, `start`,
`end`, `name`, all strings) with these differences: end is optional; empty start → `nil`
(stored as no start), explicit `0:00` → `0`; end-after-start uses `start || 0` and runs only
when both times parsed and end is present; names over 100 codepoints after trim are refused;
empty name → `nil`. Parsing and formatting use `Fretmonk.Exercises.ClipTime` (same grammar and
720:00 cap as clips). Errors use the `audio.error.*` keys so messages can differ from clip text.

**Rationale**: The clarification derives the time grammar from 004; one parser keeps the two
forms identical. Every failing field gets its own error at once (Ecto changeset with all
validations run), as 004 does.

**Alternatives considered**: Extending `ClipInput` with an `end_required?` option: couples two
forms whose messages and stored shapes already differ (clips require a name and an end).

## R-04 Editor integration: a second hook-free list, same pattern as clips

**Decision**: The Audio section is server-rendered by `ExerciseEditorLive` with its own
outside-the-form `<form id="audio-form">` (fields bound through the `form` attribute), events
`validate_audio`, `add_audio`, `toggle_audio_kind`, `remove_audio`, and draft assigns
`audio_items`, `audio_seq`, `audio_form`, `audio_attempted?`, `audio_announcement`,
`audio_alert`. Each row carries hidden inputs `exercise[audio_items][i][key|url|start_seconds|end_seconds|name|kind]`
inside `#exercise-form`, so Save, stale Overwrite, form recovery (`phx-auto-recover`) and the
leave guard include the list with no new client state. `attempt_save` adds
`Map.put_new(params, "audio_items", %{})`; `without_hook_fields/1` drops `"audio_items"`;
`baseline_json/1` gains `"audio_items"` tuples `[url, start, end, name, kind]`, and
`exercise_editor.ts` compares `audioTuples(form)` with it to decide "unsaved changes".
Focus/announcements: `push_event("audio:focus", %{id: …})`, `#audio-status` (polite) and
`#audio-alert` (assertive) like clips.

**Rationale**: FR-008 requires the existing all-or-nothing Save, leave confirmation and stale-tab
check. Clips already meet those through exactly this pattern; `optimistic_lock` bumps
`lock_version` even when only an association changes, so an audio-only save in another tab
makes this tab stale (clarification). Text typed but not added lives only in `#audio-form`,
which is outside `#exercise-form`, so it is never saved and never dirties the form.

**Alternatives considered**: A TypeScript hook managing the list (021/022 style): the list has
no immediate-response editing need (add/remove/toggle are discrete), and the server must
validate on add anyway (R-02). Rejected as more code for no gain.

## R-05 Material line: composed from per-part catalog entries

**Decision**: Replace the combinatorial `material_text/3` keys
(`videos_and_tablature`, `videos_tablature_and_fretboard`, …) with
`material_text(%{clips: n, audio: m, tablature?: b, fretboard?: b})` that builds the parts in
the fixed order videos, audio, tablature, fretboard — each part its own catalog entry
(`exercise.material.part.videos` plural, `exercise.material.part.audio` plural,
`exercise.material.part.tablature`, `exercise.material.part.fretboard`) — joined with the
catalog entry `exercise.material.separator` (" · "), or `exercise.material.instructions_only`
when there are no parts. List queries add `audio_count` (correlated subquery like
`clip_count`). The editor summary gains `#summary-material-line`, recomputed by
`exercise_editor.ts` from the counts of `.clip-row` / `.audio-row` and the tablature/fretboard
state using the same keys in the client catalog (`tn`), so it updates before Save.

**Rationale**: With a fourth part the combination keys would grow to 16 × plural forms;
per-part entries keep one translation per concept and still allow each language its own words.
Combined outputs stay as today ("2 videos · tablature"). Today a lone
part has inconsistent casing ("Tablature" alone vs "fretboard" alone); with per-part entries
every part is lowercase in English ("tablature", "fretboard"), matching how it reads inside the
combined line, and existing tests that assert the lone "Tablature" text are updated.

**Alternatives considered**: Adding 8 more combination keys per plural form (rejected,
combinatorial growth); computing the editor line on the server per change (it already updates
client-side for clips; a round trip per add is unnecessary but harmless — kept client-side for
consistency with 004's summary).

## R-06 Practice payload: audio rides on `day_blocks` like clips

**Decision**: `Plans.day_blocks/2` adds `with_audio/1`: one query on `audio_items` for all
block exercise ids, grouped by exercise (no N+1), giving each block
`audio: [%{id, url, start_seconds, end_seconds, name, kind, domain}]` in position order.
`domain` is `AudioLink.domain(url)`. Only exercises of the scope's own plan blocks are queried,
so foreign audio is unreachable (FR-017). `PracticeBlock` in `practice/session.ts` gains
`audio: AudioItem[]` (absent in older stored sessions → `[]`).

**Rationale**: The session already loads clips and tablature this way and keeps working offline
from what was loaded (Principle I). Computing the domain in one place (Elixir) avoids a second
host-normalization implementation in TypeScript.

**Alternatives considered**: Separate fetch on block focus (a round trip per event, contrary to
Principle II's device-side player control); computing domain in TS with `new URL()` (second
implementation; WHATWG and RFC parsers disagree on edge cases).

## R-07 Embedded player: `HTMLAudioElement` behind an adapter, no Web Audio routing

**Decision**: A new client module group `assets/js/audio_player/`:

- `audio_model.ts` — pure functions: `effectiveEnd(item, duration)`, `intervalText(item)`
  ("1:00–2:30", "from 1:00", "until 2:30", "whole audio" via catalog), `decide(position, item,
  duration)` → `continue | finish | clampToStart`, `displayName(item)` (name or domain).
- `controller.ts` — `AudioController` over an `AudioAdapter` interface (`setSource`, `play():
  Promise`, `pause`, `seek`, `currentTime`, `duration`, `destroy`) with injected `Clock`,
  `online()`, `startTimeoutMs = 10_000`, `pollMs = 100`. States: `cued → loading → playing ⇄
  paused → finished | failed`.
- `html_audio_adapter.ts` — wraps one `<audio preload="none">` element created by script, with
  **no `crossorigin` attribute** and **not connected to any `AudioContext`**.
- `view.ts` — the list rows, player controls and failure notice (DOM built with `textContent`).

Behavior: the first item is selected and cued with **no `src` set**, so nothing is requested
before play (FR-012). Pressing play sets `src` to the stored URL (only if it re-parses with
`new URL(url).protocol === "https:"`), waits for `loadedmetadata`, seeks to `start ?? 0`, then
calls `play()`. End enforcement: on every `timeupdate` (fires in background tabs while audible)
and on a `pollMs` timer while playing, if `currentTime >= effectiveEnd` → pause, seek to the
effective end, status `finished`, control text "Play again" (which seeks to start and plays). A
position before start is clamped to start. `ended` (file shorter than end) is the same
`finished`. `visibilitychange` → immediate check. Failure: the element's `error` event, a
rejected `play()` promise, `online() === false` at press, or no `playing` event within 10 s of
pressing play → `failed` with "couldn't play here" and the "Open in another tab" link; selecting
any item (including the same one) retries.

**Rationale**: Cross-origin media plays in a plain media element without CORS, which is what
"links to a file on some other site" needs; routing it through Web Audio
(`MediaElementAudioSourceNode`) would output silence for non-CORS origins and would share the
metronome's `AudioContext`. The browser's own load attempt is the only playability test
(FR-013). `timeupdate` ≤ 250 ms plus a 100 ms poll keeps stop latency far under 1 s (SC-004);
the poll uses the injected clock so Vitest drives it deterministically. Timers here time
*player control*, not metronome clicks, so the metronome row of the stack is untouched.

**Alternatives considered**: Media fragments (`url#t=10,40`): end handling is inconsistent
across browsers and does not report "finished" reliably. Web Audio `decodeAudioData` with
`fetch`: needs CORS and downloads the whole file before play. Native `controls`: cannot honor
the interval, and labels are not from the catalog.

## R-08 One medium at a time and the metronome mute

**Decision**: `Material` (practice) owns both the existing `ClipController` and the new
`AudioController`. When either reports `playing`, `Material` pauses the other. `Material`'s
playback listeners receive `videoPlaying || audioPlaying` (renamed internally
`mediaPlaying`); the engine's `applyVideoMute` becomes `applyMediaMute` and calls
`metronome.setMuted("media", muteMedia && mediaPlaying)` (the reason key is renamed; the
metronome's per-reason mute and beat-grid behavior are unchanged). The preference storage key
(`fretmonk:metronome:mute-video:<owner>`) and default are unchanged; only the label text
changes (`practice.metronome.mute_video` → "Mute metronome while media plays" / Portuguese
equivalent). "Playing" for audio = the adapter's `playing` event until `pause`/`ended`/
`finished`/`error`/block change.

**Rationale**: FR-014 and FR-014a; the 008 mute already resumes on the beat grid within 1 s of
the listener firing. Keeping the storage key avoids migrating users' saved choice (spec:
"on-device storage unchanged").

**Alternatives considered**: Renaming the storage key to `mute-media` with a migration via
`migrateKey`: extra code and risk for an internal name the user never sees.

## R-09 Plan copies carry audio

**Decision**: `Plans.insert_copy/2` calls a new `copy_audio(copies, now)` right after
`copy_clips/2`, inside the same transaction: every `audio_items` row of the source template
exercises is inserted for the new exercise with the same `url`, `start_seconds`,
`end_seconds`, `name`, `kind`, `position` and a new id. `duplicate_plan/3` copies only blocks
and keeps the same exercises, so the audio is shared by reference as the spec says.

**Rationale**: FR-016 and the clarification on both copy paths; same transaction means a failure
(fault injection points `:plan_copy_*`) leaves nothing behind.

**Alternatives considered**: None reasonable; team templates have no audio today, so the test
gives a template exercise audio rows directly in the fixture.

## R-10 Untrusted text, the link, and data exposure

**Decision**: URL, name and domain are rendered only through HEEx escaping (editor) and
`textContent` (session). The URL is used only as (a) the `src` of the audio element after the
`https:` re-check, and (b) the `href` of "Open in another tab" with `target="_blank"
rel="noopener noreferrer"`. The editor list shows the source domain as text and no link.
`"audio_items"` and `"audio"` are added to `filter_parameters` (`"url"` and `"name"` already
are); the exercises logging sentinel test adds an audio URL and name. Queries keep
`log: false`. No measurement events.

**Rationale**: FR-010, Principle IV ("audio addresses only over a secure protocol"), clarification
on "Open in another tab" (no opener, no referrer).

**Alternatives considered**: Showing the full URL in the editor: the design 03 § 15 shows
"source" text and the spec shows the domain; the full address would only add phishing surface.

## R-11 Testing approach for playback

**Decision**:
- **Vitest (happy-dom)**: `audio_model.test.ts` (interval text, effective end, decide table,
  display name); `audio_controller.test.ts` with a fake `AudioAdapter` and fake clock covering:
  cued without request, start at interval start, stop at interval end ≤ 1 s, end past file
  length, position before start clamped, background return (`visibilitychange`), 10 s timeout,
  error → failed, retry on reselect, Play again; extended `practice_material.test.ts` (section
  shows for audio-only blocks, video pauses audio and vice versa, combined playback signal,
  hide stops audio) and `practice_mute.test.ts`/`practice_engine.test.ts` (mute follows audio).
- **Playwright 1.65.2**: `page.route("https://audio.fretmonk.test/**", …)` fulfills a WAV
  fixture generated in `e2e/support/audio.ts` (a few seconds of tone, `audio/wav`, full body) for
  the playable case; an HTML page, a 404 and `route.abort()` model web page, missing file and
  origin refusal. Specs check the notice, the open-in-tab link attributes, that no request is
  made before play, and that timer and metronome keep running.
- **Manual (pre-merge)**: the real-host start/stop measurement (≥ 10 runs) in
  [quickstart.md](./quickstart.md) § 4.

**Rationale**: Principle III requires automated verification or a documented measurement of the
1 s limits; the fake adapter makes timing deterministic; Playwright's route interception covers
the browser's real media pipeline without an external network.

**Alternatives considered**: An HTTPS fixture server in the e2e stack (needs a certificate and a
new service); real third-party hosts in CI (flaky, external network).

## R-12 Design system

**Decision**: Follow design 03 § 15 for the editor row (name; source and range in 13
`text.tertiary`; secondary type-toggle button; remove) and 04 "Audio that does not play" for
the session failure state (metadata line replaced by the notice in `text.danger`, outline pill
link "Open in a new tab"), with the session list row of 03 § 15 (music-note icon, name, type,
range). Two documented deviations, recorded in `docs/system-design/03-domain-components.md`
§ 15 and `06-screens.md` in the same PR: the editor row has no "Open link" (spec: the editor list
does not offer it) and the session row plays in an embedded player instead of an "Open" button
(spec FR-012). Styles use existing `--fm-*` tokens (list rows, pills, `text.tertiary`,
`text.danger`, `bg.selected` + `accent.default` for the selected item); no new token is
expected — if one is needed it is added to `tokens.json` first and written into both
`tokens.css` copies (022 precedent). Icon: `hero-musical-note`.

**Rationale**: Principle VIII; the spec overrides the pictures where they disagree.

**Alternatives considered**: Keeping "Open link" in the editor (contradicts the clarification).
