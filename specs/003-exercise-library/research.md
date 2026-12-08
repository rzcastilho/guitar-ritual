# Research: Exercise Library (003-exercise-library)

Phase 0 output of `/speckit-plan`. Every item below resolves a design question raised by
[spec.md](./spec.md) against the existing code from 001-skeleton and 002-google-sign-in
(Phoenix 1.8, LiveView 1.1, Ecto 3.13, PostgreSQL 18 as compose `db`, Elixir 1.20.5 / OTP 28.5,
Node 24.23 from `mise.toml`). Every open question is resolved below. Format per item:
**Decision**, **Rationale**, **Alternatives considered**.

## R-01 Context and module layout (Principle VI, constitution stack "Backend")

- **Decision**: New context `GuitarRitual.Exercises` (the "exercise library" component of the logical
  architecture) with schema `GuitarRitual.Exercises.Exercise`, a pure helper
  `GuitarRitual.Exercises.Category` (the fixed list, color tokens, catalog keys) and
  `GuitarRitual.Exercises.NameKey` (normalisation for search, ordering and duplicate detection,
  R-04). Every public function takes `%GuitarRitual.Accounts.Scope{}` as its first argument and
  filters by `scope.user.id` (R-07). Web side: two LiveViews in the existing `:frame`
  `live_session` — `GuitarRitualWeb.ExercisesLive` (list, replaces the 001 placeholder) and
  `GuitarRitualWeb.ExerciseEditorLive` (`:new`, `:edit`) — plus function components in
  `GuitarRitualWeb.ExerciseComponents` (category badge, summary panel, confirm dialog).
- **Rationale**: Mirrors the `Accounts` context from 002 and the Phoenix 1.8 scope convention;
  two LiveViews keep list-state (search/filter stream) and editor-state (form, version, dirty
  baseline) apart, each small enough to test in isolation.
- **Alternatives considered**: One LiveView with `live_action` `:index | :new | :edit` — rejected:
  mixes two unrelated state machines and makes the editor's full-document entry (R-10) awkward.
  LiveComponents for the editor — rejected by AGENTS.md ("avoid LiveComponents").

## R-02 Storage shape of an exercise (DM-2 subset, FR-008)

- **Decision**: One table `exercises` (binary-id PK, `user_id` FK → `users` `ON DELETE CASCADE`,
  `name` text, `name_key` text, `category` varchar enum string,
  `default_duration_minutes` smallint, `default_start_bpm` smallint, `default_target_bpm`
  smallint, `instructions` text, `lock_version` integer default 1, `inserted_at`/`updated_at`
  `utc_datetime_usec`). Database `CHECK` constraints repeat every range rule so no invalid row can
  exist even if a caller bypasses the changeset. Index `(user_id, name_key, inserted_at)` serves
  listing order, search and duplicate lookups. Details in [data-model.md](./data-model.md).
- **Rationale**: Fields are exactly those the clarification lists for this feature; origin,
  copied-from, tuning and material are added by later migrations without touching these columns.
  `utc_datetime_usec` keeps "ties by creation time, oldest first" deterministic for exercises
  created in the same second (seeding 500 in a test).
- **Alternatives considered**: Postgres enum type for `category` — rejected: altering a PG enum is
  heavier than changing a `CHECK`, and `Ecto.Enum` over a string is the project's existing idiom
  (`users.provider`). Separate `categories` table — rejected: the set is fixed by the spec and its
  names come from the catalog, not data.

## R-03 Validation rules and where they live (FR-008, FR-010, SC-003)

- **Decision**: `Exercise.changeset/2` casts `name, category, default_duration_minutes,
  default_start_bpm, default_target_bpm, instructions`. `name` is trimmed before validation
  (`update_change(:name, &String.trim/1)`), so whitespace-only becomes empty → `validate_required`.
  `validate_length(:name, max: 100, count: :codepoints)` and `(:instructions, max: 10_000,
  count: :codepoints)` count Unicode code points — the same unit as PostgreSQL `char_length` in the
  `CHECK` constraints — so the changeset and the database never disagree. Length-bearing columns
  are `text` (no `varchar(n)`), so a too-long value can only hit the named `CHECK`, which
  `check_constraint/3` turns into a field error. Grapheme counting (Ecto's default) was rejected:
  graphemes ≤ code points, so a 100-grapheme name of multi-code-point clusters would pass the
  changeset and then fail the database with a generic error instead of a message by the field. Duration: `validate_inclusion(..., 5..120//5)`
  so 0, 3, 7, 125 fail with one message. Tempos: `validate_number(greater_than_or_equal_to: 40,
  less_than_or_equal_to: 240)` on `:integer` fields; a decimal like `60.5` fails the integer cast
  and gets its own "must be a whole number" message (custom cast-error message key). Start and
  target are independent (no cross-field rule). `instructions` is stored as typed (no trim,
  line breaks kept); an empty string is stored as `""` via `empty_values: [nil]` for that field
  so typed whitespace is not lost silently. Every message is a Gettext key in the `errors` domain.
- **Rationale**: Changeset errors map 1:1 to the `<.input>` component's per-field error slot, which
  already renders the message next to its field with `aria-describedby`; DB constraints are the
  second line of defense.
- **Alternatives considered**: Duration as a `<select>` with 24 values — rejected: it hides the
  "refused with a message" path the spec tests, and a number input with `step=5` is equally
  keyboard-friendly. Client-side validation as the source of truth — rejected: the server is the
  source of truth (Principle II); the form is `novalidate` so the server's catalog messages are
  the only ones shown.

## R-04 Case- and accent-insensitive search, ordering and duplicate detection (FR-001, FR-004, FR-013)

- **Decision**: Compute a `name_key` in Elixir on every insert/update:
  `name |> String.trim() |> :unicode.characters_to_nfd_binary() |> strip combining marks (\p{Mn})
  |> String.downcase()` (`GuitarRitual.Exercises.NameKey.normalize/1`). Store it in `name_key`.
  - Ordering: `ORDER BY name_key, inserted_at, id`.
  - Search: the query is normalised with the same function; empty → no condition; otherwise
    `name_key LIKE '%' || escaped || '%'` with `%`, `_` and `\` escaped.
  - Duplicate warning: after a successful save, `exists?(user_id = ^uid and name_key = ^key and
    id != ^id)`.
- **Rationale**: One normalisation shared by all three rules guarantees they agree ("escala" finds
  "ESCALA" and "Escálas" and the same pair counts as a duplicate). Pure Elixir is unit-testable and
  needs no database extension. At ≤ 500 rows per user filtered by the `user_id` index prefix, a
  sequential `LIKE '%…%'` over one user's rows is sub-millisecond, far under SC-002's 1 s.
- **Alternatives considered**: `unaccent` extension + functional index — rejected: `unaccent()` is
  not `IMMUTABLE`, so it needs a wrapper function to be indexable, adds an extension to the
  migration and backup/restore path, and buys nothing at this scale. `pg_trgm` — rejected: fuzzy
  match is not required. `citext` — handles case only, not accents. ICU nondeterministic collation
  — rejected: `LIKE` is not supported on nondeterministic collations in PostgreSQL.

## R-05 Optimistic concurrency between tabs (FR-017, US5)

- **Decision**: `lock_version` integer column + `Ecto.Changeset.optimistic_lock(:lock_version)`.
  The editor keeps the `lock_version` it loaded or last saved. `Exercises.update_exercise(scope,
  id, expected_version, attrs)` runs `Repo.update` with `stale_error_field: :lock_version`, so a
  stale write returns `{:error, changeset}` instead of raising. On stale, the context re-reads by
  `(id, user_id)`: row present → `{:error, :stale, latest}`; row absent → `{:error, :not_found}`.
  - **Reload** assigns `latest` (values + version) to the form and resets the dirty baseline.
  - **Overwrite** re-submits this tab's values with `latest.lock_version` (last save wins).
  - **Save as new exercise** (deleted elsewhere) calls `create_exercise/2` with the typed values.
  - Two tabs that never save are never compared, so they are never warned.
- **Rationale**: Ecto's built-in optimistic lock is a single `UPDATE … WHERE id = ? AND
  lock_version = ?`, atomic and race-free; no extra reads on the happy path.
- **Alternatives considered**: Compare `updated_at` timestamps — rejected: second/µs collisions and
  clock skew make it weaker than a counter. PubSub push to other tabs ("changed elsewhere" live) —
  rejected: the clarification fixes detection at save time; push adds subscriptions for no
  required behavior.

## R-06 Save failure handling (FR-016, US5-1, EC-2.10)

- **Decision**: The editor's `handle_event("save", …)` calls the context inside a `try/rescue` for
  `DBConnection.ConnectionError`, `Postgrex.Error` and any other unexpected exception (logged
  without parameters); any rescue or `{:error, :unavailable}` keeps the submitted params in the form, sets
  `save_state: :failed`, and renders the catalog message `exercise.save.failed` ("was not saved,
  try again") in an `role="alert"` region. Writes are single statements, so a failure stores
  nothing partial. Connection loss in the browser is handled by an editor hook (R-09): when the
  socket is disconnected (`disconnected()` callback) while a submit is in flight or a submit is
  attempted offline, the hook shows the same message from a server-rendered template and keeps the
  form untouched; on `reconnected()` LiveView's default form auto-recovery re-sends the typed
  values (`phx-change="validate"` on the form) so nothing is lost. A fault seam
  `GuitarRitual.Exercises.FaultInjection` (compiled only when `:test_routes` is on — test and e2e
  builds) lets ExUnit and Playwright force the next save to fail; it is a no-op module in prod.
- **Rationale**: Covers server-side errors (ExUnit) and network loss (Playwright
  `context.setOffline`) with the same user-visible outcome and no error codes.
- **Alternatives considered**: Mox/behaviour for the Repo — rejected: adds a dependency; the
  compile-gated seam follows 002's `test_routes` pattern. Retrying automatically — rejected: the
  spec says the user retries with "Save".

## R-07 Ownership and not-found (FR-019, SC-004, Principle II)

- **Decision**: Every query starts from `from e in Exercise, where: e.user_id == ^scope.user.id`.
  `get_exercise(scope, id)` returns `nil` for missing, foreign or malformed (non-UUID, cast with
  `Ecto.UUID.cast/1`) ids. The editor's `mount` raises `Ecto.NoResultsError` for all three (Plug maps it to
  404 and the existing 001 404 page renders), so the outcome is
  identical. Delete is `Repo.delete_all(where id and user_id)`, returning the count; 0 → `:not_found`.
  `user_id` is never cast — it is set from the scope on the struct.
- **Rationale**: Uniform 404 avoids an existence oracle; reusing the 001 404 page keeps the
  catalog-covered, accessible not-found screen.
- **Alternatives considered**: Row-level security in PostgreSQL — rejected as beyond the simplest
  fit for one node; scoped queries plus a cross-user test matrix give the same guarantee.

## R-08 List screen: streams, query params and count (FR-001, FR-004–FR-006, NFR-1.1/1.4)

- **Decision**: `ExercisesLive` reads `q` and `category` in `handle_params/3`; invalid categories
  fall back to "all". It calls `Exercises.list_exercises(scope, q: q, category: c)` and
  `Exercises.count_exercises(scope)` and resets a stream `:exercises` (`reset: true`), assigning
  `shown_count` and `total_count` separately (streams cannot count). The search input
  (`phx-change="filter"`, `phx-debounce="200"`) and the category `<select>` sit in one form; on
  change the LiveView `push_patch(to: ~p"/exercises?#{params}", replace: true)` so the address
  always holds the current query without adding a history entry per keystroke. "Clear filters" is
  a patch to `/exercises`. The count uses `ngettext("exercises.count.one", "exercises.count.other",
  total, shown: n)` ("%{shown} de %{count} exercício(s)"). States: `total == 0` → empty-library
  panel; `shown == 0 and total > 0` → no-results panel with "Clear filters" and "New exercise".
  Each item is a plain `<a href>` to `/exercises/:id?<list query>` (R-10).
- **Rationale**: Server-side filtering at 500 rows is one indexed query (~ms) + a diff of ≤ 500 list
  items; 200 ms debounce + round trip stays well under 1 s. `replace: true` makes the browser's
  back button from the editor land on the list with the last query, as required.
- **Alternatives considered**: Client-side filtering of all 500 items — rejected: duplicates the
  normalisation in TypeScript and is unnecessary at this size. Pagination/infinite scroll —
  rejected by clarification (no pagination).

## R-09 Editor client behavior: immediate summary, dirty tracking, leave guard (FR-011, FR-014, NFR-1.3)

- **Decision**: One external TypeScript hook `ExerciseEditor` in `assets/js/exercise_editor.ts`
  (registered in `app.ts`, unit-tested with Vitest + happy-dom), mounted on the editor form:
  - **Summary**: on every `input`/`change` event it re-renders the summary panel's text nodes from
    the form values (name or the "Untitled exercise" placeholder, category marker + label,
    duration, start → target). The summary panel is `phx-update="ignore"` so the hook owns it
    after mount; the hook also re-renders in `updated()` so server-driven value changes (Reload,
    save of a new exercise) are reflected. Formatting templates and category labels are read from
    `data-*` attributes rendered by the server from Gettext (one catalog source, no duplicated
    strings).
  - **Dirty tracking**: the server renders `data-baseline` (JSON of the last stored values, or the
    new-exercise defaults). The hook serialises the current form with the same normalisation as the
    server (trimmed name) and compares. After a successful save or Reload the server updates
    `data-baseline`, and `updated()` recomputes, so the editor counts as clean.
  - **In-product leave**: when dirty, a capture-phase `click` listener on `document` intercepts
    any `a[href]` that would leave the editor (menu, "Back to list", account menu links) and
    sign-out forms, opens the server-rendered "unsaved changes" `<dialog>` with **Stay** (closes,
    focus returns to the trigger, values intact) and **Discard changes** (clears dirty and follows
    the original navigation via `this.js().navigate(href)` for live links or `location.assign` for
    plain links).
  - **Browser leave**: `beforeunload` calls `preventDefault()` while dirty (standard browser
    prompt on close/reload/typed URL/back).
- **Rationale**: Meets "no server round trip for values to appear" and gives exact dirty semantics
  (values differ from last stored), without per-keystroke server state. Hook is TypeScript in
  `assets/js` like the existing modules, so Vitest covers it.
- **Alternatives considered**: Server-side dirty tracking via `phx-change` and a server-rendered
  summary — rejected: the summary would wait for a round trip (violates NFR-1.3 as clarified) and
  in-product link interception still needs client code. Colocated hook — rejected: colocated hooks
  are plain JS inside HEEx and are not reachable by the Vitest suite.

## R-10 Browser back button from a dirty editor (FR-014)

- **Decision**: Links that open the editor (list items, "New exercise") are plain `href` links
  (full document load), not `<.link navigate>`. The editor therefore begins a new document, and
  the browser's back button from it is a real document navigation, which fires `beforeunload`
  (R-09). After the first save of a new exercise, the LiveView `push_patch(to:
  ~p"/exercises/#{id}?…", replace: true)` so the address opens the stored exercise without adding
  a history entry.
- **Rationale**: LiveView's own `popstate` navigation between LiveViews in one document cannot be
  cancelled and does not fire `beforeunload`; a fresh document makes the browser's standard
  confirmation apply, exactly as the clarification requires. Cost: one full page load per opened
  exercise (well under the 2 s budget; assets are cached).
- **Alternatives considered**: Intercept `popstate` and re-push the state while showing the dialog
  — rejected: fragile against LiveView's own popstate handler and inconsistent across browsers.

## R-11 Confirmation dialogs (FR-014, FR-015, FR-017, Principle V)

- **Decision**: Native `<dialog>` elements opened with `showModal()` — gives modal focus trapping,
  `Esc` to cancel, inert background and top-layer rendering. A small shared function component
  `<.confirm_dialog id=… title=… >` with an `aria-labelledby` title, `aria-describedby` body and two
  44 px buttons. Server-driven dialogs (delete, stale-version conflict) are opened through
  `JS.dispatch("gr:open-dialog", to: "#id")` / closed via `"gr:close-dialog"`, handled by a tiny
  `Dialog` helper in `assets/js/dialog.ts` that records `document.activeElement` on open and
  restores focus on close. The unsaved-changes dialog is opened by the editor hook directly.
  Delete confirmation names the exercise via `{@exercise.name}` (escaped text).
- **Rationale**: Native dialog is the most accessible primitive with the least code; focus return is
  the only piece browsers do not guarantee uniformly.
- **Alternatives considered**: `window.confirm` — rejected: its text cannot come from the catalog in
  all browsers' chrome, cannot be styled to 44 px targets, and cannot be asserted with axe.
  Hand-built div modal with a focus trap — more code, same result.

## R-12 Announcements and messages (FR-012, FR-013, FR-016, FR-017, Principle V)

- **Decision**: The editor has one polite live region `#exercise-status` (`role="status"`) for the
  save confirmation (+ duplicate-name warning sentence in the same region), and one assertive
  region `#exercise-alert` (`role="alert"`) for failures, the "changed elsewhere" and "deleted
  elsewhere" notices. Field errors use the `<.input>` component (`aria-invalid`,
  `aria-describedby` → error id); on a refused save focus moves to the first invalid field. After
  delete, the list shows the deletion notice in the frame's existing flash/live region.
- **Rationale**: Keeps announcements predictable; matches the 002 notice pattern (polite region,
  no focus theft) except for errors, where moving focus to the first invalid field is the WCAG
  3.3.1 recommended practice.
- **Alternatives considered**: Toasts that disappear — rejected: timed content harms screen-reader
  and low-vision users; the confirmation stays until the next change.

## R-13 Category colors (FR-003, SC-006, Principle V)

- **Decision**: Six CSS custom properties, each used for a 0.75 rem round marker (non-text,
  needs ≥ 3:1 against white) next to the category name rendered in `--color-text` (≈ 17:1):

  | Category (`category` value) | Token | Hex | Contrast vs `#ffffff` (approx.) |
  |---|---|---|---|
  | Warm-up (`warm_up`) | `--color-category-warm-up` | `#b45309` | 5.0:1 |
  | Technique (`technique`) | `--color-category-technique` | `#1d4ed8` | 6.7:1 |
  | Theory (`theory`) | `--color-category-theory` | `#6d28d9` | 7.1:1 |
  | Repertoire (`repertoire`) | `--color-category-repertoire` | `#047857` | 5.5:1 |
  | Improvisation (`improvisation`) | `--color-category-improvisation` | `#be123c` | 6.0:1 |
  | Ear training (`ear_training`) | `--color-category-ear-training` | `#0e7490` | 5.4:1 |

  Hues are spread around the wheel (amber, blue, violet, green, rose, cyan) and the marker has a
  distinct shape-independent label next to it, so no meaning depends on color (protanopia /
  deuteranopia pairs like green/rose are still distinguished by the text). The marker is
  `aria-hidden="true"`; the accessible name is the text.
- **Rationale**: Every value clears 4.5:1 even though 3:1 suffices for a non-text marker, so the
  same token can be reused for a colored text accent later.
- **Alternatives considered**: Color-only chips — forbidden by FR-003.

## R-14 Untrusted text and logs (FR-020, Principle IV)

- **Decision**: Name and instructions are rendered only through HEEx interpolation (escaped); the
  instructions preview in the editor is a `<textarea>` and nothing renders Markdown or links. CSS
  `white-space: pre-wrap` keeps line breaks where instructions are shown as text. Add
  `config :phoenix, :filter_parameters, ["password", "secret", "token", "name", "instructions",
  "q", "exercise"]` so Phoenix/LiveView parameter logging (dev `debug` level, and any error report)
  never prints exercise content or search text. Error reports from
  `GuitarRitual.Observability.ErrorReporter` carry only module, correlation id and exception
  class — a CaptureLog test asserts no name/instructions/query in logs for create, update, failed
  save, search and delete. No usage measurement is emitted by this feature.
- **Rationale**: Search text can contain exercise names, so it is treated as exercise content.
- **Alternatives considered**: Sanitising HTML on input — rejected: the spec requires literal
  display; escaping at render is correct and lossless.

## R-15 New-exercise defaults and "Save as new" (FR-007, FR-017)

- **Decision**: `Exercises.new_exercise_defaults/0` returns `%{category: :technique,
  default_duration_minutes: 15, default_start_bpm: 60, default_target_bpm: 120, name: "",
  instructions: ""}`, used for the form's initial params and for the dirty baseline of a new
  editor. "Save as new exercise" goes through `create_exercise/2` (a new id, `lock_version` 1) and
  then patches the address to the new id.
- **Rationale**: One source for defaults keeps server rendering, baseline and tests consistent.
- **Alternatives considered**: Schema field defaults only — rejected: the baseline must be
  serialisable without building a struct in the hook.

## R-16 Performance at 500 exercises (FR-018, SC-002, NFR-1.1)

- **Decision**: Verified by (a) an ExUnit test seeding 500 exercises and asserting the list query
  plan uses the `(user_id, name_key, inserted_at)` index and returns in < 100 ms, and (b) a
  Playwright test (in the existing `performance.spec.ts` style) that seeds 500 exercises through a
  test-only seeding route (`POST /__test__/exercises/seed`, `:test_routes` builds only), measures
  list usable < 2 s and search-result update < 1 s after the last keystroke.
- **Rationale**: Puts the spec's numbers under automated verification, as the 001 suite does.
- **Alternatives considered**: Manual measurement only — rejected: automated gates are preferred by
  Principle VII.

## R-17 Navigation highlighting and page titles

- **Decision**: Extend `GuitarRitualWeb.Navigation` destinations with an optional
  `live_views: [...]` list so `ExerciseEditorLive` also highlights "Exercises" in the menu. The
  editor sets its own `page_title` from the catalog (`page_title.exercise_new` /
  `page_title.exercise_edit`); the exercise name is not put in the title (titles appear in browser
  history and screen-sharing; keeping user content out is the conservative choice).
- **Rationale**: Minimal change to the 001 navigation module; `for_live_view/1` keeps working.
- **Alternatives considered**: Exercise name in `<title>` — rejected for the privacy reason above.

## R-18 Dependencies

- **Decision**: No new Hex or npm packages. Uses existing Phoenix, LiveView, Ecto, Gettext, Vitest,
  happy-dom, Playwright 1.65.2 (`@playwright/test` pinned to `1.65.2`) and `@axe-core/playwright`.
  Oban is not used by this feature (no background work: every write is synchronous and confirmed
  on screen).
- **Rationale**: Simplest fit (Principle VI).
- **Alternatives considered**: A JS form/dirty-state library — rejected: the needed logic is ~100
  lines and unit-tested.
