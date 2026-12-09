# Research: Exercise List and Editor Screens

**Feature**: `014-exercise-screens` (breakdown `008-design-system/005-exercise-screens`) | **Date**: 2026-12-09

The Technical Context of [plan.md](./plan.md) has no `NEEDS CLARIFICATION` left: the stack is fixed by
the constitution and by features 001–013, and the spec's clarification session settled the
behavior. This file records the starting point found in the code and every design decision the
plan relies on (R-01 … R-17), each with the rejected alternatives.

## Starting point (code read on 2026-12-09)

| Area | Today | Gap against the spec |
|---|---|---|
| List screen `lib/guitar_ritual_web/live/exercises_live.ex` | Stream of `<li class="exercise-item">`, each row one big `<a>` to the editor; origin and category badges; filter form with search `<input>` and a category `<select>`; count in `#exercises-count` (role=status); panels for empty library, invitation, no result (with a primary "New exercise" and a "Clear filters" link). No delete in the list. | Four-column page list row, name not a link, Edit/Customize outline links, two-press Delete, chip filter, catalog no-result sentence + outline Clear, one primary button. |
| Editor `lib/guitar_ritual_web/live/exercise_editor_live.ex` (924 lines) | Single form; category radios styled as chips (`.category-option`); duration/tempos as plain number inputs; clip section; `Delete` opens a `<dialog>` (`#delete-exercise-dialog`) after `request_delete` loads the block count; stale/deleted-elsewhere handling; `SaveIndicator` with a 3 s "Saved". | Steppers, prominent name, summary as definition list, same-button two-press delete, inline "Saved. View exercises" that stays until the next change. |
| Components `exercise_components.ex` | `category_badge`, `origin_badge`, `template_view`, `invitation`, `summary_panel` (`phx-update="ignore"`, filled by the `ExerciseEditor` hook), `confirm_dialog`, `clip_row` (thumbnail only when the oEmbed lookup says available, loop as a checkbox switch, per-row "Preview" and "Remove"), `clip_section` (stacked add-clip fields, primary "Add clip"). | Row, stepper, chip, clip row, inline add form and summary list per design. |
| Client `assets/js/exercise_list.ts`, `exercise_editor.ts`, `clip_preview.ts`, `video_clips.ts`, `clip_player/*` | `LoadState` skeleton on filter change (listens to the `<select>` `change`); summary rendering and dirty check; `ClipPreview` builds a `ClipController` + `createClipPlayerView` on the first per-row Preview press and plays at once. `ClipController.select()` always loads the platform adapter. | Chip filter trigger, two-press delete binder, stepper keys, clip selector, lazy cue without loading the platform player, design player layout. |
| Domain `GuitarRitual.Exercises`, `Plans.count_blocks_using_exercise/2`, `FaultInjection` | `delete_exercise/2` (transaction, `:ok | {:error, :not_found | :template}`), deleting an exercise cascades its plan blocks (005); fault seams `:exercise_save`, `{:load, screen}`. | No new domain rule; one new fault seam `:exercise_delete` for the failed-delete scenario. |
| Catalog | `priv/gettext/default.pot` 194 ids, `pt_BR` complete, `en` only 70 ids (others fall back to the msgid); client catalog `assets/js/i18n/locales/{pt-BR,en}.json`. Design catalog `docs/system-design/strings.{pt-BR,en-US}.json` has flat camelCase keys. | Design copy for the list/editor, en kept in step for every id these screens render, new strings in both languages. |
| CSS `assets/css/app.css` (2,981 lines) | `@tokens-only` blocks: base, shell, public-pages, shared-components (buttons incl. `.outline-button`, `.block-action-danger`, chips), interaction-states, sign-in-screen. The exercise/clip rules (≈ lines 490–1030) are legacy, outside any `@tokens-only` block. | New token-only `exercise-screens` block; legacy exercise/clip rules removed. |

## Decisions

### R-01 — List row: one `<li>` page list row, four flex columns, no breakpoint

**Decision**: Each streamed item is `<li id="exercises-{id}" class="exercise-row">` (`bg.surface`,
`radius.xl`, padding 16 × 20) containing four column `div`s in a wrapping flex row (gap
`space.8`): identity (basis 240, grow 3), defaults (basis 180), material (basis 160), actions
(basis auto, `margin-inline-start: auto`). Every column has `min-inline-size: 0` and long text uses
`overflow-wrap: anywhere`, so at 390 (and 320) the columns stack in source order without sideways
scroll. The exercise name is a plain `<h2 class="exercise-row-name">` (display face 17/600) — not a
link. Column 1's meta line and the defaults line are single interpolated catalog strings
(`exercises.row.meta`, `exercises.row.defaults`), so nothing is concatenated.

**Rationale**: 04 § 1.2 forbids fixed breakpoints; flex bases reproduce the design's column wrap.
A heading per row gives screen-reader users row navigation by heading (the list already has an
`<h1>`).

**Alternatives rejected**: CSS grid with `auto-fit` (cannot give the actions column its "push to
the right" behavior without a breakpoint); keeping the whole row as a link (spec clarification:
the name is not a link and the row now holds buttons, which may not be nested in `<a>`).

### R-02 — Edit and Customize stay plain `href` links styled as outline buttons

**Decision**: "Edit" → `/exercises/:id?{q,category}`; "Customize" → `/exercises/new?template=:id&{q,category}`.
Both are `<a class="outline-button">` with an accessible name that includes the exercise name
(`exercises.edit_named`, existing `exercise.template.customize_named`). The template read-only view
at `/exercises/:id` (009) is unchanged and still reachable by address.

**Rationale**: The list already uses plain `href`s (existing test expectations and the editor's
leave guard install on a fresh mount); navigation is a link (02 § 1). Repeated "Edit" names on a
page are ambiguous for assistive technology, hence the named variant.

**Alternatives rejected**: `<.link navigate>` (changes the mount path that 003/009 tests rely on for
no user-visible gain); a `<button>` that `push_navigate`s (navigation as a button violates 02 § 1).

### R-03 — Two-press delete: one client binder, server only for impact and delete

**Decision**: A new client module `assets/js/two_press_delete.ts` exports a pure state machine
(`idle → armed → deleting → idle | gone`) and `bindTwoPressDelete(root, deps)`, used by both the
list hook (`ExerciseList`) and the editor hook (`ExerciseEditor`). The server renders each button
`<button type="button" data-two-press-delete data-exercise-id data-confirm-label="Confirm deletion of {name}" aria-label="Delete {name}" data-state="idle">`
with two visible spans (`Delete` / `Confirm deletion`) switched by CSS on `data-state`, an empty
impact element `#delete-impact-{id}` and an empty in-row alert `#delete-error-{id}` (role=alert).
`phx-mounted={JS.ignore_attributes(["data-state", "aria-label", "aria-describedby"])}` keeps
LiveView patches from resetting the client-owned state (same technique as the existing
`confirm_dialog`).

- **First press**: state `armed`, danger style, `aria-label` = confirm label, focus unchanged, the
  confirm label is written to the screen's polite region; `pushEvent("delete_impact", {id}, reply)`
  returns `{impact: "usado em 2 blocos" | null}` (server-rendered with `ngettext`, so the client
  needs no plural rules); when non-null it fills `#delete-impact-{id}` and is linked via
  `aria-describedby`.
- **Second press** is accepted only once the impact reply has arrived (a fast double click can
  never skip the block-impact warning); it pushes `delete_exercise` with a reply.
- **Revert** to `idle` without deleting on: `Escape` keydown on the button, `focusout`, any
  `pointerdown` outside the button (Safari does not focus buttons on click, so `focusout` alone
  misses mouse users), or arming another button (single armed instance per binder). No timeout.
- **Offline** (hook `disconnected` or `navigator.onLine === false`) or no reply within 10 s: the
  button returns to `idle` and the in-row alert shows `exercises.delete_failed`
  (text carried in `data-failed-message` on the region). Deletes are never queued.

**Rationale**: The revert rules are pure DOM-focus behavior that must react without a round trip;
the data the server owns (block count, the delete itself, the success copy) stays on the server
(Principle II). One module for both screens satisfies "the same pattern" (FR-004) and is unit
testable in Vitest.

**Alternatives rejected**: server-held `armed` assign with `stream_insert` re-render (every revert
— blur, Escape — would need a round trip and races with the second click); keeping the `<dialog>`
(the design and FR-004 require the same-button pattern); a timeout revert (spec: penalizes slow
and assistive-technology users).

### R-04 — Server side of delete in the list: `stream_delete` + recount, typed reply

**Decision**: `ExercisesLive.handle_event("delete_exercise", %{"id" => id}, socket)` calls
`FaultInjection.maybe_fail!(:exercise_delete)` then `Exercises.delete_exercise/2`:
`:ok` and `{:error, :not_found}` → `stream_delete_by_dom_id(socket, :exercises, "exercises-#{id}")`,
`library_counts/1` re-read, `shown_count - 1`, reply `%{status: "deleted", message: "Exercício excluído."}`
(not-found is treated as success, spec "already deleted elsewhere"); `{:error, :template}` → reply
`%{status: "refused"}` (unreachable from the UI, guarded server-side as 009 requires);
`DBConnection.ConnectionError`/`Postgrex.Error` → reply `%{status: "failed", message: …}`. The
client moves focus to the next row's first action, else the previous row's, else
`#exercises-heading` (`tabindex="-1"`), computing the target before the push. When `own_count`
reaches 0 the invitation renders; when `total_count` reaches 0 the empty-library section renders.
`delete_impact` replies with `Plans.count_blocks_using_exercise/2` rendered through
`plan.used_in_blocks.*`.

**Rationale**: `stream_delete` keeps other rows' DOM (and focus) intact; a reset would rebuild the
list. Re-reading counts is one cheap aggregate and keeps "N of M" right under concurrent edits.

**Alternatives rejected**: `push_navigate` back to the list after delete (loses focus position and
re-renders everything); trusting the client's count (another tab may have changed the library).

### R-05 — Editor delete uses the same binder and keeps 003's navigation

**Decision**: `#delete-exercise` (outline, only when `@exercise` is a stored own exercise) gets the
R-03 attributes; the editor handles `delete_impact` and `delete_exercise` events, replying
`failed` on a DB error, otherwise `put_flash(:info, "Exercício excluído.")` + `push_navigate` to
`/exercises?{q,category}` exactly as `confirm_delete` does today. `request_delete`,
`cancel_delete`, `confirm_delete`, `#delete-exercise-dialog`, `#cancel-delete`, `#confirm-delete`
and the `exercise.delete_confirm.*`/`exercise.cancel` ids are removed. The unsaved-changes and
stale dialogs stay (they are not destructive two-step actions).

**Rationale**: FR-004/clarification: one destructive pattern everywhere; 003 placement kept.

**Alternatives rejected**: keeping the dialog only in the editor (two patterns for one action).

### R-06 — Category filter: chip buttons that patch the address

**Decision**: The `<select>` becomes `<div role="group" aria-labelledby="exercise-category-label" id="exercise-category-chips">`
with `<button type="button" class="chip" aria-pressed phx-click="filter_category" phx-value-category="…">`
for "All" (`exercises.filter.all`) and each `Category.all/0` (12-point dot + name, full chip size,
min height 44). The server toggles: pressing the selected category or "All" clears it; it then
`push_patch`es `/exercises?{q,category}` (replace) as `filter` does today. The search input stays in
`#exercise-filter-form` with `phx-change="filter"` and 200 ms debounce; `filter` now reads the
category from the assigns, not from the form. The `ExerciseList` hook starts its `LoadState` on a
chip `click` instead of the select `change`.

**Rationale**: Single-select toggle chips with `aria-pressed` are exactly 02 § 2.1 + § 1.4; the
address stays the source of the view (existing behavior and tests on `?category=`).

**Alternatives rejected**: radio inputs styled as chips (radio cannot be "pressed again to return to
all"); `<.link patch>` chips (links cannot report a pressed state).

### R-07 — No-result and empty states, one primary button

**Decision**: `#exercises-no-results` shows `exercises.empty` ("Nenhum exercício com esse filtro.
Limpe a busca ou crie um novo exercício.") and an outline `<button id="clear-filters" phx-click="clear_filters">`
(`common.clear`) that patches to `/exercises`. `#no-results-new-exercise` is removed.
`#empty-new-exercise` and `#invitation-new-exercise` change from `primary-button` to
`outline-button`. `#new-exercise` in the header remains the only `primary-button`/`action-link` on
the page; a test asserts exactly one primary per state.

**Alternatives rejected**: keeping a primary in the empty states (breakdown: "only primary button").

### R-08 — Stepper component: native number input as the spinbutton

**Decision**: New `ExerciseComponents.stepper/1`: a well (`bg.page`, `border.subtle`, `radius.lg`,
padding 14) with a visible `<label>`, then `−` button, `<input type="number" inputmode="numeric" min max step>`
styled in the display face (26/600, tabular, no native spin arrows) with the unit beside it, and
`+` button. Buttons are 44-point circular, `type="button"`, `aria-label` from `common.decrease` /
`common.increase` with the label interpolated, `aria-controls` the input, and `disabled` when the
current value is at its limit (rendered by the server from the form value and updated immediately
by the client). The `ExerciseEditor` hook handles `[data-stepper-step]` clicks with a pure function
`stepValue(raw, direction, {min, max, step})`: from a valid value it moves one step; from an
off-step or out-of-range typed value it moves to the next valid value in that direction, clamped
to `[min, max]`; it then sets the input value and dispatches `input` so `phx-change` and the
summary run. Up/Down arrows are the native number-input behavior. Typed invalid values are not
corrected; the existing changeset messages render below the stepper after a save attempt
(`validate_inclusion` 5..120//5; `validate_number` 40..240).

**Rationale**: A native `type=number` input already exposes the spinbutton role, min/max/value to
assistive technology and arrow-key stepping (Principle V), and it is still a plain form field for
`phx-change`/`phx-auto-recover`.

**Alternatives rejected**: `role="spinbutton"` on a `div` (re-implements keyboard, form submission
and recovery); server round trip per −/+ press (needless latency; summary must follow at once).

### R-09 — Summary card: plan preview + inline definition list, still hook-rendered

**Decision**: `summary_panel/1` keeps `phx-update="ignore"` and the hook-driven preview
(`editor.summary.in_plan` heading, category dot + name, name or "Untitled exercise", duration,
start→target). Below, `<dl id="summary-material">` with one row `<dt>Video clips</dt><dd id="summary-videos">2 videos</dd>`,
and `<p id="summary-instructions-only">Só instruções</p>`; exactly one of the two is `hidden`.
`renderSummary` counts `.clip-row` in the form and uses a pre-pluralised map
`data-video-counts` (0..20, as R-12 of 004 did) so no plural rules run on the client.

**Alternatives rejected**: rendering the summary on the server (round trip per keystroke; the
summary works offline today).

### R-10 — "Saved. View exercises" stays until the next change

**Decision**: `SaveIndicator.saved()` gains an option `{sticky: true, link: {href, label}}`
(default behavior unchanged for the theme and plan hosts). The editor calls it with
`href = /exercises?{q,category}` (from `data-view-href` on `#exercise-save-indicator`) and the
label `editor.view_exercises`; the text is `editor.saved` ("Salvo."), with the check icon in
`text.success`, inside the existing polite region. The editor hook calls `indicator.clear()` on
the form's next `input`/`change`. "Not saved. Your changes are still on screen." + "Try again"
(012) is unchanged.

**Alternatives rejected**: keeping the 3 s timer (the message holds a link; a timed link fails
WCAG 2.2.1 for slow users); server-rendered success line (it would vanish on the next `validate`
patch in an uncontrolled way and duplicate the indicator).

### R-11 — Clip rows: always-on thumbnail with a CSS placeholder, toggle chip as a server event

**Decision**: `clip_row/1` renders, in order: `<span class="clip-thumb">` (112 × 64, `radius.sm`,
neutral placeholder background) containing `<img src={YouTube.thumbnail_url(id)} alt="" loading="lazy" referrerpolicy="no-referrer">`
for every clip (a failed image with empty `alt` paints nothing, so the placeholder shows; no
inline script needed); the name; the range `ClipTime.interval/2` (spaced en dash, tabular) with
`editor.video.length` ("1:25 de duração"); the link `<a href={YouTubeLink.watch_url(id)} target="_blank" rel="noopener noreferrer">`
whose text is a new `YouTubeLink.display_url/1` (`youtube.com/watch?v={id}`); a "Loop clip" chip
`<button type="button" aria-pressed phx-click="toggle_clip_loop" phx-value-key>` plus the hidden
`exercise[clips][i][loop]` input carrying the draft value; and a 44-point circular outline remove
button (`hero-x-mark`, `aria-label` `editor.video.remove`). The per-row "Preview" button is
removed. The 004 availability line ("unavailable" + "Open on YouTube") stays for unavailable videos.

`toggle_clip_loop` flips `loop` for that key in `@clips`; the hidden input re-renders, so Save,
the dirty check (`clipTuples`) and `readClip` all keep reading the hidden input.

**Rationale**: A pressed-state toggle (02 § 1.4) rather than a checkbox; the draft lives in server
assigns already (`@clips`), so a server event is the smallest change and keeps one source of truth.

**Alternatives rejected**: a checkbox styled as a chip (reports "checked", not "pressed"); a
client-only toggle writing the hidden input (two writers of the same draft value).

### R-12 — Add-clip inline form and announced field errors

**Decision**: `#clip-fields` becomes an inline wrapping flex row (gap 12, bottom-aligned) with
flex proportions 3/1/1/2 for link, start, end, name, then the secondary `#add-clip`
(`secondary-button`, was primary). Time inputs get `inputmode="numeric"`, placeholder "0:00",
tabular figures. `ClipInput` error messages are reworded to the design fix-it copy
(`editor.video.error.link` / `.time` / `.order`; the existing ids `clip.error.*` in `errors.pot`
keep their ids, values change). Each error `<p class="field-error">` sits directly below its field
and is referenced by `aria-describedby`; on a failed add, the server also fills the persistent
`#clip-alert` (role=alert, visually hidden) with the same messages and pushes `clip:focus_invalid`
(existing). Limits unchanged (20 clips, 720:00, 100 characters).

**Rationale**: Content inserted into a live region that already exists is the reliable way to get
an immediate announcement (04 § 4.4); focus moves to the first invalid field as
today.

**Alternatives rejected**: `role="alert"` on each newly inserted error `<p>` (announcement of
inserted alerts is inconsistent across screen readers).

### R-13 — Clip preview: selector + lazy cue + design layout of the shared view

**Decision**: `clip_preview.ts` is rewritten around the draft rows instead of per-row buttons:

- The `#clip-preview` container (`phx-update="ignore"`) is shown when `#clip-list` has at least one
  `.clip-row`; a `MutationObserver` on `#clips-section` rebuilds the selector from `readClip(row)`
  for every row, in order.
- **Selector**: `<div role="group" aria-label={editor.video.preview.clips}>` of buttons with
  `aria-pressed` (single rule), name (14/500) and range (12, `text.tertiary`), min height 48.
  First clip selected by default.
- **Lazy loading**: a new `ClipController.cue(clip)` sets `{clip, status: "idle", loop: clip.loop,
  position: clip.start}` without creating the platform adapter; `togglePlay()` from `idle` with a
  cued clip calls `select(clip, {play: true})`. Picking a clip calls `select(clip, {play: true})`.
  So opening the editor makes no request to the video platform (FR-014).
- **Removal**: if the selected row disappears, playback stops and the first remaining clip is cued
  (`select(…, {play: false})` once the adapter exists, `cue` otherwise); with no rows the container
  is hidden and the controller stopped.
- **Layout**: `createClipPlayerView` takes `{layout: "design"}` (preview only): the 72-point media
  button and the clip name over the 16:9 `bg.media` area while not playing; position bar as
  elapsed `<span>` · `<progress>` (spans only the clip) · length `<span class="text-tertiary">`,
  tabular, updated by the existing 250 ms poll; controls row: "Back to clip start" (secondary),
  "Loop clip" chip (`aria-pressed`, playback only — `controller.setLoop`, never the draft), speed
  pill segmented control 0.5×/0.75×/1× (`aria-pressed`, 36-point pill with a `::before` hit area
  extended to 44), and "Open on YouTube" (13) at the clip start on the right. The practice screen
  keeps the default layout until `008-design-system/007-practice-screen`.

**Rationale**: Reuses the 007 controller (start/end/loop enforcement already verified against
Principle III) and changes only presentation and the load trigger.

**Alternatives rejected**: a second player implementation for the editor (duplicates timing
logic); restyling the shared view for practice too (out of this feature's scope; practice gets its
own design pass).

### R-14 — Editor layout and form styling

**Decision**: `.exercise-editor` is a wrapping flex row: form `flex: 999 1 600px`, summary
`flex: 1 1 300px`, both `min-inline-size: 0`, gap 24; source order form → summary so the stack is
form first. Name field is the prominent field (48 high, 17 text); category radios keep radio
semantics (`role=radiogroup` from `<fieldset>` + radios) and are styled as toggle chips with a
12-point dot and name; selected = single rule. Instructions textarea 3 rows min, vertical resize.
Stepper group: wrapping flex, basis 200–240, gap 16. At 320 the main padding drops to 16 (04 § 1.4)
through the existing shell rule.

### R-15 — Catalog: design keys mapped to Gettext ids, en filled for both screens

**Decision**: Gettext ids follow the existing `^[a-z0-9_]+(\.[a-z0-9_]+)+$` rule; design keys are
snake-cased (`editor.viewExercises` → `editor.view_exercises`). Existing ids are reused where they
already render the same idea; their pt_BR values are updated to the design catalog copy
(e.g. `exercise.origin.own` "Meu" → "seu exercício"). New ids and removed ids are listed in
[contracts/catalog-keys.md](./contracts/catalog-keys.md). Every id rendered by the list and editor
gets an `en` msgstr (today `en` covers 70 of 194). Two keys are added to the design catalogs in
both languages: `exercises.origin.template` ("template" / "modelo") and the delete feedback
strings. The client catalog (`assets/js/i18n/locales/*.json`) gains the preview and save-indicator
keys. No string is built from fragments; plurals use `ngettext` (server) or pre-pluralised maps.

**Alternatives rejected**: renaming every existing id to the design key (churns 003/004/009 code
and tests for no user-visible change).

### R-16 — Fault seam for the failed-delete scenario

**Decision**: `FaultInjection` gains the key `:exercise_delete` (same `fail_next!/maybe_fail!`
mechanism, compiled only with `:test_routes`) and a test route
`POST /__test__/exercises/fail-next-delete` in the existing test-only scope, used by Playwright;
ExUnit arms it directly.

### R-17 — Testing strategy and no new dependency

**Decision**: ExUnit (LiveViewTest + LazyHTML) for server rendering and events of both screens;
Vitest (happy-dom) for `two_press_delete.ts`, `stepValue`, summary rendering, sticky save
indicator, clip preview selector/lazy cue and the design view; Playwright 1.65.2 for each user
story, widths 320/390/1440/1920, both themes, axe, and the existing fake YouTube IFrame API
(`e2e/support/fake_youtube_iframe_api.js`) to assert no platform request before play. No new Hex
or npm package.

**Alternatives rejected**: a component-test library for LiveView hooks (Vitest + happy-dom already
covers the hooks in this repo).
